# assign_to_datatype

This lint rule checks for assignments to a constant or function of an engine datatype, such as `Vector3.zero`.

| Severity | Default |
|---|---|
| error | on |

Turn it off with `ruleconfigs = { assign_to_datatype = { off = true } }`, or set its severity with `severity`. See [Turning rules on](../../../docs/index.md#turning-rules-on).

## Why this is discouraged

A datatype table is read-only, so assigning to one of its statics throws `attempt to modify a readonly table`.

## Example violations

`assign_to_datatype` will report the following:

```luau
Vector3.zero = Vector3.one
Vector3.one += Vector3.one
Vector3["zero"] = Vector3.one

function Vector3.new()
end
```

Keep your own values and functions in your own locals or tables instead:

```luau
local spawnOffset = Vector3.one

local VectorUtil = {}
function VectorUtil.up(height: number): Vector3
	return Vector3.new(0, height, 0)
end
```

## Not reported

- A name the docs do not list (`Vector3.foo = 1`), which `unknown_datatype_member` reports.
- An instance property such as `Vector3.X`, which `unknown_datatype_member` reports.
- A bracket write whose key is not a string literal.
- A local that has the datatype's name, since it is a different table.
