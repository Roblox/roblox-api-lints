# services_at_top

This lint rule checks that services are declared once, at the top of the file, in alphabetical order.

| Severity | Default |
|---|---|
| info | off |

Turn it on by adding `optional_rules/services_at_top` to `rulepaths`. See [Turning rules on](../index.md#turning-rules-on).

## Why this is discouraged

A file that gets its services in one sorted block at the top is easy to scan, and it is clear what the file depends on. This is style only, so the rule is optional. Add `optional_rules/services_at_top` to `rulepaths` to turn it on.

Three things are reported:

- A block of `local X = game:GetService("X")` lines that is not in alphabetical order by service name. A block is the lines with no blank line between them, and a blank line starts a new block, so groups the author kept apart are sorted separately.
- A `local X = game:GetService("X")` at the top level of the file after other code. The first statement that is not a `local` or a type alias ends the top.
- `game:GetService("X")` used inline, as a value, instead of through a local. That is an unconditional use at the top level of the file, or any use in a file that already declares the service's local at the top.

## Example violations

`services_at_top` will report the following:

```luau
local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")

local function onJoin()
	local count = #game:GetService("Players"):GetPlayers()
end
```

You should instead do:

```luau
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local function onJoin()
	local count = #Players:GetPlayers()
end
```

## Not reported

The rule leaves alone anything that moving would change.

- **A `GetService` that may not run on load.** This is a call inside a function (`local function` and `function M.f` included), the body of an `if`, `while` or `for`, an `elseif` (its condition too), a branch of an `if` expression, the right side of `and` or `or`, a `typeof` (types are erased and never run), or after a top-level `return` that can skip it. The condition of an `if` or `while`, a `for`'s bounds and iterator, a `repeat` body and its `until`, and the left of `and` or `or` do run when that statement is reached, so those are moved.

    Hoisting a call that may not run makes it run on every load, and the code around it often guards it for a reason. In a Studio play test `game:GetService("NetworkServer")` threw on the client (`lacking capability RobloxEngine`), `TaskScheduler` and `LuaSettings` threw on both sides, and `LoginService` returned `nil`, so a hoisted call to any of them would break the whole file at load.

    Such a use is still renamed to the local when the file already declares one at the top, since that call runs at load anyway. Otherwise it is left alone and not reported. A late declaration after a top-level `return` is not reported either, because the message would say to move it above the guard.

- **A `GetService` inside the arguments of `pcall` or `xpcall`.** The guard is the point, and moving the call out of it would turn a handled error into one at load time.
- **A name that cannot be added safely.** The file already uses the service's name for something else, a late declaration's name is used between the block and it, or the local's name is bound again or assigned anywhere (a parameter, an inner local, `Players = nil`). These are still reported, without a fix.
- **A use above the first block of services,** which would come before the local it needs.
- **A `game:GetService("X")` that is a statement of its own,** since a bare name there would not parse.
- **A line another rule fixes,** such as `game:getService`, a misspelled service, or a class that is not a service (`"Player"`). Also a block that reuses one local name for two services, whose order decides which one later code sees. lute does not apply fixes that overlap.
- **`game.Players` and `workspace`,** which `service_via_dot` handles.

Hoisting an unconditional top-level call only reorders it among the other top-level statements. It runs once, at load, either way, so nothing that did not fail before can fail now, for any service, and no list of services is needed.

## Autofix

`lute lint --auto-fix` fixes all three reports in one pass. Each fix is a few edits that lute applies together.

- A sorted block is rewritten in place. A comment above a line moves with it, except the file header (a `--!` line, or everything up to the last blank line before the first line of the block), which stays where it is.
- A late declaration is deleted where it is and added to the block at the top. That is the first block of services, or a new block inserted above the first statement of the file when there is none.
- An inline use becomes the local's name (`game:GetService("Players")` to `Players`), and the local is added to the top when the file has none for that service. The block's own report carries the edit that writes the block.
