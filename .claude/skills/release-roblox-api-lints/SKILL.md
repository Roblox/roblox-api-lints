---
name: release-roblox-api-lints
description: Release a new version of RobloxApiLints: version bump, approved-commits PR, Multipack publish, and bumping consumer pins (StudioPlugins, game-engine, foundation, lua-apps). Use when asked to release, publish, or bump the package version.
---

# Release RobloxApiLints

Feature PRs never bump the version. Release in this order.

## 1. Release PR in this repo

- Merge feature PRs to `main` first. Each gets BuilderAI review: reply to findings, push fixes, keep CI green. Nits arrive as review bodies, not threads, so read the review bodies too.
- In one PR, set the same `version` in `pkg.luau` (`package.version`) and `rotriever.toml` (`[package] version`). Multipack requires them to match (see the comment in `multipack.toml`). Recent examples: `git log --oneline -- pkg.luau`.
- Before merging: `lute test tests` passes with the lute pinned in `foreman.toml`.
- No published module under `src` may start with `--!strict` or `--!nonstrict`, even below a doc comment. It overrides lua-apps' `nocheck` for `content/LuaPackages` and makes `robloxdev-cli analyze` type-check the rules. `tests/published_sources.test.luau` guards it.
- Record the merge commit SHA.

## 2. Approve the commit

Open a PR to `Roblox/approved-commits` that appends the merged commit SHA to `Roblox/roblox-api-lints/commits.json` (a JSON array of SHAs; keep the earlier entries). The title is `Approve roblox-api-lints <version>`; the body says which version, which merge, and why. Look at `gh pr view 36 -R Roblox/approved-commits` for the format.

## 3. Publish

Multipack publishes an approved commit to the endpoints marked in `multipack.toml` (`[rotriever]` and `[lpm]` `publish_to = true`). Someone with rights runs Multipack Publish; contributors have no registry access. The repo has no publish workflow.

Check the result before bumping any consumer:

```sh
v=<version>
curl -sSfL -o /tmp/RobloxApiLints.tar.gz "https://artifactory.rbx.com/artifactory/generic-rotriever-rbx-local/registry/v1/RobloxApiLints/$v/RobloxApiLints.tar.gz"
tar -tzf /tmp/RobloxApiLints.tar.gz | head -40     # rules/, util/, api/, no .test.luau files
shasum -a 256 /tmp/RobloxApiLints.tar.gz           # game-engine pins this
```

Check that no extracted `.luau` starts with `--!strict`, and that the rule list matches `src/rules`.

## 4. Bump consumer pins

Each consumer decides when to move; none has to.

| Consumer | Where it pins | Notes |
|---|---|---|
| StudioPlugins | `Tools/LuteLint/rotriever.toml` (`RobloxApiLints = "=<version>"`), `Tools/LuteLint/rotriever.lock`, `scripts/rotriever/dependency-versions.yaml`, rule configs in `Tools/LuteLint/.config.luau` | A past bump touched exactly these four files (StudioPlugins #9399). Refresh the lock with `scripts/rotriever/update.py` (see `update.py set --help`) or `rotrieve install` in `Tools/LuteLint`. |
| game-engine | `Client/Schema/docs/tools/sample_lint/Rules.luau`: `Rules.VERSION` and `Rules.SHA256` | The sha256 is of `RobloxApiLints.tar.gz` as the registry serves it, from step 3. Test it by running the sample lint it feeds. |
| foundation | root `rotriever.toml` (`RobloxApiLints = "x.y.z"`; `modules/foundation/rotriever.toml` uses `{ workspace = true }`); no lockfile is committed | foundation stays off smart-lint. |
| lua-apps | `content/LuaPackages/rotriever.toml` (a dev dependency), lock via `rotrieve install` in `content/LuaPackages` | The repo's default branch is `master`. |

Before bumping a consumer, run the new package over that consumer's code (see the `validate-autofix` skill's single-rule setup, or the full rule set) and compare against the old version. Say in the PR what new hits appear and how many are real. When a rule is new and noisy, add it to the consumer's `ruleconfigs` as `off = true` or `severity = "info"` in the same PR rather than leaving a failing build.

## Gotchas

- StudioPlugins CI runs `stylua --syntax Luau -c ./` per plugin. Plain `stylua` is not equivalent.
- Generated or minified files crash lute's printer. Exclude them with `ignores` instead of fighting it.
- A lute worker crash such as `attempt to index nil with 'beginLine'` on a file means that file is not linted; it is not caused by a rule.
