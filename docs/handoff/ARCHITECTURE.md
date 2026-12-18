# Architecture contracts (v1)

Written by the orchestrator. Every coder builds against this file. If something
here is wrong or missing, stop and report; don't invent around it.

Module: one app target `ProjectManager` (+ `Tests`). Swift 6, default actor
isolation `MainActor`, approachable concurrency on (so a plain `nonisolated
async` func runs on the **caller's** actor: real off-main work lives in an
`actor` or an `@concurrent` func).

## Deviations from CLAUDE.md (recorded on purpose)
- **No SwiftData.** GitHub is the truth; the app keeps a settings JSON file
  (the coordinator edits the same file) and run records as JSON. The
  "repository" layer is `Workspace` (in-memory, `@Observable`).
- **Icons:** our SVG glyphs, never SF Symbols (product rule).
- **Not sandboxed**, Hardened Runtime on (it spawns `gh`, `git`, `claude`, `rex`).

## Folders (under `Sources/`)
```
App/                     ProjectManagerApp, AppEnvironment (composition root), Demo
Core/DesignSystem/       Tokens/, Glyph/, Components/, Snapshots/
Core/Models/             value types below, one per file
Core/Data/               Workspace, DemoData
Core/Process/            ProcessRunner, ExecutableLocator
Core/Services/<Name>/    protocol + Mock (+ Default<Name> from Phase 2)
Features/<Name>/         ViewModels/, Views/ (Shell, Repositories, Board,
                         Agents, Actions, Coordinator, Settings)
Resources/               Assets.xcassets, Localizable.xcstrings, scripts
Project/                 Info.plist, entitlements
```
Tests mirror this under `Tests/`.
The test host always uses the demo environment
(`LaunchMode`), never live services; both test plans also pass `--demo`.

## Shared rules for every coder
- Access: `public` or `private` only. Value types `nonisolated public struct …:
  Sendable, Hashable, Codable` unless noted.
- Services: `nonisolated public protocol X: Sendable`, all I/O methods
  `async throws(XError)`. `Default<X>` is a `public actor`. `Mock<X>` is a
  `public actor` that takes seed data in `init`, has `public var` results and
  `error: XError?` (thrown when set), setters `public func setX(_:)`, and
  records calls in `public private(set) var calls: [String]`.
- Error enums: `nonisolated public enum XError: Error, LocalizedError, Equatable`.
- Processes only through `ProcessRunner` (never `Process` elsewhere, never
  `waitUntilExit`). Executables found through `ExecutableLocator` (GUI apps get
  no shell `PATH`).
- Logging: `private let logger = Logger(subsystem: Bundle.main.bundleIdentifier
  ?? "App", category: "<Type>")`. Never log tokens, issue or comment bodies.
- UI text: `String(localized: "Feature.Component.Name", defaultValue: "Text")`,
  owned by ViewModels. `scripts/gen-strings.py` collects them.
- Views: one dependency (the ViewModel), `@State` only for that, tokens from
  `Palette`, `Padding`, `Radius`, `Font.pm*`, glyphs from `Glyph`. No literal
  colours, radii, paddings or font sizes. No `Image(systemName:)`.
- Every view file has `#Preview`s with mock ViewModels: empty, typical, long
  strings, light and dark (`.preferredColorScheme(.dark)`). Window-level
  previews add `.shottyLayout(.screen)`.
- ViewModels: `protocol XViewModel: AnyObject, Observable` + `@Observable
  public final class DefaultXViewModel` + `@Observable public final class
  MockXViewModel`. Child VMs through factories with an `associatedtype`.
- Tests: Swift Testing, `@MainActor` where touching main-actor types.
- Max line length 80, tabs or 4 spaces consistently per file.

## Design system (Phase 1)
- `Palette` (`nonisolated public enum`, `public static let x: Color`), from
  `Assets.xcassets/Palette/*.colorset` (namespace folder, light + dark):
  `windowBackground, contentBackground, columnBackground, cardBackground,
  separator, controlBackground, ink, ink2, onAccent, accentSoft,
  agentCoordinator, agentTriage, agentComment, agentCode, agentBuild,
  agentTest, ok, fail, attention, attentionSoft, failSoft`. `accent` is the
  asset `AccentColor` (use `Color.accentColor`). `glass-bg` is not ported.
- `Padding`: `xxs 4, xs 8, s 12, m 16, l 20, xl 32` (space-1…6).
- `Radius`: `segment 2, control 8, card 12, panel 18, window 26`.
- `Font`: `pmLargeTitle (.largeTitle.bold()), pmTitle (.title2.bold()),
  pmHeadline, pmBody, pmCallout, pmCaption, pmLog (.system(.callout,
  design: .monospaced)), pmRef (.system(.caption, design: .monospaced)
  .weight(.medium))`.
- `GlyphName: String, CaseIterable` (one case per `design/glyphs/*.svg`) and
  `Glyph(_ name:, size: Glyph.Size = .inline)` view; `.inline` = 13pt,
  `.toolbar` = 16pt, scaled with `@ScaledMetric`. `Image(glyph:)` initializer.
  Assets in `Assets.xcassets/Glyph/` (provides namespace, preserve vector
  data, render as template).
- `AgentRole` view helpers: `role.color: Color`, `role.glyph: GlyphName`.
- Components made in Phase 1: `AgentBadge(role:running:)`,
  `RelayTrack(progress:labelled:)`.

## Models (`Core/Models/`, one type per file)
```swift
struct Repository: Identifiable  // id = "owner/name"
  id: String, owner: String, name: String, isPrivate: Bool,
  defaultBranch: String
enum IssueStatus: String, CaseIterable   // backlog, todo, inProgress,
  // inReview, done, notPlanned, duplicate
  static let boardColumns: [IssueStatus]  // first five
  init(gitHubName: String?)  // nil, "Draft", "Backlog" → .backlog;
                             // unknown → .backlog
  var gitHubName: String     // "Backlog", "Todo", "In progress", …
  var isClosed: Bool
enum IssueType: String  // bug, enhancement, documentation
enum IssueLabel  // static let ready = "ready", blocked = "blocked"
struct Issue: Identifiable   // id = number
  number: Int, nodeID: String, repositoryID: String, title: String,
  body: String, author: String, status: IssueStatus, labels: [String],
  assignees: [String], pullRequestNumber: Int?, updatedAt: Date
  var id: Int; var type: IssueType?; var isReady: Bool; var isBlocked: Bool
enum CheckState: String  // none, pending, passing, failing
enum PullRequestState: String  // open, merged, closed
struct PullRequest: Identifiable  // id = number
  number, nodeID, repositoryID, title, headBranch, headSHA: String,
  isDraft: Bool, state: PullRequestState, checks: CheckState,
  issueNumber: Int?, changedFiles: [String]
struct Comment: Identifiable
  id: Int, issueNumber: Int, author: String, body: String, createdAt: Date
  var marker: AgentMarker?   // AgentMarker.parse(body)
struct AgentMarker
  role: AgentRole, runID: UUID
  static func parse(_ body: String) -> AgentMarker?
  func stamp(_ body: String) -> String
    // "🤖 " + body + "\n\n<!-- pm:agent=<role> run=<uuid> -->"
enum AgentRole: String, CaseIterable  // coordinator, triage, comment, code,
                                      // build, test
  static let stages: [AgentRole]   // triage, code, build, test
  var name: String                 // localized "Triage"
  var defaultModel: ModelChoice    // runtime.md table
enum ModelChoice: String, CaseIterable  // opus, sonnet, haiku
  var cliName: String   // "claude-opus-5-5", "claude-sonnet-5-5",
                        // "claude-haiku-5-5"
  var displayName: String  // "Opus 5.5" …
enum StageState: String  // pending, running, done, failed, blocked
struct RelayProgress
  states: [AgentRole: StageState]   // only AgentRole.stages
  func state(of: AgentRole) -> StageState   // default .pending
enum RunState: String  // queued, running, succeeded, failed, needsInput,
                       // stopped
  var isActive: Bool   // queued, running
enum StopReason: String  // user, timeLimit
struct AgentRun: Identifiable
  id: UUID, repositoryID: String, issueNumber: Int?, role: AgentRole,
  model: ModelChoice, state: RunState, sessionID: UUID, attempt: Int,
  startedAt: Date, endedAt: Date?, worktreePath: String?, branch: String?,
  summary: String, stopReason: StopReason?, resumedAt: Date?
enum LogKind: String  // user, assistant, tool, toolResult, system, error
struct LogEntry: Identifiable
  id: Int (line index), date: Date?, kind: LogKind, text: String
enum WorkflowRunStatus: String  // queued, inProgress, completed
enum WorkflowConclusion: String // success, failure, cancelled, skipped
struct WorkflowRun: Identifiable
  id: Int, repositoryID, workflowName, workflowPath: String,
  role: AgentRole?  // .build or .test when ours
  headBranch: String, headSHA: String, status: WorkflowRunStatus,
  conclusion: WorkflowConclusion?, url: URL, createdAt: Date,
  pullRequestNumber: Int?
struct WorkflowFile: Identifiable  // id = path
  path: String, name: String, isManaged: Bool
enum RunnerState: Hashable  // notInstalled, offline, idle, busy(job: String),
                            // failed(message: String)
enum AllowedUsers: Hashable  // collaborators, list([String])
struct RepositorySettings: Identifiable  // id = repositoryID
  repositoryID: String, pollInterval: Int (seconds, 300),
  models: [AgentRole: ModelChoice], attemptLimit: Int (3),
  timeLimitMinutes: Int (60), allowedUsers: AllowedUsers (.collaborators),
  requireWorkflowApproval: Bool (true), autoPublish: Bool (false),
  runnerEnabled: Bool (true), isPaused: Bool (false),
  approvedChanges: [String]   // "<pr>@<headSHA>"
  static func defaults(for repositoryID: String) -> RepositorySettings
  func model(for: AgentRole) -> ModelChoice
struct AppSettings
  claudePath: String (""), rexEnabled: Bool (true),
  notificationsEnabled: Bool (true), launchAtLogin: Bool (true),
  repositories: [RepositorySettings]
  static let defaults
  func settings(for repositoryID: String) -> RepositorySettings
struct DiffLine: Identifiable  // id: Int, kind: added/removed/unchanged,
                               // text
enum QuestionKind: Hashable  // answer, approval(prNumber: Int, sha: String)
struct Question: Identifiable
  id: Int (comment id or pr number), repositoryID, issueNumber: Int,
  role: AgentRole, prompt: String, options: [String], kind: QuestionKind
enum MessageAuthor: String  // you, coordinator, tool
struct CoordinatorMessage: Identifiable
  id: String, author: MessageAuthor, text: String, date: Date?
struct HistoryEvent: Identifiable
  id: String, role: AgentRole?, text: String, date: Date
enum ConnectionState: Hashable  // online, offline,
                                // rateLimited(until: Date)
```

## Services (`Core/Services/<Name>/`, protocol + Mock in Phase 1)
```swift
// Process (Core/Process)
struct ProcessOutput  // status: Int32, stdout: String, stderr: String
enum ProcessEvent     // line(String), errorLine(String), exit(Int32)
protocol ProcessRunner
  func run(_ executable: URL, arguments: [String], directory: URL?,
           environment: [String: String]?, stdin: String?)
       async throws(ProcessError) -> ProcessOutput
  func stream(_ executable: URL, arguments: [String], directory: URL?,
              environment: [String: String]?) -> ProcessStream
  // ProcessStream: events: AsyncStream<ProcessEvent>, terminate()
protocol ExecutableLocator
  func locate(_ name: String) async throws(ProcessError) -> URL
  // checks overrides, /opt/homebrew/bin, /usr/local/bin, ~/.local/bin,
  // then `/bin/zsh -lc "command -v <name>"`

// GitHub
protocol TokenProvider
  func token() async throws(GitHubError) -> String  // `gh auth token`
protocol GitHubService
  func currentUser() async throws(GitHubError) -> String
  func repositories() async throws(GitHubError) -> [Repository]
  func issues(in: Repository, etag: String?)
       async throws(GitHubError) -> IssuePage
       // IssuePage: issues: [Issue]? (nil = not modified), etag: String?,
       //            rateLimit: RateLimit (remaining: Int, reset: Date)
  func comments(on issue: Int, in: Repository)
       async throws(GitHubError) -> [Comment]
  func pullRequests(in: Repository) async throws(GitHubError) -> [PullRequest]
  func collaborators(in: Repository) async throws(GitHubError) -> [String]
  func setStatus(_: IssueStatus, of: Issue) async throws(GitHubError)
  func addLabel(_: String, to issue: Int, in: Repository) async throws
  func removeLabel(_: String, from issue: Int, in: Repository) async throws
  func postComment(_ body: String, on issue: Int, in: Repository)
       async throws(GitHubError) -> Comment
  func createIssue(title: String, body: String, in: Repository)
       async throws(GitHubError) -> Issue
  func setReadyForReview(_: PullRequest) async throws(GitHubError)
  func convertToDraft(_: PullRequest) async throws(GitHubError)
  // Deliberately absent: merge, close, assign.
enum GitHubError  // notSignedIn, rateLimited(until: Date), offline,
                  // notFound, statusUnavailable, http(Int), decoding(String)

// Agents
struct AgentRunRequest
  run: AgentRun, prompt: String, worktree: URL, settingsFile: URL,
  resume: Bool, timeLimit: Duration
enum AgentEvent  // started(sessionID: UUID), log(LogEntry),
                 // finished(AgentOutcome)
struct AgentOutcome  // exitCode: Int32, resultText: String,
                     // costUSD: Double?, timedOut: Bool
protocol AgentRunner
  func start(_: AgentRunRequest) async -> AsyncStream<AgentEvent>
  func stop(runID: UUID) async
protocol WorktreeService
  func prepare(_: Repository, clone: URL, issue: Int, branch: String)
       async throws(WorktreeError) -> URL
  func hasUnpushedWork(at: URL) async throws(WorktreeError) -> Bool
  func remove(at: URL, discardingWork: Bool) async throws(WorktreeError)
       // throws .unpushedWork unless discardingWork
  func worktrees() async throws(WorktreeError) -> [URL]
enum WorktreeError  // gitFailed(String), unpushedWork, notFound,
                    // notARepository
protocol LogStore
  func entries(sessionID: UUID, worktree: URL) async -> [LogEntry]
  func follow(sessionID: UUID, worktree: URL) async
       -> AsyncStream<[LogEntry]>
protocol RunStore
  func load() async throws(RunStoreError) -> [AgentRun]
  func save(_: [AgentRun]) async throws(RunStoreError)

// Pipeline (pure)
struct PipelineSnapshot
  repository: Repository, settings: RepositorySettings, issues: [Issue],
  comments: [Int: [Comment]], pullRequests: [PullRequest],
  runs: [AgentRun], workflowRuns: [WorkflowRun], allowedUsers: Set<String>,
  processedCommentIDs: Set<Int>, now: Date
enum AgentTask: Hashable  // triageNew, triageFailure(workflowRunID: Int),
  // triageComment(commentID: Int), code(brief: String?),
  // answerComment(commentID: Int), writeWorkflow
enum PipelineAction: Hashable
  // startAgent(AgentRole, issue: Int, task: AgentTask)
  // setStatus(issue: Int, IssueStatus)
  // addLabel(issue: Int, String), removeLabel(issue: Int, String)
  // dispatchWorkflow(AgentRole, pullRequest: Int)
  // setReadyForReview(pullRequest: Int)
  // convertToDraft(pullRequest: Int)
  // askUser(Question)
  // stopRun(UUID)
  // markProcessed(commentID: Int)
protocol PipelineEngine
  func actions(for: PipelineSnapshot) -> [PipelineAction]   // sync, pure

// Actions and runner
protocol ActionsService
  func workflows(in: Repository) async throws(ActionsError) -> [WorkflowFile]
  func runs(in: Repository) async throws(ActionsError) -> [WorkflowRun]
  func dispatch(workflowPath: String, ref: String,
                inputs: [String: String], in: Repository)
       async throws(ActionsError)
  func log(of run: WorkflowRun) async throws(ActionsError) -> String
protocol RunnerService
  func state(for: Repository) async -> RunnerState
  func install(for: Repository) async throws(RunnerError)
  func start(for: Repository) async throws(RunnerError)
  func stop(for: Repository) async
  func restart(for: Repository) async throws(RunnerError)

// Coordinator and settings
protocol CoordinatorService
  func isAvailable() async -> Bool          // rex installed + server up
  func open(for: Repository, clone: URL) async throws(CoordinatorError)
  func send(_ text: String, to: Repository) async throws(CoordinatorError)
  func transcript(for: Repository) async -> AsyncStream<[CoordinatorMessage]>
protocol SettingsStore
  func load() async throws(SettingsError) -> AppSettings
  func save(_: AppSettings) async throws(SettingsError)
  func proposal() async -> AppSettings?   // settings.proposed.json
  func proposals() async -> AsyncStream<AppSettings?>
  func applyProposal() async throws(SettingsError)
  func discardProposal() async throws(SettingsError)
```
Files: `~/Library/Application Support/Project Manager/` holds `settings.json`,
`settings.proposed.json` (the coordinator writes only this one), `runs.json`,
`worktrees/<owner>/<name>/<issue>`, `memory/<owner>/<name>`,
`coordinator/<owner>-<name>.command`. `AppPaths` (Core) owns these URLs and
takes a root URL so tests use a temp folder. Clones are the user's own local
folders, not under Application Support.

## Workspace (`Core/Data/Workspace.swift`)
`@Observable @MainActor public final class Workspace`: the in-memory store the
ViewModels read. Fields: `account: String?`, `connection: ConnectionState`,
`repositories: [Repository]` (tracked), `available: [Repository]` (to add),
`issues: [String: [Issue]]`, `pullRequests: [String: [PullRequest]]`,
`comments: [String: [Int: [Comment]]]`, `runs: [AgentRun]`,
`logs: [UUID: [LogEntry]]`, `workflowRuns: [String: [WorkflowRun]]`,
`workflows: [String: [WorkflowFile]]`, `runnerStates: [String: RunnerState]`,
`settings: AppSettings`, `settingsProposal: AppSettings?`,
`coordinator: [String: [CoordinatorMessage]]`,
`history: [String: [Int: [HistoryEvent]]]`, `questions: [Question]`,
`isPaused: Bool`.
Derived: `issues(in:status:)`, `progress(for: Issue) -> RelayProgress`,
`activeRuns(in:)`, `questionCount`, `question(for: Issue)`.
`DemoData.workspace()` returns the screenshot sample (TabBook + Commons,
issues #131–#152, runs, workflow runs, coordinator transcript).
