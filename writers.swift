// Qaysi ilova SSD'ga ko'p yozayotganini ko'rsatadi

import SwiftUI
import AppKit
import Darwin
import IOKit

// MARK: - O'lchov

struct ProcSample {
    let pid: pid_t
    let path: String
    let written: UInt64
}

struct WriterRow: Identifiable {
    var id: String { key }
    let key: String          // guruh kaliti (.app yo'li yoki bajariladigan fayl)
    let name: String
    let iconPath: String?
    var written: UInt64      // jarayonlar ishga tushgandan beri
    var rate: Double         // bayt/soniya (oxirgi o'lchovdan beri)
    var processes: Int
}

enum WriteProbe {
    /// Butun disk bo'yicha yuklangandan beri o'qilgan/yozilgan baytlar (IOKit).
    static func blockStats() -> (read: UInt64, write: UInt64) {
        var iter: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOBlockStorageDriver"), &iter) == KERN_SUCCESS
        else { return (0, 0) }
        defer { IOObjectRelease(iter) }
        var r: UInt64 = 0, w: UInt64 = 0
        while true {
            let s = IOIteratorNext(iter)
            if s == 0 { break }
            var props: Unmanaged<CFMutableDictionary>?
            if IORegistryEntryCreateCFProperties(s, &props, kCFAllocatorDefault, 0) == KERN_SUCCESS,
               let d = props?.takeRetainedValue() as? [String: Any],
               let st = d["Statistics"] as? [String: Any] {
                w += (st["Bytes (Write)"] as? NSNumber)?.uint64Value ?? 0
                r += (st["Bytes (Read)"] as? NSNumber)?.uint64Value ?? 0
            }
            IOObjectRelease(s)
        }
        return (r, w)
    }

    static func bootDate() -> Date? {
        var tv = timeval()
        var size = MemoryLayout<timeval>.size
        guard sysctlbyname("kern.boottime", &tv, &size, nil, 0) == 0 else { return nil }
        return Date(timeIntervalSince1970: TimeInterval(tv.tv_sec))
    }

    /// Joriy foydalanuvchiga tegishli barcha jarayonlarning diskka yozgan baytlari.
    static func processes() -> (samples: [ProcSample], hidden: Int) {
        let n = proc_listallpids(nil, 0)
        guard n > 0 else { return ([], 0) }
        var pids = [pid_t](repeating: 0, count: Int(n) + 64)
        let count = proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.size))
        var out: [ProcSample] = []
        var hidden = 0
        var buf = [CChar](repeating: 0, count: 4096)
        for pid in pids.prefix(Int(max(count, 0))) where pid > 0 {
            var info = rusage_info_v4()
            let r = withUnsafeMutablePointer(to: &info) {
                $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(pid, RUSAGE_INFO_V4, $0) }
            }
            guard r == 0 else { hidden += 1; continue }
            let len = proc_pidpath(pid, &buf, UInt32(buf.count))
            let path = len > 0 ? String(cString: buf) : "pid \(pid)"
            out.append(ProcSample(pid: pid, path: path, written: info.ri_diskio_byteswritten))
        }
        return (out, hidden)
    }

    /// Yordamchi jarayonlarni (Brave Helper va h.k.) asosiy ilovaga birlashtiradi.
    static func group(_ path: String) -> (key: String, name: String, icon: String?) {
        if let r = path.range(of: ".app/") {
            let appPath = String(path[..<r.lowerBound]) + ".app"
            let name = (appPath as NSString).lastPathComponent.replacingOccurrences(of: ".app", with: "")
            return (appPath, name, appPath)
        }
        let name = (path as NSString).lastPathComponent
        return (path, name, nil)
    }
}

// MARK: - Holat

@MainActor
final class WritersModel: ObservableObject {
    @Published var rows: [WriterRow] = []
    @Published var totalWrite: UInt64 = 0
    @Published var totalRead: UInt64 = 0
    @Published var totalRate: Double = 0
    @Published var hiddenCount = 0
    @Published var sortByRate = false
    @Published var boot: Date?

    private var prevPid: [pid_t: UInt64] = [:]
    private var prevTotal: UInt64 = 0
    private var prevTime: Date?
    private var loop: Task<Void, Never>?

    func start() {
        guard loop == nil else { return }
        boot = WriteProbe.bootDate()
        loop = Task {
            while !Task.isCancelled {
                await sample()
                try? await Task.sleep(nanoseconds: 2_000_000_000)
            }
        }
    }

    func stop() { loop?.cancel(); loop = nil }

    func sample() async {
        let (procs, hidden, block) = await Task.detached(priority: .utility) { () -> ([ProcSample], Int, (read: UInt64, write: UInt64)) in
            let p = WriteProbe.processes()
            return (p.samples, p.hidden, WriteProbe.blockStats())
        }.value

        let now = Date()
        let dt = prevTime.map { now.timeIntervalSince($0) } ?? 0

        var groups: [String: WriterRow] = [:]
        var newPrev: [pid_t: UInt64] = [:]
        for p in procs {
            newPrev[p.pid] = p.written
            let g = WriteProbe.group(p.path)
            var row = groups[g.key] ?? WriterRow(key: g.key, name: g.name, iconPath: g.icon, written: 0, rate: 0, processes: 0)
            row.written += p.written
            row.processes += 1
            if dt > 0, let old = prevPid[p.pid], p.written >= old {
                row.rate += Double(p.written - old) / dt
            }
            groups[g.key] = row
        }

        totalRate = (dt > 0 && block.write >= prevTotal && prevTotal > 0) ? Double(block.write - prevTotal) / dt : 0
        prevTotal = block.write
        prevPid = newPrev
        prevTime = now
        totalWrite = block.write
        totalRead = block.read
        hiddenCount = hidden
        rows = groups.values.filter { $0.written > 0 || $0.rate > 0 }
        sortRows()
    }

    func sortRows() {
        rows.sort { sortByRate ? ($0.rate, $0.written) > ($1.rate, $1.written) : $0.written > $1.written }
    }

    var appsTotal: UInt64 { rows.reduce(0) { $0 + $1.written } }
}

func fmtU(_ b: UInt64) -> String { fmt(Int64(clamping: b)) }
func fmtRate(_ r: Double) -> String { (!r.isFinite || r < 1024) ? "0 KB/s" : fmt(Int64(min(r, 1e15))) + "/s" }

// MARK: - UI

struct WritersView: View {
    @EnvironmentObject var w: WritersModel
    @EnvironmentObject var ssd: SSDModel
    static let df: DateFormatter = { let d = DateFormatter(); d.dateFormat = "d-MMM, HH:mm"; return d }()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text("Diskka kim yozyapti").font(.largeTitle.bold())
                    Spacer()
                    HStack(spacing: 6) {
                        Circle().fill(.green).frame(width: 8, height: 8)
                        Text("Har 2 soniyada yangilanadi").font(.caption).foregroundStyle(.secondary)
                    }
                }
                summary
                appsCard
                tips
            }
            .padding(24)
        }
        .onAppear { w.start(); if ssd.info == nil { ssd.refresh() } }
        .onDisappear { w.stop() }
    }

    var days: Double {
        guard let b = w.boot else { return 1 }
        return max(Date().timeIntervalSince(b) / 86_400, 0.01)
    }

    var summary: some View {
        let apps = w.appsTotal
        let system = w.totalWrite > apps ? w.totalWrite - apps : 0
        let total = max(Double(w.totalWrite), 1)
        return InfoCard(title: "Kompyuter yoqilgandan beri", icon: "power") {
            HStack(alignment: .firstTextBaseline, spacing: 24) {
                VStack(alignment: .leading) {
                    Text(fmtU(w.totalWrite)).font(.title.bold().monospacedDigit())
                    Text("diskka yozildi").font(.caption).foregroundStyle(.secondary)
                }
                VStack(alignment: .leading) {
                    Text(fmtU(w.totalWrite / UInt64(max(1, (days * 1000).rounded())) * 1000)).font(.title2.monospacedDigit())
                    Text("kuniga o'rtacha").font(.caption).foregroundStyle(.secondary)
                }
                VStack(alignment: .leading) {
                    Text(fmtRate(w.totalRate)).font(.title2.monospacedDigit())
                        .foregroundStyle(w.totalRate > 50_000_000 ? .orange : .primary)
                    Text("hozirgi tezlik").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
            }
            if let b = w.boot {
                Text("Yoqilgan: \(Self.df.string(from: b)) (\(String(format: "%.1f", days)) kun oldin) · O'qilgan: \(fmtU(w.totalRead))")
                    .font(.caption).foregroundStyle(.secondary)
            }
            GeometryReader { g in
                HStack(spacing: 1) {
                    Rectangle().fill(Color.blue).frame(width: max(0, g.size.width * Double(apps) / total))
                    Rectangle().fill(Color.orange)
                }
            }
            .frame(height: 14).clipShape(RoundedRectangle(cornerRadius: 4))
            KV(k: "● Ilovalar (pastdagi ro'yxat)", v: fmtU(apps), color: .blue)
            KV(k: "● Tizim: swap, kernel, admin jarayonlari", v: fmtU(system), color: .orange)
            if let i = ssd.info, i.swapTotal > 0 {
                Text(Double(system) > Double(w.totalWrite) * 0.5
                     ? "Yozishning asosiy qismini tizim qilyapti. RAM yetmaganda macOS xotirani SSD'ga (swap) chiqaradi — hozir swap: \(fmt(i.swapUsed)) / \(fmt(i.swapTotal)). Kompyuterni qayta ishga tushirish va bir vaqtda kamroq ilova/tab ochish buni eng ko'p kamaytiradi."
                     : "Ko'p yozishni ilovalar qilyapti — ro'yxatning boshidagilarga e'tibor bering.")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    var appsCard: some View {
        InfoCard(title: "Ilovalar bo'yicha", icon: "list.number") {
            Picker("", selection: Binding(get: { w.sortByRate }, set: { w.sortByRate = $0; w.sortRows() })) {
                Text("Jami yozgani bo'yicha").tag(false)
                Text("Hozir yozayotgani bo'yicha").tag(true)
            }
            .pickerStyle(.segmented).labelsHidden()

            let top = Array(w.rows.prefix(25))
            let maxV = max(Double(top.map(\.written).max() ?? 1), 1)
            if top.isEmpty {
                HStack { Spacer(); ProgressView(); Spacer() }.padding()
            }
            ForEach(top) { r in
                HStack(spacing: 10) {
                    Group {
                        if let p = r.iconPath {
                            Image(nsImage: NSWorkspace.shared.icon(forFile: p)).resizable()
                        } else {
                            Image(systemName: "gearshape.2").resizable().scaledToFit().foregroundStyle(.secondary)
                        }
                    }
                    .frame(width: 22, height: 22)
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text(r.name).lineLimit(1)
                            if r.processes > 1 {
                                Text("\(r.processes) jarayon").font(.caption2).foregroundStyle(.secondary)
                            }
                        }
                        GeometryReader { g in
                            RoundedRectangle(cornerRadius: 3).fill(Color.blue.opacity(0.7))
                                .frame(width: max(2, g.size.width * Double(r.written) / maxV))
                        }.frame(height: 5)
                    }
                    Text(fmtRate(r.rate)).font(.caption.monospacedDigit())
                        .foregroundStyle(r.rate > 5_000_000 ? .orange : .secondary)
                        .frame(width: 85, alignment: .trailing)
                    Text(fmtU(r.written)).monospacedDigit().frame(width: 85, alignment: .trailing)
                }
                .font(.callout)
                .padding(.vertical, 2)
            }
            Text("Jami — jarayon ishga tushgandan beri yozgani (yopilgan ilovalar hisobga kirmaydi). \(w.hiddenCount) ta tizim jarayonini admin ruxsatisiz ko'rib bo'lmaydi — ular yuqoridagi \"Tizim\" qismiga kiradi.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    var tips: some View {
        InfoCard(title: "Yozishni qanday kamaytirish mumkin", icon: "lightbulb") {
            VStack(alignment: .leading, spacing: 6) {
                Text("• Brauzerda keraksiz tablarni yoping — har bir tab alohida jarayon bo'lib, kesh va sessiya yozadi.")
                Text("• Ikki brauzerni (Brave + Chrome) birga ochiq qoldirmang — RAM tugab, swap oshadi.")
                Text("• Mac'ni haftada kamida bir marta qayta ishga tushiring — swap tozalanadi.")
                Text("• Telegram'da avtomatik media yuklashni cheklang (Sozlamalar → Ma'lumotlar va xotira).")
                Text("• Diskda kamida 15–20% bo'sh joy qoldiring.")
            }
            .font(.callout).foregroundStyle(.secondary)
        }
    }
}
