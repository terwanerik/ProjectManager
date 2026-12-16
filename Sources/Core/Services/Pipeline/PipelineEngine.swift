nonisolated public protocol PipelineEngine: Sendable {
    /// Synchronous and pure: the same snapshot gives the same actions.
    func actions(for snapshot: PipelineSnapshot) -> [PipelineAction]
}
