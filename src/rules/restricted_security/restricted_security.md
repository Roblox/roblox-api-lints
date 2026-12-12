# restricted_security

This lint rule checks for a member that the script's security context cannot access.

| Severity | Default |
|---|---|
| error | on |

Turn it off with `ruleconfigs = { restricted_security = { off = true } }`, or set its severity with `severity`. See [Turning rules on](../../../docs/index.md#turning-rules-on).

## Why this is discouraged

A member that needs `PluginSecurity` or `RobloxScriptSecurity` throws when it is used from a context without that permission.

## Example violations

`restricted_security` will report the following in a game script:

```luau
game:GetService("Selection"):Get()
```

Use the member only where the engine allows it. If the file is a plugin, set the rule's `context` option to `"plugin"` instead (see [Options](#options)), and the same call is not reported.

## Not reported

A member that is the guarded part of a `pcall` or `xpcall`. The author expects it to fail where the permission is missing, as when probing for a feature or an internal-only component.

- `pcall(function() ... end)` guards the calls in that function, but not the calls in a function nested in it.
- `pcall(obj.Method, obj, ...)` guards a method only. A property is read before `pcall` starts.

## Options

| Option | Meaning |
|---|---|
| `context` | `"game"` (default), `"plugin"` or `"commandbar"`. |
| `allowed` | An explicit list of security levels. It overrides `context`. |
