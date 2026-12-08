--!strict
local test = require("@std/test")

local assignToDatatypeConstant = require("@rules/assign_to_datatype_constant")

local helpers = require("./helpers")
local violations = helpers.violations

local function check(src: string, globals: { [string]: unknown }?): { any }
	return violations(assignToDatatypeConstant, src, nil, globals)
end

test.suite("assign_to_datatype_constant", function(suite)
	suite:case("reports an assignment to a datatype constant", function(assert)
		local found = check("Vector3.zero = Vector3.one")
		assert.eq(#found, 1)
		assert.eq(found[1].severity, "error")
		assert.eq(found[1].lintname, "assign_to_datatype_constant")
		assert.neq(string.find(found[1].message, "Vector3.zero is read-only", 1, true), nil)
		assert.neq(found[1].target, nil)
		assert.eq(found[1].suggestedfix, nil)
		assert.eq(#check("CFrame.identity = CFrame.identity"), 1)
		assert.eq(#check("Content.none = Content.none"), 1)
		assert.eq(#check("Vector3.one += Vector3.one"), 1)
		assert.eq(#check("function Vector3.zero() end"), 1)
		assert.eq(#check("function Vector3:one() end"), 1)
		assert.eq(#check("(Vector3).zero = Vector3.one"), 1)
		assert.eq(#check("(Vector3 :: any).zero = Vector3.one"), 1)
		assert.eq(#check("local a\nVector3.zero, a = Vector3.one, 1"), 1)
	end)

	suite:case("leaves reads, locals, and other tables", function(assert)
		assert.eq(#check("local z = Vector3.zero"), 0)
		assert.eq(#check("local v = Vector3.zero\nv = Vector3.one"), 0)
		assert.eq(#check("local v = Vector3.zero\nv.X = 1"), 0)
		assert.eq(#check("local Vector3 = {}\nVector3.zero = Vector3.one"), 0)
		assert.eq(#check("math.pi = 1"), 0)
		assert.eq(#check("Vector3.X = 1"), 0)
	end)

	suite:case("reads constants from the docs", function(assert)
		assert.eq(#check("Vector3.zero = Vector3.one", helpers.docsOnly()), 1)
		assert.eq(#check("Vector3.new = Vector3.new", helpers.docsOnly()), 0)
		assert.eq(#check("CFrame.identity = CFrame.identity", helpers.docsOnly()), 0)
	end)

	suite:case("known gaps", function(assert)
		assert.eq(#check("Vector3.new = Vector3.new"), 0)
		assert.eq(#check("function Vector3.new() end"), 0)
		assert.eq(#check('Vector3["zero"] = Vector3.zero'), 0)
	end)
end)
