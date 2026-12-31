import AppKit
import SwiftUI

// Hạn mức của các dịch vụ AI, chọn được dịch vụ nào hiện (`Config.quotas`). Dock Studio không đọc mã đăng nhập: nó hỏi chính công cụ dòng lệnh đã cài trên máy, công cụ đó tự dùng đăng nhập của mình.

struct QuotaWindow: Identifiable, Equatable {
    var name: String, used: Double, resets: Date?, raw = ""      // used: 0...100; raw: giờ làm mới không đọc được thì giữ nguyên chữ
    var id: String { name }
    /// Qua giờ làm mới thì con số cũ không còn đúng.
    func stale(_ now: Date) -> Bool { resets.map { $0 <= now } ?? false }
}

enum QuotaService: Hashable, Identifiable {
    case claude, codex, agy, copilot
    case custom(String)     // tên tệp trong thư mục `quota`, định dạng ở docs/TIEN-ICH-TU-NAP.md
    static let builtin: [QuotaService] = [.claude, .codex, .agy, .copilot]
    /// Những dịch vụ người dùng chọn, theo thứ tự hiện.
    static var chosen: [QuotaService] { Store.shared.config.quotas.compactMap(QuotaService.init(rawValue:)) }
    init?(rawValue s: String) {
        if s.hasPrefix("my:"), s.count > 3 { self = .custom(String(s.dropFirst(3))); return }
        guard let x = Self.builtin.first(where: { $0.rawValue == s }) else { return nil }; self = x
    }
    var rawValue: String { switch self { case .claude: "claude"; case .codex: "codex"; case .agy: "agy"; case .copilot: "copilot"; case .custom(let n): "my:" + n } }
    var id: String { rawValue }
    var title: String {
        switch self {
        case .claude: "Claude"; case .codex: "Codex"; case .agy: "Antigravity"; case .copilot: "Copilot"
        case .custom(let n): Quota.shared[self].title ?? { let s = (n as NSString).deletingPathExtension.replacingOccurrences(of: "-", with: " "); return s.prefix(1).uppercased() + s.dropFirst() }() }
    }
    /// Tên trên thẻ dock, nơi chật chỗ.
    var short: String { self == .agy ? "AGY" : title }
    private var hues: (dark: UInt32, light: UInt32) {
        switch self {
        case .claude: (0xF0906A, 0xC85A30); case .codex: (0x4FC3B0, 0x16806F); case .agy: (0x6FA8FF, 0x2F67C9); case .copilot: (0xB79CF5, 0x7A4FD0)
        case .custom: Quota.shared[self].color.map { ($0, $0) } ?? (0xE3BC55, 0x946C10) }
    }
    /// Màu thanh: đậm hơn trên nền sáng, đỏ khi sắp cạn. Giao diện kính theo sáng tối của máy.
    func bar(_ v: Double, _ t: Theme) -> Color {
        let light = t.scheme.map { $0 == .light } ?? (NSApp?.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .aqua)
        return v >= 90 ? Color(hex: light ? 0xD0342A : 0xFF5A4D) : Color(hex: light ? hues.light : hues.dark)
    }
    var tool: String { switch self { case .claude: "Claude Code"; case .codex: "Codex"; case .agy: "Antigravity CLI"; case .copilot: "omp"; case .custom(let n): n } }
    var page: URL? {
        switch self {
        case .claude: URL(string: "https://claude.ai/settings/usage"); case .codex: URL(string: "https://chatgpt.com/codex/settings/usage")
        case .copilot: URL(string: "https://github.com/settings/copilot"); case .agy: nil
        case .custom: Quota.shared[self].page }
    }
    /// Lệnh đăng nhập của chính công cụ đó.
    var login: String? { switch self { case .claude: "auth login"; case .codex, .agy: "login"; default: nil } }
    private var command: String { switch self { case .copilot: "omp"; default: rawValue } }
    /// App mở từ Finder không có PATH của terminal, nên phải tự tìm.
    var path: String? {
        if case .custom(let n) = self { let u = Quota.dir.appendingPathComponent(n).path; return FileManager.default.isExecutableFile(atPath: u) ? u : nil }
        let h = NSHomeDirectory(), dirs = ["\(h)/.local/bin", "/opt/homebrew/bin", "/usr/local/bin", "\(h)/.npm-global/bin", "\(h)/.bun/bin", "\(h)/.volta/bin", "\(h)/.claude/local"], fm = FileManager.default
        var all = dirs.map { "\($0)/\(command)" }
        let nvm = "\(h)/.nvm/versions/node"; all += ((try? fm.contentsOfDirectory(atPath: nvm)) ?? []).sorted { $0.compare($1, options: .numeric) == .orderedDescending }.map { "\(nvm)/\($0)/bin/\(command)" }
        if self == .codex { for a in ["/Applications", "\(h)/Applications"] { all += ["\(a)/ChatGPT.app/Contents/Resources/codex-cli/bin/codex", "\(a)/Codex.app/Contents/Resources/codex", "\(a)/ChatGPT.app/Contents/Resources/codex"] } }
        return all.first { var d: ObjCBool = false; return fm.isExecutableFile(atPath: $0) && fm.fileExists(atPath: $0, isDirectory: &d) && !d.boolValue }
    }
}

struct QuotaState: Equatable {
    enum Kind { case waiting, missing, signedOut, empty, failed, ok }
    var kind = Kind.waiting, windows: [QuotaWindow] = [], at = Date.distantPast
    var title: String?, color: UInt32?, page: URL?       // chỉ nguồn tự thêm mới có
    /// Cửa sổ sắp cạn nhất, để hiện trên dock.
    func tight(_ now: Date = Date()) -> QuotaWindow? { windows.filter { !$0.stale(now) }.max { $0.used < $1.used } }
}

@Observable final class Quota {
    static let shared = Quota()
    var state: [QuotaService: QuotaState] = [:]
    private(set) var files: [String] = []
    private var asking: Set<QuotaService> = []
    var busy: Bool { !asking.isEmpty }
    static let dir = Store.dir.appendingPathComponent("quota")
    @ObservationIgnored private var last = Date.distantPast
    @ObservationIgnored private let demo = ProcessInfo.processInfo.environment["BEN_QUOTA"]
    subscript(_ s: QuotaService) -> QuotaState { state[s] ?? QuotaState() }

    /// Gọi mỗi nửa phút khi thẻ đang ở trên dock. Hỏi mười phút một lần, hoặc ngay khi vừa tới giờ làm mới.
    func tick() {
        let now = Date(), due = QuotaService.chosen.map { self[$0] }.contains { $0.at < now.addingTimeInterval(-60) && $0.windows.contains { $0.stale(now) } }
        if now.timeIntervalSince(last) > 600 || due && now.timeIntervalSince(last) > 60 { refresh() }
    }
    func opened() { if Date().timeIntervalSince(last) > 60 { refresh() } }
    func refresh() { last = Date(); if demo != nil { sample(); return }; QuotaService.chosen.forEach(ask) }
    private func ask(_ s: QuotaService) {
        guard !asking.contains(s) else { return }; asking.insert(s)
        func got(_ r: QuotaState) {
            asking.remove(s)
            // Mất mạng một lúc thì giữ số cũ, chưa quá một giờ.
            if r.kind == .failed, let o = state[s], o.kind == .ok, Date().timeIntervalSince(o.at) < 3600 { return }
            state[s] = r
        }
        if case .custom = s {
            guard let x = s.path else { got(.init(kind: .missing, at: Date())); return }
            Mine.shared.exec("quota/" + x, URL(fileURLWithPath: x)) { d, _ in got(d.flatMap { Self.readCustom($0) } ?? .init(kind: .failed, at: Date())) }
            return
        }
        DispatchQueue.global(qos: .utility).async {
            let r = switch s { case .claude: Self.claude(); case .codex: Self.codex(); case .agy: Self.agy(); default: Self.copilot() }
            DispatchQueue.main.async { got(r) }
        }
    }

    // MARK: Chọn dịch vụ

    /// Xem thư mục nguồn tự thêm. Không chạy tệp nào.
    func scan() {
        let l = ((try? FileManager.default.contentsOfDirectory(atPath: Self.dir.path)) ?? []).filter { n in
            var d: ObjCBool = false; let p = Self.dir.appendingPathComponent(n).path
            return !n.hasPrefix(".") && FileManager.default.fileExists(atPath: p, isDirectory: &d) && !d.boolValue && FileManager.default.isExecutableFile(atPath: p) }.sorted()
        if l != files { files = l }
    }
    /// Đang chọn đứng trước, rồi tới phần còn lại.
    var options: [QuotaService] { let c = QuotaService.chosen; return c + (QuotaService.builtin + files.map { .custom($0) }).filter { !c.contains($0) } }
    func toggle(_ s: QuotaService) {
        var l = QuotaService.chosen
        if let i = l.firstIndex(of: s) { guard l.count > 1 else { return }; l.remove(at: i) } else { l.append(s) }
        Store.shared.config.quotas = l.map(\.rawValue); if l.contains(s), demo == nil { ask(s) }
    }
    func raise(_ s: QuotaService) {
        var l = QuotaService.chosen; guard let i = l.firstIndex(of: s), i > 0 else { return }
        l.swapAt(i, i - 1); Store.shared.config.quotas = l.map(\.rawValue)
    }
    func openFolder() { try? FileManager.default.createDirectory(at: Self.dir, withIntermediateDirectories: true); NSWorkspace.shared.open(Self.dir) }
    func sample() {
        let n = Date()
        state = [.claude: .init(kind: .ok, windows: [.init(name: "Phiên 5 giờ", used: 42, resets: n + 7900), .init(name: "Tuần này", used: 18, resets: n + 320_000)], at: n),
                 .codex: .init(kind: .ok, windows: [.init(name: "Phiên 5 giờ", used: 67, resets: n + 3900), .init(name: "Tuần này", used: 31, resets: n + 210_000)], at: n),
                 .agy: .init(kind: .ok, windows: [.init(name: "Phiên 5 giờ", used: 12, resets: n + 9000), .init(name: "Tuần này", used: 46, resets: n + 190_000)], at: n),
                 .copilot: .init(kind: .ok, windows: [.init(name: "AI Credits tháng này", used: 25, resets: n + 900_000)], at: n)]
    }

    // MARK: Hỏi công cụ

    private static func start(_ path: String, _ args: [String]) -> (p: Process, i: FileHandle, o: FileHandle)? {
        let p = Process(), i = Pipe(), o = Pipe(), h = NSHomeDirectory(); p.executableURL = URL(fileURLWithPath: path); p.arguments = args
        let dir = Store.dir.appendingPathComponent("han-muc"); try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true); p.currentDirectoryURL = dir
        p.environment = ["HOME": h, "USER": NSUserName(), "LANG": "en_US.UTF-8", "TERM": "dumb", "TMPDIR": NSTemporaryDirectory(), "PATH": "\((path as NSString).deletingLastPathComponent):\(h)/.local/bin:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin"]
        p.standardInput = i; p.standardOutput = o; p.standardError = FileHandle.nullDevice
        _ = fcntl(i.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)
        guard (try? p.run()) != nil else { return nil }
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 25) { if p.isRunning { p.terminate() } }
        return (p, i.fileHandleForWriting, o.fileHandleForReading)
    }
    private static func run(_ path: String, _ args: [String]) -> Data? {
        guard let r = start(path, args) else { return nil }
        try? r.i.close(); let d = try? r.o.readToEnd(); r.p.waitUntilExit(); return d
    }

    /// `claude -p /usage` là lệnh nội bộ, không gửi câu nào cho mô hình nên không tốn hạn mức.
    private static func claude() -> QuotaState {
        guard let x = QuotaService.claude.path else { return .init(kind: .missing, at: Date()) }
        guard let d = run(x, ["-p", "/usage", "--output-format", "json", "--setting-sources", "", "--strict-mcp-config", "--no-session-persistence"]),
              let t = resultText(d) else { return .init(kind: .failed, at: Date()) }
        let w = readClaude(t); if !w.isEmpty { return .init(kind: .ok, windows: w, at: Date()) }
        let a = run(x, ["auth", "status", "--json"]).flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
        return .init(kind: a?["loggedIn"] as? Bool == false ? .signedOut : .empty, at: Date())
    }
    /// Có bản trả về một khối, có bản trả về danh sách mà khối kết quả nằm cuối.
    static func resultText(_ d: Data) -> String? {
        let j = try? JSONSerialization.jsonObject(with: d)
        return ((j as? [String: Any]) ?? (j as? [[String: Any]])?.last { $0["type"] as? String == "result" })?["result"] as? String
    }
    /// Các dòng dạng "Current session: 12% used · resets 3pm (Asia/Saigon)".
    static func readClaude(_ t: String, now: Date = Date()) -> [QuotaWindow] {
        var out: [QuotaWindow] = []
        let lines = t.split(whereSeparator: \.isNewline).map(String.init)
        for (n, l) in lines.enumerated() {
            guard let r = l.range(of: #"([0-9]+(\.[0-9]+)?)% used"#, options: .regularExpression), let v = Double(l[r].dropLast(6)) else { continue }
            var head = String(l[..<r.lowerBound]); if !head.contains("Current"), n > 0 { head = lines[n - 1] }       // có bản in tên và số ở hai dòng
            let name: String
            if head.contains("Current session") { name = "Phiên 5 giờ" }
            else if head.contains("Current week") {
                let q = head.range(of: #"\(([^)]*)\)"#, options: .regularExpression).map { String(head[$0].dropFirst().dropLast()) } ?? "all models"
                name = q == "all models" ? "Tuần này" : "Tuần này, " + q.replacingOccurrences(of: " only", with: "")
            } else { continue }
            var tail = String(l[r.upperBound...]); if !tail.contains("eset"), n + 1 < lines.count, lines[n + 1].contains("eset") { tail = lines[n + 1] }
            let raw = tail.range(of: #"[Rr]esets?\s+(at\s+)?"#, options: .regularExpression).map { String(tail[$0.upperBound...]).trimmingCharacters(in: .whitespaces) } ?? ""
            if !out.contains(where: { $0.name == name }) { out.append(.init(name: name, used: min(100, v), resets: when(raw, now), raw: raw)) }
        }
        return out
    }
    /// "3pm (Asia/Saigon)", "Jan 3 at 3:30pm (Asia/Saigon)".
    static func when(_ s: String, _ now: Date) -> Date? {
        guard let m = try? NSRegularExpression(pattern: #"^(?:([A-Z][a-z]{2})[a-z]* (\d{1,2})(?:, \d{4})?(?:,? at|,)? )?(\d{1,2})(?::(\d{2}))? ?([ap]m)(?: \(([^)]+)\))?"#).firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) else { return nil }
        func g(_ i: Int) -> String? { Range(m.range(at: i), in: s).map { String(s[$0]) } }
        var c = Calendar(identifier: .gregorian); if let z = g(6), let tz = TimeZone(identifier: z) { c.timeZone = tz }
        guard let h0 = g(3).flatMap(Int.init) else { return nil }
        let h = h0 % 12 + (g(5) == "pm" ? 12 : 0), mi = g(4).flatMap(Int.init) ?? 0
        guard let mo = g(1) else { return c.nextDate(after: now, matching: DateComponents(hour: h, minute: mi), matchingPolicy: .nextTime) }
        guard let k = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"].firstIndex(of: mo), let day = g(2).flatMap(Int.init) else { return nil }
        return c.nextDate(after: now.addingTimeInterval(-3600), matching: DateComponents(month: k + 1, day: day, hour: h, minute: mi), matchingPolicy: .nextTime)
    }

    /// `codex app-server` nói chuyện bằng JSON từng dòng. Chỉ gọi hai lệnh: chào, và đọc hạn mức.
    private static func codex() -> QuotaState {
        guard let x = QuotaService.codex.path else { return .init(kind: .missing, at: Date()) }
        guard let r = start(x, ["app-server"]) else { return .init(kind: .failed, at: Date()) }
        defer { try? r.i.close(); DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 2) { if r.p.isRunning { r.p.terminate() } } }
        func send(_ o: [String: Any]) { if let d = try? JSONSerialization.data(withJSONObject: o) { try? r.i.write(contentsOf: d + Data([10])) } }
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1"
        send(["id": 1, "method": "initialize", "params": ["clientInfo": ["name": "dock_studio", "title": "Dock Studio", "version": v]]])
        var buf = Data()
        while true {
            let d = r.o.availableData; if d.isEmpty { return .init(kind: .failed, at: Date()) }; buf += d
            while let n = buf.firstIndex(of: 10) {
                let line = buf[buf.startIndex..<n]; buf = Data(buf[(n + 1)...])
                guard let j = try? JSONSerialization.jsonObject(with: line) as? [String: Any], let id = j["id"] as? Int, j["method"] == nil else { continue }
                if id == 1 { send(["method": "initialized"]); send(["id": 2, "method": "account/rateLimits/read", "params": ["excludeResetCreditDetails": true]]) }
                else if id == 2, (j["error"] as? [String: Any])?["message"].map({ "\($0)".contains("invalid type") }) == true { send(["id": 3, "method": "account/rateLimits/read"]) }      // bản cũ không nhận tham số
                else if id == 2 || id == 3 { return readCodex(j) }
            }
        }
    }
    static func readCodex(_ j: [String: Any]) -> QuotaState {
        if let e = j["error"] as? [String: Any] { let m = (e["message"] as? String ?? "").lowercased(); return .init(kind: m.contains("auth") || m.contains("log") || m.contains("sign") ? .signedOut : .failed, at: Date()) }
        let l = (j["result"] as? [String: Any])?["rateLimits"] as? [String: Any]
        let w = ["primary", "secondary"].compactMap { k -> QuotaWindow? in
            guard let q = l?[k] as? [String: Any], let u = (q["usedPercent"] as? NSNumber)?.doubleValue else { return nil }
            return .init(name: span((q["windowDurationMins"] as? NSNumber)?.intValue), used: u.clamped(0, 100), resets: (q["resetsAt"] as? NSNumber).map { Date(timeIntervalSince1970: $0.doubleValue) })
        }
        return .init(kind: w.isEmpty ? .empty : .ok, windows: w, at: Date())
    }
    static func span(_ m: Int?) -> String {
        guard let m, m > 0 else { return "Hạn mức" }
        return m == 10080 ? "Tuần này" : m < 1440 ? "Phiên \(max(1, m / 60)) giờ"  : "Trong \(m / 1440) ngày"
    }

    /// `agy usage` in mỗi dòng: nhóm mô hình, tên hạn mức, phần trăm còn lại, giờ làm mới, cách nhau bằng dấu tab.
    private static func agy() -> QuotaState {
        guard let x = QuotaService.agy.path else { return .init(kind: .missing, at: Date()) }
        guard let d = run(x, ["usage"]) else { return .init(kind: .failed, at: Date()) }
        let w = readAgy(String(decoding: d, as: UTF8.self)); return .init(kind: w.isEmpty ? .failed : .ok, windows: w, at: Date())
    }
    static func readAgy(_ t: String) -> [QuotaWindow] {
        let l = t.split(whereSeparator: \.isNewline).map { $0.split(separator: "\t", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) } }
            .filter { $0.count >= 3 && $0[1].hasSuffix("Remaining") && $0[2].hasSuffix("%") }
        let many = Set(l.map { $0[0] }).count > 1; var out: [QuotaWindow] = []
        for r in l {
            guard let left = Double(r[2].dropLast()) else { continue }
            let n = r[1].contains("Five Hour") ? "Phiên 5 giờ" : r[1].contains("Weekly") ? "Tuần này" : r[1].replacingOccurrences(of: " Limit Remaining", with: ""), name = many ? "\(n), \(r[0])" : n
            if !out.contains(where: { $0.name == name }) { out.append(.init(name: name, used: (100 - left).clamped(0, 100), resets: r.count > 3 ? date(r[3]) : nil)) }
        }
        return out.sorted { $0.name.hasPrefix("Phiên") && !$1.name.hasPrefix("Phiên") }
    }
    /// Copilot không có lệnh xem hạn mức, nên hỏi qua `omp usage`.
    private static func copilot() -> QuotaState {
        guard let x = QuotaService.copilot.path else { return .init(kind: .missing, at: Date()) }
        guard let d = run(x, ["usage", "--json", "--provider", "github-copilot"]), let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { return .init(kind: .failed, at: Date()) }
        return readOmp(j, "github-copilot")
    }
    static func readOmp(_ j: [String: Any], _ provider: String) -> QuotaState {
        let r = ((j["reports"] as? [[String: Any]]) ?? []).filter { $0["provider"] as? String == provider }; var w: [QuotaWindow] = []
        for l in r.flatMap({ $0["limits"] as? [[String: Any]] ?? [] }) {
            guard let u = ((l["amount"] as? [String: Any])?["usedFraction"] as? NSNumber)?.doubleValue else { continue }
            let z = l["window"] as? [String: Any], base = (l["label"] as? String ?? "Hạn mức") + (z?["id"] as? String == "monthly" ? " tháng này" : "")
            var name = base, n = 2; while w.contains(where: { $0.name == name }) { name = "\(base) (\(n))"; n += 1 }
            w.append(.init(name: name, used: (u * 100).clamped(0, 100), resets: (z?["resetsAt"] as? NSNumber).map { Date(timeIntervalSince1970: $0.doubleValue / 1000) }))
        }
        return .init(kind: r.isEmpty ? .signedOut : w.isEmpty ? .empty : .ok, windows: w, at: Date())
    }
    /// Nguồn tự thêm: {"title", "color", "page", "windows": [{"name", "used", "resets"}]}
    static func readCustom(_ d: Data) -> QuotaState? {
        guard let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any], let l = j["windows"] as? [[String: Any]] else { return nil }
        var w: [QuotaWindow] = []
        for (i, x) in l.prefix(6).enumerated() {
            guard let u = (x["used"] as? NSNumber)?.doubleValue else { continue }
            let n = (x["name"] as? String).map { String($0.prefix(60)) } ?? "Hạn mức \(i + 1)"
            if !w.contains(where: { $0.name == n }) { w.append(.init(name: n, used: u.clamped(0, 100), resets: (x["resets"] as? NSNumber).map { Date(timeIntervalSince1970: $0.doubleValue) } ?? (x["resets"] as? String).flatMap(date))) }
        }
        let m = MineData(j), p = (j["page"] as? String).flatMap(URL.init(string:)).flatMap { ["http", "https"].contains($0.scheme?.lowercased() ?? "") ? $0 : nil }
        return .init(kind: w.isEmpty ? .empty : .ok, windows: w, at: Date(), title: m.title, color: m.color, page: p)
    }
    private static func date(_ s: String) -> Date? {
        let f = ISO8601DateFormatter(); if let d = f.date(from: s) { return d }
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]; return f.date(from: s)
    }

    /// Mở Terminal với lệnh đăng nhập của chính công cụ đó. Người dùng tự đăng nhập trong đấy.
    static func signIn(_ s: QuotaService) {
        guard let x = s.path, let c = s.login else { return }
        let u = FileManager.default.temporaryDirectory.appendingPathComponent("dang-nhap-\(s.rawValue).command"), q = x.replacingOccurrences(of: "'", with: "'\\''")
        try? "#!/bin/zsh\nclear\n'\(q)' \(c)\n".write(to: u, atomically: true, encoding: .utf8)
        try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: u.path); NSWorkspace.shared.open(u)
    }
    static func left(_ d: Date?, _ now: Date = Date(), short: Bool = false) -> String {
        guard let d else { return "" }; let m = Int((d.timeIntervalSince(now) / 60).rounded(.up))
        return m <= 0 ? "đang làm mới" : m < 60 ? "\(m) phút" : m < 48 * 60 ? "\(m / 60) giờ" + (!short && m < 600 && m % 60 > 0 ? " \(m % 60) phút" : "") : "\(m / 1440) ngày"
    }
}

// MARK: - Thẻ trên dock

extension WidgetTile {
    private func tone(_ s: QuotaService, _ v: Double) -> Color { hot == .clear ? look.ink.opacity([1, 0.6, 0.8, 0.45][(QuotaService.chosen.firstIndex(of: s) ?? 0) % 4]) : s.bar(v, theme) }
    private func percent(_ w: QuotaWindow?) -> String { w.map { "\(Int($0.used.rounded()))" } ?? "--" }
    private func dial(_ s: QuotaService, _ w: QuotaWindow?) -> some View {
        ZStack {
            Ring(v: (w?.used ?? 0) / 100, color: tone(s, w?.used ?? 0).opacity(w == nil ? 0 : 1), base: look.ink.opacity(0.18), w: 4 * k)
            VStack(spacing: -1 * k) { Text(percent(w)).font(f(12.5, .semibold)).monospacedDigit(); Text(s.short).font(f(7.5, .semibold)).foregroundStyle(look.sub).minimumScaleFactor(0.7).frame(maxWidth: 33 * k) }
        }.frame(width: 44 * k, height: 44 * k)
    }
    private func line(_ v: Double, _ c: Color) -> some View {
        GeometryReader { g in ZStack(alignment: .leading) { Capsule().fill(look.ink.opacity(0.18)); if v > 0 { Capsule().fill(c).frame(width: max(g.size.height, g.size.width * (v / 100).clamped(0, 1))) } } }.frame(height: 5 * k)
    }
    @ViewBuilder var quota: some View {
        TimelineView(.everyMinute) { t in
            let q = Quota.shared, all = QuotaService.chosen.prefix(span == 2 ? 2 : 3).map { ($0, q[$0].tight(t.date)) }, three = all.count > 2
            switch span {
            case 1:
                ZStack {
                    ForEach(Array(all.enumerated()), id: \.offset) { i, x in
                        Ring(v: (x.1?.used ?? 0) / 100, color: tone(x.0, x.1?.used ?? 0).opacity(x.1 == nil ? 0 : 1), base: look.ink.opacity(0.18), w: 5 * k).padding(Double(i) * 7 * k)
                    }
                }.frame(width: 42 * k, height: 42 * k)
            case 2: HStack(spacing: 0) { ForEach(all, id: \.0) { dial($0.0, $0.1).frame(maxWidth: .infinity) } }.padding(.horizontal, 4 * k)
            case 3:
                VStack(spacing: (three ? 1.5 : 7) * k) { ForEach(all, id: \.0) { s, w in
                    HStack(spacing: 7 * k) {
                        Text(s.short).font(f(three ? 10.5 : 11.5, .semibold)).minimumScaleFactor(0.7).frame(width: 42 * k, alignment: .leading)
                        line(w?.used ?? 0, tone(s, w?.used ?? 0))
                        Text(w == nil ? "--" : percent(w) + "%").font(f(three ? 10.5 : 11.5, .semibold)).monospacedDigit().frame(width: 34 * k, alignment: .trailing)
                    }
                } }.padding(.horizontal, 11 * k)
            default:
                HStack(spacing: (three ? 10 : 14) * k) { ForEach(all, id: \.0) { s, w in
                    VStack(alignment: .leading, spacing: 4 * k) {
                        HStack(spacing: 3 * k) { Text(s.short).minimumScaleFactor(0.7); Spacer(minLength: 0); Text(w == nil ? "--" : percent(w) + "%").monospacedDigit().fixedSize() }.font(f(three ? 11 : 12, .semibold))
                        line(w?.used ?? 0, tone(s, w?.used ?? 0))
                        Text(w.map { $0.resets == nil ? $0.name : (three ? "" : "Còn ") + Quota.left($0.resets, t.date, short: three) } ?? note(q[s].kind)).font(f(10)).foregroundStyle(look.sub).minimumScaleFactor(0.8)
                    }.frame(maxWidth: .infinity)
                } }.padding(.horizontal, 11 * k)
            }
        }
    }
    private func note(_ s: QuotaState.Kind) -> String { switch s { case .waiting: "Đang hỏi"; case .missing: "Chưa cài"; case .signedOut: "Chưa đăng nhập"; case .empty, .ok: "Chưa có số"; case .failed: "Không hỏi được" } }
}

// MARK: - Bảng

struct QuotaPanel: Seen {
    @State private var picking = false
    var seen: some View { if picking { picker } else { numbers } }
    private var picker: some View {
        let q = Quota.shared, on = QuotaService.chosen
        return VStack(alignment: .leading, spacing: 12) {
            HStack { Text("Chọn dịch vụ").font(.system(size: 15, weight: .semibold)); Spacer(); Button("Xong") { picking = false }.buttonStyle(Ghost(pad: 4)).font(.system(size: 12)) }
            ForEach(q.options) { s in
                HStack(spacing: 8) {
                    Toggle(isOn: Binding(get: { on.contains(s) }, set: { _ in q.toggle(s) })) { VStack(alignment: .leading, spacing: 1) { Text(s.title).font(.system(size: 13, weight: .medium)); Text(s.path == nil ? "Máy này chưa có \(s.tool)" : "Hỏi qua \(s.tool)").font(.system(size: 11)).foregroundStyle(Theme.dim) }.lineLimit(1) }
                        .toggleStyle(.checkbox).disabled(on == [s])
                    Spacer(minLength: 0)
                    if let i = on.firstIndex(of: s), i > 0 { Button { q.raise(s) } label: { Image(systemName: "arrow.up").font(.system(size: 11, weight: .semibold)) }.buttonStyle(Ghost(pad: 5)).help("Đưa lên trước").accessibilityLabel("Đưa \(s.title) lên trước") }
                }
            }
            Text("Thẻ trên dock hiện hai hoặc ba dịch vụ đầu, tuỳ cỡ. Dịch vụ khác thì thêm bằng một script trong thư mục.").font(.system(size: 11.5)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true)
            Button("Mở thư mục script") { q.openFolder(); Popup.shared.close() }.controlSize(.small)
        }.frame(width: 290).onAppear { q.scan() }
    }
    private var numbers: some View {
        let q = Quota.shared, all = QuotaService.chosen
        return VStack(alignment: .leading, spacing: 16) {
            ForEach(all) { s in
                let x = q[s]
                VStack(alignment: .leading, spacing: 11) {
                    HStack { Text(s.title).font(.system(size: 15, weight: .semibold)); Spacer(); if let u = s.page { Button("Xem trên web") { NSWorkspace.shared.open(u); Popup.shared.close() }.buttonStyle(Ghost(pad: 4)).font(.system(size: 12)) } }
                    if x.windows.isEmpty { empty(s, x.kind) } else { ForEach(x.windows) { row($0, s) } }
                }
                if s != all.last { Divider() }
            }
            HStack {
                Text(q.busy ? "Đang hỏi…" : all.map({ q[$0].at }).filter({ $0 > .distantPast }).max().map { "Cập nhật lúc \(VN.time($0))" } ?? "").font(.system(size: 11.5)).foregroundStyle(Theme.dim)
                Spacer(); Button { picking = true } label: { Image(systemName: "slider.horizontal.3").font(.system(size: 12, weight: .semibold)) }.buttonStyle(Ghost(pad: 5)).help("Chọn dịch vụ").accessibilityLabel("Chọn dịch vụ")
                Button { q.refresh() } label: { Image(systemName: "arrow.clockwise").font(.system(size: 12, weight: .semibold)) }.buttonStyle(Ghost(pad: 5)).disabled(q.busy).help("Hỏi lại").accessibilityLabel("Hỏi lại")
            }
        }.frame(width: 290).onAppear { q.opened() }
    }
    private func row(_ w: QuotaWindow, _ s: QuotaService) -> some View {
        TimelineView(.everyMinute) { t in
            let old = w.stale(t.date), v = old ? 0 : w.used
            VStack(spacing: 5) {
                HStack { Text(w.name).font(.system(size: 13, weight: .medium)); Spacer(); Text(old ? "Vừa làm mới" : "Đã dùng \(Int(v.rounded()))%").font(.system(size: 12.5)).monospacedDigit() }
                GeometryReader { g in ZStack(alignment: .leading) { Capsule().fill(.primary.opacity(0.14)); if v > 0 { Capsule().fill(s.bar(v, Store.shared.theme)).frame(width: max(6, g.size.width * v / 100)) } } }.frame(height: 6)
                if !old { Text(w.resets.map { "Làm mới \(day($0, t.date)), còn \(Quota.left($0, t.date))" } ?? (w.raw.isEmpty ? "" : "Làm mới: \(w.raw)")).font(.system(size: 11.5)).foregroundStyle(Theme.dim).frame(maxWidth: .infinity, alignment: .leading) }
            }
        }
    }
    private func day(_ d: Date, _ now: Date) -> String { let c = Calendar.current, x = c.dateComponents([.day, .month], from: d); return c.isDate(d, inSameDayAs: now) ? "lúc \(VN.time(d))" : "\(VN.time(d)) ngày \(x.day!)/\(x.month!)" }
    @ViewBuilder private func empty(_ s: QuotaService, _ k: QuotaState.Kind) -> some View {
        let t = switch k {
        case .waiting: "Đang hỏi \(s.tool)…"
        case .missing: if case .custom(let n) = s { "Không thấy tệp \(n) trong thư mục quota, hoặc tệp chưa có quyền chạy (chmod +x)." } else { s != .codex ? "Máy này chưa cài \(s.tool). Số hạn mức lấy qua công cụ đó." : "Máy này chưa có Codex hoặc app ChatGPT. Số hạn mức lấy qua công cụ đó." }
        case .signedOut: s == .claude ? "Claude Code trên máy này chưa đăng nhập. App Claude dùng đăng nhập riêng, nên cần đăng nhập thêm một lần trong Terminal." : s == .copilot ? "Chưa có tài khoản GitHub Copilot nào trong omp. Đăng nhập Copilot trong omp trước." : "\(s.tool) trên máy này chưa đăng nhập."
        case .empty, .ok: "Tài khoản này không có hạn mức theo phiên hoặc theo tuần để hiện."
        case .failed: "Chưa hỏi được \(s.tool). Dock Studio sẽ thử lại sau." }
        Text(t).font(.system(size: 13)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true)
        if k == .signedOut, s.login != nil { Button("Đăng nhập trong Terminal") { Quota.signIn(s); Popup.shared.close() } }
    }
}
