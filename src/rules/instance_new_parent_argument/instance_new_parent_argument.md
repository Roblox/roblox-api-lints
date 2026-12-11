# instance_new_parent_argument

This lint rule checks for `Instance.new` called with a parent as its second argument.

| Severity | Default |
|---|---|
| info | on |

Turn it off with `ruleconfigs = { instance_new_parent_argument = { off = true } }`, or set its severity with `severity`. See [Turning rules on](../../../docs/index.md#turning-rules-on).

## Why this is discouraged

`Instance.new("Part", parent)` parents the instance before the property writes that follow the call, so each of those writes replicates on its own. The docs say to create the instance, set its properties, and assign `Parent` last. The call works, which is why this is `info`.

## Example violations

`instance_new_parent_argument` will report the following:

```luau
local part = Instance.new("Part", workspace)
part.Anchored = true
```

You should instead do:

```luau
local part = Instance.new("Part")
part.Anchored = true
part.Parent = workspace
```

## Not reported

- A call with one argument, and a literal `nil` parent.
- A second argument of `...` or `unpack`, which may be the parent. A later `...` does not hide a parent already written.
- A call inside a type-level `typeof(...)`, which never runs.

There is no fix. Moving the parent out of the call changes when the instance enters the game.
