# prefer_udim2_from_scale_or_offset

This lint rule checks for `UDim2.new` where the scale pair or the offset pair is the literal `0`.

| Severity | Default |
|---|---|
| info | on |

Turn it off with `ruleconfigs = { prefer_udim2_from_scale_or_offset = { off = true } }`, or set its severity with `severity`. See [Turning rules on](../index.md#turning-rules-on).

## Why this is discouraged

`UDim2.new(xScale, xOffset, yScale, yOffset)` with a zero pair says in four numbers what `UDim2.fromScale` or `UDim2.fromOffset` says in two. This is style, not a bug, so it is `info`. Raise it with `ruleconfigs = { prefer_udim2_from_scale_or_offset = { severity = "warning" } }`, or silence it with `{ off = true }`.

## Example violations

`prefer_udim2_from_scale_or_offset` will report the following:

```luau
local a = UDim2.new(1, 0, 1, 0)
local b = UDim2.new(0, 8, 0, 8)
```

You should instead do:

```luau
local a = UDim2.fromScale(1, 1)
local b = UDim2.fromOffset(8, 8)
```

## Not reported

- A call where both parts are used (`UDim2.new(0.5, 4, 0.5, 4)`).
- A call with all four zero (`UDim2.new(0, 0, 0, 0)`), since either form fits and neither reads better.
- A zero that is not the literal `0`. `UDim2.new(1, offset, 1, 0)` is not simplified, because `offset` may not be zero.

## Autofix

The fix rewrites the call from the text of the two arguments it keeps, and a kept argument that spans lines is copied as written. It is left out when the call holds a comment anywhere, which the rewrite would delete. The message is still reported.
