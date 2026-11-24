--!strict
local test = require("@std/test")

local servicesAtTop = require("@rules/services_at_top")

local helpers = require("./helpers")

local ON = { enabled = true }

local function check(src: string): { any }
	return helpers.violations(servicesAtTop, src, ON)
end

-- Applies the suggested fixes the way `lute lint --auto-fix` does: spans are 1-based lines and columns, applied from the
-- end of the file back so earlier spans stay valid.
local function applyFixes(src: string, found: { any }): string
	local starts = { 1 }
	for position in src:gmatch("()\n") do
		table.insert(starts, position + 1)
	end
	local function offset(line: number, column: number): number
		return starts[line] + column - 1
	end
	local edits = {}
	for _, v in found do
		if v.suggestedfix then
			local location = v.suggestedfix.location or v.location
			table.insert(edits, {
				from = offset(location.beginLine, location.beginColumn),
				to = offset(location.endLine, location.endColumn),
				text = v.suggestedfix.fix,
			})
		end
	end
	table.sort(edits, function(a, b)
		return a.from > b.from
	end)
	for i, edit in edits do
		if i > 1 and edit.to > edits[i - 1].from then
			error("two fixes overlap")
		end
		src = src:sub(1, edit.from - 1) .. edit.text .. src:sub(edit.to)
	end
	return src
end

local function fixed(src: string): string
	return applyFixes(src, check(src))
end

local function declaration(service: string): string
	return `local {service} = game:GetService("{service}")\n`
end

test.suite("services_at_top", function(suite)
	suite:case("is off unless options.enabled is true", function(assert)
		local src = declaration("Workspace") .. declaration("Players")
		assert.eq(#helpers.violations(servicesAtTop, src), 0)
		assert.eq(#helpers.violations(servicesAtTop, src, { enabled = true }), 1)
	end)

	suite:case("leaves a sorted block alone", function(assert)
		assert.eq(#check(declaration("Players") .. declaration("Workspace") .. "print(Players)\n"), 0)
		assert.eq(#check("local x = 1\n"), 0)
	end)

	suite:case("sorts a block by service name", function(assert)
		local found = check(declaration("Workspace") .. declaration("Players") .. declaration("Lighting"))
		assert.eq(#found, 1)
		assert.eq(found[1].severity, "info")
		assert.eq(found[1].lintname, "services_at_top")
		assert.neq(string.find(found[1].message, "Players is declared after Workspace", 1, true), nil)
		assert.eq(
			fixed(declaration("Workspace") .. declaration("Players") .. declaration("Lighting") .. "print(1)\n"),
			declaration("Lighting") .. declaration("Players") .. declaration("Workspace") .. "print(1)\n"
		)
	end)

	suite:case("sorts by the service, not by the local's name", function(assert)
		local src = 'local W = game:GetService("Workspace")\nlocal P = game:GetService("Players")\nprint(W, P)\n'
		assert.eq(fixed(src), 'local P = game:GetService("Players")\nlocal W = game:GetService("Workspace")\nprint(W, P)\n')
	end)

	suite:case("moves a comment above a line, and a trailing comment, with it", function(assert)
		local src = 'local B = game:GetService("Workspace") -- last\n-- the players\nlocal A = game:GetService("Players")\nprint(A, B)\n'
		assert.eq(
			fixed(src),
			'-- the players\nlocal A = game:GetService("Players")\nlocal B = game:GetService("Workspace") -- last\nprint(A, B)\n'
		)
	end)

	suite:case("keeps the file header where it is", function(assert)
		local src = '--!strict\n-- Header\n\nlocal B = game:GetService("Workspace")\nlocal A = game:GetService("Players")\nprint(A, B)\n'
		assert.eq(
			fixed(src),
			'--!strict\n-- Header\n\nlocal A = game:GetService("Players")\nlocal B = game:GetService("Workspace")\nprint(A, B)\n'
		)
		-- A `--!` directive stays on top even with no blank line below it.
		assert.eq(
			fixed('--!strict\nlocal B = game:GetService("Workspace")\nlocal A = game:GetService("Players")\nprint(A, B)\n'),
			'--!strict\nlocal A = game:GetService("Players")\nlocal B = game:GetService("Workspace")\nprint(A, B)\n'
		)
	end)

	suite:case("sorts blocks that a blank line separates on their own", function(assert)
		local src = declaration("Workspace") .. declaration("Players") .. "\n" .. declaration("RunService") .. declaration("Lighting")
		assert.eq(
			fixed(src),
			declaration("Players") .. declaration("Workspace") .. "\n" .. declaration("Lighting") .. declaration("RunService")
		)
		-- Each block that is out of order is reported.
		assert.eq(#check(src), 2)
	end)

	suite:case("leaves a block that ends the file without a line break alone", function(assert)
		assert.eq(#check('local B = game:GetService("Workspace")\nlocal A = game:GetService("Players")'), 0)
	end)

	suite:case("moves a late declaration to the top block", function(assert)
		local src = declaration("Players") .. "local t = 1\nprint(t)\n" .. declaration("Workspace") .. "print(Workspace)\n"
		local found = check(src)
		assert.eq(#found, 2)
		assert.neq(string.find(found[2].message, "declared after other code", 1, true), nil)
		assert.eq(fixed(src), declaration("Players") .. declaration("Workspace") .. "local t = 1\nprint(t)\nprint(Workspace)\n")
	end)

	suite:case("does not move a late declaration whose name is used before it", function(assert)
		local src = declaration("Players") .. "print(Workspace)\n" .. declaration("Workspace")
		local found = check(src)
		assert.eq(#found, 1)
		assert.eq(found[1].suggestedfix, nil)
		assert.eq(fixed(src), src)
	end)

	suite:case("replaces an inline use with the local at the top", function(assert)
		local src = declaration("Players") .. "local function f()\n\treturn game:GetService('Players'):GetPlayers()\nend\n"
		local found = check(src)
		assert.eq(#found, 1)
		assert.neq(string.find(found[1].message, "is used inline", 1, true), nil)
		assert.eq(fixed(src), declaration("Players") .. "local function f()\n\treturn Players:GetPlayers()\nend\n")
	end)

	suite:case("adds the local to the top block, in order, when the file has none for it", function(assert)
		local src = declaration("Workspace")
			.. "local function f()\n\treturn game:GetService('Players'):GetPlayers(), game:GetService('Players').LocalPlayer\nend\n"
		assert.eq(
			fixed(src),
			declaration("Players") .. declaration("Workspace") .. "local function f()\n\treturn Players:GetPlayers(), Players.LocalPlayer\nend\n"
		)
		-- The block edit is on a violation of its own, and every use has an edit.
		local found = check(src)
		assert.eq(#found, 3)
	end)

	suite:case("starts a block above the first statement, after the header, when there is none", function(assert)
		local src = '--!strict\n-- Header\n\nlocal Foo = require(script.Foo)\nlocal function f()\n\treturn game:GetService("TweenService"), game:GetService("RunService")\nend\n'
		assert.eq(
			fixed(src),
			'--!strict\n-- Header\n\n' .. declaration("RunService") .. declaration("TweenService") .. '\nlocal Foo = require(script.Foo)\nlocal function f()\n\treturn TweenService, RunService\nend\n'
		)
	end)

	suite:case("does not overlap when the first statement is the use", function(assert)
		local src = "game:GetService('Players').PlayerAdded:Connect(function() end)\nprint(1)\n"
		assert.eq(fixed(src), declaration("Players") .. "\nPlayers.PlayerAdded:Connect(function() end)\nprint(1)\n")
	end)

	suite:case("is stable: a fixed file reports nothing and a second fix changes nothing", function(assert)
		local sources = {
			declaration("Workspace") .. declaration("Players") .. "local t = 1\nprint(t)\n" .. declaration("RunService") .. "print(game:GetService('Lighting'))\n",
			"local function f()\n\treturn game:GetService('Players'), game:GetService('Workspace')\nend\n",
		}
		for _, src in sources do
			local once = fixed(src)
			assert.eq(#check(once), 0, once)
			assert.eq(fixed(once), once)
		end
	end)

	suite:case("leaves a call inside pcall or xpcall alone", function(assert)
		assert.eq(#check("local ok, s = pcall(function() return game:GetService('Players') end)\n"), 0)
		assert.eq(#check("local ok, s = xpcall(function() return game:GetService('Players') end, print)\n"), 0)
		assert.eq(#check("local ok, s = pcall(game.GetService, game, 'Players')\n"), 0)
	end)

	suite:case("leaves a service outside the standard list alone", function(assert)
		assert.eq(#check("local function f()\n\treturn game:GetService('FileSystemService')\nend\n"), 0)
		assert.eq(#check("local function f()\n\treturn game:GetService('CoreGui')\nend\n"), 0)
		assert.eq(#check(declaration("Players") .. "print(1)\n" .. "local x = game:GetService('CoreGui')\n"), 0)
	end)

	suite:case("sorts a block of any services, since sorting changes nothing about what runs", function(assert)
		local src = declaration("Workspace") .. declaration("FileSystemService") .. "print(1)\n"
		assert.eq(fixed(src), declaration("FileSystemService") .. declaration("Workspace") .. "print(1)\n")
	end)

	suite:case("reports without a fix when the service's name is already used for something else", function(assert)
		local src = "local function f(Players)\n\treturn game:GetService('Players'):GetPlayers(), Players\nend\n"
		local found = check(src)
		assert.eq(#found, 1)
		assert.eq(found[1].suggestedfix, nil)
		assert.eq(fixed(src), src)
	end)

	suite:case("reports without a fix a use that comes before the block it needs", function(assert)
		local src = "local n = #game:GetService('Players'):GetPlayers()\n" .. declaration("Players") .. "print(n)\n"
		local found = check(src)
		assert.eq(#found, 1)
		assert.eq(found[1].suggestedfix, nil)
		assert.eq(fixed(src), src)
	end)

	suite:case("leaves a local declared inside a function alone", function(assert)
		assert.eq(#check("local function f()\n\tlocal Players = game:GetService('Players')\n\treturn Players\nend\n"), 0)
	end)

	suite:case("leaves game.Players to service_via_dot", function(assert)
		assert.eq(#check("local p = game.Players\n"), 0)
	end)

	suite:case("keeps CRLF line breaks", function(assert)
		local src = 'local B = game:GetService("Workspace")\r\nlocal A = game:GetService("Players")\r\nprint(A, B)\r\n'
		assert.eq(fixed(src), 'local A = game:GetService("Players")\r\nlocal B = game:GetService("Workspace")\r\nprint(A, B)\r\n')
	end)
end)
