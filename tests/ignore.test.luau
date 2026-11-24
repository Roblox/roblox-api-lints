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

	suite:case("treats a trailing slash as a directory", function(assert)
		assert.eq(skipped("legacy/old.lua", { "legacy/" }), true)
		assert.eq(skipped("legacy/deep/er/old.lua", { "legacy/" }), true)
		assert.eq(skipped("src/legacy/old.lua", { "legacy/" }), false)
		assert.eq(skipped("legacyx/old.lua", { "legacy/" }), false)
		assert.eq(skipped("src/legacy/old.lua", { "**/legacy/" }), true)
	end)

	suite:case("matches ? against a whole UTF-8 character", function(assert)
		assert.eq(skipped("caf\u{E9}.luau", { "caf?.luau" }), true)
		assert.eq(skipped("caf\u{E9}.luau", { "caf??.luau" }), false)
		assert.eq(skipped("cafe.luau", { "caf?.luau" }), true)
		assert.eq(skipped("cafe.luau", { "caf??.luau" }), false)
		assert.eq(skipped("a\u{1F600}b.luau", { "a?b.luau" }), true)
		assert.eq(skipped("ab.luau", { "a?b.luau" }), false)
	end)

	suite:case("treats a drive-letter glob as rooted, so it can be written on Windows", function(assert)
		assert.eq(ignore.globMatches("C:/repo/legacy/**", "C:/repo/legacy/a.lua", "legacy/a.lua"), true)
		assert.eq(ignore.globMatches("C:/repo/legacy/**", "C:/repo/src/a.lua", "src/a.lua"), false)
		assert.eq(ignore.globMatches("C:/repo/legacy/", "C:/repo/legacy/a.lua", "legacy/a.lua"), true)
		-- A relative glob is still matched against the relative path.
		assert.eq(ignore.globMatches("legacy/**", "C:/repo/legacy/a.lua", "legacy/a.lua"), true)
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

	-- One snippet per rule that the rule reports, so each rule can be run with and without a matching `ignoreFiles`.
	local TYPES = helpers.config({ dump = "tests/fixtures/types-dump.json" })
	local PART = 'local p = Instance.new("Part")\n'
	local CASES: { [string]: { src: string, globals: { [string]: unknown }?, options: { [string]: unknown }? } } = {
		assign_to_readonly = { src = PART .. 'p.ClassName = "Foo"' },
		comparison_type_mismatch = { src = PART .. "local _ = p.Name == 5", globals = TYPES },
		connect_in_loop = { src = PART .. "while true do p.Touched:Connect(print) end" },
		deprecated_api = { src = "wait(1)" },
		dot_method_call = { src = PART .. "p.Destroy()" },
		invalid_class_name = { src = 'local _ = Instance.new("Prat")' },
		literal_argument_type = { src = PART .. 'p:IsDescendantOf("x")', globals = TYPES },
		not_scriptable_member = { src = 'local h = Instance.new("Accessory")\nlocal s = h.BackendAccoutrementState' },
		prefer_canonical_case = { src = PART .. "local _ = p.anchored" },
		prefer_enum_item = { src = PART .. 'p.Material = "Plastic"', globals = TYPES },
		property_type_mismatch = { src = PART .. "p.Size = 5", globals = TYPES },
		restricted_security = { src = "game:GetService('Selection'):Get()" },
		service_via_dot = { src = "local _ = game.Players" },
		-- Off by default, so the case turns it on.
		services_at_top = {
			src = 'local Workspace = game:GetService("Workspace")\nlocal Players = game:GetService("Players")\nprint(Players, Workspace)\n',
			options = { enabled = true },
		},
		unknown_datatype_member = { src = "local _ = Vector3.nwe(1, 2, 3)" },
		unknown_enum = { src = "local _ = Enum.Matrial.Plastic" },
		unknown_member = { src = PART .. "p:Destory()" },
		unsafe_in_parallel = {
			src = PART .. "game:GetService('RunService').Heartbeat:ConnectParallel(function()\n\tp:ApplyImpulse(Vector3.one)\nend)",
		},
		-- Off by default, so the case turns it on.
		wait_for_child_no_timeout = { src = PART .. 'p:WaitForChild("Mesh")', options = { enabled = true } },
		wrong_argument_count = { src = PART .. "p:FindFirstChild()" },
		yield_in_unyieldable = { src = "table.sort({}, function(a, b) task.wait() return true end)" },
	}

	suite:case("every rule skips a file that ignoreFiles matches, and still reports in others", function(assert)
		for name, case in CASES do
			local rule = require(`@rules/{name}`)
			local globals = case.globals or {}
			local function count(file: string, options: { [string]: unknown }): number
				local merged: { [string]: unknown } = table.clone(case.options or {})
				for key, value in options do
					merged[key] = value
				end
				return #rule.lint(parser.parse(case.src).root, path.resolve(file), { globals = globals, options = merged })
			end
			assert.eq(count("src/a.lua", {}) > 0, true, `{name}: the snippet should report`)
			assert.eq(count("legacy/a.lua", { ignoreFiles = { "legacy/**" } }), 0, `{name}: a matching glob should skip the file`)
			assert.eq(count("src/a.lua", { ignoreFiles = { "legacy/**" } }) > 0, true, `{name}: a glob for another path should not skip it`)
		end
	end)

	suite:case("every rule honors enabled = false, and enabled = true overrides a rule that is off by default", function(assert)
		for name, case in CASES do
			local rule = require(`@rules/{name}`)
			local function count(options: { [string]: unknown }): number
				return #rule.lint(parser.parse(case.src).root, path.resolve("src/a.lua"), { globals = case.globals or {}, options = options })
			end
			assert.eq(count({ enabled = false }), 0, `{name}: enabled = false should turn it off`)
			assert.eq(count({ enabled = true }) > 0, true, `{name}: enabled = true should report`)
		end
	end)

	suite:case("the table above has a case for every rule, so a new rule cannot be left out", function(assert)
		for _, file in fs.listDirectory("src/rules") do
			if file.name:match("%.luau$") then
				local name = file.name:gsub("%.luau$", "")
				assert.neq(CASES[name], nil, `{name} has no ignoreFiles case; add one to CASES`)
			end
		end
	end)
end)
