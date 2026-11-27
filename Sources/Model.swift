import SwiftUI
import AppKit

// MARK: - Graphics layers

enum Engine: String, CaseIterable, Identifiable {
    case original, vulkan, dxmt, d3dmetal
    var id: String { rawValue }
    var name: String {
        switch self {
        case .original: return "Nexon original"
        case .vulkan: return "Wine on Vulkan"
        case .dxmt: return "DXMT"
        case .d3dmetal: return "D3DMetal"
        }
    }
    var note: String {
        switch self {
        case .original: return "Stock setup on OpenGL, most compatible"
        case .vulkan: return "Stock translator, drawn through MoltenVK"
        case .dxmt: return "Open source, direct to Metal"
        case .d3dmetal: return "Apple Game Porting Toolkit"
        }
    }
    /// The route DirectX 11 takes to reach Metal
    var route: [String] {
        switch self {
        case .original: return ["DirectX 11", "wined3d", "OpenGL", "Metal"]
        case .vulkan: return ["DirectX 11", "wined3d", "Vulkan", "Metal"]
        case .dxmt: return ["DirectX 11", "DXMT", "Metal"]
        case .d3dmetal: return ["DirectX 11", "D3DMetal", "Metal"]
        }
    }
    var layerIndex: Int { (self == .vulkan || self == .original) ? 2 : 1 }
    var scriptMode: String { self == .vulkan ? "original" : rawValue }
    /// The Metal HUD only appears when frames are presented through Metal
    var supportsOverlay: Bool { self != .original }
}

// MARK: - First-run setup, following the community MapleSEA-on-Mac guide

enum SetupStep: Int, CaseIterable, Identifiable {
    case nexonLauncher, seaClient, launchArgs, gameApp
    var id: Int { rawValue }
    var title: String {
        switch self {
        case .nexonLauncher: return "Install Nexon's Mac launcher"
        case .seaClient: return "Install MapleSEA into it"
        case .launchArgs: return "Point the wrapper at MapleSEA"
        case .gameApp: return "Add the game app"
        }
    }
    var detail: String {
        switch self {
        case .nexonLauncher: return "Download MapleStory for Mac from Nexon, install it and open it once"
        case .seaClient: return "Download the MapleSEA installer, then choose it here"
        case .launchArgs: return "Writes a locked launch file so the wrapper starts MapleSEA"
        case .gameApp: return "Copies MapleStory.app from the launcher to Applications"
        }
    }
    var actionLabel: String {
        switch self {
        case .nexonLauncher: return "Open download page"
        case .seaClient: return "Choose installer"
        case .launchArgs: return "Write file"
        case .gameApp: return "Copy app"
        }
    }
}

@MainActor
final class LauncherModel: ObservableObject {
    @Published var installed: Engine? = nil
    @Published var selected: Engine = .dxmt
    @Published var overlayOn = false
    @Published var gameRunning = false
    @Published var busy = false
    @Published var busyLabel = ""
    @Published var message: String? = nil
    @Published var messageIsError = false
    @Published var hovered: Engine? = nil
    @Published var done: Set<SetupStep> = []

    // Paths
    let home = FileManager.default.homeDirectoryForCurrentUser.path
    nonisolated var dataDir: String { home + "/Library/Application Support/Mac-pleSEA" }
    nonisolated var script: String { Bundle.main.path(forResource: "switch-graphics", ofType: "sh") ?? "" }
    let nexonApp = "/Applications/MapleStory Launcher.app"
    nonisolated var wrapper: String { nexonApp + "/Contents/SharedSupport/maplestoryna" }
    nonisolated var wineBin: String { wrapper + "/bin/wine" }
    nonisolated var installerWine: String { wrapper + "/MapleStory Launcher/wine" }
    nonisolated var bottle: String { home + "/Library/Application Support/MapleStoryNA/Bottles/maplestory" }
    nonisolated var seaExe: String { bottle + "/drive_c/Program Files (x86)/Wizet/MapleStorySEA/MapleStory.exe" }
    nonisolated var launchArgsFile: String { bottle + "/drive_c/.ms-launch-args" }
    let gameApp = "/Applications/MapleStory.app"
    nonisolated var userReg: String { bottle + "/user.reg" }
    nonisolated var confPath: String {
        let link = bottle + "/cxbottle.conf"
        return (try? FileManager.default.destinationOfSymbolicLink(atPath: link)) ?? link
    }
    let hudDomain = "com.nexon.maplestoryna_exe"

    // DXMT release used by this version, checked by SHA-256 after download
    let dxmtURL = "https://github.com/3Shain/dxmt/releases/download/v0.80/dxmt-v0.80-builtin.tar.gz"
    let dxmtSHA = "8f260e36b5739e68f3bad613381441385c4dc7b85b78ba8de653d5a6a264529d"

    nonisolated static let launchArgs = """
    MS_LAUNCH_DIR="C:\\Program Files (x86)\\Wizet\\MapleStorySEA"
    MS_LAUNCH_APP="C:\\Program Files (x86)\\Wizet\\MapleStorySEA\\MapleStory.exe"
    MS_LAUNCH_ARGS=""

    """

    private var timer: Timer?
    nonisolated var fm: FileManager { .default }
    var setupComplete: Bool { done.count == SetupStep.allCases.count }
    nonisolated var dxmtPresent: Bool { fm.fileExists(atPath: dataDir + "/dxmt/x86_64-unix/winemetal.so") }
    nonisolated var gptkPresent: Bool { fm.fileExists(atPath: dataDir + "/gptk/lib/external/libd3dshared.dylib") }

    init() {
        migrateOldFolder()
        refresh()
        if let installed { selected = installed }
    }

    func available(_ e: Engine) -> Bool {
        switch e {
        case .original, .vulkan: return true
        case .dxmt: return dxmtPresent
        case .d3dmetal: return gptkPresent
        }
    }

    func start() {
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.gameRunning = Self.isGameRunning()
                if !self.setupComplete && !self.busy { self.refreshSetup() }
            }
        }
    }

    func refresh() {
        gameRunning = Self.isGameRunning()
        refreshSetup()
        let out = setupComplete || fm.fileExists(atPath: nexonApp) ? run(script, ["status"]).out : ""
        if out.contains("DXMT") { installed = .dxmt }
        else if out.contains("D3DMetal") { installed = .d3dmetal }
        else if out.contains("original") { installed = readRendererIsVulkan() ? .vulkan : .original }
        else { installed = nil }
        overlayOn = readOverlay()
    }

    func refreshSetup() {
        var s = Set<SetupStep>()
        if fm.fileExists(atPath: nexonApp) && fm.fileExists(atPath: bottle + "/drive_c") { s.insert(.nexonLauncher) }
        if fm.fileExists(atPath: seaExe) { s.insert(.seaClient) }
        if let text = try? String(contentsOfFile: launchArgsFile, encoding: .utf8), text.contains("MapleStorySEA"),
           run("/usr/bin/stat", ["-f", "%Sf", launchArgsFile]).out.contains("uchg") { s.insert(.launchArgs) }
        if fm.fileExists(atPath: gameApp + "/Contents/Info.plist") { s.insert(.gameApp) }
        // Lets the README screenshot show the setup trail on a machine that is already set up
        if ProcessInfo.processInfo.environment["MACPLESEA_PREVIEW_SETUP"] != nil { s = [.nexonLauncher] }
        if s != done { done = s }
    }

    /// Earlier hand-made installs kept their files in ~/MapleStory-DXMT
    func migrateOldFolder() {
        let old = home + "/MapleStory-DXMT"
        guard fm.fileExists(atPath: old), !fm.fileExists(atPath: dataDir + "/backup/win") else { return }
        try? fm.createDirectory(atPath: dataDir, withIntermediateDirectories: true)
        let pairs = [("backup", "backup"), ("dxmt-v0.80", "dxmt"), ("gptk4b3/lib", "gptk/lib")]
        for (from, to) in pairs where fm.fileExists(atPath: old + "/" + from) {
            try? fm.createDirectory(atPath: (dataDir + "/" + to as NSString).deletingLastPathComponent,
                                    withIntermediateDirectories: true)
            run("/usr/bin/ditto", [old + "/" + from, dataDir + "/" + to])
        }
    }

    // MARK: Setup actions

    func perform(_ step: SetupStep) {
        switch step {
        case .nexonLauncher:
            NSWorkspace.shared.open(URL(string: "https://www.nexon.com/maplestory/")!)
        case .seaClient:
            let panel = NSOpenPanel()
            panel.title = "Choose the MapleSEA installer"
            panel.allowedContentTypes = [.init(filenameExtension: "exe")!]
            panel.directoryURL = URL(fileURLWithPath: home + "/Downloads")
            guard panel.runModal() == .OK, let url = panel.url else { return }
            work("Installer running") { m in
                let r = m.run(m.installerWine, [url.path])
                return r.status == 0 ? nil : "The installer exited with an error"
            }
        case .launchArgs:
            work("Writing launch file") { m in
                let f = m.launchArgsFile
                if m.fm.fileExists(atPath: f) { m.run("/usr/bin/chflags", ["nouchg", f]) }
                do { try Self.launchArgs.write(toFile: f, atomically: false, encoding: .utf8) }
                catch { return "Could not write the launch file" }
                // The wrapper deletes this file on every launch unless it is locked
                return m.run("/usr/bin/chflags", ["uchg", f]).status == 0 ? nil : "Could not lock the launch file"
            }
        case .gameApp:
            work("Copying app") { m in
                let r = m.run("/usr/bin/ditto", [m.wrapper + "/MapleStory.app", m.gameApp])
                return r.status == 0 ? nil : "Could not copy MapleStory.app"
            }
        }
    }

    func downloadDXMT() {
        work("Downloading DXMT") { m in
            let tmp = NSTemporaryDirectory() + "macplesea-dxmt-" + UUID().uuidString
            try? m.fm.createDirectory(atPath: tmp + "/x", withIntermediateDirectories: true)
            defer { try? m.fm.removeItem(atPath: tmp) }
            let tgz = tmp + "/dxmt.tar.gz"
            guard m.run("/usr/bin/curl", ["-fsSL", "-o", tgz, m.dxmtURL]).status == 0 else { return "Download failed" }
            let sum = m.run("/usr/bin/shasum", ["-a", "256", tgz]).out.split(separator: " ").first.map(String.init) ?? ""
            guard sum == m.dxmtSHA else { return "Download did not match the expected checksum" }
            guard m.run("/usr/bin/tar", ["-xzf", tgz, "-C", tmp + "/x"]).status == 0 else { return "Could not unpack DXMT" }
            let dest = m.dataDir + "/dxmt"
            try? m.fm.removeItem(atPath: dest)
            try? m.fm.createDirectory(atPath: m.dataDir, withIntermediateDirectories: true)
            return m.run("/usr/bin/ditto", [tmp + "/x/v0.80", dest]).status == 0 ? nil : "Could not save DXMT"
        }
    }

    func importGPTK() {
        let panel = NSOpenPanel()
        panel.title = "Choose Apple's Game Porting Toolkit disk image"
        panel.allowedContentTypes = [.diskImage]
        panel.directoryURL = URL(fileURLWithPath: home + "/Downloads")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        work("Importing D3DMetal") { m in
            var mounts: [String] = []
            defer { for p in mounts.reversed() { m.run("/usr/bin/hdiutil", ["detach", p, "-quiet"]) } }
            func attach(_ dmg: String) -> String? {
                let out = m.run("/usr/bin/hdiutil", ["attach", "-nobrowse", "-readonly", dmg]).out
                guard let line = out.split(separator: "\n").last(where: { $0.contains("/Volumes/") }),
                      let r = line.range(of: "/Volumes/") else { return nil }
                let p = String(line[r.lowerBound...]).trimmingCharacters(in: .whitespaces)
                mounts.append(p)
                return p
            }
            guard var vol = attach(url.path) else { return "Could not open the disk image" }
            // The toolkit image holds the evaluation environment as a second disk image
            if !m.fm.fileExists(atPath: vol + "/redist/lib") {
                let inner = (try? m.fm.contentsOfDirectory(atPath: vol))?
                    .first { $0.hasPrefix("Evaluation environment") && $0.hasSuffix(".dmg") }
                guard let inner, let v = attach(vol + "/" + inner) else { return "No evaluation environment in this image" }
                vol = v
            }
            guard m.fm.fileExists(atPath: vol + "/redist/lib/external/libd3dshared.dylib") else { return "This image has no D3DMetal" }
            let dest = m.dataDir + "/gptk/lib"
            try? m.fm.removeItem(atPath: dest)
            try? m.fm.createDirectory(atPath: m.dataDir + "/gptk", withIntermediateDirectories: true)
            return m.run("/usr/bin/ditto", [vol + "/redist/lib", dest]).status == 0 ? nil : "Could not copy D3DMetal"
        }
    }

    /// Runs slow work off the main thread, then refreshes and reports
    func work(_ label: String, _ job: @escaping @Sendable (LauncherModel) -> String?) {
        guard !busy else { return }
        busy = true; busyLabel = label; message = nil
        let model = self
        Task.detached {
            let failure = job(model)
            await MainActor.run {
                model.busy = false
                model.refresh()
                model.message = failure
                model.messageIsError = failure != nil
            }
        }
    }

    // MARK: Renderer and overlay

    func readRendererIsVulkan() -> Bool {
        guard let reg = try? String(contentsOfFile: userReg, encoding: .utf8),
              let r = reg.range(of: "[Software\\\\Wine\\\\Direct3D]") else { return false }
        let block = reg[r.upperBound...].components(separatedBy: "\n\n").first ?? ""
        return block.lowercased().contains("\"renderer\"=\"vulkan\"")
    }

    nonisolated func setRenderer(vulkan: Bool) -> Bool {
        var args = ["--bottle", "maplestory", "--wait-children", "--cx-app", "reg.exe"]
        args += vulkan ? ["add", "HKCU\\Software\\Wine\\Direct3D", "/v", "renderer", "/t", "REG_SZ", "/d", "vulkan", "/f"]
                       : ["delete", "HKCU\\Software\\Wine\\Direct3D", "/v", "renderer", "/f"]
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        return run("/Applications/MapleStory Launcher.app/Contents/SharedSupport/maplestoryna/bin/wine", args,
                   extraEnv: ["CX_BOTTLE_PATH": home + "/Library/Application Support/MapleStoryNA/Bottles"]).status != -1
    }

    func readOverlay() -> Bool {
        let conf = (try? String(contentsOfFile: confPath, encoding: .utf8)) ?? ""
        let d = run("/usr/bin/defaults", ["read", hudDomain, "MetalForceHudEnabled"]).out
        return conf.contains("\"MTL_HUD_ENABLED\" = \"1\"") || d.trimmingCharacters(in: .whitespacesAndNewlines) == "1"
    }

    nonisolated func writeOverlay(_ on: Bool, conf path: String) -> Bool {
        guard var conf = try? String(contentsOfFile: path, encoding: .utf8) else { return false }
        let line = "\"MTL_HUD_ENABLED\" = \"1\""
        conf = conf.components(separatedBy: "\n").filter { $0 != line }.joined(separator: "\n")
        if on { conf = conf.replacingOccurrences(of: "[EnvironmentVariables]\n", with: "[EnvironmentVariables]\n\(line)\n") }
        guard (try? conf.write(toFile: path, atomically: false, encoding: .utf8)) != nil else { return false }
        if on { run("/usr/bin/defaults", ["write", "com.nexon.maplestoryna_exe", "MetalForceHudEnabled", "-bool", "YES"]) }
        else { run("/usr/bin/defaults", ["delete", "com.nexon.maplestoryna_exe", "MetalForceHudEnabled"]) }
        return true
    }

    // MARK: Launch

    func launch() {
        let target = selected
        let overlay = overlayOn && target.supportsOverlay
        let current = installed
        let needsSwitch = target.scriptMode != current?.scriptMode
        let needsRenderer = (target == .vulkan || target == .original) && target != current
        let conf = confPath
        work("Applying") { m in
            if Self.isGameRunning() { return "Close MapleStory before changing settings" }
            if needsSwitch {
                let r = m.run(m.script, [target.scriptMode])
                if r.status != 0 { return r.out.trimmingCharacters(in: .whitespacesAndNewlines) }
            }
            if needsRenderer && !m.setRenderer(vulkan: target == .vulkan) { return "Could not change the Wine renderer" }
            if !m.writeOverlay(overlay, conf: conf) { return "Could not save the overlay setting" }
            return m.run("/usr/bin/open", [m.gameApp]).status == 0 ? nil : "Could not open MapleStory"
        }
    }

    // MARK: Helpers

    nonisolated static func isGameRunning() -> Bool {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/pgrep")
        p.arguments = ["-f", "maplestoryna/bin/wineserver|MapleStory.app/Contents/MacOS/MapleStory"]
        p.standardOutput = FileHandle.nullDevice
        try? p.run(); p.waitUntilExit()
        return p.terminationStatus == 0
    }

    @discardableResult
    nonisolated func run(_ path: String, _ args: [String], extraEnv: [String: String] = [:]) -> (status: Int32, out: String) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        var env = ProcessInfo.processInfo.environment
        env["PATH"] = "/usr/bin:/bin:/usr/sbin:/sbin"
        env["MACPLESEA_DATA"] = FileManager.default.homeDirectoryForCurrentUser.path + "/Library/Application Support/Mac-pleSEA"
        for (k, v) in extraEnv { env[k] = v }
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
