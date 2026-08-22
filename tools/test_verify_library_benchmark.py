from __future__ import annotations

import unittest

from tools.verify_library_benchmark import parse_sample


class LibraryBenchmarkParserTest(unittest.TestCase):
	def test_parse_sample_returns_locked_fields(self) -> None:
		output = (
			"INFO: start\n"
			"[GameKit][LibraryBenchmark] version=1.0.0 services=13 "
			"init_cpu_ms=2.000 lua_before_kb=180.000 lua_after_kb=646.551 "
			"lua_delta_kb=466.551 memory_before_bytes=18767872 "
			"memory_after_bytes=19613696 memory_delta_bytes=845824\n"
		)
		self.assertEqual((2.0, 466.551, 845824), parse_sample(output))

	def test_parse_sample_rejects_ambiguous_output(self) -> None:
		marker = (
			"[GameKit][LibraryBenchmark] init_cpu_ms=2.000 "
			"lua_delta_kb=466.551 memory_delta_bytes=845824\n"
		)
		with self.assertRaisesRegex(RuntimeError, "expected one benchmark marker"):
			parse_sample(marker + marker)


if __name__ == "__main__":
	unittest.main()
