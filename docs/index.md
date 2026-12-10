# RobloxApiLints

`lute lint` rules that check Luau code against the Roblox engine API: does this class, member, enum item or datatype constructor exist in the live engine build, and is it used the way the engine accepts. The API snapshot is regenerated per engine release.

Every rule has a page under Rules. Each page says what the rule checks, why, and what it reports, and lists what it leaves alone, what its fix does, and its options.

## Turning rules on

Point `rulepaths` at the `rules` folder to turn on every default rule. An optional rule is off until a project lists its file:

```luau
rulepaths = {
	"./Packages/_Index/RobloxApiLints/RobloxApiLints/rules",
	"./Packages/_Index/RobloxApiLints/RobloxApiLints/optional_rules/wait_for_child_no_timeout.luau",
},
```

Any rule turns off with lute's `off`, and takes a different severity with `severity`:

```luau
ruleconfigs = {
	deprecated_api = { off = true },
	service_via_dot = { severity = "warning" },
}
```

The [README](https://github.com/Roblox/roblox-api-lints#readme) covers installing the package, using your own API data and how receivers are resolved. See the [`lute lint` docs](https://lute.luau.org/cli/lint/) for the options every rule shares, such as `ignores`.
