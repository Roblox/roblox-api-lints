# unknown_member

This lint rule checks that a member accessed on an engine class exists.

| Severity | Default |
|---|---|
| error, warning | on |

## Why this is discouraged

Calling a method that does not exist, or writing a property that does not exist, throws. Most of these are typos.

The rule only checks a receiver that resolves to an engine class. A read of `inst.Foo` cannot be checked strictly, because `Foo` may be a child (`workspace.Baseplate`), so a read is only reported as a warning when the name is a near miss for a real member.

## Example violations

`unknown_member` will report the following:

```luau
local inst = Instance.new("Part")
inst:Destory()                          -- error: no such method
inst:Touched()                          -- error: an event is not a method
inst.Ancored = true                     -- error: Instances reject writes to unknown keys
inst:GetPropertyChangedSignal("Colr")   -- error: not a property
local g = workspace.Gravty              -- warning: a near miss of Gravity
```

## Not reported

- A receiver whose class the rule cannot work out, such as an untyped parameter. See [Which code the rules can check](../../../docs/index.md#which-code-the-rules-can-check).
- A read of a name that is not close to any member of the class, since it is probably a child lookup.

## Autofix

A close name is a hint in the message ("Did you mean"), not a fix: an unknown name may be real but missing from the API snapshot. The fix is only for a difference in case.
