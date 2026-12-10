# unguarded_network_call

This lint rule checks for network and storage API calls made outside `pcall` or `xpcall`.

| Severity | Default |
|---|---|
| warning | off |

## Why this is discouraged

Calls to `DataStore`, `HttpService`, `MessagingService`, `MemoryStoreService` data structures, and `TeleportService` make remote network requests that can fail due to throttling, transient outages, or invalid responses. Calling them without `pcall` or `xpcall` crashes the running thread and can drop player data or break gameplay loops.

## Example violations

`unguarded_network_call` will report the following:

```luau
local DataStoreService = game:GetService("DataStoreService")
local store = DataStoreService:GetDataStore("PlayerData")
local data = store:GetAsync("player_1")
```

You should instead wrap the call in `pcall` (or `xpcall`) and handle failure:

```luau
local ok, data = pcall(function()
	return store:GetAsync("player_1")
end)
```

## Not reported

- Calls inside the function body passed as the first argument to `pcall` or `xpcall`.
- Methods passed directly as the first argument to `pcall` or `xpcall` (`pcall(store.GetAsync, store, "player_1")`).
- Non-network methods on those services (such as `DataStoreService:GetDataStore` or `HttpService:JSONEncode`).