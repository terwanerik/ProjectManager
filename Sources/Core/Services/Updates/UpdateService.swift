import Observation

/// Checks for and installs app updates.
@MainActor
public protocol UpdateService: AnyObject, Observable {
    var canCheckForUpdates: Bool { get }
    var automaticallyChecks: Bool { get set }
    func checkForUpdates()
}
