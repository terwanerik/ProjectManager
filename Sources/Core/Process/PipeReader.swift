import Foundation
import Synchronization

/// Collects everything a pipe delivers until EOF. Each chunk also goes
/// to `onData` (stream uses it for lines); EOF is an empty read.
nonisolated public final class PipeReader: Sendable {
    private typealias Result = (data: Data, timedOut: Bool)
    private typealias Waiter = CheckedContinuation<Result, Never>

    private struct State {
        var data = Data()
        var isFinished = false
        var timedOut = false
        var waiters: [Waiter] = []
    }

    private let handle: FileHandle
    private let onData: @Sendable (Data) -> Void
    private let state = Mutex(State())

    public init(
        _ handle: FileHandle,
        onData: @escaping @Sendable (Data) -> Void = { _ in }
    ) {
        self.handle = handle
        self.onData = onData
        handle.readabilityHandler = { [self] readable in
            receive(from: readable)
        }
    }

    /// Everything read, once EOF arrived or `timeout` passed; true in
    /// `timedOut` when EOF never came.
    public func result(
        waitingAtMost timeout: Duration
    ) async -> (data: Data, timedOut: Bool) {
        let timer = Task { [self] in
            do {
                try await Task.sleep(for: timeout)
            } catch {
                return
            }
            finish(timedOut: true)
        }
        let value = await withCheckedContinuation {
            (continuation: Waiter) in
            let ready = state.withLock { state -> Result? in
                if state.isFinished {
                    return (state.data, state.timedOut)
                }
                state.waiters.append(continuation)
                return nil
            }
            if let ready { continuation.resume(returning: ready) }
        }
        timer.cancel()
        return value
    }

    private func receive(from readable: FileHandle) {
        let data = readable.availableData
        guard !data.isEmpty else {
            finish(timedOut: false)
            return
        }
        let accepted = state.withLock { state -> Bool in
            guard !state.isFinished else { return false }
            state.data.append(data)
            return true
        }
        if accepted { onData(data) }
    }

    private func finish(timedOut: Bool) {
        handle.readabilityHandler = nil
        let done = state.withLock { state -> (Result, [Waiter])? in
            guard !state.isFinished else { return nil }
            state.isFinished = true
            state.timedOut = timedOut
            let waiters = state.waiters
            state.waiters = []
            return ((state.data, timedOut), waiters)
        }
        guard let done else { return }
        for waiter in done.1 { waiter.resume(returning: done.0) }
    }
}
