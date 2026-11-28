// Xotira Tozalagich — macOS uchun disk (SSD) tozalash dasturi
// Build: ./build.sh

import SwiftUI
import AppKit

// MARK: - Model

enum Risk { case safe, review }

enum Category: String, CaseIterable, Identifiable {
    case caches, logs, trash, xcode, devCaches, buildFolders, installers, oldDownloads, iosBackups, largeFiles

    var id: String { rawValue }

    var title: String {
        switch self {
        case .caches: return "Ilova keshlari"
        case .logs: return "Log fayllar"
        case .trash: return "Savat (Trash)"
        case .xcode: return "Xcode / Simulator"
        case .devCaches: return "Dasturchi keshlari"
        case .buildFolders: return "node_modules / venv"
        case .installers: return "O'rnatish fayllari"
        case .oldDownloads: return "Eski yuklamalar"
        case .iosBackups: return "iPhone/iPad zaxiralari"
        case .largeFiles: return "Katta fayllar"
        }
    }

    var icon: String {
        switch self {
        case .caches: return "archivebox"
        case .logs: return "doc.text"
        case .trash: return "trash"
        case .xcode: return "hammer"
        case .devCaches: return "terminal"
        case .buildFolders: return "shippingbox"
        case .installers: return "opticaldiscdrive"
        case .oldDownloads: return "arrow.down.circle"
        case .iosBackups: return "iphone"
        case .largeFiles: return "externaldrive"
        }
    }

    var info: String {
        switch self {
        case .caches: return "~/Library/Caches ichidagi vaqtinchalik fayllar. Ilovalar ularni kerak bo'lsa qayta yaratadi. O'chirishdan oldin tegishli ilovani yopish tavsiya etiladi."
        case .logs: return "~/Library/Logs ichidagi jurnal (log) fayllar va crash hisobotlari. Odatda xavfsiz o'chiriladi."
        case .trash: return "Savatdagi fayllar. Bu yerdan o'chirilsa — butunlay o'chadi, qaytarib bo'lmaydi."
        case .xcode: return "Xcode DerivedData, eski qurilma qo'llab-quvvatlash fayllari, simulator keshlari. Xcode ularni qayta yaratadi. Archives ichida App Store'ga yuklangan build'lar bo'lishi mumkin — ehtiyot bo'ling."
        case .devCaches: return "npm, pip, gradle, cargo, conda, maven va boshqalarning yuklab olingan paketlari keshi. Kerak bo'lsa internetdan qayta yuklanadi."
        case .buildFolders: return "Loyihalardagi node_modules va Python virtual muhitlari (venv). 'npm install' yoki 'pip install -r requirements.txt' bilan qayta tiklanadi. Faol loyihalarni o'chirmang."
        case .installers: return "Downloads, Desktop, Documents ichidagi .dmg, .pkg, .iso, .xip fayllar. Dastur o'rnatib bo'lingan bo'lsa, odatda keraksiz."
        case .oldDownloads: return "Downloads papkasida 90 kundan ortiq tegilmagan fayllar. Har birini ko'rib chiqing!"
        case .iosBackups: return "Finder/iTunes orqali olingan iPhone/iPad zaxiralari. Juda katta bo'lishi mumkin. Kerakli zaxirani o'chirmang!"
        case .largeFiles: return "Uy papkangizdagi 500 MB dan katta fayllar (Library'dan tashqari). Shaxsiy fayllar bo'lishi mumkin — diqqat bilan tanlang."
        }
    }

    var risk: Risk {
        switch self {
        case .caches, .logs, .trash, .xcode, .devCaches: return .safe
        default: return .review
        }
    }
}

struct CleanItem: Identifiable, Hashable {
    var id: URL { url }
    let url: URL
    let size: Int64
    let modified: Date?
}

// MARK: - Scanner (fon oqimida ishlaydi)

enum Scan {
    static var fm: FileManager { FileManager.default }
    static let home = FileManager.default.homeDirectoryForCurrentUser
    static func p(_ s: String) -> URL { home.appendingPathComponent(s) }
    static let MB: Int64 = 1_048_576

    static let sizeKeys: Set<URLResourceKey> = [.totalFileAllocatedSizeKey, .fileAllocatedSizeKey, .isRegularFileKey, .isDirectoryKey]

    static func size(of url: URL) -> Int64 {
        guard let v = try? url.resourceValues(forKeys: sizeKeys) else { return 0 }
        if v.isDirectory != true { return Int64(v.totalFileAllocatedSize ?? v.fileAllocatedSize ?? 0) }
        var total: Int64 = 0
        if let e = fm.enumerator(at: url, includingPropertiesForKeys: Array(sizeKeys), options: [], errorHandler: { _, _ in true }) {
            for case let f as URL in e {
                if let r = try? f.resourceValues(forKeys: sizeKeys), r.isRegularFile == true {
                    total += Int64(r.totalFileAllocatedSize ?? r.fileAllocatedSize ?? 0)
                }
            }
        }
        return total
    }

    static func modDate(_ url: URL) -> Date? {
        (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
    }

    static func item(_ url: URL, min: Int64 = MB) -> CleanItem? {
        guard fm.fileExists(atPath: url.path) else { return nil }
        let s = size(of: url)
        return s >= min ? CleanItem(url: url, size: s, modified: modDate(url)) : nil
    }

    static func children(of dir: URL, min: Int64 = MB) -> [CleanItem] {
        let list = (try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil, options: [])) ?? []
        return list.filter { $0.lastPathComponent != ".DS_Store" }.compactMap { item($0, min: min) }
    }

    static func run(_ cat: Category) -> [CleanItem] {
        switch cat {
        case .caches:
            return children(of: p("Library/Caches"))
        case .logs:
            return children(of: p("Library/Logs"), min: 100_000)
        case .trash:
            return children(of: p(".Trash"), min: 0)
        case .xcode:
            return [
                "Library/Developer/Xcode/DerivedData",
                "Library/Developer/Xcode/Archives",
                "Library/Developer/Xcode/iOS DeviceSupport",
                "Library/Developer/Xcode/watchOS DeviceSupport",
                "Library/Developer/Xcode/tvOS DeviceSupport",
                "Library/Developer/Xcode/visionOS DeviceSupport",
                "Library/Developer/Xcode/Products",
                "Library/Developer/Xcode/UserData/Previews",
                "Library/Developer/CoreSimulator/Caches",
            ].compactMap { item(p($0)) }
        case .devCaches:
            return [
                ".npm/_cacache", ".cache", ".gradle/caches", ".cargo/registry/cache",
                ".m2/repository", ".conda/pkgs", "miniconda3/pkgs", "anaconda3/pkgs",
                "opt/anaconda3/pkgs", "opt/miniconda3/pkgs", ".pub-cache", ".bun/install/cache",
                "Library/pnpm/store", ".yarn/berry/cache", ".nuget/packages", ".android/cache",
            ].compactMap { item(p($0), min: 5 * MB) }
        case .installers:
            let exts: Set<String> = ["dmg", "pkg", "mpkg", "iso", "xip"]
            var out: [CleanItem] = []
            for d in ["Downloads", "Desktop", "Documents"] {
                guard let e = fm.enumerator(at: p(d), includingPropertiesForKeys: Array(sizeKeys),
                                            options: [.skipsPackageDescendants], errorHandler: { _, _ in true }) else { continue }
                for case let f as URL in e where exts.contains(f.pathExtension.lowercased()) {
                    if let it = item(f, min: 0) { out.append(it) }
                }
            }
            return out
        case .oldDownloads:
            let limit = Date().addingTimeInterval(-90 * 86_400)
            let keys: Set<URLResourceKey> = [.contentModificationDateKey, .contentAccessDateKey, .addedToDirectoryDateKey]
            let list = (try? fm.contentsOfDirectory(at: p("Downloads"), includingPropertiesForKeys: Array(keys), options: [.skipsHiddenFiles])) ?? []
            return list.compactMap { f in
                guard let v = try? f.resourceValues(forKeys: keys) else { return nil }
                let last = [v.contentModificationDate, v.contentAccessDate, v.addedToDirectoryDate].compactMap { $0 }.max() ?? .distantPast
                guard last < limit else { return nil }
                return item(f, min: 0)
            }
        case .iosBackups:
            return children(of: p("Library/Application Support/MobileSync/Backup"))
        case .buildFolders, .largeFiles:
            return [] // walkHome() bilan birga hisoblanadi
        }
    }

    /// Uy papkasini bir marta aylanib chiqib, node_modules/venv va katta fayllarni topadi.
    static func walkHome(progress: (String) -> Void) -> (build: [CleanItem], large: [CleanItem]) {
        var build: [CleanItem] = [], large: [CleanItem] = []
        let largeMin: Int64 = 500 * MB
        let keys: Set<URLResourceKey> = [.isDirectoryKey, .isRegularFileKey, .totalFileAllocatedSizeKey, .fileAllocatedSizeKey]
        let tops = (try? fm.contentsOfDirectory(at: home, includingPropertiesForKeys: Array(keys), options: [])) ?? []
        for top in tops {
            let name = top.lastPathComponent
            // Library (tizim) va yashirin papkalar (boshqa bo'limlarda) o'tkazib yuboriladi
            if name == "Library" || name.hasPrefix(".") { continue }
            progress("~/\(name) ko'rilmoqda…")
            if let v = try? top.resourceValues(forKeys: keys), v.isRegularFile == true {
                let s = Int64(v.totalFileAllocatedSize ?? v.fileAllocatedSize ?? 0)
                if s >= largeMin { large.append(CleanItem(url: top, size: s, modified: modDate(top))) }
                continue
            }
            guard let e = fm.enumerator(at: top, includingPropertiesForKeys: Array(keys),
                                        options: [.skipsPackageDescendants], errorHandler: { _, _ in true }) else { continue }
            for case let f as URL in e {
                guard let v = try? f.resourceValues(forKeys: keys) else { continue }
                if v.isDirectory == true {
                    let n = f.lastPathComponent
                    let isVenv = (n == "venv" || n == ".venv" || n == "env") &&
                        fm.fileExists(atPath: f.appendingPathComponent("pyvenv.cfg").path)
                    if n == "node_modules" || isVenv {
                        e.skipDescendants()
                        if let it = item(f, min: 10 * MB) { build.append(it) }
                    }
                } else if v.isRegularFile == true {
                    let s = Int64(v.totalFileAllocatedSize ?? v.fileAllocatedSize ?? 0)
                    if s >= largeMin { large.append(CleanItem(url: f, size: s, modified: modDate(f))) }
                }
            }
        }
        return (build, large)
    }
}

// MARK: - App holati

@MainActor
final class AppModel: ObservableObject {
    @Published var results: [Category: [CleanItem]] = [:]
    @Published var selected: Set<URL> = []
    @Published var scanning = false
    @Published var status = ""
    @Published var permanent = false
    @Published var diskTotal: Int64 = 0
    @Published var diskFree: Int64 = 0
    @Published var alertText: String?
    @Published var deleting = false
    @Published var sel: String? = "overview"
    @Published var confirm = false

    var hasScanned: Bool { !results.isEmpty }

    @Published var hasFullDiskAccess = true

    init() { refreshDisk(); checkFullDiskAccess() }

    /// TCC bazasini o'qiy olsak — Full Disk Access berilgan.
    @Published var fdaChecked = false

    func checkFullDiskAccess() {
        // Faqat Full Disk Access bilan ochiladigan bir nechta joyni sinab ko'ramiz
        let probes = [
            "Library/Application Support/com.apple.TCC/TCC.db",
            "Library/Safari/Bookmarks.plist",
            "Library/Safari",
            "Library/Mail",
            "Library/Messages",
            "Library/Containers/com.apple.stocks",
        ].map { Scan.p($0) }
        let fm = FileManager.default
        var ok = false
        for u in probes where fm.fileExists(atPath: u.path) {
            var isDir: ObjCBool = false
            fm.fileExists(atPath: u.path, isDirectory: &isDir)
            if isDir.boolValue {
                if (try? fm.contentsOfDirectory(atPath: u.path)) != nil { ok = true; break }
            } else if let h = try? FileHandle(forReadingFrom: u) {
                try? h.close(); ok = true; break
            }
        }
        hasFullDiskAccess = ok
        fdaChecked = true
    }

    /// Dasturni yopib, qayta ochadi (Full Disk Access shundan keyin kuchga kiradi).
    func relaunch() {
        let path = Bundle.main.bundlePath
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/bin/sh")
        task.arguments = ["-c", "sleep 1; /usr/bin/open \"$0\"", path]
        try? task.run()
        NSApp.terminate(nil)
    }

    /// Ruxsat yetmagan fayllarni Finder orqali Savatga o'tkazadi (macOS bir marta ruxsat so'raydi).
    func trashViaFinder(_ urls: [URL]) -> (ok: [URL], error: String?) {
        guard !urls.isEmpty else { return ([], nil) }
        func esc(_ s: String) -> String { s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") }
        let list = urls.map { "POSIX file \"\(esc($0.path))\"" }.joined(separator: ", ")
        let src = "tell application \"Finder\" to delete {\(list)}"
        var err: NSDictionary?
        NSAppleScript(source: src)?.executeAndReturnError(&err)
        let ok = urls.filter { !FileManager.default.fileExists(atPath: $0.path) }
        let msg = err.map { ($0[NSAppleScript.errorMessage] as? String) ?? "Finder xatosi" }
        return (ok, ok.count == urls.count ? nil : msg)
    }

    func refreshDisk() {
        let keys: Set<URLResourceKey> = [.volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey]
        if let v = try? URL(fileURLWithPath: "/").resourceValues(forKeys: keys) {
            diskTotal = Int64(v.volumeTotalCapacity ?? 0)
            diskFree = v.volumeAvailableCapacityForImportantUsage ?? 0
        }
    }

    func total(_ c: Category) -> Int64 { (results[c] ?? []).reduce(0) { $0 + $1.size } }
    var grandTotal: Int64 { Category.allCases.reduce(0) { $0 + total($1) } }

    var sizeIndex: [URL: Int64] {
        var d: [URL: Int64] = [:]
        for items in results.values { for i in items { d[i.url] = i.size } }
        return d
    }
    var selectedSize: Int64 { let idx = sizeIndex; return selected.reduce(0) { $0 + (idx[$1] ?? 0) } }

    func scan() {
        guard !scanning else { return }
        scanning = true
        results = [:]
        selected = []
        Task {
            for cat in Category.allCases where cat != .buildFolders && cat != .largeFiles {
                status = "\(cat.title) tekshirilmoqda…"
                let items = await Task.detached(priority: .userInitiated) { Scan.run(cat) }.value
                results[cat] = items.sorted { $0.size > $1.size }
            }
            status = "Uy papkasi ko'rilmoqda…"
            let walk = await Task.detached(priority: .userInitiated) {
                Scan.walkHome { msg in Task { @MainActor in self.status = msg } }
            }.value
            results[.buildFolders] = walk.build.sorted { $0.size > $1.size }
            results[.largeFiles] = walk.large.sorted { $0.size > $1.size }
            status = ""
            scanning = false
            refreshDisk()
        }
    }

    func toggle(_ url: URL) {
        if selected.contains(url) { selected.remove(url) } else { selected.insert(url) }
    }

    func deleteSelected() {
        let urls = Array(selected)
        let trashDir = Scan.p(".Trash").standardizedFileURL.path
        let forever = permanent
        let idx = sizeIndex
        deleting = true
        Task {
            let outcome = await Task.detached(priority: .userInitiated) { () -> ([URL], [String], Int64, [URL]) in
                var done: [URL] = [], errors: [String] = [], freed: Int64 = 0, denied: [URL] = []
                let fm = FileManager.default
                for u in urls {
                    do {
                        let inTrash = u.standardizedFileURL.path.hasPrefix(trashDir + "/")
                        if forever || inTrash { try fm.removeItem(at: u) } else { try fm.trashItem(at: u, resultingItemURL: nil) }
                        done.append(u); freed += idx[u] ?? 0
                    } catch {
                        let ns = error as NSError
                        let permission = ns.code == NSFileWriteNoPermissionError || ns.code == NSFileReadNoPermissionError
                            || (ns.userInfo[NSUnderlyingErrorKey] as? NSError)?.code == 1
                        if permission && !forever {
                            denied.append(u)
                        } else {
                            errors.append("\(u.lastPathComponent): \(error.localizedDescription)")
                        }
                    }
                }
                return (done, errors, freed, denied)
            }.value
            var (done, errors, freed, denied) = outcome
            if !denied.isEmpty {
                status = "Finder orqali Savatga o'tkazilmoqda…"
                let r = trashViaFinder(denied)
                done += r.ok
                freed += r.ok.reduce(0) { $0 + (idx[$1] ?? 0) }
                for u in denied where !r.ok.contains(u) {
                    errors.append("\(u.lastPathComponent): ruxsat yo'q\(r.error.map { " (\($0))" } ?? "")")
                }
                status = ""
            }
            let doneSet = Set(done)
            for (c, items) in results { results[c] = items.filter { !doneSet.contains($0.url) } }
            selected.subtract(doneSet)
            deleting = false
            refreshDisk()

            var msg = "\(done.count) ta element o'chirildi, \(fmt(freed)) bo'shatildi."
            if !forever && freed > 0 {
                msg += "\n\nEslatma: fayllar Savatga (Trash) o'tkazildi. Joy to'liq bo'shashi uchun Savatni tozalang (yoki 'Savat' bo'limidan o'chiring)."
            }
            if !errors.isEmpty {
                msg += "\n\n\(errors.count) ta element o'chirilmadi:\n" + errors.prefix(8).joined(separator: "\n")
                if errors.count > 8 { msg += "\n…" }
                msg += "\n\nAgar 'ruxsat yo'q' xatosi bo'lsa: Tizim sozlamalari → Maxfiylik va xavfsizlik → Full Disk Access da dasturni yoqing, so'ng dasturni to'liq yopib (⌘Q) qayta oching. Ruxsat faqat qayta ochilgandan keyin kuchga kiradi."
            }
            alertText = msg
        }
    }
}

func fmt(_ b: Int64) -> String { ByteCountFormatter.string(fromByteCount: b, countStyle: .file) }

// MARK: - UI

@main
struct XotiraApp: App {
    @StateObject private var model = AppModel()
    @StateObject private var ssd = SSDModel()
    @StateObject private var writers = WritersModel()
    @StateObject private var memory = MemoryModel()
    var body: some Scene {
        WindowGroup("Xotira Tozalagich") {
            ContentView()
                .environmentObject(model)
                .environmentObject(ssd)
                .environmentObject(writers)
                .environmentObject(memory)
                .frame(minWidth: 960, minHeight: 620)
        }
    }
}

struct ContentView: View {
    @EnvironmentObject var m: AppModel

    var body: some View {
        HStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    sideButton(id: "overview", title: "Umumiy ko'rinish", icon: "chart.pie", trailing: nil)
                    sideButton(id: "ssd", title: "SSD ma'lumoti", icon: "internaldrive", trailing: nil)
                    sideButton(id: "writers", title: "Diskka kim yozyapti", icon: "pencil.and.list.clipboard", trailing: nil)
                    sideButton(id: "memory", title: "RAM va swap", icon: "memorychip", trailing: nil)
                    sectionHeader("Xavfsiz tozalanadi")
                    ForEach(Category.allCases.filter { $0.risk == .safe }) { row($0) }
                    sectionHeader("Ko'rib chiqing")
                    ForEach(Category.allCases.filter { $0.risk == .review }) { row($0) }
                }
                .padding(10)
            }
            .frame(width: 270)
            .background(.regularMaterial)
            Divider()
            VStack(spacing: 0) {
                Group {
                    if m.sel == "ssd" {
                        SSDView()
                    } else if m.sel == "writers" {
                        WritersView()
                    } else if m.sel == "memory" {
                        MemoryView()
                    } else if let s = m.sel, let c = Category(rawValue: s) {
                        CategoryView(cat: c)
                    } else {
                        OverviewView(select: { m.sel = $0.rawValue })
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                Divider()
                bottomBar
            }
        }
        .toolbar {
            ToolbarItem {
                Toggle(isOn: $m.permanent) { Label("Butunlay o'chirish", systemImage: "flame") }
                    .help("Yoqilsa — fayllar Savatga emas, to'g'ridan-to'g'ri o'chiriladi (qaytarib bo'lmaydi)")
            }
            ToolbarItem {
                Button { m.scan() } label: { Label("Skanerlash", systemImage: "arrow.clockwise") }
                    .disabled(m.scanning || m.deleting)
            }
        }
        .alert("Natija", isPresented: Binding(get: { m.alertText != nil }, set: { if !$0 { m.alertText = nil } })) {
            Button("OK") { m.alertText = nil }
            Button("Full Disk Access sozlamasi") {
                NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles")!)
            }
        } message: { Text(m.alertText ?? "") }
        .confirmationDialog("Tanlangan \(m.selected.count) ta element (\(fmt(m.selectedSize))) o'chirilsinmi?",
                            isPresented: $m.confirm, titleVisibility: .visible) {
            Button(m.permanent ? "Butunlay o'chirish" : "Savatga o'tkazish", role: .destructive) { m.deleteSelected() }
            Button("Bekor qilish", role: .cancel) {}
        } message: {
            Text(m.permanent ? "Fayllar butunlay o'chiriladi — qaytarib bo'lmaydi!"
                             : "Fayllar Savatga o'tkaziladi, kerak bo'lsa qaytarib olishingiz mumkin. (Savatdagi elementlar esa butunlay o'chadi.)")
        }
    }

    func sectionHeader(_ t: String) -> some View {
        Text(t).font(.caption.bold()).foregroundStyle(.secondary).padding(.top, 14).padding(.leading, 8).padding(.bottom, 2)
    }

    func row(_ c: Category) -> some View {
        sideButton(id: c.rawValue, title: c.title, icon: c.icon,
                    trailing: m.results[c] != nil ? fmt(m.total(c)) : (m.scanning ? "…" : nil))
    }

    func sideButton(id: String, title: String, icon: String, trailing: String?) -> some View {
        let active = (m.sel ?? "overview") == id
        return Button { m.sel = id } label: {
            HStack {
                Image(systemName: icon).frame(width: 20)
                Text(title).lineLimit(1)
                Spacer()
                if let t = trailing {
                    Text(t).font(.caption.monospacedDigit()).foregroundStyle(active ? Color.white.opacity(0.85) : .secondary)
                }
            }
            .padding(.horizontal, 8).padding(.vertical, 6)
            .foregroundStyle(active ? Color.white : Color.primary)
            .background(RoundedRectangle(cornerRadius: 7).fill(active ? Color.accentColor : Color.clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    var bottomBar: some View {
        HStack(spacing: 14) {
            if m.scanning || m.deleting {
                ProgressView().controlSize(.small)
                Text(m.deleting ? "O'chirilmoqda…" : m.status).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            Text("Tanlangan: \(m.selected.count) ta · \(fmt(m.selectedSize))").monospacedDigit()
            if !m.selected.isEmpty {
                Button("Tanlovni tozalash") { m.selected = [] }
            }
            Button(role: .destructive) { m.confirm = true } label: {
                Label("O'chirish", systemImage: "trash")
            }
            .buttonStyle(.borderedProminent).tint(.red)
            .disabled(m.selected.isEmpty || m.deleting || m.scanning)
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
    }
}

struct DiskBar: View {
    @EnvironmentObject var m: AppModel
    var body: some View {
        let used = max(m.diskTotal - m.diskFree, 0)
        let frac = m.diskTotal > 0 ? Double(used) / Double(m.diskTotal) : 0
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Macintosh HD").font(.headline)
                Spacer()
                Text("\(fmt(m.diskFree)) bo'sh / \(fmt(m.diskTotal))").monospacedDigit().foregroundStyle(.secondary)
            }
            ProgressView(value: frac).tint(frac > 0.9 ? .red : frac > 0.75 ? .orange : .accentColor)
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 12).fill(.quaternary.opacity(0.5)))
    }
}

struct OverviewView: View {
    @EnvironmentObject var m: AppModel
    let select: (Category) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Xotira Tozalagich").font(.largeTitle.bold())
                DiskBar()
                if !m.hasFullDiskAccess {
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: "lock.trianglebadge.exclamationmark").font(.title2).foregroundStyle(.orange)
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Full Disk Access berilmagan").font(.headline)
                            Text("Documents, Desktop, Savat kabi himoyalangan papkalardagi fayllarni o'chirish uchun ruxsat kerak.\n1) \"Sozlamalarni ochish\" → ro'yxatda Xotira Tozalagich'ni yoqing (yo'q bo'lsa + bilan /Applications'dan qo'shing; eski yozuv bo'lsa − bilan o'chirib, qayta qo'shing).\n2) \"Qayta ishga tushirish\" ni bosing — macOS ruxsatni faqat dastur qayta ochilganda beradi.")
                                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                            HStack {
                                Button("Sozlamalarni ochish") {
                                    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles")!)
                                }
                                Button("Qayta ishga tushirish") { m.relaunch() }
                                    .buttonStyle(.borderedProminent)
                                Button("Ko'rsatish (Finder)") {
                                    NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
                                }
                                .help("Dastur faylini Finder'da ko'rsatadi — uni Full Disk Access ro'yxatiga sudrab qo'yishingiz mumkin")
                            }
                        }
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Color.orange.opacity(0.12)))
                }
                if !m.hasScanned && !m.scanning {
                    VStack(spacing: 14) {
                        Image(systemName: "sparkle.magnifyingglass").font(.system(size: 54)).foregroundStyle(.tint)
                        Text("Diskni skanerlab, keraksiz fayllarni topamiz").font(.title3)
                        Text("Hech narsa o'zi o'chirilmaydi — siz tanlagan narsagina o'chiriladi.")
                            .foregroundStyle(.secondary)
                        Button { m.scan() } label: { Text("Skanerlashni boshlash").padding(.horizontal, 12) }
                            .buttonStyle(.borderedProminent).controlSize(.large)
                    }
                    .frame(maxWidth: .infinity).padding(.vertical, 40)
                } else {
                    HStack {
                        Text("Topildi: ").font(.title2) + Text(fmt(m.grandTotal)).font(.title2.bold())
                        if m.scanning { ProgressView().controlSize(.small).padding(.leading, 6) }
                    }
                    let maxV = max(Category.allCases.map { m.total($0) }.max() ?? 1, 1)
                    VStack(spacing: 6) {
                        ForEach(Category.allCases.sorted { m.total($0) > m.total($1) }) { c in
                            Button { select(c) } label: {
                                HStack(spacing: 10) {
                                    Image(systemName: c.icon).frame(width: 22)
                                    Text(c.title).frame(width: 190, alignment: .leading)
                                    GeometryReader { g in
                                        RoundedRectangle(cornerRadius: 4)
                                            .fill(c.risk == .safe ? Color.green.opacity(0.7) : Color.orange.opacity(0.7))
                                            .frame(width: max(2, g.size.width * Double(m.total(c)) / Double(maxV)))
                                    }.frame(height: 12)
                                    Text(m.results[c] == nil ? "…" : fmt(m.total(c)))
                                        .monospacedDigit().frame(width: 90, alignment: .trailing)
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .padding(.vertical, 4)
                        }
                    }
                    HStack(spacing: 16) {
                        Label("Xavfsiz", systemImage: "circle.fill").foregroundStyle(.green)
                        Label("Ko'rib chiqish kerak", systemImage: "circle.fill").foregroundStyle(.orange)
                    }.font(.caption)
                }
                Text("Maslahat: ba'zi papkalarni (Savat, Mail, Safari) ko'rish uchun Tizim sozlamalari → Maxfiylik va xavfsizlik → Full Disk Access ga dasturni qo'shing.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .padding(24)
        }
    }
}

struct CategoryView: View {
    @EnvironmentObject var m: AppModel
    let cat: Category

    var items: [CleanItem] { m.results[cat] ?? [] }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label(cat.title, systemImage: cat.icon).font(.title2.bold())
                    Text(cat.risk == .safe ? "Xavfsiz" : "Ko'rib chiqing")
                        .font(.caption.bold()).padding(.horizontal, 8).padding(.vertical, 3)
                        .background(Capsule().fill(cat.risk == .safe ? Color.green.opacity(0.2) : Color.orange.opacity(0.25)))
                    Spacer()
                    Text(fmt(m.total(cat))).font(.title3.monospacedDigit())
                }
                Text(cat.info).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                HStack {
                    Button("Hammasini tanlash") { m.selected.formUnion(items.map(\.url)) }
                    Button("Tanlovni olib tashlash") { m.selected.subtract(items.map(\.url)) }
                    Spacer()
                    Text("\(items.count) ta element").foregroundStyle(.secondary)
                }
                .disabled(items.isEmpty)
            }
            .padding(20)
            Divider()
            if m.results[cat] == nil {
                Spacer()
                HStack { Spacer(); Text(m.scanning ? "Skanerlanmoqda…" : "Avval skanerlang").foregroundStyle(.secondary); Spacer() }
                Spacer()
            } else if items.isEmpty {
                Spacer()
                HStack { Spacer(); Label("Hech narsa topilmadi", systemImage: "checkmark.circle").foregroundStyle(.secondary); Spacer() }
                Spacer()
            } else {
                List(items) { it in ItemRow(item: it) }
                    .listStyle(.inset)
            }
        }
    }
}

struct ItemRow: View {
    @EnvironmentObject var m: AppModel
    let item: CleanItem
    static let df: DateFormatter = { let d = DateFormatter(); d.dateStyle = .medium; return d }()

    var body: some View {
        HStack(spacing: 10) {
            Toggle("", isOn: Binding(get: { m.selected.contains(item.url) }, set: { _ in m.toggle(item.url) }))
                .toggleStyle(.checkbox).labelsHidden()
            Image(nsImage: NSWorkspace.shared.icon(forFile: item.url.path))
                .resizable().frame(width: 28, height: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.url.lastPathComponent).lineLimit(1)
                Text(item.url.path.replacingOccurrences(of: Scan.home.path, with: "~"))
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
            }
            Spacer()
            if let d = item.modified {
                Text(Self.df.string(from: d)).font(.caption).foregroundStyle(.secondary)
            }
            Text(fmt(item.size)).monospacedDigit().frame(width: 90, alignment: .trailing)
                .foregroundStyle(item.size > 1_000_000_000 ? .red : .primary)
            Button { NSWorkspace.shared.activateFileViewerSelecting([item.url]) } label: {
                Image(systemName: "magnifyingglass")
            }
            .buttonStyle(.borderless).help("Finder'da ko'rsatish")
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
        .onTapGesture { m.toggle(item.url) }
    }
}
