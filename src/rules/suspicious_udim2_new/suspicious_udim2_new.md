# suspicious_udim2_new

This lint rule checks for `UDim2.new` called with one, two or three arguments.

| Severity | Default |
|---|---|
| warning | on |

Turn it off with `ruleconfigs = { suspicious_udim2_new = { off = true } }`, or set its severity with `severity`. See [Turning rules on](../../../docs/index.md#turning-rules-on).

## Why this is discouraged

`UDim2.new` has two forms: four numbers (`xScale, xOffset, yScale, yOffset`) or two `UDim` values. A call with one, two or three arguments is neither, and usually means `UDim2.fromScale` or `UDim2.fromOffset` was meant.

The rule is a warning because what the engine does with the other argument counts has not been verified for it. The message only states the two documented forms.

## Example violations

`suspicious_udim2_new` will report the following:

```luau
local a = UDim2.new(1, 1)
local b = UDim2.new(1, 0, 1)
```

Use the form you meant instead:

```luau
local a = UDim2.fromScale(1, 1)
local b = UDim2.fromOffset(100, 50)
local c = UDim2.new(1, 0, 1, 0)
```

## Not reported

- The two-`UDim` form (`UDim2.new(UDim.new(1, 0), UDim.new(0, 8))`).
- Two arguments with no number literal (`UDim2.new(a, b)`), since they may be `UDim` values.
- A call whose last argument is a call or `...`, since it may supply the rest.
- The four-number form and the empty call.

There is no fix. Whether scale or offset was meant is a guess.
