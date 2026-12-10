--!strict
local test = require("@std/test")
local api = require("@api")
local build = require("@api/build")

local invalidClassName = require("@rules/invalid_class_name")
local unknownEnum = require("@rules/unknown_enum")
local unknownMember = require("@rules/unknown_member")

local helpers = require("./helpers")
local FIXTURE = helpers.FIXTURE
local config = helpers.config
local messages = helpers.messages
local fixes = helpers.fixes
local dumpWith = helpers.dumpWith
local fn = helpers.fn
local param = helpers.param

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

	suite:case("preserves datatype static kinds added from later sources", function(assert)
		api.use({ globals = both })
		assert.eq(api.isDatatypeConstructor("Vector3", "FromAxis"), true)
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
		local src =
			"local p = Instance.new('Part')\np:FixtureOnlyMethod()\np:Destory()\nlocal e = Enum.KeyCode.E\nlocal n = Enum.FixtureOnlyEnum.A"
		assert.eq(fixes(unknownMember, src, both), { "<none>" })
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
	local deprecated = data(
		{ kind = "Function", deprecated = true, deprecationMessage = "Use n." },
		{ deprecated = true }
	)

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

test.suite("merging fills every field a source can leave out", function(suite)
	local function data(cls: any, item: any): any
		return {
			version = "v",
			classes = { X = cls },
			enums = { E = { i = item } },
			datatypes = {},
			libraries = {},
			globals = {},
		}
	end
	local bare = data({ members = { m = { kind = "Property" } } }, {})
	local rich = data({
		super = "Base",
		deprecated = true,
		deprecationMessage = "Gone.",
		members = {
			m = { kind = "Property", preferred = "N", valueClass = "Player", notScriptable = true, readOnly = true },
		},
	}, { deprecated = true, deprecationMessage = "Item gone.", value = 0 })

	suite:case("class, member and enum item fields come from a later source", function(assert)
		local merged = build.merge({ bare, rich })
		assert.eq(merged.classes.X.super, "Base")
		assert.eq(merged.classes.X.deprecated, true)
		assert.eq(merged.classes.X.deprecationMessage, "Gone.")
		local m = merged.classes.X.members.m
		assert.eq(m.preferred, "N")
		assert.eq(m.valueClass, "Player")
		assert.eq(m.notScriptable, true)
		assert.eq(m.readOnly, true)
		assert.eq(merged.enums.E.i.deprecationMessage, "Item gone.")
		assert.eq(merged.enums.E.i.value, 0)
	end)

	suite:case("the sources are left as they were", function(assert)
		build.merge({ bare, rich })
		assert.eq(bare.classes.X.deprecated, nil)
		assert.eq(bare.classes.X.members.m.preferred, nil)
		assert.eq(bare.enums.E.i.deprecationMessage, nil)
		assert.eq(bare.enums.E.i.value, nil)
	end)

	suite:case("keeps an earlier enum value", function(assert)
		local older = data({ members = {} }, { value = 256 })
		local newer = data({ members = {} }, { value = 999 })
		assert.eq(build.merge({ older, newer }).enums.E.i.value, 256)
		assert.eq(build.merge({ newer, older }).enums.E.i.value, 999)
	end)
end)

test.suite("merging argument ranges", function(suite)
	local function member(source: any, fnName: string): any
		return source.classes.C.members[fnName]
	end

	suite:case("keeps the widest range any source accepts", function(assert)
		local older = build.build({ dump = dumpWith({ fn("F", { param("a", "string"), param("b", "string") }) }) })
		local newer = build.build({ dump = dumpWith({ fn("F", { param("a", "string"), param("b", "string", "x") }) }) })
		local merged = member(build.merge({ older, newer }), "F")
		assert.eq({ merged.minArgs, merged.maxArgs }, { 1, 2 })
		local reversed = member(build.merge({ newer, older }), "F")
		assert.eq({ reversed.minArgs, reversed.maxArgs }, { 1, 2 })
	end)

	suite:case("an unbounded maximum stays unbounded", function(assert)
		local bounded = build.build({ dump = dumpWith({ fn("F", { param("a", "string") }) }) })
		local spread = build.build({ dump = dumpWith({ fn("F", { param("a", "string"), param("r", "Tuple") }) }) })
		assert.eq(member(build.merge({ bounded, spread }), "F").maxArgs, nil)
	end)

	suite:case("a hand-parsed function cannot be filled in by another source", function(assert)
		local custom = build.build({
			dump = dumpWith({ fn("F", { param("a", "string"), param("b", "double") }, { "CustomLuaState" }) }),
		})
		local plain = build.build({ dump = dumpWith({ fn("F", { param("a", "string"), param("b", "double") }) }) })
		for _, merged in { build.merge({ custom, plain }), build.merge({ plain, custom }) } do
			assert.eq(member(merged, "F").argsUnchecked, true)
			assert.eq(member(merged, "F").minArgs, nil)
		end
	end)
end)

test.suite("merging library properties", function(suite)
	local function docs(properties: { string }): any
		local list = {}
		for _, p in properties do
			table.insert(list, { name = `math.{p}` })
		end
		return { libraries = { math = { functions = { { name = "math.abs" } }, properties = list } } }
	end

	suite:case("keeps the properties every source lists", function(assert)
		local older = build.build({ docs = docs({ "pi" }) })
		local newer = build.build({ docs = docs({ "e" }) })
		for _, merged in { build.merge({ older, newer }), build.merge({ newer, older }) } do
			assert.eq(merged.libraries.math.properties.pi, true)
			assert.eq(merged.libraries.math.properties.e, true)
			assert.eq(merged.libraries.math.properties.abs, nil)
			assert.eq(merged.libraries.math.members.abs, true)
		end
		assert.eq(older.libraries.math.properties.e, nil)
	end)
end)

test.suite("merging globals and library deprecations", function(suite)
	local function docs(deprecated: boolean): any
		local message = if deprecated then "Use task.wait()." else nil
		return {
			globals = { ["Roblox globals"] = { functions = { { name = "wait", deprecation_message = message } } } },
			libraries = { table = { functions = { { name = "table.getn", deprecation_message = message } } } },
		}
	end

	suite:case("a deprecation from any source is kept", function(assert)
		local plain = build.build({ docs = docs(false) })
		local deprecated = build.build({ docs = docs(true) })
		for _, merged in { build.merge({ plain, deprecated }), build.merge({ deprecated, plain }) } do
			assert.eq(merged.globals.wait.deprecationMessage, "Use task.wait().")
			assert.eq(merged.globals.wait.page, "RobloxGlobals")
			assert.eq(merged.libraries.table.deprecations.getn, "Use task.wait().")
		end
		assert.eq(plain.globals.wait.deprecationMessage, nil)
		assert.eq(plain.libraries.table.deprecations.getn, nil)
	end)
end)

test.suite("a deprecation keeps the page it was documented on", function(suite)
	local function listing(luau: any, roblox: any): any
		return { globals = { ["Luau globals"] = { functions = luau }, ["Roblox globals"] = { functions = roblox } } }
	end
	local plain = { { name = "require" } }
	local deprecated = { { name = "require", deprecation_message = "Gone." } }

	suite:case("a global listed in both groups keeps a deprecation from either", function(assert)
		local cases = {
			{ docs = listing(plain, deprecated), page = "RobloxGlobals" },
			{ docs = listing(deprecated, plain), page = "LuaGlobals" },
		}
		for _, case in cases do
			local entry = build.build({ docs = case.docs }).globals.require
			assert.eq(entry.deprecationMessage, "Gone.")
			assert.eq(entry.page, case.page)
		end
	end)

	suite:case("an overloaded library function keeps a deprecation from either listing", function(assert)
		local function library(functions: any): any
			return { libraries = { debug = { functions = functions } } }
		end
		local old = { name = "debug.info", deprecation_message = "Gone." }
		local new = { name = "debug.info" }
		assert.eq(build.build({ docs = library({ old, new }) }).libraries.debug.deprecations.info, "Gone.")
		assert.eq(build.build({ docs = library({ new, old }) }).libraries.debug.deprecations.info, "Gone.")
	end)

	suite:case("merged sources keep the message with the page it came with", function(assert)
		local first = build.build({ docs = listing(plain, {}) })
		local second = build.build({ docs = listing({}, deprecated) })
		for _, merged in { build.merge({ first, second }), build.merge({ second, first }) } do
			assert.eq(merged.globals.require.deprecationMessage, "Gone.")
			assert.eq(merged.globals.require.page, "RobloxGlobals")
		end
	end)
end)

test.suite("deprecation messages from the docs", function(suite)
	suite:case("show a link with its own text as that text", function(assert)
		local data = build.build({
			docs = {
				globals = {
					["Roblox globals"] = {
						functions = {
							{
								name = "wait",
								deprecation_message = "This method has been superseded by Library.task.wait()|task.wait(). It yields.",
							},
							{
								name = "spawn",
								deprecation_message = "Use `Library.task.spawn()|task.spawn()` instead.",
							},
						},
					},
				},
			},
		})
		assert.eq(data.globals.wait.deprecationMessage, "This method has been superseded by task.wait().")
		assert.eq(data.globals.spawn.deprecationMessage, "Use task.spawn() instead.")
	end)
end)
