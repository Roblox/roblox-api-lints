---
name: validate-autofix
description: Run one roblox-api-lints rule's autofix on a real repo safely and review the result before claiming the fix is safe. Use before opening a PR that adds or changes a suggestedfix, or before applying a rule's fixes to a consumer repo.
---

# Validate a rule's autofix on real code

`lute lint --auto-fix` applies the fix of every rule that runs. To fix with one rule only, run a package that contains only that rule.

## 1. Build a single-rule package

```sh
tmp=$(mktemp -d)
cp -R src/. "$tmp/src"                       # `.` matters: it copies src/.luaurc
(cd "$tmp/src/rules" && ls | grep -v '^prefer_udim2_from_scale_or_offset.luau$' | xargs rm)
cat > "$tmp/config.luau" <<EOS
return { lute = { lint = { rulepaths = { "$tmp/src/rules" } } } }
EOS
```

Keep `api/`, `util/` and `.luaurc`. `.luaurc` is a dotfile and carries the `@api` and `@util` aliases; without it the rule fails to load with `@api is not a valid alias`. Add `ignores = { ... }` to the config for vendored `Packages`, generated or minified files (they crash lute's printer), and `*.story.lua`, `*.spec.lua`, `*.test.lua` if the consumer lints them separately.

Always pass `--no-default-lints` and `-c "$tmp/config.luau"` from a directory that has no other `.config.luau` you rely on.

## 2. Report first, fix second

```sh
lute lint --no-default-lints -c "$tmp/config.luau" --json -o "$tmp/before.json" <dirs>
```

Run on directories of the target repo (a single file also works). Count violations and how many carry a suggested fix. Do this for the rule from `main` and from your branch, and compare counts: a changed fix count is a behavior change to explain in the PR.

## 3. Fix on a throwaway copy or a clean branch

```sh
git -C <repo> status --short                 # must be clean so the diff is only the fix
lute lint --no-default-lints -c "$tmp/config.luau" --auto-fix <dirs>
git -C <repo> diff --stat
```

Fixes overwrite files in place. Never run this on a dirty tree.

## 4. Review the diff

- Read every hunk, or sample at least a few per distinct shape. "Mechanical" is a claim to check, not assume.
- Check the changed files still parse. Save this as `parsecheck.luau` outside the repo and run `lute run parsecheck.luau $(git -C <repo> diff --name-only | sed "s|^|<repo>/|")`:

```luau
local fs = require("@std/fs")
local parser = require("@std/syntax/parser")
local process = require("@std/process")
for _, file in process.args do
	if not pcall(parser.parse, fs.readFileToString(file)) then
		print("does not parse: " .. file)
	end
end
```

- Compare arguments, not eyes, when a fix rewrites a call: parse the old and new call and compare the arguments with a script. Hand edits by an agent kept the wrong number of arguments in seven multi-line `UDim2` rewrites.
- Look for renames inside `require(...)` paths and for comments the fix removed.

## 5. The lute sort-order bug

Older lute sorted fixes with `not (a < b)`, which is not a valid ordering. `table.sort` then misorders some inputs without an error, so with many fixes in one file an earlier fix on a line applies before a later one on the same line and shifts its columns. The symptom is garbled output such as `elseUDim2.fromOffset(10, 10))`. The fix is in lute commit `0ddecd77` ("lint: sort autofixes last-to-first with a strict ordering"). I could not reproduce it with identical-length fixes on the pinned nightly, so do not rely on it being absent.

Detect it: run the parse check above on every fixed file, and read the diff for any line that holds two or more fixes. Hand-fix a same-line pair that looks wrong, or restore the files and fix again with a lute that has the commit.

## 6. Formatters and linters after

Run each repo's own checks on the touched files only, and compare against the state before the fix so existing findings do not count against you:

- StudioPlugins: `stylua --syntax Luau -c ./` in each plugin directory (plain `stylua` on touched files is not equivalent; it hid 14 diffs), and `selene` with the repo's config.
- Any repo: its type check (`gobot plugin analyze`, `robloxdev-cli analyze`) when a rename touches module names.

A fix that breaks a type check or a formatter is a bug in the rule or the fix, not in the consumer.
