public enum CoordinatorMode: Hashable {
    /// Messages are sent to a Rex session.
    case rex
    /// The session runs in Terminal; the app follows the transcript.
    case terminal
}
