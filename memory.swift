// RAM ishlatilishi va swap: nima RAM'ni egallab, SSD'ga swap yozdiryapti

import SwiftUI
import AppKit
import Darwin

// MARK: - O'lchov

struct MemStats {
    var total: UInt64 = 0
    var app: UInt64 = 0
    var wired: UInt64 = 0
    var compressed: UInt64 = 0
    var cached: UInt64 = 0
    var free: UInt64 = 0
    var swapouts: UInt64 = 0   // sahifalar (yuklangandan beri)
    var swapins: UInt64 = 0
    var pressure: Int32 = 1    // 1 normal, 2 ogohlantirish, 4 kritik
    var swapTotal: UInt64 = 0
    var swapUsed: UInt64 = 0

    var used: UInt64 { app + wired + compressed }
}

struct MemRow: Identifiable {
    var id: String { key }
    let key: String
    let name: String
    let iconPath: String?
    var footprint: UInt64
    var processes: Int
    var pids: [pid_t]
}

enum MemProbe {
    static func stats() -> MemStats {
        var s = MemStats()
        s.total = ProcessInfo.processInfo.physicalMemory
        var vm = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.size / MemoryLayout<integer_t>.size)
        let kr = withUnsafeMutablePointer(to: &vm) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        if kr == KERN_SUCCESS {
            let page = UInt64(vm_kernel_page_size)
            let anon = UInt64(vm.internal_page_count)
            let purgeable = UInt64(vm.purgeable_count)
            // Activity Monitor bilan bir xil hisob
            s.app = (anon > purgeable ? anon - purgeable : 0) * page
            s.wired = UInt64(vm.wire_count) * page
            s.compressed = UInt64(vm.compressor_page_count) * page
            s.cached = (UInt64(vm.external_page_count) + purgeable) * page
            s.free = UInt64(vm.free_count) * page
            s.swapouts = UInt64(vm.swapouts) * page
            s.swapins = UInt64(vm.swapins) * page
        }
        var lvl: Int32 = 1
        var size = MemoryLayout<Int32>.size
        if sysctlbyname("kern.memorystatus_vm_pressure_level", &lvl, &size, nil, 0) == 0 { s.pressure = lvl }
        var sw = xsw_usage()
        var swSize = MemoryLayout<xsw_usage>.size
        if sysctlbyname("vm.swapusage", &sw, &swSize, nil, 0) == 0 {
            s.swapTotal = sw.xsu_total
            s.swapUsed = sw.xsu_used
        }
        return s
    }

    /// Har bir jarayonning xotira "footprint"i (Activity Monitor'dagi "Memory" ustuni).
    static func processes() -> [MemRow] {
        let n = proc_listallpids(nil, 0)
        guard n > 0 else { return [] }
        var pids = [pid_t](repeating: 0, count: Int(n) + 64)
        let count = proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.size))
        var groups: [String: MemRow] = [:]
        var buf = [CChar](repeating: 0, count: 4096)
        for pid in pids.prefix(Int(max(count, 0))) where pid > 0 {
            var info = rusage_info_v4()
            let r = withUnsafeMutablePointer(to: &info) {
                $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(pid, RUSAGE_INFO_V4, $0) }
            }
            guard r == 0 else { continue }
            let len = proc_pidpath(pid, &buf, UInt32(buf.count))
            let path = len > 0 ? String(cString: buf) : "pid \(pid)"
            let g = WriteProbe.group(path)
            var row = groups[g.key] ?? MemRow(key: g.key, name: g.name, iconPath: g.icon, footprint: 0, processes: 0, pids: [])
            row.footprint += info.ri_phys_footprint
            row.processes += 1
            row.pids.append(pid)
            groups[g.key] = row
        }
        return groups.values.sorted { $0.footprint > $1.footprint }
    }
}

// MARK: - Holat

@MainActor
final class MemoryModel: ObservableObject {
    @Published var stats = MemStats()
    @Published var rows: [MemRow] = []
    @Published var swapOutRate: Double = 0
    @Published var swapInRate: Double = 0
    @Published var quitTarget: MemRow?

    private var prev: MemStats?
    private var prevTime: Date?
    private var loop: Task<Void, Never>?

    func start() {
        guard loop == nil else { return }
        loop = Task {
            while !Task.isCancelled {
                await sample()
                try? await Task.sleep(nanoseconds: 2_000_000_000)
            }
        }
    }

    func stop() { loop?.cancel(); loop = nil }

    func sample() async {
        let (s, procs) = await Task.detached(priority: .utility) { (MemProbe.stats(), MemProbe.processes()) }.value
        let now = Date()
        if let p = prev, let t = prevTime {
            let dt = max(now.timeIntervalSince(t), 0.1)
            swapOutRate = s.swapouts >= p.swapouts ? Double(s.swapouts - p.swapouts) / dt : 0
            swapInRate = s.swapins >= p.swapins ? Double(s.swapins - p.swapins) / dt : 0
        }
        prev = s
        prevTime = now
        stats = s
        rows = procs
    }

    /// Ilova jarayonini topadi (faqat oddiy, foydalanuvchi ochgan ilovalar yopiladi).
    func runningApp(for row: MemRow) -> NSRunningApplication? {
        guard let path = row.iconPath else { return nil }
        let me = Bundle.main.bundleURL.standardizedFileURL.path
        guard path != me else { return nil }
        return NSWorkspace.shared.runningApplications.first {
            $0.bundleURL?.standardizedFileURL.path == path && $0.activationPolicy == .regular
        }
    }

    func quit(_ row: MemRow) {
        runningApp(for: row)?.terminate()
        Task { try? await Task.sleep(nanoseconds: 1_500_000_000); await sample() }
    }
}

// MARK: - UI

struct MemoryView: View {
    @EnvironmentObject var mm: MemoryModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text("RAM va swap").font(.largeTitle.bold())
                    Spacer()
                    HStack(spacing: 6) {
                        Circle().fill(.green).frame(width: 8, height: 8)
                        Text("Har 2 soniyada yangilanadi").font(.caption).foregroundStyle(.secondary)
                    }
                }
                HStack(alignment: .top, spacing: 16) {
                    pressureCard
                    swapCard
                }
                breakdownCard
                appsCard
                tipsCard
            }
            .padding(24)
        }
        .onAppear { mm.start() }
        .onDisappear { mm.stop() }
        .confirmationDialog("\(mm.quitTarget?.name ?? "") yopilsinmi?",
                            isPresented: Binding(get: { mm.quitTarget != nil }, set: { if !$0 { mm.quitTarget = nil } }),
                            titleVisibility: .visible) {
            Button("Yopish") { if let r = mm.quitTarget { mm.quit(r) }; mm.quitTarget = nil }
            Button("Bekor qilish", role: .cancel) { mm.quitTarget = nil }
        } message: {
            Text("Ilova oddiy tarzda yopiladi (⌘Q kabi). Saqlanmagan ishlar bo'lsa, ilova o'zi so'raydi.")
        }
    }

    var pressureInfo: (String, Color, String) {
        switch mm.stats.pressure {
        case 4: return ("Kritik", .red, "RAM butunlay yetmayapti — macOS SSD'ga faol swap qilyapti. Ba'zi ilovalarni yoping.")
        case 2: return ("Yuqori", .orange, "RAM yetishmayapti, macOS xotirani siqib va SSD'ga chiqarib ishlayapti.")
        default: return ("Normal", .green, "RAM yetarli.")
        }
    }

    var pressureCard: some View {
        let (label, color, text) = pressureInfo
        let s = mm.stats
        let frac = s.total > 0 ? Double(s.used) / Double(s.total) : 0
        return InfoCard(title: "Xotira bosimi", icon: "gauge.with.needle") {
            HStack(alignment: .firstTextBaseline) {
                Text(label).font(.title.bold()).foregroundStyle(color)
                Spacer()
                Text("\(fmtU(s.used)) / \(fmtU(s.total))").monospacedDigit().foregroundStyle(.secondary)
            }
            ProgressView(value: min(frac, 1)).tint(color)
            Text(text).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    var swapCard: some View {
        let s = mm.stats
        let active = mm.swapOutRate > 1_000_000
        return InfoCard(title: "Swap (SSD'dagi xotira)", icon: "arrow.left.arrow.right") {
            HStack(alignment: .firstTextBaseline) {
                Text(fmtU(s.swapUsed)).font(.title.bold().monospacedDigit())
                    .foregroundStyle(s.swapUsed > 2_000_000_000 ? .orange : .primary)
                Text("/ \(fmtU(s.swapTotal))").foregroundStyle(.secondary)
            }
            KV(k: "Hozir SSD'ga yozilmoqda", v: fmtRate(mm.swapOutRate), color: active ? .orange : .primary)
            KV(k: "Hozir SSD'dan o'qilmoqda", v: fmtRate(mm.swapInRate))
            KV(k: "Yoqilgandan beri swap'ga yozilgan", v: fmtU(s.swapouts))
            Text(active ? "Hozir faol swap ketyapti — bu SSD'ni yeydi."
                 : s.swapUsed > 2_000_000_000 ? "Swap to'lgan, lekin hozir faol emas. Qayta ishga tushirish uni tozalaydi."
                 : "Swap kam — yaxshi.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    var breakdownCard: some View {
        let s = mm.stats
        let parts: [(String, UInt64, Color, String)] = [
            ("Ilovalar", s.app, .blue, "Ochiq ilovalar ishlatayotgan xotira"),
            ("Tizim (wired)", s.wired, .orange, "macOS yadrosi — bo'shatib bo'lmaydi"),
            ("Siqilgan", s.compressed, .purple, "RAM yetmagani uchun siqib saqlangan ma'lumot"),
            ("Kesh fayllar", s.cached, .teal, "Fayl keshi — kerak bo'lsa darhol bo'shatiladi"),
            ("Bo'sh", s.free, .gray, "Hech narsa egallamagan"),
        ]
        let total = max(Double(s.total), 1)
        return InfoCard(title: "RAM taqsimoti (\(fmtU(s.total)))", icon: "memorychip") {
            GeometryReader { g in
                HStack(spacing: 1) {
                    ForEach(parts, id: \.0) { p in
                        Rectangle().fill(p.2).frame(width: max(0, g.size.width * Double(p.1) / total - 1))
                    }
                    Spacer(minLength: 0)
                }
            }
            .frame(height: 18).clipShape(RoundedRectangle(cornerRadius: 5))
            .background(RoundedRectangle(cornerRadius: 5).fill(.quaternary))
            ForEach(parts, id: \.0) { p in
                HStack {
                    Circle().fill(p.2).frame(width: 9, height: 9)
                    Text(p.0).frame(width: 120, alignment: .leading)
                    Text(p.3).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    Spacer()
                    Text(fmtU(p.1)).monospacedDigit()
                }
                .font(.callout)
            }
        }
    }

    var appsCard: some View {
        let top = Array(mm.rows.prefix(20))
        let maxV = max(Double(top.first?.footprint ?? 1), 1)
        let total = max(Double(mm.stats.total), 1)
        return InfoCard(title: "RAM'ni eng ko'p egallaganlar", icon: "list.number") {
            if top.isEmpty { HStack { Spacer(); ProgressView(); Spacer() }.padding() }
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
                                .frame(width: max(2, g.size.width * Double(r.footprint) / maxV))
                        }.frame(height: 5)
                    }
                    Text(String(format: "%.0f%%", Double(r.footprint) / total * 100))
                        .font(.caption.monospacedDigit()).foregroundStyle(.secondary).frame(width: 40, alignment: .trailing)
                    Text(fmtU(r.footprint)).monospacedDigit().frame(width: 80, alignment: .trailing)
                        .foregroundStyle(r.footprint > 1_000_000_000 ? .orange : .primary)
                    if mm.runningApp(for: r) != nil {
                        Button("Yopish") { mm.quitTarget = r }.controlSize(.small)
                    } else {
                        Color.clear.frame(width: 58, height: 1)
                    }
                }
                .font(.callout)
                .padding(.vertical, 2)
            }
            Text("Ilova yordamchi jarayonlari bilan birga hisoblanadi (masalan, brauzerning har bir tabi alohida jarayon). Tizim jarayonlari admin ruxsatisiz ko'rinmaydi.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    var tipsCard: some View {
        InfoCard(title: "Swap'ni kamaytirish uchun", icon: "lightbulb") {
            VStack(alignment: .leading, spacing: 6) {
                Text("• Bir vaqtda faqat bitta brauzer ishlating (Brave yoki Chrome).")
                Text("• Keraksiz tablarni yoping — har bir tab 100–500 MB oladi. Brave'da: Sozlamalar → Tizim → \"Memory Saver\" ni yoqing.")
                Text("• Ishlatmayotgan ilovalarni ⌘Q bilan to'liq yoping (oynani yopish yetarli emas).")
                Text("• IDE'lar (DataGrip, GoLand, DataSpell) juda ko'p RAM oladi — keragida oching.")
                Text("• Mac'ni haftada bir marta qayta ishga tushiring — swap nolga tushadi.")
            }
            .font(.callout).foregroundStyle(.secondary)
        }
    }
}
