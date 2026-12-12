--!strict
local calls = require("@util/calls")
local fs = require("@std/fs")
local parser = require("@std/syntax/parser")
local test = require("@std/test")
local visitor = require("@std/syntax/visitor")

local helpers = require("./helpers")

-- Each `luau` block under a page's "## Example violations" runs through that page's rule, the way a reader would paste
-- it. The sentence before a block says what to expect: one that says the code is fine or shows what to write instead
-- must report nothing, and one that says the rule reports or warns must report every statement (recursing into loop,
-- branch and callback bodies whose outer statement is not itself reported). Setup is not required to report: a `local`
-- that creates an instance or gets a service and is referenced later, `task.desynchronize()` / `task.synchronize()`,
-- and a `return` inside a nested body. Trailing `-- error` / `-- warning` / `-- info` comments and severity words in
-- the lead are checked against the reported severity.
local FOLDERS = { rules = "src/rules", optional_rules = "src/optional_rules" }
local SEVERITIES: { [string]: true } = { error = true, warning = true, info = true }

type Block = { lead: string, code: string, lines: { string }, line: number }

local function readLines(file: string): { string }
	local lines = {}
	for line in fs.readFileToString(file):gmatch("([^\n]*)\n?") do
		table.insert(lines, line)
	end
	return lines
end

local function exampleBlocks(lines: { string }): { Block }
	local blocks = {}
	local section, lead = "", ""
	local i = 1
	while i <= #lines do
		local line = lines[i]
		if line:sub(1, 3) == "## " then
			section = line:sub(4)
			lead = ""
		elseif line:sub(1, 3) == "```" then
			local first = i
			i += 1
			while i <= #lines and lines[i]:sub(1, 3) ~= "```" do
				i += 1
			end
			if section == "Example violations" and line == "```luau" then
				local codeLines = {}
				for j = first + 1, i - 1 do
					table.insert(codeLines, lines[j])
				end
				table.insert(blocks, {
					lead = lead,
					code = table.concat(codeLines, "\n") .. "\n",
					lines = codeLines,
					line = first,
				})
			end
		elseif line ~= "" then
			lead = line
		end
		i += 1
	end
	return blocks
end

-- What the sentence before a block promises: "none", "reports", or nil when it does not say.
local function expectation(lead: string): string?
	local lower = lead:lower()
	if
		lower:find("%f[%a]not%s+reported%f[%A]")
		or lower:find("%f[%a]fine%f[%A]")
		or lower:find("%f[%a]instead%f[%A]")
	then
		return "none"
	elseif
		lower:find("%f[%a]reports?%f[%A]")
		or lower:find("%f[%a]reported%f[%A]")
		or lower:find("%f[%a]warns%f[%A]")
	then
		return "reports"
	end
	return nil
end

-- Options a lead names as "With `name = value`".
local function optionsOf(lead: string): { [string]: unknown }
	local options: { [string]: unknown } = {}
	for name, value in lead:gmatch('`(%a+) = ([%w"]+)`') do
		local quoted = value:match('^"(.*)"$')
		options[name] = if quoted ~= nil
			then quoted
			elseif value == "true" then true
			elseif value == "false" then false
			else tonumber(value) or value
	end
	return options
end

local function commentSeverity(line: string?): string?
	if not line then
		return nil
	end
	local word = line:match("%-%-%s*(%a+)%s*$") or line:match("%-%-%s*(%a+):")
	return if word and SEVERITIES[word] then word else nil
end

local function leadSeverity(lead: string): string?
	local lower = lead:lower()
	for severity in SEVERITIES do
		if lower:find("`" .. severity .. "`", 1, true) then
			return severity
		end
	end
	if lower:find("%f[%a]warns%f[%A]") then
		return "warning"
	end
	return nil
end

local function usedLocals(root: any): { [any]: true }
	local used: { [any]: true } = {}
	local scan = visitor.create()
	scan.visitExprLocal = function(node: any)
		used[node["local"]] = true
		return true
	end
	visitor.visit(root, scan)
	return used
end

local function isSetup(stat: any, used: { [any]: true }, nested: boolean): boolean
	if nested and stat.tag == "return" then
		return true
	elseif stat.tag == "expression" and stat.expression.tag == "call" then
		local func = stat.expression.func
		return func.tag == "indexname"
			and func.expression.tag == "global"
			and func.expression.name.text == "task"
			and (func.index.text == "desynchronize" or func.index.text == "synchronize")
	elseif stat.tag ~= "local" or #stat.variables == 0 or #stat.values ~= #stat.variables then
		return false
	end
	for i, value in stat.values do
		if not used[stat.variables[i]] or value.tag ~= "call" or value.func.tag ~= "indexname" then
			return false
		end
		local func = value.func
		local name = func.index.text
		local isNew = name == "new" and func.expression.tag == "global" and func.expression.name.text == "Instance"
		if (not isNew and name ~= "GetService") or #calls.args(value) ~= 1 then
			return false
		end
	end
	return true
end

type Span = { beginLine: number, beginColumn: number, endLine: number, endColumn: number }

local function statementSpan(stat: any): Span
	local beginLine, beginColumn = math.huge, math.huge
	local endLine, endColumn = 0, 0
	local collect = visitor.create()
	collect.visitToken = function(token: any)
		local loc = token.location
		if loc.beginLine < beginLine or (loc.beginLine == beginLine and loc.beginColumn < beginColumn) then
			beginLine, beginColumn = loc.beginLine, loc.beginColumn
		end
		if loc.endLine > endLine or (loc.endLine == endLine and loc.endColumn > endColumn) then
			endLine, endColumn = loc.endLine, loc.endColumn
		end
		return true
	end
	visitor.visit(stat, collect)
	return { beginLine = beginLine, beginColumn = beginColumn, endLine = endLine, endColumn = endColumn }
end

local function inSpan(loc: any, span: Span): boolean
	if loc.beginLine < span.beginLine or loc.beginLine > span.endLine then
		return false
	end
	if loc.beginLine == span.beginLine and loc.beginColumn < span.beginColumn then
		return false
	end
	if loc.beginLine == span.endLine and loc.beginColumn > span.endColumn then
		return false
	end
	return true
end

-- Direct child statement blocks of `stat` (loop bodies, branches, callbacks), without descending into blocks inside them.
local function childBlocks(stat: any): { { any } }
	local blocks: { { any } } = {}
	local scan = visitor.create()
	scan.visitStatBlock = function(block: any)
		table.insert(blocks, block.statements)
		return false
	end
	visitor.visit(stat, scan)
	return blocks
end

local function checkStatements(
	statements: { any },
	found: { any },
	codeLines: { string },
	blockSeverity: string?,
	used: { [any]: true },
	nested: boolean,
	at: string,
	assert: any
): number
	local checked = 0
	for _, stat in statements do
		if isSetup(stat, used, nested) then
			continue
		end
		checked += 1
		local span = statementSpan(stat)
		local first, last = span.beginLine, span.endLine
		local children = childBlocks(stat)
		local headerHit = false
		if #children > 0 then
			for _, v in found do
				if inSpan(v.location, span) and v.location.beginLine == first then
					headerHit = true
					break
				end
			end
		end
		if #children > 0 and not headerHit then
			local innerChecked = 0
			for _, child in children do
				innerChecked += checkStatements(child, found, codeLines, blockSeverity, used, true, at, assert)
			end
			assert.eq(
				innerChecked > 0,
				true,
				`{at}: block line {first} is shown as a violation but has no reported statements inside`
			)
			continue
		end
		local expectedSeverity = commentSeverity(codeLines[first])
			or (if last ~= first then commentSeverity(codeLines[last]) else nil)
			or blockSeverity
		local matched: { any } = {}
		for _, v in found do
			if inSpan(v.location, span) then
				table.insert(matched, v)
			end
		end
		assert.eq(#matched > 0, true, `{at}: block line {first} is shown as a violation but is not reported`)
		if expectedSeverity then
			local severityOk = false
			for _, v in matched do
				if v.severity == expectedSeverity then
					severityOk = true
					break
				end
			end
			assert.eq(
				severityOk,
				true,
				`{at}: block line {first} states severity "{expectedSeverity}", but rule reported "{matched[1].severity}"`
			)
		end
	end
	return checked
end

test.suite("rule doc examples", function(suite)
	suite:case("optionsOf strips quotes from string values", function(assert)
		local options = optionsOf('With `context = "plugin"` and `reportExtra = true` and `limit = 3`:')
		assert.eq(options.context, "plugin")
		assert.eq(options.reportExtra, true)
		assert.eq(options.limit, 3)
	end)

	suite:case("exampleBlocks resets lead at headings", function(assert)
		local blocks = exampleBlocks({
			"## Why this is discouraged",
			"The rule reports nothing here.",
			"## Example violations",
			"```luau",
			"local x = 1",
			"```",
		})
		assert.eq(#blocks, 1)
		assert.eq(blocks[1].lead, "")
		assert.eq(expectation(blocks[1].lead), nil)
	end)

	suite:case("expectation matches whole words and negation", function(assert)
		assert.eq(expectation("A call guarded by pcall is not reported:"), "none")
		assert.eq(expectation("Define a local first:"), nil)
		assert.eq(expectation("Unreported cases:"), nil)
		assert.eq(expectation("This is fine:"), "none")
		assert.eq(expectation("Write this instead:"), "none")
		assert.eq(expectation("The rule will report:"), "reports")
	end)

	suite:case("checkStatements reads severity comment on a multi-line statement's closing line", function(assert)
		local codeLines = {
			'local part = Instance.new("Part")',
			"part:FindFirstChild(",
			'\t"a",',
			'\t"x"',
			") -- warning",
		}
		local code = table.concat(codeLines, "\n") .. "\n"
		local root = parser.parse(code).root
		local found = {
			{
				location = { beginLine = 2, beginColumn = 1, endLine = 5, endColumn = 1 },
				severity = "error",
			},
		}
		local failed = false
		local fakeAssert = {
			eq = function(actual: any, expected: any)
				if actual ~= expected then
					failed = true
				end
			end,
		}
		checkStatements(root.statements, found, codeLines, nil, usedLocals(root), false, "test", fakeAssert)
		assert.eq(failed, true)
	end)

	suite:case("checkStatements distinguishes two statements on the same line", function(assert)
		local codeLines = {
			'local part = Instance.new("Part")',
			'part.Size = 5; part.Name = "ok"',
		}
		local code = table.concat(codeLines, "\n") .. "\n"
		local root = parser.parse(code).root
		local found = {
			{
				location = { beginLine = 2, beginColumn = 1, endLine = 2, endColumn = 13 },
				severity = "error",
			},
		}
		local failed = false
		local fakeAssert = {
			eq = function(actual: any, expected: any)
				if actual ~= expected then
					failed = true
				end
			end,
		}
		checkStatements(root.statements, found, codeLines, nil, usedLocals(root), false, "test", fakeAssert)
		assert.eq(failed, true)
	end)

	for folder, dir in FOLDERS do
		for _, entry in fs.listDirectory(dir) do
			local name = entry.name
			local page = `{dir}/{name}/{name}.md`
			if entry.type ~= "dir" or not fs.exists(page) then
				continue
			end
			suite:case(`{folder}/{name}: examples do what the page says`, function(assert)
				local rule = (require :: any)(`../{dir}/{name}`)
				for _, block in exampleBlocks(readLines(page)) do
					local at = `{page}:{block.line}`
					local expected = expectation(block.lead)
					assert.neq(expected, nil, `{at}: the sentence before this block must say it is reported or fine`)
					local found = helpers.violations(rule, block.code, optionsOf(block.lead))
					if expected == "none" then
						assert.eq(#found, 0, `{at}: the page says this block is fine, but it reports {#found}`)
						continue
					end
					assert.eq(#found > 0, true, `{at}: the page says this block is reported, but nothing is`)
					local root = parser.parse(block.code).root
					checkStatements(
						root.statements,
						found,
						block.lines,
						leadSeverity(block.lead),
						usedLocals(root),
						false,
						at,
						assert
					)
				end
			end)
		end
	end
end)
