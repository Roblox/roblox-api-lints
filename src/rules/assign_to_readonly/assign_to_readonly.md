# assign_to_readonly

This lint rule checks for assignments to an engine property that the API dump marks `ReadOnly`.

| Severity | Default |
|---|---|
| error | on |

## Why this is discouraged

The engine rejects a write to a read-only property, so the assignment throws at runtime.

## Example violations

`assign_to_readonly` will report the following:

```luau
local part = Instance.new("Part")
part.ClassName = "Foo"
```

A read-only property is set by the engine. To get a different value, change what it comes from instead. For `ClassName`, create the class you want:

```luau
local wedge = Instance.new("WedgePart")
```

Writes to properties that are not read-only are fine:

```luau
workspace.CurrentCamera = nil
part.Position += Vector3.one
```

## Not reported

- A receiver whose class the rule cannot work out, such as an untyped parameter. See [Which code the rules can check](../../../docs/index.md#which-code-the-rules-can-check).
