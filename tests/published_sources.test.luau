--!strict
local fs = require("@std/fs")
local test = require("@std/test")

-- A `--!strict` or `--!nonstrict` hot comment in a published module overrides the `nocheck` that consumers such as
-- projects that type-check dependencies by default set for their packages, so the type checker checks the rules and fails on lute's types. Luau
-- reads a mode comment anywhere in the header, before the first token, so a doc comment above it does not hide it.

-- The type-checking mode a header asks for (`strict`, `nonstrict`), or nil.
local function checkedMode(source: string): string?
	local inBlock = false
	for line in source:gmatch("[^\r\n]*") do
		if inBlock then
			if line:find("%]=*%]") then
				inBlock = false
			end
		elseif line:match("^%s*$") then
			continue
		elseif line:match("^%-%-%[=*%[") then
			inBlock = not line:find("%]=*%]")
		elseif line:match("^%-%-") then
			local mode = line:match("^%-%-!%s*(%a+)")
			if mode == "strict" or mode == "nonstrict" then
				return mode
			end
		else
			return nil
		end
	end
	return nil
end

local function checkedFiles(directory: string, found: { string }, scanned: { number }): { string }
	for _, entry in fs.listDirectory(directory) do
		local child = `{directory}/{entry.name}`
		if entry.type == "dir" then
			checkedFiles(child, found, scanned)
		elseif child:sub(-5) == ".luau" and child:sub(-10) ~= ".test.luau" then
			scanned[1] += 1
			if checkedMode(fs.readFileToString(child)) then
				table.insert(found, child)
			end
		end
	end
	return found
end

test.suite("published sources", function(suite)
	suite:case("no module under src asks for type checking", function(assert)
		local scanned = { 0 }
		assert.eq(checkedFiles("src", {}, scanned), {})
		-- A walk that finds nothing would pass for the wrong reason.
		assert.eq(scanned[1] > 20, true)
	end)

	suite:case("finds a mode comment on the first line or below a doc comment", function(assert)
		assert.eq(checkedMode("--!strict\nlocal x = 1"), "strict")
		assert.eq(checkedMode("-- Rule docs.\n--\n--!strict\n\nlocal x = 1"), "strict")
		assert.eq(checkedMode("--!nonstrict\nlocal x = 1"), "nonstrict")
		assert.eq(checkedMode("--[[\n  Docs.\n]]\n--!strict\nlocal x = 1"), "strict")
		assert.eq(checkedMode("--[[ one line ]]\n-- more\n--!strict\nreturn 1"), "strict")
	end)

	suite:case("leaves nocheck, other hot comments and code alone", function(assert)
		assert.eq(checkedMode("--!nocheck\nlocal x = 1"), nil)
		assert.eq(checkedMode("-- Docs.\n--!nocheck\nreturn 1"), nil)
		assert.eq(checkedMode("--!native\nreturn 1"), nil)
		-- After the first token it is an ordinary comment.
		assert.eq(checkedMode("local x = 1\n--!strict"), nil)
		assert.eq(checkedMode("--[[\n--!strict\n]]\nreturn 1"), nil)
	end)
end)
