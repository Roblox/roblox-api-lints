# deprecated_api

This lint rule checks for deprecated classes, members, enum items, and global or library functions such as `wait`, `spawn` and `delay`.

| Severity | Default |
|---|---|
| warning | on |

## Why this is discouraged

The engine marks these as deprecated and may remove them. The message includes the first sentence of the reference docs' deprecation message, which usually names the replacement. When that sentence already says the API is deprecated, or names what to use instead, the message says it once.

## Example violations

`deprecated_api` will report the following:

```luau
wait(1)
local part = Instance.new("Part")
part.archivable = false
```

## Not reported

- A deprecated member on a value whose class the rule cannot work out, such as an untyped parameter. Deprecated globals such as `wait` are reported anyway. See [Which code the rules can check](../../../docs/index.md#which-code-the-rules-can-check).

## Autofix

A member whose dump entry names a preferred descriptor gets a fix only when the replacement is a drop-in: the same kind, arguments, types and yielding, on the same class, or the engine's own lowercase alias of the member (`brickColor` to `BrickColor`).

Lowercase names the engine merely tolerates (`renderStepped`) are not deprecated in the data. `prefer_canonical_case` reports those.
