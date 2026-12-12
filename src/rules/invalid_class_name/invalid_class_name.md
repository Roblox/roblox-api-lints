# invalid_class_name

This lint rule checks that a class name passed as a string names a real class of the right kind.

| Severity | Default |
|---|---|
| error | on |

Turn it off with `ruleconfigs = { invalid_class_name = { off = true } }`, or set its severity with `severity`. See [Turning rules on](../../../docs/index.md#turning-rules-on).

## Why this is discouraged

A class name that does not exist, or that is the wrong kind of class for the call, throws at runtime.

| Call | The name must be |
|---|---|
| `Instance.new("X")` | a creatable class |
| `game:GetService("X")` | a service |
| `inst:IsA("X")`, `inst:FindFirstChildOfClass("X")` and similar | any class |

## Example violations

`invalid_class_name` will report the following:

```luau
local a = Instance.new("Prat")
local b = Instance.new("BasePart")
local c = game:GetService("Part")
local d = workspace:IsA("Modle")
```

## Not reported

A method form is checked only when the receiver resolves to an engine class, since user objects often define their own `IsA`.

## Autofix

A close name is a hint in the message ("Did you mean"), not a fix: an unknown name may be real but missing from the API snapshot (`ProcessService` is a real internal class). The fix is only for a difference in case, such as `Instance.new("part")` to `Instance.new("Part")`.
