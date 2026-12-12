# unknown_enum

This lint rule checks that `Enum.Foo` names an enum and that `Enum.Foo.Bar` names one of its items.

| Severity | Default |
|---|---|
| error | on |

## Why this is discouraged

An enum or enum item that does not exist is `nil` at runtime or an error, so the code does not do what was written. Most of these are typos.

## Example violations

`unknown_enum` will report the following:

```luau
local a = Enum.Matrial.Plastic -- error
local b = Enum.Material.Plastik -- error
local c = Enum.Material:GetItems() -- error
```

## Autofix

A close name is a hint in the message ("Did you mean"), not a fix: an unknown name may be real but missing from the API snapshot. The fix is only for a difference in case, such as `Enum.material` to `Enum.Material`.
