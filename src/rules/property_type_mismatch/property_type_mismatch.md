# property_type_mismatch

This lint rule checks for a literal of the wrong type assigned to an engine property.

| Severity | Default |
|---|---|
| error, warning | on |

Turn it off with `ruleconfigs = { property_type_mismatch = { off = true } }`, or set its severity with `severity`. See [Turning rules on](../../../docs/index.md#turning-rules-on).

## Why this is discouraged

The engine rejects a value it cannot convert, so the write throws, such as `Unable to assign property Size. Vector3 expected, got number`. For a few it warns and stores a default instead, which is a warning here. The engine converts a lot (`part.Anchored = "yes"`), so only what throws or loses the value is reported.

The value types come from the Full API dump. A docs-only config has no type data, so the rule reports nothing.

## Example violations

`property_type_mismatch` will report the following:

```luau
part.Size = 5               -- error
part.Name = true            -- error
part.Parent = "x"           -- error
part.Material = "Plastc"    -- error: not an item of Enum.Material
part.Transparency = true    -- warning: the engine stores 0
```

An item name as a string is accepted (`part.Material = "Plastic"`). `prefer_enum_item` reports it as a style hint.

## Not reported

- An assignment whose right side is not a literal.
- A compound assignment such as `+=`.
- A property reached through a receiver that does not resolve to an engine class.

`src/util/valuecheck.luau` lists what each type accepts.
