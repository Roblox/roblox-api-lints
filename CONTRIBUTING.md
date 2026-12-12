# Contributing

Bug reports and pull requests are welcome.

## Agent skills

If you use a coding agent, `AGENTS.md` has the repo's rules and points to skills for writing a rule, validating an autofix and releasing (`.claude/skills`).

## Setup

You need [Lute](https://github.com/luau-lang/lute). Download a prebuilt binary from its [releases page](https://github.com/luau-lang/lute/releases) and put it on your `PATH`; its README has other ways to install it. Use the version in `foreman.toml` (`1.0.1-nightly.20261211` today) or newer. CI uses that version.

## Tests

```sh
lute test src tests
```

CI also checks formatting and lint. `stylua` is pinned in `foreman.toml`. `src/api/generated.luau` is left to the generator.

```sh
stylua --check .
lute lint -c lint.config.luau .
```

That lint runs Lute's default rules and the rules in `src/rules` and `src/optional_rules`. The config is not named `.config.luau`, because this repo already has a `.luaurc` and Luau refuses to load aliases when both sit in the same directory. `tests/fixtures/smoke.luau` is a sample of code those rules should flag, so lint skips it.

Each rule's tests sit beside its code in `src/rules/<name>/<name>.test.luau` (or `src/optional_rules/`), and `tests/helpers.luau` holds the shared setup. A new rule needs its tests, a docs page (see "Rule docs"), a row in the README's rules table, and a check that each behavior it reports is real: the rules only report what the engine rejects, so verify a new rule's claims by running the code in the engine, not by reading the API data.

## Updating the API snapshot

`src/api/generated.luau` is generated and should not be edited by hand:

```sh
lute run scripts/fetch.luau
lute run scripts/generate.luau
```

Commit the result with the change that needs it. The generated diff is the API changelog for the release, so expand and read it in review.

## Rules

A rule is a folder `src/rules/<name>/` whose `init.luau` exports `{ name, lint }`. Read an existing small rule such as `src/rules/assign_to_readonly/init.luau` first. Report only what you are sure is wrong. Put a "did you mean" in the message, and attach a `suggestedfix` only when it is certain: a case-insensitive exact match or a `replacement.dropIn` rename. A fuzzy guess is a hint, not a fix, because a name unknown to the snapshot is often real (see `suggest` below).

### Cases every rule runs into

Review keeps finding the same edge cases rule after rule, so each has a shared helper in `src/util/`. Use the helper rather than writing the check again: copies drift, and one of them eventually misses a case.

| Case | Example | Use |
|---|---|---|
| Parentheses and casts do not change a value | `(script)` and `script :: Instance` are `script` | `literal.unwrap` |
| A name written as `global.name` where the global is a library or datatype | `(math :: any).pi = 3`; a local named `math` is a different table | `literal.globalName(node.expression)` returns the global's name, or nil |
| A call written as `Datatype.name(...)` on the engine's global datatype, with the datatype and name not known in advance | `UDim2.new(1, 0, 1, 0)`, `Vector3.new()`; a local named `Vector3` is a different value | `datatype_call.staticName(call)` returns the datatype, the name and the arguments; `staticCall(call, datatype, name)` when both are known |
| A fix that replaces the text inside a string literal | `p:GetPropertyChangedSignal("COLOR")`: the value token starts on the quote, so its location is not the name | `literal.contentSpan(str)` |
| A name that is written, not read | `a.b = 1`, `a.b += 1`, and in `function a.b.c()` every link of the name | `writes.targets(root, functionNames)`; `writes.assignments(stat)` pairs each target with its value |
| A fix that rewrites a whole node would delete a comment inside it | `game[--[[why]] "Players"]`, `UDim2.new(0, 1 --[[px]], 0, 2)` | `datatype_call.hasCommentIn(node, lastToken)`; `hasComment(call)` for a call. Report anyway, without the fix |
| An argument count you cannot know | a trailing `...` or `unpack(t)` can pass more than the call shows | `calls.args(call)` for the list, `calls.mayExpand(args)` before judging the count |
| A function inside the code you are judging runs later, in a context you cannot know | a callback written in a loop, a helper defined in a block | `visit.skipFunctions(visitor)` |
| Code that runs in a parallel phase (after `task.desynchronize()`, in a `ConnectParallel` callback) | `GetService` is `Unsafe` there, a child read is not | `parallel.statements(root)` |
| A receiver's class | exact (`Instance.new("Part")`) or only a lower bound (`x: BasePart`) | `resolve.create(root).classOf`; `api.findMember` walks ancestors only, so a receiver annotated above the member's class (`x: Object`) finds nothing: skip it or treat it as unresolved on purpose |
| A member looked up on a resolved receiver | `p.Shape` is valid when `p: BasePart` (a subclass declares it) and not when `p` is exactly a `WedgePart` | `resolve.member(receiver, name, kind?, exactName?)`: an exact receiver reads its class and ancestors, a lower bound also reads its subclasses. Do not choose between `api.findMember` and `api.findMemberInHierarchy` by hand |
| A member spelled with a lowercase first letter | `part.anchored` works when read | `api.canonicalName` |
| Code that `pcall` or `xpcall` guards, which the author expects may fail | `pcall(function() ... end)` and `pcall(obj.Method, obj)` | `guarded.members(root)`: `body` for accesses in the function, `direct` for a member passed itself (guarded only if it is a Function member). `services_at_top` keeps its own scan: it treats every argument and nested function as guarded, so do not copy it |
| An autofix that renames a deprecated member to the dump's preferred name | `FontSize` -> `TextSize` (enum vs number), `RemoveSelectionGroup` -> `SelectionGroup` (another class), `FindPartOnRay` -> `Raycast` (other arguments) | `replacement.dropIn(className, writtenName, member)`: only the same kind, arguments, types and yielding on the same class get a fix, plus the engine's own lowercase alias of a member (`brickColor` -> `BrickColor`), which is renamed whatever its type |
| A "did you mean" for an unknown name | `Instance.new("ProcessService")` is a real internal class, not `PlacesService`; `Instance.new("part")` is `Part` | `suggest(name, candidates)` returns the closest name and whether it is certain (a case-insensitive exact match); put the name in the message, and attach a `suggestedfix` only when certain |
| A file the user excluded | `ruleconfigs = { rule = { ignores = { "**/*.story.lua" } } }` | Nothing: lute skips the file before the rule runs. Do not add a rule option for it |
| A rule that should be off unless a config turns it on | `rulepaths = { ".../optional_rules/rule" }` | Put the rule in `src/optional_rules/` instead of `src/rules/`. No rule option: lute loads only what `rulepaths` lists, and `ruleconfigs = { rule = { off = true } }` turns any rule off. Every rule needs its folder with `init.luau`, `<name>.md` and `<name>.test.luau`; `tests/every_rule.test.luau` fails otherwise. |

### What a rule's tests cover

- Every form it reports, every form it deliberately leaves alone, and the fix applied to the source when it has one.
- A `known gaps` suite for the leaks it knowingly misses, asserting that nothing is reported. Each leak also has an issue; the rule's docs page does not list it. When someone makes the rule catch one, that test fails and has to be moved to the main suite on purpose, so a gap never closes silently.
- A message that states only what the API data or the docs say, unless the behavior was checked in the engine. If it was not, make the rule a warning rather than an error.

### Rule docs

Each rule has a page in its folder (`src/rules/<name>/<name>.md` or `src/optional_rules/<name>/<name>.md`), listed in the `nav` of `mkdocs.yml`. The pages follow the layout of lute's own rule pages (`docs/cli/lint` in luau-lang/lute), and `tests/rule_docs.test.luau` enforces it:

- A `# <name>` heading, a blank line, and one sentence that starts "This lint rule checks".
- A facts table with the severities the rule reports and whether it is `on` or `off` by default. A rule in `src/optional_rules` is `off`.
- `## Why this is discouraged` and `## Example violations`, then any of these in this order: `## Not reported` (what it leaves alone and why), `## Autofix`, `## Options`.
- `## Autofix` is present when the rule code offers a fix, and `## Options` when it reads `options`.
- Each `luau` block under `## Example violations` runs through the rule in `tests/rule_doc_examples.test.luau`. A line the rule reports ends in `-- error`, `-- warning` or `-- info` (optionally `-- warning: why`), and a line without one must not be reported, so a block with no markers shows code the rule leaves alone. The first block must show a report. A line before a block that names `option = value` in backticks sets that option. Declare the names a block uses (`local part = Instance.new("Part")`), because a rule cannot check a receiver whose class it does not know.

The rule's `init.luau` keeps a one-line summary comment at the top. To preview the site, run `pip install -r docs/requirements.txt` and `mkdocs serve`.

## Releases

A pull request that changes what users see adds an entry under **Unreleased** in `CHANGELOG.md`, with upgrade steps for anything breaking.
A maintainer bumps `version` in `pkg.luau` and `rotriever.toml` in a pull request, and turns **Unreleased** into that version's heading. Publishing is done by Roblox from the merged commit, so contributors never need registry access.

No module under `src` may start with `--!strict`: it overrides the `nocheck` that projects that type-check dependencies by default set for their packages, and the type checker then checks the rules. `tests/published_sources.test.luau` fails if one does. Lute still checks the files strictly through the repo's `.luaurc`.
