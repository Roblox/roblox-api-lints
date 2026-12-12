# color3_new_out_of_range

This lint rule checks for `Color3.new` called with a number literal outside the range 0 to 1.

| Severity | Default |
|---|---|
| warning | on |

Turn it off with `ruleconfigs = { color3_new_out_of_range = { off = true } }`, or set its severity with `severity`. See [Turning rules on](../../../docs/index.md#turning-rules-on).

## Why this is discouraged

`Color3.new(r, g, b)` takes components from 0 to 1. A literal outside that range is almost always a 0 to 255 value meant for `Color3.fromRGB`. It does not raise an error, but it does not give the color that was written.

The rule is a warning because what the engine does with an out-of-range component has not been verified for it. The message only states the documented range.

## Example violations

`color3_new_out_of_range` will report the following:

```luau
local red = Color3.new(255, 0, 0)
```

You should instead do:

```luau
local red = Color3.fromRGB(255, 0, 0)
local also_red = Color3.new(1, 0, 0)
```

## Not reported

- A call with variables (`Color3.new(r, g, b)`), since only number literals are judged.
- An extra fourth argument. Only the first three are components.

## Autofix

The fix renames `new` to `fromRGB`. It is offered only when all three arguments are whole-number literals from 0 to 255 and at least one is above 25. A value above 1 can be deliberate (a brighter-than-white component), so a small overbright value, or one that does not fit 0 to 255, gets the message without a fix.
