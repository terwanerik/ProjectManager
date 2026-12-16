import Foundation

public actor DefaultActionsService: ActionsService {
    private let http: ActionsHTTP

    public init(http: ActionsHTTP) {
        self.http = http
    }

    public func workflows(
        in repository: Repository
    ) async throws(ActionsError) -> [WorkflowFile] {
        let items: [ContentItem]
        do throws(ActionsError) {
            items = try await http.decode(
                [ContentItem].self,
                "/repos/\(repository.id)/contents/.github/workflows"
            )
        } catch {
            if error == .notFound { return [] }
            throw error
        }
        return items
            .filter { $0.type == "file" && $0.name.hasSuffix(".yml") }
            .map {
                WorkflowFile(
                    path: $0.path,
                    name: ActionsMapping.displayName(of: $0.name),
                    isManaged: $0.name.hasPrefix("pm-")
                )
            }
    }

    public func runs(
        in repository: Repository
    ) async throws(ActionsError) -> [WorkflowRun] {
        let page = try await http.decode(
            RunsPage.self,
            "/repos/\(repository.id)/actions/runs?per_page=30"
        )
        return page.workflowRuns.compactMap {
            Self.makeRun($0, repositoryID: repository.id)
        }
    }

    public func dispatch(
        workflowPath: String,
        ref: String,
        inputs: [String: String],
        in repository: Repository
    ) async throws(ActionsError) {
        let file = ActionsMapping.fileName(of: workflowPath)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let body: Data
        do {
            body = try encoder.encode(DispatchBody(ref: ref, inputs: inputs))
        } catch {
            throw .decoding(error.localizedDescription)
        }
        _ = try await http.data(
            "POST",
            "/repos/\(repository.id)/actions/workflows/\(file)/dispatches",
            body: body
        )
    }

    public func log(of run: WorkflowRun) async throws(ActionsError) -> String {
        let base = "/repos/\(run.repositoryID)/actions"
        let jobs = try await http.decode(
            JobsPage.self,
            "\(base)/runs/\(run.id)/jobs"
        )
        let job = jobs.jobs.first { $0.conclusion == "failure" }
            ?? jobs.jobs.first
        guard let job else { throw .notFound }
        let data = try await http.data("GET", "\(base)/jobs/\(job.id)/logs")
        return String(decoding: data, as: UTF8.self)
    }

    // MARK: Mapping

    private nonisolated static func makeRun(
        _ dto: RunDTO,
        repositoryID: String
    ) -> WorkflowRun? {
        guard let url = URL(string: dto.htmlURL) else { return nil }
        // Runs of reusable workflows carry "path@ref".
        let path = dto.path.split(separator: "@").first.map(String.init)
            ?? dto.path
        let file = ActionsMapping.fileName(of: path)
        return WorkflowRun(
            id: dto.id,
            repositoryID: repositoryID,
            workflowName: dto.name
                ?? ActionsMapping.displayName(of: file),
            workflowPath: path,
            role: ActionsMapping.role(ofFile: file),
            headBranch: dto.headBranch ?? "",
            headSHA: dto.headSha,
            status: ActionsMapping.status(dto.status),
            conclusion: dto.conclusion.flatMap(ActionsMapping.conclusion),
            url: url,
            createdAt: dto.createdAt,
            pullRequestNumber: dto.pullRequests?.first?.number
        )
    }

    // MARK: DTOs

    private nonisolated struct ContentItem: Decodable {
        let name: String
        let path: String
        let type: String
    }

    private nonisolated struct RunsPage: Decodable {
        let workflowRuns: [RunDTO]

        enum CodingKeys: String, CodingKey {
            case workflowRuns = "workflow_runs"
        }
    }

    private nonisolated struct RunDTO: Decodable {
        let id: Int
        let name: String?
        let path: String
        let headBranch: String?
        let headSha: String
        let status: String?
        let conclusion: String?
        let htmlURL: String
        let createdAt: Date
        let pullRequests: [PullRequestRef]?

        enum CodingKeys: String, CodingKey {
            case id, name, path, status, conclusion
            case headBranch = "head_branch"
            case headSha = "head_sha"
            case htmlURL = "html_url"
            case createdAt = "created_at"
            case pullRequests = "pull_requests"
        }
    }

    private nonisolated struct PullRequestRef: Decodable {
        let number: Int
    }

    private nonisolated struct JobsPage: Decodable {
        let jobs: [JobDTO]
    }

    private nonisolated struct JobDTO: Decodable {
        let id: Int
        let conclusion: String?
    }

    private nonisolated struct DispatchBody: Encodable {
        let ref: String
        let inputs: [String: String]
    }
}
