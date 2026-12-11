# enum_from_argument

This lint rule checks the argument of `Enum.X:FromName` and `Enum.X:FromValue`.

| Severity | Default |
|---|---|
| error, warning | on |

Turn it off with `ruleconfigs = { enum_from_argument = { off = true } }`, or set its severity with `severity`. See [Turning rules on](../../../docs/index.md#turning-rules-on).

## Why this is discouraged

`FromName` takes a string and `FromValue` takes a number, on any enum. A value of the other type throws `string expected, got number`, and so does a missing argument or a literal `nil`. A number is not converted to a string, and a numeric string is not converted to a number.

A string or number that is not an item of the enum returns `nil` instead of throwing, so that is a warning.

## Example violations

`enum_from_argument` will report the following:

```luau
local a = Enum.Material:FromName(5)         -- error
local b = Enum.Material:FromValue("Plastic") -- error
local c = Enum.Material:FromName()          -- error
local d = Enum.Material:FromName("Plastc")  -- warning: not an item
```

## Not reported

- An extra argument, which the engine ignores.
- A trailing `...` or `unpack`, which may be the argument.
- A call written with `.` instead of `:`.
- A call inside a type-level `typeof(...)`, which never runs.
- A number for an enum where any item has no value in the data.

## Autofix

A close item name is a hint in the message, not a fix. The fix is only for a difference in case, such as `"plastic"` to `"Plastic"`. A wrong type or a missing argument has no fix.
