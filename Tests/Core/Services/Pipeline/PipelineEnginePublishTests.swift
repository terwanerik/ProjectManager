import Foundation
import Testing
@testable import ProjectManager

struct PipelineEnginePublishTests {
    private typealias F = PipelineFixtures

    private func publishRun(
        _ id: Int,
        conclusion: WorkflowConclusion? = .failure
    ) -> WorkflowRun {
        WorkflowRun(
            id: id,
            repositoryID: F.repository.id,
            workflowName: "Publish",
            workflowPath: ".github/workflows/pm-publish.yml",
            role: nil,
            headBranch: "main",
            headSHA: "1234567890",
            status: .completed,
            conclusion: conclusion,
            url: URL(filePath: "/run"),
            createdAt: F.now,
            pullRequestNumber: nil
        )
    }

    private func settings(autoPublish: Bool) -> RepositorySettings {
        var settings = RepositorySettings.defaults(for: F.repository.id)
        settings.autoPublish = autoPublish
        return settings
    }

    @Test func failedPublishFilesAnIssue() {
        let actions = F.actions(
            F.snapshot(
                workflowRuns: [publishRun(9)],
                settings: settings(autoPublish: true)
            )
        )
        #expect(
            actions == [
                .fileIssue(
                    title: "Publish failed on 1234567",
                    body: "file:///run\n\nFiled by Publish.",
                    sourceRunID: 9
                ),
                .markProcessed(commentID: 9)
            ]
        )
    }

    @Test func processedRunFilesNothing() {
        #expect(
            F.actions(
                F.snapshot(
                    workflowRuns: [publishRun(9)],
                    processed: [9],
                    settings: settings(autoPublish: true)
                )
            ).isEmpty
        )
    }

    @Test func autoPublishOffFilesNothing() {
        #expect(
            F.actions(
                F.snapshot(
                    workflowRuns: [publishRun(9)],
                    settings: settings(autoPublish: false)
                )
            ).isEmpty
        )
    }

    @Test func successfulPublishFilesNothing() {
        #expect(
            F.actions(
                F.snapshot(
                    workflowRuns: [publishRun(9, conclusion: .success)],
                    settings: settings(autoPublish: true)
                )
            ).isEmpty
        )
    }
}
