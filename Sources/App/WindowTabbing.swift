import AppKit
import SwiftUI

/// Puts the hosting window in the shared tab group "pm", sets the tab title
/// and shows an attention dot in the tab. The only AppKit in the app.
public struct WindowTabbing: NSViewRepresentable {
    public let title: String
    public let needsAttention: Bool

    public init(title: String, needsAttention: Bool) {
        self.title = title
        self.needsAttention = needsAttention
    }

    public func makeNSView(context: Context) -> TabbingHostView {
        TabbingHostView()
    }

    public func updateNSView(_ view: TabbingHostView, context: Context) {
        view.title = title
        view.needsAttention = needsAttention
        view.apply()
    }
}

public final class TabbingHostView: NSView {
    public var title = ""
    public var needsAttention = false
    private var shownAttention: Bool?

    public override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        apply()
    }

    public func apply() {
        guard let window else { return }
        window.tabbingMode = .preferred
        window.tabbingIdentifier = "pm"
        window.tab.title = title
        guard shownAttention != needsAttention else { return }
        shownAttention = needsAttention
        window.tab.accessoryView = needsAttention ? Self.dot() : nil
    }

    public static func dot() -> NSView {
        let side = Padding.xs
        let view = NSView(frame: NSRect(x: 0, y: 0, width: side, height: side))
        view.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            view.widthAnchor.constraint(equalToConstant: side),
            view.heightAnchor.constraint(equalToConstant: side)
        ])
        view.wantsLayer = true
        view.layer?.backgroundColor = NSColor(Palette.attention).cgColor
        view.layer?.cornerRadius = side / 2
        return view
    }
}
