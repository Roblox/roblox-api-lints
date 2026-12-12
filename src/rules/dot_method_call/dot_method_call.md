# dot_method_call

This lint rule checks for an engine method called with `.` instead of `:`.

| Severity | Default |
|---|---|
| error | on |

## Why this is discouraged

A method called with `.` does not receive the instance, so the engine throws `Expected ':' not '.' calling member function X`.

## Example violations

`dot_method_call` will report the following:

```luau
local part = Instance.new("Part")
part.Destroy() -- error
part.FindFirstChild("x") -- error
workspace.Raycast(Vector3.zero, Vector3.zero) -- error
```

You should instead do:

```luau
local part = Instance.new("Part")
part:Destroy()
part:FindFirstChild("x")
workspace:Raycast(Vector3.zero, Vector3.zero)
```

## Not reported

- A call that passes the receiver as `self` (`part.FindFirstChild(part, "x")`).
- A call whose first argument could be an instance (`a.Method(b)`, `Instance.new("Part")`).

## Autofix

The fix changes `.` to `:`. A receiver known only as a lower bound is also checked against its subclasses' methods.
