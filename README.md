# engine-api-lints

`lute lint` rules that check Luau code against the Roblox engine API surface:
does this class / member / enum item / datatype constructor actually exist in
the live engine build. The API snapshot is regenerated per engine release.

## Rules

Each rule is a folder in `src/rules` or `src/optional_rules`, with a `<name>.md` page beside its code that says what it reports and leaves alone, what its fix does and what options it takes. An **optional** rule is off until a project lists its folder (see below).

| Rule | Severity | Checks |
|---|---|---|
| [`unknown_enum`](src/rules/unknown_enum/unknown_enum.md) | error | that `Enum.Foo` names an enum and that `Enum.Foo.Bar` names one of its items |
| [`enum_from_argument`](src/rules/enum_from_argument/enum_from_argument.md) | error, warning | the argument of `Enum.X:FromName` and `Enum.X:FromValue` |
| [`invalid_class_name`](src/rules/invalid_class_name/invalid_class_name.md) | error | that a class name passed as a string names a real class of the right kind |
| [`instance_new_parent_argument`](src/rules/instance_new_parent_argument/instance_new_parent_argument.md) | info | for `Instance.new` called with a parent as its second argument |
| [`unknown_member`](src/rules/unknown_member/unknown_member.md) | error, warning | that a member accessed on an engine class exists |
| [`unknown_datatype_member`](src/rules/unknown_datatype_member/unknown_datatype_member.md) | error | that a static accessed on an engine datatype or a library exists, such as `Vector3.new`, `CFrame.identity`, `task.wait` or `math.pi` |
| [`suspicious_udim2_new`](src/rules/suspicious_udim2_new/suspicious_udim2_new.md) | warning | for `UDim2.new` called with one, two or three arguments |
| [`color3_new_out_of_range`](src/rules/color3_new_out_of_range/color3_new_out_of_range.md) | warning | for `Color3.new` called with a number literal outside the range 0 to 1 |
| [`deprecated_api`](src/rules/deprecated_api/deprecated_api.md) | warning | for deprecated classes, members, enum items, and global or library functions such as `wait`, `spawn` and `delay` |
| [`prefer_canonical_case`](src/rules/prefer_canonical_case/prefer_canonical_case.md) | info, error | for a member written with a lowercase first letter |
| [`prefer_enum_item`](src/rules/prefer_enum_item/prefer_enum_item.md) | info | for an enum item written as a string where the engine takes the enum |
| [`prefer_udim2_from_scale_or_offset`](src/rules/prefer_udim2_from_scale_or_offset/prefer_udim2_from_scale_or_offset.md) | info | for `UDim2.new` where the scale pair or the offset pair is the literal `0` |
| [`assign_to_readonly`](src/rules/assign_to_readonly/assign_to_readonly.md) | error | for assignments to an engine property that the API dump marks `ReadOnly` |
| [`assign_to_datatype`](src/rules/assign_to_datatype/assign_to_datatype.md) | error | for assignments to a constant or function of an engine datatype, such as `Vector3.zero` |
| [`assign_to_library_property`](src/rules/assign_to_library_property/assign_to_library_property.md) | error | for assignments to a property of a Luau library, such as `math.pi` |
| [`changed_event_single_property`](src/rules/changed_event_single_property/changed_event_single_property.md) | info | for a `Changed` callback that only acts on one property by name |
| [`connect_in_loop`](src/rules/connect_in_loop/connect_in_loop.md) | warning, info | for an engine event connected on every iteration of a loop, with the connection thrown away |
| [`not_scriptable_member`](src/rules/not_scriptable_member/not_scriptable_member.md) | error | for use of a member that the API dump tags `NotScriptable` |
| [`dot_method_call`](src/rules/dot_method_call/dot_method_call.md) | error | for an engine method called with `.` instead of `:` |
| [`unsafe_in_parallel`](src/rules/unsafe_in_parallel/unsafe_in_parallel.md) | error | for a member used in a parallel phase that its thread safety does not allow |
| [`property_type_mismatch`](src/rules/property_type_mismatch/property_type_mismatch.md) | error, warning | for a literal of the wrong type assigned to an engine property |
| [`literal_argument_type`](src/rules/literal_argument_type/literal_argument_type.md) | error, warning | for a literal passed to a method parameter that cannot take it |
| [`wrong_argument_count`](src/rules/wrong_argument_count/wrong_argument_count.md) | error, warning | for a call of an engine method with a number of arguments its signature does not allow |
| [`comparison_type_mismatch`](src/rules/comparison_type_mismatch/comparison_type_mismatch.md) | error | for a property compared with a literal of another type |
| [`yield_in_unyieldable`](src/rules/yield_in_unyieldable/yield_in_unyieldable.md) | error, warning | for a call that yields, inside a function the engine runs where yielding is not allowed |
| [`unused_return_value`](src/rules/unused_return_value/unused_return_value.md) | warning | for a statement that calls a function which only builds and returns a value, and throws the value away |
| [`wait_for_child_no_timeout`](src/optional_rules/wait_for_child_no_timeout/wait_for_child_no_timeout.md) | info, **optional** | for `Instance:WaitForChild` called with no timeout |
| [`service_via_dot`](src/rules/service_via_dot/service_via_dot.md) | info | for a service read as a child of `game` instead of through `game:GetService` |
| [`services_at_top`](src/optional_rules/services_at_top/services_at_top.md) | info, **optional** | that services are declared once, at the top of the file, in alphabetical order |
| [`restricted_security`](src/rules/restricted_security/restricted_security.md) | error | for a member that the script's security context cannot access |
| [`no_custom_color`](src/optional_rules/no_custom_color/no_custom_color.md) | warning, **optional** | for `Color3` constructors (`new`, `fromRGB`, `fromHSV`, `fromHex`) in feature code instead of a shared palette |
| [`gui_color_contrast`](src/optional_rules/gui_color_contrast/gui_color_contrast.md) | warning, **optional** | for a text and background `Color3` pair that fails the WCAG 2.1 contrast ratio |
| [`prefer_attributes_over_value_objects`](src/optional_rules/prefer_attributes_over_value_objects/prefer_attributes_over_value_objects.md) | info, **optional** | for an `Instance.new` call creating a `*Value` object whose type attributes support |
| [`prefer_audio_api`](src/optional_rules/prefer_audio_api/prefer_audio_api.md) | info, **optional** | for `Instance.new("Sound")` or `Instance.new("SoundGroup")` instead of the Audio API |
| [`prefer_font_face`](src/optional_rules/prefer_font_face/prefer_font_face.md) | info, **optional** | for assigning the legacy `Font` property on a `GuiObject` instead of `FontFace` |
| [`prefer_input_action_system`](src/optional_rules/prefer_input_action_system/prefer_input_action_system.md) | info, **optional** | for a use of `ContextActionService` instead of the Input Action System |
| [`prefer_stylesheet_styling`](src/optional_rules/prefer_stylesheet_styling/prefer_stylesheet_styling.md) | info, **optional** | for a direct assignment to a visual styling property on a `GuiObject` |
| [`prefer_update_async`](src/optional_rules/prefer_update_async/prefer_update_async.md) | info, **optional** | for a `SetAsync` call on a data store instead of `UpdateAsync` |
| [`remote_fire_in_render_loop`](src/optional_rules/remote_fire_in_render_loop/remote_fire_in_render_loop.md) | warning, **optional** | for a `RemoteEvent` fired inside a `RunService` per-frame callback |
| [`unguarded_network_call`](src/optional_rules/unguarded_network_call/unguarded_network_call.md) | warning, **optional** | for a network or storage call made outside `pcall` or `xpcall` |

### Skipping files for one rule

lute lint does this itself: a rule's `ignores` is a list of globs the rule skips, while the others still check those files (lute's global `ignores` skips every rule):

```luau
ruleconfigs = {
	deprecated_api = { ignores = { "legacy/**", "**/compat.luau", "Instance-Remove1.lua" } },
}
```

Use it for code that is meant to use old APIs, such as compat shims, migration fixtures, tests of deprecated behavior, or documentation samples that exist to show a deprecated API.

### Turning a rule on or off

The rules use lute's own switches; no rule has an option for this.

- **Default rules** live in `rules/`, and pointing `rulepaths` at that folder turns all of them on.
- **Optional rules** live in `optional_rules/`. They are too noisy to be on everywhere, so they are off until a project lists the folder (the table marks them "optional"):

  ```luau
  rulepaths = {
  	"./Packages/_Index/RobloxApiLints/RobloxApiLints/rules",
  	"./Packages/_Index/RobloxApiLints/RobloxApiLints/optional_rules/wait_for_child_no_timeout",
  },
  ```

- **Any rule** turns off with lute's `off`:

  ```luau
  ruleconfigs = {
  	deprecated_api = { off = true },
  }
  ```

Most violations carry a `suggestedfix` (`lute lint --auto-fix`)
and a `target` link to the API's creator-docs page.

A "did you mean" hint is not a fix. A name the snapshot does not know is often real, just
newer or internal, so the unknown-name rules (`invalid_class_name`, `unknown_enum`,
`unknown_datatype_member`, `unknown_member`) put the closest name in the message but offer a
`suggestedfix` only for a case-insensitive exact match (`part` -> `Part`).

## How receivers are resolved

Lint rules see syntax only — no typechecker. `src/util/resolve.luau` infers an
expression's class from `game` / `workspace` / `script` / `plugin`,
`game:GetService("X")`, `Instance.new("X")`, `FindFirstChildOfClass("X")`,
type annotations (`p: BasePart`), never-reassigned locals, and property value /
method return types from the dump. Each result is *exact* or a *lower bound*;
on a lower bound a member is accepted if any subclass declares it.
Unresolved expressions are never flagged.

`inst.Foo` reads can't be strictly checked because `Foo` may be a child
(`workspace.Baseplate`), so only near-miss typos are reported there. `:` calls
and property writes are strict: children aren't callable and Instances reject
writes to unknown keys.

## Use it

Clone this repo and point lute at the rules (needs [lute](https://github.com/luau-lang/lute/releases) 1.0.1 nightly 20260820 or newer):

```sh
lute lint --no-default-lints -r path/to/roblox-api-lints/src/rules <paths...>
```

`RobloxApiLints` is published by the maintainers from a reviewed commit, so this repository holds no publish workflow or credentials. Versions are immutable, so a release bumps `version` in both `pkg.luau` and `rotriever.toml`. `examples/consumer.config.luau` shows the `.config.luau` rule path for a package installed under `Packages/`.

The package ships the rules and an API snapshot of one Studio release (`api.version`). Code that targets newer APIs needs a newer package version.

## Your own API data

By default the rules check against the release snapshot bundled with the package. To check against a build's own data, for example the `documentation.json` a pull request builds, set `globals.robloxApiLints` in your `.config.luau` (see `examples/own-api-data.config.luau`):

| key | meaning |
|---|---|
| `docs` | path to a `documentation.json` |
| `dump` | path to a Full API dump (v1 format) |
| `dump2` | path to a v2 API dump, read only for enum items (it lists deprecated items the v1 dump omits) |
| `bundled` | `true` to also accept everything in the bundled snapshot |

Every listed source is merged, and a rule reports only what none of them know. The two main kinds of data fail in opposite ways, which is why merging them works well:

- A `documentation.json` from a newer build knows APIs the release does not, but not APIs that exist and are left out of the docs.
- A release dump knows those undocumented APIs, but not ones added since.

Classes known only from documentation do not say whether they are services or creatable, so `Instance.new` and `GetService` kind checks skip them. At least one of `docs`, `dump`, `dump2` and `bundled` is required (`dump2` alone is rejected, since it has no classes), and a file that cannot be read is an error that names it.

## Engine behavior the rules mirror

The engine accepts a lowercase first letter when a member of an instance, service or event is read, called or connected: `RunService.renderStepped`, `HttpService:urlEncode`, `part.anchored` and `game:getService` all work, so the rules accept them. Of the 792 member names reachable on 32 classes, all 792 work this way. It does not apply to:

- assignments: `part.anchored = true` and `part.size += v` throw "is not a valid member". Properties the dump lists under a lowercase name of their own (`part.archivable`) are real and can be assigned,

- enum items, enum names, class names or service names (`Enum.Material.plastic` and `Instance.new("part")` fail),
- other casings (`part.ANCHORED`) or typos,
- strings the engine looks up itself (`part:GetPropertyChangedSignal("anchored")` throws),
- datatype statics. Those use the spelling in the docs. `Vector3.fromAxis` is an unknown member; `unknown_datatype_member` can fix it to `FromAxis` because that spelling is documented. `Vector3.max` is an unknown member too, and the docs have no static by that name to fix it to.

This was checked by running each name against the engine, not inferred from the data: the dumps and docs do not list the lowercase instance aliases.

`prefer_canonical_case` reports the lowercase member names as `info`, with the capitalized name as the fix. A lowercase name that is *assigned* is an `error`, because it throws. Raise it with `ruleconfigs = { prefer_canonical_case = { severity = "warning" } }`, or silence it with `{ off = true }`. Names the dump lists as deprecated aliases (`archivable`) stay with `deprecated_api`.

To apply the fixes, run `lute lint --auto-fix <paths>`. It rewrites each lowercase name in place, from both `prefer_canonical_case` and `deprecated_api`. lute assumes fixes do not overlap, so review the diff after running it.

## Data

```sh
lute run scripts/fetch.luau          # live v1 and v2 dumps + Documentation.zip → data/download/
lute run scripts/generate.luau       # data/download/* → src/api/generated.luau
```

* **Full API dump** — classes, members, tags (Service, NotCreatable,
  Deprecated, ...), security, enums. Public per build at
  `https://setup.rbxcdn.com/<clientVersionUpload>-Full-API-Dump.json`;
  `clientVersionUpload` comes from
  `https://clientsettings.roblox.com/v2/client-version/WindowsStudio64`.
  (`setup.rbxcdn.com/versionQTStudio` is frozen at a 2023 build — don't use it.)
* **documentation.json** (optional) — public per build inside
  `https://setup.rbxcdn.com/<clientVersionUpload>-Documentation.zip`, the same
  artifact the creator docs build consumes. The only machine-readable source
  for datatypes, libraries and globals, plus deprecation messages. Its `tags`
  are always empty, so it can't replace the dump. Without it,
  `unknown_datatype_member` checks nothing.

`src/api/generated.luau` is committed so consumers need no network access; a
per-release job should regenerate it and open a PR (the diff doubles as an API
changelog; it is marked `linguist-generated`, so GitHub collapses it and review bots skip it. Expand
it and read it on those PRs: removals, new deprecations and a run without the v2 dump, which drops
enum items, show up only there).

## Develop

```sh
lute test src tests
lute lint --no-default-lints -r src/rules <paths...>
```

Each rule's tests sit beside its code, in `src/rules/<name>/<name>.test.luau` or `src/optional_rules/<name>/<name>.test.luau`. `tests/` holds the tests of shared code, one file per topic:
`tests/data_*.test.luau` cover how the API data is built,
configured and merged, and `tests/helpers.luau` has the shared helpers (`violations`, `config`, `docsOnly`,
the fixture paths). To add a rule, copy a small one such as `src/rules/assign_to_readonly/`.

## License

Released under the [MIT License](LICENSE). The deprecation messages in `src/api/generated.luau` come from the Roblox Creator Documentation, which is licensed separately; see [NOTICE.md](NOTICE.md). See [CONTRIBUTING.md](CONTRIBUTING.md) to contribute.
