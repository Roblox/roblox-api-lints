# prefer_enum_item

This lint rule checks for an enum item written as a string where the engine takes the enum.

| Severity | Default |
|---|---|
| info | on |

## Why this is discouraged

The engine takes an item name as a string where it expects the enum (`part.Material = "Plastic"`, `humanoid:ChangeState("Jumping")`), but the docs, the dumps and the style guide use the item itself, such as `Enum.Material.Plastic`. The string works, which is why this is `info`. Raise or silence it per project with `severity` or `off` in the rule's config.

The enum types come from the Full API dump. A docs-only config has no type data, so the rule reports nothing.

## Example violations

`prefer_enum_item` will report the following:

```luau
local part = Instance.new("Part")
local humanoid = Instance.new("Humanoid")
part.Material = "Plastic"
humanoid:ChangeState("Jumping")
```

You should instead do:

```luau
part.Material = Enum.Material.Plastic
humanoid:ChangeState(Enum.HumanoidStateType.Jumping)
```

## Not reported

- A receiver whose class the rule cannot work out, such as an untyped parameter. See [Which code the rules can check](../../../docs/index.md#which-code-the-rules-can-check).
- A string that is not an item of the enum. `property_type_mismatch` reports it when assigned, and as an argument the engine accepts it without complaint.
- A number (`part.Material = 256`); the rule only checks string literals.
- A deprecated item, because the replacement would be as deprecated as the string.

## Autofix

The fix writes the enum item. A string argument written without parentheses (`humanoid:ChangeState"Jumping"`) gets the item in parentheses, because `f Enum.X.Y` is not valid Luau.
