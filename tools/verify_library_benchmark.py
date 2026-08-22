from __future__ import annotations

import argparse
import functools
import http.server
import re
import shutil
import statistics
import sys
import tempfile
import threading
from pathlib import Path

DEFAULT_PROJECT_ROOT = Path(__file__).resolve().parents[1]
if str(DEFAULT_PROJECT_ROOT) not in sys.path:
	sys.path.insert(0, str(DEFAULT_PROJECT_ROOT))

from tools.package_gamekit import build_release_archive, gamekit_version
from tools.verify_library_consumer import (
	DEFAULT_CONSUMER_PROJECT,
	QuietHandler,
	bob_command,
	find_bundle_executable,
	prepare_consumer,
	run_command,
)


BENCHMARK_MARKER = "[GameKit][LibraryBenchmark]"
SAMPLE_PATTERN = re.compile(
	r"init_cpu_ms=(?P<cpu>-?[0-9.]+).*?"
	r"lua_delta_kb=(?P<lua>-?[0-9.]+).*?"
	r"memory_delta_bytes=(?P<memory>-?[0-9]+)"
)


def configure_benchmark_consumer(consumer_root: Path) -> None:
	project_path = consumer_root / "game.project"
	text = project_path.read_text(encoding="utf-8")
	old = "main_collection = /main/main.collectionc"
	new = "main_collection = /gamekit/tests/library_benchmark.collectionc"
	if text.count(old) != 1:
		raise ValueError("consumer fixture must contain exactly one main collection setting")
	project_path.write_text(text.replace(old, new), encoding="utf-8")


def parse_sample(output: str) -> tuple[float, float, int]:
	marker_lines = [line for line in output.splitlines() if BENCHMARK_MARKER in line]
	if len(marker_lines) != 1:
		raise RuntimeError(f"expected one benchmark marker, found {len(marker_lines)}")
	match = SAMPLE_PATTERN.search(marker_lines[0])
	if match is None:
		raise RuntimeError("benchmark marker did not match the numeric output contract")
	return float(match.group("cpu")), float(match.group("lua")), int(match.group("memory"))


def summarize(name: str, values: list[float | int], unit: str) -> str:
	return (
		f"{name}_median={statistics.median(values):.3f}{unit} "
		f"{name}_min={min(values):.3f}{unit} "
		f"{name}_max={max(values):.3f}{unit}"
	)


def verify(
	project_root: Path,
	consumer_project: Path | None,
	bob_jar: Path | None,
	bob_classpath: Path | None,
	java: Path,
	samples: int,
	timeout: float,
) -> None:
	if samples < 1:
		raise ValueError("samples must be at least 1")
	if not java.is_file():
		raise FileNotFoundError(f"Java executable does not exist: {java}")
	bob_prefix = bob_command(java, bob_jar, bob_classpath)
	with tempfile.TemporaryDirectory(
		prefix="gamekit_benchmark_",
		ignore_cleanup_errors=True,
	) as temporary_directory:
		temporary_root = Path(temporary_directory)
		archive_path = temporary_root / f"gamekit-{gamekit_version(project_root)}.zip"
		digest, file_count = build_release_archive(project_root, archive_path)
		handler = functools.partial(QuietHandler, directory=str(temporary_root))
		server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), handler)
		thread = threading.Thread(target=server.serve_forever, daemon=True)
		thread.start()
		try:
			archive_url = f"http://127.0.0.1:{server.server_port}/{archive_path.name}"
			consumer_root = temporary_root / "consumer"
			prepare_consumer(consumer_project, consumer_root, archive_url)
			configure_benchmark_consumer(consumer_root)
			bob_result = run_command(
				[
					*bob_prefix,
					"--root",
					str(consumer_root),
					"--archive",
					"--platform",
					"x86_64-win32",
					"--variant",
					"headless",
					"--bundle-output",
					str(consumer_root / "bundle"),
					"resolve",
					"distclean",
					"build",
					"bundle",
				],
				consumer_root,
				timeout,
				echo=False,
			)
			if bob_result.returncode != 0:
				if bob_result.stdout:
					print(bob_result.stdout, end="")
				if bob_result.stderr:
					print(bob_result.stderr, end="", file=sys.stderr)
				raise RuntimeError(f"Bob failed with exit code {bob_result.returncode}")
			executable = find_bundle_executable(consumer_root)
			cpu_values: list[float] = []
			lua_values: list[float] = []
			memory_values: list[int] = []
			for sample_index in range(1, samples + 1):
				runtime_result = run_command(
					[str(executable)],
					executable.parent,
					timeout,
					echo=False,
				)
				combined = runtime_result.stdout + runtime_result.stderr
				if runtime_result.returncode != 0:
					raise RuntimeError(
						f"benchmark runtime sample {sample_index} failed with exit code {runtime_result.returncode}"
					)
				cpu, lua, memory = parse_sample(combined)
				cpu_values.append(cpu)
				lua_values.append(lua)
				memory_values.append(memory)
				print(
					f"sample={sample_index}/{samples} init_cpu_ms={cpu:.3f} "
					f"lua_delta_kb={lua:.3f} memory_delta_bytes={memory}"
				)
			print(
				f"GameKit library benchmark passed version={gamekit_version(project_root)} "
				f"samples={samples} files={file_count} sha256={digest}"
			)
			print(summarize("init_cpu_ms", cpu_values, "ms"))
			print(summarize("lua_delta_kb", lua_values, "KB"))
			print(summarize("memory_delta_bytes", memory_values, "B"))
		finally:
			server.shutdown()
			server.server_close()
			thread.join(timeout=5)


def main() -> int:
	parser = argparse.ArgumentParser(description="Run fresh-process GameKit Library composition benchmarks.")
	parser.add_argument("--project-root", type=Path, default=DEFAULT_PROJECT_ROOT)
	consumer_group = parser.add_mutually_exclusive_group()
	consumer_group.add_argument("--consumer-project", type=Path)
	consumer_group.add_argument("--generate-consumer", action="store_true")
	bob_group = parser.add_mutually_exclusive_group(required=True)
	bob_group.add_argument("--bob-jar", type=Path)
	bob_group.add_argument("--bob-classpath", type=Path)
	parser.add_argument("--java", type=Path, default=Path("java"))
	parser.add_argument("--samples", type=int, default=10)
	parser.add_argument("--timeout", type=float, default=300.0)
	args = parser.parse_args()
	java = args.java if args.java.is_absolute() else Path(shutil.which(str(args.java)) or args.java)
	try:
		consumer_project = None
		if not args.generate_consumer:
			consumer_project = (args.consumer_project or DEFAULT_CONSUMER_PROJECT).resolve()
		bob_jar = args.bob_jar.resolve() if args.bob_jar is not None else None
		bob_classpath = args.bob_classpath.resolve() if args.bob_classpath is not None else None
		verify(
			args.project_root.resolve(),
			consumer_project,
			bob_jar,
			bob_classpath,
			java.resolve(),
			args.samples,
			args.timeout,
		)
	except (OSError, RuntimeError, ValueError) as error:
		print(f"ERROR: {error}", file=sys.stderr)
		return 1
	return 0


if __name__ == "__main__":
	sys.exit(main())
