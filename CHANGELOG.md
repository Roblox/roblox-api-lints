# Changelog

User-facing changes in each release. Feature PRs add their entry under **Unreleased**; the release PR turns that heading into the version.

## 0.7.0-staging.1 (2026-12-10)

### Changes

- New optional rules, off until a project lists the folder in `rulepaths`, that steer code toward newer Roblox practices: `gui_color_contrast` (warning) checks the WCAG 2.1 contrast ratio of statically set `TextColor3` and `BackgroundColor3`; `prefer_attributes_over_value_objects` (info) flags `*Value` objects whose types attributes support (exempting `leaderstats` children); `prefer_audio_api` (info) flags `Sound` and `SoundGroup`; `prefer_font_face` (info) flags the legacy `Font` property; `prefer_input_action_system` (info) flags `ContextActionService`; `prefer_stylesheet_styling` (info) flags direct visual styling on `GuiObject`s; `prefer_update_async` (info) flags `SetAsync`; `remote_fire_in_render_loop` (warning) flags `RemoteEvent` fires in `RunService` per-frame callbacks; and `unguarded_network_call` (warning) flags network and storage calls outside `pcall` or `xpcall`.
- New optional rule `no_custom_color` (warning) reports a `Color3.new`, `Color3.fromRGB`, `Color3.fromHSV` or `Color3.fromHex` call, so feature code takes its colors from a shared palette. The arguments are not judged. A local named `Color3` and a reference that is not called (`local make = Color3.fromRGB`) are left alone. There is no fix. It is off by default: add `optional_rules/no_custom_color` to `rulepaths`, and exempt the palette file with `ruleconfigs = { no_custom_color = { ignores = { "**/Palette.luau" } } }`.
- Each rule is now a folder (`src/rules/<name>/` or `src/optional_rules/<name>/`) holding `init.luau`, its docs page `<name>.md`, and its tests `<name>.test.luau`. Pointing `rulepaths` at the `rules` or `optional_rules` folder still loads every rule.
  - **Note (breaking for optional rules listed by file):** To upgrade, drop the `.luau` suffix from any optional rule path in `rulepaths` (for example, change `.../optional_rules/wait_for_child_no_timeout.luau` to `.../optional_rules/wait_for_child_no_timeout`, and the same for `services_at_top`).

- Every rule has a documentation page in its folder (`src/rules/<name>/<name>.md` or `src/optional_rules/<name>/<name>.md`), in the layout of lute's own rule pages, and `mkdocs.yml` builds them into a site. The README table now links to each page instead of repeating it, and a rule's header comment is a one-line summary.
- New rule `changed_event_single_property` (info) reports `instance.Changed:Connect(function(prop) if prop == "Name" then ... end end)`, a callback whose only statement is one `if` comparing its parameter to a single string that names a property of the receiver's class, with no `else` or `elseif`. `Changed` fires for every property change; `GetPropertyChangedSignal("Name")` fires for just that one. The rule applies when `Changed` is the one declared on `Object`, so `IntValue`, `StringValue` and the other value classes, whose `Changed` passes the new value, are left alone, and so is a receiver typed as a class that has a value-class descendant (`ValueBase`). There is no fix, because `Changed` also fires for properties derived from the one that changed. It is a default rule; turn it off with `ruleconfigs = { changed_event_single_property = { off = true } }` ([#34](https://github.com/Roblox/roblox-api-lints/issues/34)).
- New rule `assign_to_library_property` (error) reports an assignment, compound assignment, or function definition that writes a library property (`math.pi = 3`, `vector.zero += vector.one`, `function utf8.charpattern() end`). The names are the properties the docs list under each library: `math.e`, `math.huge`, `math.nan`, `math.phi`, `math.pi`, `math.sqrt2`, `math.tau`, `utf8.charpattern`, `vector.zero` and `vector.one`. A library function such as `math.abs` is left alone, and so is a bracket write. There is no fix. It is a default rule; turn it off with `ruleconfigs = { assign_to_library_property = { off = true } }` ([#80](https://github.com/Roblox/roblox-api-lints/issues/80)).
- New rule `enum_from_argument` reports `FromName` and `FromValue` on any enum, as in `Enum.Material:FromName`. A literal of the wrong type, a literal `nil`, or a missing argument is an error, because the call throws. A string or number that is not an item of that enum is a warning, because the call returns nil; the fix is only a case-only difference in a name. Item values come from the v1 dump, and from the v2 dump when the v1 dump leaves a deprecated item out. An extra argument is left alone. It is a default rule; turn it off with `ruleconfigs = { enum_from_argument = { off = true } }` ([#75](https://github.com/Roblox/roblox-api-lints/issues/75)).
- New rule `assign_to_datatype` (error) reports an assignment, compound assignment, or function definition that writes a datatype constant or function (`Vector3.zero = v`, `Vector3.new = f`, `CFrame.identity = c`, `function Vector3.new() end`), and a bracket write whose key is a string literal (`Vector3["zero"] = v`). The names are the docs' constants, constructors and functions. An unknown name is left to `unknown_datatype_member`. There is no fix. It is a default rule; turn it off with `ruleconfigs = { assign_to_datatype = { off = true } }` ([#74](https://github.com/Roblox/roblox-api-lints/issues/74), [#81](https://github.com/Roblox/roblox-api-lints/issues/81)).
- New rule `instance_new_parent_argument` (info) reports `Instance.new(className, parent)`. The parent argument puts the instance in the game before the property writes that follow it. A call with one argument is left alone, and so is a literal `nil` parent, a second argument of `...` or `unpack`, and a call inside `typeof`. There is no fix. It is a default rule; turn it off with `ruleconfigs = { instance_new_parent_argument = { off = true } }` ([#73](https://github.com/Roblox/roblox-api-lints/issues/73)).
- New rule `unused_return_value` (warning) reports a statement that calls a datatype static the API data says produces a value and throws that value away (`Vector3.new(1, 2, 3)`, `CFrame.lookAt(a, b)`, `Instance.new("Part")`). Constructors count, and so does a function whose documented return is a value; a function documented as returning `()` does not (`SharedTable.clear`). `SharedTable.increment` and `Instance.new("Part", parent)` are left alone, because each call changes something besides the value it returns. It is a default rule, so it is on wherever `rulepaths` points at `rules/`; turn it off with `ruleconfigs = { unused_return_value = { off = true } }` ([#72](https://github.com/Roblox/roblox-api-lints/issues/72)).
- Datatype statics come only from the docs. `Vector3.max`, `Vector2.min`, `Vector3.fromAxis` and `Vector3.fromNormalId` are no longer treated as known names. `unknown_datatype_member` reports them; a case-only match such as `fromAxis` still offers `FromAxis` when the docs list that spelling.

## 0.6.0 (2026-11-29)

### Breaking

- Rules are turned on and off with lute's own switches, and the `enabled` option every rule accepted is gone.
  - Default rules stay in `rules/`, and pointing `rulepaths` at that folder turns all of them on.
  - The off-by-default rules, `wait_for_child_no_timeout` and `services_at_top`, move to `optional_rules/`. A project turns one on by adding its file to `rulepaths`.
  - Any rule turns off with lute's `ruleconfigs.<rule>.off = true`.
- To upgrade:
  - Replace `options = { enabled = false }` with `off = true`.
  - Replace `options = { enabled = true }` on `wait_for_child_no_timeout` or `services_at_top` with a `rulepaths` entry for `optional_rules/<rule>.luau`.

### Changes

- `connect_in_loop` follows a call to a never-reassigned `local function` one call deep, so `local function setup() part.Touched:Connect(f) end` ... `while true do setup() end` is reported ([#39](https://github.com/Roblox/roblox-api-lints/issues/39)).
- `service_via_dot` finds a service read as an index (`game["Players"]`), off a parenthesized or cast `game` (`(game :: any).CoreGui`), and off a never-reassigned local that holds `game` (`local DataModel = game`). The fix keeps a cast to `any` on the call (`(game:GetService("CoreGui") :: any)`), and there is no fix under any other cast, through a local typed as something with no `GetService` (`local dm: Instance = game`), or with a comment inside the read.

### Fixes

- `connect_in_loop` no longer warns for a connect after an early-exit guard (`if done then break end done = true ...`, or `continue` or `return`): what follows an `if` whose only branch exits is judged as that `if`'s `else`.
- `connect_in_loop` warns, instead of reporting info, for a connect behind `if i == 1` in an inner `for i = 1, n`, since the outer loop runs it on every pass ([#57](https://github.com/Roblox/roblox-api-lints/issues/57)).
- `connect_in_loop` accepts a one-shot guard only when the block writes the same path its condition reads, outside any closure, on a value the loop does not make new or key by (`seen[p]`). `if item.ready then item.used = true ... end` and a guard on a per-iteration `item` are reported as info instead of left alone ([#57](https://github.com/Roblox/roblox-api-lints/issues/57)).

## 0.5.1 (2026-11-24)

- `connect_in_loop` reports a `Connect` under a condition it can't judge as info, and its one-pass and one-shot exemptions are tighter.
- `services_at_top` drops `--!strict` from its published source.

## 0.5.0 (2026-11-24)

- Added `services_at_top`, off by default: services at the top of the file, in alphabetical order, with an autofix.
- `connect_in_loop` finds a signal held in a local that's never reassigned, and a connection overwritten on every pass.
- `restricted_security` skips members guarded by `pcall` or `xpcall`.
- `prefer_canonical_case` leaves the names in a `require` path alone.

## 0.4.1 (2026-11-23)

- Added `connect_in_loop`, `service_via_dot`, `color3_new_out_of_range`, `prefer_udim2_from_scale_or_offset`, `suspicious_udim2_new` and `wait_for_child_no_timeout`. `wait_for_child_no_timeout` is off by default.
- Every rule accepts an `enabled` option.
- The per-rule `ignoreFiles` option is gone in favor of lute's per-rule `ignores`.
- `deprecated_api` skips documentation samples only when asked.
- Published sources drop `--!strict`.

## 0.4.0 (2026-11-20)

- `deprecated_api` doesn't report in a documentation sample attached to a deprecated API.
- Multipack publishes the package to Rotriever and LPM.

## 0.3.1 (2026-11-20)

- Fixed a crash on method definitions in `prefer_enum_item` and `comparison_type_mismatch`.
- `prefer_enum_item` parenthesizes its fix for a call written without parentheses.

## 0.3.0 (2026-11-20)

- Added `property_type_mismatch`, `literal_argument_type`, `yield_in_unyieldable`, `comparison_type_mismatch` and `prefer_enum_item`.
- Value and parameter types are merged, so a rule reports only what no source accepts.
- Publishing goes through approved-commits.

## 0.2.0 (2026-11-20)

- Added `wrong_argument_count`, `dot_method_call`, `unsafe_in_parallel`, `assign_to_readonly`, `not_scriptable_member` and `prefer_canonical_case`. `prefer_canonical_case` replaces `deprecated_api`'s `reportLegacyAliases` option.
- Deprecated global functions are reported.
- Projects can supply their own API data.
- Lowercase-first member names and v2 enum items are accepted.

## 0.1.0 (2026-11-19)

- First release: Roblox engine API lint rules for lute, published to LPM.
