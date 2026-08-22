from __future__ import annotations

import tempfile
import unittest
import zipfile
from pathlib import Path

from tools.package_gamekit import (
	build_release_archive,
	gamekit_version,
	validate_export_boundary,
	validate_release_metadata,
)


class GameKitPackageTest(unittest.TestCase):
	def setUp(self) -> None:
		self.project_root = Path(__file__).resolve().parents[1]

	def test_library_boundary_is_self_contained(self) -> None:
		self.assertEqual([], validate_export_boundary(self.project_root))

	def test_version_is_semantic(self) -> None:
		self.assertRegex(gamekit_version(self.project_root), r"^\d+\.\d+\.\d+$")
		self.assertEqual([], validate_release_metadata(self.project_root))

	def test_release_metadata_rejects_version_drift(self) -> None:
		with tempfile.TemporaryDirectory() as directory:
			project_root = Path(directory)
			(project_root / "gamekit").mkdir()
			(project_root / "gamekit/version.lua").write_text('M.STRING = "0.6.0"\n', encoding="utf-8")
			(project_root / "CHANGELOG.md").write_text("## [0.6.0]\n", encoding="utf-8")
			(project_root / "game.project").write_text(
				"[gamekit]\n"
				"integration_test = 0\n"
				"fx_benchmark = 0\n"
				"library_benchmark = 0\n\n"
				"[library]\n"
				"include_dirs = gamekit\n\n"
				"[project]\n"
				"version = 0.6.1\n",
				encoding="utf-8",
			)
			self.assertIn(
				"game.project version 0.6.1 does not match gamekit.version 0.6.0",
				validate_release_metadata(project_root),
			)

	def test_release_archive_is_reproducible(self) -> None:
		with tempfile.TemporaryDirectory() as directory:
			first = Path(directory) / "first.zip"
			second = Path(directory) / "second.zip"
			first_digest, first_count = build_release_archive(self.project_root, first)
			second_digest, second_count = build_release_archive(self.project_root, second)
			self.assertEqual(first_digest, second_digest)
			self.assertEqual(first_count, second_count)
			self.assertEqual(first.read_bytes(), second.read_bytes())
			with zipfile.ZipFile(first) as archive:
				self.assertIn("LICENSE.md", archive.namelist())

	def test_release_metadata_requires_root_license(self) -> None:
		with tempfile.TemporaryDirectory() as directory:
			project_root = Path(directory)
			(project_root / "gamekit").mkdir()
			(project_root / "gamekit/version.lua").write_text(
				'M.MAJOR = 1\nM.MINOR = 0\nM.PATCH = 0\nM.STRING = "1.0.0"\n',
				encoding="utf-8",
			)
			(project_root / "CHANGELOG.md").write_text("## [1.0.0]\n", encoding="utf-8")
			(project_root / "game.project").write_text(
				"[gamekit]\n"
				"integration_test = 0\n"
				"fx_benchmark = 0\n"
				"library_benchmark = 0\n\n"
				"[library]\n"
				"include_dirs = gamekit\n\n"
				"[project]\n"
				"version = 1.0.0\n",
				encoding="utf-8",
			)
			self.assertIn(
				"release must contain exactly one root LICENSE, LICENSE.md, or LICENSE.txt",
				validate_release_metadata(project_root),
			)


if __name__ == "__main__":
	unittest.main()
