from __future__ import annotations

import tempfile
import unittest
from pathlib import Path

from tools.verify_library_consumer import (
	DEFAULT_ARCHIVE_URL,
	OPTIONAL_DEPENDENCIES,
	create_generated_consumer,
	prepare_consumer,
)


class EmptyConsumerProjectTest(unittest.TestCase):
	def setUp(self) -> None:
		self.temporary_directory = tempfile.TemporaryDirectory()
		self.source = Path(self.temporary_directory.name) / "source"
		create_generated_consumer(self.source)

	def tearDown(self) -> None:
		self.temporary_directory.cleanup()

	def test_prepares_empty_project_with_temporary_archive_url(self) -> None:
		with tempfile.TemporaryDirectory() as directory:
			destination = Path(directory) / "consumer"
			archive_url = "http://127.0.0.1:8123/gamekit-1.0.0.zip"
			prepare_consumer(self.source, destination, archive_url)
			project_text = (destination / "game.project").read_text(encoding="utf-8")
			self.assertIn(archive_url, project_text)
			self.assertNotIn(DEFAULT_ARCHIVE_URL, project_text)
			self.assertEqual(
				DEFAULT_ARCHIVE_URL,
				self._source_project_text().split("dependencies#0 = ", 1)[1].splitlines()[0],
			)

	def test_optional_ui_dependencies_only_modify_temporary_copy(self) -> None:
		with tempfile.TemporaryDirectory() as directory:
			destination = Path(directory) / "consumer"
			prepare_consumer(
				self.source,
				destination,
				"http://127.0.0.1:8123/gamekit-1.0.0.zip",
				include_optional_ui=True,
			)
			project_text = (destination / "game.project").read_text(encoding="utf-8")
			for dependency in OPTIONAL_DEPENDENCIES:
				self.assertIn(dependency, project_text)
			for dependency in OPTIONAL_DEPENDENCIES:
				self.assertNotIn(dependency, self._source_project_text())
			bootstrap = (destination / "main/bootstrap.script").read_text(encoding="utf-8")
			self.assertIn('require("gamekit.ui.druid_adapter")', bootstrap)

	def _source_project_text(self) -> str:
		return (self.source / "game.project").read_text(encoding="utf-8")

	def test_can_generate_ci_consumer_without_external_workspace(self) -> None:
		with tempfile.TemporaryDirectory() as directory:
			destination = Path(directory) / "consumer"
			archive_url = "http://127.0.0.1:8123/gamekit-1.0.0.zip"
			prepare_consumer(None, destination, archive_url)
			self.assertTrue((destination / "main/bootstrap.script").is_file())
			self.assertIn(archive_url, (destination / "game.project").read_text(encoding="utf-8"))


if __name__ == "__main__":
	unittest.main()
