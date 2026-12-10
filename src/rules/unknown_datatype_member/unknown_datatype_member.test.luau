--!strict
local test = require("@std/test")

local helpers = require("@tests/helpers")
local FIXTURE = helpers.FIXTURE
local config = helpers.config
local messages = helpers.messages
local fixes = helpers.fixes
local violations = helpers.violations

test.suite("statics the docs do not list", function(suite)
	local unknownDatatypeMember = require("@rules/unknown_datatype_member")

	suite:case("reports Vector2 and Vector3 max and min", function(assert)
		local src = "local a = Vector2.max(x, y)\nlocal b = Vector3.min(x, y)\nlocal c = Vector3.max(x, y)"
		assert.eq(#messages(unknownDatatypeMember, src), 3)
	end)

	suite:case("reports other lowercase statics the docs omit too", function(assert)
		assert.eq(#messages(unknownDatatypeMember, "local a = Vector3.dot(x, y)\nlocal b = Vector2.lerp(x, y, 0.5)"), 2)
	end)

	suite:case("reports them under documentation-only data as well", function(assert)
		local globals = config({ docs = FIXTURE })
		assert.eq(#messages(unknownDatatypeMember, "local a = Vector3.max(x, y)", globals), 1)
		assert.eq(#messages(unknownDatatypeMember, "local a = Vector3.dot(x, y)", globals), 1)
	end)
end)

test.suite("unknown_datatype_member: constructors, fixes and allow option", function(suite)
	local unknownDatatypeMember = require("@rules/unknown_datatype_member")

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
		assert.eq(#violations(unknownDatatypeMember, "math.notreal()", { allow = { "math.notreal" } }), 0)
	end)
end)
