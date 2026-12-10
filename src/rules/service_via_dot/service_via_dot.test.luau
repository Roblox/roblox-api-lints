--!strict
local test = require("@std/test")

local serviceViaDot = require("@rules/service_via_dot")

local helpers = require("@tests/helpers")
local violations = helpers.violations

-- Applies the first violation's fix to a one-line source, as `lute lint --auto-fix` would.
local function fixed(src: string): string
	local found = violations(serviceViaDot, src)
	local fix = found[1].suggestedfix
	return src:sub(1, fix.location.beginColumn - 1) .. fix.fix .. src:sub(fix.location.endColumn)
end

test.suite("service_via_dot", function(suite)
	suite:case("reports a service read as a child of game", function(assert)
		assert.eq(#violations(serviceViaDot, "local p = game.Players"), 1)
		assert.eq(#violations(serviceViaDot, "local w = game.Lighting"), 1)
		assert.eq(#violations(serviceViaDot, "local r = game.ReplicatedStorage"), 1)
		assert.eq(#violations(serviceViaDot, "local t = game.TweenService"), 1)
	end)

	suite:case("is an info hint with the service named and a docs link", function(assert)
		local found = violations(serviceViaDot, "local p = game.Players")
		assert.eq(found[1].severity, "info")
		assert.eq(found[1].lintname, "service_via_dot")
		assert.neq(string.find(found[1].message, 'game:GetService("Players")', 1, true), nil)
		assert.neq(found[1].target, nil)
	end)

	suite:case("fixes to the GetService call", function(assert)
		assert.eq(helpers.fixes(serviceViaDot, "local p = game.Players"), { 'game:GetService("Players")' })
		assert.eq(fixed("local p = game.Players"), 'local p = game:GetService("Players")')
		assert.eq(fixed("local p = game.Players.LocalPlayer"), 'local p = game:GetService("Players").LocalPlayer')
		assert.eq(fixed("game.Lighting.Gravity = 5"), 'game:GetService("Lighting").Gravity = 5')
		assert.eq(fixed("game.Players.PlayerAdded:Connect(f)"), 'game:GetService("Players").PlayerAdded:Connect(f)')
	end)

	suite:case("reports each service in an expression", function(assert)
		assert.eq(#violations(serviceViaDot, "local _ = game.Players.LocalPlayer.Name .. game.Lighting.Name"), 2)
		assert.eq(#violations(serviceViaDot, "game.Lighting.Gravity = 5"), 1)
		assert.eq(#violations(serviceViaDot, "game.Lighting.Gravity += 5"), 1)
	end)

	suite:case("leaves a service that DataModel has as a real property", function(assert)
		-- Workspace and RunService are read-only properties of DataModel, not child lookups.
		assert.eq(#violations(serviceViaDot, "local w = game.Workspace"), 0)
		assert.eq(#violations(serviceViaDot, "local c = game.Workspace.CurrentCamera"), 0)
		assert.eq(#violations(serviceViaDot, "local r = game.RunService"), 0)
		assert.eq(#violations(serviceViaDot, "local w = game.Workspace\nlocal p = game.Players"), 1)
	end)

	suite:case("allow lists services to leave alone", function(assert)
		local function count(src: string, allow: { string }): number
			return #violations(serviceViaDot, src, { allow = allow })
		end
		assert.eq(count("local p = game.Players", {}), 1)
		assert.eq(count("local p = game.Players", { "Players" }), 0)
		assert.eq(count("local l = game.Lighting", { "Players" }), 1)
		assert.eq(count("local l = game.Lighting\nlocal p = game.Players", { "Lighting", "Players" }), 0)
		-- Something that is not a list of names is ignored.
		assert.eq(#violations(serviceViaDot, "local p = game.Players", { allow = "Players" }), 1)
		assert.eq(#violations(serviceViaDot, "local p = game.Players", { allow = 5 }), 1)
	end)

	suite:case("says the lookup errors, not that it is nil", function(assert)
		local found = violations(serviceViaDot, "local p = game.TweenService")
		assert.neq(string.find(found[1].message, "errors if the service has not been created yet", 1, true), nil)
		assert.eq(string.find(found[1].message, "is nil", 1, true), nil)
	end)

	suite:case("leaves a name in a function statement, where the fix would not parse", function(assert)
		assert.eq(#violations(serviceViaDot, "function game.ReplicatedStorage.Remote.OnServerInvoke(player) end"), 0)
		assert.eq(#violations(serviceViaDot, "function game.Players.Handler:method() end"), 0)
		assert.eq(#violations(serviceViaDot, "function game.Players:method() end"), 0)
		-- A read inside the body is still a read.
		assert.eq(#violations(serviceViaDot, "function handler() return game.Players end"), 1)
		assert.eq(#violations(serviceViaDot, "function M.run() return game.Players end"), 1)
	end)

	suite:case("leaves a read in a parallel phase, where GetService is not safe", function(assert)
		assert.eq(#violations(serviceViaDot, "task.desynchronize()\nlocal p = game.Players"), 0)
		assert.eq(#violations(serviceViaDot, "task.desynchronize()\nlocal p = game.Players.LocalPlayer"), 0)
		-- The same for a name written as an index.
		assert.eq(#violations(serviceViaDot, 'task.desynchronize()\nlocal p = game["Players"]'), 0)
		assert.eq(
			#violations(
				serviceViaDot,
				"game:GetService('RunService').Heartbeat:ConnectParallel(function()\nlocal p = game['Players']\nend)"
			),
			0
		)
		assert.eq(#violations(serviceViaDot, 'local p = game["Players"]\ntask.desynchronize()'), 1)
		assert.eq(
			#violations(
				serviceViaDot,
				"game:GetService('RunService').Heartbeat:ConnectParallel(function()\nlocal p = game.Players\nend)"
			),
			0
		)
		assert.eq(
			#violations(serviceViaDot, "script:BindToMessageParallel('m', function()\nlocal p = game.Players\nend)"),
			0
		)
	end)

	suite:case("still reports a read outside the parallel phase", function(assert)
		assert.eq(#violations(serviceViaDot, "local p = game.Players\ntask.desynchronize()"), 1)
		assert.eq(#violations(serviceViaDot, "task.desynchronize()\ntask.synchronize()\nlocal p = game.Players"), 1)
		-- A function written in the phase runs later, in an unknown phase.
		assert.eq(#violations(serviceViaDot, "task.desynchronize()\nlocal f = function() return game.Players end"), 1)
		assert.eq(
			#violations(
				serviceViaDot,
				"game:GetService('RunService').Heartbeat:Connect(function()\nlocal p = game.Players\nend)"
			),
			1
		)
	end)

	suite:case("leaves GetService", function(assert)
		assert.eq(#violations(serviceViaDot, 'local p = game:GetService("Players")'), 0)
		assert.eq(#violations(serviceViaDot, 'local p = game:FindService("Players")'), 0)
	end)

	suite:case("leaves a name that is not a service class", function(assert)
		assert.eq(#violations(serviceViaDot, "local _ = game.Foo"), 0)
		assert.eq(#violations(serviceViaDot, "local _ = game.Name"), 0)
		assert.eq(#violations(serviceViaDot, "local _ = game.PlaceId"), 0)
		-- A class that is not a service.
		assert.eq(#violations(serviceViaDot, "local _ = game.Part"), 0)
		-- The class name is case sensitive.
		assert.eq(#violations(serviceViaDot, "local _ = game.players"), 0)
	end)

	suite:case("leaves a receiver that is not the bare game global", function(assert)
		assert.eq(#violations(serviceViaDot, "local _ = workspace.Players"), 0)
		-- A local that may not hold the DataModel when it is read.
		assert.eq(#violations(serviceViaDot, "local g = game\ng = other\nlocal _ = g.Players"), 0)
		assert.eq(#violations(serviceViaDot, "local function f(g) return g.Players end"), 0)
		assert.eq(#violations(serviceViaDot, "local _ = game[name]"), 0)
		assert.eq(#violations(serviceViaDot, "local _ = other.Players"), 0)
		assert.eq(#violations(serviceViaDot, "local _ = game.Parent.Players"), 0)
	end)

	suite:case("reports a name written as an index, and fixes it", function(assert)
		local found = violations(serviceViaDot, 'local _ = game["Players"]')
		assert.eq(#found, 1)
		assert.neq(string.find(found[1].message, 'game["Players"] looks up a child', 1, true), nil)
		assert.eq(fixed('local _ = game["Players"].LocalPlayer'), 'local _ = game:GetService("Players").LocalPlayer')
		assert.eq(#violations(serviceViaDot, "local _ = game['Lighting']"), 1)
		-- A real property, a write and a name that is not a service are left alone, as with `.`.
		assert.eq(#violations(serviceViaDot, 'local _ = game["Workspace"]'), 0)
		assert.eq(#violations(serviceViaDot, 'game["Players"] = 1'), 0)
		assert.eq(#violations(serviceViaDot, 'local _ = game["Foo"]'), 0)
	end)

	suite:case("reports a DataModel held in a never-reassigned local, and fixes it on that local", function(assert)
		local found = violations(serviceViaDot, "local DataModel = game\nlocal _ = DataModel.Players")
		assert.eq(#found, 1)
		assert.neq(string.find(found[1].message, 'Use DataModel:GetService("Players")', 1, true), nil)
		assert.eq(
			helpers.fixes(serviceViaDot, "local DataModel = game\nlocal _ = DataModel.Players"),
			{ 'DataModel:GetService("Players")' }
		)
		assert.eq(#violations(serviceViaDot, "local a = game\nlocal b = a\nlocal _ = b.Players"), 1)
		assert.eq(#violations(serviceViaDot, "local g = (game)\nlocal _ = g.Players"), 1)
	end)

	suite:case("reports a read with a comment inside it, with no fix", function(assert)
		assert.eq(helpers.fixes(serviceViaDot, 'local _ = game[--[[why]] "Players"]'), { "<none>" })
		assert.eq(helpers.fixes(serviceViaDot, "local _ = (game -- note\n:: any).CoreGui"), { "<none>" })
		assert.eq(helpers.fixes(serviceViaDot, "local _ = game. --[[x]] Players"), { "<none>" })
		-- A comment before or after the read is outside what the fix replaces.
		assert.eq(helpers.fixes(serviceViaDot, 'local _ = game["Players"] -- after'), { 'game:GetService("Players")' })
		assert.eq(helpers.fixes(serviceViaDot, "local _ = --[[before]] game.Players"), { 'game:GetService("Players")' })
	end)

	suite:case("reports a service read off a parenthesized game", function(assert)
		assert.eq(#violations(serviceViaDot, "local _ = (game).Players"), 1)
		assert.eq(fixed("local _ = (game).Players"), 'local _ = game:GetService("Players")')
		-- A cast to `any` stays on the result, so strict code that reads unlisted children still type-checks.
		assert.eq(
			fixed("local _ = (game :: any).CoreGui.RobloxGui"),
			'local _ = (game:GetService("CoreGui") :: any).RobloxGui'
		)
		assert.eq(fixed("local _ = ((game) :: any).CoreGui"), 'local _ = (game:GetService("CoreGui") :: any)')
		-- Any other cast is reported with no fix.
		assert.eq(#violations(serviceViaDot, "local _ = (game :: DataModel).Players"), 1)
		-- An alias whose own type has no `GetService` gets no fix, wherever the cast or annotation is.
		assert.eq(
			helpers.fixes(serviceViaDot, "local dm = game :: Instance\nlocal _ = (dm :: any).Players"),
			{ "<none>" }
		)
		assert.eq(helpers.fixes(serviceViaDot, "local dm: Instance = game\nlocal _ = dm.Players"), { "<none>" })
		assert.eq(
			helpers.fixes(serviceViaDot, "local a: Instance = game\nlocal b = a\nlocal _ = b.Players"),
			{ "<none>" }
		)
		assert.eq(
			helpers.fixes(serviceViaDot, "local dm = game :: any\nlocal _ = dm.Players"),
			{ 'dm:GetService("Players")' }
		)
		assert.eq(
			helpers.fixes(serviceViaDot, "local dm: DataModel = game\nlocal _ = dm.Players"),
			{ 'dm:GetService("Players")' }
		)
		assert.eq(helpers.fixes(serviceViaDot, "local _ = (game :: DataModel).Players"), { "<none>" })
		assert.eq(helpers.fixes(serviceViaDot, "local _ = (game :: typeof(game)).Players"), { "<none>" })
	end)

	suite:case("leaves a write, where the fix would not be valid code", function(assert)
		assert.eq(#violations(serviceViaDot, "game.Players = 1"), 0)
		assert.eq(#violations(serviceViaDot, "game.Players += 1"), 0)
		assert.eq(#violations(serviceViaDot, "function game.Players() end"), 0)
	end)
end)
