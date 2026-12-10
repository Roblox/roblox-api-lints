--!strict
local test = require("@std/test")

local assignToLibraryProperty = require("@rules/assign_to_library_property")

local helpers = require("@tests/helpers")
local violations = helpers.violations

local function check(src: string, globals: { [string]: unknown }?): { any }
	return violations(assignToLibraryProperty, src, nil, globals)
end

test.suite("assign_to_library_property", function(suite)
	suite:case("reports an assignment to a library property", function(assert)
		local found = check("math.pi = 3")
		assert.eq(#found, 1)
		assert.eq(found[1].severity, "error")
		assert.eq(found[1].lintname, "assign_to_library_property")
		assert.neq(string.find(found[1].message, "math.pi is read-only", 1, true), nil)
		assert.eq(found[1].target, "https://create.roblox.com/docs/reference/engine/libraries/math")
		assert.eq(found[1].suggestedfix, nil)
		assert.eq(#check("math.huge = 1"), 1)
		assert.eq(#check("utf8.charpattern = '.'"), 1)
		assert.eq(#check("vector.zero = vector.create(1, 1, 1)"), 1)
		assert.eq(#check("vector.one += vector.one"), 1)
		assert.eq(#check("math.pi += 1"), 1)
		assert.eq(#check("function math.pi() end"), 1)
		assert.eq(#check("function math:pi() end"), 1)
		assert.eq(#check("(math).pi = 3"), 1)
		assert.eq(#check("(math :: any).pi = 3"), 1)
		assert.eq(#check("local a\nmath.pi, a = 3, 1"), 1)
		assert.eq(#check("math.pi, math.e = 3, 2"), 2)
	end)

	suite:case("leaves reads, locals, and other tables", function(assert)
		assert.eq(#check("local x = math.pi"), 0)
		assert.eq(#check("local x = math.pi\nx = 3"), 0)
		assert.eq(#check("local math = {}\nmath.pi = 3"), 0)
		assert.eq(#check("local t = {}\nt.pi = 3"), 0)
		assert.eq(#check("local t = {}\nt.math.pi = 3"), 0)
		assert.eq(#check("math.foo = 3"), 0)
		assert.eq(#check("Vector3.zero = Vector3.one"), 0)
	end)

	suite:case("reads properties from the docs", function(assert)
		assert.eq(#check("math.pi = 3", helpers.docsOnly()), 1)
		assert.eq(#check("math.abs = 3", helpers.docsOnly()), 0)
		assert.eq(#check("utf8.charpattern = ''", helpers.docsOnly()), 0)
	end)

	suite:case("known gaps", function(assert)
		assert.eq(#check("math.abs = math.abs"), 0)
		assert.eq(#check("function math.abs() end"), 0)
		assert.eq(#check('math["pi"] = 3'), 0)
		assert.eq(#check("local m = math\nm.pi = 3"), 0)
	end)
end)
