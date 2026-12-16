nonisolated public protocol ActionsService: Sendable {
    func workflows(
        in repository: Repository
    ) async throws(ActionsError) -> [WorkflowFile]
    func runs(
        in repository: Repository
    ) async throws(ActionsError) -> [WorkflowRun]
    func dispatch(
        workflowPath: String,
        ref: String,
        inputs: [String: String],
        in repository: Repository
    ) async throws(ActionsError)
    func log(of run: WorkflowRun) async throws(ActionsError) -> String
}
