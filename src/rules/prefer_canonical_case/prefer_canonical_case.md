# prefer_canonical_case

This lint rule checks for a member written with a lowercase first letter.

| Severity | Default |
|---|---|
| info, error | on |

## Why this is discouraged

The engine accepts a lowercase first letter when a member is read, called or connected (`part.anchored`, `part:getAttribute`, `renderStepped:Connect`), but the docs, the dumps and the style guide use the capitalized name. That code works, so it is `info`. Raise or silence it per project with `severity` or `off` in the rule's config.

Assigning to a property is different. `part.anchored = true` and `part.size += v` throw `is not a valid member`, so those are errors.

## Example violations

`prefer_canonical_case` will report the following:

```luau
local part = Instance.new("Part")
local a = part.anchored       -- info
local b = game:getService("Players") -- info
part.anchored = true          -- error
```

## Not reported

- A receiver whose class the rule cannot work out, such as an untyped parameter. See [Which code the rules can check](../../../docs/index.md#which-code-the-rules-can-check).
- A name inside `require(...)`. `require(script.capabilities)` names a sibling ModuleScript, not the `Capabilities` member, and the fix would point at a module that does not exist.
- A name the dump itself lists as a deprecated alias, such as `archivable`, `game:getService` and `part:getChildren`. `deprecated_api` reports these, so nothing is reported twice.
- A lowercase name whose capitalized form is deprecated (`workspace:findPartOnRay`). The fix would point at a deprecated member, and `deprecated_api` already reports it.

## Autofix

The fix writes the name the docs use (`part.anchored` to `part.Anchored`).
