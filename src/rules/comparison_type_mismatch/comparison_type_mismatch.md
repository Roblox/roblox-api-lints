# comparison_type_mismatch

This lint rule checks for a property compared with a literal of another type.

| Severity | Default |
|---|---|
| error | on |

## Why this is discouraged

Values of different types are never equal, so `==` is always false and `~=` is always true. The code compiles and runs, and the branch it guards never changes. Each result was verified in the engine, where `part.Material` is `Enum.Material.Plastic`.

The property's type comes from the Full API dump. A docs-only config has no type data, so the rule reports nothing.

## Example violations

`comparison_type_mismatch` will report the following:

```luau
local part = Instance.new("Part")
local a = part.Material == "Plastic"  -- an EnumItem never equals a string or a number
local b = part.Name == 5
local c = part.Anchored == "true"
local d = part.Size == 5
```

You should instead do:

```luau
local a = part.Material == Enum.Material.Plastic
local b = part.Material.Name == "Plastic"
```

## Not reported

- A receiver whose class the rule cannot work out, such as an untyped parameter. See [Which code the rules can check](../../../docs/index.md#which-code-the-rules-can-check).
- A comparison with `nil`, which is valid for an Instance property and for a value that may be unset.
- A comparison where neither side is a plain literal against a property read.

## Autofix

A string that names an item of the property's enum is fixed to the item: `part.Material == "Plastic"` becomes `part.Material == Enum.Material.Plastic`.
