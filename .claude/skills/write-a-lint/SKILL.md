---
name: write-a-lint
description: Checklist for writing or changing a rule in roblox-api-lints (src/rules): what lute already provides, shared helpers, AST pitfalls, severity, autofix, tests, docs, and checking it on real code. Use before adding a rule, changing what one reports, or adding a fix.
---

# Write or change a lint rule

Work through this in order. Each step has caught real bugs in review.

## 1. Check what exists

- Read lute's own options before adding a rule option: `lute lint --help`, and per-rule `ruleconfigs.<rule> = { ignores, off, severity, options }`. File exclusion is `ignores`; do not add a rule option for it. There is no on/off option: a rule that should be off by default goes in `src/optional_rules/`.
- Read `src/util` and the helper table in CONTRIBUTING.md before writing a check. If the helper you need is generic, add it there, with a test and a table row. It never goes in a consumer repo.
- Copy a small existing rule folder (`src/rules/prefer_udim2_from_scale_or_offset/`: `init.luau`, its `.md` page and its `.test.luau`).

## 2. Skeleton

Every rule has this shape (from `src/rules/prefer_udim2_from_scale_or_offset/init.luau`, abridged):

```luau
local api = require("@api")
local datatypeCall = require("@util/datatype_call")
local lintTypes = require("@std/commands/lint/types")
local path = require("@std/path")
local syntax = require("@std/syntax")
local violation = require("@util/violation")
local visitor = require("@std/syntax/visitor")

local name = "prefer_udim2_from_scale_or_offset"

local function lint(
	root: syntax.CstStatBlock,
	sourcepath: path.Path?,
	context: lintTypes.RuleContext
): { lintTypes.LintViolation }
	api.use(context)
	local violations = {}
	local v = visitor.create()
	v.visitExprCall = function(call: syntax.CstExprCall)
		local args = datatypeCall.staticCall(call, "UDim2", "new")
		if not args or #args ~= 4 or datatypeCall.mayExpand(args) then
			return true
		end
		-- ... decide, and build `fix` only when it is a drop-in
		table.insert(violations, violation(name, sourcepath, call.location, message, "info", api.datatypeUrl("UDim2"), fix))
		return true
	end
	visitor.visit(root, v)
	return violations
end

return table.freeze({ name = name, lint = lint })
```

`violation(lintname, sourcepath, location, message, severity, target, fix)`; `fix` is `{ location = span, fix = text }` or nil. The file starts with a one-line summary comment (no docs link; the rule's doc page sits next to it as `<name>.md`, step 8).

## 3. AST pitfalls

- Check `node.tag` before reading any other field (`condition.operator` on a non-binary node crashed a whole lint run).
- Unwrap `group` and `cast` nodes with `literal.unwrap` before matching a tag. When walking `a.b["c"]`, step through both `indexname` and `index` nodes.
- Writes: `a.b = 1`, `a.b += 1` (a read and a write), and `function a.b()` (a reassignment of `a.b`) are all writes. Use `writes.targets(root, true)` and `writes.compoundTargets`.
- `typeof(x)` operands are erased types, not reads of `x`. Visitors descend into them; return false from `visitTypeTypeof` when the operand must not count as a read (see `src/rules/connect_in_loop/init.luau`). `src/optional_rules/services_at_top/init.luau` descends on purpose, to mark the calls inside as erased.
- A nested function runs later in an unknown context: `visit.skipFunctions(v)`. Scope reads to the innermost function.
- A trailing `...` or `unpack(t)` argument hides the real argument count: `calls.mayExpand`.
- A nil data field can mean "unknown" (the dump reduces BrickColor, Content, events to no `valueType`). Treat missing data as unknown, never as "same type"; see `typesUnknown` in `src/api/build.luau` and its use in `src/util/replacement.luau`.
- Do the cheap check first inside per-node callbacks. Rescanning a loop body per assignment is quadratic.
- Stay silent when unsure. A false negative costs little; a false positive teaches people to ignore the rule.

## 4. Severity and default state

- `error`: the engine rejects or throws. Confirm it in the engine, not only in the API data.
- `warning`: the engine accepts it but loses the value, or the data is a near miss, or the behavior was not checked in the engine.
- `info`: style or robustness hints.
- A rule too noisy to be on everywhere goes in `src/optional_rules/` instead of `src/rules/`: consumers turn it on by adding its folder to `rulepaths`, and lute's `off = true` turns any rule off, so no rule has an on/off option. Every rule needs its folder with `init.luau`, `<name>.md` and `<name>.test.luau`; `tests/every_rule.test.luau` fails otherwise.

## 5. Autofix

- A fix is a drop-in or it does not exist. The dump's `PreferredDescriptorName` says where to look, not that the replacement is interchangeable (`FindPartOnRay` to `Raycast` changes arguments; `FontSize` to `TextSize` changes type). Use `replacement.dropIn`.
- A fuzzy "did you mean" is a message, not a fix: a near miss can be a real name (a class that exists in the engine but is missing from the public snapshot gets "corrected" to a similarly named class). Use `suggest` to word the hint, and attach a fix only for a case-insensitive exact match of a known name.
- Never rewrite a name inside `require(...)`, including through casts, parentheses and bracket steps.
- A fix that copies source text between delimiters refuses when the copied text has a comment (`datatypeCall.hasComment`). Keep the message and drop the fix.
- Validate with the `validate-autofix` skill before opening the PR.

## 6. Tests

- Put tests in `src/rules/<rule>/<rule>.test.luau` (or `src/optional_rules/`): every form reported, every form left alone, the fix applied to source (`helpers.applyFix` splices one-line sources only; for multi-line or later-line fixes use a line-aware applier such as `applyFixes` in `src/optional_rules/services_at_top/services_at_top.test.luau`), and a `known gaps` suite asserting what the rule knowingly misses.
- Data-dependent behavior: use `helpers.config({ dump = helpers.DUMP })`, `helpers.docsOnly()` and the fixtures in `tests/fixtures/`.
- Show each new test fails without the change: revert the fix, run `lute test src tests`, restore. A guard test that scans files must count what it scanned and fail when the count is small (one passed vacuously because `.luau` is 5 characters, not 6).

## 7. Check on real code

Run the old and new rule over several repos before the PR and compare. For a rule that runs alone:

```sh
tmp=$(mktemp -d)
cp -R src/. "$tmp/src"                      # the dot copies src/.luaurc, which defines the aliases
(cd "$tmp/src" && for d in rules/* optional_rules/*; do [ "$(basename "$d")" = "<rule>" ] || rm -rf "$d"; done)
cat > "$tmp/config.luau" <<EOS
return { lute = { lint = { rulepaths = { "$tmp/src/rules", "$tmp/src/optional_rules" } } } }
EOS
lute lint --no-default-lints -c "$tmp/config.luau" --json -o "$tmp/new.json" <repo dirs>
```

Do the same from a checkout of `main` into `old.json`, then compare counts per rule and read the diff of reported locations. Use several representative real-world codebases that use the rules, plus engine code samples when the rule is general. Report new hits, what was fixed, and what you checked by hand. Never call a fix "safe and mechanical" without reading its diff.

## 8. Docs that change with the rule

The rule's page `<name>.md` in its folder `src/rules/<name>/` or `src/optional_rules/<name>/` (layout in CONTRIBUTING.md, "Rule docs") and its entry in `mkdocs.yml`, the README rule row, the CONTRIBUTING table (new helper or case), and tests. All of them, in the same PR; reviewers flag stale ones. Do not bump the version.

## 9. What reviewers ask for

- No `any` casts or suppressions to hide a type error. Fix the type, or leave the error visible.
- Keep the PR small and scoped: no refactor mixed with a behavior change, no speculative fields or types for a later PR. Gate a risky behavior change behind an option.
- Tests are isolated and order-independent. Include negative cases (what the rule leaves alone) and a file or case that is not ignored.
- Reuse a helper before adding one, and delete one-off copies of a check the helper already covers. No unused parameters or functions.
- An autofix keeps the user's formatting: replace the exact span of the node, do not rebuild the surrounding text. Assert the fixed source in a test, and cover separator and comma edge cases (`f(a, b)`, trailing commas, line breaks).
- A message is a full sentence that names the remedy ("Use `UDim2.fromScale` instead.").
- A default-on rule must have a low false-positive rate; put a noisy one off by default. Name a rule for what it finds, in the style of its neighbours.
- A list a user supplies in `options` merges with the rule's defaults. It never silently replaces them.
- Hoist work that does not depend on the node out of per-node and per-file loops.
- Comments say why, briefly. Do not restate the code.
- Every rule has docs: a page and a README row (step 8).
