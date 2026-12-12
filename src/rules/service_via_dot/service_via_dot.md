# service_via_dot

This lint rule checks for a service read as a child of `game` instead of through `game:GetService`.

| Severity | Default |
|---|---|
| info | on |

Turn it off with `ruleconfigs = { service_via_dot = { off = true } }`, or set its severity with `severity`. See [Turning rules on](../../../docs/index.md#turning-rules-on).

## Why this is discouraged

`game.Players` looks up a child of the DataModel by name. That works for services that exist at startup, but errors for one that has not been created yet (`TweenService is not a valid member of DataModel`), and misses a service whose name was changed. `GetService` creates the service on demand and finds it by class.

This is a robustness hint, so it is `info`. Raise it with `ruleconfigs = { service_via_dot = { severity = "warning" } }`, or silence it with `{ off = true }`.

## Example violations

`service_via_dot` will report the following:

```luau
local players = game.Players
local replicated = game["ReplicatedStorage"]
local coreGui = (game :: any).CoreGui
```

You should instead do:

```luau
local players = game:GetService("Players")
```

The DataModel is `game`, in parentheses or cast, or a local that holds it and is never reassigned (`local DataModel = game`, fixed to `DataModel:GetService(...)`). The name may be an index with a string.

Only a name that is a service class in the API data is checked, so `game.Foo`, and a child that happens to share a service's name where there is no such service, are not reported.

## Not reported

- `game.Workspace` and `game.RunService`, which are real read-only properties of DataModel, not child lookups.
- A write (`game.Players = x`) and a name in a function statement (`function game.Players.Remote.OnServerInvoke()`), where the fix would not be valid code.
- Code in a parallel phase, where `GetService` is not safe to call (`unsafe_in_parallel` reports it) and reading the child is. Get the service before `task.desynchronize()` instead.

## Autofix

The fix is the `GetService` call. A cast to `any` stays on the fixed call, so strict code that reads children the API does not list still type-checks. There is no fix under any other cast, through a local typed as something with no `GetService` (`local dm: Instance = game`), or when a comment sits inside the read, which the fix would delete.

## Options

| Option | Meaning |
|---|---|
| `allow` | A list of services to leave alone, such as `{ "CoreGui" }`. |
