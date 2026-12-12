# yield_in_unyieldable

This lint rule checks for a call that yields, inside a function the engine runs where yielding is not allowed.

| Severity | Default |
|---|---|
| error, warning | on |

## Why this is discouraged

The thread throws `thread is not yieldable` or `attempt to yield across metamethod/C-call boundary`. This was verified in the engine. Yielding is rejected in:

| Function | Example |
|---|---|
| a `table.sort` comparator | `table.sort(t, function(a, b) task.wait() end)` |
| a `string.gsub` replacement function | `s:gsub("x", function() part:WaitForChild("y") end)` |
| a metamethod, except `__call` | `setmetatable(t, { __index = function() task.wait() end })` |
| a generic-for iterator function | `for x in function() task.wait() end do end` |

How a yield is reported depends on how sure the rule is:

- **error:** `wait`, `task.wait`, `coroutine.yield` and `event:Wait()` always yield.
- **warning:** a method the Full API dump tags `Yields` can yield. `WaitForChild` returns at once for a child that exists, so it only throws when the child is missing. This needs a Full API dump.

## Example violations

`yield_in_unyieldable` will report the following:

```luau
table.sort(items, function(a, b)
	task.wait()
	return a < b
end)

function Class.__tostring(self)
	task.wait()
end
```

Yield before or after the call instead, outside the function the engine runs:

```luau
task.wait()
table.sort(items, function(a, b)
	return a < b
end)
```

## Not reported

- A yielding method on a value whose class the rule cannot work out, such as an untyped parameter. `wait`, `task.wait` and `coroutine.yield` are found anyway. See [Which code the rules can check](../../../docs/index.md#which-code-the-rules-can-check).
- An event handler, a `pcall` body, a coroutine, `task.spawn` and a `BindableFunction` callback, which may yield.
- A call that is not written directly in the function. A helper it calls may yield too, and a nested function runs in its own context, so neither is followed.
