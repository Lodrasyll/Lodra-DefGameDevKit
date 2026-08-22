from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path
from typing import Any


FUNCTION_EXPORT = re.compile(r"(?m)^function\s+M\.([A-Za-z_][A-Za-z0-9_]*)\s*\(")
VALUE_EXPORT = re.compile(r"(?m)^M\.([A-Za-z_][A-Za-z0-9_]*)\s*=")
VERSION_STRING = re.compile(r'^M\.STRING = "([0-9]+)\.([0-9]+)\.[0-9]+"$', re.MULTILINE)


def module_path(project_root: Path, module_name: str) -> Path:
	parts = module_name.split(".")
	if not parts or parts[0] != "gamekit":
		raise ValueError(f"public module must be under gamekit: {module_name}")
	return project_root.joinpath(*parts).with_suffix(".lua")


def load_baseline(project_root: Path) -> dict[str, Any]:
	path = project_root / "gamekit/API_BASELINE.json"
	data = json.loads(path.read_text(encoding="utf-8"))
	if data.get("schema_version") != 1:
		raise ValueError("unsupported public API baseline schema")
	modules = data.get("modules")
	if not isinstance(modules, dict) or not modules:
		raise ValueError("public API baseline must contain modules")
	return data


def source_exports(path: Path) -> set[str]:
	text = path.read_text(encoding="utf-8")
	return set(FUNCTION_EXPORT.findall(text)) | set(VALUE_EXPORT.findall(text))


def expected_api_line(project_root: Path) -> str:
	text = (project_root / "gamekit/version.lua").read_text(encoding="utf-8")
	match = VERSION_STRING.search(text)
	if match is None:
		raise ValueError("gamekit/version.lua does not contain a semantic M.STRING version")
	major = int(match.group(1))
	minor = int(match.group(2))
	return str(major) if major >= 1 else f"{major}.{minor}"


def validate_public_api(project_root: Path) -> list[str]:
	errors: list[str] = []
	try:
		baseline = load_baseline(project_root)
	except (OSError, ValueError, json.JSONDecodeError) as error:
		return [f"invalid public API baseline: {error}"]
	modules = baseline["modules"]
	try:
		required_line = expected_api_line(project_root)
	except (OSError, ValueError) as error:
		errors.append(f"cannot determine public API line: {error}")
	else:
		if baseline.get("api_line") != required_line:
			errors.append(
				f"public API baseline line {baseline.get('api_line')!r} does not match package line {required_line!r}"
			)
	for module_name, expected_exports in sorted(modules.items()):
		if not isinstance(module_name, str) or not isinstance(expected_exports, list):
			errors.append(f"invalid public API module entry: {module_name!r}")
			continue
		path = module_path(project_root, module_name)
		if not path.is_file():
			errors.append(f"public API module is missing: {module_name}")
			continue
		actual = source_exports(path)
		for export_name in expected_exports:
			if not isinstance(export_name, str):
				errors.append(f"public API export is not a string: {module_name}")
			elif export_name not in actual:
				errors.append(f"public API export is missing: {module_name}.{export_name}")
	return sorted(errors)


def main() -> int:
	parser = argparse.ArgumentParser(description="Validate the locked GameKit public API surface.")
	parser.add_argument("--project-root", type=Path, default=Path(__file__).resolve().parents[1])
	args = parser.parse_args()
	errors = validate_public_api(args.project_root.resolve())
	if errors:
		for error in errors:
			print(f"ERROR: {error}", file=sys.stderr)
		return 1
	baseline = load_baseline(args.project_root.resolve())
	module_count = len(baseline["modules"])
	export_count = sum(len(exports) for exports in baseline["modules"].values())
	print(
		f"GameKit public API baseline passed line={baseline['api_line']} "
		f"modules={module_count} exports={export_count}"
	)
	return 0


if __name__ == "__main__":
	sys.exit(main())
