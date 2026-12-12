# prefer_audio_api

This lint rule checks for `Instance.new("Sound")` and `Instance.new("SoundGroup")` calls in favor of the Audio API.

| Severity | Default |
|---|---|
| info | off |

## Why this is discouraged

The graph-based Audio API (`AudioPlayer`, `AudioEmitter`, `AudioListener`, `AudioFader`, `AudioDeviceOutput`, and `Wire`) provides flexible signal routing, per-stream effects, voice chat integration, and consistent spatialization that legacy `Sound` and `SoundGroup` instances cannot express.

`Sound` and `SoundGroup` are not deprecated, so `deprecated_api` does not report them. This rule is optional for teams adopting the Audio API in new code.

## Example violations

`prefer_audio_api` will report the following:

```luau
local sfx = Instance.new("Sound")
local bus = Instance.new("SoundGroup")
```

You should instead build an audio graph with `AudioPlayer` and `Wire`:

```luau
local player = Instance.new("AudioPlayer")
local output = Instance.new("AudioDeviceOutput")
local wire = Instance.new("Wire")
wire.SourceInstance = player
wire.TargetInstance = output
```

## Not reported

- `Instance.new` calls for Audio API classes (`AudioPlayer`, `AudioEmitter`, `AudioFader`, etc.) or other engine classes.
- Pre-existing `Sound` instances already placed in the data model and referenced via children.
