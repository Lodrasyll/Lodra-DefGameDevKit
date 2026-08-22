from __future__ import annotations

import unittest
from pathlib import Path

from tools.validate_gamekit import LuaDataError, LuaDataParser, ValidationReport, validate_project, validate_story


class LuaDataParserTest(unittest.TestCase):
	def test_parses_data_only_table(self) -> None:
		value = LuaDataParser(
			'return { id = "chapter_one", enabled = true, values = { 1, 2.5, false } }',
			"memory.lua",
		).parse()
		self.assertEqual("chapter_one", value["id"])
		self.assertEqual([1, 2.5, False], value["values"])

	def test_rejects_global_execution(self) -> None:
		with self.assertRaises(LuaDataError):
			LuaDataParser('return require("unsafe")', "memory.lua").parse()


class StoryValidationTest(unittest.TestCase):
	def test_reports_missing_localization_and_unknown_target(self) -> None:
		story = {
			"id": "test_story",
			"entry": "start",
			"nodes": {
				"start": [
					{
						"type": "say",
						"speaker_id": "guide",
						"text_key": "story.test.missing",
					},
					{"type": "jump", "target": "unknown"},
				]
			},
		}
		report = ValidationReport()
		validate_story(story, "/memory.lua", {}, report)
		self.assertFalse(report.valid)
		self.assertTrue(any("missing localization" in error for error in report.errors))
		self.assertTrue(any("unknown node" in error for error in report.errors))

	def test_current_project_passes(self) -> None:
		project_root = Path(__file__).resolve().parents[1]
		report = validate_project(project_root)
		self.assertTrue(report.valid, report.errors)


if __name__ == "__main__":
	unittest.main()
