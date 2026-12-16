public struct RunnerFooter: Equatable {
    public let text: String
    public let isOnline: Bool
    public let canRestart: Bool

    public init(text: String, isOnline: Bool, canRestart: Bool) {
        self.text = text
        self.isOnline = isOnline
        self.canRestart = canRestart
    }
}
