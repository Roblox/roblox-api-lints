--!strict
local test = require("@std/test")


local helpers = require("./helpers")
local FIXTURE = helpers.FIXTURE
local config = helpers.config
local messages = helpers.messages

test.suite("statics the engine has but the data does not list", function(suite)
	local unknownDatatypeMember = require("@rules/unknown_datatype_member")

	suite:case("accepts the lowercase min and max statics", function(assert)
		local src = "local a = Vector2.max(x, y)\nlocal b = Vector3.min(x, y)\nlocal c = Vector3.max(x, y)"
		assert.eq(#messages(unknownDatatypeMember, src), 0)
	end)

	suite:case("does not accept lowercase statics the engine lacks", function(assert)
		assert.eq(#messages(unknownDatatypeMember, "local a = Vector3.dot(x, y)\nlocal b = Vector2.lerp(x, y, 0.5)"), 2)
	end)

	suite:case("adds them to documentation-only data too", function(assert)
		local globals = config({ docs = FIXTURE })
		assert.eq(#messages(unknownDatatypeMember, "local a = Vector3.max(x, y)", globals), 0)
		assert.eq(#messages(unknownDatatypeMember, "local a = Vector3.dot(x, y)", globals), 1)
	end)
end)
