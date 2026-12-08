--!strict
local test = require("@std/test")
local api = require("@api")

local deprecatedApi = require("@rules/deprecated_api")
local invalidClassName = require("@rules/invalid_class_name")
local unknownEnum = require("@rules/unknown_enum")
local unknownMember = require("@rules/unknown_member")

local helpers = require("./helpers")
local FIXTURE = helpers.FIXTURE
local DUMP = helpers.DUMP
local docsOnly = helpers.docsOnly
local config = helpers.config
local messages = helpers.messages
local fixes = helpers.fixes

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
		local ok, err =
			pcall(api.use, { globals = { robloxApiLints = { docs = "tests/fixtures/does-not-exist.json" } } })
		assert.eq(ok, false)
		assert.neq(string.find(tostring(err), "does-not-exist.json", 1, true), nil)
		api.use({ globals = {} })
	end)
end)

test.suite("rules on configured data", function(suite)
	suite:case("unknown_member uses the supplied classes", function(assert)
		local src = "local p = Instance.new('Part')\np:FixtureOnlyMethod()\np:Destory()"
		assert.eq(#messages(unknownMember, src), 2)
		assert.eq(fixes(unknownMember, src, docsOnly()), { "<none>" })
	end)

	suite:case("unknown_enum uses the supplied enums", function(assert)
		local src = "local a = Enum.FixtureOnlyEnum.A\nlocal b = Enum.Material.Plastik"
		assert.eq(#messages(unknownEnum, src), 2)
		assert.eq(fixes(unknownEnum, src, docsOnly()), { "<none>" })
	end)

	suite:case("invalid_class_name checks existence but not kinds without class kinds", function(assert)
		local src = [[
			local a = Instance.new("Prat")
			local b = Instance.new("BasePart")
			local c = game:GetService("Part")
		]]
		assert.eq(fixes(invalidClassName, src, docsOnly()), { "<none>" })
		assert.eq(#messages(invalidClassName, src), 3)
	end)

	suite:case("members called on a service from GetService still resolve", function(assert)
		local src = 'local players = game:GetService("Players")\nplayers:Destory()'
		assert.eq(fixes(unknownMember, src, docsOnly()), { "<none>" })
	end)

	suite:case("deprecated_api reads deprecations from the supplied data", function(assert)
		local fixtureOnly = "local p = Instance.new('Part')\nlocal s = p.OldProp\nlocal e = Enum.Material.Old"
		assert.eq(#messages(deprecatedApi, fixtureOnly, docsOnly()), 2)
		assert.eq(#messages(deprecatedApi, fixtureOnly), 0)
		assert.eq(#messages(deprecatedApi, "local m = Instance.new('Message')", docsOnly()), 1)
	end)
end)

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
		assert.eq(fixes(unknownMember, src, config({ dump = DUMP, docs = FIXTURE })), { "<none>" })
	end)
end)

test.suite("members declared on Object", function(suite)
	-- `Instance` inherits from `Object`, which declares these, so a lookup that stopped at `Instance` would miss them.
	local OBJECT_MEMBERS = { "ClassName", "IsA", "GetPropertyChangedSignal", "Changed" }

	suite:case("the bundled snapshot reaches them through the superclass chain", function(assert)
		api.use({ globals = {} })
		assert.eq((api.class("Instance") :: api.Class).super, "Object")
		for _, memberName in OBJECT_MEMBERS do
			local member, owner = api.findMember("Part", memberName)
			assert.neq(member, nil)
			assert.eq(owner, "Object")
		end
	end)

	suite:case("a value class declares its own Changed, which wins", function(assert)
		api.use({ globals = {} })
		for _, className in { "IntValue", "StringValue" } do
			local _, owner = api.findMember(className, "Changed")
			assert.eq(owner, className)
		end
	end)

	suite:case("the documentation fixture has the same shape", function(assert)
		api.use({ globals = docsOnly() })
		local _, owner = api.findMember("Part", "Changed")
		assert.eq(owner, "Object")
		api.use({ globals = {} })
	end)
end)
