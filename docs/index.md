# RobloxApiLints

`lute lint` rules that check Luau code against the Roblox engine API: does this class, member, enum item or datatype constructor exist in the live engine build, and is it used the way the engine accepts. The API snapshot is regenerated per engine release.

Every rule has a page under Rules. Each page says what the rule checks, why, and what it reports, and lists what it leaves alone, what its fix does, and its options.

## Turning rules on

Point `rulepaths` at the `rules` folder to turn on every default rule. An optional rule is off until a project lists its folder:

```luau
rulepaths = {
	"./Packages/_Index/RobloxApiLints/RobloxApiLints/rules",
	"./Packages/_Index/RobloxApiLints/RobloxApiLints/optional_rules/wait_for_child_no_timeout",
},
```

Any rule turns off with lute's `off`, and takes a different severity with `severity`:

```luau
ruleconfigs = {
	deprecated_api = { off = true },
	service_via_dot = { severity = "warning" },
}
```

See [Installation](installation.md) for setting up Lute, package managers (`lute pkg`, Wally, or Rotriever), and `.config.luau`, or the [`lute lint` docs](https://lute.luau.org/cli/lint/) for shared options such as `ignores`.

## Which code the rules can check

A lint rule sees only the text of a file. There is no type checker. So a rule that depends on the receiver's class first works out which engine class the value on the left holds. When it can't, it reports nothing (except the optional `wait_for_child_no_timeout`, which reports unresolved receivers unless `resolvedOnly` is on). A rule that stays quiet on a line does not mean the line is right.

A rule knows the class of:

- `game`, `workspace` and `plugin`, and `script` as some kind of script.
- `Instance.new("Part")` and `game:GetService("Players")` when the name is a string literal, and `game.Players` for a service read with a dot.
- A value annotated or cast to an engine class: `local function f(part: BasePart)`, `x :: Model`.
- `FindFirstChildOfClass("Humanoid")`, `FindFirstChildWhichIsA("BasePart")`, the other class-named lookups, and `Clone()`, when called on a value whose class is already known.
- A property or method result the API gives a class, such as `part.Parent` or `player.Character`, when read or called on a value whose class is already known. The rule knows only that class, not a subclass: `WaitForChild` returns an `Instance`.
- A local declared from any of these and never assigned again.

It does not know the class of:

- An untyped function parameter or a table field (`self.button`).
- A child read by name, such as `script.Parent.ScoreEvent`.
- An unannotated local declared without a value, or assigned anywhere after its declaration.

To get these lines checked, annotate or cast the value:

```luau
local scoreEvent = ReplicatedStorage:WaitForChild("ScoreEvent") :: RemoteEvent
local function onTouched(part: BasePart) end
```
