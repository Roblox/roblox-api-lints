--!strict
local test = require("@std/test")

local suspiciousUdim2New = require("@rules/suspicious_udim2_new")

local helpers = require("@tests/helpers")
local violations = helpers.violations

local function check(src: string): { any }
	return violations(suspiciousUdim2New, src)
end

test.suite("suspicious_udim2_new", function(suite)
	suite:case("reports one, two or three arguments", function(assert)
		assert.eq(#check("local _ = UDim2.new(1)"), 1)
		assert.eq(#check("local _ = UDim2.new(1, 1)"), 1)
		assert.eq(#check("local _ = UDim2.new(1, 0, 1)"), 1)
		assert.eq(#check("local _ = UDim2.new(a, b, c)"), 1)
	end)

	suite:case("is a warning that names the two documented forms and the count", function(assert)
		local found = check("local _ = UDim2.new(1, 1)")
		assert.eq(found[1].severity, "warning")
		assert.eq(found[1].lintname, "suspicious_udim2_new")
		assert.neq(string.find(found[1].message, "four numbers", 1, true), nil)
		assert.neq(string.find(found[1].message, "two UDim values, not 2", 1, true), nil)
		assert.neq(string.find(check("local _ = UDim2.new(1, 0, 1)")[1].message, "not 3", 1, true), nil)
		assert.neq(found[1].target, nil)
		assert.eq(found[1].suggestedfix, nil)
	end)

	suite:case("leaves the two valid forms", function(assert)
		assert.eq(#check("local _ = UDim2.new(1, 0, 1, 0)"), 0)
		assert.eq(#check("local _ = UDim2.new()"), 0)
		assert.eq(#check("local _ = UDim2.new(UDim.new(1, 0), UDim.new(0, 8))"), 0)
	end)

	suite:case("leaves two arguments when neither is a number literal, since they may be UDim values", function(assert)
		assert.eq(#check("local _ = UDim2.new(a, b)"), 0)
		assert.eq(#check("local _ = UDim2.new(size.X, size.Y)"), 0)
		assert.eq(#check("local _ = UDim2.new(UDim.new(1, 0), y)"), 0)
		-- One number literal is enough to say it is not the two-UDim form.
		assert.eq(#check("local _ = UDim2.new(1, y)"), 1)
		assert.eq(#check("local _ = UDim2.new(x, -1)"), 1)
	end)

	suite:case("leaves a call whose argument count is unknown", function(assert)
		assert.eq(#check("local _ = UDim2.new(unpack(args))"), 0)
		assert.eq(#check("local _ = UDim2.new(1, ...)"), 0)
		assert.eq(#check("local _ = UDim2.new(table.unpack(args))"), 0)
		assert.eq(#check("local _ = UDim2.new(getSize())"), 0)
		assert.eq(#check("local _ = UDim2.new(self:sizeFor(x))"), 0)
		assert.eq(#check("local _ = UDim2.new(1, f())"), 0)
		assert.eq(#check("local _ = UDim2.new(0, 0, layout())"), 0)
		-- Parentheses cut a call to one value, and a call before the last argument is one value.
		assert.eq(#check("local _ = UDim2.new((getSize()))"), 1)
		assert.eq(#check("local _ = UDim2.new(f(), 1)"), 1)
	end)

	suite:case("leaves more than four arguments, which is a different mistake", function(assert)
		assert.eq(#check("local _ = UDim2.new(1, 0, 1, 0, 0)"), 0)
	end)

	suite:case("leaves other constructors and receivers", function(assert)
		assert.eq(#check("local _ = UDim2.fromScale(1)"), 0)
		assert.eq(#check("local _ = UDim.new(1)"), 0)
		assert.eq(#check("local _ = other.UDim2.new(1, 1)"), 0)
		assert.eq(#check("local _ = UDim2:new(1, 1)"), 0)
	end)

	suite:case("reports each call", function(assert)
		assert.eq(#check("local a, b = UDim2.new(1, 1), UDim2.new(1, 0, 1)"), 2)
	end)
end)
