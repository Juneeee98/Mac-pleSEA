import SwiftUI
import AppKit
import CryptoKit

// MARK: - Steps

enum SetupStep: Int, CaseIterable, Identifiable {
    case nexonLauncher, download, install, launchArgs, gameApp
    var id: Int { rawValue }
    var title: String {
        switch self {
        case .nexonLauncher: return "Nexon's Mac launcher"
        case .download: return "Download MapleSEA"
        case .install: return "Install MapleSEA"
        case .launchArgs: return "Point the wrapper at MapleSEA"
        case .gameApp: return "Add the game app"
        }
    }
    var detail: String {
        switch self {
        case .nexonLauncher: return "From Nexon's update server, signature checked"
        case .download: return "Full client from the official mirror, MD5 checked"
        case .install: return "Silent install into Nexon's Wine, then the latest minor patch"
        case .launchArgs: return "A locked launch file so the wrapper starts MapleSEA"
        case .gameApp: return "MapleStory.app in Applications"
        }
    }
}

struct ClientFile: Sendable {
    let url: URL
    let md5: String
    var name: String { url.lastPathComponent }
}

struct ClientRelease: Sendable {
    let version: String          // folder name on the mirror, like "v255"
    let files: [ClientFile]      // setup.exe first, then setup-N.bin in order
    let patch: ClientFile?       // the minor patch MapleStory.exe, when the page lists one
}

enum SetupError: Error { case failed(String) }

// MARK: - Installer

/// Runs every remaining setup step in order with one click
@MainActor
final class Onboarding: ObservableObject {
    @Published var running = false
    @Published var active: SetupStep? = nil
    @Published var progress: Double? = nil          // nil means working without a known fraction
    @Published var progressText = ""
    @Published var failure: String? = nil
    @Published var neededGB: Int? = nil
    @Published var freeGB: Int = 0

    nonisolated static let pageURL = URL(string: "https://www.maplesea.com/download/gameclient")!
    nonisolated static let feedURL = URL(string: "https://download2.nexon.net/gms/mac/live/maplestory.xml")!
    /// Nexon's Sparkle signing key, from the launcher's Info.plist (SUPublicEDKey)
    nonisolated static let nexonKey = "RJhSXduqS7gX+Bteenokx0IptjJSXyvvrKRHTiilbwE="
    nonisolated static let installDir = "C:\\Program Files (x86)\\Wizet\\MapleStorySEA"

    init() {
        // Lets the README screenshot show a download in progress
        if ProcessInfo.processInfo.environment["MACPLESEA_PREVIEW_PROGRESS"] != nil {
            running = true; active = .download; progress = 0.37; neededGB = 165; freeGB = 189
            progressText = "File 15 of 40 · 29.6 GB of 80.2 GB · 42 MB/s"
        }
    }

    nonisolated var cacheDir: String {
        FileManager.default.homeDirectoryForCurrentUser.path + "/Library/Caches/Mac-pleSEA/client"
    }

    func refreshDisk() {
        let attrs = try? URL(fileURLWithPath: NSHomeDirectory())
            .resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        freeGB = Int((attrs?.volumeAvailableCapacityForImportantUsage ?? 0) / 1_000_000_000)
    }

    func installEverything(_ model: LauncherModel) {
        guard !running else { return }
        running = true; failure = nil
        Task {
            do {
                for step in SetupStep.allCases where !model.done.contains(step) {
                    active = step; progress = nil; progressText = ""
                    try await run(step, model)
                    model.refreshSetup()
                }
                // A Metal layer ready to go, so the first launch is already the faster one
                if !model.dxmtPresent { active = nil; progressText = "Getting DXMT"; model.downloadDXMT() }
            } catch SetupError.failed(let message) {
                failure = message
            } catch {
                failure = error.localizedDescription
            }
            active = nil; progress = nil; running = false
            model.refresh()
        }
    }

    private func run(_ step: SetupStep, _ model: LauncherModel) async throws {
        switch step {
        case .nexonLauncher: try await installNexonLauncher(model)
        case .download: try await downloadClient()
        case .install: try await installClient(model)
        case .launchArgs:
            if let message = await Task.detached(operation: { model.writeLaunchArgs() }).value { throw SetupError.failed(message) }
        case .gameApp:
            let r = await sh("/usr/bin/ditto", [model.wrapper + "/MapleStory.app", model.gameApp])
            if r.status != 0 { throw SetupError.failed("Could not copy MapleStory.app to Applications") }
        }
    }

    // MARK: Nexon launcher

    private func installNexonLauncher(_ model: LauncherModel) async throws {
        if !FileManager.default.fileExists(atPath: model.nexonApp) {
            progressText = "Reading Nexon's update feed"
            let (url, sig) = try await Self.fetchNexonFeed()
            let zip = cacheDir + "/" + url.lastPathComponent
            try await curl(url, to: zip, expected: nil, label: "Nexon launcher")
            progressText = "Checking Nexon's signature"
            let ok = await Task.detached { Self.verifyNexon(zip, sig) }.value
            guard ok else { throw SetupError.failed("Nexon's launcher download failed its signature check") }
            progressText = "Installing to Applications"
            let r = await sh("/usr/bin/ditto", ["-x", "-k", zip, "/Applications"])
            guard r.status == 0 else { throw SetupError.failed("Could not install the launcher to Applications") }
            try? FileManager.default.removeItem(atPath: zip)
        }
        // Nexon's Wine creates its bottle on first use, the same way the game's own launch script does
        progressText = "Preparing Nexon's Wine"
        _ = await sh(model.wineBin, ["--bottle", "default", "--wait-children", "winepath", "C:\\"])
        guard FileManager.default.fileExists(atPath: model.bottle + "/drive_c") else {
            throw SetupError.failed("Nexon's Wine did not create its bottle. Open the MapleStory Launcher once, then try again")
        }
    }

    nonisolated static func verifyNexon(_ path: String, _ sig: Data) -> Bool {
        guard let key = Data(base64Encoded: nexonKey),
              let pub = try? Curve25519.Signing.PublicKey(rawRepresentation: key),
              let data = FileManager.default.contents(atPath: path) else { return false }
        return pub.isValidSignature(sig, for: data)
    }

    nonisolated static func fetchNexonFeed() async throws -> (URL, Data) {
        let (feed, _) = try await URLSession.shared.data(from: feedURL)
        let xml = String(decoding: feed, as: UTF8.self)
        guard let m = xml.firstMatch(of: /<enclosure url="([^"]+\.zip)"[^>]*sparkle:edSignature="([^"]+)"/),
              let url = URL(string: String(m.1)), let sig = Data(base64Encoded: String(m.2)) else {
            throw SetupError.failed("Could not read Nexon's update feed")
        }
        return (url, sig)
    }

    // MARK: Client download

    nonisolated static func fetchRelease() async throws -> ClientRelease {
        let (data, _) = try await URLSession.shared.data(from: pageURL)
        let html = String(decoding: data, as: UTF8.self)
        var files: [ClientFile] = []
        var patch: ClientFile? = nil
        var version = ""
        // Each table row on the page holds one file: its MD5 and its link
        for row in html.components(separatedBy: "<tr").dropFirst() {
            guard let md5 = row.firstMatch(of: /\b([A-Fa-f0-9]{32})\b/)?.1,
                  let href = row.firstMatch(of: /href="(https:\/\/download-maple\.playpark\.net\/[^"]+)"/)?.1,
                  let url = URL(string: String(href)) else { continue }
            let file = ClientFile(url: url, md5: md5.lowercased())
            if let v = String(href).firstMatch(of: /\/full-client\/(v[0-9.]+)\/(setup\.exe|setup-[0-9]+\.bin)$/) {
                version = String(v.1)
                files.append(file)
            } else if String(href).firstMatch(of: /\/manual\/v[0-9.]+\/MapleStory\.exe$/) != nil {
                patch = file
            }
        }
        func order(_ f: ClientFile) -> Int {
            f.name == "setup.exe" ? 0 : Int(f.name.filter(\.isNumber)) ?? 999
        }
        files.sort { order($0) < order($1) }
        guard files.first?.name == "setup.exe", files.count > 1 else {
            throw SetupError.failed("Could not find the full client on the MapleSEA download page")
        }
        return ClientRelease(version: version, files: files, patch: patch)
    }

    private func downloadClient() async throws {
        progressText = "Reading the MapleSEA download page"
        let release = try await Self.fetchRelease()
        let dir = cacheDir + "/" + release.version
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let all = release.files + (release.patch.map { [$0] } ?? [])

        progressText = "Checking sizes"
        var sizes: [String: Int64] = [:]
        for f in all { sizes[f.name] = await Self.remoteSize(f.url) }
        let total = sizes.values.reduce(0, +)
        // Room for the download plus the installed game, which is about the same size
        let needed = Int((total * 2) / 1_000_000_000) + 5
        neededGB = needed
        refreshDisk()
        let already = all.reduce(Int64(0)) { $0 + Self.localSize(dir + "/" + $1.name) }
        if Int64(freeGB) * 1_000_000_000 < total * 2 - already {
            throw SetupError.failed("Needs about \(needed) GB free, this Mac has \(freeGB) GB")
        }

        for (i, f) in all.enumerated() {
            let path = dir + "/" + f.name
            let label = f.name == "MapleStory.exe" ? "Minor patch" : "File \(i + 1) of \(release.files.count)"
            if FileManager.default.fileExists(atPath: path + ".ok") { continue }
            for attempt in 1...2 {
                try await curl(f.url, to: path, expected: total, label: label, base: { [dir] in
                    all.reduce(Int64(0)) { $0 + (($1.name == f.name) ? 0 : Self.localSize(dir + "/" + $1.name)) }
                })
                progressText = "\(label), checking MD5"
                let sum = await sh("/sbin/md5", ["-q", path]).out.trimmingCharacters(in: .whitespacesAndNewlines)
                if sum == f.md5 { FileManager.default.createFile(atPath: path + ".ok", contents: nil); break }
                try? FileManager.default.removeItem(atPath: path)
                if attempt == 2 { throw SetupError.failed("\(f.name) did not match its MD5 after two tries") }
            }
        }
        // Remember which release is complete so the install step can find it
        try? release.version.write(toFile: cacheDir + "/ready", atomically: true, encoding: .utf8)
    }

    // MARK: Install

    private func installClient(_ model: LauncherModel) async throws {
        guard let version = try? String(contentsOfFile: cacheDir + "/ready", encoding: .utf8) else {
            throw SetupError.failed("The client download is incomplete")
        }
        let dir = cacheDir + "/" + version
        progressText = "Installing, this takes a while"
        // Watch the install folder grow against the size of the downloaded parts
        let expected = (try? FileManager.default.contentsOfDirectory(atPath: dir))?
            .filter { $0.hasSuffix(".bin") }.reduce(Int64(0)) { $0 + Self.localSize(dir + "/" + $1) } ?? 0
        let gameDir = (model.seaExe as NSString).deletingLastPathComponent
        let watcher = Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(5))
                let kb = await sh("/usr/bin/du", ["-sk", gameDir]).out.split(separator: "\t").first.flatMap { Int64($0) } ?? 0
                if expected > 0 { progress = min(0.99, Double(kb * 1024) / Double(expected)) }
                progressText = "Installing, \(Self.gb(kb * 1024)) written"
            }
        }
        let r = await sh(model.installerWine, ["--wait-children", dir + "/setup.exe", "/VERYSILENT", "/SUPPRESSMSGBOXES", "/NORESTART", "/SP-",
                                               "/DIR=" + Self.installDir])
        watcher.cancel()
        guard FileManager.default.fileExists(atPath: model.seaExe) else {
            throw SetupError.failed(r.status == 0 ? "The installer finished but MapleStory.exe is missing" : "The installer stopped with an error")
        }
        // The page's minor patch is a replacement MapleStory.exe
        let patch = dir + "/MapleStory.exe"
        if FileManager.default.fileExists(atPath: patch + ".ok") {
            progressText = "Applying the minor patch"
            try? FileManager.default.removeItem(atPath: model.seaExe)
            try FileManager.default.copyItem(atPath: patch, toPath: model.seaExe)
        }
        progressText = "Removing the downloaded parts"
        try? FileManager.default.removeItem(atPath: cacheDir)
    }

    // MARK: Helpers

    /// Resumable download with live progress. `base` returns bytes already on disk for other files
    private func curl(_ url: URL, to path: String, expected: Int64?, label: String,
                      base: (@Sendable () -> Int64)? = nil) async throws {
        try FileManager.default.createDirectory(atPath: (path as NSString).deletingLastPathComponent,
                                                withIntermediateDirectories: true)
        let started = Date()
        let startBytes = (base?() ?? 0) + Self.localSize(path)
        let watcher = Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                let done = (base?() ?? 0) + Self.localSize(path)
                let rate = Double(done - startBytes) / max(1, Date().timeIntervalSince(started))
                if let expected, expected > 0 {
                    progress = Double(done) / Double(expected)
                    progressText = "\(label) · \(Self.gb(done)) of \(Self.gb(expected)) · \(Self.mb(rate))/s"
                } else {
                    progressText = "\(label) · \(Self.gb(done)) · \(Self.mb(rate))/s"
                }
            }
        }
        let r = await sh("/usr/bin/curl", ["-fL", "--retry", "5", "--retry-delay", "3", "-C", "-", "-sS",
                                           "-o", path, url.absoluteString])
        watcher.cancel()
        // 33 means the server ignored the resume request; 416 style errors mean the file is already whole
        if r.status != 0 && r.status != 33 {
            throw SetupError.failed("Download of \(url.lastPathComponent) failed. Check the connection and try again")
        }
    }

    nonisolated static func remoteSize(_ url: URL) async -> Int64 {
        var req = URLRequest(url: url); req.httpMethod = "HEAD"
        guard let (_, resp) = try? await URLSession.shared.data(for: req) else { return 0 }
        return max(0, (resp as? HTTPURLResponse)?.expectedContentLength ?? 0)
    }

    nonisolated static func localSize(_ path: String) -> Int64 {
        ((try? FileManager.default.attributesOfItem(atPath: path))?[.size] as? NSNumber)?.int64Value ?? 0
    }

    nonisolated static func gb(_ bytes: Int64) -> String { String(format: "%.1f GB", Double(bytes) / 1e9) }
    nonisolated static func mb(_ rate: Double) -> String { String(format: "%.0f MB", rate / 1e6) }

    private func sh(_ path: String, _ args: [String]) async -> (status: Int32, out: String) {
        await Task.detached { Self.runProcess(path, args) }.value
    }

    nonisolated static func runProcess(_ path: String, _ args: [String]) -> (status: Int32, out: String) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        var env = ProcessInfo.processInfo.environment
        env["PATH"] = "/usr/bin:/bin:/usr/sbin:/sbin"
        p.environment = env
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = pipe
        do { try p.run() } catch { return (-1, "") }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return (p.terminationStatus, String(data: data, encoding: .utf8) ?? "")
    }
}
