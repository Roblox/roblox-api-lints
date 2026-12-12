# literal_argument_type

This lint rule checks for a literal passed to a method parameter that cannot take it.

| Severity | Default |
|---|---|
| error, warning | on |

Turn it off with `ruleconfigs = { literal_argument_type = { off = true } }`, or set its severity with `severity`. See [Turning rules on](../../../docs/index.md#turning-rules-on).

## Why this is discouraged

The engine casts some literals to the parameter's type and rejects the rest. A rejected literal throws, such as `Unable to cast string to bool`. For a few it only warns and passes the value on, which is a warning here.

The parameter types come from the Full API dump. A docs-only config has no type data, so the rule reports nothing.

## Example violations

`literal_argument_type` will report the following:

```luau
part:FindFirstChild("a", "x")  -- error: Unable to cast string to bool
part:IsDescendantOf("x")       -- error: Unable to cast value to Object
workspace:Raycast(1, v)        -- error: Unable to cast double to Vector3
part:FindFirstChild({})        -- warning: the engine warns and passes it on
```

Pass a value of the parameter's type instead:

```luau
local part = Instance.new("Part")
part:FindFirstChild("a", true)
part:IsDescendantOf(workspace)
workspace:Raycast(Vector3.zero, Vector3.yAxis)
```

A number for a string parameter is fine, since the engine converts it:

```luau
part:FindFirstChild(5)
```

## Not reported

- A call written with `.`.
- A receiver that does not resolve to an engine class.
- An argument that is not a literal, since the type of a variable is not known.

`src/util/valuecheck.luau` lists what each type accepts.
