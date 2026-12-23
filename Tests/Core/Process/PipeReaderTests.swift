import Foundation
import Testing
@testable import ProjectManager

@MainActor
struct PipeReaderTests {
    @Test func pipeReaderReturnsDataAtEOF() async throws {
        let pipe = Pipe()
        let reader = PipeReader(pipe.fileHandleForReading)
        try pipe.fileHandleForWriting.write(contentsOf: Data("abc".utf8))
        try pipe.fileHandleForWriting.close()
        let result = await reader.result(waitingAtMost: .seconds(2))
        #expect(result.data == Data("abc".utf8))
        #expect(!result.timedOut)
    }

    @Test func pipeReaderTimesOutWithoutEOF() async throws {
        let pipe = Pipe()
        let reader = PipeReader(pipe.fileHandleForReading)
        try pipe.fileHandleForWriting.write(contentsOf: Data("x".utf8))
        let result = await reader.result(waitingAtMost: .milliseconds(200))
        try pipe.fileHandleForWriting.close()
        #expect(result.data == Data("x".utf8))
        #expect(result.timedOut)
    }
}
