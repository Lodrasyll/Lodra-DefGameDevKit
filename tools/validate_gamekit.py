from __future__ import annotations

import argparse
import ast
import json
import re
import sys
from dataclasses import asdict, dataclass, field
from pathlib import Path
from typing import Any


STABLE_ID = re.compile(r"^[a-z][a-z0-9_]*$")
TOKEN = re.compile(
	r"(?P<space>\s+)"
	r"|(?P<comment>--\[\[[\s\S]*?\]\]|--[^\n]*)"
	r"|(?P<string>\"(?:\\.|[^\"\\])*\"|'(?:\\.|[^'\\])*')"
	r"|(?P<number>-?(?:\d+\.\d*|\d*\.\d+|\d+)(?:[eE][+-]?\d+)?)"
	r"|(?P<identifier>[A-Za-z_][A-Za-z0-9_]*)"
	r"|(?P<symbol>[{}\[\]=,;])"
)

KNOWN_COMMANDS = {
	"audio",
	"call",
	"camera",
	"choice",
	"end",
	"fx",
	"if",
	"interaction",
	"jump",
	"say",
	"scene",
	"sequence",
	"set",
	"signal",
	"wait",
}
NON_FALLTHROUGH = {"choice", "if", "jump"}
REQUIRED_RESOURCES = (
	"game.project",
	"main/main.collection",
	"input/game.input_binding",
	"gamekit/render/gamekit.render",
	"gamekit/render/gamekit.render_script",
	"gamekit/render/postprocess.material",
	"game/story/demo_story.lua",
	"game/locales/en.lua",
)


class LuaDataError(ValueError):
	pass


@dataclass(frozen=True, slots=True)
class Lexeme:
	kind: str
	value: str
	offset: int


class LuaDataParser:
	def __init__(self, text: str, source: str) -> None:
		self.source = source
		self.tokens = self._tokenize(text)
		self.index = 0

	def _tokenize(self, text: str) -> list[Lexeme]:
		tokens: list[Lexeme] = []
		offset = 0
		while offset < len(text):
			match = TOKEN.match(text, offset)
			if match is None:
				raise LuaDataError(f"{self.source}: unsupported Lua syntax at offset {offset}")
			kind = match.lastgroup
			assert kind is not None
			if kind not in {"space", "comment"}:
				tokens.append(Lexeme(kind, match.group(kind), offset))
			offset = match.end()
		return tokens

	def parse(self) -> Any:
		self._expect("identifier", "return")
		value = self._value()
		if self.index != len(self.tokens):
			token = self.tokens[self.index]
			raise LuaDataError(f"{self.source}: trailing token {token.value!r} at offset {token.offset}")
		return value

	def _peek(self, distance: int = 0) -> Lexeme | None:
		index = self.index + distance
		return self.tokens[index] if index < len(self.tokens) else None

	def _take(self) -> Lexeme:
		token = self._peek()
		if token is None:
			raise LuaDataError(f"{self.source}: unexpected end of file")
		self.index += 1
		return token

	def _expect(self, kind: str, value: str | None = None) -> Lexeme:
		token = self._take()
		if token.kind != kind or (value is not None and token.value != value):
			expected = kind if value is None else repr(value)
			raise LuaDataError(
				f"{self.source}: expected {expected}, got {token.value!r} at offset {token.offset}"
			)
		return token

	def _value(self) -> Any:
		token = self._peek()
		if token is None:
			raise LuaDataError(f"{self.source}: expected a value")
		if token.kind == "string":
			self.index += 1
			try:
				return ast.literal_eval(token.value)
			except (SyntaxError, ValueError) as error:
				raise LuaDataError(f"{self.source}: invalid string at offset {token.offset}") from error
		if token.kind == "number":
			self.index += 1
			return float(token.value) if any(character in token.value for character in ".eE") else int(token.value)
		if token.kind == "identifier":
			self.index += 1
			if token.value == "true":
				return True
			if token.value == "false":
				return False
			if token.value == "nil":
				return None
			raise LuaDataError(f"{self.source}: global {token.value!r} is forbidden in data-only Lua")
		if token.kind == "symbol" and token.value == "{":
			return self._table()
		raise LuaDataError(f"{self.source}: unsupported value {token.value!r} at offset {token.offset}")

	def _table(self) -> Any:
		self._expect("symbol", "{")
		keyed: dict[Any, Any] = {}
		array: list[Any] = []
		while True:
			token = self._peek()
			if token is None:
				raise LuaDataError(f"{self.source}: unterminated table")
			if token.kind == "symbol" and token.value == "}":
				self.index += 1
				break
			if token.kind == "identifier" and (next_token := self._peek(1)) is not None \
				and next_token.kind == "symbol" and next_token.value == "=":
				key = self._take().value
				self._expect("symbol", "=")
				keyed[key] = self._value()
			elif token.kind == "symbol" and token.value == "[":
				self.index += 1
				key = self._value()
				self._expect("symbol", "]")
				self._expect("symbol", "=")
				keyed[key] = self._value()
			else:
				array.append(self._value())
			separator = self._peek()
			if separator is not None and separator.kind == "symbol" and separator.value in {",", ";"}:
				self.index += 1
		if keyed and array:
			for index, value in enumerate(array, start=1):
				keyed[index] = value
			return keyed
		return keyed if keyed else array


@dataclass(slots=True)
class ValidationReport:
	valid: bool = True
	errors: list[str] = field(default_factory=list)
	warnings: list[str] = field(default_factory=list)
	checked_resources: int = 0
	story_count: int = 0
	character_count: int = 0

	def error(self, message: str) -> None:
		self.valid = False
		self.errors.append(message)

	def warn(self, message: str) -> None:
		self.warnings.append(message)


def load_lua_table(path: Path, project_root: Path) -> Any:
	relative = path.relative_to(project_root).as_posix()
	return LuaDataParser(path.read_text(encoding="utf-8"), f"/{relative}").parse()


def expect_non_empty_string(value: Any, location: str, report: ValidationReport) -> str | None:
	if not isinstance(value, str) or not value:
		report.error(f"{location} must be a non-empty string")
		return None
	return value


def validate_command(
	command: Any,
	location: str,
	nodes: dict[str, Any],
	locale: dict[str, str],
	report: ValidationReport,
) -> list[str]:
	if not isinstance(command, dict):
		report.error(f"{location} must be a table")
		return []
	command_type = expect_non_empty_string(command.get("type"), f"{location}.type", report)
	if command_type is None:
		return []
	if command_type not in KNOWN_COMMANDS:
		report.error(f"{location} uses unknown command: {command_type}")
		return []
	targets: list[str] = []
	if command_type == "say":
		expect_non_empty_string(command.get("speaker_id"), f"{location}.speaker_id", report)
		text_key = expect_non_empty_string(command.get("text_key"), f"{location}.text_key", report)
		if text_key is not None and text_key not in locale:
			report.error(f"{location}.text_key is missing localization key: {text_key}")
	elif command_type == "choice":
		expect_non_empty_string(command.get("id"), f"{location}.id", report)
		options = command.get("options")
		if not isinstance(options, list) or len(options) < 2:
			report.error(f"{location}.options must contain at least two options")
		else:
			option_ids: set[str] = set()
			for index, option in enumerate(options, start=1):
				option_location = f"{location}.options[{index}]"
				if not isinstance(option, dict):
					report.error(f"{option_location} must be a table")
					continue
				option_id = expect_non_empty_string(option.get("id"), f"{option_location}.id", report)
				if option_id in option_ids:
					report.error(f"{option_location}.id is duplicated: {option_id}")
				if option_id is not None:
					option_ids.add(option_id)
				text_key = expect_non_empty_string(option.get("text_key"), f"{option_location}.text_key", report)
				if text_key is not None and text_key not in locale:
					report.error(f"{option_location}.text_key is missing localization key: {text_key}")
				target = expect_non_empty_string(option.get("target"), f"{option_location}.target", report)
				if target is not None:
					targets.append(target)
	elif command_type in {"jump", "call"}:
		target = expect_non_empty_string(command.get("target"), f"{location}.target", report)
		if target is not None:
			targets.append(target)
	elif command_type == "if":
		expect_non_empty_string(command.get("variable"), f"{location}.variable", report)
		if "equals" not in command:
			report.error(f"{location}.equals must not be nil")
		for field_name in ("then_node", "else_node"):
			target = expect_non_empty_string(command.get(field_name), f"{location}.{field_name}", report)
			if target is not None:
				targets.append(target)
	elif command_type == "set":
		expect_non_empty_string(command.get("variable"), f"{location}.variable", report)
		if "value" not in command or command["value"] is None:
			report.error(f"{location}.value must not be nil")
	elif command_type == "wait":
		duration = command.get("duration")
		if not isinstance(duration, (int, float)) or isinstance(duration, bool) or duration < 0:
			report.error(f"{location}.duration must be a non-negative number")
	elif command_type == "signal":
		expect_non_empty_string(command.get("name"), f"{location}.name", report)
	elif command_type == "scene":
		expect_non_empty_string(command.get("scene_id"), f"{location}.scene_id", report)
	elif command_type in {"sequence", "fx", "interaction"}:
		expect_non_empty_string(command.get("id"), f"{location}.id", report)
	elif command_type == "audio" and command.get("action", "play") in {"play", "crossfade"}:
		expect_non_empty_string(command.get("clip_id"), f"{location}.clip_id", report)
	elif command_type == "camera":
		expect_non_empty_string(command.get("action"), f"{location}.action", report)
	for target in targets:
		if target not in nodes:
			report.error(f"{location} targets unknown node: {target}")
	return targets


def validate_story(story: Any, source: str, locale: dict[str, str], report: ValidationReport) -> None:
	if not isinstance(story, dict):
		report.error(f"{source}: story must return a table")
		return
	story_id = story.get("id")
	entry = story.get("entry")
	if not isinstance(story_id, str) or STABLE_ID.fullmatch(story_id) is None:
		report.error(f"{source}: story.id must be a stable snake_case id")
	if not isinstance(entry, str) or STABLE_ID.fullmatch(entry) is None:
		report.error(f"{source}: story.entry must be a stable snake_case id")
	nodes = story.get("nodes")
	if not isinstance(nodes, dict):
		report.error(f"{source}: story.nodes must be a table")
		return
	if entry not in nodes:
		report.error(f"{source}: story.entry targets unknown node: {entry}")
	adjacency: dict[str, list[str]] = {}
	terminal_nodes: set[str] = set()
	command_ids: dict[str, str] = {}
	for node_id, commands in nodes.items():
		adjacency[str(node_id)] = []
		if not isinstance(node_id, str) or STABLE_ID.fullmatch(node_id) is None:
			report.error(f"{source}: node id must be stable snake_case: {node_id}")
		if not isinstance(commands, list) or not commands:
			report.error(f"{source}: node {node_id} must contain commands")
			continue
		last_type: str | None = None
		for index, command in enumerate(commands, start=1):
			location = f"{source}: nodes.{node_id}[{index}]"
			adjacency[str(node_id)].extend(validate_command(command, location, nodes, locale, report))
			if isinstance(command, dict):
				last_type = command.get("type") if isinstance(command.get("type"), str) else None
				command_id = command.get("id")
				if isinstance(command_id, str):
					if command_id in command_ids:
						report.error(f"{location}.id duplicates {command_ids[command_id]}: {command_id}")
					else:
						command_ids[command_id] = location
		if last_type == "end":
			terminal_nodes.add(str(node_id))
		elif last_type not in NON_FALLTHROUGH:
			report.error(f"{source}: node {node_id} falls off the end without End or a branch")
	if isinstance(entry, str) and entry in nodes:
		reachable: set[str] = set()
		pending = [entry]
		while pending:
			node_id = pending.pop()
			if node_id not in reachable:
				reachable.add(node_id)
				pending.extend(adjacency.get(node_id, []))
		can_end = set(terminal_nodes)
		changed = True
		while changed:
			changed = False
			for node_id, targets in adjacency.items():
				if node_id not in can_end and any(target in can_end for target in targets):
					can_end.add(node_id)
					changed = True
		for node_id in nodes:
			if node_id not in reachable:
				report.warn(f"{source}: node is unreachable: {node_id}")
			elif node_id not in can_end:
				report.error(f"{source}: node has no path to End (loop risk): {node_id}")


def expected_story_database(stories: list[tuple[str, str]]) -> str:
	lines = ["-- Generated by GameKit Editor Tools. Do not edit by hand.", "return {", "\tby_id = {"]
	for story_id, module in sorted(stories):
		lines.append(f'\t\t["{story_id}"] = "{module}",')
	lines.extend(["\t},", "\torder = {"])
	for story_id, _ in sorted(stories):
		lines.append(f'\t\t"{story_id}",')
	lines.extend(["\t},", "}", ""])
	return "\n".join(lines)


def validate_project(project_root: Path) -> ValidationReport:
	report = ValidationReport()
	for relative in REQUIRED_RESOURCES:
		report.checked_resources += 1
		if not (project_root / relative).is_file():
			report.error(f"missing required resource: /{relative}")
	locale_value = load_lua_table(project_root / "game/locales/en.lua", project_root)
	if not isinstance(locale_value, dict) or not all(
		isinstance(key, str) and isinstance(value, str) for key, value in locale_value.items()
	):
		report.error("/game/locales/en.lua: locale must map strings to strings")
		locale: dict[str, str] = {}
	else:
		locale = locale_value
	story_paths = sorted((project_root / "game/story").glob("*.lua"))
	dialogue_root = project_root / "game/dialogue"
	if dialogue_root.is_dir():
		story_paths.extend(sorted(dialogue_root.glob("*.lua")))
	story_database_entries: list[tuple[str, str]] = []
	seen_story_ids: dict[str, str] = {}
	for path in story_paths:
		relative = path.relative_to(project_root).as_posix()
		story = load_lua_table(path, project_root)
		validate_story(story, f"/{relative}", locale, report)
		report.story_count += 1
		report.checked_resources += 1
		if isinstance(story, dict) and isinstance(story.get("id"), str):
			story_id = story["id"]
			if story_id in seen_story_ids:
				report.error(f"duplicate story id {story_id}: {seen_story_ids[story_id]} and /{relative}")
			else:
				seen_story_ids[story_id] = f"/{relative}"
			module = relative.removesuffix(".lua").replace("/", ".")
			story_database_entries.append((story_id, module))
		if isinstance(story, dict) and isinstance(story.get("nodes"), dict):
			for commands in story["nodes"].values():
				if isinstance(commands, list):
					for command in commands:
						if isinstance(command, dict) and command.get("type") == "scene":
							scene_id = command.get("scene_id")
							if isinstance(scene_id, str):
								proxy = project_root / f"game/{scene_id}.collectionproxy"
								report.checked_resources += 1
								if not proxy.is_file():
									report.error(f"story scene target has no proxy resource: /game/{scene_id}.collectionproxy")
	character_root = project_root / "game/characters"
	if character_root.is_dir():
		for path in sorted(character_root.glob("*.lua")):
			character = load_lua_table(path, project_root)
			relative = path.relative_to(project_root).as_posix()
			report.character_count += 1
			report.checked_resources += 1
			if not isinstance(character, dict):
				report.error(f"/{relative}: character must return a table")
				continue
			character_id = character.get("id")
			if not isinstance(character_id, str) or STABLE_ID.fullmatch(character_id) is None:
				report.error(f"/{relative}: character.id must be a stable snake_case id")
			name_key = character.get("display_name_key")
			if not isinstance(name_key, str) or not name_key:
				report.error(f"/{relative}: display_name_key must be a non-empty string")
			elif name_key not in locale:
				report.error(f"/{relative}: missing locale key {name_key}")
			portrait = character.get("portrait")
			if portrait == "":
				report.warn(f"/{relative}: portrait is not assigned")
			elif not isinstance(portrait, str) or not portrait.startswith("/"):
				report.error(f"/{relative}: portrait must be an absolute resource path or empty")
			elif not (project_root / portrait.removeprefix("/")).exists():
				report.error(f"/{relative}: portrait resource does not exist: {portrait}")
	database_path = project_root / "game/generated/story_database.lua"
	expected = expected_story_database(story_database_entries)
	if not database_path.is_file():
		report.error("missing generated Story Database: /game/generated/story_database.lua")
	elif database_path.read_text(encoding="utf-8") != expected:
		report.error("generated Story Database is stale; run GameKit: Build Story Database")
	report.errors.sort()
	report.warnings.sort()
	report.valid = not report.errors
	return report


def main() -> int:
	parser = argparse.ArgumentParser(description="Validate GameKit data-only content without a running Defold Editor.")
	parser.add_argument("--project-root", type=Path, default=Path(__file__).resolve().parents[1])
	parser.add_argument("--json", action="store_true", dest="as_json")
	args = parser.parse_args()
	project_root = args.project_root.resolve()
	try:
		report = validate_project(project_root)
	except (LuaDataError, OSError) as error:
		report = ValidationReport(valid=False, errors=[str(error)])
	if args.as_json:
		print(json.dumps(asdict(report), ensure_ascii=False, indent=2))
	else:
		print(
			f"GameKit validation valid={report.valid} checked={report.checked_resources} "
			f"stories={report.story_count} characters={report.character_count}"
		)
		for warning in report.warnings:
			print(f"WARNING: {warning}")
		for error in report.errors:
			print(f"ERROR: {error}")
	return 0 if report.valid else 1


if __name__ == "__main__":
	sys.exit(main())
