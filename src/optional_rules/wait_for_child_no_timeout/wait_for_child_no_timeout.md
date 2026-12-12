# wait_for_child_no_timeout

This lint rule checks for `Instance:WaitForChild` called with no timeout.

| Severity | Default |
|---|---|
| info | off |

Turn it on by adding `optional_rules/wait_for_child_no_timeout` to `rulepaths`. See [Turning rules on](../../../docs/index.md#turning-rules-on).

## Why this is discouraged

`WaitForChild(name)` waits forever when the child never appears. The engine only prints `Infinite yield possible on 'X:WaitForChild("name")'` after five seconds and keeps the thread suspended, so a misspelled name, a child that was removed, or one a server never replicates hangs the script silently.

This is a robustness hint, not a bug. Waiting forever is correct for a child that is guaranteed to arrive, such as a sibling module. Most code that waits does so on purpose, so the hint is noise unless a project wants to audit its waits. That is why the rule is optional.

## Example violations

`wait_for_child_no_timeout` will report the following:

```luau
local gui = player:WaitForChild("PlayerGui")
```

You should instead do:

```luau
local gui = player:WaitForChild("PlayerGui", 10)
```

## Not reported

- A call with a second argument. Any second argument counts as a timeout, even a variable or `nil`.
- `script:WaitForChild("Module")`, since a script's own children ship with it.

There is no fix. How long to wait, and what to do on a `nil` result, is the author's call.

## Options

The receiver does not have to be resolved. Most are not (an untyped parameter, `local x = helper()`), and no other object has a method of this name in practice.

| Option | Meaning |
|---|---|
| `resolvedOnly` | `true` to report only receivers known to be an Instance. |

To turn the rule on, add `optional_rules/wait_for_child_no_timeout` to `rulepaths`. Raise it with `ruleconfigs = { wait_for_child_no_timeout = { severity = "warning" } }`.
