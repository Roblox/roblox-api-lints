--!strict
local test = require("@std/test")

local restrictedSecurity = require("@rules/restricted_security")

local helpers = require("@tests/helpers")
local violations = helpers.violations

-- Selection:Get needs PluginSecurity, so a game script is not allowed it.
local SELECTION = "game:GetService('Selection')"

test.suite("restricted_security", function(suite)
	suite:case("reports a restricted call outside a pcall", function(assert)
		assert.eq(#violations(restrictedSecurity, `local _ = {SELECTION}:Get()`), 1)
	end)

	suite:case("skips a call in the function passed to pcall", function(assert)
		assert.eq(#violations(restrictedSecurity, `local ok = pcall(function()\n\treturn {SELECTION}:Get()\nend)`), 0)
	end)

	suite:case("skips a member passed to pcall as the function", function(assert)
		assert.eq(#violations(restrictedSecurity, `local ok = pcall({SELECTION}.Get, {SELECTION})`), 0)
	end)

	suite:case("guards xpcall the same way, but not its handler", function(assert)
		local body = `local ok = xpcall(function()\n\treturn {SELECTION}:Get()\nend, print)`
		assert.eq(#violations(restrictedSecurity, body), 0)
		assert.eq(#violations(restrictedSecurity, `local ok = xpcall({SELECTION}.Get, print, {SELECTION})`), 0)
		local handler = `local ok = xpcall(function() end, function()\n\treturn {SELECTION}:Get()\nend)`
		assert.eq(#violations(restrictedSecurity, handler), 1)
	end)

	suite:case("still reports a restricted call next to a pcall", function(assert)
		local beside = `pcall(function() end)\nlocal _ = {SELECTION}:Get()`
		assert.eq(#violations(restrictedSecurity, beside), 1)
		local mixed = `pcall(function()\n\t{SELECTION}:Get()\nend)\n{SELECTION}:Get()`
		assert.eq(#violations(restrictedSecurity, mixed), 1)
	end)

	suite:case("still reports a call in the arguments of a pcall that is not the guarded function", function(assert)
		assert.eq(#violations(restrictedSecurity, `pcall(print, {SELECTION}:Get())`), 1)
	end)

	suite:case("reports a call in a function that the pcall body only defines", function(assert)
		local defined = `pcall(function()\n\tlocal function later()\n\t\treturn {SELECTION}:Get()\n\tend\nend)`
		assert.eq(#violations(restrictedSecurity, defined), 1)
		local stored = `pcall(function()\n\tlocal f = function() return {SELECTION}:Get() end\nend)`
		assert.eq(#violations(restrictedSecurity, stored), 1)
	end)

	suite:case("guards a call in a pcall inside a function", function(assert)
		assert.eq(
			#violations(restrictedSecurity, `local function f()\n\tpcall(function() {SELECTION}:Get() end)\nend`),
			0
		)
	end)

	suite:case("looks through parentheses and casts on the callee and the guarded function", function(assert)
		assert.eq(#violations(restrictedSecurity, `pcall(({SELECTION}.Get), {SELECTION})`), 0)
		assert.eq(#violations(restrictedSecurity, `pcall({SELECTION}.Get :: any, {SELECTION})`), 0)
		assert.eq(#violations(restrictedSecurity, `pcall((function() {SELECTION}:Get() end))`), 0)
		assert.eq(#violations(restrictedSecurity, `(pcall)(function() {SELECTION}:Get() end)`), 0)
		assert.eq(#violations(restrictedSecurity, `(pcall :: any)({SELECTION}.Get, {SELECTION})`), 0)
	end)

	suite:case("reports a property passed to pcall, which is read before pcall starts", function(assert)
		assert.eq(#violations(restrictedSecurity, "pcall(game.RobloxLocked)"), 1)
		assert.eq(#violations(restrictedSecurity, "pcall((game.RobloxLocked))"), 1)
	end)

	suite:case("only counts the pcall and xpcall globals", function(assert)
		assert.eq(#violations(restrictedSecurity, `local pcall = print\npcall(function() {SELECTION}:Get() end)`), 1)
		assert.eq(#violations(restrictedSecurity, `task.spawn(function() {SELECTION}:Get() end)`), 1)
	end)

	-- The examples from Roblox/roblox-api-lints#47, found in a large real-world codebase.
	suite:case("skips the probes from a large real-world codebase", function(assert)
		local options = { context = "plugin" }
		local game = "local hasFeature, enabled = pcall(game.GetEngineFeature, game, 'GuiObjectInputSink')"
		assert.eq(#violations(restrictedSecurity, game, options), 0)
		local platform = "local UserInputService = game:GetService('UserInputService')\n"
			.. "local success, platform = pcall(UserInputService.GetPlatform, UserInputService)"
		assert.eq(#violations(restrictedSecurity, platform, options), 0)
		local component = "local success = pcall(function()\n\treturn plugin:GetPluginComponent('Panels')\nend)"
		assert.eq(#violations(restrictedSecurity, component, options), 0)
		local testing = "pcall(function()\n\tgame:SetFastFlagForTesting(name, checked)\nend)"
		assert.eq(#violations(restrictedSecurity, testing, options), 0)
	end)

	suite:case("reports the probes from a large real-world codebase when they are not guarded", function(assert)
		local options = { context = "plugin" }
		assert.eq(#violations(restrictedSecurity, "local _ = game:GetEngineFeature('X')", options), 1)
		assert.eq(#violations(restrictedSecurity, "game:SetFastFlagForTesting(name, checked)", options), 1)
		assert.eq(#violations(restrictedSecurity, "local _ = plugin:GetPluginComponent('Panels')", options), 1)
		local platform =
			"local UserInputService = game:GetService('UserInputService')\nlocal _ = UserInputService.GetPlatform"
		assert.eq(#violations(restrictedSecurity, platform, options), 1)
	end)
end)

test.suite("restricted_security: plugin context, writes and compound assignments", function(suite)
	suite:case("flags plugin APIs in game scripts", function(assert)
		assert.eq(#violations(restrictedSecurity, "game:GetService('Selection'):Get()"), 1)
	end)

	suite:case("allows plugin APIs in plugin context", function(assert)
		assert.eq(#violations(restrictedSecurity, "game:GetService('Selection'):Get()", { context = "plugin" }), 0)
	end)

	suite:case("flags Roblox-only APIs even in plugins", function(assert)
		assert.eq(
			#violations(
				restrictedSecurity,
				"local _ = game:GetService('Players').FriendRequestEvent",
				{ context = "plugin" }
			),
			1
		)
	end)

	-- Workspace.FilteringEnabled can be read by any script and written only with PluginSecurity.
	suite:case("asks for the write security when a member is assigned, not when it is read", function(assert)
		assert.eq(#violations(restrictedSecurity, "local _ = workspace.FilteringEnabled"), 0)
		assert.eq(#violations(restrictedSecurity, "workspace.FilteringEnabled = true"), 1)
		assert.eq(#violations(restrictedSecurity, "workspace.FilteringEnabled = true", { context = "plugin" }), 0)
	end)

	suite:case("treats a compound assignment as a write too", function(assert)
		assert.eq(#violations(restrictedSecurity, "workspace.FilteringEnabled ..= 'x'"), 1)
		assert.eq(#violations(restrictedSecurity, "workspace.FilteringEnabled += 1"), 1)
		assert.eq(#violations(restrictedSecurity, "workspace.FilteringEnabled += 1", { context = "plugin" }), 0)
	end)

	-- AvatarChatService.ServerFeatures is read with RobloxScriptSecurity and written with RobloxSecurity, so a list
	-- that allows the write level but not the read level still has to report a compound write, which reads first.
	suite:case("asks for the read security too when a compound assignment reads first", function(assert)
		local allowed = { allowed = { "None", "RobloxSecurity" } }
		local target = "game:GetService('AvatarChatService').ServerFeatures"
		assert.eq(#violations(restrictedSecurity, target .. " = 1", allowed), 0)
		local found = violations(restrictedSecurity, target .. " += 1", allowed)
		assert.eq(#found, 1)
		assert.neq(string.find(found[1].message, "RobloxScriptSecurity", 1, true), nil)
	end)
end)
