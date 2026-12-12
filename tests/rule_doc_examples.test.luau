--!strict
local fs = require("@std/fs")
local test = require("@std/test")

local helpers = require("./helpers")

-- Each `luau` block under a page's "## Example violations" runs through that page's rule. A line that ends in `-- error`,
-- `-- warning` or `-- info` (or `-- warning: why`) must be reported at that severity. Any other line must not be
-- reported, so a block without markers shows code the rule leaves alone. The first block on a page must show a report.
-- A line before a block that names `option = value` in backticks sets that option for the block.
local FOLDERS = { rules = "src/rules", optional_rules = "src/optional_rules" }
local SEVERITIES: { [string]: true } = { error = true, warning = true, info = true }

type Example = { line: number, lead: string, lines: { string } }
type Found = { severity: string, location: { beginLine: number } }

local function readLines(file: string): { string }
	local lines = {}
	for line in fs.readFileToString(file):gmatch("([^\n]*)\n?") do
		table.insert(lines, line)
	end
	return lines
end

-- The `luau` blocks under "## Example violations", each with the last non-blank line before it.
local function examplesOf(lines: { string }): { Example }
	local examples = {}
	local section, lead = "", ""
	local fence: string?, code: { string }, first = nil, {}, 0
	for number, line in lines do
		if fence ~= nil then
			if line ~= "```" then
				table.insert(code, line)
				continue
			end
			if fence == "luau" and section == "Example violations" then
				table.insert(examples, { line = first, lead = lead, lines = code })
			end
			fence = nil
		elseif line:sub(1, 3) == "```" then
			fence, code, first = line:sub(4), {}, number
		elseif line:sub(1, 3) == "## " then
			section, lead = line:sub(4), ""
		elseif line ~= "" then
			lead = line
		end
	end
	return examples
end

local function optionsOf(lead: string): { [string]: unknown }
	local options: { [string]: unknown } = {}
	for name, value in lead:gmatch('`(%a+) = ([%w"]+)`') do
		options[name] = if value == "true"
			then true
			elseif value == "false" then false
			else tonumber(value) or value:match('^"(.*)"$') or value
	end
	return options
end

local function markerOf(line: string): string?
	local word = line:match("%-%-%s*(%a+)%s*$") or line:match("%-%-%s*(%a+):")
	return if word and SEVERITIES[word] then word else nil
end

-- What differs between the markers in `lines` and what the rule reported.
local function compare(lines: { string }, found: { Found }): { string }
	local reported: { [number]: { string } } = {}
	for _, v in found do
		local at = v.location.beginLine
		reported[at] = reported[at] or {}
		table.insert(reported[at], v.severity)
	end

	local problems = {}
	for number, text in lines do
		local marked, got = markerOf(text), reported[number]
		if marked == nil and got ~= nil then
			table.insert(problems, `line {number} is reported as {got[1]}, so it needs a "-- {got[1]}" comment`)
		elseif marked ~= nil and got == nil then
			table.insert(problems, `line {number} is marked {marked}, but the rule does not report it`)
		elseif marked ~= nil and got ~= nil and table.find(got, marked) == nil then
			table.insert(problems, `line {number} is marked {marked}, but the rule reports {got[1]}`)
		end
	end
	return problems
end

test.suite("rule doc examples", function(suite)
	suite:case("examplesOf takes luau blocks under Example violations with the line before", function(assert)
		local examples = examplesOf({
			"## Why this is discouraged",
			"Not an example.",
			"```luau",
			"local ignored = 1",
			"```",
			"## Example violations",
			"The rule reports:",
			"",
			"```luau",
			"local x = 1",
			"```",
			"```toml",
			"not = luau",
			"```",
		})
		assert.eq(#examples, 1)
		assert.eq(examples[1].lead, "The rule reports:")
		assert.eq(examples[1].line, 9)
		assert.eq(examples[1].lines[1], "local x = 1")
	end)

	suite:case("optionsOf reads booleans, numbers and quoted strings", function(assert)
		local options = optionsOf('With `context = "plugin"`, `reportExtra = true` and `limit = 3`:')
		assert.eq(options.context, "plugin")
		assert.eq(options.reportExtra, true)
		assert.eq(options.limit, 3)
	end)

	suite:case("markerOf reads a severity at the end of a comment", function(assert)
		assert.eq(markerOf("part.Anchored = 1 -- error"), "error")
		assert.eq(markerOf("part.Anchored = 1 -- warning: why"), "warning")
		assert.eq(markerOf("part.Anchored = 1 -- connected again"), nil)
		assert.eq(markerOf("part.Anchored = 1"), nil)
	end)

	suite:case("compare names each line that disagrees with its marker", function(assert)
		local lines = { "a -- error", "b", "c -- warning", "d -- info" }
		local found = {
			{ severity = "error", location = { beginLine = 1 } },
			{ severity = "error", location = { beginLine = 2 } },
			{ severity = "error", location = { beginLine = 3 } },
		}
		assert.eq(
			table.concat(compare(lines, found), "\n"),
			table.concat({
				'line 2 is reported as error, so it needs a "-- error" comment',
				"line 3 is marked warning, but the rule reports error",
				"line 4 is marked info, but the rule does not report it",
			}, "\n")
		)
		assert.eq(#compare({ "a -- error", "b" }, { found[1] }), 0)
	end)

	for folder, dir in FOLDERS do
		for _, entry in fs.listDirectory(dir) do
			local page = `{dir}/{entry.name}/{entry.name}.md`
			if entry.type ~= "dir" or not fs.exists(page) then
				continue
			end
			suite:case(`{folder}/{entry.name}: examples match their markers`, function(assert)
				local rule = (require :: any)(`../{dir}/{entry.name}`)
				local examples = examplesOf(readLines(page))
				assert.neq(examples[1], nil, `{page}: needs a luau example under "Example violations"`)

				local problems = {}
				for i, example in examples do
					local lines = example.lines
					local found = helpers.violations(rule, table.concat(lines, "\n") .. "\n", optionsOf(example.lead))
					if i == 1 and #found == 0 then
						table.insert(problems, `{page}:{example.line}: the first example must show a report`)
					end
					for _, problem in compare(lines, found) do
						table.insert(problems, `{page}:{example.line + 1}: block {problem}`)
					end
				end
				assert.eq(#problems, 0, table.concat(problems, "\n"))
			end)
		end
	end
end)
