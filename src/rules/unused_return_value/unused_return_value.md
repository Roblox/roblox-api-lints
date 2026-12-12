# unused_return_value

This lint rule checks for a statement that calls a function which only builds and returns a value, and throws the value away.

| Severity | Default |
|---|---|
| warning | on |

Turn it off with `ruleconfigs = { unused_return_value = { off = true } }`, or set its severity with `severity`. See [Turning rules on](../../../docs/index.md#turning-rules-on).

## Why this is discouraged

The call has no effect on its own, which nearly always means a missing assignment or `return`. It is a warning because an argument of the call can itself be a call that runs.

Which functions count comes from the API data, not a list of names. A constructor counts, and so does a function whose documented return is a value (`Color3.toHSV`). A function documented as returning `()` does not (`SharedTable.clear`).

## Example violations

`unused_return_value` will report the following:

```luau
Vector3.new(1, 2, 3)
CFrame.lookAt(a, b)
Instance.new("Part")
```

These are fine:

```luau
local part = Instance.new("Part")
local _ = Vector3.new()
Instance.new("Part", parent)
return Vector3.new()
```

## Not reported

- A datatype that is not the engine's global, such as a local named `Vector3`.
- A name the data does not list, which `unknown_datatype_member` reports.
- `game:GetService("X")`, which is not a datatype static. A bare call is sometimes how a script makes sure a service has loaded.
- `Instance.new` with a second argument, a trailing `...` or a trailing call, since that may supply the parent, and the parent is the effect. It is reported only when its one argument is the class name.
- `SharedTable.increment`, which adds to the table and also returns the old number. Dropping that number is normal, and the docs have no field that says the update is the effect.

There is no fix. The missing assignment or `return` is the author's to write.
