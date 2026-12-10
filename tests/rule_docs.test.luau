--!strict
local fs = require("@std/fs")
local test = require("@std/test")

-- A rule is documented by `<folder>/<name>.md` next to `<folder>/<name>.luau`, listed in mkdocs.yml, in the layout of
-- lute's own rule pages (docs/cli/lint in luau-lang/lute).
local FOLDERS = { rules = "src/rules", optional_rules = "src/optional_rules" }
local SEVERITIES = { error = true, warning = true, info = true }

-- Sections in the order a page may have them. The first two are required.
local SECTIONS = { "Why this is discouraged", "Example violations", "Not reported", "Autofix", "Options" }
local REQUIRED = 2

local function readLines(file: string): { string }
	local lines = {}
	for line in fs.readFileToString(file):gmatch("([^\n]*)\n?") do
		table.insert(lines, line)
	end
	return lines
end

local function ruleFolders(): { [string]: string }
	local folders = {}
	for folder, dir in FOLDERS do
		for _, file in fs.listDirectory(dir) do
			if file.name:match("%.luau$") then
				folders[(file.name:gsub("%.luau$", ""))] = folder
			end
		end
	end
	return folders
end

-- A rule's code with its comments removed, so a header that talks about options or fixes does not count as using them.
local function code(folder: string, name: string): string
	local kept = {}
	for _, line in readLines(`{FOLDERS[folder]}/{name}.luau`) do
		if not line:match("^%s*%-%-") then
			table.insert(kept, line)
		end
	end
	return table.concat(kept, "\n")
end

local function sectionsOf(lines: { string }): { string }
	local names = {}
	local inFence = false
	for _, line in lines do
		if line:sub(1, 3) == "```" then
			inFence = not inFence
		elseif not inFence and line:sub(1, 3) == "## " then
			table.insert(names, line:sub(4))
		end
	end
	return names
end

test.suite("rule docs", function(suite)
	suite:case("every rule has a page, and every page is a rule", function(assert)
		local folders = ruleFolders()
		local pages: { [string]: string } = {}
		for folder, dir in FOLDERS do
			for _, file in fs.listDirectory(dir) do
				if file.name:match("%.md$") then
					pages[(file.name:gsub("%.md$", ""))] = folder
				end
			end
		end
		for name, folder in folders do
			assert.eq(pages[name], folder, `{name} has no page in {FOLDERS[folder]}`)
		end
		for name, folder in pages do
			assert.eq(folders[name], folder, `{FOLDERS[folder]}/{name}.md is not a rule`)
		end
	end)

	suite:case("every page has the same layout", function(assert)
		for name, folder in ruleFolders() do
			local lines = readLines(`{FOLDERS[folder]}/{name}.md`)

			assert.eq(lines[1], `# {name}`, `{name}: the first line is the rule name as a heading, with no frontmatter`)
			assert.eq(lines[2], "", `{name}: a blank line follows the heading`)
			assert.eq(
				lines[3]:match("^This lint rule checks .+%.$") ~= nil,
				true,
				`{name}: line 3 is one sentence that starts "This lint rule checks"`
			)

			assert.eq(lines[5], "| Severity | Default |", `{name}: the facts table follows the summary`)
			assert.eq(lines[6], "|---|---|", `{name}: the facts table has two columns`)
			local severities, default = (lines[7] or ""):match("^| ([%a, ]+) | (%a+) |$")
			assert.neq(severities, nil, `{name}: the facts row is "| severity | on or off |"`)
			for severity in (severities or ""):gmatch("[^, ]+") do
				assert.eq(SEVERITIES[severity], true, `{name}: {severity} is not a severity`)
			end
			assert.eq(default, if folder == "rules" then "on" else "off", `{name}: Default must match its folder`)

			local sections = sectionsOf(lines)
			local last = 0
			for _, section in sections do
				local position = table.find(SECTIONS, section)
				assert.neq(position, nil, `{name}: "{section}" is not a section`)
				assert.eq(position :: number > last, true, `{name}: "{section}" is out of order or repeated`)
				last = position :: number
			end
			for i = 1, REQUIRED do
				assert.neq(table.find(sections, SECTIONS[i]), nil, `{name}: missing "## {SECTIONS[i]}"`)
			end

			local fences = 0
			for _, line in lines do
				if line:sub(1, 3) == "```" then
					fences += 1
				end
			end
			assert.eq(fences % 2, 0, `{name}: a code fence is not closed`)
			assert.neq(table.concat(lines, "\n"):find("```luau\n", 1, true), nil, `{name}: needs a luau example`)
		end
	end)

	suite:case("Autofix and Options sections match what the rule's code does", function(assert)
		for name, folder in ruleFolders() do
			local sections = sectionsOf(readLines(`{FOLDERS[folder]}/{name}.md`))
			local source = code(folder, name)
			assert.eq(
				table.find(sections, "Autofix") ~= nil,
				source:find("%f[%a]fix%f[%A]") ~= nil,
				`{name}: has an Autofix section only if the rule offers a fix`
			)
			assert.eq(
				table.find(sections, "Options") ~= nil,
				source:find("options%.") ~= nil,
				`{name}: has an Options section only if the rule reads options`
			)
		end
	end)

	suite:case("mkdocs.yml lists every page once", function(assert)
		local listed: { [string]: number } = {}
		local inNav = false
		for _, line in readLines("mkdocs.yml") do
			if line:match("^%s*#") then
				continue
			end
			if line:match("^nav:%s*$") then
				inNav = true
			elseif inNav and line:match("^%S") then
				inNav = false
			elseif inNav then
				local name = line:match("rules/([%w_]+)%.md%s*$")
				if name then
					listed[name] = (listed[name] or 0) + 1
				end
			end
		end
		for name in ruleFolders() do
			assert.eq(listed[name], 1, `{name} must be in the nav of mkdocs.yml exactly once`)
		end
		for name in listed do
			assert.neq(ruleFolders()[name], nil, `mkdocs.yml lists {name}, which is not a rule`)
		end
	end)
end)
