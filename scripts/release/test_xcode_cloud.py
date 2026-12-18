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

    def test_archive_action(self):
        actions = {"data": [
            {"id": "a", "attributes": {"actionType": "BUILD"}},
            {"id": "b", "attributes": {"actionType": "ARCHIVE"}},
        ]}
        self.assertEqual(xcode_cloud.pick_archive_action(actions)["id"], "b")
        self.assertIsNone(xcode_cloud.pick_archive_action({"data": []}))

    def test_stapled_artifact(self):
        artifacts = {"data": [
            {"id": "a", "attributes": {"fileType": "ARCHIVE"}},
            {"id": "b", "attributes": {"fileType": "STAPLED_NOTARIZED_ARCHIVE"}},
        ]}
        self.assertEqual(xcode_cloud.pick_stapled_artifact(artifacts)["id"], "b")
        self.assertIsNone(xcode_cloud.pick_stapled_artifact({"data": artifacts["data"][:1]}))


if __name__ == "__main__":
    unittest.main()
