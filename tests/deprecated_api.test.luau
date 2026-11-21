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
	local function lintAs(file: string, src: string): { any }
		return deprecatedApi.lint(parser.parse(src).root, path.resolve(file), { globals = helpers.docsOnly(), options = {} })
	end
	local use = 'local p = Instance.new("Part")\nlocal _ = p.OldProp'

	suite:case("reports the use in an ordinary file", function(assert)
		assert.eq(#lintAs("Other-sample.lua", use), 1)
	end)

	suite:case("reports nothing in the sample attached to the deprecated member", function(assert)
		assert.eq(#lintAs("code_samples/Instance/OldProp-example.lua", use), 0)
	end)

	suite:case("is quiet about a deprecated global in the sample attached to it", function(assert)
		assert.eq(#lintAs("code_samples/wait-example.lua", "wait(1)"), 0)
		assert.eq(#lintAs("code_samples/other.lua", "wait(1)"), 1)
	end)

	suite:case("matches the file name without its extension, not a prefix", function(assert)
		assert.eq(#lintAs("code_samples/OldProp-example2.lua", use), 1)
		assert.eq(#lintAs("code_samples/xOldProp-example.lua", use), 1)
	end)
end)
