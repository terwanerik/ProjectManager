import Combine
import Observation
import OSLog
import Sparkle

/// Sparkle behind `UpdateService`. The only file that imports Sparkle.
@Observable
public final class DefaultUpdateService: UpdateService {
    public private(set) var canCheckForUpdates = false

    public var automaticallyChecks: Bool {
        didSet {
            controller.updater.automaticallyChecksForUpdates =
                automaticallyChecks
        }
    }

    @ObservationIgnored private let controller: SPUStandardUpdaterController
    @ObservationIgnored private var canCheckToken: AnyCancellable?

    @ObservationIgnored private let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "App",
        category: "UpdateService"
    )

    /// True only with a valid Sparkle public key in a non-Debug build.
    private static var isConfigured: Bool {
        #if DEBUG
        return false
        #else
        guard
            let key = Bundle.main.object(
                forInfoDictionaryKey: "SUPublicEDKey"
            ) as? String,
            let data = Data(base64Encoded: key)
        else { return false }
        return data.count == 32
        #endif
    }

    public init() {
        let controller = SPUStandardUpdaterController(
            startingUpdater: false,
            updaterDelegate: nil,
            userDriverDelegate: nil
        )
        self.controller = controller
        if Self.isConfigured {
            do {
                try controller.updater.start()
            } catch {
                logger.error(
                    "Updater start failed: \(error.localizedDescription)"
                )
            }
        } else {
            logger.info("Updates are off: no valid key or Debug build")
        }
        automaticallyChecks = controller.updater.automaticallyChecksForUpdates
        canCheckForUpdates = controller.updater.canCheckForUpdates
        canCheckToken = controller.updater
            .publisher(for: \.canCheckForUpdates)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] value in
                MainActor.assumeIsolated { self?.canCheckForUpdates = value }
            }
    }

    public func checkForUpdates() {
        controller.checkForUpdates(nil)
    }
}
