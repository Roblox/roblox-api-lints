# changed_event_single_property

This lint rule checks for a `Changed` callback that only acts on one property by name.

| Severity | Default |
|---|---|
| info | on |

## Why this is discouraged

`inst.Changed` fires for every property change and passes the property's name. A callback that only acts on one property runs for all of them. `GetPropertyChangedSignal` can run the same work only when that property changes. The rule recognizes `Connect`, `ConnectParallel`, and `Once`, including stable local signal aliases and callbacks that return early on other property names. A `Changed:Once` listener disconnects on the first change of any property, so switching to a property-specific signal is only appropriate if the intent is to wait for that property.

## Example violations

`changed_event_single_property` will report the following:

```luau
local part = Instance.new("Part")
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

- A receiver whose class the rule cannot work out, such as an untyped parameter. See [Which code the rules can check](../../../docs/index.md#which-code-the-rules-can-check).
- A callback that is not a function expression containing either one `if` testing its first parameter against a string literal with `==`, or an initial `if` testing it with `~=` and containing only a bare `return`, followed by other statements. Both forms must have no `elseif` or `else`.
- A local alias of the signal that is reassigned anywhere in the file.
- A value class (`IntValue`, `StringValue`). It declares its own `Changed`, which passes the new value rather than a property name.
- A receiver typed only as a base class (`v: ValueBase`), when any subclass redeclares the event.
- A string that is not a property of the receiver's class.

There is no fix, since it would have to rewrite the callback body.
