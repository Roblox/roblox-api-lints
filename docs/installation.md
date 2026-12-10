# Installation

`RobloxApiLints` runs as a set of rules inside [`lute lint`](https://lute.luau.org/cli/lint/). You need Lute itself and the `RobloxApiLints` package (or a local clone of the repo).

## 1. Install Lute

Install [Lute](https://lute.luau.org/) [`1.0.1-nightly.20260820`](https://github.com/luau-lang/lute/releases/tag/v1.0.1-nightly.20260820) or newer from the [Lute releases](https://github.com/luau-lang/lute/releases) page, or pin it with [Foreman](https://github.com/Roblox/foreman) in `foreman.toml`:

```toml
[tools]
lute = { github = "luau-lang/lute", version = "1.0.1-nightly.20260820" }
```

Then run `foreman install` and verify with `lute --version`.

For editor support, install the [Mandolin VS Code extension](https://marketplace.visualstudio.com/items?itemName=RobloxCorporation.mandolin). It shows `lute lint` violations in the editor, and it uses the `lute` binary you installed above.

## 2. Install `RobloxApiLints`

### Lute package manager (`lpm` / `pkg.luau`)

Add `RobloxApiLints` to `dev_dependencies` in your project's `pkg.luau`, then run `lute pkg install --vendor` to vendor packages into `.lpm/`. See the [`lute pkg` documentation](https://lute.luau.org/cli/pkg.html) for details.

```luau
return {
	package = {
		name = "my-project",
		version = "0.1.0",
		dev_dependencies = {
			RobloxApiLints = "0.6.0",
		},
	},
}
```

### Wally (`wally.toml`)

Add `RobloxApiLints` under `[dev-dependencies]` in `wally.toml` and run `wally install` (see [Wally](https://wally.run/)):

```toml
[dev-dependencies]
RobloxApiLints = "roblox/roblox-api-lints@0.6.0"
```

### Rotriever (`rotriever.toml`, Roblox internal)

Add `RobloxApiLints` under `[dev_dependencies]` in `rotriever.toml`:

```toml
[dev_dependencies]
RobloxApiLints = "0.6.0"
```

Then run `rotriever install`.

### From source

If you don't use a package manager, clone [Roblox/roblox-api-lints](https://github.com/Roblox/roblox-api-lints) and pass its `src/rules` folder directly to `lute lint`:

```sh
lute lint --no-default-lints -r path/to/roblox-api-lints/src/rules <paths...>
```

## 3. Configure `.config.luau`

Create or update `.config.luau` at the root of your project and point `rulepaths` at the installed `rules` directory. Add individual rule folders from `optional_rules/` for any optional rules you want enabled:

```luau
return {
	lute = {
		lint = {
			rulepaths = {
				"./Packages/_Index/RobloxApiLints/RobloxApiLints/rules",
				-- Optional rules (off by default):
				"./Packages/_Index/RobloxApiLints/RobloxApiLints/optional_rules/wait_for_child_no_timeout",
			},
			ruleconfigs = {
				-- Turn a rule off:
				deprecated_api = { off = true },
				-- Change severity:
				service_via_dot = { severity = "warning" },
				-- Skip specific files for one rule:
				unknown_member = { ignores = { "legacy/**" } },
				-- Pass rule-specific options:
				restricted_security = { options = { context = "game" } },
			},
		},
	},
}
```

See the [`lute lint` documentation](https://lute.luau.org/cli/lint/) for all shared configuration options (`ignores`, `overrides`, `globals`, etc.).

## 4. Run the linter

From the directory containing `.config.luau`:

```sh
# Run Lute's default rules + RobloxApiLints
lute lint src/

# Run only RobloxApiLints (skip Lute's built-in rules)
lute lint --no-default-lints src/

# Apply safe autofixes in place
lute lint --auto-fix src/
```