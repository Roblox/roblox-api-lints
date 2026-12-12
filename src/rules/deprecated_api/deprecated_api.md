# deprecated_api

This lint rule checks for deprecated classes, members, enum items, and global or library functions such as `wait`, `spawn` and `delay`.

| Severity | Default |
|---|---|
| warning | on |

Turn it off with `ruleconfigs = { deprecated_api = { off = true } }`, or set its severity with `severity`. See [Turning rules on](../../../docs/index.md#turning-rules-on).

## Why this is discouraged

The engine marks these as deprecated and may remove them. The message is the reference docs' own deprecation message, which usually names the replacement.

## Example violations

`deprecated_api` will report the following:

```luau
wait(1)
local part = Instance.new("Part")
part.archivable = false
```

## Autofix

A member whose dump entry names a preferred descriptor gets a fix only when the replacement is a drop-in: the same kind, arguments, types and yielding, on the same class, or the engine's own lowercase alias of the member (`brickColor` to `BrickColor`).

Lowercase names the engine merely tolerates (`renderStepped`) are not deprecated in the data. `prefer_canonical_case` reports those.
