# prefer_attributes_over_value_objects

This lint rule checks for `Instance.new` calls creating `*Value` objects whose types attributes support.

| Severity | Default |
|---|---|
| info | off |

## Why this is discouraged

Creating `StringValue`, `IntValue`, `NumberValue`, `BoolValue`, `Color3Value`, `Vector3Value`, `CFrameValue`, or `BrickColorValue` instances to store custom state adds extra instances to the data model tree, increases replication and memory overhead, and requires child lookups. `Instance:SetAttribute` and `Instance:GetAttribute` attach the same typed values directly to an existing instance with `GetAttributeChangedSignal` support.

## Example violations

`prefer_attributes_over_value_objects` will report the following:

```luau
local health = Instance.new("NumberValue")
health.Name = "MaxHealth"
health.Value = 100
health.Parent = character
```

You should instead store the value as an attribute:

```luau
character:SetAttribute("MaxHealth", 100)
```

## Not reported

- `Instance.new("ObjectValue")` and `Instance.new("RayValue")`, because `Instance:SetAttribute` does not support `Instance` references or `Ray` values.
- `*Value` instances parented to a `leaderstats` folder (via `Instance.new(..., leaderstats)` or `.Parent = ...` where the parent is a local whose `.Name` is set to `"leaderstats"`, a `FindFirstChild("leaderstats")` / `WaitForChild("leaderstats")` lookup, or a `.leaderstats` / `["leaderstats"]` access), because Roblox's built-in player list only displays `*Value` children of `leaderstats` and ignores attributes.
- Other `Instance.new` classes.
