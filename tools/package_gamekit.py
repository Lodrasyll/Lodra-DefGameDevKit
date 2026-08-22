from __future__ import annotations

import argparse
import configparser
import hashlib
import re
import sys
import zipfile
from pathlib import Path

DEFAULT_PROJECT_ROOT = Path(__file__).resolve().parents[1]
if str(DEFAULT_PROJECT_ROOT) not in sys.path:
	sys.path.insert(0, str(DEFAULT_PROJECT_ROOT))

from tools.validate_public_api import validate_public_api


VERSION_PATTERN = re.compile(r'^M\.STRING = "([0-9]+\.[0-9]+\.[0-9]+)"$', re.MULTILINE)
VERSION_COMPONENT_PATTERNS = {
	"MAJOR": re.compile(r"^M\.MAJOR = ([0-9]+)$", re.MULTILINE),
	"MINOR": re.compile(r"^M\.MINOR = ([0-9]+)$", re.MULTILINE),
	"PATCH": re.compile(r"^M\.PATCH = ([0-9]+)$", re.MULTILINE),
}
SEMANTIC_VERSION_PATTERN = re.compile(r"^[0-9]+\.[0-9]+\.[0-9]+$")
HOST_REQUIRE_PATTERN = re.compile(r'''require\s*\(\s*["'](?:game|main|input|assets)[./]''')
RESOURCE_EXTENSIONS = {
	".atlas",
	".collection",
	".collectionfactory",
	".collectionproxy",
	".collisionobject",
	".font",
	".go",
	".gui",
	".label",
	".material",
	".model",
	".particlefx",
	".sound",
	".sprite",
	".tilemap",
	".tilesource",
}
ABSOLUTE_RESOURCE = re.compile(r'"(/[A-Za-z0-9_.\-/]+)"')
ALLOWED_RESOURCE_ROOTS = (
	"/gamekit/",
	"/builtins/",
	"/druid/",
	"/event/",
	"/lang/",
	"/orthographic/",
	"/tweener/",
)
ZIP_TIMESTAMP = (1980, 1, 1, 0, 0, 0)
DIAGNOSTIC_DEFAULTS = (
	"integration_test",
	"fx_benchmark",
	"library_benchmark",
)
LICENSE_NAMES = ("LICENSE", "LICENSE.md", "LICENSE.txt")


def project_config(project_root: Path) -> configparser.ConfigParser:
	config = configparser.ConfigParser(interpolation=None)
	with (project_root / "game.project").open(encoding="utf-8") as stream:
		config.read_file(stream)
	return config


def gamekit_version(project_root: Path) -> str:
	text = (project_root / "gamekit/version.lua").read_text(encoding="utf-8")
	match = VERSION_PATTERN.search(text)
	if match is None:
		raise ValueError("gamekit/version.lua does not contain a semantic M.STRING version")
	return match.group(1)


def gamekit_version_components(project_root: Path) -> tuple[int, int, int]:
	text = (project_root / "gamekit/version.lua").read_text(encoding="utf-8")
	values: list[int] = []
	for name, pattern in VERSION_COMPONENT_PATTERNS.items():
		match = pattern.search(text)
		if match is None:
			raise ValueError(f"gamekit/version.lua does not contain numeric M.{name}")
		values.append(int(match.group(1)))
	return values[0], values[1], values[2]


def license_files(project_root: Path) -> list[Path]:
	return [project_root / name for name in LICENSE_NAMES if (project_root / name).is_file()]


def validate_release_metadata(project_root: Path) -> list[str]:
	errors: list[str] = []
	try:
		version = gamekit_version(project_root)
	except (OSError, ValueError) as error:
		return [str(error)]
	try:
		components = gamekit_version_components(project_root)
	except (OSError, ValueError) as error:
		errors.append(str(error))
	else:
		component_version = ".".join(str(value) for value in components)
		if component_version != version:
			errors.append(
				f"gamekit.version components {component_version} do not match M.STRING {version}"
			)
	config = project_config(project_root)
	project_version = config.get("project", "version", fallback="")
	if not SEMANTIC_VERSION_PATTERN.fullmatch(project_version):
		errors.append("game.project [project] version must be MAJOR.MINOR.PATCH")
	elif project_version != version:
		errors.append(f"game.project version {project_version} does not match gamekit.version {version}")
	include_dirs = config.get("library", "include_dirs", fallback="")
	if include_dirs.strip() != "gamekit":
		errors.append("game.project must export exactly [library] include_dirs = gamekit")
	for setting in DIAGNOSTIC_DEFAULTS:
		value = config.get("gamekit", setting, fallback="")
		if value.strip() != "0":
			errors.append(f"game.project [gamekit] {setting} must default to 0 for a release")
	changelog = (project_root / "CHANGELOG.md").read_text(encoding="utf-8")
	if not re.search(rf"(?m)^## \[{re.escape(version)}\](?:\s|$)", changelog):
		errors.append(f"CHANGELOG.md must contain a release heading for {version}")
	licenses = license_files(project_root)
	if len(licenses) != 1:
		errors.append("release must contain exactly one root LICENSE, LICENSE.md, or LICENSE.txt")
	elif not licenses[0].read_text(encoding="utf-8").strip():
		errors.append(f"{licenses[0].name} must not be empty")
	for path in sorted((project_root / "gamekit").rglob("*")):
		if not path.is_file() or path.suffix not in {".lua", ".script", ".gui_script", ".render_script", ".editor_script"}:
			continue
		text = path.read_text(encoding="utf-8")
		if HOST_REQUIRE_PATTERN.search(text):
			relative = path.relative_to(project_root).as_posix()
			errors.append(f"/{relative} requires a host-owned module")
	return sorted(errors)


def release_files(project_root: Path) -> list[Path]:
	files = [project_root / "game.project", project_root / "CHANGELOG.md"]
	files.extend(license_files(project_root))
	files.extend(path for path in (project_root / "gamekit").rglob("*") if path.is_file())
	return sorted(files, key=lambda path: path.relative_to(project_root).as_posix())


def validate_export_boundary(project_root: Path) -> list[str]:
	errors: list[str] = []
	for path in release_files(project_root):
		if path.suffix not in RESOURCE_EXTENSIONS:
			continue
		text = path.read_text(encoding="utf-8")
		for reference in ABSOLUTE_RESOURCE.findall(text):
			if not reference.startswith(ALLOWED_RESOURCE_ROOTS):
				relative = path.relative_to(project_root).as_posix()
				errors.append(f"/{relative} references non-exported resource {reference}")
	return sorted(errors)


def build_release_archive(project_root: Path, output_path: Path) -> tuple[str, int]:
	errors = validate_release_metadata(project_root)
	errors.extend(validate_export_boundary(project_root))
	errors.extend(validate_public_api(project_root))
	if errors:
		raise ValueError("release validation failed:\n" + "\n".join(sorted(set(errors))))
	output_path.parent.mkdir(parents=True, exist_ok=True)
	with zipfile.ZipFile(output_path, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=9) as archive:
		for path in release_files(project_root):
			relative = path.relative_to(project_root).as_posix()
			info = zipfile.ZipInfo(relative, ZIP_TIMESTAMP)
			info.compress_type = zipfile.ZIP_DEFLATED
			info.external_attr = 0o100644 << 16
			archive.writestr(info, path.read_bytes())
	digest = hashlib.sha256(output_path.read_bytes()).hexdigest()
	return digest, len(release_files(project_root))


def main() -> int:
	parser = argparse.ArgumentParser(description="Build a deterministic Defold GameKit Library archive.")
	parser.add_argument("--project-root", type=Path, default=DEFAULT_PROJECT_ROOT)
	parser.add_argument("--output", type=Path)
	args = parser.parse_args()
	project_root = args.project_root.resolve()
	try:
		version = gamekit_version(project_root)
		output_path = args.output or project_root / "dist" / f"gamekit-{version}.zip"
		digest, file_count = build_release_archive(project_root, output_path.resolve())
	except (OSError, ValueError) as error:
		print(f"ERROR: {error}", file=sys.stderr)
		return 1
	print(f"GameKit release: {output_path.resolve()}")
	print(f"Version: {version}")
	print(f"Files: {file_count}")
	print(f"Bytes: {output_path.stat().st_size}")
	print(f"SHA-256: {digest}")
	return 0


if __name__ == "__main__":
	sys.exit(main())
