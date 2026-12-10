# prefer_stylesheet_styling

This lint rule checks for direct assignments to visual styling properties on `GuiObject` instances.

| Severity | Default |
|---|---|
| info | off |

## Why this is discouraged

Setting colors, fonts, borders, and transparencies directly on `GuiObject` instances scatters visual styling across scripts, making theming, dark/light modes, and design-system updates hard to maintain. Defining those properties in a `StyleSheet` and `StyleRule` and applying them via `AddTag` or a `StyleLink` keeps presentation declarative and centralized.

## Example violations

`prefer_stylesheet_styling` will report the following:

```luau
local label = Instance.new("TextLabel")
label.TextColor3 = Color3.fromRGB(255, 255, 255)
label.FontFace = Font.fromEnum(Enum.Font.GothamBold)
```

You should instead style the instance with a `StyleSheet` and `CollectionService` tags:

```luau
local label = Instance.new("TextLabel")
label:AddTag("HeadingText")
```

## Not reported

- Reading styling properties (`local color = label.TextColor3`).
- Setting non-styling properties on `GuiObject` instances (`label.Text`, `label.Visible`, `label.Name`).
- Setting properties on non-`GuiObject` instances (`part.Color`, `styleRule:SetProperty("TextColor3", ...)`).
- Receivers whose class cannot be resolved statically.
## Options

| Option | Meaning |
|---|---|
| `properties` | A list of property names to report instead of the default visual styling set (`TextColor3`, `BackgroundColor3`, `BorderColor3`, `BorderSizePixel`, `BackgroundTransparency`, `Font`, `FontFace`, `ImageColor3`, `PlaceholderColor3`, `ScrollBarImageColor3`, `TextSize`, `TextStrokeColor3`, `TextStrokeTransparency`, `TextTransparency`). |

To turn the rule on, add `optional_rules/prefer_stylesheet_styling` to `rulepaths`.
