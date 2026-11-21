--!strict
local test = require("@std/test")

local fs = require("@std/fs")
local ignore = require("@util/ignore")
local parser = require("@std/syntax/parser")
local path = require("@std/path")
local process = require("@std/process")

local deprecatedApi = require("@rules/deprecated_api")
local unknownEnum = require("@rules/unknown_enum")

local helpers = require("./helpers")

local rawCwd: any = process.cwd()
local cwd = (if type(rawCwd) == "string" then rawCwd else path.format(rawCwd)):gsub("\\", "/"):gsub("/+$", "")

local function skipped(file: string, globs: { string }?): boolean
	return ignore.skipped(path.resolve(file), { ignoreFiles = globs })
end

test.suite("ignoreFiles globs", function(suite)
	suite:case("skips nothing without the option or with a non-list", function(assert)
		assert.eq(ignore.skipped(path.resolve("a.lua"), {}), false)
		assert.eq(ignore.skipped(path.resolve("a.lua"), { ignoreFiles = "a.lua" }), false)
		assert.eq(skipped("a.lua", {}), false)
	end)

	suite:case("matches a bare name in any directory", function(assert)
		assert.eq(skipped("a.lua", { "a.lua" }), true)
		assert.eq(skipped("x/y/a.lua", { "a.lua" }), true)
		assert.eq(skipped("x/y/ba.lua", { "a.lua" }), false)
		assert.eq(skipped("x/y/a.luau", { "a.lua" }), false)
	end)

	suite:case("matches a path glob against the path relative to where lute runs", function(assert)
		assert.eq(skipped("legacy/old.lua", { "legacy/**" }), true)
		assert.eq(skipped("legacy/deep/er/old.lua", { "legacy/**" }), true)
		assert.eq(skipped("src/legacy/old.lua", { "legacy/**" }), false)
		assert.eq(skipped("src/legacy/old.lua", { "**/legacy/**" }), true)
		assert.eq(skipped("src/x.lua", { "src/*.lua" }), true)
		assert.eq(skipped("src/deep/x.lua", { "src/*.lua" }), false)
	end)

	suite:case("treats ** as zero or more segments and ? as one character", function(assert)
		assert.eq(skipped("a/b.lua", { "a/**/b.lua" }), true)
		assert.eq(skipped("a/x/y/b.lua", { "a/**/b.lua" }), true)
		assert.eq(skipped("a/b1.lua", { "a/b?.lua" }), true)
		assert.eq(skipped("a/b12.lua", { "a/b?.lua" }), false)
		assert.eq(skipped("a/b-c.lua", { "a/b-*.lua" }), true)
		assert.eq(skipped("a/b.c.lua", { "a/b.c.lua" }), true)
		assert.eq(skipped("a/bxc.lua", { "a/b.c.lua" }), false)
	end)

	suite:case("ignores a leading ./ and matches a rooted glob against the absolute path", function(assert)
		assert.eq(skipped("legacy/old.lua", { "./legacy/**" }), true)
		assert.eq(ignore.skipped(path.resolve("legacy/old.lua"), { ignoreFiles = { cwd .. "/legacy/**" } }), true)
		assert.eq(ignore.skipped(path.resolve("legacy/old.lua"), { ignoreFiles = { "/nowhere/**" } }), false)
	end)

	suite:case("uses the first glob that matches", function(assert)
		assert.eq(skipped("b.lua", { "a.lua", "b.lua" }), true)
	end)
end)

test.suite("ignoreFiles in a rule", function(suite)
	local function lintAs(rule: any, file: string, src: string, options: { [string]: unknown }): { any }
		return rule.lint(parser.parse(src).root, path.resolve(file), { globals = {}, options = options })
	end

	suite:case("a rule skips a matching file and still reports in others", function(assert)
		local src = "wait(1)"
		assert.eq(#lintAs(deprecatedApi, "src/new.lua", src, { ignoreFiles = { "legacy/**" } }), 1)
		assert.eq(#lintAs(deprecatedApi, "legacy/old.lua", src, { ignoreFiles = { "legacy/**" } }), 0)
		assert.eq(#lintAs(deprecatedApi, "legacy/old.lua", src, {}), 1)
	end)

	suite:case("the option is per rule", function(assert)
		local src = "local _ = Enum.Matrial.Plastic"
		-- ignoring the file for deprecated_api leaves unknown_enum reporting.
		assert.eq(#lintAs(unknownEnum, "legacy/old.lua", src, {}), 1)
		assert.eq(#lintAs(unknownEnum, "legacy/old.lua", src, { ignoreFiles = { "legacy/**" } }), 0)
	end)

	suite:case("every rule honors the option, so a new rule cannot forget it", function(assert)
		for _, file in fs.listDirectory("src/rules") do
			local name = file.name
			if name:match("%.luau$") then
				local source = fs.readFileToString("src/rules/" .. name)
				assert.neq(source:find("ignore.skipped(sourcepath, context.options)", 1, true), nil, `{name} does not call ignore.skipped`)
			end
		end
	end)
end)
