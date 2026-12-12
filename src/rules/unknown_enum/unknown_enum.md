# unknown_enum

This lint rule checks that `Enum.Foo` names an enum and that `Enum.Foo.Bar` names one of its items.

| Severity | Default |
|---|---|
| error | on |

Turn it off with `ruleconfigs = { unknown_enum = { off = true } }`, or set its severity with `severity`. See [Turning rules on](../../../docs/index.md#turning-rules-on).

## Why this is discouraged

An enum or enum item that does not exist is `nil` at runtime or an error, so the code does not do what was written. Most of these are typos.

## Example violations

`unknown_enum` will report the following:

```luau
local a = Enum.Matrial.Plastic
local b = Enum.Material.Plastik
local c = Enum.Material:GetItems()
```

## Autofix

A close name is a hint in the message ("Did you mean"), not a fix: an unknown name may be real but missing from the API snapshot. The fix is only for a difference in case, such as `Enum.material` to `Enum.Material`.
