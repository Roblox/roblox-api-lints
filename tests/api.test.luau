--!strict
local api = require("@api")
local build = require("@api/build")
local fs = require("@std/fs")
local json = require("@std/json")
local parser = require("@std/syntax/parser")
local path = require("@std/path")
local test = require("@std/test")

local deprecatedApi = require("@rules/deprecated_api")
local invalidClassName = require("@rules/invalid_class_name")
local unknownEnum = require("@rules/unknown_enum")
local unknownMember = require("@rules/unknown_member")

type Rule = typeof(unknownEnum)

local FIXTURE = "tests/fixtures/mini-documentation.json"
local SOURCE = path.resolve("test.luau")

local function docsOnly(): { [string]: unknown }
	return { robloxApiLints = { docs = FIXTURE } }
end

local function messages(rule: Rule, src: string, globals: { [string]: unknown }?): { string }
	local out = {}
	for _, v in rule.lint(parser.parse(src).root, SOURCE, { globals = globals or {}, options = {} }) do
		table.insert(out, v.message)
	end
	return out
end

local function fixes(rule: Rule, src: string, globals: { [string]: unknown }?): { string }
	local out = {}
	for _, v in rule.lint(parser.parse(src).root, SOURCE, { globals = globals or {}, options = {} }) do
		table.insert(out, if v.suggestedfix then v.suggestedfix.fix else "<none>")
	end
	return out
end

test.suite("build from documentation only", function(suite)
	local data = build.build({ docs = json.deserialize(fs.readFileToString(FIXTURE)) })

	suite:case("does not claim to know class kinds", function(assert)
		assert.eq(data.classes.Part.kindUnknown, true)
	end)

	suite:case("reads inheritance, members and kinds", function(assert)
		assert.eq(data.classes.Part.super, "BasePart")
		assert.eq(data.classes.BasePart.members.Anchored.kind, "Property")
		assert.eq(data.classes.BasePart.members.ApplyImpulse.kind, "Function")
		assert.eq(data.classes.Instance.members.Changed.kind, "Event")
	end)

	suite:case("reads security and deprecation", function(assert)
		assert.eq(data.classes.Instance.members.PluginOnlyMethod.security, "PluginSecurity")
		assert.eq(data.classes.Instance.members.Name.security, nil)
		assert.eq(data.classes.Instance.members.OldProp.deprecated, true)
		assert.eq(data.classes.Instance.members.OldProp.deprecationMessage, "This property is deprecated.")
		assert.eq(data.classes.Message.deprecated, true)
		assert.eq(data.enums.Material.Old.deprecated, true)
	end)

	suite:case("follows class-valued properties and returns", function(assert)
		assert.eq(data.classes.Instance.members.Parent.valueClass, "Instance")
		assert.eq(data.classes.ServiceProvider.members.GetService.valueClass, "Instance")
		assert.eq(data.classes.Workspace.members.Gravity.valueClass, nil)
	end)

	suite:case("reads datatypes, libraries and globals", function(assert)
		assert.eq(data.datatypes.Vector3.static.new, true)
		assert.eq(data.datatypes.Vector3.instance.X, true)
		assert.eq(data.datatypes.Vector3.instance.zero, nil)
		assert.eq(data.libraries.task.wait, true)
		assert.eq(data.globals.game, true)
	end)

	suite:case("requires some input", function(assert)
		assert.throws(function()
			build.build({})
		end)
	end)
end)

test.suite("api.use", function(suite)
	suite:case("defaults to the bundled snapshot", function(assert)
		api.use({ globals = {} })
		assert.eq(api.kindsKnown("Players"), true)
		assert.neq(api.class("Players"), nil)
		assert.eq(api.class("Instance") ~= nil and api.class("Instance").members.FixtureOnlyMethod, nil)
	end)

	suite:case("switches to configured data and back", function(assert)
		api.use({ globals = docsOnly() })
		assert.eq(api.kindsKnown("Part"), false)
		assert.eq(api.version(), FIXTURE)
		assert.neq(api.findMember("Part", "FixtureOnlyMethod"), nil)
		assert.eq(api.isA("Part", "Instance"), true)

		api.use({ globals = {} })
		assert.eq(api.kindsKnown("Part"), true)
		assert.eq(api.findMember("Part", "FixtureOnlyMethod"), nil)
	end)

	suite:case("reports an unreadable file by name", function(assert)
		local ok, err = pcall(api.use, { globals = { robloxApiLints = { docs = "tests/fixtures/does-not-exist.json" } } })
		assert.eq(ok, false)
		assert.neq(string.find(tostring(err), "does-not-exist.json", 1, true), nil)
		api.use({ globals = {} })
	end)
end)

test.suite("rules on configured data", function(suite)
	suite:case("unknown_member uses the supplied classes", function(assert)
		local src = "local p = Instance.new('Part')\np:FixtureOnlyMethod()\np:Destory()"
		assert.eq(#messages(unknownMember, src), 2)
		assert.eq(fixes(unknownMember, src, docsOnly()), { "Destroy" })
	end)

	suite:case("unknown_enum uses the supplied enums", function(assert)
		local src = "local a = Enum.FixtureOnlyEnum.A\nlocal b = Enum.Material.Plastik"
		assert.eq(#messages(unknownEnum, src), 2)
		assert.eq(fixes(unknownEnum, src, docsOnly()), { "Plastic" })
	end)

	suite:case("invalid_class_name checks existence but not kinds without class kinds", function(assert)
		local src = [[
			local a = Instance.new("Prat")
			local b = Instance.new("BasePart")
			local c = game:GetService("Part")
		]]
		assert.eq(fixes(invalidClassName, src, docsOnly()), { "Part" })
		assert.eq(#messages(invalidClassName, src), 3)
	end)

	suite:case("members called on a service from GetService still resolve", function(assert)
		local src = 'local players = game:GetService("Players")\nplayers:Destory()'
		assert.eq(fixes(unknownMember, src, docsOnly()), { "Destroy" })
	end)

	suite:case("deprecated_api reads deprecations from the supplied data", function(assert)
		local fixtureOnly = "local p = Instance.new('Part')\nlocal s = p.OldProp\nlocal e = Enum.Material.Old"
		assert.eq(#messages(deprecatedApi, fixtureOnly, docsOnly()), 2)
		assert.eq(#messages(deprecatedApi, fixtureOnly), 0)
		assert.eq(#messages(deprecatedApi, "local m = Instance.new('Message')", docsOnly()), 1)
	end)
end)

local DUMP = "tests/fixtures/mini-dump.json"

local function config(fields: { [string]: unknown }): { [string]: unknown }
	return { robloxApiLints = fields }
end

test.suite("a Full API dump as the source", function(suite)
	suite:case("knows class kinds from the dump", function(assert)
		api.use({ globals = config({ dump = DUMP }) })
		assert.eq(api.kindsKnown("BasePart"), true)
		assert.eq(api.class("BasePart").notCreatable, true)
		assert.eq(api.class("Players").service, true)
		assert.neq(api.findMember("Part", "DumpOnlyMethod"), nil)
		api.use({ globals = {} })
	end)

	suite:case("rules report kinds from the dump", function(assert)
		local src = 'local a = Instance.new("BasePart")\nlocal b = game:GetService("Part")'
		assert.eq(#messages(invalidClassName, src, config({ dump = DUMP })), 2)
	end)

	suite:case("a dump and documentation together accept both", function(assert)
		local src = "local p = Instance.new('Part')\np:DumpOnlyMethod()\np:FixtureOnlyMethod()\np:Destory()"
		assert.eq(fixes(unknownMember, src, config({ dump = DUMP, docs = FIXTURE })), { "Destroy" })
	end)
end)

test.suite("merging with the bundled snapshot", function(suite)
	local both = config({ docs = FIXTURE, bundled = true })

	suite:case("accepts what either source knows", function(assert)
		api.use({ globals = both })
		assert.neq(api.findMember("Part", "FixtureOnlyMethod"), nil)
		assert.neq(api.findMember("Players", "GetPlayerByUserId"), nil)
		assert.neq(api.enum("FixtureOnlyEnum"), nil)
		assert.neq(api.enum("KeyCode"), nil)
		api.use({ globals = {} })
	end)

	suite:case("keeps class kinds the bundled snapshot knows", function(assert)
		api.use({ globals = both })
		assert.eq(api.kindsKnown("Players"), true)
		assert.eq(api.class("Players").service, true)
		assert.eq(api.class("BasePart").notCreatable, true)
		api.use({ globals = {} })
	end)

	suite:case("rules flag only what no source knows", function(assert)
		local src = "local p = Instance.new('Part')\np:FixtureOnlyMethod()\np:Destory()\nlocal e = Enum.KeyCode.E\nlocal n = Enum.FixtureOnlyEnum.A"
		assert.eq(fixes(unknownMember, src, both), { "Destroy" })
		assert.eq(#messages(unknownEnum, src, both), 0)
		assert.eq(#messages(invalidClassName, 'local a = Instance.new("BasePart")', both), 1)
	end)

	suite:case("a source with nothing to read is an error", function(assert)
		local ok, err = pcall(api.use, { globals = config({}) })
		assert.eq(ok, false)
		assert.neq(string.find(tostring(err), "at least one of", 1, true), nil)
		api.use({ globals = {} })
	end)
end)

test.suite("merging keeps what any source reports", function(suite)
	local function data(member: { [string]: unknown }, enumItem: { [string]: unknown }): any
		return {
			version = "v",
			classes = { X = { members = { m = member } } },
			enums = { E = { i = enumItem } },
			datatypes = {},
			libraries = {},
			globals = {},
		}
	end

	local plain = data({ kind = "Function" }, {})
	local deprecated = data({ kind = "Function", deprecated = true, deprecationMessage = "Use n." }, { deprecated = true })

	suite:case("a deprecation in a later source is kept", function(assert)
		local merged = build.merge({ plain, deprecated })
		assert.eq(merged.classes.X.members.m.deprecated, true)
		assert.eq(merged.classes.X.members.m.deprecationMessage, "Use n.")
		assert.eq(merged.enums.E.i.deprecated, true)
	end)

	suite:case("a deprecation in an earlier source is kept", function(assert)
		local merged = build.merge({ deprecated, plain })
		assert.eq(merged.classes.X.members.m.deprecated, true)
		assert.eq(merged.enums.E.i.deprecated, true)
	end)

	suite:case("the sources are not modified", function(assert)
		build.merge({ plain, deprecated })
		assert.eq(plain.classes.X.members.m.deprecated, nil)
		assert.eq(plain.enums.E.i.deprecated, nil)
	end)

	suite:case("the earlier source wins on security", function(assert)
		local locked = data({ kind = "Function", security = "PluginSecurity" }, {})
		assert.eq(build.merge({ plain, locked }).classes.X.members.m.security, nil)
		assert.eq(build.merge({ locked, plain }).classes.X.members.m.security, "PluginSecurity")
	end)
end)
