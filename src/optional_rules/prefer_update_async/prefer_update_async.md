# prefer_update_async

This lint rule checks for `GlobalDataStore:SetAsync` calls in favor of `UpdateAsync`.

| Severity | Default |
|---|---|
| info | off |

## Why this is discouraged

`SetAsync` blindly overwrites whatever value is currently stored under a key. When two servers save around the same time (for example during a rapid rejoin or teleport), `SetAsync` can silently clobber newer data with stale state. `UpdateAsync` passes the latest stored value to a transform callback and retries safely on concurrent modification.

## Example violations

`prefer_update_async` will report the following:

```luau
local DataStoreService = game:GetService("DataStoreService")
local store = DataStoreService:GetDataStore("PlayerData")
store:SetAsync("player_1", saveData)
```

You should instead use `UpdateAsync`:

```luau
store:UpdateAsync("player_1", function(current)
	return mergeSaveData(current, saveData)
end)
```

## Not reported

- `SetAsync` called on unrelated types (such as `MemoryStoreSortedMap` or an unresolved receiver).
- `UpdateAsync`, `GetAsync`, or other `GlobalDataStore` methods.
