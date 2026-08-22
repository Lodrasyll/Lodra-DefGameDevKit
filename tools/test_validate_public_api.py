from __future__ import annotations

import json
import tempfile
import unittest
from pathlib import Path

from tools.validate_public_api import validate_public_api


class PublicApiBaselineTest(unittest.TestCase):
	def setUp(self) -> None:
		self.project_root = Path(__file__).resolve().parents[1]

	def test_current_public_api_matches_baseline(self) -> None:
		self.assertEqual([], validate_public_api(self.project_root))

	def test_missing_export_is_rejected(self) -> None:
		with tempfile.TemporaryDirectory() as directory:
			project_root = Path(directory)
			(project_root / "gamekit/example").mkdir(parents=True)
			(project_root / "gamekit/example/module.lua").write_text(
				"local M = {}\n\nreturn M\n",
				encoding="utf-8",
			)
			(project_root / "gamekit/version.lua").write_text(
				'M.STRING = "0.6.0"\n',
				encoding="utf-8",
			)
			(project_root / "gamekit/API_BASELINE.json").write_text(
				json.dumps(
					{
						"schema_version": 1,
						"api_line": "0.6",
						"modules": {"gamekit.example.module": ["removed"]},
					}
				),
				encoding="utf-8",
			)
			self.assertEqual(
				["public API export is missing: gamekit.example.module.removed"],
				validate_public_api(project_root),
			)

	def test_api_line_mismatch_is_rejected(self) -> None:
		with tempfile.TemporaryDirectory() as directory:
			project_root = Path(directory)
			(project_root / "gamekit/example").mkdir(parents=True)
			(project_root / "gamekit/example/module.lua").write_text(
				"local M = {}\n\nreturn M\n",
				encoding="utf-8",
			)
			(project_root / "gamekit/version.lua").write_text(
				'M.STRING = "1.0.0"\n',
				encoding="utf-8",
			)
			(project_root / "gamekit/API_BASELINE.json").write_text(
				json.dumps(
					{
						"schema_version": 1,
						"api_line": "0.6",
						"modules": {"gamekit.example.module": []},
					}
				),
				encoding="utf-8",
			)
			self.assertEqual(
				["public API baseline line '0.6' does not match package line '1'"],
				validate_public_api(project_root),
			)


if __name__ == "__main__":
	unittest.main()
