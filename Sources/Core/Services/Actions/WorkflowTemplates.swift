import Foundation

/// Contents of the workflows the Build and Test agents propose in a pull
/// request. The app never writes them to a repository itself.
nonisolated public enum WorkflowTemplates {
    public static let buildPath = ".github/workflows/pm-build.yml"
    public static let testPath = ".github/workflows/pm-test.yml"

    public static func contents(for role: AgentRole) -> String? {
        switch role {
        case .build: build
        case .test: test
        default: nil
        }
    }

    public static let build = template(name: "Build", action: "build")
    public static let test = template(name: "Test", action: "test")

    private static func template(name: String, action: String) -> String {
        """
        name: \(name)

        on:
          workflow_dispatch:
            inputs:
              pr:
                description: Pull request number
                required: true
                type: string

        jobs:
          \(action):
            runs-on: [self-hosted, macOS, pm]
            steps:
              - uses: actions/checkout@v4
                with:
                  ref: refs/pull/${{ inputs.pr }}/head
              - name: \(name)
                env:
                  # The agent sets the project and scheme.
                  PM_PROJECT: App.xcodeproj
                  PM_SCHEME: App
                run: |
                  set -o pipefail
                  xcodebuild -project "$PM_PROJECT" -scheme "$PM_SCHEME" \\
                    -destination 'platform=macOS' -quiet \(action) \\
                    | xcbeautify
        """
    }
}
