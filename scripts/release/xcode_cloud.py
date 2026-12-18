"""Pure helpers that pick things out of App Store Connect Xcode Cloud JSON."""


def pick_build_run(runs_json, sha, tag):
    """Newest run for `sha` started by `tag`; a branch build of the same commit doesn't get the tag's version."""
    refs = {
        item["id"]: item.get("attributes", {})
        for item in runs_json.get("included", [])
        if item.get("type") == "scmGitReferences"
    }
    for run in runs_json.get("data", []):
        commit = run.get("attributes", {}).get("sourceCommit") or {}
        if commit.get("commitSha") != sha:
            continue
        rel = (run.get("relationships", {}).get("sourceBranchOrTag") or {}).get("data") or {}
        ref = refs.get(rel.get("id"), {})
        if ref.get("kind", "TAG") == "TAG" and (
            ref.get("name") == tag or ref.get("canonicalName") == f"refs/tags/{tag}"
        ):
            return run
    return None


def pick_archive_actions(actions_json):
    return [
        action
        for action in actions_json.get("data", [])
        if action.get("attributes", {}).get("actionType") == "ARCHIVE"
    ]


def pick_notarized_artifact(artifacts):
    """The fileName fallback exists because the API's fileType for the notarized app was not STAPLED_NOTARIZED_ARCHIVE in a real run."""
    for artifact in artifacts:
        if artifact.get("attributes", {}).get("fileType") == "STAPLED_NOTARIZED_ARCHIVE":
            return artifact
    for artifact in artifacts:
        name = (artifact.get("attributes", {}).get("fileName") or "").lower()
        if "notarized" in name and name.endswith(".zip"):
            return artifact
    return None
