import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import xcode_cloud  # noqa: E402


def run(id, sha, ref=None):
    return {"id": id, "attributes": {"sourceCommit": {"commitSha": sha}, "sourceBranchOrTag": ref}}


class PickTests(unittest.TestCase):
    def test_run_matches_sha(self):
        runs = {"data": [run("1", "bbb"), run("2", "aaa")]}
        self.assertEqual(xcode_cloud.pick_build_run(runs, "aaa", "v1.0")["id"], "2")

    def test_run_prefers_tag(self):
        runs = {"data": [run("1", "aaa", {"name": "main"}), run("2", "aaa", {"name": "v1.0"})]}
        self.assertEqual(xcode_cloud.pick_build_run(runs, "aaa", "v1.0")["id"], "2")

    def test_run_falls_back_to_first_match(self):
        runs = {"data": [run("1", "aaa", {"name": "main"}), run("2", "aaa")]}
        self.assertEqual(xcode_cloud.pick_build_run(runs, "aaa", "v1.0")["id"], "1")

    def test_run_none(self):
        self.assertIsNone(xcode_cloud.pick_build_run({"data": [run("1", "bbb")]}, "aaa", "v1"))
        self.assertIsNone(xcode_cloud.pick_build_run({}, "aaa", "v1"))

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
