# gui_color_contrast

This lint rule checks the WCAG 2.1 contrast ratio when both `TextColor3` and `BackgroundColor3` are statically set to known `Color3` values.

| Severity | Default |
|---|---|
| warning | off |

## Why this is discouraged

Low contrast between text and its background makes UI difficult or impossible to read, especially on mobile screens, bright environments, or for players with low vision. Checking the WCAG 2.1 relative-luminance contrast ratio catches unreadable color pairs at lint time before they ship.

## Example violations

`gui_color_contrast` will report the following:

```luau
local label = Instance.new("TextLabel")
label.TextColor3 = Color3.fromRGB(180, 180, 180)
label.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
```

It also checks table literals such as `StyleRule:SetProperties` calls and UI props tables:

```luau
rule:SetProperties({
	TextColor3 = Color3.fromHex("#aaaaaa"),
	BackgroundColor3 = Color3.fromHex("#ffffff"),
})
```

You should instead choose a text/background pair that meets the minimum contrast ratio (4.5:1 for WCAG AA normal text):

```luau
local label = Instance.new("TextLabel")
label.TextColor3 = Color3.fromRGB(20, 20, 20)
label.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
```

## Not reported

- Pairs where either color is not a statically known `Color3` constructor (`Color3.new`, `Color3.fromRGB`, `Color3.fromHSV`, `Color3.fromHex`) or a never-reassigned local initialized to one.
- Pairs where `BackgroundTransparency = 1` or `TextTransparency = 1` is set in the same block or table, since the background or text is fully transparent.
- Out-of-range `Color3.new` values (handled by `color3_new_out_of_range`).
## Options

| Option | Meaning |
|---|---|
| `minRatio` | Minimum WCAG 2.1 contrast ratio required (default `4.5` for Level AA normal text; use `3.0` for AA large text or `7.0` for Level AAA). |

To turn the rule on, add `optional_rules/gui_color_contrast` to `rulepaths`.
