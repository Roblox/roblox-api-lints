--!strict
local parser = require("@std/syntax/parser")
local path = require("@std/path")
local test = require("@std/test")

local deprecatedApi = require("@rules/deprecated_api")
local restrictedSecurity = require("@rules/restricted_security")
local unknownDatatypeMember = require("@rules/unknown_datatype_member")
local unknownEnum = require("@rules/unknown_enum")

type Rule = typeof(unknownEnum)

local SOURCE = path.resolve("test.luau")

local function lint(rule: Rule, src: string, options: { [string]: unknown }?)
	return rule.lint(parser.parse(src).root, SOURCE, { globals = {}, options = options or {} })
end

local function messages(rule: Rule, src: string, options: { [string]: unknown }?): { string }
	local out = {}
	for _, v in lint(rule, src, options) do
		table.insert(out, v.message)
	end
	return out
end

local function fixes(rule: Rule, src: string): { string }
	local out = {}
	for _, v in lint(rule, src) do
		table.insert(out, if v.suggestedfix then v.suggestedfix.fix else "<none>")
	end
	return out
end

test.suite("unknown_enum", function(suite)
	suite:case("accepts real enums, items and enum methods", function(assert)
		assert.eq(#messages(
			unknownEnum,
			[[
			local a = Enum.Material.Plastic
			local b = Enum.KeyCode.E
			local c = Enum.Material:GetEnumItems()
			local d = Enum.Material.Plastic.Name
		]]
		), 0)
	end)

	suite:case("flags unknown enum with fix", function(assert)
		assert.eq(fixes(unknownEnum, "local a = Enum.Matrial.Plastic"), { "<none>" })
	end)

	suite:case("fixes an enum or item that differs only in case", function(assert)
		assert.eq(
			fixes(unknownEnum, "local a = Enum.material.Plastic\nlocal b = Enum.Material.plastic"),
			{ "Material", "Plastic" }
		)
	end)

	suite:case("flags unknown item with fix", function(assert)
		assert.eq(fixes(unknownEnum, "local a = Enum.Material.Plastik"), { "<none>" })
	end)

	suite:case("flags unknown enum method", function(assert)
		assert.eq(#messages(unknownEnum, "Enum.Material:GetItems()"), 1)
	end)

	suite:case("ignores a shadowed Enum local", function(assert)
		assert.eq(#messages(unknownEnum, "local Enum = {}\nlocal a = Enum.Anything.Goes"), 0)
	end)
end)

test.suite("unknown_datatype_member", function(suite)
	suite:case("accepts constructors, constants and library members", function(assert)
		assert.eq(#messages(
			unknownDatatypeMember,
			[[
			local v = Vector3.new(1, 2, 3)
			local z = Vector3.zero
			local c = CFrame.Angles(0, 0, 0)
			local i = CFrame.identity
			task.wait(1)
			local p = math.pi
		]]
		), 0)
	end)

	suite:case("flags typos with fixes", function(assert)
		assert.eq(fixes(unknownDatatypeMember, "Vector3.nwe()\ntask.wiat()\nlocal _ = CFrame.Identity"), {
			"<none>",
			"<none>",
			"identity",
		})
	end)

	suite:case("fixes a member that differs only in case", function(assert)
		assert.eq(fixes(unknownDatatypeMember, "local a = Vector3.New(1, 2, 3)\nlocal b = math.PI"), { "new", "pi" })
	end)

	suite:case("does not double-report Enum", function(assert)
		assert.eq(#messages(unknownDatatypeMember, "local a = Enum.Matrial"), 0)
	end)

	suite:case("honors the allow option", function(assert)
		assert.eq(#messages(unknownDatatypeMember, "math.notreal()", { allow = { "math.notreal" } }), 0)
	end)
end)

test.suite("deprecated_api", function(suite)
	suite:case("flags deprecated members with preferred-name fix", function(assert)
		assert.eq(fixes(deprecatedApi, "local p = Instance.new('Part')\np.archivable = false"), { "Archivable" })
	end)

	suite:case("flags deprecated classes and enum items", function(assert)
		assert.eq(#messages(deprecatedApi, "local m = Instance.new('Message')\nlocal s = Enum.Status.Poison"), 2)
	end)

	suite:case("tags violations as deprecated", function(assert)
		local v = lint(deprecatedApi, "workspace:FindPartOnRay(ray)")
		assert.eq(#v, 1)
		assert.eq(v[1].tags, { "deprecated" })
	end)
end)

test.suite("restricted_security", function(suite)
	suite:case("flags plugin APIs in game scripts", function(assert)
		assert.eq(#messages(restrictedSecurity, "game:GetService('Selection'):Get()"), 1)
	end)

	suite:case("allows plugin APIs in plugin context", function(assert)
		assert.eq(#messages(restrictedSecurity, "game:GetService('Selection'):Get()", { context = "plugin" }), 0)
	end)

	suite:case("flags Roblox-only APIs even in plugins", function(assert)
		assert.eq(
			#messages(
				restrictedSecurity,
				"local _ = game:GetService('Players').FriendRequestEvent",
				{ context = "plugin" }
			),
			1
		)
	end)

	-- Workspace.FilteringEnabled can be read by any script and written only with PluginSecurity.
	suite:case("asks for the write security when a member is assigned, not when it is read", function(assert)
		assert.eq(#messages(restrictedSecurity, "local _ = workspace.FilteringEnabled"), 0)
		assert.eq(#messages(restrictedSecurity, "workspace.FilteringEnabled = true"), 1)
		assert.eq(#messages(restrictedSecurity, "workspace.FilteringEnabled = true", { context = "plugin" }), 0)
	end)

	suite:case("treats a compound assignment as a write too", function(assert)
		assert.eq(#messages(restrictedSecurity, "workspace.FilteringEnabled ..= 'x'"), 1)
		assert.eq(#messages(restrictedSecurity, "workspace.FilteringEnabled += 1"), 1)
		assert.eq(#messages(restrictedSecurity, "workspace.FilteringEnabled += 1", { context = "plugin" }), 0)
	end)

	-- AvatarChatService.ServerFeatures is read with RobloxScriptSecurity and written with RobloxSecurity, so a list
	-- that allows the write level but not the read level still has to report a compound write, which reads first.
	suite:case("asks for the read security too when a compound assignment reads first", function(assert)
		local allowed = { allowed = { "None", "RobloxSecurity" } }
		local target = "game:GetService('AvatarChatService').ServerFeatures"
		assert.eq(#messages(restrictedSecurity, target .. " = 1", allowed), 0)
		local found = messages(restrictedSecurity, target .. " += 1", allowed)
		assert.eq(#found, 1)
		assert.neq(string.find(found[1], "RobloxScriptSecurity", 1, true), nil)
	end)
end)
