import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import xcode_cloud  # noqa: E402


def run(id, sha, ref_id=None):
    data = {"type": "scmGitReferences", "id": ref_id} if ref_id else None
    return {
        "id": id,
        "attributes": {"sourceCommit": {"commitSha": sha}},
        "relationships": {"sourceBranchOrTag": {"data": data}},
    }


def ref(id, name, kind):
    prefix = "refs/tags/" if kind == "TAG" else "refs/heads/"
    return {
        "type": "scmGitReferences",
        "id": id,
        "attributes": {"name": name, "canonicalName": prefix + name, "kind": kind},
    }


class PickTests(unittest.TestCase):
    def test_run_prefers_tag_over_newer_branch_run(self):
        runs = {
            "data": [run("1", "aaa", "r1"), run("2", "aaa", "r2")],
            "included": [ref("r1", "main", "BRANCH"), ref("r2", "v1.0", "TAG")],
        }
        self.assertEqual(xcode_cloud.pick_build_run(runs, "aaa", "v1.0")["id"], "2")

    def test_run_matches_canonical_name(self):
        tag_ref = ref("r1", "v1.0", "TAG")
        del tag_ref["attributes"]["name"]
        runs = {"data": [run("1", "aaa", "r1")], "included": [tag_ref]}
        self.assertEqual(xcode_cloud.pick_build_run(runs, "aaa", "v1.0")["id"], "1")

    def test_run_branch_only_is_none(self):
        runs = {"data": [run("1", "aaa", "r1")], "included": [ref("r1", "main", "BRANCH")]}
        self.assertIsNone(xcode_cloud.pick_build_run(runs, "aaa", "v1.0"))

    def test_run_none(self):
        runs = {"data": [run("1", "bbb", "r1")], "included": [ref("r1", "v1.0", "TAG")]}
        self.assertIsNone(xcode_cloud.pick_build_run(runs, "aaa", "v1.0"))
        self.assertIsNone(xcode_cloud.pick_build_run({}, "aaa", "v1.0"))

    def test_run_newest_of_two_tag_runs(self):
        runs = {
            "data": [run("1", "aaa", "r1"), run("2", "aaa", "r1")],
            "included": [ref("r1", "v1.0", "TAG")],
        }
        self.assertEqual(xcode_cloud.pick_build_run(runs, "aaa", "v1.0")["id"], "1")

    def test_archive_actions(self):
        actions = {"data": [
            {"id": "a", "attributes": {"actionType": "ARCHIVE"}},
            {"id": "b", "attributes": {"actionType": "BUILD"}},
            {"id": "c", "attributes": {"actionType": "ARCHIVE"}},
        ]}
        ids = [x["id"] for x in xcode_cloud.pick_archive_actions(actions)]
        self.assertEqual(ids, ["a", "c"])
        self.assertEqual(xcode_cloud.pick_archive_actions({"data": []}), [])

    def test_notarized_prefers_file_type(self):
        artifacts = [
            {"id": "a", "attributes": {"fileType": "ARCHIVE", "fileName": "X Notarized.zip"}},
            {"id": "b", "attributes": {"fileType": "STAPLED_NOTARIZED_ARCHIVE"}},
        ]
        self.assertEqual(xcode_cloud.pick_notarized_artifact(artifacts)["id"], "b")

    def test_notarized_falls_back_to_file_name(self):
        artifacts = [{"id": "a", "attributes": {
            "fileType": "ARCHIVE_EXPORT",
            "fileName": "Project Manager 0.0.1 (5) Notarized App.zip",
        }}]
        self.assertEqual(xcode_cloud.pick_notarized_artifact(artifacts)["id"], "a")

    def test_notarized_none(self):
        plain = [{"id": "a", "attributes": {
            "fileType": "ARCHIVE", "fileName": "Project Manager.xcarchive.zip",
        }}]
        self.assertIsNone(xcode_cloud.pick_notarized_artifact([]))
        self.assertIsNone(xcode_cloud.pick_notarized_artifact(plain))


if __name__ == "__main__":
    unittest.main()
