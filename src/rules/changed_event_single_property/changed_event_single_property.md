# changed_event_single_property

This lint rule checks for a `Changed` callback that only acts on one property by name.

| Severity | Default |
|---|---|
| info | on |

Turn it off with `ruleconfigs = { changed_event_single_property = { off = true } }`, or set its severity with `severity`. See [Turning rules on](../../../docs/index.md#turning-rules-on).

## Why this is discouraged

`inst.Changed` fires for every property change and passes the property's name. A callback that only acts on one property runs for all of them. `GetPropertyChangedSignal` does the same work only when that property changes.

## Example violations

`changed_event_single_property` will report the following:

```luau
part.Changed:Connect(function(prop)
	if prop == "Position" then
		update()
	end
end)
```

You should instead do:

```luau
part:GetPropertyChangedSignal("Position"):Connect(update)
```

## Not reported

- A callback that is not a function expression whose body is one `if` with a single `==` condition between its first parameter and a string literal, with no `elseif` or `else`.
- A value class (`IntValue`, `StringValue`). It declares its own `Changed`, which passes the new value rather than a property name.
- A receiver typed only as a base class (`v: ValueBase`), when any subclass redeclares the event.
- A string that is not a property of the receiver's class.

There is no fix, since it would have to rewrite the callback body.
