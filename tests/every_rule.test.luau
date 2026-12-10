--!strict
local test = require("@std/test")

local fs = require("@std/fs")
local parser = require("@std/syntax/parser")
local path = require("@std/path")

local helpers = require("./helpers")

test.suite("every rule", function(suite)
	-- One snippet per rule that the rule reports, including the optional ones lute loads only from `rulepaths`.
	local TYPES = helpers.config({ dump = "tests/fixtures/types-dump.json" })
	local PART = 'local p = Instance.new("Part")\n'
	local CASES: { [string]: { src: string, globals: { [string]: unknown }?, options: { [string]: unknown }? } } = {
		assign_to_datatype = { src = "Vector3.zero = Vector3.one" },
		assign_to_library_property = { src = "math.pi = 3" },
		assign_to_readonly = { src = PART .. 'p.ClassName = "Foo"' },
		changed_event_single_property = {
			src = PART .. 'p.Changed:Connect(function(prop) if prop == "Position" then end end)',
		},
		color3_new_out_of_range = { src = "local _ = Color3.new(255, 0, 0)" },
		comparison_type_mismatch = { src = PART .. "local _ = p.Name == 5", globals = TYPES },
		connect_in_loop = { src = PART .. "while true do p.Touched:Connect(print) end" },
		deprecated_api = { src = "wait(1)" },
		dot_method_call = { src = PART .. "p.Destroy()" },
		enum_from_argument = { src = "Enum.Material:FromName(5)" },
		instance_new_parent_argument = { src = 'Instance.new("Part", workspace)' },
		invalid_class_name = { src = 'local _ = Instance.new("Prat")' },
		literal_argument_type = { src = PART .. 'p:IsDescendantOf("x")', globals = TYPES },
		not_scriptable_member = { src = 'local h = Instance.new("Accessory")\nlocal s = h.BackendAccoutrementState' },
		prefer_canonical_case = { src = PART .. "local _ = p.anchored" },
		prefer_enum_item = { src = PART .. 'p.Material = "Plastic"', globals = TYPES },
		prefer_udim2_from_scale_or_offset = { src = "local _ = UDim2.new(1, 0, 1, 0)" },
		property_type_mismatch = { src = PART .. "p.Size = 5", globals = TYPES },
		restricted_security = { src = "game:GetService('Selection'):Get()" },
		service_via_dot = { src = "local _ = game.Players" },
		services_at_top = {
			src = 'local Workspace = game:GetService("Workspace")\nlocal Players = game:GetService("Players")\nprint(Players, Workspace)\n',
		},
		suspicious_udim2_new = { src = "local _ = UDim2.new(1, 1)" },
		unknown_datatype_member = { src = "local _ = Vector3.nwe(1, 2, 3)" },
		unknown_enum = { src = "local _ = Enum.Matrial.Plastic" },
		unknown_member = { src = PART .. "p:Destory()" },
		unsafe_in_parallel = {
			src = PART
				.. "game:GetService('RunService').Heartbeat:ConnectParallel(function()\n\tp:ApplyImpulse(Vector3.one)\nend)",
		},
		unused_return_value = { src = "Vector3.new(1, 2, 3)" },
		wait_for_child_no_timeout = { src = PART .. 'p:WaitForChild("Mesh")' },
		wrong_argument_count = { src = PART .. "p:FindFirstChild()" },
		yield_in_unyieldable = { src = "table.sort({}, function(a, b) task.wait() return true end)" },
	}

	-- Rule files live in src/rules (on whenever that folder is in `rulepaths`) or src/optional_rules (on only when a
	-- project lists the file); the folder, not an option, decides.
	local FOLDERS = { rules = "src/rules", optional_rules = "src/optional_rules" }

	local function ruleNames(): { [string]: string }
		local names = {}
		for alias, folder in FOLDERS do
			for _, file in fs.listDirectory(folder) do
				if file.name:match("%.luau$") then
					names[(file.name:gsub("%.luau$", ""))] = alias
				end
			end
		end
		return names
	end

	suite:case("every rule reports its case with no options set", function(assert)
		for name, alias in ruleNames() do
			local case = CASES[name]
			if case then
				local rule = require(`@{alias}/{name}`)
				local found = rule.lint(
					parser.parse(case.src).root,
					path.resolve("src/a.lua"),
					{ globals = case.globals or {}, options = case.options or {} }
				)
				assert.eq(#found > 0, true, `{name}: should report its case`)
			end
		end
	end)

	suite:case("the table above has a case for every rule, so a new rule cannot be left out", function(assert)
		for name in ruleNames() do
			assert.neq(CASES[name], nil, `{name} has no case; add one to CASES`)
		end
	end)

	-- Legacy rules whose test suites live in tests/rules.test.luau instead of their own file.
	local COMBINED_TESTS: { [string]: true } = {
		invalid_class_name = true,
		unknown_member = true,
	}

	suite:case("every rule has a doc page and a test file", function(assert)
		for name, alias in ruleNames() do
			local docPath = `{FOLDERS[alias]}/{name}.md`
			assert.eq(fs.exists(docPath), true, `{name} has no doc page at {docPath}`)
			local testPath = `tests/{name}.test.luau`
			if not COMBINED_TESTS[name] then
				assert.eq(fs.exists(testPath), true, `{name} has no test file at {testPath}`)
			end
		end
	end)
end)
