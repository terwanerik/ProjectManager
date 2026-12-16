import Foundation
import Observation
import OSLog

public struct SetupText {
    public var windowTitle = String(
        localized: "Setup.Window.Title",
        defaultValue: "Set Up Project Manager"
    )
    public var intro = String(
        localized: "Setup.Intro.Text",
        defaultValue: "Project Manager drives Claude Code and the GitHub CLI on this Mac. These checks make sure both are installed and signed in."
    )
    public var requiredHeader = String(
        localized: "Setup.Section.Required",
        defaultValue: "Required"
    )
    public var optionalHeader = String(
        localized: "Setup.Section.Optional",
        defaultValue: "Optional"
    )
    public var checkAgain = String(
        localized: "Setup.Action.CheckAgain",
        defaultValue: "Check again"
    )
    public var howToFix = String(
        localized: "Setup.Fix.Header",
        defaultValue: "How to fix"
    )
    public var learnMore = String(
        localized: "Setup.Fix.LearnMore",
        defaultValue: "Learn more"
    )
    public var copyCommand = String(
        localized: "Setup.Fix.CopyCommand",
        defaultValue: "Copy the command into Terminal:"
    )

    public static let standard = SetupText()

    public init() {}
}

@MainActor
public protocol SetupViewModel: AnyObject, Observable {
    var text: SetupText { get }
    var checks: [SetupCheck] { get }
    var isChecking: Bool { get }
    var hasRun: Bool { get }
    var requiredChecks: [SetupCheck] { get }
    var optionalChecks: [SetupCheck] { get }
    var missingRequiredCount: Int { get }
    var summary: String { get }
    var continueTitle: String { get }
    func runChecks() async
    /// Remembers that setup was seen, so launch stops opening the window.
    func markCompleted() async
}

extension SetupViewModel {
    public var requiredChecks: [SetupCheck] {
        checks.filter { $0.isRequired && $0.status != .notApplicable }
    }

    public var optionalChecks: [SetupCheck] {
        checks.filter { !$0.isRequired && $0.status != .notApplicable }
    }

    public var missingRequiredCount: Int {
        requiredChecks.filter {
            if case .ok = $0.status { false } else { true }
        }.count
    }

    public var summary: String {
        let count = missingRequiredCount
        guard count > 0 else {
            return String(
                localized: "Setup.Summary.Ready",
                defaultValue: "Everything's ready."
            )
        }
        return String(
            localized: "Setup.Summary.Missing",
            defaultValue: "\(count) required items need attention."
        )
    }

    public var continueTitle: String {
        missingRequiredCount == 0
            ? String(
                localized: "Setup.Action.Continue",
                defaultValue: "Continue"
            )
            : String(
                localized: "Setup.Action.ContinueAnyway",
                defaultValue: "Continue anyway"
            )
    }
}

@Observable
public final class DefaultSetupViewModel: SetupViewModel {
    private let workspace: Workspace
    private let setup: any SetupService
    private let store: any SettingsStore
    private let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "App",
        category: "Setup"
    )

    public let text = SetupText.standard
    public private(set) var checks: [SetupCheck] = []
    public private(set) var isChecking = false
    public private(set) var hasRun = false

    public init(
        workspace: Workspace,
        setupService: any SetupService,
        settingsStore: any SettingsStore
    ) {
        self.workspace = workspace
        self.setup = setupService
        self.store = settingsStore
    }

    public func runChecks() async {
        guard !isChecking else { return }
        isChecking = true
        checks = await setup.runChecks()
        hasRun = true
        isChecking = false
    }

    public func markCompleted() async {
        workspace.settings.hasCompletedSetup = true
        do {
            try await store.save(workspace.settings)
        } catch {
            logger.error("Save failed: \(error.localizedDescription)")
        }
    }
}

@Observable
public final class MockSetupViewModel: SetupViewModel {
    public let text = SetupText.standard
    public var checks: [SetupCheck]
    public var isChecking: Bool
    public var hasRun: Bool
    public private(set) var completedCount = 0

    public init(
        checks: [SetupCheck] = [],
        isChecking: Bool = false,
        hasRun: Bool = true
    ) {
        self.checks = checks
        self.isChecking = isChecking
        self.hasRun = hasRun
    }

    public func runChecks() async {}

    public func markCompleted() async { completedCount += 1 }
}
