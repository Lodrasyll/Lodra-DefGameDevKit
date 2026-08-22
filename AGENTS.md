# Agent Instructions

This repository is a **Defold** game project. The project root is the folder containing `game.project`.

## Current project map

- **Root configuration**: `game.project`
- **Bootstrap content**: `main/main.collection`
  - The compiled bootstrap resource configured in `game.project` is `/main/main.collectionc`.
  - The collection contains `main/bootstrap.go`, `main/audio.go` and the persistent `/gamekit/render/postprocess.go` full-screen quad. Bootstrap owns the GameKit script, persistent Dialogue/Transition/System Menu GUIs, and Title/Scene A/Scene B collection proxies.
  - `main/bootstrap.script` explicitly composes and starts Localization, Input, State, Transition, Sequence, FX, Audio, Camera, Interaction, Screen, Scene, Narrative and Save services.
- **Input**: `input/game.input_binding`
  - `game.project` explicitly configures `/input/game.input_bindingc`.
  - Keyboard and mouse triggers map to logical actions: `confirm`, `cancel`, `interact`, `menu`, `skip`, `pause`, `debug`, `up`, `down`, `left`, and `right`.
- **GameKit runtime**: `gamekit/`
  - Contains reusable Core, Input, Localization, Narrative, Presentation/Transition, Sequence, FX/Shader, Audio, Camera, UI/Screen, Interaction, Save, Scene and State modules plus runtime tests and API documentation.
  - `gamekit/fx/` contains the combined Sprite shader/material, semantic FX service, post-process and unshadowed 2D lighting state/animation modules, proxy-local effect bridge, benchmark support and effect-specific documentation. Media-backed demo Sprite resources live under `game/fx/` so the exported library has no `/assets/` reverse reference.
  - `gamekit/fx/html5_benchmark.settings` is the isolated Bob settings override for an opt-in HTML5/WASM benchmark; it does not change normal project defaults.
  - `gamekit/render/` contains the project custom Render Script, one-pass composite shader/material/model and Render Target orchestration for vignette, blur, glitch, chromatic aberration, pixelation, ambient light and up to four radial point lights. Lighting has no shadow/occluder support.
  - `gamekit/editor/` contains the completed Phase 5 editor-only template/validation/generation logic, Defold menu commands, build/bundle and target hooks, plus a token-gated local HTTP write/build/test bridge. Its Story/Locale readers operate on Editor in-memory text and its host content roots are project-scoped preferences; exact routes and trust boundaries are documented in `gamekit/editor/README.md`.
  - `gamekit/version.lua`, `gamekit/LIBRARY.md`, `gamekit/QUICKSTART.md`, `gamekit/API.md`, `gamekit/COMPATIBILITY.md`, `gamekit/BENCHMARKS.md`, `gamekit/MIGRATING.md` and `gamekit/TROUBLESHOOTING.md` define the Phase 6 package and public contract.
- **Demo game content**: `game/`
  - Contains the Title GUI/collection, Scene A/Scene B proxy worlds, Orthographic camera instances, reusable photo/NPC/door interactions, `game/audio/` demo Sound resources, `game/fx/` Scene B demo character resources, the demo narrative story and English locale data.
  - `game/generated/story_database.lua` is deterministic Editor-tool output; rebuild it after adding/removing Story or Dialogue data. `game/shaders/editor_template_example.*` is the compile-validated mirror of Create Sprite Shader Material output.
- **Independent consumer project**: `E:\EmptyProJTest`
  - This sibling workspace is the single local minimal Defold project for release-URL consumption, fresh-process runtime, benchmark composition and minimum-size A/B checks. It points at the canonical `1.0.0` release URL in source; local validators replace that URL only in a temporary copy, while CI generates an equivalent temporary consumer because this external directory is not part of the repository.
  - Its nested `.deps/`, `.internal/`, `build/` and `.editor_settings` are generated/ignored. The former repository-root `tests/` fixture has been removed and must not be recreated.
- **Assets**: `assets/`
  - `assets/app_icons/` contains the macOS `.icns` and Windows `.ico` application icons.
  - `assets/fonts/` contains `Unbounded-ExtraBold.ttf` and its Defold font resource `Unbounded-ExtraBold-50.font`.
  - `assets/kenney_new-platformer-pack-1.1/` contains the licensed Kenney New Platformer Pack 1.1: backgrounds, characters, enemies, tiles, and OGG sound effects. Keep its `License.txt` with the asset pack.
- **Downloaded context**: `.deps/`
  - Contains Defold engine `builtins/` plus downloaded `lang/`, `event/`, `druid/`, `orthographic/` and `tweener/` include directories.
- **Editor-generated context**: `.internal/`
  - Contains Defold editor state and generated Lua annotations. It is ignored by Git and must not be hand-edited.
- **Agent tooling**: `.agents/`
  - Contains the project-specific skills and their helper scripts.
- **Editor hooks, offline validation and release tooling**: `hooks.editor_script`, `tools/validate_gamekit.py`, `tools/package_gamekit.py`, `tools/verify_library_consumer.py`
  - The root hook delegates build/bundle validation and target lifecycle to `gamekit.editor.hooks`. The Python 3.11-compatible CLI is the Editor-independent CI gate; run all current tests with `python -m unittest discover -s tools -p "test_*.py" -v`. `dist/` is generated/ignored release output.

The following conventional folders do **not** exist yet: `screens/` and `popups/`. Title navigation intentionally uses the existing GameKit Scene Registry instead of Monarch. If Monarch is introduced later, place screens under `screens/<screen_name>/` and popups under `popups/<popup_name>/`.

## Current `game.project` settings

- **Project title**: `DefGameDevKit`
- **Project/GameKit release line**: `1.0.0`; `[library] include_dirs = gamekit` exports only the collision-resistant GameKit namespace.
- **Bootstrap collection**: `/main/main.collectionc`
- **Render pipeline**: `/gamekit/render/gamekit.renderc`; it preserves the default camera/world/GUI predicates and bypasses the Render Target pass when neither post effects nor lighting are active.
- **Diagnostics**: `[gamekit] integration_test = 0`, `fx_benchmark = 0` and `library_benchmark = 0` are the normal defaults. FX benchmark runs a three-profile Defold Profiler sample after the vertical slice; Library benchmark measures reference-composition initialization CPU/Lua heap/process memory. Restore every opt-in to `0` after measurement. Evidence and limitations live in `gamekit/fx/README.md` and `gamekit/BENCHMARKS.md` and must not be generalized to unmeasured hardware.
- **Lua shared state**: enabled (`[script] shared_state = 1`)
- **Display**: `960x640`, high-DPI enabled
- **Android input method**: `HiddenInputField`
- **2D physics**: gravity Y `-1000.0`, scale `0.01`
- **HTML5 scale mode**: `stretch`
- **Input binding**: `/input/game.input_bindingc`
- **External dependencies**: release-locked Defold Lang 5, Defold Event 21, Druid 1.2.6, Orthographic 3.6.3 and Defold Tweener 6; see exact URLs in `[project]`.

When present, values such as `main_collection`, `game_binding`, and `app_icon` in `game.project` are Defold resource identifiers. A trailing `c` suffix denotes a compiled resource and is expected; do not remove it as a presumed typo.

## Dependencies and generated directories

- Treat `game.project` as the source of truth for dependencies. It currently declares the five release-locked libraries listed above.
- Use `.deps/` as read-only context for resolving Defold built-in resources and, if added later, library APIs.
- **NEVER modify files inside `.deps/` directly.** They are generated/downloaded context.
- If `.deps/` is missing or empty, or any `[project] dependencies#N` URL changes, run the `defold-project-setup` skill before other project work.
- Do not add `.deps/`, `.internal/`, or `build/` contents to source control. They are already covered by the repository ignore files.

## Defold file formats

- **Lua scripts**: `.lua`, `.script`, `.gui_script`, `.render_script`, `.editor_script`.
- **Metadata assets** (Protocol Buffer Text Format): `.collection`, `.go`, `.sprite`, `.tilemap`, `.tilesource`, `.atlas`, `.font`, `.particlefx`, `.sound`, `.label`, `.gui`, `.model`, `.mesh`, `.material`, `.collisionobject`, `.texture_profiles`, `.display_profiles`.
- **Manifests** (YAML): `.appmanifest`, `.manifest` - platform-specific libraries and build flags.
- **Buffers** (JSON): `.buffer` - streams of data (positions, colors, etc.) used as input for Mesh components.
- **Shaders** (GLSL): `.vp`, `.fp`, `.glsl`.
- **Project config** (INI): `game.project`.
- **Properties** (INI): `game.properties`, `ext.properties` - parameters available in `game.project`.
- **2D assets**: `.png`, `.jpg`.
- **3D assets** (glTF): `.gltf`, `.glb`.
- **Sound assets**: `.ogg`, `.wav`, `.opus` (OPUS requires modification of the appmanifest).

## Optional dependency-specific rules

- `defold-sharp-sprite` is **not currently installed**. If it is added later, use RGSS materials from `/sharp_sprite/rgss/` instead of builtins for all supported component types: Sprite, Spine, GUI, ParticleFX, Tilemap, Font, and Label.
- Sharp Sprite 1.0.0 and Dissolve FX 1.2.0 were evaluated for Phase 4 but intentionally not installed. The former is a project-wide RGSS scaling baseline; the latter is a focused multi-texture dissolve sample. The current GameKit combined Sprite material remains framework-owned.
- Light and Shadows v0.9, Illumination 1.0.3 and Defold PBR 0.1.0 were evaluated for Lighting but intentionally not installed because they are 3D forward-lighting/material/renderer systems. GameKit currently provides only lightweight unshadowed 2D ambient/radial lighting in its existing composite pass.
- Monarch is **not currently installed**, and `screens/` and `popups/` are absent. If Monarch navigation is introduced, load the `monarch-screen-setup` skill before creating those resources.

## Editing Defold assets

When creating or editing Defold asset files, use the corresponding `defold-*-editing` skill to get the correct file format and structure. Always load the skill **before** writing or modifying the file.

When creating new screens, popups, or setting up navigation between them, load the `monarch-screen-setup` skill first. This remains a future-facing rule until Monarch and those folders are added.

When writing performance-critical math code or optimizing vector/quaternion/matrix operations, load the `xmath-usage` skill first.

## Code style guidelines

### Lua scripts (.lua, .script, .gui_script, .render_script, .editor_script)

- **Indentation**: 1 tab (4 spaces).
- **Naming**: `snake_case` for variables, functions, files, and folders. Keep resource paths absolute (`/assets/...`) where Defold expects them.
- **Comments**:
  - Use **LuaCATS** (`---@...`) annotations for types, module/public API docs.
- **Whitespace**:
  - Empty lines must be truly empty (no spaces/tabs).
  - Avoid trailing whitespace.
- **Defold API**: strictly follow the Defold API - always verify against the official documentation using the `defold-api-fetch` skill. There are no hidden or undocumented APIs - only use functions, messages, and properties that are explicitly described in the docs. For conceptual guidance on how Defold features work (components, physics, rendering, input, etc.), use the `defold-docs-fetch` skill. For practical implementation patterns and sample code, use the `defold-examples-fetch` skill.
- **Defensive checks**: Do NOT assume data is missing or constantly re-check field existence in tables. If YOU set a field, it EXISTS. Similarly, do NOT check for standard Lua API availability (e.g., `io` and `io.open` always exist in standard Lua). Avoid unnecessary defensive programming.
- **Paradigm**: do not use metatables or imitate classes. Use functional, data-based structures only.
- **Logging**: use `print()` to look at the game state. Add logs for transactions, initializations, important events.
- **GUI and game state separation**: GUI scripts (`.gui_script`) should NOT directly access game logic modules. All communication between game logic and UI must be message-based (`msg.post()`) to maintain clear separation of concerns. GUI should be purely data-driven, receiving all necessary data through messages and updating its display accordingly. This ensures UI remains decoupled from game implementation details.
- **Script instance state**: In `.script`, `.gui_script`, `.render_script` files, store instance-specific state in the `self` table, NOT in local module variables. Local variables at the module level are shared across ALL instances of the script, which causes bugs when multiple instances exist. Use `self.my_variable` instead of `local my_variable`. This does not apply to local functions; keep those at module scope. If a local function must be called before its definition, use a forward declaration or reorganize the functions.
- **Local functions**: NEVER create local functions inside other functions. Local functions are only allowed at module scope. Anonymous lambda functions (inline callbacks) are acceptable.
- **require**:
  - Always call `require` with parentheses: `require("module")`, NOT `require "module"`.
  - Use dot notation for module paths: `require("main.utils")`, NOT `require("/main/utils")`.
  - Module paths are relative to the project root and use dots (`.`) instead of slashes (`/`) as separators.
  - Do NOT use leading slashes in require paths.
  - Example for a future module at `main/utils.lua`: `require("main.utils")`.
- **Hash values**: `hash("...")` can be left inline without premature optimization. It's acceptable to use `message_id == hash("trigger_response")` directly. If you need to reuse a hash value multiple times, you can declare it as a module-level constant in `UPPER_CASE` format: `local TRIGGER_RESPONSE = hash("trigger_response")`.
- **Constants**: Module-level constants can be declared as local variables in `UPPER_CASE` format: `local TRIGGER_RESPONSE = hash("trigger_response")`, `local MAX_HEALTH = 100`.
- **msg.url format**: Always remember the format `[socket:][path][#fragment]`:
  - `socket` - collection name (world)
  - `path` - game object instance id (can be relative or global)
  - `fragment` - component id
  - Shorthands: `"."` for current game object, `"#"` for current component
  - Examples: `msg.url("#my_component")`, `msg.url("collection:/path/to/go#component")`, `msg.url(socket, path, fragment)`, `msg.url(nil, hash("id"), hash("script"))`, `msg.url(nil, go.get_id("physics"), "collisionobject")`

### Python

- Write for Python 3.11. Do NOT write code to support earlier versions of Python. Always use modern Python practices appropriate for Python 3.11. Always use full type annotations, generics, and other modern practices.

## Shell

- **Windows**: use PowerShell.
- **Linux**: use bash.
- **macOS**: use zsh.

## Commands

All commands run from the project root (the folder with `game.project`).

- **Fetch dependencies and engine builtins** - use the `defold-project-setup` skill. It populates `.deps/` from `game.project` and the current stable Defold release.
- **Build & Run via editor** - use the `defold-project-build` skill. Requires the Defold editor to be running with the project open. Builds the project, returns compilation errors, and launches the game if the build succeeds.

## Validation checklist

- After changing dependency URLs, refresh `.deps/` with `defold-project-setup` before validating code that imports them.
- Build via the running editor succeeds (`defold-project-build` skill).

## Important repo-specific caveats

- **Git commit messages**: use the following format: `Short description` in English language ONLY.
