import SwiftUI
import KeycordCore

/// UI verification helpers: `--snapshot <dir>` renders the menu with live data to PNG
/// (light + dark) from the real AppKit view hierarchy.
@MainActor
enum Snapshot {
    /// Saves the open Keycord window by rendering its layer tree, and prints its structure.
    static func captureLiveWindow(to url: URL) {
        guard let w = NSApp.windows.first(where: { $0.isVisible && $0.styleMask.contains(.titled) && !($0 is NSPanel) && !$0.className.contains("StatusBar") }),
              let frameView = w.contentView?.superview else {
            print("no window; have:", NSApp.windows.map { "\($0.className) \"\($0.title)\" visible=\($0.isVisible)" }); return
        }
        print("window:", w.title, w.frame.size, "toolbar items:", w.toolbar?.items.map { $0.label.isEmpty ? $0.itemIdentifier.rawValue : $0.label } ?? [])
        print("activation policy:", NSApp.activationPolicy().rawValue, "(0 = regular)")
        // Layout evidence: offscreen capture cannot draw split-view content, so report its sizes.
        var lines: [String] = []
        func views(_ v: NSView) {
            if let t = v as? NSTableView { lines.append("table rows=\(t.numberOfRows) frame=\(t.frame.size)") }
            if let sv = v as? NSScrollView, let doc = sv.documentView {
                lines.append("scroll visible=\(sv.contentView.bounds.size) content=\(doc.frame.size)")
            }
            v.subviews.forEach(views)
        }
        if let root = w.contentView { views(root) }
        print(lines.joined(separator: "\n"))
        frameView.wantsLayer = true
        guard let layer = frameView.layer else { return }
        // Note: split-view columns may come out blank here; the sizes printed above are the check.
        let scale = w.backingScaleFactor
        let size = frameView.bounds.size
        guard let ctx = CGContext(data: nil, width: Int(size.width * scale), height: Int(size.height * scale), bitsPerComponent: 8,
                                  bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
        ctx.setFillColor(NSColor.windowBackgroundColor.cgColor)
        ctx.fill(CGRect(origin: .zero, size: CGSize(width: size.width * scale, height: size.height * scale)))
        ctx.scaleBy(x: scale, y: scale)
        if layer.isGeometryFlipped { ctx.translateBy(x: 0, y: size.height); ctx.scaleBy(x: 1, y: -1) }
        layer.render(in: ctx)
        guard let img = ctx.makeImage(),
              let png = NSBitmapImageRep(cgImage: img).representation(using: .png, properties: [:]) else { return }
        try? png.write(to: url)
        print(url.path)
    }

    static func render(state: AppState, to dir: URL, prefix: String = "menu") {
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        for (name, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            let view = NSHostingView(rootView: ContentView(state: state).background(Color(nsColor: .windowBackgroundColor)))
            capture(view, size: view.fittingSize, styleMask: [.borderless], appearance: appearance,
                    to: dir.appendingPathComponent("\(prefix)-\(name).png"))
        }
    }

    /// A device's Typing or Pointing page (the first device that has one with data), or the
    /// Overview when `pane` is nil.
    static func renderPage(_ pane: DevicePane?, state: AppState, to dir: URL, prefix: String) {
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let root: AnyView
        switch pane {
        case .typing?:
            let id = state.devices.first(where: { (state.stats.devices[$0.id]?.total ?? 0) > 0 })?.id ?? state.devices.first?.id ?? ""
            root = AnyView(StatsContent(deviceID: id, stats: state.stats.devices[id] ?? DeviceStats(), state: state).padding(20).frame(width: 980))
        case .pointing?:
            guard let d = state.devices.first(where: { !(state.stats.devices[$0.id]?.pointer?.isEmpty ?? true) && $0.kind.isPointer })
                    ?? state.devices.first(where: { !(state.stats.devices[$0.id]?.pointer?.isEmpty ?? true) }) else { return }
            root = AnyView(PointerStatsContent(deviceID: d.id, stats: state.stats.devices[d.id] ?? DeviceStats(), state: state, kind: d.kind)
                .padding(20).frame(width: 980))
        default:
            root = AnyView(OverviewPage(state: state).frame(width: 1020, height: 1180))
        }
        for (name, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            let view = NSHostingView(rootView: root.background(Color(nsColor: .windowBackgroundColor)))
            capture(view, size: view.fittingSize, styleMask: [.borderless], appearance: appearance,
                    to: dir.appendingPathComponent("\(prefix)-\(name).png"))
        }
    }

    /// The parts of the Keycord window: a split view's materials cannot be captured offscreen,
    /// so the sidebar and the setup page are drawn side by side in plain containers.
    /// The sidebar beside a device's Setup page, a settings page, or the welcome sheet.
    static func renderWindow(state: AppState, to dir: URL, prefix: String, setup: Bool = false,
                             settings: SettingsPane = .general, welcome: Bool = false) {
        guard let id = state.selectedID ?? state.devices.first?.id else { return }
        state.windowSelection = setup ? .device(id) : .settings(settings)
        for (name, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            let root = HStack(spacing: 0) {
                if welcome {
                    WelcomeSheet(state: state)
                } else {
                    Sidebar(state: state).frame(width: 240)
                    Divider()
                    Group {
                        if setup {
                            SetupForm(id: id, device: state.devices.first { $0.id == id }, state: state)
                        } else {
                            SettingsPage(pane: settings, state: state)
                        }
                    }
                    .frame(width: 640)
                }
            }
            .frame(height: welcome ? nil : setup ? 1180 : 780)
            .background(Color(nsColor: .windowBackgroundColor))
            let view = NSHostingView(rootView: root)
            capture(view, size: view.fittingSize, styleMask: [.borderless], appearance: appearance,
                    to: dir.appendingPathComponent("\(prefix)-\(name).png"))
        }
    }

    /// Draws a view in an offscreen window (so controls have a real window to draw in) and saves a PNG.
    private static func capture(_ view: NSView, size: CGSize, styleMask: NSWindow.StyleMask,
                                appearance: NSAppearance.Name, to url: URL, frameView: Bool = false) {
        view.appearance = NSAppearance(named: appearance)
        let w = NSWindow(contentRect: NSRect(origin: CGPoint(x: -10_000, y: -10_000), size: size),
                         styleMask: styleMask, backing: .buffered, defer: false)
        w.appearance = NSAppearance(named: appearance)
        w.isReleasedWhenClosed = false
        w.title = "Keycord"
        w.contentView = view
        w.orderFrontRegardless()
        view.layoutSubtreeIfNeeded()
        RunLoop.current.run(until: Date().addingTimeInterval(1.2))

        // For a full window, capture the frame view so the title bar and toolbar are included.
        let target = frameView ? (view.superview ?? view) : view
        guard let rep = target.bitmapImageRepForCachingDisplay(in: target.bounds) else { return }
        target.cacheDisplay(in: target.bounds, to: rep)
        w.orderOut(nil)
        guard let png = rep.representation(using: .png, properties: [:]) else { return }
        try? png.write(to: url)
        print(url.path)
    }
}
