public actor MockActionsService: ActionsService {
    public var workflowFiles: [String: [WorkflowFile]]
    public var workflowRuns: [String: [WorkflowRun]]
    public var logText: String
    public var error: ActionsError?
    public private(set) var calls: [String] = []

    public init(
        workflows: [String: [WorkflowFile]] = [:],
        runs: [String: [WorkflowRun]] = [:],
        logText: String = "Build failed: 2 errors"
    ) {
        self.workflowFiles = workflows
        self.workflowRuns = runs
        self.logText = logText
    }

    public func setWorkflows(
        _ value: [WorkflowFile],
        for repositoryID: String
    ) {
        workflowFiles[repositoryID] = value
    }
    public func setRuns(_ value: [WorkflowRun], for repositoryID: String) {
        workflowRuns[repositoryID] = value
    }
    public func setLogText(_ text: String) { logText = text }
    public func setError(_ error: ActionsError?) { self.error = error }

    public func workflows(
        in repository: Repository
    ) async throws(ActionsError) -> [WorkflowFile] {
        calls.append("workflows \(repository.id)")
        if let error { throw error }
        return workflowFiles[repository.id] ?? []
    }

    public func runs(
        in repository: Repository
    ) async throws(ActionsError) -> [WorkflowRun] {
        calls.append("runs \(repository.id)")
        if let error { throw error }
        return workflowRuns[repository.id] ?? []
    }

    public func dispatch(
        workflowPath: String,
        ref: String,
        inputs: [String: String],
        in repository: Repository
    ) async throws(ActionsError) {
        calls.append("dispatch \(repository.id) \(workflowPath) \(ref)")
        if let error { throw error }
    }

    public func log(of run: WorkflowRun) async throws(ActionsError) -> String {
        calls.append("log \(run.id)")
        if let error { throw error }
        return logText
    }
}
