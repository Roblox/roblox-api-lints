# connect_in_loop

This lint rule checks for an engine event connected on every iteration of a loop, with the connection thrown away.

| Severity | Default |
|---|---|
| warning, info | on |

## Why this is discouraged

Each pass adds one more handler to the same signal, and nothing can disconnect them. The handler runs once for every iteration that came before it, and all of them stay alive until the instance is destroyed.

The rule reports a case that is certain to repeat as a warning, and a case it cannot judge as `info`.

## Example violations

`connect_in_loop` will report the following:

```luau
while true do
	task.wait(1)
	workspace.ChildAdded:Connect(onChild) -- connected again every second
end

for i = 1, 3 do
	button.Activated:Connect(onClick) -- onClick now runs three times per click
end
```

A condition it cannot judge is reported as `info`. The connect is under a branch, and the condition changes but the branch sets nothing it reads:

```luau
for i = 1, 3 do
	if part.Anchored then
		part.Touched:Connect(f)
	end
end
```

## Known gaps

A connect is reported only when all of these hold.

- **The connection is discarded.** The call is a statement. `local c = ev:Connect(f)` and `table.insert(connections, ev:Connect(f))` are left alone. So is `conn = ev:Connect(f)` into a local that the loop or another function reads, since that may disconnect it. An assignment into a plain local that nothing reads in those places is a discard, because the next pass overwrites it and only the last connection can ever be disconnected.
- **The receiver is the same signal on every iteration.** It is a known event of a known class (`part.Touched`, `Players.PlayerAdded`), or a `GetPropertyChangedSignal("P")` or `GetAttributeChangedSignal("A")` call, read directly off a value the loop does not change: a local or global the loop does not declare and the file never assigns, a `GetService` or `FindService` call, or `game.<Service>`. A signal kept in such a local counts too (`local touched = part.Touched`). A property read or child lookup is not trusted, since it can name a new instance each pass (`player.Character.PrimaryPart.Touched` after a respawn). `for _, part in parts do part.Touched:Connect(f) end` and `Instance.new("Part").Touched:Connect(f)` connect a different signal each time, so neither is reported.
- **The handler is the same each pass.** A handler that uses a value that changes per iteration makes one distinct handler per iteration on purpose (`for _, a in actions do input.InputBegan:Connect(function() use(a) end) end`). The same goes for a handler the loop defines (`local function`, `function name()`) or keeps in a local it reassigns.
- **The connect is not run once.** A connect followed by `break` or `return` in its own block runs once. A `break` counts only for the loop it leaves, so an inner loop's `break` does not hide a connect an outer loop repeats. A loop that cannot run more than once (`repeat ... until true`, `while false`, `for i = 1, 1`) is not checked.
- **A guard does not run it once.** A connect in a branch that sets what its `if` condition reads runs once: `if not connected then connected = true ev:Connect(f) end`. So does `if i == 1` on a numeric `for` counter the body does not reassign, though only for that loop: an outer loop enters it every pass, so to the outer loop the block repeats when `1` is the inner loop's start. The flag must be the same path the block writes (`item.used = true` does not set `item.ready`), not a value the loop makes new or keys by one (`seen[p]` guards once per `p`), and not written only in a function the block defines. What follows an `if` whose only branch ends in `return`, `break` or `continue` is that `if`'s `else`: `if done then return end done = true ev:Connect(f)` runs once.

Also left alone:

- A function written inside the loop, since it may run later, or never.
- A `Connect` in an event handler that fires repeatedly. That is not a loop here.
- `Once`, which disconnects itself.

A call statement to a `local function` that is never reassigned is followed one call deep, as if its body were in the loop. Its parameters and locals count as new on each call, a `return` ends only the call, and a connection it stores is left alone, since the caller may read it.

Real leaks that cannot yet be told from a case that is fine (pinned in `tests/connect_in_loop.test.luau` under `connect_in_loop known gaps`, in rough order of value and of how safe they are to add):

1. A connect in an event handler that fires repeatedly (`Heartbeat`, `RenderStepped`, `Changed`, `InputChanged`, `PlayerAdded`) ([#37](https://github.com/Roblox/roblox-api-lints/issues/37)). The loop is the event, so this needs a list of events known to fire more than once, and the same same-receiver and one-shot-guard checks.
2. A property chain or child lookup that does not change (`workspace.CurrentCamera.Changed`, `player.PlayerGui.ChildAdded`) ([#38](https://github.com/Roblox/roblox-api-lints/issues/38)). This needs a per-property answer for whether it can be replaced, which the API dump does not have. Alternatively it could be trusted when the loop body never yields, since nothing else can replace it between passes.
3. A service named by a variable, or a receiver behind a function call or table index. This needs type information that lint rules do not have, so it is likely never.
