--!strict
local parser = require("@std/syntax/parser")
local path = require("@std/path")
local test = require("@std/test")

local deprecatedApi = require("@rules/deprecated_api")
local invalidClassName = require("@rules/invalid_class_name")
local restrictedSecurity = require("@rules/restricted_security")
local unknownDatatypeMember = require("@rules/unknown_datatype_member")
local unknownEnum = require("@rules/unknown_enum")
local unknownMember = require("@rules/unknown_member")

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

test.suite("invalid_class_name", function(suite)
	suite:case("accepts valid class strings", function(assert)
		assert.eq(#messages(
			invalidClassName,
			[[
			local Players = game:GetService("Players")
			local p = Instance.new("Part")
			local isModel = p:IsA("Model")
			local h = p:FindFirstChildOfClass("Humanoid")
			local s = game:FindService("Part")
		]]
		), 0)
	end)

	suite:case("flags unknown classes with fix", function(assert)
		assert.eq(
			fixes(
				invalidClassName,
				[[
			local a = game:GetService("Plyers")
			local b = Instance.new("Prat")
			local c = workspace:FindFirstChildWhichIsA("BasePrat")
			local d = Instance.new("ProcessService")
		]]
			),
			{ "<none>", "<none>", "<none>", "<none>" }
		)
	end)

	suite:case("still says what the closest class is, without offering it as a fix", function(assert)
		local m = messages(invalidClassName, "local a = Instance.new('ProcessService')")
		assert.eq(#m, 1)
		assert.neq(string.find(m[1], "Did you mean", 1, true), nil)
	end)

	suite:case("fixes a class name that differs only in case", function(assert)
		assert.eq(
			fixes(invalidClassName, "local a = Instance.new('part')\nlocal b = workspace:IsA('basepart')"),
			{ "Part", "BasePart" }
		)
	end)

	suite:case("the fix covers the class name and not the quotes", function(assert)
		local function applied(src: string): string
			local found = lint(invalidClassName, src)[1]
			local fix = found.suggestedfix
			local location = fix.location
			return src:sub(1, location.beginColumn - 1) .. fix.fix .. src:sub(location.endColumn)
		end
		assert.eq(applied("local a = game:GetService('players')\n"), "local a = game:GetService('Players')\n")
		assert.eq(applied('local a = game:GetService("players")\n'), 'local a = game:GetService("Players")\n')
		assert.eq(applied("local a = game:GetService([[players]])\n"), "local a = game:GetService([[Players]])\n")
		assert.eq(applied("local a = game:GetService([=[players]=])\n"), "local a = game:GetService([=[Players]=])\n")
	end)

	suite:case("flags non-creatable and non-service classes", function(assert)
		local m = messages(
			invalidClassName,
			[[
			local a = Instance.new("BasePart")
			local b = Instance.new("Players")
			local c = game:GetService("Part")
		]]
		)
		assert.eq(#m, 3)
		assert.neq(string.find(m[2], "service", 1, true), nil)
	end)

	suite:case("leaves IsA on unknown receivers alone", function(assert)
		assert.eq(#messages(invalidClassName, "local x = getThing()\nlocal ok = x:IsA('MyCustomClass')"), 0)
	end)
end)

test.suite("unknown_member", function(suite)
	suite:case("accepts real members, children and reassigned locals", function(assert)
		assert.eq(#messages(
			unknownMember,
			[[
			local part = Instance.new("Part")
			part.Anchored = true
			part:Destroy()
			local _ = workspace.Baseplate
			local _ = game.ReplicatedStorage
			local _ = game.AssetService
			local other = Instance.new("Part")
			other = {}
			other:Whatever()
		]]
		), 0)
	end)

	suite:case("flags unknown methods and property writes", function(assert)
		assert.eq(
			fixes(
				unknownMember,
				[[
			local part = Instance.new("Part")
			part:Destory()
			part.Ancored = true
		]]
			),
			{ "<none>", "<none>" }
		)
	end)

	suite:case("fixes a member that differs only in case, for each form", function(assert)
		assert.eq(
			fixes(
				unknownMember,
				[[
			local part = Instance.new("Part")
			part:FINDFIRSTCHILD("x")
			part.ANCHORED = true
			part:GetPropertyChangedSignal("COLOR"):Connect(print)
			local _ = workspace.GRAVITY
		]]
			),
			{ "FindFirstChild", "Anchored", "Color", "Gravity" }
		)
	end)

	suite:case("a string-argument fix replaces the name between the quotes, not the quote", function(assert)
		for _, quoted in { `"COLOR"`, `'COLOR'`, "[[COLOR]]", "[=[COLOR]=]" } do
			local src = `local p = Instance.new("Part") p:GetPropertyChangedSignal({quoted})`
			local found = lint(unknownMember, src)
			assert.eq(#found, 1)
			local fix = found[1].suggestedfix
			assert.neq(fix, nil)
			-- One-line source: splice the fix in as `lute lint --auto-fix` does.
			local fixed = src:sub(1, fix.location.beginColumn - 1) .. fix.fix .. src:sub(fix.location.endColumn)
			assert.eq(fixed, (src:gsub("COLOR", "Color")))
		end
	end)

	suite:case("flags calling a non-function member", function(assert)
		local m = messages(unknownMember, "local p = Instance.new('Part')\np:Touched()")
		assert.eq(#m, 1)
		assert.neq(string.find(m[1], "an event", 1, true), nil)
	end)

	suite:case("only flags near-miss reads", function(assert)
		assert.eq(fixes(unknownMember, "local a = workspace.Gravty\nlocal b = workspace.Floor"), { "<none>" })
	end)

	suite:case("follows annotations and accepts subclass members on non-exact receivers", function(assert)
		assert.eq(#messages(
			unknownMember,
			[[
			local function f(x: BasePart, i: Instance)
				x:ApplyImpulse(Vector3.one)
				i:IsFocused()
			end
		]]
		), 0)
		assert.eq(#messages(unknownMember, "local function f(x: BasePart) x:NotAThing() end"), 1)
	end)

	suite:case("checks GetPropertyChangedSignal", function(assert)
		assert.eq(
			fixes(
				unknownMember,
				[[
			local p = Instance.new("Part")
			p:GetPropertyChangedSignal("Color"):Connect(print)
			p:GetPropertyChangedSignal("Colr"):Connect(print)
		]]
			),
			{ "<none>" }
		)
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
