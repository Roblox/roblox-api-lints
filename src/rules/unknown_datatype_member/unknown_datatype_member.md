# unknown_datatype_member

This lint rule checks that a static accessed on an engine datatype or a library exists, such as `Vector3.new`, `CFrame.identity`, `task.wait` or `math.pi`.

| Severity | Default |
|---|---|
| error | on |

Turn it off with `ruleconfigs = { unknown_datatype_member = { off = true } }`, or set its severity with `severity`. See [Turning rules on](../../../docs/index.md#turning-rules-on).

## Why this is discouraged

A static that does not exist is `nil` at runtime, so reading it gives `nil` and calling it errors. Most of these are typos or a wrong case.

## Example violations

`unknown_datatype_member` will report the following:

```luau
local a = Vector3.nwe(1, 2, 3)
local b = CFrame.Identity
task.wiat(1)
```

The data comes from the hand-written reference docs, so a report can also mean the docs are incomplete. Use the `allow` option to accept a name the docs miss.

## Autofix

A close name is a hint in the message ("Did you mean"), not a fix: an unknown name may be real but missing from the API snapshot. The fix is only for a difference in case, such as `CFrame.Identity` to `CFrame.identity`.

## Options

| Option | Meaning |
|---|---|
| `allow` | A list of `"library.member"` names to accept, such as `{ "math.notreal" }`. |
