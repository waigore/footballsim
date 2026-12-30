import importlib.util
import json
import tempfile
import unittest
from pathlib import Path

_SCRIPT = Path(__file__).resolve().parent / "coverage_shard_merge.py"
_SPEC = importlib.util.spec_from_file_location("coverage_shard_merge", _SCRIPT)
merge = importlib.util.module_from_spec(_SPEC)
_SPEC.loader.exec_module(merge)


class CoverageUnionTest(unittest.TestCase):
    def test_an_unreported_branch_keeps_its_zero(self):
        plan = {"files": [{"file_id": 0, "path": "res://a.gd"}]}
        reports = [{"files": [{"file_id": 0, "hits": {"0": 3}}]}]
        hits = merge.union_hits(plan, reports)
        self.assertEqual(hits[0], {"0": 3})

    def test_workers_covering_separate_files_are_joined(self):
        plan = {"files": [{"file_id": 0, "path": "res://a.gd"},
                          {"file_id": 1, "path": "res://b.gd"}]}
        reports = [{"files": [{"file_id": 0, "hits": {"0": 1}}]},
                   {"files": [{"file_id": 1, "hits": {"1": 2}}]}]
        hits = merge.union_hits(plan, reports)
        self.assertEqual(hits, {0: {"0": 1}, 1: {"1": 2}})

    def test_a_stray_file_id_is_refused(self):
        plan = {"files": [{"file_id": 0, "path": "res://a.gd"}]}
        reports = [{"files": [{"file_id": 7, "hits": {"0": 1}}]}]
        with self.assertRaises(merge.CoverageMergeError):
            merge.union_hits(plan, reports)

    def test_a_run_merges_from_its_artifacts(self):
        with tempfile.TemporaryDirectory() as tmp:
            run = Path(tmp) / "run"
            native = run / "native"
            native.mkdir(parents=True)
            plan = {"version": 10, "files": [
                {"file_id": 0, "path": "res://a.gd",
                 "lines": [{"line": 1, "id": 0, "type": "line"}]},
                {"file_id": 1, "path": "res://b.gd",
                 "lines": [{"line": 1, "id": 0, "type": "line"}]},
            ]}
            (native / "plan.json").write_text(json.dumps(plan))
            (native / "suite-0000.coverage.json").write_text(json.dumps(
                {"version": 1, "files": [{"file_id": 0, "hits": {"0": 1}},
                                         {"file_id": 1, "hits": {}}]}))
            merged = merge.merge_run(run, "native", run / "native" / "plan.json", run / "coverage")
            covered, total = merge.summary(plan, merged)
            self.assertEqual((covered, total), (1, 2))
            self.assertTrue((run / "coverage" / "coverage.json").is_file())


if __name__ == "__main__":
    unittest.main()
