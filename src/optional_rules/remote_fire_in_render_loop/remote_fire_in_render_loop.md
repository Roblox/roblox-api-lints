# remote_fire_in_render_loop

This lint rule checks for `RemoteEvent` fires inside `RunService` per-frame callbacks.

| Severity | Default |
|---|---|
| warning | off |

## Why this is discouraged

`RemoteEvent` guarantees ordered, reliable delivery. Calling `FireServer`, `FireClient`, or `FireAllClients` every frame inside `RunService.Heartbeat`, `RenderStepped`, `Stepped`, `PreRender`, `PreAnimation`, `PreSimulation`, `PostSimulation`, or `BindToRenderStep` floods the reliable replication queue and causes head-of-line blocking under packet loss. For continuous high-frequency state, use `UnreliableRemoteEvent` or throttle updates to a fixed interval or state change.

## Example violations

`remote_fire_in_render_loop` will report the following:

```luau
local RunService = game:GetService("RunService")
local remote = Instance.new("RemoteEvent")

RunService.Heartbeat:Connect(function()
	remote:FireServer(character:GetPivot())
end)
```

You should instead use an `UnreliableRemoteEvent` for ephemeral per-frame state:

```luau
local RunService = game:GetService("RunService")
local remote = Instance.new("UnreliableRemoteEvent")

RunService.Heartbeat:Connect(function()
	remote:FireServer(character:GetPivot())
end)
```

## Not reported

- `UnreliableRemoteEvent:FireServer` / `FireClient` / `FireAllClients`.
- `RemoteEvent` calls inside a nested callback defined inside the frame loop (such as an event connection that runs later).
- `RemoteEvent` calls outside `RunService` frame callbacks.
- Remotes obtained through `WaitForChild` or a child path (such as `ReplicatedStorage.Remotes.Sync`) without a `RemoteEvent` type annotation or cast, because both `RemoteEvent` and `UnreliableRemoteEvent` expose `FireServer`, `FireClient`, and `FireAllClients` and a syntax-only check cannot tell them apart.