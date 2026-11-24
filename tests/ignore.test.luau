--!strict
local test = require("@std/test")

local fs = require("@std/fs")
local ignore = require("@util/ignore")
local parser = require("@std/syntax/parser")
local path = require("@std/path")

local helpers = require("./helpers")

test.suite("ignore.skipped", function(suite)
	local function skipped(options: { [string]: unknown }, enabledByDefault: boolean?): boolean
		return ignore.skipped(path.resolve("a.lua"), options, enabledByDefault)
	end

	suite:case("runs a rule unless it is turned off", function(assert)
		assert.eq(skipped({}), false)
		assert.eq(skipped({ enabled = true }), false)
		assert.eq(skipped({ enabled = false }), true)
	end)

	suite:case("a rule that is off by default runs only when enabled is true", function(assert)
		assert.eq(skipped({}, false), true)
		assert.eq(skipped({ enabled = false }, false), true)
		assert.eq(skipped({ enabled = true }, false), false)
	end)

	suite:case("ignores an enabled that is not a boolean", function(assert)
		assert.eq(skipped({ enabled = "no" }), false)
		assert.eq(skipped({ enabled = "yes" }, false), true)
	end)

	suite:case("does not skip a file for an ignoreFiles option, which lute's per-rule ignores replaced", function(assert)
		assert.eq(skipped({ ignoreFiles = { "a.lua" } }), false)
	end)
end)

test.suite("enabled in a rule", function(suite)
	-- One snippet per rule that the rule reports, so each rule can be run with `enabled` set both ways.
	local TYPES = helpers.config({ dump = "tests/fixtures/types-dump.json" })
	local PART = 'local p = Instance.new("Part")\n'
	local CASES: { [string]: { src: string, globals: { [string]: unknown }?, options: { [string]: unknown }? } } = {
		assign_to_readonly = { src = PART .. 'p.ClassName = "Foo"' },
		color3_new_out_of_range = { src = "local _ = Color3.new(255, 0, 0)" },
		comparison_type_mismatch = { src = PART .. "local _ = p.Name == 5", globals = TYPES },
		connect_in_loop = { src = PART .. "while true do p.Touched:Connect(print) end" },
		deprecated_api = { src = "wait(1)" },
		dot_method_call = { src = PART .. "p.Destroy()" },
		invalid_class_name = { src = 'local _ = Instance.new("Prat")' },
		literal_argument_type = { src = PART .. 'p:IsDescendantOf("x")', globals = TYPES },
		not_scriptable_member = { src = 'local h = Instance.new("Accessory")\nlocal s = h.BackendAccoutrementState' },
		prefer_canonical_case = { src = PART .. "local _ = p.anchored" },
		prefer_enum_item = { src = PART .. 'p.Material = "Plastic"', globals = TYPES },
		prefer_udim2_from_scale_or_offset = { src = "local _ = UDim2.new(1, 0, 1, 0)" },
		property_type_mismatch = { src = PART .. "p.Size = 5", globals = TYPES },
		restricted_security = { src = "game:GetService('Selection'):Get()" },
		service_via_dot = { src = "local _ = game.Players" },
		-- Off by default, so the case turns it on.
		services_at_top = {
			src = 'local Workspace = game:GetService("Workspace")\nlocal Players = game:GetService("Players")\nprint(Players, Workspace)\n',
			options = { enabled = true },
		},
		suspicious_udim2_new = { src = "local _ = UDim2.new(1, 1)" },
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
				assert.neq(CASES[name], nil, `{name} has no case; add one to CASES`)
			end
		end
	end)
end)
