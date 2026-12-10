# no_color3_literal

This lint rule checks for `Color3` constructor calls in code instead of referencing a design token or stylesheet attribute.

| Severity | Default |
|---|---|
| info | off |

## Why this is discouraged

Hardcoding `Color3.new`, `Color3.fromRGB`, `Color3.fromHSV`, or `Color3.fromHex` across gameplay and UI scripts bypasses a project's design system and breaks theming. Centralizing color definitions in a token module or `StyleSheet` attributes ensures every color is intentional and themeable.

Use lute's `ignores` option on this rule to allow color constructors inside your token or theme definition files:

```luau
ruleconfigs = {
	no_color3_literal = { ignores = { "**/tokens.luau", "**/theme/**" } },
}
```

## Example violations

`no_color3_literal` will report the following:

```luau
label.TextColor3 = Color3.fromRGB(240, 240, 240)
frame.BackgroundColor3 = Color3.fromHex("#1e1e2e")
```

You should instead reference a token from your design system or `StyleSheet`:

```luau
label.TextColor3 = Tokens.Color.TextPrimary
frame.BackgroundColor3 = styleSheet:GetAttribute("SurfaceBackground")
```

## Not reported

- Calling methods on an existing `Color3` value (`tokenColor:Lerp(other, 0.5)`).
- Calls on a shadowed local named `Color3`.
