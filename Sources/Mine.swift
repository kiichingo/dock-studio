import AppKit
import SwiftUI

// Tiện ích tự nạp: mỗi tệp trong thư mục `widgets` là một thẻ trên dock.
// Tệp .json được đọc lại khi đổi. Tệp chạy được thì chạy định kỳ rồi đọc thứ nó in ra, nhưng chỉ khi thẻ đang ở trên dock.
// Định dạng ở docs/TIEN-ICH-TU-NAP.md.

struct MineRow: Equatable { var label: String, value: String, progress: Double? }

struct MineData: Equatable {
    var title: String?, icon: String?, color: UInt32?, value = "", note = "", progress: Double?, rows: [MineRow] = [], open: String?, every: Double?

    /// Đọc JSON; không phải JSON thì dòng đầu là giá trị, dòng hai là ghi chú.
    static func read(_ d: Data, json only: Bool) -> MineData? {
        if let j = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] { return MineData(j) }
        guard !only else { return nil }
        let l = String(decoding: d, as: UTF8.self).split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        guard let a = l.first, !a.hasPrefix("{") else { return nil }       // JSON viết sai thì báo lỗi, không hiện nguyên văn
        var m = MineData(); m.value = String(a.prefix(200)); m.note = l.count > 1 ? String(l[1].prefix(200)) : ""; return m
    }
    init() {}
    init(_ j: [String: Any]) {
        func text(_ v: Any?) -> String? { ((v as? String) ?? (v as? NSNumber)?.stringValue).map { String($0.prefix(200)) } }
        func part(_ v: Any?) -> Double? { (v as? NSNumber).map { $0.doubleValue.clamped(0, 1) } }
        title = text(j["title"]); icon = text(j["icon"]); value = text(j["value"]) ?? ""; note = text(j["note"]) ?? ""; progress = part(j["progress"]); open = j["open"] as? String
        if let c = j["color"] as? String { let h = c.hasPrefix("#") ? String(c.dropFirst()) : c; if h.count == 6 { color = UInt32(h, radix: 16) } }
        every = (j["every"] as? NSNumber)?.doubleValue
        rows = ((j["rows"] as? [[String: Any]]) ?? []).prefix(12).map { MineRow(label: text($0["label"]) ?? "", value: text($0["value"]) ?? "", progress: part($0["progress"])) }
    }
    /// Chỉ mở trang web hoặc tệp có thật trên máy.
    var link: URL? {
        guard let open else { return nil }
        if let u = URL(string: open), ["http", "https"].contains(u.scheme?.lowercased() ?? "") { return u }
        let p = (open as NSString).expandingTildeInPath
        return p.hasPrefix("/") && FileManager.default.fileExists(atPath: p) ? URL(fileURLWithPath: p) : nil
    }
}

struct MineState: Equatable { var data: MineData?, error: String?, at: Date? }

@Observable final class Mine {
    static let shared = Mine()
    static let dir = Store.dir.appendingPathComponent("widgets")
    private(set) var files: [String] = []
    private(set) var state: [String: MineState] = [:]
    @ObservationIgnored private var read: [String: Double] = [:]       // giờ sửa của tệp .json đã đọc
    @ObservationIgnored private var ran: [String: Date] = [:]
    @ObservationIgnored private var running: [String: Process] = [:]
    private static let scripts: Set<String> = ["sh", "zsh", "py", "js", "rb"], limit = 65536, patience = 20.0

    subscript(_ n: String) -> MineState { state[n] ?? MineState() }
    static func url(_ n: String) -> URL { dir.appendingPathComponent(n) }
    static func isJSON(_ n: String) -> Bool { n.lowercased().hasSuffix(".json") }
    static func title(_ n: String) -> String {
        if let t = shared[n].data?.title, !t.isEmpty { return t }
        let s = (n as NSString).deletingPathExtension.replacingOccurrences(of: "-", with: " ").replacingOccurrences(of: "_", with: " ")
        return s.prefix(1).uppercased() + s.dropFirst()
    }
    /// Tệp thường mới tính: ống dẫn hay thư mục tên .json sẽ làm treo app.
    private static func stamp(_ n: String) -> Double? {
        var s = stat(); guard stat(url(n).path, &s) == 0, s.st_mode & S_IFMT == S_IFREG else { return nil }
        return Double(s.st_mtimespec.tv_sec) + Double(s.st_mtimespec.tv_nsec) / 1e9
    }
    private static func runs(_ n: String) -> Bool { FileManager.default.isExecutableFile(atPath: url(n).path) }

    /// Xem thư mục có gì. Không chạy tệp nào.
    func scan() {
        let all = (try? FileManager.default.contentsOfDirectory(atPath: Self.dir.path)) ?? []
        let l = all.filter { n in !n.hasPrefix(".") && Self.stamp(n) != nil && (Self.isJSON(n) || Self.scripts.contains((n as NSString).pathExtension.lowercased()) || Self.runs(n)) }.sorted()
        if l != files { files = l }
        for n in l where Self.isJSON(n) {
            guard let t = Self.stamp(n), read[n] != t else { continue }; read[n] = t
            let d = Self.head(Self.url(n)), m = MineData.read(d, json: true)
            put(n, MineState(data: m ?? self[n].data, error: m == nil ? "Tệp không phải JSON hợp lệ" : nil, at: Date()))
        }
    }
    /// Gọi vài giây một lần khi có thẻ tự nạp trên dock.
    func tick(_ names: [String]) {
        scan()
        for n in names where !Self.isJSON(n) {
            let e = (self[n].data?.every ?? 60).clamped(5, 86400)
            if Date().timeIntervalSince(ran[n] ?? .distantPast) >= e { run(n) }
        }
    }
    func refresh(_ n: String) { if Self.isJSON(n) { read[n] = nil; scan() } else { run(n) } }

    private func put(_ n: String, _ s: MineState) { if state[n] != s { state[n] = s } }
    private static func head(_ u: URL) -> Data {
        (try? FileHandle(forReadingFrom: u)).map(head) ?? Data()
    }
    private static func head(_ h: FileHandle) -> Data { defer { try? h.close() }; return (try? h.read(upToCount: limit)) ?? Data() }
    /// Thoát app thì dừng luôn các tệp đang chạy dở.
    func stop() { running.values.forEach { if $0.isRunning { $0.terminate() } } }
    private func run(_ n: String) {
        guard running[n] == nil else { return }; ran[n] = Date()
        func fail(_ t: String) { put(n, MineState(data: self[n].data, error: t, at: self[n].at)) }
        guard Self.stamp(n) != nil else { fail("Không thấy tệp \(n)"); return }
        guard Self.runs(n) else { fail("Tệp chưa có quyền chạy (chmod +x)"); return }
        exec(n, Self.url(n)) { d, e in
            if let d, let m = MineData.read(d, json: false) { self.put(n, MineState(data: m, error: nil, at: Date())) }
            else { fail(e ?? "Tệp không in ra dữ liệu đọc được") }
        }
    }
    /// Chạy một tệp rồi trả về thứ nó in ra, hoặc lý do hỏng. Gọi và trả lời đều ở luồng chính; mỗi khoá một lượt.
    func exec(_ key: String, _ u: URL, _ done: @escaping (Data?, String?) -> Void) {
        guard running[key] == nil else { return }
        // Ghi ra tệp tạm thay vì ống dẫn: tiến trình con còn sót lại không giữ app đợi mãi. Mở xong xoá tên tệp ngay nên không để lại rác.
        let fm = FileManager.default, base = fm.temporaryDirectory.appendingPathComponent("dock-mine-\(UUID().uuidString)"), o = base.appendingPathExtension("out"), e = base.appendingPathExtension("err")
        defer { try? fm.removeItem(at: o); try? fm.removeItem(at: e) }
        guard fm.createFile(atPath: o.path, contents: nil), fm.createFile(atPath: e.path, contents: nil), let ho = try? FileHandle(forWritingTo: o), let he = try? FileHandle(forWritingTo: e), let ro = try? FileHandle(forReadingFrom: o), let re = try? FileHandle(forReadingFrom: e) else { done(nil, "Không tạo được tệp tạm"); return }
        let p = Process(), h = NSHomeDirectory(); p.executableURL = u; p.currentDirectoryURL = u.deletingLastPathComponent()
        p.environment = ["HOME": h, "USER": NSUserName(), "LANG": "en_US.UTF-8", "TMPDIR": NSTemporaryDirectory(), "PATH": "\(h)/.local/bin:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"]
        p.standardInput = FileHandle.nullDevice; p.standardOutput = ho; p.standardError = he
        p.terminationHandler = { q in
            let d = Self.head(ro), err = String(decoding: Self.head(re), as: UTF8.self).split(whereSeparator: \.isNewline).last.map { String($0.prefix(200)) }
            let cut = q.terminationReason == .uncaughtSignal, ok = !cut && q.terminationStatus == 0
            DispatchQueue.main.async {
                self.running[key] = nil
                done(ok ? d : nil, ok ? nil : cut ? "Chạy quá \(Int(Self.patience)) giây hoặc bị ngắt" : err ?? "Tệp báo lỗi \(q.terminationStatus)")
            }
        }
        running[key] = p
        do { try p.run() } catch { running[key] = nil; done(nil, "Không chạy được, xem lại dòng #! đầu tệp"); return }
        try? ho.close(); try? he.close()
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + Self.patience) {
            guard p.isRunning else { return }; p.terminate()
            DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 2) { if p.isRunning { kill(p.processIdentifier, SIGKILL) } }
        }
    }

    func openFolder() { try? FileManager.default.createDirectory(at: Self.dir, withIntermediateDirectories: true); NSWorkspace.shared.open(Self.dir) }
    /// Chép các tệp mẫu trong gói app, không đè lên tệp đã có.
    func addSamples() {
        let fm = FileManager.default; try? fm.createDirectory(at: Self.dir, withIntermediateDirectories: true)
        guard let s = Bundle.main.resourceURL?.appendingPathComponent("widgets") else { return }
        for n in (try? fm.contentsOfDirectory(atPath: s.path)) ?? [] where !fm.fileExists(atPath: Self.url(n).path) { try? fm.copyItem(at: s.appendingPathComponent(n), to: Self.url(n)) }
        scan()
    }
}

/// Tên biểu tượng SF Symbols, hoặc một emoji.
struct MineIcon: Seen {
    var name: String?; var size: Double
    var seen: some View {
        if let n = name, NSImage(systemSymbolName: n, accessibilityDescription: nil) != nil { Image(systemName: n).font(.system(size: size, weight: .medium)) }
        else if let n = name, !n.isEmpty, n.count <= 2 { Text(n).font(.system(size: size)) }
        else { Image(systemName: "puzzlepiece.extension").font(.system(size: size, weight: .medium)) }
    }
}

extension WidgetTile {
    private func shade(_ d: MineData?) -> Color { d?.color.map { Color(hex: $0) } ?? (hot == .clear ? look.ink : hot) }

    @ViewBuilder func mine(_ n: String) -> some View {
        let s = Mine.shared[n], d = s.data, c = shade(d), bad = s.error != nil
        let value = d.map { $0.value.isEmpty ? Mine.title(n) : $0.value } ?? (bad ? "Lỗi" : Mine.title(n))
        let note = d.map { !$0.note.isEmpty ? $0.note : $0.value.isEmpty ? "" : Mine.title(n) } ?? (bad ? Mine.title(n) : Mine.isJSON(n) ? "" : "Chưa chạy")
        Group {
            if span == 1 {
                if let p = d?.progress {
                    ZStack { Ring(v: p, color: c, base: look.ink.opacity(0.18), w: 4 * k); Text(value).font(f(12, .semibold)).monospacedDigit().minimumScaleFactor(0.55).padding(.horizontal, 7 * k) }.frame(width: 43 * k, height: 43 * k)
                } else {
                    VStack(spacing: 2 * k) { MineIcon(name: d?.icon, size: 16 * k).foregroundStyle(c).frame(height: 19 * k); Text(value).font(f(12.5, .semibold)).monospacedDigit().minimumScaleFactor(0.6) }.padding(.horizontal, 4 * k)
                }
            } else {
                HStack(spacing: 8 * k) {
                    ZStack {
                        if let p = d?.progress { Ring(v: p, color: c, base: look.ink.opacity(0.18), w: 3.5 * k) }
                        MineIcon(name: d?.icon, size: (d?.progress == nil ? 19 : 13) * k).foregroundStyle(d?.progress == nil ? c : look.ink)
                    }.frame(width: 34 * k, height: 34 * k)
                    VStack(alignment: .leading, spacing: 1 * k) {
                        Text(value).font(f(span == 2 ? 13.5 : 16, .semibold)).monospacedDigit()
                        if !note.isEmpty { Text(note).font(f(11)).foregroundStyle(look.sub) }
                    }.minimumScaleFactor(0.7).frame(maxWidth: .infinity, alignment: .leading)
                    if span == 4, let r = d?.rows, !r.isEmpty {
                        Rectangle().fill(look.ink.opacity(0.16)).frame(width: 1, height: 32 * k)
                        VStack(spacing: 2 * k) { ForEach(Array(r.prefix(2).enumerated()), id: \.offset) { _, x in
                            HStack(spacing: 4 * k) { Text(x.label).foregroundStyle(look.sub).frame(maxWidth: .infinity, alignment: .leading); Text(x.value).fontWeight(.semibold).monospacedDigit() }.font(f(11))
                        } }.minimumScaleFactor(0.75).frame(maxWidth: .infinity)
                    }
                }.padding(.leading, 6 * k).padding(.trailing, 8 * k)
            }
        }
        .overlay(alignment: .topTrailing) { if bad { Image(systemName: "exclamationmark.circle.fill").font(.system(size: 10 * k)).foregroundStyle(Theme.rec).offset(x: span == 1 ? 3 * k : -3 * k, y: span == 1 ? -2 * k : 0) } }
    }
}

struct MinePanel: Seen {
    var name: String
    var seen: some View {
        let s = Mine.shared[name], d = s.data, tint = d?.color.map { Color(hex: $0) } ?? .accentColor
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                MineIcon(name: d?.icon, size: 18).foregroundStyle(tint)
                Text(Mine.title(name)).font(.system(size: 15, weight: .semibold)).lineLimit(1)
                Spacer(); if let u = d?.link { Button("Mở") { NSWorkspace.shared.open(u); Popup.shared.close() }.buttonStyle(Ghost(pad: 4)).font(.system(size: 12)).help(u.isFileURL ? u.path : u.absoluteString) }
            }
            if let d {
                if !d.value.isEmpty { Text(d.value).font(.system(size: 26, weight: .semibold)).monospacedDigit().lineLimit(2).minimumScaleFactor(0.5) }
                if !d.note.isEmpty { Text(d.note).font(.system(size: 13)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true) }
                if let p = d.progress { bar(p, tint) }
                if !d.rows.isEmpty { Divider(); ForEach(Array(d.rows.enumerated()), id: \.offset) { _, r in
                    VStack(spacing: 5) {
                        HStack { Text(r.label).foregroundStyle(Theme.dim).lineLimit(1); Spacer(); Text(r.value).fontWeight(.medium).monospacedDigit().lineLimit(1) }.font(.system(size: 13))
                        if let p = r.progress { bar(p, tint) }
                    }
                } }
            }
            if let e = s.error { Label(e, systemImage: "exclamationmark.circle.fill").font(.system(size: 12)).foregroundStyle(Theme.rec).fixedSize(horizontal: false, vertical: true) }
            HStack {
                Text(s.at.map { "Cập nhật lúc \(VN.time($0))" } ?? "Chưa có dữ liệu").font(.system(size: 11.5)).foregroundStyle(Theme.dim)
                Spacer(); Button { Mine.shared.refresh(name) } label: { Image(systemName: "arrow.clockwise").font(.system(size: 12, weight: .semibold)) }.buttonStyle(Ghost(pad: 5)).help("Làm mới").accessibilityLabel("Làm mới")
            }
        }.frame(width: 270)
    }
    private func bar(_ v: Double, _ c: Color) -> some View {
        GeometryReader { g in ZStack(alignment: .leading) { Capsule().fill(.primary.opacity(0.14)); if v > 0 { Capsule().fill(c).frame(width: max(6, g.size.width * v)) } } }.frame(height: 6)
    }
}
