// SSD haqida to'liq ma'lumot: apparat, sog'liq, APFS bo'limlari, swap, papkalar bo'yicha joy

import SwiftUI
import AppKit
import Darwin

// MARK: - Ma'lumot modeli

struct APFSVol: Identifiable {
    let id = UUID()
    let name: String
    let role: String
    let used: Int64
    let encrypted: Bool

    var roleInfo: String {
        switch role {
        case "System": return "macOS tizimi (faqat o'qish uchun, tegib bo'lmaydi)"
        case "Data": return "Sizning fayllaringiz, ilovalar, keshlar"
        case "Preboot": return "Yuklash fayllari, tizim yangilanish komponentlari"
        case "Recovery": return "Tiklash rejimi (Recovery)"
        case "VM": return "Virtual xotira (swap) — RAM yetmaganda ishlatiladi"
        case "Update": return "Tizim yangilanishlari uchun vaqtinchalik joy"
        default: return role
        }
    }
}

struct SmartData {
    var percentUsed: Int?
    var written: Int64?
    var read: Int64?
    var powerOnHours: Int?
    var powerCycles: Int?
    var unsafeShutdowns: Int?
    var temperature: Int?
    var availableSpare: Int?
    var mediaErrors: Int?
}

struct SSDInfo {
    var model = "—", serial = "—", firmware = "—", protocolName = "—", smartStatus = "—", trim = "—"
    var fileSystem = "APFS"
    var physicalSize: Int64 = 0
    var fileVault = false
    var containerSize: Int64 = 0
    var containerFree: Int64 = 0
    var purgeable: Int64 = 0
    var volumes: [APFSVol] = []
    var swapTotal: Int64 = 0
    var swapUsed: Int64 = 0
    var snapshots: [String] = []
    var smart: SmartData?
    var smartctlPath: String?

    var containerUsed: Int64 { max(containerSize - containerFree, 0) }
}

struct FolderUsage: Identifiable {
    var id: String { name }
    let name: String
    let icon: String
    let size: Int64
}

// MARK: - Yig'uvchi

enum SSDProbe {
    static func run(_ path: String, _ args: [String]) -> Data {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        let out = Pipe()
        p.standardOutput = out
        p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { return Data() }
        let d = out.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return d
    }

    static func json(_ d: Data) -> [String: Any] {
        (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] ?? [:]
    }

    static func plist(_ d: Data) -> [String: Any] {
        (try? PropertyListSerialization.propertyList(from: d, format: nil)) as? [String: Any] ?? [:]
    }

    static func int64(_ v: Any?) -> Int64 {
        if let n = v as? NSNumber { return n.int64Value }
        if let s = v as? String, let n = Int64(s) { return n }
        return 0
    }

    static func load() -> SSDInfo {
        var info = SSDInfo()

        // 1) Apparat (NVMe)
        let nvme = json(run("/usr/sbin/system_profiler", ["SPNVMeDataType", "-json"]))
        if let ctrls = nvme["SPNVMeDataType"] as? [[String: Any]],
           let drive = ctrls.compactMap({ ($0["_items"] as? [[String: Any]])?.first }).first {
            info.model = drive["device_model"] as? String ?? drive["_name"] as? String ?? "—"
            info.serial = drive["device_serial"] as? String ?? "—"
            info.firmware = drive["device_revision"] as? String ?? "—"
            info.physicalSize = int64(drive["size_in_bytes"])
            info.smartStatus = drive["smart_status"] as? String ?? "—"
            info.trim = drive["spnvme_trim_support"] as? String ?? "—"
        }

        // 2) Ulanish protokoli va fayl tizimi
        let storage = json(run("/usr/sbin/system_profiler", ["SPStorageDataType", "-json"]))
        if let vols = storage["SPStorageDataType"] as? [[String: Any]],
           let root = vols.first(where: { ($0["mount_point"] as? String) == "/" }) ?? vols.first {
            info.fileSystem = root["file_system"] as? String ?? "APFS"
            if let pd = root["physical_drive"] as? [String: Any] {
                info.protocolName = pd["protocol"] as? String ?? "—"
                if info.model == "—" { info.model = pd["device_name"] as? String ?? "—" }
                if info.smartStatus == "—" { info.smartStatus = pd["smart_status"] as? String ?? "—" }
            }
        }

        // 3) APFS konteyner va bo'limlar (eng katta konteyner — asosiy disk)
        let apfs = plist(run("/usr/sbin/diskutil", ["apfs", "list", "-plist"]))
        if let containers = apfs["Containers"] as? [[String: Any]],
           let main = containers.max(by: { int64($0["CapacityCeiling"]) < int64($1["CapacityCeiling"]) }) {
            info.containerSize = int64(main["CapacityCeiling"])
            info.containerFree = int64(main["CapacityFree"])
            let vols = (main["Volumes"] as? [[String: Any]]) ?? []
            info.volumes = vols.map {
                APFSVol(name: $0["Name"] as? String ?? "?",
                        role: ($0["Roles"] as? [String])?.first ?? "—",
                        used: int64($0["CapacityInUse"]),
                        encrypted: ($0["FileVault"] as? Bool) ?? false)
            }.sorted { $0.used > $1.used }
            info.fileVault = vols.contains { ($0["FileVault"] as? Bool) == true }
        }

        // 4) Tozalanadigan (purgeable) joy
        let keys: Set<URLResourceKey> = [.volumeAvailableCapacityKey, .volumeAvailableCapacityForImportantUsageKey]
        if let v = try? URL(fileURLWithPath: "/").resourceValues(forKeys: keys) {
            let plain = Int64(v.volumeAvailableCapacity ?? 0)
            let important = v.volumeAvailableCapacityForImportantUsage ?? 0
            info.purgeable = max(important - plain, 0)
        }

        // 5) Swap
        var sw = xsw_usage()
        var size = MemoryLayout<xsw_usage>.size
        if sysctlbyname("vm.swapusage", &sw, &size, nil, 0) == 0 {
            info.swapTotal = Int64(sw.xsu_total)
            info.swapUsed = Int64(sw.xsu_used)
        }

        // 6) Time Machine lokal snapshot'lari
        let snaps = String(decoding: run("/usr/bin/tmutil", ["listlocalsnapshots", "/"]), as: UTF8.self)
        info.snapshots = snaps.split(separator: "\n").map(String.init).filter { $0.hasPrefix("com.apple") }

        // 7) smartctl (ixtiyoriy: brew install smartmontools)
        let paths = ["/opt/homebrew/bin/smartctl", "/usr/local/bin/smartctl", "/opt/homebrew/sbin/smartctl", "/usr/local/sbin/smartctl"]
        if let sc = paths.first(where: { FileManager.default.isExecutableFile(atPath: $0) }) {
            info.smartctlPath = sc
            let j = json(run(sc, ["-a", "-j", "disk0"]))
            if let log = j["nvme_smart_health_information_log"] as? [String: Any] {
                var s = SmartData()
                s.percentUsed = (log["percentage_used"] as? NSNumber)?.intValue
                if let w = log["data_units_written"] as? NSNumber { s.written = w.int64Value * 512_000 }
                if let r = log["data_units_read"] as? NSNumber { s.read = r.int64Value * 512_000 }
                s.powerOnHours = (log["power_on_hours"] as? NSNumber)?.intValue
                s.powerCycles = (log["power_cycles"] as? NSNumber)?.intValue
                s.unsafeShutdowns = (log["unsafe_shutdowns"] as? NSNumber)?.intValue
                s.temperature = (log["temperature"] as? NSNumber)?.intValue
                s.availableSpare = (log["available_spare"] as? NSNumber)?.intValue
                s.mediaErrors = (log["media_errors"] as? NSNumber)?.intValue
                info.smart = s
            }
        }
        return info
    }

    /// Asosiy papkalar hajmi (har biri tayyor bo'lishi bilan qaytariladi).
    static func folders(progress: (FolderUsage) -> Void) {
        let home = Scan.home
        var list: [(String, String, [URL])] = [
            ("Ilovalar (/Applications)", "app.badge", [URL(fileURLWithPath: "/Applications")]),
        ]
        let named: [(String, String, String)] = [
            ("Desktop", "Desktop", "menubar.dock.rectangle"),
            ("Documents", "Documents", "doc"),
            ("Downloads", "Downloads", "arrow.down.circle"),
            ("Movies", "Movies", "film"),
            ("Pictures", "Pictures", "photo"),
            ("Music", "Music", "music.note"),
            ("Library (ilova ma'lumotlari, keshlar)", "Library", "building.columns"),
        ]
        for (title, dir, icon) in named { list.append((title, icon, [home.appendingPathComponent(dir)])) }

        let known = Set(named.map { $0.1 })
        let tops = (try? FileManager.default.contentsOfDirectory(at: home, includingPropertiesForKeys: nil)) ?? []
        let hidden = tops.filter { $0.lastPathComponent.hasPrefix(".") }
        let others = tops.filter { !$0.lastPathComponent.hasPrefix(".") && !known.contains($0.lastPathComponent) }
        for o in others { list.append(("~/" + o.lastPathComponent, "folder", [o])) }
        list.append(("Yashirin papkalar (~/.*)", "eye.slash", hidden))

        for (title, icon, urls) in list {
            let s = urls.reduce(Int64(0)) { $0 + Scan.size(of: $1) }
            progress(FolderUsage(name: title, icon: icon, size: s))
        }
    }
}

// MARK: - Holat

@MainActor
final class SSDModel: ObservableObject {
    @Published var info: SSDInfo?
    @Published var loading = false
    @Published var folders: [FolderUsage] = []
    @Published var foldersLoading = false

    func refresh() {
        guard !loading else { return }
        loading = true
        Task {
            let i = await Task.detached(priority: .userInitiated) { SSDProbe.load() }.value
            info = i
            loading = false
        }
    }

    func computeFolders() {
        guard !foldersLoading else { return }
        foldersLoading = true
        folders = []
        Task {
            await Task.detached(priority: .utility) {
                SSDProbe.folders { f in
                    Task { @MainActor in
                        self.folders.append(f)
                        self.folders.sort { $0.size > $1.size }
                    }
                }
            }.value
            foldersLoading = false
        }
    }
}

// MARK: - UI

struct InfoCard<Content: View>: View {
    let title: String
    let icon: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(title, systemImage: icon).font(.headline)
            content()
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 12).fill(.quaternary.opacity(0.5)))
    }
}

struct KV: View {
    let k: String
    let v: String
    var color: Color = .primary
    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(k).foregroundStyle(.secondary)
            Spacer(minLength: 12)
            Text(v).monospacedDigit().foregroundStyle(color).textSelection(.enabled).multilineTextAlignment(.trailing)
        }
        .font(.callout)
    }
}

let palette: [Color] = [.blue, .purple, .pink, .orange, .yellow, .green, .teal, .cyan, .indigo, .mint, .brown, .red]

struct SSDView: View {
    @EnvironmentObject var s: SSDModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text("SSD ma'lumoti").font(.largeTitle.bold())
                    Spacer()
                    if s.loading { ProgressView().controlSize(.small) }
                    Button { s.refresh() } label: { Label("Yangilash", systemImage: "arrow.clockwise") }
                        .disabled(s.loading)
                }
                if let i = s.info {
                    content(i)
                } else {
                    HStack { Spacer(); ProgressView("Ma'lumot yig'ilmoqda…"); Spacer() }.padding(.top, 80)
                }
            }
            .padding(24)
        }
        .onAppear {
            if s.info == nil { s.refresh() }
            if s.folders.isEmpty && !s.foldersLoading { s.computeFolders() }
        }
    }

    @ViewBuilder func content(_ i: SSDInfo) -> some View {
        // Umumiy joy
        InfoCard(title: "Joy", icon: "chart.bar.fill") {
            let usedFrac = i.containerSize > 0 ? Double(i.containerUsed) / Double(i.containerSize) : 0
            HStack(alignment: .firstTextBaseline) {
                Text(fmt(i.containerUsed)).font(.title.bold().monospacedDigit())
                Text("band / \(fmt(i.containerSize))").foregroundStyle(.secondary)
                Spacer()
                Text("\(Int(usedFrac * 100))%").font(.title2.monospacedDigit())
                    .foregroundStyle(usedFrac > 0.9 ? .red : usedFrac > 0.75 ? .orange : .primary)
            }
            ProgressView(value: usedFrac).tint(usedFrac > 0.9 ? .red : usedFrac > 0.75 ? .orange : .accentColor)
            KV(k: "Bo'sh joy", v: fmt(i.containerFree), color: .green)
            KV(k: "Tizim kerak bo'lsa bo'shatadigan joy (purgeable)", v: fmt(i.purgeable))
            KV(k: "Jismoniy disk hajmi", v: fmt(i.physicalSize))
        }

        HStack(alignment: .top, spacing: 16) {
            InfoCard(title: "Qurilma", icon: "internaldrive") {
                KV(k: "Model", v: i.model)
                KV(k: "Firmware", v: i.firmware)
                KV(k: "Seriya raqami", v: i.serial)
                KV(k: "Ulanish", v: i.protocolName)
                KV(k: "Fayl tizimi", v: i.fileSystem)
                KV(k: "TRIM", v: i.trim == "Yes" ? "Yoqilgan" : i.trim)
                KV(k: "FileVault shifrlash", v: i.fileVault ? "Yoqilgan" : "O'chirilgan")
            }
            healthCard(i)
        }

        // APFS bo'limlari
        InfoCard(title: "APFS bo'limlari (konteyner ichida)", icon: "square.stack.3d.up") {
            let maxV = max(i.volumes.map(\.used).max() ?? 1, 1)
            ForEach(i.volumes) { v in
                VStack(alignment: .leading, spacing: 3) {
                    HStack {
                        Text(v.name).fontWeight(.medium)
                        if v.encrypted { Image(systemName: "lock.fill").font(.caption).foregroundStyle(.secondary) }
                        Text(v.role).font(.caption).foregroundStyle(.secondary)
                        Spacer()
                        Text(fmt(v.used)).monospacedDigit()
                    }
                    GeometryReader { g in
                        RoundedRectangle(cornerRadius: 3).fill(Color.accentColor.opacity(0.7))
                            .frame(width: max(2, g.size.width * Double(v.used) / Double(maxV)))
                    }.frame(height: 6)
                    Text(v.roleInfo).font(.caption).foregroundStyle(.secondary)
                }
                .padding(.vertical, 3)
            }
        }

        HStack(alignment: .top, spacing: 16) {
            InfoCard(title: "Virtual xotira (swap)", icon: "memorychip") {
                KV(k: "Swap fayllari", v: fmt(i.swapTotal))
                KV(k: "Ishlatilmoqda", v: fmt(i.swapUsed), color: i.swapUsed > 4_000_000_000 ? .orange : .primary)
                Text(i.swapTotal > 4_000_000_000
                     ? "RAM yetmagani uchun macOS SSD'dan \(fmt(i.swapTotal)) joy olgan. Kompyuterni qayta ishga tushirsangiz, bu joy bo'shaydi. Bir vaqtda kamroq ilova ochish ham yordam beradi."
                     : "Swap kichik — muammo yo'q.")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            InfoCard(title: "Time Machine lokal snapshot'lari", icon: "clock.arrow.circlepath") {
                KV(k: "Soni", v: "\(i.snapshots.count) ta")
                ForEach(i.snapshots.prefix(5), id: \.self) { Text($0).font(.caption.monospaced()).foregroundStyle(.secondary) }
                Text(i.snapshots.isEmpty
                     ? "Lokal snapshot yo'q."
                     : "Snapshot'lar joy egallaydi; macOS joy kerak bo'lganda ularni o'zi o'chiradi.")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }

        foldersCard(i)
    }

    @ViewBuilder func healthCard(_ i: SSDInfo) -> some View {
        InfoCard(title: "Sog'lig'i", icon: "heart.text.square") {
            let ok = i.smartStatus == "Verified"
            HStack {
                Image(systemName: ok ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                    .foregroundStyle(ok ? .green : .red).font(.title2)
                VStack(alignment: .leading) {
                    Text(ok ? "SMART: Yaxshi" : "SMART: \(i.smartStatus)").fontWeight(.semibold)
                    Text(ok ? "Disk xatoliklar haqida xabar bermayapti." : "Disk muammo haqida xabar beryapti — ma'lumotlarni zaxiralang!")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            if let sm = i.smart {
                if let p = sm.percentUsed {
                    let life = max(0, 100 - p)
                    KV(k: "Qolgan resurs", v: "\(life)%", color: life < 20 ? .red : life < 50 ? .orange : .green)
                    ProgressView(value: Double(life), total: 100).tint(life < 20 ? .red : life < 50 ? .orange : .green)
                }
                if let w = sm.written { KV(k: "Jami yozilgan", v: fmt(w)) }
                if let r = sm.read { KV(k: "Jami o'qilgan", v: fmt(r)) }
                if let h = sm.powerOnHours { KV(k: "Ishlagan vaqt", v: "\(h) soat (~\(h / 24) kun)") }
                if let c = sm.powerCycles { KV(k: "Yoqib-o'chirishlar", v: "\(c)") }
                if let u = sm.unsafeShutdowns { KV(k: "Noto'g'ri o'chishlar", v: "\(u)") }
                if let t = sm.temperature { KV(k: "Harorat", v: "\(t) °C", color: t > 70 ? .red : .primary) }
                if let a = sm.availableSpare { KV(k: "Zaxira bloklar", v: "\(a)%") }
                if let e = sm.mediaErrors { KV(k: "Xatolik bloklar", v: "\(e)", color: e > 0 ? .red : .primary) }
            } else {
                Text("Yeyilish darajasi (%), jami yozilgan TB, harorat va ishlagan soatni ko'rish uchun smartmontools o'rnating, so'ng \"Yangilash\" ni bosing:")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                HStack {
                    Text("brew install smartmontools").font(.caption.monospaced())
                        .padding(6).background(RoundedRectangle(cornerRadius: 6).fill(.quaternary))
                        .textSelection(.enabled)
                    Button("Nusxa olish") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString("brew install smartmontools", forType: .string)
                    }.controlSize(.small)
                }
                if i.smartctlPath != nil {
                    Text("smartctl topildi, lekin ma'lumot qaytarmadi.").font(.caption).foregroundStyle(.orange)
                }
            }
        }
    }

    @ViewBuilder func foldersCard(_ i: SSDInfo) -> some View {
        InfoCard(title: "Joyni nima egallagan", icon: "chart.pie") {
            let known = s.folders.reduce(Int64(0)) { $0 + $1.size }
            let systemOther = max(i.containerUsed - known, 0)
            let rows: [FolderUsage] = s.folders.filter { $0.size > 0 }
                + (s.foldersLoading ? [] : [FolderUsage(name: "Tizim, swap, snapshot va boshqalar", icon: "gearshape", size: systemOther)])
            let total = max(i.containerUsed, 1)

            // Qatlamli chiziq
            GeometryReader { g in
                HStack(spacing: 1) {
                    ForEach(Array(rows.enumerated()), id: \.offset) { idx, r in
                        Rectangle().fill(palette[idx % palette.count])
                            .frame(width: max(0, g.size.width * Double(r.size) / Double(total) - 1))
                    }
                    Spacer(minLength: 0)
                }
            }
            .frame(height: 18)
            .clipShape(RoundedRectangle(cornerRadius: 5))
            .background(RoundedRectangle(cornerRadius: 5).fill(.quaternary))

            ForEach(Array(rows.enumerated()), id: \.offset) { idx, r in
                HStack {
                    Circle().fill(palette[idx % palette.count]).frame(width: 9, height: 9)
                    Image(systemName: r.icon).frame(width: 18).foregroundStyle(.secondary)
                    Text(r.name).lineLimit(1)
                    Spacer()
                    Text(String(format: "%.1f%%", Double(r.size) / Double(total) * 100))
                        .font(.caption.monospacedDigit()).foregroundStyle(.secondary).frame(width: 55, alignment: .trailing)
                    Text(fmt(r.size)).monospacedDigit().frame(width: 90, alignment: .trailing)
                }
                .font(.callout)
            }
            HStack {
                if s.foldersLoading {
                    ProgressView().controlSize(.small)
                    Text("Papkalar hisoblanmoqda…").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button("Qayta hisoblash") { s.computeFolders() }.disabled(s.foldersLoading).controlSize(.small)
            }
            Text("Library va Documents kabi papkalarning to'liq hajmi faqat Full Disk Access berilganda chiqadi.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }
}
