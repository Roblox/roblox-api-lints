# engine-api-lints

`lute lint` rules that check Luau code against the Roblox engine API surface:
does this class / member / enum item / datatype constructor actually exist in
the live engine build. The API snapshot is regenerated per engine release.

## Rules

| Rule | Severity | Catches |
|---|---|---|
| `unknown_enum` | error | `Enum.Matrial`, `Enum.Material.Plastik`, `Enum.Material:GetItems()`. A close name is offered as "did you mean" in the message; the autofix is only for a case-only difference (`Enum.material`) |
| `enum_from_argument` | error / warning | `Enum.Material:FromName(5)`, `Enum.Material:FromValue("Plastic")`, `Enum.Material:FromName()`. `FromName` needs a string and `FromValue` needs a number; a number is not converted to a string, and a numeric string is not converted to a number. A missing argument or a literal `nil` throws, so that is an error. A string or number that is not an item returns nil, so that is a warning; a close name is only a hint, and the fix is only a case-only difference (`"plastic"`). An extra argument is left alone, and so is a trailing `...` or `unpack`, a non-literal, and a call written with `.` |
| `invalid_class_name` | error | `Instance.new("Prat")`, `Instance.new("BasePart")` (not creatable), `game:GetService("Part")`, `inst:IsA("Modle")`. A close name is only a hint in the message (`ProcessService` is a real internal class, not `PlacesService`); the autofix is only for a case-only difference (`Instance.new("part")`) |
| `instance_new_parent_argument` | info | `Instance.new("Part", parent)`: the parent argument puts the instance in the game before the property writes that follow, so each write replicates on its own. The docs say to create the instance, set its properties, and assign `Parent` last. A call with one argument is left alone, and so is a literal `nil` parent, a second argument of `...` or `unpack` (it may be the parent), and a call inside `typeof` (that operand never runs). Parentheses around `...` or `unpack` count as one value, so that call is reported. No fix, because moving the parent changes when the instance enters the game |
| `unknown_member` | error / warning | `part:Destory()`, `part:Touched()`, `part.Ancored = true`, `p:GetPropertyChangedSignal("Colr")`; warning for near-miss reads like `workspace.Gravty`. A close name is only a hint in the message; the autofix is only for a case-only difference |
| `unknown_datatype_member` | error | `Vector3.nwe`, `CFrame.Identity`, `task.wiat`. A close name is only a hint in the message; the autofix is only for a case-only difference (`CFrame.Identity` -> `identity`) |
| `suspicious_udim2_new` | warning | `UDim2.new` with one, two or three arguments, which is neither the four-number form nor the two-`UDim` form (`UDim2.new(1, 1)`), and usually means `UDim2.fromScale` or `fromOffset`. Two arguments with no number literal are left alone, since they may be `UDim` values, and so is a call whose last argument is a call or `...`, since it may supply the rest. No fix, since scale or offset is a guess |
| `color3_new_out_of_range` | warning | `Color3.new` with a number literal outside 0 to 1 (`Color3.new(255, 0, 0)`), usually 0 to 255 values meant for `Color3.fromRGB`. Only literals are judged. Autofix to `Color3.fromRGB` when all three arguments are whole numbers from 0 to 255 and one is above 25; a small value above 1 can be a deliberate overbright color, so otherwise the message comes without a fix |
| `deprecated_api` | warning | deprecated classes / members / enum items, global and library functions (`wait`, `spawn`, `delay`), with the docs' message; autofix when the dump names a preferred descriptor (`archivable` → `Archivable`) |
| `prefer_canonical_case` | info / error | lowercase-first member names the engine tolerates but the docs do not use (`part.anchored` → `Anchored`); an error when the name is assigned |
| `prefer_enum_item` | info | an enum item written as a string where the engine takes the enum (`part.Material = "Plastic"`, `humanoid:ChangeState("Jumping")`); the standard form is `Enum.Material.Plastic`, and the fix writes it. The string works, so this is low severity. Unknown names and numbers are not reported. Needs a Full API dump |
| `prefer_udim2_from_scale_or_offset` | info | `UDim2.new(a, 0, b, 0)` where the offsets are the literal `0` (`UDim2.fromScale(a, b)`), or `UDim2.new(0, a, 0, b)` where the scales are (`UDim2.fromOffset(a, b)`). All four zero is left alone, and only the literal `0` counts. Autofix, left out when the call holds a comment (a kept argument that spans lines is copied as written). Style, so `info` |
| `assign_to_readonly` | error | assignments to properties the dump marks `ReadOnly` (`part.ClassName = "x"`) |
| `assign_to_datatype` | error | assignments to a datatype constant or function from the docs (`Vector3.zero = v`, `Vector3.new = f`, `CFrame.identity = c`, `Vector3.one += Vector3.one`, `function Vector3.new()`), including a bracket write with a string key (`Vector3["zero"] = v`). The datatype table is read-only, so the write throws. No fix |
| `assign_to_library_property` | error | assignments to a library property from the docs (`math.pi = 3`, `vector.zero += vector.one`, `function utf8.charpattern()`). The library table is read-only, so the write throws. A library function such as `math.abs` throws the same way and is left alone, and so is a bracket write (`math["pi"] = 3`). No fix |
| `changed_event_single_property` | info | `instance.Changed:Connect(function(prop) if prop == "Name" then ... end end)`: a callback whose only statement is one `if` comparing its parameter to a string. Use `GetPropertyChangedSignal("Name")`. Value classes (`IntValue`, `StringValue`) are left alone, because their `Changed` passes the new value. No fix |
| `connect_in_loop` | warning (info under a condition it cannot judge) | a discarded `:Connect()` / `:ConnectParallel()` on an engine event inside a `for`, `while` or `repeat` loop, where each pass adds another handler to the same signal (`while true do task.wait(1) Players.PlayerAdded:Connect(f) end`). Only a receiver read directly off a value that is the same every pass (a never-assigned local or global, a service) is reported, including a signal kept in a never-reassigned local (`local touched = part.Touched`). Left alone: a per-iteration receiver (`for _, p in parts do p.Touched:Connect(f) end`, `Instance.new("Part").Touched:Connect(f)`, `player.Character.PrimaryPart.Touched`), a handler that captures a per-iteration value or is defined in the loop, a kept connection (`local c = ev:Connect(f)`; but `conn = ev:Connect(f)` into a plain local that is not read in the loop or in another function is reported, since each pass overwrites the last), a connect followed by `break` / `return` or after an early-exit guard (`if done then return end done = true ...`), a connect under an `if` that sets the same field its condition reads, outside any closure (`if not connected then connected = true ...`; a changing condition that sets nothing, like `if f() then`, is reported as `info` instead) and a loop that runs once (`repeat ... until true`). Functions written in the loop are not searched; a never-reassigned `local function` the loop calls is followed one call deep |
| `not_scriptable_member` | error | members tagged `NotScriptable`, which scripts cannot reach |
| `dot_method_call` | error | a method called with `.` instead of `:` (`part.Destroy()`, `part.FindFirstChild("x")`); autofix to `:` |
| `unsafe_in_parallel` | error | members a parallel phase may not use: calling an `Unsafe` method, reading or writing an `Unsafe` property, or writing a `ReadSafe` property after `task.desynchronize()` or in a `ConnectParallel` / `BindToMessageParallel` callback. Needs a Full API dump |
| `property_type_mismatch` | error / warning | a literal assigned to a property that cannot hold it (`part.Size = 5`, `part.Name = true`, `part.Parent = "x"`, `part.Material = "Plastc"`); a warning where the engine stores 0 (`part.Transparency = true`). The engine converts a lot (`part.Anchored = "yes"`, `part.Material = "Plastic"`), so only what throws or loses the value is reported. Needs a Full API dump |
| `literal_argument_type` | error / warning | a literal passed to a method parameter that cannot take it (`part:FindFirstChild("a", "x")`, `part:IsDescendantOf("x")`, `part:MoveTo(5)`); a warning where the engine passes it on with a warning (`part:FindFirstChild(true)`). Functions the engine parses itself (`WaitForChild`) are not checked. Needs a Full API dump |
| `wrong_argument_count` | error | method calls with too few arguments (`part:FindFirstChild()`); `options.reportExtra = true` also warns about extra ones, which the engine ignores. Needs a Full API dump: a docs-only config has no argument data |
| `comparison_type_mismatch` | error | a property compared with a literal of another type, which is always false (`==`) or always true (`~=`): `part.Material == "Plastic"` (an EnumItem never equals a string; fix `Enum.Material.Plastic`), `part.Name == 5`, `part.Anchored == "true"`. `nil` is left alone. Needs a Full API dump |
| `yield_in_unyieldable` | error / warning | a yield inside a function the engine runs where yielding throws: a `table.sort` comparator, a `string.gsub` callback, a metamethod other than `__call` (`__index`, `__tostring`, ...) or a generic-for iterator function. `task.wait()`, `wait()`, `coroutine.yield()` and `event:Wait()` are errors; a method the dump tags `Yields` (`GetProductInfo`, `WaitForChild`) is a warning. Only calls written directly in the function are found. Needs a Full API dump for the methods |
| `unused_return_value` | warning | a statement that calls a datatype static the API data says produces a value, and throws that value away: `Vector3.new(1, 2, 3)`, `CFrame.lookAt(a, b)`, `Color3.toHSV(c)`, `Instance.new("Part")`. Constructors count, and so does a function whose documented return is a value; a function documented as returning `()` does not (`SharedTable.clear`). `SharedTable.increment` is left alone: it updates the table and also returns the old number, and dropping that number is normal. Left alone: a kept, returned or passed-on result, a deliberate `local _ = ...`, a method called on the result, `Instance.new("Part", parent)` (the parent argument is the effect, so an `Instance.new` call is reported only when its one argument is the class name, not when it ends in `...` or a call), `game:GetService("X")` (a bare call is sometimes how a script makes a service load), and a name the data does not list (`unknown_datatype_member` reports that). No fix, since the missing assignment or `return` is the author's to write |
| `wait_for_child_no_timeout` | info, **optional** | `:WaitForChild(name)` with no timeout (`workspace:WaitForChild("Folder")`, `character:WaitForChild("Humanoid")`): it waits forever if the child never appears, and the engine only warns after 5 seconds. A second argument of any kind counts as a timeout. No fix, since the wait and the nil handling are the author's call. The receiver does not have to be resolved, since nothing but an Instance has a method of this name; `options.resolvedOnly = true` reports only receivers known to be an Instance. `script:WaitForChild(...)` is left alone, since a script's own children ship with it. A robustness hint rather than a bug, and noisy where most waits are deliberate, so it is `info` and optional: add `optional_rules/wait_for_child_no_timeout.luau` to `rulepaths` to turn it on, and raise it with `severity = "warning"` |
| `service_via_dot` | info | a service read as a child of `game` (`game.Players`, `game.CoreGui`) instead of `game:GetService("Players")`: the child lookup errors for a service that has not been created yet and misses one that was renamed. The DataModel may be `game`, parenthesized or cast (`(game :: any).CoreGui`, fixed with the cast kept; no fix under another cast or with a comment inside the read), or a never-reassigned local holding it (`local DataModel = game`), and the name may be an index (`game["Players"]`); only a name that is a service class is checked. Autofix to `game:GetService("X")`. Left alone: `game.Workspace` and `game.RunService`, which are real properties of DataModel; a write (`game.Players = x`) and a name in a function statement (`function game.Players.Remote.OnServerInvoke()`), where the fix would not parse; and code in a parallel phase, where `GetService` is not safe to call. `options.allow` lists more services to leave alone. A robustness hint, so `info` |
| `services_at_top` | info, **optional** | Services declared once, at the top of the file, in alphabetical order. Reports a block of `local X = game:GetService("X")` lines that is out of order (a blank line starts a new block; a comment above a line moves with it; the file header stays), a `local X = game:GetService("X")` after other code, and `game:GetService("X")` used inline. `lute lint --auto-fix` sorts the block, moves a late declaration up, turns an inline use into the local's name and adds the local to the top (a new block above the first statement if there is none), all in one pass. A call is moved only when it runs on every load: at the top level, outside a function, not in a branch or loop body, not on the right of `and` / `or` or in an `if` expression's branch, not inside `typeof` (types are erased), and not after a top-level `return` that can skip it. The condition of an `if` or `while`, a `for`'s bounds and iterator, a `repeat` body, and the left of `and` / `or` do run, so those are moved. A late declaration after a top-level `return` is not reported, and a class that exists but is not a service (such as `"Player"`) is left to `invalid_class_name`. A use that may not run is still renamed to the local when the file already declares it at the top, and is otherwise left alone and not reported. A `GetService` inside `pcall` / `xpcall` is left alone, and a name the file already uses for something else (or that is bound again or reassigned) is reported without a fix, as are a use above the first block, a `GetService` call on a line of its own, and a line another rule fixes (`game:getService`, a misspelled service). Style only, so it is optional: add `optional_rules/services_at_top.luau` to `rulepaths` to turn it on |
| `no_custom_color` | warning, **optional** | `Color3.new`, `Color3.fromRGB`, `Color3.fromHSV` and `Color3.fromHex` calls, so feature code takes its colors from a shared palette. The arguments do not matter. Exempt the palette file with the rule's `ignores`. No fix |
| `restricted_security` | error | `PluginSecurity` / `RobloxScriptSecurity` members used from the wrong context, except those guarded by `pcall` / `xpcall` (`options.context = "game" \| "plugin" \| "commandbar"`) |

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
- **Optional rules** live in `optional_rules/`. They are too noisy to be on everywhere, so they are off until a project lists the file (the table marks them "optional"):

  ```luau
  rulepaths = {
  	"./Packages/_Index/RobloxApiLints/RobloxApiLints/rules",
  	"./Packages/_Index/RobloxApiLints/RobloxApiLints/optional_rules/wait_for_child_no_timeout.luau",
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
lute test tests
lute lint --no-default-lints -r src/rules <paths...>
```

Tests live one file per rule or topic in `tests/`, so adding a rule touches only its own file:
`tests/<rule_name>.test.luau` holds a rule's tests, `tests/data_*.test.luau` cover how the API data is built,
configured and merged, and `tests/helpers.luau` has the shared helpers (`violations`, `config`, `docsOnly`,
the fixture paths). To add a rule, copy a small one such as `tests/assign_to_readonly.test.luau`.

## License

Released under the [MIT License](LICENSE). The deprecation messages in `src/api/generated.luau` come from the Roblox Creator Documentation, which is licensed separately; see [NOTICE.md](NOTICE.md). See [CONTRIBUTING.md](CONTRIBUTING.md) to contribute.
