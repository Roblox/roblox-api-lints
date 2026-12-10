--!strict
local test = require("@std/test")

local fs = require("@std/fs")

-- Every rule is a folder in src/rules or src/optional_rules, with its code in init.luau, its page in <name>.md and its
-- tests in <name>.test.luau. lute loads a folder with an init.luau as one rule, so nothing else may sit next to it.
local FOLDERS = { "src/rules", "src/optional_rules" }

test.suite("every rule", function(suite)
	local count = 0
	for _, dir in FOLDERS do
		for _, entry in fs.listDirectory(dir) do
			local folder = `{dir}/{entry.name}`
			count += 1
			suite:case(`{folder} has init.luau, its page and its test`, function(assert)
				assert.eq(entry.type, "dir", `{folder} is a loose file; a rule is a folder`)
				assert.eq(fs.exists(`{folder}/init.luau`), true, `{folder} has no init.luau`)
				assert.eq(fs.exists(`{folder}/{entry.name}.md`), true, `{folder} has no {entry.name}.md`)
				assert.eq(fs.exists(`{folder}/{entry.name}.test.luau`), true, `{folder} has no {entry.name}.test.luau`)
			end)
		end
	end

	suite:case("discovers rules in src/rules and src/optional_rules", function(assert)
		-- A walk that finds nothing would pass for the wrong reason.
		assert.eq(count > 20, true)
	end)
end)
