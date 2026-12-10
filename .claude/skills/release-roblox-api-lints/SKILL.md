---
name: release-roblox-api-lints
description: Maintainer checklist for preparing a RobloxApiLints version PR (version bump in pkg.luau and rotriever.toml, CHANGELOG heading, published-tree guard). Use when asked to prepare a release or bump the package version.
---

# Prepare a RobloxApiLints version

Feature PRs never bump the version. A release is its own PR.

1. Merge the feature PRs first, with CI green.
2. In one PR, set the same `version` in `pkg.luau` (`package.version`) and `rotriever.toml` (`[package] version`). They must match.
   In the same PR, rename `## Unreleased` in `CHANGELOG.md` to `## <version> (<date>)`. Change nothing else in that PR.
3. Run `lute test src tests` with the lute version pinned in `foreman.toml`.
4. The published tree must not contain `--!strict` or `--!nonstrict` in any module under `src`, even below a doc comment: a consumer that sets `nocheck` for its packages would have the hot comment override it and type-check the rules. `tests/published_sources.test.luau` guards this; keep it passing and keep the file count it checks above its floor.
5. Publishing the package and updating consumers is done by the maintainers' internal process. Follow your team's runbook; do not add publish workflows or credentials to this repo.
