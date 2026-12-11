# not_scriptable_member

This lint rule checks for use of a member that the API dump tags `NotScriptable`.

| Severity | Default |
|---|---|
| error | on |

Turn it off with `ruleconfigs = { not_scriptable_member = { off = true } }`, or set its severity with `severity`. See [Turning rules on](../../../docs/index.md#turning-rules-on).

## Why this is discouraged

A `NotScriptable` member exists in the engine, but scripts cannot reach it. Any use of it errors at runtime with `'X' is not a valid member`.

## Example violations

`not_scriptable_member` will report the following:

```luau
local accessory = Instance.new("Accessory")
local state = accessory.BackendAccoutrementState
```
