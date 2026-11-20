# Contributing

Bug reports and pull requests are welcome.

## Setup

You need [Lute](https://github.com/luau-lang/lute). Download a prebuilt binary from its [releases page](https://github.com/luau-lang/lute/releases) and put it on your `PATH`; its README has other ways to install it. Use the version in `foreman.toml` (`1.0.1-nightly.20261103` today) or newer. CI uses that version.

## Tests

```sh
lute test tests
```

Each rule has its own `tests/<rule>.test.luau`, and `tests/helpers.luau` holds the shared setup. A new rule needs its tests, a row in the README's rules table, and a check that each behavior it reports is real: the rules only report what the engine rejects, so verify a new rule's claims by running the code in the engine, not by reading the API data.

## Updating the API snapshot

`src/api/generated.luau` is generated and should not be edited by hand:

```sh
lute run scripts/fetch.luau
lute run scripts/generate.luau
```

Commit the result with the change that needs it. The generated diff is the API changelog for the release, so expand and read it in review.

## Rules

A rule lives in `src/rules/<name>.luau` and exports `{ name, lint }`. Read an existing small rule such as `src/rules/assign_to_readonly.luau` first. Report only what you are sure is wrong, and give a "did you mean" `suggestedfix` where there is one.

## Releases

A maintainer bumps `version` in `pkg.luau` and `rotriever.toml` in a pull request. Publishing is done by Roblox from the merged commit, so contributors never need registry access.
