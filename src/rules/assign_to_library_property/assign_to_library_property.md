# assign_to_library_property

This lint rule checks for assignments to a property of a Luau library, such as `math.pi`.

| Severity | Default |
|---|---|
| error | on |

Turn it off with `ruleconfigs = { assign_to_library_property = { off = true } }`, or set its severity with `severity`. See [Turning rules on](../../../docs/index.md#turning-rules-on).

## Why this is discouraged

A library table is read-only, so assigning to one of its properties throws `attempt to modify a readonly table`.

## Example violations

`assign_to_library_property` will report the following:

```luau
math.pi = 3
vector.zero += vector.one

function utf8.charpattern()
end
```

Keep your own values and functions in your own locals or tables instead:

```luau
local ROUGH_PI = 3

local TextUtil = {}
function TextUtil.charpattern(): string
	return "[%z\x01-\x7F\xC2-\xFD][\x80-\xBF]*"
end
```

## Not reported

- A library function such as `math.abs`. Assigning to it throws the same way, but the rule only knows the properties the docs list under each library.
- A bracket write (`math["pi"] = 3`).
- A local that has the library's name, since it is a different table.
