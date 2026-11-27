import SwiftUI
import AppKit

// MARK: - Setup trail: each install step drawn as a trail post

struct SetupTrail: View {
    @ObservedObject var model: LauncherModel
    @ObservedObject var setup: Onboarding

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Setup")
                .font(ui(13, .medium))
                .foregroundStyle(Palette.secondary)
                .padding(.bottom, 8)

            VStack(alignment: .leading, spacing: 0) {
                ForEach(SetupStep.allCases) { step in
                    let isDone = model.done.contains(step)
                    let isActive = setup.active == step
                    let isNext = !isDone && SetupStep.allCases.first(where: { !model.done.contains($0) }) == step
                    HStack(alignment: .top, spacing: 12) {
                        VStack(spacing: 4) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 4, style: .continuous)
                                    .fill(isDone ? Palette.accent : (isNext ? Palette.raised : Palette.card))
                                RoundedRectangle(cornerRadius: 4, style: .continuous)
                                    .strokeBorder(isDone ? .clear : (isNext ? Palette.accent : Palette.hairline), lineWidth: 1)
                                if isDone {
                                    Image(systemName: "checkmark").font(.system(size: 10, weight: .semibold))
                                        .foregroundStyle(Palette.onAccent)
                                } else {
                                    Text("\(step.rawValue + 1)").font(.system(size: 11, design: .monospaced))
                                        .foregroundStyle(isNext ? Palette.text : Palette.muted)
                                }
                            }
                            .frame(width: 20, height: 20)
                            if step != SetupStep.allCases.last {
                                Rectangle().fill(.clear).frame(width: 2).frame(minHeight: 20, maxHeight: .infinity)
                                    .overlay(
                                        GeometryReader { g in
                                            Path { p in p.move(to: .init(x: 1, y: 0)); p.addLine(to: .init(x: 1, y: g.size.height)) }
                                                .stroke(Palette.muted.opacity(0.5),
                                                        style: StrokeStyle(lineWidth: 1, lineCap: .round, dash: [1.5, 3]))
                                        })
                            }
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            Text(step.title).font(ui(15, .medium))
                                .foregroundStyle(isDone || isNext ? Palette.text : Palette.secondary)
                            Text(step.detail).font(ui(13)).foregroundStyle(Palette.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                            if isActive {
                                ProgressLine(value: setup.progress).padding(.top, 8)
                                Text(setup.progressText.isEmpty ? "Working" : setup.progressText)
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundStyle(Palette.muted)
                                    .monospacedDigit()
                            }
                        }
                        .padding(.bottom, step == SetupStep.allCases.last ? 0 : 16)
                        Spacer(minLength: 0)
                    }
                }
            }
            .padding(16)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Palette.card))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Palette.hairline, lineWidth: 1))

            Text(diskNote)
                .font(ui(12))
                .foregroundStyle(Palette.muted)
                .padding(.top, 8)
        }
    }

    var diskNote: String {
        let need = setup.neededGB.map { "about \($0) GB" } ?? "about 165 GB while installing"
        return "Needs \(need) free, this Mac has \(setup.freeGB) GB. The downloaded parts are removed after install"
    }
}

/// A thin determinate or indeterminate progress line in the accent
struct ProgressLine: View {
    let value: Double?
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(Palette.raised)
                if let value {
                    Capsule().fill(Palette.accent).frame(width: max(4, g.size.width * value))
                        .animation(ease(0.3), value: value)
                } else {
                    Capsule().fill(Palette.accent.opacity(0.6)).frame(width: g.size.width * 0.25)
                }
            }
        }
        .frame(height: 4)
    }
}

// MARK: - Main window

struct ContentView: View {
    @StateObject private var model = LauncherModel()
    @StateObject private var setup = Onboarding()

    /// The switch shows what will happen: off and disabled on OpenGL, the saved choice elsewhere
    var overlayBinding: Binding<Bool> {
        Binding(get: { model.overlayOn && model.selected.supportsOverlay }, set: { model.overlayOn = $0 })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .topLeading) {
                GroveScene(page: Palette.page)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Mac-pleSEA")
                        .font(ui(24, .medium))
                        .foregroundStyle(hex(0x3b2212))
                    Text("MapleSEA on your Mac")
                        .font(ui(14))
                        .foregroundStyle(hex(0x6a4128))
                }
                .padding(.leading, 24)
                .padding(.top, 48)
            }
            .frame(height: 208)

            VStack(alignment: .leading, spacing: 0) {
                if model.setupComplete {
                    graphics
                } else {
                    SetupTrail(model: model, setup: setup).padding(.bottom, 24)
                }

                footer
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 16)
        }
        .frame(width: 480)
        .fixedSize(horizontal: false, vertical: true)
        .background(Palette.page)
        .ignoresSafeArea(.container, edges: .top)
        .onAppear { model.start(); setup.refreshDisk() }
    }

    var graphics: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Graphics layer")
                .font(ui(13, .medium))
                .foregroundStyle(Palette.secondary)
                .padding(.bottom, 8)

            VStack(spacing: 8) {
                ForEach(Engine.allCases) { engine in
                    EngineRow(engine: engine,
                              selected: model.selected == engine,
                              installed: model.installed == engine,
                              available: model.available(engine),
                              hover: model.hovered == engine,
                              fetchLabel: engine == .dxmt ? "Download" : (engine == .d3dmetal ? "Import GPTK" : nil),
                              fetch: { engine == .dxmt ? model.downloadDXMT() : model.importGPTK() },
                              onHover: { inside in
                                  if inside { model.hovered = engine } else if model.hovered == engine { model.hovered = nil }
                              }) { model.selected = engine }
                }
            }
            .padding(.bottom, 24)

            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Performance overlay")
                        .font(ui(15, .medium))
                        .foregroundStyle(model.selected.supportsOverlay ? Palette.text : Palette.muted)
                    Text(model.selected.supportsOverlay ? "FPS and frame times in a corner of the game"
                                                        : "Needs a Metal-based layer, OpenGL can't show it")
                        .font(ui(13))
                        .foregroundStyle(model.selected.supportsOverlay ? Palette.secondary : Palette.muted)
                }
                Spacer()
                Toggle("", isOn: overlayBinding)
                    .disabled(!model.selected.supportsOverlay)
                    .toggleStyle(LeafSwitchStyle())
                    .labelsHidden()
            }
            .padding(16)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Palette.card))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Palette.hairline, lineWidth: 1))
            .padding(.bottom, 24)
        }
    }

    var footer: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .center, spacing: 12) {
                HStack(spacing: 8) {
                    Circle()
                        .fill(model.gameRunning ? Palette.positive : Palette.muted.opacity(0.6))
                        .frame(width: 6, height: 6)
                    Text(statusText)
                        .font(ui(13))
                        .foregroundStyle(model.messageIsError && model.message != nil ? Color(nsColor: .systemRed) : Palette.secondary)
                        .lineLimit(2)
                }
                Spacer()
                if model.setupComplete {
                    Button(model.busy ? model.busyLabel : "Launch MapleStory") { model.launch() }
                        .buttonStyle(PrimaryButtonStyle())
                        .disabled(model.busy || model.gameRunning)
                        .opacity(model.busy || model.gameRunning ? 0.55 : 1)
                        .keyboardShortcut(.defaultAction)
                } else {
                    Button(setup.running ? "Installing" : (setup.failure == nil ? "Install everything" : "Try again")) {
                        setup.installEverything(model)
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(setup.running)
                    .opacity(setup.running ? 0.55 : 1)
                    .keyboardShortcut(.defaultAction)
                }
            }
            Text("Unofficial, not affiliated with Nexon")
                .font(ui(12))
                .foregroundStyle(Palette.muted)
        }
    }

    var statusText: String {
        if let f = setup.failure { return f }
        if let m = model.message { return m }
        if model.busy { return model.busyLabel }
        if model.gameRunning { return "Game running, close it to change settings" }
        if setup.running { return "Keep this window open, downloads resume if interrupted" }
        if !model.setupComplete { return "\(model.done.count) of \(SetupStep.allCases.count) steps done" }
        return "Game closed"
    }
}

struct IconView: View {
    var body: some View {
        ZStack {
            GroveScene(page: hex(0x8f4424))
            LeafView().frame(width: 420, height: 420).rotationEffect(.degrees(-12))
                .shadow(color: .black.opacity(0.2), radius: 16, x: 0, y: 12)
        }
        .frame(width: 824, height: 824)
        .clipShape(RoundedRectangle(cornerRadius: 184, style: .continuous))
        .frame(width: 1024, height: 1024)
    }
}

@main
struct MacpleSEAApp: App {
    init() {
        let args = CommandLine.arguments
        func save(_ view: some View, _ path: String, scale: CGFloat) {
            let renderer = ImageRenderer(content: view)
            renderer.scale = scale
            if let img = renderer.nsImage, let tiff = img.tiffRepresentation,
               let rep = NSBitmapImageRep(data: tiff), let png = rep.representation(using: .png, properties: [:]) {
                try? png.write(to: URL(fileURLWithPath: path))
            }
        }
        // Self-checks for the installer that do not need the 80 GB download
        if args.contains("--check-release") || args.contains("--check-nexon") {
            let sem = DispatchSemaphore(value: 0)
            Task.detached {
                do {
                    if args.contains("--check-release") {
                        let r = try await Onboarding.fetchRelease()
                        print("release \(r.version): \(r.files.count) files, first \(r.files.first!.name) \(r.files.first!.md5), last \(r.files.last!.name)")
                        print("patch: \(r.patch.map { "\($0.url.absoluteString) \($0.md5)" } ?? "none")")
                    }
                    if let i = args.firstIndex(of: "--check-nexon"), i + 1 < args.count {
                        let (url, sig) = try await Onboarding.fetchNexonFeed()
                        print("nexon: \(url.lastPathComponent), signature valid for \(args[i + 1]): \(Onboarding.verifyNexon(args[i + 1], sig))")
                    }
                } catch { print("error: \(error)") }
                sem.signal()
            }
            sem.wait()
            exit(0)
        }
        if let i = args.firstIndex(of: "--render-icon"), i + 1 < args.count {
            save(IconView(), args[i + 1], scale: 1)
            exit(0)
        }
        if let i = args.firstIndex(of: "--render-ui"), i + 1 < args.count {
            for (scheme, suffix) in [(ColorScheme.dark, "dark"), (ColorScheme.light, "light")] {
                NSApplication.shared.appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
                save(ContentView().environment(\.colorScheme, scheme), args[i + 1] + "-" + suffix + ".png", scale: 2)
            }
            exit(0)
        }
    }

    var body: some Scene {
        WindowGroup { ContentView() }
            .windowResizability(.contentSize)
            .windowStyle(.hiddenTitleBar)
    }
}
