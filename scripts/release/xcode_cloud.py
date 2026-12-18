"""Pure helpers that pick things out of App Store Connect Xcode Cloud JSON."""


def _ref_name(value):
    if isinstance(value, dict):
        return value.get("name") or value.get("canonicalName")
    return value


def pick_build_run(runs_json, sha, tag):
    """Newest run built from `sha`, preferring one whose ref is `tag`.

    The API lists runs newest first (sort=-number). Returns None if no run
    matches yet.
    """
    matches = [
        run
        for run in runs_json.get("data", [])
        if (run.get("attributes", {}).get("sourceCommit") or {}).get("commitSha") == sha
    ]
    for run in matches:
        if _ref_name(run.get("attributes", {}).get("sourceBranchOrTag")) == tag:
            return run
    return matches[0] if matches else None


def pick_archive_action(actions_json):
    for action in actions_json.get("data", []):
        if action.get("attributes", {}).get("actionType") == "ARCHIVE":
            return action
    return None


def pick_stapled_artifact(artifacts_json):
    for artifact in artifacts_json.get("data", []):
        if artifact.get("attributes", {}).get("fileType") == "STAPLED_NOTARIZED_ARCHIVE":
            return artifact
    return None
