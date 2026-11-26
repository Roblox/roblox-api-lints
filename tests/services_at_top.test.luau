--!strict
local fs = require("@std/fs")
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
	-- At one position, an insertion goes in after the edit that replaces text there, as lute does.
	table.sort(edits, function(a, b)
		if a.from ~= b.from then
			return a.from > b.from
		end
		return a.to > b.to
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
			.. "local p = game:GetService('Players'):GetPlayers()\nprint(game:GetService('Players').LocalPlayer)\n"
		assert.eq(
			fixed(src),
			declaration("Players") .. declaration("Workspace") .. "local p = Players:GetPlayers()\nprint(Players.LocalPlayer)\n"
		)
		-- The block edit is on a violation of its own, and every use has an edit.
		local found = check(src)
		assert.eq(#found, 3)
	end)

	suite:case("starts a block above the first statement, after the header, when there is none", function(assert)
		local src = '--!strict\n-- Header\n\nlocal Foo = require(script.Foo)\nlocal a, b = game:GetService("TweenService"), game:GetService("RunService")\n'
		assert.eq(
			fixed(src),
			'--!strict\n-- Header\n\n' .. declaration("RunService") .. declaration("TweenService") .. '\nlocal Foo = require(script.Foo)\nlocal a, b = TweenService, RunService\n'
		)
	end)

	suite:case("a use in a function takes the name an unconditional use adds, even when it comes first", function(assert)
		local src = declaration("Workspace")
			.. "local function f()\n\treturn game:GetService('Players').LocalPlayer\nend\nprint(game:GetService('Players'))\n"
		assert.eq(
			fixed(src),
			declaration("Players") .. declaration("Workspace") .. "local function f()\n\treturn Players.LocalPlayer\nend\nprint(Players)\n"
		)
	end)

	suite:case("hoists only a call that runs on every load", function(assert)
		-- Each of these would run on every load once hoisted, but only sometimes as written.
		for _, body in {
			"local function f()\n\treturn game:GetService('Players')\nend\n",
			"if cond then\n\tprint(game:GetService('Players'))\nend\n",
			"for _ = 1, 3 do\n\tprint(game:GetService('Players'))\nend\n",
			"while cond do\n\tprint(game:GetService('Players'))\nend\n",
			"local x = cond and game:GetService('Players')\n",
			"local x = if cond then game:GetService('Players') else nil\n",
			"local x = cond or game:GetService('Players')\n",
			"if cond then\nelseif game:GetService('Players') then\nend\n",
			"if cond and game:GetService('Players') then\nend\n",
			"game.Loaded:Connect(function()\n\tprint(game:GetService('Players'))\nend)\n",
			"function M.f()\n\treturn game:GetService('Players')\nend\n",
		} do
			local src = declaration("Workspace") .. body
			assert.eq(#check(src), 0, body)
			assert.eq(fixed(src), src)
		end
		-- A plain `do` block always runs.
		local src = declaration("Workspace") .. "do\n\tprint(game:GetService('Players'))\nend\n"
		assert.eq(fixed(src), declaration("Players") .. declaration("Workspace") .. "do\n\tprint(Players)\nend\n")
	end)

	suite:case("hoists a call that runs once when its statement is reached", function(assert)
		local cases = {
			{
				"if game:GetService('RunService'):IsStudio() then\nend\n",
				declaration("RunService") .. declaration("Workspace") .. "if RunService:IsStudio() then\nend\n",
			},
			{
				"for _, p in game:GetService('Players'):GetPlayers() do\nend\n",
				declaration("Players") .. declaration("Workspace") .. "for _, p in Players:GetPlayers() do\nend\n",
			},
			{
				"for i = 1, #game:GetService('Players'):GetPlayers() do\nend\n",
				declaration("Players") .. declaration("Workspace") .. "for i = 1, #Players:GetPlayers() do\nend\n",
			},
			{
				"while game:GetService('RunService'):IsRunning() do\nend\n",
				declaration("RunService") .. declaration("Workspace") .. "while RunService:IsRunning() do\nend\n",
			},
			{
				"local x = game:GetService('Players') and cond\n",
				declaration("Players") .. declaration("Workspace") .. "local x = Players and cond\n",
			},
			{
				"local x = if game:GetService('RunService'):IsStudio() then 1 else 0\n",
				declaration("RunService") .. declaration("Workspace") .. "local x = if RunService:IsStudio() then 1 else 0\n",
			},
			{
				"repeat\n\tprint(game:GetService('Players'))\nuntil cond\n",
				declaration("Players") .. declaration("Workspace") .. "repeat\n\tprint(Players)\nuntil cond\n",
			},
			{
				"repeat\nuntil game:GetService('RunService'):IsRunning()\n",
				declaration("RunService") .. declaration("Workspace") .. "repeat\nuntil RunService:IsRunning()\n",
			},
		}
		for _, pair in cases do
			local src = declaration("Workspace") .. pair[1]
			assert.eq(fixed(src), pair[2], pair[1])
		end
	end)

	suite:case("does not hoist a GetService that only appears in a type", function(assert)
		for _, src in {
			"type Net = typeof(game:GetService('NetworkServer'))\n",
			"local x: typeof(game:GetService('NetworkServer')) = nil\n",
			"local function f(): typeof(game:GetService('Players'))\n\treturn nil\nend\n",
		} do
			assert.eq(#check(src), 0, src)
			assert.eq(fixed(src), src)
		end
		-- The call never runs, but an existing top local can still name it.
		local src = declaration("Players") .. "type P = typeof(game:GetService('Players'))\n"
		assert.eq(fixed(src), declaration("Players") .. "type P = typeof(Players)\n")
	end)

	suite:case("does not hoist past an earlier top-level return", function(assert)
		local src = declaration("Workspace") .. "if not ok then\n\treturn\nend\nprint(game:GetService('Players'))\n"
		-- It may not run at all, so it is neither moved nor reported.
		assert.eq(#check(src), 0)
		assert.eq(fixed(src), src)
		-- A late declaration after one is not reported: the advice would move it above the guard.
		local late = declaration("RunService") .. "if not RunService:IsServer() then\n\treturn\nend\n" .. declaration("NetworkServer")
		assert.eq(#check(late), 0)
		assert.eq(fixed(late), late)
		-- Code before the return, and the return itself, always run.
		local before = declaration("Workspace") .. "print(game:GetService('Players'))\nreturn\n"
		assert.eq(fixed(before), declaration("Players") .. declaration("Workspace") .. "print(Players)\nreturn\n")
		local value = declaration("Workspace") .. "return game:GetService('Players')\n"
		assert.eq(fixed(value), declaration("Players") .. declaration("Workspace") .. "return Players\n")
	end)

	suite:case("a return inside a function does not stop the hoist", function(assert)
		local src = declaration("Workspace") .. "local function f()\n\treturn 1\nend\nprint(game:GetService('Players'))\n"
		assert.eq(fixed(src), declaration("Players") .. declaration("Workspace") .. "local function f()\n\treturn 1\nend\nprint(Players)\n")
		local method = declaration("Workspace") .. "function M.f()\n\treturn 1\nend\nprint(game:GetService('Players'))\n"
		assert.eq(fixed(method), declaration("Players") .. declaration("Workspace") .. "function M.f()\n\treturn 1\nend\nprint(Players)\n")
	end)

	suite:case("does not overlap when the first statement is the use", function(assert)
		local src = "game:GetService('Players').PlayerAdded:Connect(function() end)\nprint(1)\n"
		assert.eq(fixed(src), declaration("Players") .. "\nPlayers.PlayerAdded:Connect(function() end)\nprint(1)\n")
	end)

	suite:case("is stable: a fixed file reports nothing and a second fix changes nothing", function(assert)
		local sources = {
			declaration("Workspace") .. declaration("Players") .. "local t = 1\nprint(t)\n" .. declaration("RunService") .. "print(game:GetService('Lighting'))\n",
			"local a, b = game:GetService('Players'), game:GetService('Workspace')\n",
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

	suite:case("moves any service an unconditional top-level call asks for, and leaves a conditional one alone", function(assert)
		assert.eq(#check("local function f()\n\treturn game:GetService('FileSystemService')\nend\n"), 0)
		assert.eq(#check("local function f()\n\treturn game:GetService('NetworkServer')\nend\n"), 0)
		assert.eq(
			fixed(declaration("Players") .. "print(1)\n" .. "local x = game:GetService('CoreGui')\n"),
			"local x = game:GetService('CoreGui')\n" .. declaration("Players") .. "print(1)\n"
		)
		assert.eq(fixed("local n = game:GetService('CoreGui'):Foo()\n"), declaration("CoreGui") .. "\nlocal n = CoreGui:Foo()\n")
		-- A name that is not a class is reported but never rewritten: invalid_class_name fixes it in place.
		local unknown = check("local n = game:GetService('FileSystemService'):Foo()\n")
		assert.eq(#unknown, 1)
		assert.eq(unknown[1].suggestedfix, nil)
		-- A class that is not a service is the same: invalid_class_name rewrites the string in place.
		local classOnly = check("print(game:GetService('Player').Name)\n")
		assert.eq(#classOnly, 1)
		assert.eq(classOnly[1].suggestedfix, nil)
		local lateClass = check("print(1)\nlocal P = game:GetService('Player')\n")
		assert.eq(lateClass[1].suggestedfix, nil)
		assert.eq(fixed("print(game:GetService('Player').Name)\n"), "print(game:GetService('Player').Name)\n")
	end)

	suite:case("sorts a block of any services, since sorting changes nothing about what runs", function(assert)
		local src = declaration("Workspace") .. declaration("CoreGui") .. "print(1)\n"
		assert.eq(fixed(src), declaration("CoreGui") .. declaration("Workspace") .. "print(1)\n")
	end)

	suite:case("reports without a fix a block that another rule's fix would overlap", function(assert)
		-- deprecated_api fixes `getService`, and invalid_class_name a misspelled service.
		for _, src in {
			'local Workspace = game:getService("Workspace")\n' .. declaration("Players") .. "print(1)\n",
			declaration("Workspace") .. 'local Players = game:GetService("Plyers")\nprint(1)\n',
		} do
			local found = check(src)
			assert.eq(#found, 1)
			assert.eq(found[1].suggestedfix, nil)
		end
		assert.eq(check("print(game:getService('Players'))\n")[1].suggestedfix, nil)
	end)

	suite:case("reports without a fix a block that reuses a local name for two services", function(assert)
		local src = 'local S = game:GetService("Workspace")\nlocal S = game:GetService("Players")\nprint(S)\n'
		local found = check(src)
		assert.eq(#found, 1)
		assert.eq(found[1].suggestedfix, nil)
	end)

	suite:case("reports without a fix when the service's name is already used for something else", function(assert)
		local src = "local function f(Players)\n\treturn Players\nend\nprint(game:GetService('Players'):GetPlayers())\n"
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

	suite:case("reports without a fix a use above the block that would get a new local", function(assert)
		local src = "local player = game:GetService('Players').LocalPlayer\n" .. declaration("RunService") .. "print(player, RunService)\n"
		local found = check(src)
		assert.eq(#found, 1)
		assert.eq(found[1].suggestedfix, nil)
		assert.eq(fixed(src), src)
		-- A use below the block still gets the local, and the one above is left as it is.
		local both = src .. "print(game:GetService('Players'))\n"
		assert.eq(
			fixed(both),
			"local player = game:GetService('Players').LocalPlayer\n"
				.. declaration("Players")
				.. declaration("RunService")
				.. "print(player, RunService)\nprint(Players)\n"
		)
	end)

	suite:case("does not move a late declaration whose name is used between the block and it", function(assert)
		-- `Workspace` in the top local means the global; moving the declaration above it would change that.
		local src = declaration("RunService") .. "local n = Workspace\nprint(n)\n" .. declaration("Workspace")
		local found = check(src)
		assert.eq(#found, 1)
		assert.eq(found[1].suggestedfix, nil)
		local redeclared = "local value = 1\n"
			.. declaration("RunService")
			.. "local n = value + 1\nprint(n)\nlocal value = game:GetService('Players')\nprint(value)\n"
		assert.eq(fixed(redeclared), redeclared)
	end)

	suite:case("leaves the blank lines above a moved late declaration", function(assert)
		local src = declaration("Players") .. "doStuff()\n\n-- Input handling\n" .. declaration("UserInputService") .. "print(UserInputService)\n"
		assert.eq(
			fixed(src),
			declaration("Players") .. "-- Input handling\n" .. declaration("UserInputService") .. "doStuff()\n\nprint(UserInputService)\n"
		)
	end)

	suite:case("reports without a fix a GetService call that is a statement of its own", function(assert)
		local src = declaration("Players") .. "game:GetService('Chat')\nprint(Players)\n"
		local found = check(src)
		assert.eq(#found, 1)
		assert.eq(found[1].suggestedfix, nil)
		assert.eq(fixed(src), src)
		local first = "game:GetService('Chat')\nprint(1)\n"
		assert.eq(fixed(first), first)
	end)

	suite:case("does not rewrite a use to a name that is rebound or reassigned", function(assert)
		local shadowed = 'local RS = game:GetService("ReplicatedStorage")\nlocal function f()\n\tlocal RS = game:GetService("RunService")\n\treturn game:GetService("ReplicatedStorage"):WaitForChild("Remotes"), RS\nend\n'
		assert.eq(fixed(shadowed), shadowed)
		local parameter = declaration("Players") .. "local function f(Players)\n\treturn game:GetService('Players'), Players\nend\n"
		assert.eq(fixed(parameter), parameter)
		local reassigned = declaration("Players") .. "Players = nil\nprint(game:GetService('Players'):GetPlayers())\n"
		assert.eq(fixed(reassigned), reassigned)
		-- A late declaration whose name is bound elsewhere is not moved either.
		local late = declaration("Players") .. "local function g(Workspace) return Workspace end\n" .. declaration("Workspace")
		assert.eq(fixed(late), late)
	end)

	suite:case("inserts a new block without rewriting the first statement", function(assert)
		local src = "local x = game.Players\nprint(game:GetService('RunService'))\n"
		local found = check(src)
		for _, v in found do
			local location = v.suggestedfix and v.suggestedfix.location
			if location and v.suggestedfix.fix:find("local RunService", 1, true) then
				assert.eq(location.beginLine, location.endLine)
				assert.eq(location.beginColumn, location.endColumn)
			end
		end
	end)

	suite:case("its fixes do not overlap the fixes of every other rule", function(assert)
		local rules = {}
		for _, file in fs.listDirectory("src/rules") do
			if file.name:match("%.luau$") then
				table.insert(rules, require(`@rules/{file.name:gsub("%.luau$", "")}`) :: any)
			end
		end
		local function fixedByAll(src: string): string
			local found = {}
			for _, rule in rules do
				local options = if rule.name == "services_at_top" then ON else {}
				for _, v in helpers.violations(rule, src, options) do
					table.insert(found, v)
				end
			end
			return applyFixes(src, found)
		end
		local sources = {
			["print(game.Players, game:GetService('RunService'))\n"] = declaration("RunService")
				.. "\nprint(game:GetService(\"Players\"), RunService)\n",
			["print(game:GetService('players').Name)\n"] = "print(game:GetService('Players').Name)\n",
			["print(1)\nlocal P = game:GetService('players')\n"] = "print(1)\nlocal P = game:GetService('Players')\n",
			["local Workspace = game:getService('Workspace')\n" .. declaration("Players") .. "print(Players, Workspace, game:getService('Players'))\n"] = "local Workspace = game:GetService('Workspace')\n"
				.. declaration("Players")
				.. "print(Players, Workspace, game:GetService('Players'))\n",
		}
		for src, expected in sources do
			assert.eq(fixedByAll(src), expected)
		end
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
