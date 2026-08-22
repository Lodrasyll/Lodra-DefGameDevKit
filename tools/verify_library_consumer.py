from __future__ import annotations

import argparse
import functools
import http.server
import os
import shutil
import subprocess
import sys
import tempfile
import threading
from pathlib import Path

DEFAULT_PROJECT_ROOT = Path(__file__).resolve().parents[1]
DEFAULT_CONSUMER_PROJECT = DEFAULT_PROJECT_ROOT.parent / "EmptyProJTest"
if str(DEFAULT_PROJECT_ROOT) not in sys.path:
	sys.path.insert(0, str(DEFAULT_PROJECT_ROOT))

from tools.package_gamekit import build_release_archive, gamekit_version


DEFAULT_ARCHIVE_URL = (
	"https://github.com/Lodrasyll/Lodra-DefGameDevKit/"
	"releases/download/1.0.0/gamekit-1.0.0.zip"
)
RUNTIME_MARKER = "[GameKit][LibraryConsumer] runtime smoke passed"
OPTIONAL_DEPENDENCIES = (
	"dependencies#4 = https://github.com/Insality/defold-event/archive/refs/tags/21.zip",
	"dependencies#5 = https://github.com/Insality/druid/archive/refs/tags/1.2.6.zip",
)
GENERATED_GAME_PROJECT = f'''[bootstrap]
main_collection = /main/main.collectionc

[input]
game_binding = /builtins/input/all.input_bindingc

[script]
shared_state = 1

[display]
width = 320
height = 180

[project]
title = GameKitLibraryConsumer
version = 0.0.0
dependencies#0 = {DEFAULT_ARCHIVE_URL}
dependencies#1 = https://github.com/Insality/defold-lang/archive/refs/tags/5.zip
dependencies#2 = https://github.com/britzl/defold-orthographic/archive/refs/tags/3.6.3.zip
dependencies#3 = https://github.com/Insality/defold-tweener/archive/refs/tags/6.zip
'''
GENERATED_COLLECTION = '''name: "main"
instances {
  id: "bootstrap"
  prototype: "/main/bootstrap.go"
}
scale_along_z: 0
'''
GENERATED_GAME_OBJECT = '''components {
  id: "bootstrap"
  component: "/main/bootstrap.script"
}
'''
GENERATED_BOOTSTRAP = '''local function run_smoke()
\tlocal event = require("gamekit.core.event")
\tlocal foundation_test = require("gamekit.tests.foundation_test")
\tlocal version = require("gamekit.version")
\tassert(version.STRING == "1.0.0", "unexpected GameKit version: " .. tostring(version.STRING))
\tassert(version.is_compatible(1, 0), "GameKit compatibility check failed")
\tfoundation_test.run()
\tlocal bus = event.new()
\tlocal observed = 0
\tlocal token = event.on(bus, "library.ready", function(payload)
\t\tobserved = payload.value
\tend)
\tassert(event.emit(bus, "library.ready", { value = 42 }) == 1, "event was not delivered")
\tassert(observed == 42, "event payload was not observed")
\tassert(event.off(bus, token), "event token was not removed")
\tprint("[GameKit][LibraryConsumer] runtime smoke passed version=" .. version.STRING)
\treturn true
end

function init(self)
\tlocal ok, failure = pcall(run_smoke)
\tif not ok then
\t\tprint("[GameKit][LibraryConsumer] runtime smoke failed: " .. tostring(failure))
\tend
\ttimer.delay(0.1, false, function()
\t\tmsg.post("@system:", "exit", { code = ok and 0 or 1 })
\tend)
end
'''


class QuietHandler(http.server.SimpleHTTPRequestHandler):
	def log_message(self, format: str, *args: object) -> None:
		return


def create_generated_consumer(destination: Path) -> None:
	main_root = destination / "main"
	main_root.mkdir(parents=True)
	(destination / "game.project").write_text(GENERATED_GAME_PROJECT, encoding="utf-8")
	(main_root / "main.collection").write_text(GENERATED_COLLECTION, encoding="utf-8")
	(main_root / "bootstrap.go").write_text(GENERATED_GAME_OBJECT, encoding="utf-8")
	(main_root / "bootstrap.script").write_text(GENERATED_BOOTSTRAP, encoding="utf-8")


def prepare_consumer(
	consumer_project: Path | None,
	destination: Path,
	archive_url: str,
	*,
	include_optional_ui: bool = False,
) -> None:
	if consumer_project is None:
		create_generated_consumer(destination)
	else:
		if not (consumer_project / "game.project").is_file():
			raise FileNotFoundError(f"consumer project does not contain game.project: {consumer_project}")
		shutil.copytree(
			consumer_project,
			destination,
			ignore=shutil.ignore_patterns(".deps", ".internal", "build", ".editor_settings"),
		)
	project_path = destination / "game.project"
	text = project_path.read_text(encoding="utf-8")
	if text.count(DEFAULT_ARCHIVE_URL) != 1:
		raise ValueError("EmptyProJTest must contain exactly one canonical GameKit release URL")
	text = text.replace(DEFAULT_ARCHIVE_URL, archive_url)
	if include_optional_ui:
		text = text.rstrip() + "\n" + "\n".join(OPTIONAL_DEPENDENCIES) + "\n"
	project_path.write_text(text, encoding="utf-8")
	if include_optional_ui:
		bootstrap_path = destination / "main/bootstrap.script"
		bootstrap = bootstrap_path.read_text(encoding="utf-8")
		needle = '\tlocal event = require("gamekit.core.event")\n'
		if bootstrap.count(needle) != 1:
			raise ValueError("consumer fixture must contain one core event require")
		bootstrap = bootstrap.replace(
			needle,
			needle
			+ '\tlocal druid_adapter = require("gamekit.ui.druid_adapter")\n'
			+ '\tassert(type(druid_adapter.new) == "function", "Druid adapter API is unavailable")\n',
		)
		bootstrap_path.write_text(bootstrap, encoding="utf-8")


def run_command(
	command: list[str],
	working_directory: Path,
	timeout: float,
	*,
	echo: bool = True,
	environment: dict[str, str] | None = None,
) -> subprocess.CompletedProcess[str]:
	result = subprocess.run(
		command,
		cwd=working_directory,
		capture_output=True,
		text=True,
		encoding="utf-8",
		errors="replace",
		timeout=timeout,
		check=False,
		env=environment,
	)
	if echo and result.stdout:
		print(result.stdout, end="")
	if echo and result.stderr:
		print(result.stderr, end="", file=sys.stderr)
	return result


def build_windows_ios_compat(project_root: Path, temporary_root: Path, timeout: float) -> Path:
	dotnet = shutil.which("dotnet")
	if dotnet is None:
		raise FileNotFoundError("dotnet is required for --windows-ios-compat")
	source_root = temporary_root / "windows_compat_source"
	output_root = temporary_root / "windows_compat_output"
	shutil.copytree(project_root / "tools/windows_compat", source_root)
	source_project = source_root / "CommandShim.csproj"
	build_environment = os.environ.copy()
	build_environment["DOTNET_CLI_HOME"] = str(temporary_root / "dotnet_home")
	build_environment["DOTNET_SKIP_FIRST_TIME_EXPERIENCE"] = "1"
	build_environment["DOTNET_NOLOGO"] = "1"
	build_environment["NUGET_PACKAGES"] = str(temporary_root / "nuget_packages")
	build_environment["APPDATA"] = str(temporary_root / "appdata")
	nuget_config = temporary_root / "NuGet.Config"
	nuget_config.write_text(
		"<?xml version=\"1.0\" encoding=\"utf-8\"?>\n"
		"<configuration><packageSources><clear /></packageSources></configuration>\n",
		encoding="utf-8",
	)
	sdk_result = run_command(
		[dotnet, "--version"],
		source_root,
		timeout,
		echo=False,
		environment=build_environment,
	)
	if sdk_result.returncode != 0:
		raise RuntimeError("unable to determine the installed .NET SDK version")
	sdk_major_text = sdk_result.stdout.strip().split(".", 1)[0]
	if not sdk_major_text.isdigit() or int(sdk_major_text) < 5:
		raise RuntimeError(f"unsupported .NET SDK version: {sdk_result.stdout.strip()}")
	target_framework = f"net{sdk_major_text}.0"
	project_text = source_project.read_text(encoding="utf-8")
	if project_text.count("<TargetFramework>net8.0</TargetFramework>") != 1:
		raise RuntimeError("Windows compatibility project must declare net8.0 exactly once")
	source_project.write_text(
		project_text.replace(
			"<TargetFramework>net8.0</TargetFramework>",
			f"<TargetFramework>{target_framework}</TargetFramework>",
		),
		encoding="utf-8",
	)
	result = run_command(
		[
			dotnet,
			"publish",
			str(source_project),
			"--configuration",
			"Release",
			"--output",
			str(output_root),
			"--framework",
			target_framework,
			"--configfile",
			str(nuget_config),
			"--nologo",
		],
		source_root,
		timeout,
		echo=False,
		environment=build_environment,
	)
	if result.returncode != 0:
		if result.stdout:
			print(result.stdout, end="")
		if result.stderr:
			print(result.stderr, end="", file=sys.stderr)
		raise RuntimeError(f"Windows iOS compatibility shim build failed with exit code {result.returncode}")
	app_host = output_root / "win_compat.exe"
	if not app_host.is_file():
		raise FileNotFoundError("Windows iOS compatibility shim did not produce win_compat.exe")
	shutil.copy2(app_host, output_root / "cp.exe")
	shutil.copy2(app_host, output_root / "zip.exe")
	return output_root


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
	consumer_project: Path | None,
	bob_jar: Path | None,
	bob_classpath: Path | None,
	java: Path,
	platform: str,
	variant: str,
	build_only: bool,
	bundle_format: str | None,
	windows_ios_compat: bool,
	include_optional_ui: bool,
	timeout: float,
) -> None:
	if not java.is_file():
		raise FileNotFoundError(f"Java executable does not exist: {java}")
	bob_prefix = bob_command(java, bob_jar, bob_classpath)
	with tempfile.TemporaryDirectory(prefix="gamekit_consumer_") as temporary_directory:
		temporary_root = Path(temporary_directory)
		bob_environment: dict[str, str] | None = None
		if windows_ios_compat:
			if os.name != "nt" or not platform.endswith("-ios"):
				raise ValueError("--windows-ios-compat requires Windows and an iOS platform")
			compat_root = build_windows_ios_compat(project_root, temporary_root, timeout)
			bob_environment = os.environ.copy()
			bob_environment["PATH"] = str(compat_root) + os.pathsep + bob_environment.get("PATH", "")
		archive_path = temporary_root / f"gamekit-{gamekit_version(project_root)}.zip"
		digest, file_count = build_release_archive(project_root, archive_path)
		handler = functools.partial(QuietHandler, directory=str(temporary_root))
		server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), handler)
		thread = threading.Thread(target=server.serve_forever, daemon=True)
		thread.start()
		try:
			archive_url = f"http://127.0.0.1:{server.server_port}/{archive_path.name}"
			consumer_root = temporary_root / "consumer"
			prepare_consumer(
				consumer_project,
				consumer_root,
				archive_url,
				include_optional_ui=include_optional_ui,
			)
			bob_args = [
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
			]
			if bundle_format is not None:
				bob_args.extend(["--bundle-format", bundle_format])
			bob_args.extend(["resolve", "distclean", "build", "bundle"])
			bob_result = run_command(
				bob_args,
				consumer_root,
				timeout,
				echo=False,
				environment=bob_environment,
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
					f"platform={platform} variant={variant} optional_ui={include_optional_ui} "
					f"files={file_count} sha256={digest}"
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
				f"platform={platform} variant={variant} optional_ui={include_optional_ui} "
				f"files={file_count} sha256={digest}"
			)
		finally:
			server.shutdown()
			server.server_close()
			thread.join(timeout=5)


def main() -> int:
	parser = argparse.ArgumentParser(description="Build and run the independent GameKit Defold consumer.")
	parser.add_argument("--project-root", type=Path, default=DEFAULT_PROJECT_ROOT)
	consumer_group = parser.add_mutually_exclusive_group()
	consumer_group.add_argument(
		"--consumer-project",
		type=Path,
		help=f"Consumer project copied into a temporary directory; defaults to {DEFAULT_CONSUMER_PROJECT}.",
	)
	consumer_group.add_argument(
		"--generate-consumer",
		action="store_true",
		help="Generate the minimal consumer in the temporary directory; intended for repository CI.",
	)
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
	parser.add_argument(
		"--windows-ios-compat",
		action="store_true",
		help="Build temporary cp.exe/zip.exe shims so Defold 1.13.1 can package an unsigned IPA on Windows.",
	)
	parser.add_argument(
		"--include-optional-ui",
		action="store_true",
		help="Add Event 21 and Druid 1.2.6 and require gamekit.ui.druid_adapter in the consumer.",
	)
	parser.add_argument("--build-only", action="store_true")
	parser.add_argument(
		"--bundle-format",
		choices=("apk", "aab", "apk,aab"),
		help="Android bundle format passed to Bob; use aab to avoid deriving a universal APK.",
	)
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
			args.platform,
			args.variant,
			args.build_only,
			args.bundle_format,
			args.windows_ios_compat,
			args.include_optional_ui,
			args.timeout,
		)
	except (OSError, RuntimeError, ValueError, subprocess.TimeoutExpired) as error:
		print(f"ERROR: {error}", file=sys.stderr)
		return 1
	return 0


if __name__ == "__main__":
	sys.exit(main())
