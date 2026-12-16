nonisolated public struct MockPipelineEngine: PipelineEngine {
    public let actions: [PipelineAction]

    public init(actions: [PipelineAction] = []) {
        self.actions = actions
    }

    public func actions(for snapshot: PipelineSnapshot) -> [PipelineAction] {
        actions
    }
}
