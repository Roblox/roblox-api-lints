# unsafe_in_parallel

This lint rule checks for a member used in a parallel phase that its thread safety does not allow.

| Severity | Default |
|---|---|
| error | on |

## Why this is discouraged

After `task.desynchronize()`, and in a `ConnectParallel` or `BindToMessageParallel` callback, the engine throws `... is not safe to access in parallel` for a member its `ThreadSafety` does not allow. This was verified in Studio against the Full API dump's tags.

| Member kind | In a parallel phase | Example |
|---|---|---|
| Unsafe method | throws when called | `part:ApplyImpulse(v)`, `part:GetTouchingParts()` |
| Unsafe property | throws when read or written | `frame.AbsolutePosition` |
| ReadSafe property | throws when written | `part.Anchored = true` |
| Safe | always allowed | `part:GetChildren()`, `part:FindFirstChild("x")` |

The thread safety data needs a Full API dump. A docs-only config has none, so the rule reports nothing.

## Example violations

`unsafe_in_parallel` will report the following:

```luau
local RunService = game:GetService("RunService")
local part = Instance.new("Part")
local frame = Instance.new("Frame")

RunService.Heartbeat:ConnectParallel(function()
	part:ApplyImpulse(Vector3.one)
	local position = frame.AbsolutePosition
	part.Anchored = true
end)

task.desynchronize()
part:ApplyImpulse(Vector3.one)
```

Do the parallel-safe work first, then call `task.synchronize()` before the unsafe members, instead:

```luau
local RunService = game:GetService("RunService")
local part = Instance.new("Part")

RunService.Heartbeat:ConnectParallel(function()
	local children = part:GetChildren()
	task.synchronize()
	part:ApplyImpulse(Vector3.one)
	part.Anchored = true
end)
```

## Not reported

The parallel phase is found by reading the code, not by running it. It is the callback body of a Parallel connection, and the statements after `task.desynchronize()` up to a `task.synchronize()` in the same block.

- A receiver whose class the rule cannot work out, such as an untyped parameter. See [Which code the rules can check](../../../docs/index.md#which-code-the-rules-can-check).
- A nested function, because it runs later in an unknown phase.
- A statement that itself contains a synchronize or desynchronize call, because the phase changes inside it.
