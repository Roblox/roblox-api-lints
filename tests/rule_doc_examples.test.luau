--!strict
local fs = require("@std/fs")
local parser = require("@std/syntax/parser")
local test = require("@std/test")
local visitor = require("@std/syntax/visitor")

local helpers = require("./helpers")

-- Each `luau` block under a page's "## Example violations" runs through that page's rule, the way a reader would paste
-- it. The sentence before a block says what to expect: one that says the code is fine or shows what to write instead
-- must report nothing, and one that says the rule reports or warns must report every top-level statement. Setup is
-- not required to report: a `local` that creates an instance or gets a service, and a `task.desynchronize()` or
-- `task.synchronize()` that switches the phase the next lines run in.
local FOLDERS = { rules = "src/rules", optional_rules = "src/optional_rules" }

type Block = { lead: string, code: string, line: number }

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
		elseif line:sub(1, 3) == "```" then
			local first = i
			i += 1
			while i <= #lines and lines[i]:sub(1, 3) ~= "```" do
				i += 1
			end
			if section == "Example violations" and line == "```luau" then
				table.insert(blocks, {
					lead = lead,
					code = table.concat(lines, "\n", first + 1, i - 1) .. "\n",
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
	if lower:find("fine") or lower:find("instead") then
		return "none"
	elseif lower:find("report") or lower:find("warns") then
		return "reports"
	end
	return nil
end

-- Options a lead names as "With `name = value`".
local function optionsOf(lead: string): { [string]: unknown }
	local options: { [string]: unknown } = {}
	for name, value in lead:gmatch('`(%a+) = ([%w"]+)`') do
		options[name] = if value == "true" then true elseif value == "false" then false else tonumber(value) or value
	end
	return options
end

local function isSetup(stat: any): boolean
	if stat.tag == "expression" and stat.expression.tag == "call" then
		local func = stat.expression.func
		return func.tag == "indexname"
			and func.expression.tag == "global"
			and func.expression.name.text == "task"
			and (func.index.text == "desynchronize" or func.index.text == "synchronize")
	elseif stat.tag ~= "local" then
		return false
	end
	for _, value in stat.values do
		if value.tag ~= "call" or value.func.tag ~= "indexname" then
			return false
		end
		local func = value.func
		local name = func.index.text
		local isNew = name == "new" and func.expression.tag == "global" and func.expression.name.text == "Instance"
		if not isNew and name ~= "GetService" then
			return false
		end
	end
	return true
end

local function lineRange(stat: any): (number, number)
	local first, last = math.huge, 0
	local collect = visitor.create()
	collect.visitToken = function(token: any)
		first = math.min(first, token.location.beginLine)
		last = math.max(last, token.location.endLine)
		return true
	end
	visitor.visit(stat, collect)
	return first, last
end

test.suite("rule doc examples", function(suite)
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
					for _, stat in parser.parse(block.code).root.statements do
						if isSetup(stat) then
							continue
						end
						local first, last = lineRange(stat)
						local hit = false
						for _, v in found do
							if v.location.beginLine >= first and v.location.beginLine <= last then
								hit = true
							end
						end
						assert.eq(hit, true, `{at}: block line {first} is shown as a violation but is not reported`)
					end
				end
			end)
		end
	end
end)
