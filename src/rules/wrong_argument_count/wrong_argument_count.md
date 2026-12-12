# wrong_argument_count

This lint rule checks for a call of an engine method with a number of arguments its signature does not allow.

| Severity | Default |
|---|---|
| error, warning | on |

Turn it off with `ruleconfigs = { wrong_argument_count = { off = true } }`, or set its severity with `severity`. See [Turning rules on](../../../docs/index.md#turning-rules-on).

## Why this is discouraged

A method called with too few arguments throws at runtime, such as `Argument 1 missing or nil`. The engine ignores extra arguments, so those are only reported when the `reportExtra` option is on.

The parameter lists come from the Full API dump. A docs-only config has no argument data, so the rule reports nothing.

## Example violations

`wrong_argument_count` will report the following:

```luau
inst:FindFirstChild()  -- error: Argument 1 missing or nil
```

With `reportExtra = true` it also warns about an extra argument:

```luau
inst:FindFirstChild("a", true, 1)
```

A `Variant` parameter may be omitted, so this is fine:

```luau
inst:SetAttribute("a")
```

## Not reported

- A call written with `.`, and a receiver that does not resolve to an engine class.
- Extra arguments, unless `reportExtra` is on. The engine ignores them, and the dump can lag behind it: a plugin passes a default to `GetFastFlag` that the dump does not list.
- Too few arguments when the last argument is a call or `...`, since it may supply any number of values.
- A receiver known only as a lower bound (`i: Instance`), unless every subclass's declaration of the method rejects the call, since a subclass can declare the method with a different signature. A declaration that is not checked (`CustomLuaState`) stops the report.

## Options

| Option | Meaning |
|---|---|
| `reportExtra` | `true` to also warn about extra arguments. Off by default. |
