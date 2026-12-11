# not_scriptable_member

This lint rule checks for use of a member that the API dump tags `NotScriptable`.

| Severity | Default |
|---|---|
| error | on |

## Why this is discouraged

A `NotScriptable` member exists in the engine, but scripts cannot reach it. Any use of it errors at runtime with `'X' is not a valid member`.

## Example violations

`not_scriptable_member` will report the following:

```luau
local accessory = Instance.new("Accessory")
local state = accessory.BackendAccoutrementState
```

## Not reported

- A receiver whose class the rule cannot work out, such as an untyped parameter. See [Which code the rules can check](../../../docs/index.md#which-code-the-rules-can-check).
