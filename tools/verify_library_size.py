from __future__ import annotations

import argparse
import functools
import http.server
import shutil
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
	prepare_consumer,
	run_command,
)


BASELINE_MARKER = "[GameKit][LibrarySize] baseline"
GAMEKIT_MARKER = "[GameKit][LibrarySize] gamekit"
RESOURCE_ARCHIVE_SUFFIXES = {".arcd", ".arci", ".dmanifest"}
BASELINE_SCRIPT = f'''function init(self)
\ttimer.delay(0.1, false, function()
\t\tprint("{BASELINE_MARKER}")
\t\tmsg.post("@system:", "exit", {{ code = 0 }})
\tend)
end
'''
GAMEKIT_SCRIPT = f'''local event = require("gamekit.core.event")
local version = require("gamekit.version")

function init(self)
\tlocal bus = event.new()
\tlocal delivered = 0
\tevent.on(bus, "probe", function()
\t\tdelivered = delivered + 1
\tend)
\tevent.emit(bus, "probe")
\tassert(delivered == 1)
\tassert(version.STRING == "1.0.0")
\ttimer.delay(0.1, false, function()
\t\tprint("{GAMEKIT_MARKER} version=" .. version.STRING)
\t\tmsg.post("@system:", "exit", {{ code = 0 }})
\tend)
end
'''


def configure_probe(consumer_root: Path, *, include_gamekit: bool) -> None:
	project_path = consumer_root / "game.project"
	lines = project_path.read_text(encoding="utf-8").splitlines()
	configured: list[str] = []
	for line in lines:
		if not include_gamekit and line.startswith("dependencies#0 = "):
			continue
		if not include_gamekit and line.startswith("dependencies#"):
			prefix, value = line.split(" = ", 1)
			index = int(prefix.removeprefix("dependencies#")) - 1
			line = f"dependencies#{index} = {value}"
		configured.append(line)
	project_path.write_text("\n".join(configured) + "\n", encoding="utf-8")
	(consumer_root / "main/bootstrap.script").write_text(
		GAMEKIT_SCRIPT if include_gamekit else BASELINE_SCRIPT,
		encoding="utf-8",
	)


def find_executable(bundle_root: Path) -> Path:
	candidates = sorted(bundle_root.rglob("*.exe"))
	if len(candidates) != 1:
		raise FileNotFoundError(f"expected one bundled executable, found {len(candidates)}")
	return candidates[0]


def tree_bytes(root: Path) -> int:
	return sum(path.stat().st_size for path in root.rglob("*") if path.is_file())


def resource_archive_bytes(bundle_root: Path) -> int:
	return sum(
		path.stat().st_size
		for path in bundle_root.rglob("*")
		if path.is_file() and path.suffix in RESOURCE_ARCHIVE_SUFFIXES
	)


def build_probe(
	consumer_root: Path,
	bob_prefix: list[str],
	label: str,
	variant: str,
	timeout: float,
) -> tuple[int, int]:
	bundle_root = consumer_root / "bundle"
	result = run_command(
		[
			*bob_prefix,
			"--root",
			str(consumer_root),
			"--archive",
			"--platform",
			"x86_64-win32",
			"--variant",
			variant,
			"--bundle-output",
			str(bundle_root),
			"resolve",
			"distclean",
			"build",
			"bundle",
		],
		consumer_root,
		timeout,
		echo=False,
	)
	if result.returncode != 0:
		print(result.stdout, end="")
		print(result.stderr, end="", file=sys.stderr)
		raise RuntimeError(f"{label} Bob build failed with exit code {result.returncode}")
	executable = find_executable(bundle_root)
	runtime = run_command([str(executable)], executable.parent, timeout, echo=False)
	output = runtime.stdout + runtime.stderr
	expected_marker = GAMEKIT_MARKER if label == "gamekit" else BASELINE_MARKER
	if runtime.returncode != 0 or expected_marker not in output:
		print(output, end="", file=sys.stderr)
		raise RuntimeError(f"{label} runtime did not complete its marker contract")
	return resource_archive_bytes(bundle_root), tree_bytes(bundle_root)


def verify(
	project_root: Path,
	consumer_project: Path | None,
	bob_jar: Path | None,
	bob_classpath: Path | None,
	java: Path,
	variant: str,
	timeout: float,
) -> None:
	if not java.is_file():
		raise FileNotFoundError(f"Java executable does not exist: {java}")
	bob_prefix = bob_command(java, bob_jar, bob_classpath)
	with tempfile.TemporaryDirectory(prefix="gamekit_size_", ignore_cleanup_errors=True) as temporary_directory:
		temporary_root = Path(temporary_directory)
		archive_path = temporary_root / f"gamekit-{gamekit_version(project_root)}.zip"
		digest, file_count = build_release_archive(project_root, archive_path)
		handler = functools.partial(QuietHandler, directory=str(temporary_root))
		server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), handler)
		thread = threading.Thread(target=server.serve_forever, daemon=True)
		thread.start()
		try:
			archive_url = f"http://127.0.0.1:{server.server_port}/{archive_path.name}"
			baseline_root = temporary_root / "baseline"
			gamekit_root = temporary_root / "gamekit_probe"
			prepare_consumer(consumer_project, baseline_root, archive_url)
			prepare_consumer(consumer_project, gamekit_root, archive_url)
			configure_probe(baseline_root, include_gamekit=False)
			configure_probe(gamekit_root, include_gamekit=True)
			baseline_archive, baseline_bundle = build_probe(
				baseline_root,
				bob_prefix,
				"baseline",
				variant,
				timeout,
			)
			gamekit_archive, gamekit_bundle = build_probe(
				gamekit_root,
				bob_prefix,
				"gamekit",
				variant,
				timeout,
			)
			print(
				f"GameKit compiled size A/B passed version={gamekit_version(project_root)} "
				f"files={file_count} sha256={digest}"
			)
			print(
				f"resource_archive baseline={baseline_archive}B gamekit={gamekit_archive}B "
				f"delta={gamekit_archive - baseline_archive}B"
			)
			print(
				f"bundle_tree baseline={baseline_bundle}B gamekit={gamekit_bundle}B "
				f"delta={gamekit_bundle - baseline_bundle}B"
			)
		finally:
			server.shutdown()
			server.server_close()
			thread.join(timeout=5)


def main() -> int:
	parser = argparse.ArgumentParser(description="Measure minimal compiled GameKit consumer overhead.")
	parser.add_argument("--project-root", type=Path, default=DEFAULT_PROJECT_ROOT)
	consumer_group = parser.add_mutually_exclusive_group()
	consumer_group.add_argument("--consumer-project", type=Path)
	consumer_group.add_argument("--generate-consumer", action="store_true")
	bob_group = parser.add_mutually_exclusive_group(required=True)
	bob_group.add_argument("--bob-jar", type=Path)
	bob_group.add_argument("--bob-classpath", type=Path)
	parser.add_argument("--java", type=Path, default=Path("java"))
	parser.add_argument("--variant", choices=("headless", "debug", "release"), default="headless")
	parser.add_argument("--timeout", type=float, default=300.0)
	args = parser.parse_args()
	java = args.java if args.java.is_absolute() else Path(shutil.which(str(args.java)) or args.java)
	try:
		consumer_project = None
		if not args.generate_consumer:
			consumer_project = (args.consumer_project or DEFAULT_CONSUMER_PROJECT).resolve()
		verify(
			args.project_root.resolve(),
			consumer_project,
			args.bob_jar.resolve() if args.bob_jar is not None else None,
			args.bob_classpath.resolve() if args.bob_classpath is not None else None,
			java.resolve(),
			args.variant,
			args.timeout,
		)
	except (OSError, RuntimeError, ValueError) as error:
		print(f"ERROR: {error}", file=sys.stderr)
		return 1
	return 0


if __name__ == "__main__":
	sys.exit(main())
