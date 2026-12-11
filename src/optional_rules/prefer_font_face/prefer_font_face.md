# prefer_font_face

This lint rule checks for assignments to the legacy `Font` property on `GuiObject` instances in favor of `FontFace`.

| Severity | Default |
|---|---|
| info | off |

## Why this is discouraged

The `Font` property (`Enum.Font`) only selects from a fixed enum list and cannot specify font weights, italic styles, or custom uploaded font families. `FontFace` (`Font.fromEnum` / `Font.fromId` / `Font.new`) supersedes `Font` and supports the full typography system.

## Example violations

`prefer_font_face` will report the following:

```luau
local label = Instance.new("TextLabel")
label.Font = Enum.Font.GothamBold
```

You should instead assign `FontFace`:

```luau
local label = Instance.new("TextLabel")
label.FontFace = Font.fromEnum(Enum.Font.GothamBold)
```

## Not reported

- Reading `label.Font`.
- Assigning `Font` on a class that does not declare `FontFace` or on an unresolved receiver.
