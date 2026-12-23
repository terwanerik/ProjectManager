/// Hides the Dock icon while no window is open, so the app lives on in the
/// menu bar, and brings it back when a window opens.
@MainActor
public protocol DockVisibilityService: AnyObject {
    var openWindowCount: Int { get }
    func windowAppeared(_ id: String)
    func windowDisappeared(_ id: String)
    /// Shows the Dock icon and brings the app to the front, before a window
    /// opens from the menu bar.
    func activateForWindow()
}

@MainActor
public final class MockDockVisibilityService: DockVisibilityService {
    public private(set) var openWindows: Set<String> = []
    public private(set) var activateCount = 0

    public init() {}

    public var openWindowCount: Int { openWindows.count }

    public func windowAppeared(_ id: String) { openWindows.insert(id) }

    public func windowDisappeared(_ id: String) { openWindows.remove(id) }

    public func activateForWindow() { activateCount += 1 }
}
