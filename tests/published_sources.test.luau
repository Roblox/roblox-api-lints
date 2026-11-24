--!strict
local fs = require("@std/fs")
local test = require("@std/test")

-- A file-level `--!strict` in a published module overrides the `nocheck` that consumers such as lua-apps set for
-- their packages, so `robloxdev-cli analyze` type-checks the rules and fails on lute's types.
local function strictFiles(directory: string, found: { string }, scanned: { number }): { string }
	for _, entry in fs.listDirectory(directory) do
		local child = `{directory}/{entry.name}`
		if entry.type == "dir" then
			strictFiles(child, found, scanned)
		elseif child:sub(-5) == ".luau" and child:sub(-10) ~= ".test.luau" then
			scanned[1] += 1
			local first = fs.readFileToString(child):match("^[^\r\n]*")
			if first == "--!strict" then
				table.insert(found, child)
			end
		end
	end
	return found
end

test.suite("published sources", function(suite)
	suite:case("no module under src starts with --!strict", function(assert)
		local scanned = { 0 }
		assert.eq(strictFiles("src", {}, scanned), {})
		-- A walk that finds nothing would pass for the wrong reason.
		assert.eq(scanned[1] > 20, true)
	end)
end)
