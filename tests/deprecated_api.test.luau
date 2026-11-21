--!strict
local test = require("@std/test")

local deprecatedApi = require("@rules/deprecated_api")

local helpers = require("./helpers")
local FIXTURE = helpers.FIXTURE
local DUMP = helpers.DUMP
local docsOnly = helpers.docsOnly
local config = helpers.config
local violations = helpers.violations

test.suite("deprecated globals", function(suite)
	suite:case("reports wait, spawn and delay with the docs' replacement", function(assert)
		local found = violations(deprecatedApi, "wait(1)\nspawn(f)\ndelay(1, f)")
		assert.eq(#found, 3)
		assert.neq(string.find(found[1].message, "task.wait()", 1, true), nil)
	end)

	suite:case("is quiet about task.wait and a local named wait", function(assert)
		assert.eq(#violations(deprecatedApi, "task.wait(1)\nlocal wait = function() end\nwait()"), 0)
	end)

	suite:case("is quiet without documentation data", function(assert)
		assert.eq(#violations(deprecatedApi, "wait(1)", nil, config({ dump = DUMP })), 0)
	end)
end)

test.suite("deprecated globals from configured docs", function(suite)
	suite:case("are read from a docs-only config, with the page they are documented on", function(assert)
		local found = violations(deprecatedApi, "wait(1)", nil, docsOnly())
		assert.eq(#found, 1)
		assert.neq(string.find(found[1].message, "task.wait()", 1, true), nil)
		assert.eq(found[1].target, "https://create.roblox.com/docs/reference/engine/globals/RobloxGlobals#wait")
	end)

	suite:case("include library functions under their qualified name", function(assert)
		local found = violations(deprecatedApi, "local n = table.getn(t)", nil, docsOnly())
		assert.eq(#found, 1)
		assert.eq(found[1].target, "https://create.roblox.com/docs/reference/engine/libraries/table")
		assert.eq(#violations(deprecatedApi, "local n = table.insert(t, 1)", nil, docsOnly()), 0)
	end)

	suite:case("survive merging with a dump", function(assert)
		local merged = { robloxApiLints = { docs = FIXTURE, dump = DUMP } }
		assert.eq(#violations(deprecatedApi, "wait(1)\nlocal n = table.getn(t)", nil, merged), 2)
	end)

	suite:case("link a Luau global to the Luau page", function(assert)
		local found = violations(deprecatedApi, "getfenv(1)")
		assert.eq(found[1].target, "https://create.roblox.com/docs/reference/engine/globals/LuaGlobals#getfenv")
	end)
end)

test.suite("deprecated_api in a sample the docs attach to a deprecated API", function(suite)
	local parser = require("@std/syntax/parser")
	local path = require("@std/path")
	local function lintAs(file: string, src: string, options: { [string]: unknown }?, globals: { [string]: unknown }?): { any }
		return deprecatedApi.lint(
			parser.parse(src).root,
			path.resolve(file),
			{ globals = globals or helpers.docsOnly(), options = if options == nil then { samplesRoot = "code_samples" } else options }
		)
	end
	local use = 'local p = Instance.new("Part")\nlocal _ = p.OldProp'

	suite:case("reports the use in an ordinary file", function(assert)
		assert.eq(#lintAs("code_samples/Other-sample.lua", use), 1)
	end)

	suite:case("reports nothing in the sample attached to the deprecated member", function(assert)
		assert.eq(#lintAs("code_samples/Instance/OldProp-example.lua", use), 0)
	end)

	suite:case("is quiet about a deprecated global in the sample attached to it", function(assert)
		assert.eq(#lintAs("code_samples/wait-example.lua", "wait(1)"), 0)
		assert.eq(#lintAs("code_samples/other.lua", "wait(1)"), 1)
	end)

	suite:case("skips nothing unless samplesRoot is set, so a project file with a sample's name is still checked", function(assert)
		assert.eq(#lintAs("src/OldProp-example.lua", use, {}), 1)
		assert.eq(#lintAs("code_samples/OldProp-example.lua", use, {}), 1)
	end)

	suite:case("skips only files under samplesRoot", function(assert)
		assert.eq(#lintAs("src/client/OldProp-example.lua", use), 1)
		assert.eq(#lintAs("other_code_samples/OldProp-example.lua", use), 1)
		assert.eq(#lintAs("docs/code_samples/OldProp-example.lua", use), 0)
		assert.eq(#lintAs("code_samples/OldProp-example.lua", use, { samplesRoot = "/code_samples/" }), 0)
	end)

	suite:case("matches the file name without its extension, not a prefix or suffix", function(assert)
		assert.eq(#lintAs("code_samples/OldProp-example2.lua", use), 1)
		assert.eq(#lintAs("code_samples/xOldProp-example.lua", use), 1)
	end)

	suite:case("still reports a sample attached to a member that is not deprecated", function(assert)
		-- Name-example is Instance.Name's sample, and Name is not deprecated.
		assert.eq(#lintAs("code_samples/Name-example.lua", use), 1)
	end)

	suite:case("skips a sample attached to a deprecated class, and to a deprecated library function", function(assert)
		assert.eq(#lintAs("code_samples/Message-example.lua", 'local m = Instance.new("Message")'), 0)
		assert.eq(#lintAs("code_samples/getn-example.lua", "local _ = table.getn({})"), 0)
		assert.eq(#lintAs("code_samples/other.lua", "local _ = table.getn({})"), 1)
	end)

	suite:case("skips a sample attached to a member only the dump tags deprecated", function(assert)
		-- OldName has no deprecation message in the docs fixture; the mini dump tags it Deprecated.
		local both = helpers.config({ docs = FIXTURE, dump = DUMP })
		local src = 'local p = Instance.new("Part")\np:OldName()'
		assert.eq(#lintAs("code_samples/Other.lua", src, nil, both), 1)
		assert.eq(#lintAs("code_samples/OldName-example.lua", src, nil, both), 0)
		-- With the docs alone nothing marks it deprecated, so nothing is attached or reported.
		assert.eq(#lintAs("code_samples/OldName-example.lua", src), 0)
	end)

	suite:case("skips a sample attached to a class only the dump tags deprecated", function(assert)
		local both = helpers.config({ docs = FIXTURE, dump = DUMP })
		local src = 'local c = Instance.new("OldClass")'
		assert.eq(#lintAs("code_samples/Other.lua", src, nil, both), 1)
		assert.eq(#lintAs("code_samples/OldClass-example.lua", src, nil, both), 0)
	end)

	suite:case("keeps the skip when the docs and a dump are merged", function(assert)
		local both = helpers.config({ docs = FIXTURE, dump = DUMP })
		assert.eq(#lintAs("code_samples/OldProp-example.lua", use, nil, both), 0)
		assert.eq(#lintAs("code_samples/Other.lua", use, nil, both), 1)
	end)
end)
