--!strict
local test = require("@std/test")

local rule = require("@optional_rules/prefer_attributes_over_value_objects")

local helpers = require("@tests/helpers")
local violations = helpers.violations

local function check(src: string): { any }
	return violations(rule, src)
end

test.suite("prefer_attributes_over_value_objects", function(suite)
	suite:case("reports ValueBase classes whose types attributes support", function(assert)
		for _, className in
			{
				"BoolValue",
				"BrickColorValue",
				"CFrameValue",
				"Color3Value",
				"IntValue",
				"NumberValue",
				"StringValue",
				"Vector3Value",
			}
		do
			local found = check(`local _ = Instance.new("{className}")`)
			assert.eq(#found, 1, `expected {className} to be reported`)
			assert.eq(found[1].severity, "info")
			assert.eq(found[1].lintname, "prefer_attributes_over_value_objects")
			assert.neq(string.find(found[1].message, "SetAttribute", 1, true), nil)
			assert.neq(found[1].target, nil)
		end
	end)

	suite:case("leaves ObjectValue, RayValue, and non-ValueBase classes alone", function(assert)
		assert.eq(#check('local _ = Instance.new("ObjectValue")'), 0)
		assert.eq(#check('local _ = Instance.new("RayValue")'), 0)
		assert.eq(#check('local _ = Instance.new("Folder")'), 0)
		assert.eq(#check('local Instance = { new = function() end }\nlocal _ = Instance.new("StringValue")'), 0)
	end)
end)
