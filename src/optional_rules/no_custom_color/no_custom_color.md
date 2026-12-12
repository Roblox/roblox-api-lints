# no_custom_color

This lint rule checks for `Color3` constructor calls (`Color3.new`, `Color3.fromRGB`, `Color3.fromHSV`, `Color3.fromHex`) in feature code instead of taking colors from a shared palette.

| Severity | Default |
|---|---|
| warning | off |

## Why this is discouraged

Feature code should take its colors from a shared palette so they follow the theme and can be changed in one place. Exempt the palette file itself with lute's per-rule `ignores`, for example `ruleconfigs = { no_custom_color = { ignores = { "**/Palette.luau" } } }`.

To turn the rule on, add `optional_rules/no_custom_color` to `rulepaths`.

## Example violations

`no_custom_color` will report the following:

```luau
local a = Color3.new(1, 0, 0) -- warning
local b = Color3.fromRGB(255, 0, 0) -- warning
local c = Color3.fromHSV(0.5, 1, 1) -- warning
local d = Color3.fromHex("#282828") -- warning
```

Use a color from a shared palette or `StyleSheet` attribute instead:

```luau
local a = theme.Primary
local b = styleSheet:GetAttribute("PrimaryColor")
```

## Not reported

- A local or parameter named `Color3`, or `theme.Color3.new(...)`.
- A reference that is not called (`local make = Color3.fromRGB`).
- Type-level `typeof(Color3.fromRGB(1, 2, 3))` expressions, which are never evaluated.
