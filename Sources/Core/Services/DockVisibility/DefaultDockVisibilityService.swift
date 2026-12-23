import AppKit
import OSLog

@MainActor
public final class DefaultDockVisibilityService: DockVisibilityService {
    private var openWindows: Set<String> = []
    private let setPolicy: (NSApplication.ActivationPolicy) -> Void
    private let activate: () -> Void
    private let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "App",
        category: "DockVisibilityService"
    )

    /// The closures default to AppKit; tests inject their own.
    public init(
        setPolicy: @escaping (NSApplication.ActivationPolicy) -> Void = {
            NSApplication.shared.setActivationPolicy($0)
        },
        activate: @escaping () -> Void = {
            NSApplication.shared.activate()
        }
    ) {
        self.setPolicy = setPolicy
        self.activate = activate
    }

    public var openWindowCount: Int { openWindows.count }

    public nonisolated static func policy(
        openWindows: Int
    ) -> NSApplication.ActivationPolicy {
        openWindows > 0 ? .regular : .accessory
    }

    public func windowAppeared(_ id: String) {
        let wasEmpty = openWindows.isEmpty
        guard openWindows.insert(id).inserted, wasEmpty else { return }
        apply()
    }

    public func windowDisappeared(_ id: String) {
        guard openWindows.remove(id) != nil, openWindows.isEmpty else {
            return
        }
        apply()
    }

    public func activateForWindow() {
        setPolicy(.regular)
        activate()
    }

    private func apply() {
        let policy = Self.policy(openWindows: openWindows.count)
        logger.info("Windows open: \(self.openWindows.count)")
        setPolicy(policy)
    }
}
