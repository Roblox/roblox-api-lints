---
name: validate-autofix
description: Run one roblox-api-lints rule's autofix on a real codebase safely and review the result before claiming the fix is safe. Use before opening a PR that adds or changes a suggestedfix, or before applying a rule's fixes to a consumer repo.
---

# Validate a rule's autofix on real code

`lute lint --auto-fix` applies the fix of every rule that runs. To fix with one rule only, run a package that contains only that rule.

## 1. Build a single-rule package

```sh
tmp=$(mktemp -d)
cp -R src/. "$tmp/src"                       # `.` matters: it copies src/.luaurc
(cd "$tmp/src/rules" && ls | grep -v '^prefer_udim2_from_scale_or_offset.luau$' | xargs rm)
cat > "$tmp/config.luau" <<EOS
return { lute = { lint = { rulepaths = { "$tmp/src/rules" }, ruleconfigs = { prefer_udim2_from_scale_or_offset = { options = { enabled = true } } } } } }
EOS
```

The `enabled = true` entry makes a rule that is off by default (`services_at_top`, `wait_for_child_no_timeout`) run; without it such a rule reports nothing and the run looks clean. It does no harm for a rule that is on by default. Keep `api/`, `util/` and `.luaurc`. `.luaurc` is a dotfile and carries the `@api` and `@util` aliases; without it the rule fails to load with `@api is not a valid alias`. Add `ignores = { ... }` to the config for vendored `Packages`, generated or minified files (they crash lute's printer), and `*.story.lua`, `*.spec.lua`, `*.test.lua` if the consumer lints them separately.

Always pass `--no-default-lints` and `-c "$tmp/config.luau"` from a directory that has no other `.config.luau` you rely on.

## 2. Report first, fix second

```sh
lute lint --no-default-lints -c "$tmp/config.luau" --json -o "$tmp/before.json" <dirs>
```

Run on directories of the target codebase (a single file also works). Count violations and how many carry a suggested fix. Do this for the rule from `main` and from your branch, and compare counts: a changed fix count is a behavior change to explain in the PR.

## 3. Fix on a throwaway copy or a clean branch

```sh
git -C <repo> status --short                 # must be clean so the diff is only the fix
lute lint --no-default-lints -c "$tmp/config.luau" --auto-fix <dirs>
git -C <repo> diff --stat
```

Fixes overwrite files in place. Never run this on a dirty tree.

## 4. Review the diff

- Read every hunk, or sample at least a few per distinct shape. "Mechanical" is a claim to check, not assume.
- Check the changed files still parse. Save this as `parsecheck.luau` outside the repo and run it on the changed files, NUL-separated so paths with spaces survive: `git -C <repo> diff -z --name-only | xargs -0 -I{} lute run parsecheck.luau <repo>/{}`:

```luau
local fs = require("@std/fs")
local parser = require("@std/syntax/parser")
local process = require("@std/process")
for _, file in process.args do
	local ok = pcall(function()
		return parser.parse(fs.readFileToString(file))
	end)
	if not ok then
		print("does not parse (or cannot be read): " .. file)
	end
end
```

- Compare arguments, not eyes, when a fix rewrites a call: parse the old and new call and compare the arguments with a script. Hand edits by an agent kept the wrong number of arguments in seven multi-line `UDim2` rewrites.
- Look for renames inside `require(...)` paths and for comments the fix removed.

## 5. Several fixes on one line

`lute lint --auto-fix` applies every fix of a file in one pass, last to first, so earlier columns stay valid. If a lute version applies two fixes on the same line in the wrong order, the second lands at shifted columns and the output is garbled (`elseUDim2.fromOffset(10, 10))`). It depends on the input: fixes of equal length shift nothing, so a clean run on one file proves little.

Check for it every time: run the parse check above on every fixed file, and read the diff of any line that holds two or more fixes. If a same-line pair is wrong, restore the file and fix that line by hand.

## 6. Formatters and linters after

Run the codebase's own checks on the touched files only, and compare against the state before the fix so existing findings do not count against you:

- Your project's formatter, run the way its CI runs it (for stylua, pass the same `--syntax` and config flags; running it bare on touched files can hide diffs).
- Your project's linter (for example `selene`) and type checker, when a rename touches module names.

A fix that breaks a type check or a formatter is a bug in the rule or the fix, not in the code it ran on.
