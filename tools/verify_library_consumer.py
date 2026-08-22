from __future__ import annotations

import argparse
import functools
import http.server
import shutil
import subprocess
import sys
import tempfile
import threading
from pathlib import Path

DEFAULT_PROJECT_ROOT = Path(__file__).resolve().parents[1]
if str(DEFAULT_PROJECT_ROOT) not in sys.path:
	sys.path.insert(0, str(DEFAULT_PROJECT_ROOT))

from tools.package_gamekit import build_release_archive, gamekit_version


PLACEHOLDER = "__GAMEKIT_ARCHIVE_URL__"
RUNTIME_MARKER = "[GameKit][LibraryConsumer] runtime smoke passed"


class QuietHandler(http.server.SimpleHTTPRequestHandler):
	def log_message(self, format: str, *args: object) -> None:
		return


def prepare_consumer(project_root: Path, destination: Path, archive_url: str) -> None:
	shutil.copytree(project_root / "tests/library_consumer", destination)
	project_path = destination / "game.project"
	text = project_path.read_text(encoding="utf-8")
	if text.count(PLACEHOLDER) != 1:
		raise ValueError("consumer fixture must contain exactly one archive URL placeholder")
	project_path.write_text(text.replace(PLACEHOLDER, archive_url), encoding="utf-8")


def run_command(
	command: list[str],
	working_directory: Path,
	timeout: float,
	*,
	echo: bool = True,
) -> subprocess.CompletedProcess[str]:
	result = subprocess.run(
		command,
		cwd=working_directory,
		capture_output=True,
		text=True,
		timeout=timeout,
		check=False,
	)
	if echo and result.stdout:
		print(result.stdout, end="")
	if echo and result.stderr:
		print(result.stderr, end="", file=sys.stderr)
	return result


def find_bundle_executable(consumer_root: Path) -> Path:
	candidates = sorted((consumer_root / "bundle").rglob("GameKitLibraryConsumer.exe"))
	if len(candidates) != 1:
		raise FileNotFoundError(f"expected one consumer executable, found {len(candidates)}")
	return candidates[0]


def bob_command(java: Path, bob_jar: Path | None, bob_classpath: Path | None) -> list[str]:
	if bob_jar is not None:
		if not bob_jar.is_file():
			raise FileNotFoundError(f"Bob JAR does not exist: {bob_jar}")
		return [str(java), "-jar", str(bob_jar)]
	if bob_classpath is not None:
		if not bob_classpath.is_file():
			raise FileNotFoundError(f"Bob classpath JAR does not exist: {bob_classpath}")
		return [str(java), "-cp", str(bob_classpath), "com.dynamo.bob.Bob"]
	raise ValueError("either a standalone Bob JAR or an Editor classpath JAR is required")


def verify(
	project_root: Path,
	bob_jar: Path | None,
	bob_classpath: Path | None,
	java: Path,
	platform: str,
	variant: str,
	build_only: bool,
	timeout: float,
) -> None:
	if not java.is_file():
		raise FileNotFoundError(f"Java executable does not exist: {java}")
	bob_prefix = bob_command(java, bob_jar, bob_classpath)
	with tempfile.TemporaryDirectory(prefix="gamekit_consumer_") as temporary_directory:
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
			prepare_consumer(project_root, consumer_root, archive_url)
			bob_result = run_command(
				[
					*bob_prefix,
					"--root",
					str(consumer_root),
					"--archive",
					"--platform",
					platform,
					"--variant",
					variant,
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
			if build_only:
				print(
					f"GameKit independent consumer build passed version={gamekit_version(project_root)} "
					f"platform={platform} variant={variant} files={file_count} sha256={digest}"
				)
				return
			if platform != "x86_64-win32":
				raise ValueError("runtime verification is currently supported only for x86_64-win32")
			executable = find_bundle_executable(consumer_root)
			runtime_result = run_command([str(executable)], executable.parent, timeout)
			combined = runtime_result.stdout + runtime_result.stderr
			if runtime_result.returncode != 0:
				raise RuntimeError(f"consumer runtime failed with exit code {runtime_result.returncode}")
			if RUNTIME_MARKER not in combined:
				raise RuntimeError("consumer runtime did not print the expected smoke marker")
			print(
				f"GameKit independent consumer passed version={gamekit_version(project_root)} "
				f"platform={platform} variant={variant} "
				f"files={file_count} sha256={digest}"
			)
		finally:
			server.shutdown()
			server.server_close()
			thread.join(timeout=5)


def main() -> int:
	parser = argparse.ArgumentParser(description="Build and run the independent GameKit Defold consumer.")
	parser.add_argument("--project-root", type=Path, default=DEFAULT_PROJECT_ROOT)
	bob_group = parser.add_mutually_exclusive_group(required=True)
	bob_group.add_argument("--bob-jar", type=Path, help="Standalone bob.jar invoked with java -jar.")
	bob_group.add_argument(
		"--bob-classpath",
		type=Path,
		help="Defold Editor JAR containing com.dynamo.bob.Bob, invoked with java -cp.",
	)
	parser.add_argument("--java", type=Path, default=Path("java"))
	parser.add_argument("--platform", default="x86_64-win32")
	parser.add_argument(
		"--variant",
		choices=("headless", "debug", "release"),
		default="headless",
		help="Engine bundle variant; headless is the deterministic CI default.",
	)
	parser.add_argument("--build-only", action="store_true")
	parser.add_argument("--timeout", type=float, default=300.0)
	args = parser.parse_args()
	java = args.java if args.java.is_absolute() else Path(shutil.which(str(args.java)) or args.java)
	try:
		bob_jar = args.bob_jar.resolve() if args.bob_jar is not None else None
		bob_classpath = args.bob_classpath.resolve() if args.bob_classpath is not None else None
		verify(
			args.project_root.resolve(),
			bob_jar,
			bob_classpath,
			java.resolve(),
			args.platform,
			args.variant,
			args.build_only,
			args.timeout,
		)
	except (OSError, RuntimeError, ValueError, subprocess.TimeoutExpired) as error:
		print(f"ERROR: {error}", file=sys.stderr)
		return 1
	return 0


if __name__ == "__main__":
	sys.exit(main())
