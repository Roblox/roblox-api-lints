--!strict
local test = require("@std/test")

local color3NewOutOfRange = require("@rules/color3_new_out_of_range")

local helpers = require("@tests/helpers")
local violations = helpers.violations

local function check(src: string): { any }
	return violations(color3NewOutOfRange, src)
end

test.suite("color3_new_out_of_range", function(suite)
	suite:case("reports a literal component above 1 or below 0", function(assert)
		assert.eq(#check("local _ = Color3.new(255, 0, 0)"), 1)
		assert.eq(#check("local _ = Color3.new(0, 1.5, 0)"), 1)
		assert.eq(#check("local _ = Color3.new(0, 0, 2)"), 1)
		assert.eq(#check("local _ = Color3.new(-1, 0, 0)"), 1)
		assert.eq(#check("local _ = Color3.new(255, 255, 255)"), 1)
	end)

	suite:case("is a warning that states the documented range and the value", function(assert)
		local found = check("local _ = Color3.new(255, 0, 0)")
		assert.eq(found[1].severity, "warning")
		assert.eq(found[1].lintname, "color3_new_out_of_range")
		assert.neq(
			string.find(found[1].message, "takes components from 0 to 1, but 255 is outside that range", 1, true),
			nil
		)
		assert.neq(string.find(found[1].message, "Color3.fromRGB", 1, true), nil)
		assert.neq(found[1].target, nil)
		assert.neq(string.find(check("local _ = Color3.new(-1, 0, 0)")[1].message, "but -1 is outside", 1, true), nil)
	end)

	suite:case("leaves components within 0 to 1", function(assert)
		assert.eq(#check("local _ = Color3.new(1, 0, 0)"), 0)
		assert.eq(#check("local _ = Color3.new(0.5, 0.5, 0.5)"), 0)
		assert.eq(#check("local _ = Color3.new(0, 0, 0)"), 0)
		assert.eq(#check("local _ = Color3.new()"), 0)
		assert.eq(#check("local _ = Color3.new(1, 1, 1)"), 0)
	end)

	suite:case("does not judge a value it cannot read", function(assert)
		assert.eq(#check("local _ = Color3.new(r, g, b)"), 0)
		assert.eq(#check("local _ = Color3.new(r / 255, g / 255, b / 255)"), 0)
		assert.eq(#check("local _ = Color3.new(c.R * 2, 0, 0)"), 0)
		-- A literal out of range is still reported next to variables.
		assert.eq(#check("local _ = Color3.new(r, 255, b)"), 1)
	end)

	suite:case("leaves a call whose argument count is unknown", function(assert)
		assert.eq(#check("local _ = Color3.new(unpack(c))"), 0)
		assert.eq(#check("local _ = Color3.new(table.unpack(c))"), 0)
		assert.eq(#check("local _ = Color3.new(255, ...)"), 0)
	end)

	suite:case("leaves other constructors and receivers", function(assert)
		assert.eq(#check("local _ = Color3.fromRGB(255, 0, 0)"), 0)
		assert.eq(#check("local _ = Color3.fromHSV(255, 0, 0)"), 0)
		assert.eq(#check("local _ = other.Color3.new(255, 0, 0)"), 0)
		assert.eq(#check("local _ = Color.new(255, 0, 0)"), 0)
		assert.eq(#check("local _ = Color3:new(255, 0, 0)"), 0)
	end)

	suite:case("fixes whole-number 0 to 255 values to Color3.fromRGB", function(assert)
		local src = "local c = Color3.new(255, 128, 0)"
		local found = check(src)
		assert.eq(found[1].suggestedfix.fix, "fromRGB")
		assert.eq(helpers.applyFix(src, found[1]), "local c = Color3.fromRGB(255, 128, 0)")
		assert.eq(
			helpers.applyFix("local c = Color3.new(26, 3, 4)", check("local c = Color3.new(26, 3, 4)")[1]),
			"local c = Color3.fromRGB(26, 3, 4)"
		)
	end)

	suite:case("offers no fix for small values above 1, which may be a deliberate overbright color", function(assert)
		local found = check("local _ = Color3.new(2, 3, 4)")
		assert.eq(#found, 1)
		assert.eq(found[1].suggestedfix, nil)
		assert.eq(check("local _ = Color3.new(10, 0, 0)")[1].suggestedfix, nil)
		assert.eq(check("local _ = Color3.new(25, 25, 25)")[1].suggestedfix, nil)
	end)

	suite:case("judges only the three components, not an extra argument", function(assert)
		assert.eq(#check("local _ = Color3.new(0, 0, 0, 255)"), 0)
		assert.eq(#check("local _ = Color3.new(255, 0, 0, 0.5)"), 1)
	end)

	suite:case("offers no fix when the values are not clearly 0 to 255", function(assert)
		assert.eq(check("local _ = Color3.new(2.5, 0, 0)")[1].suggestedfix, nil)
		assert.eq(check("local _ = Color3.new(300, 0, 0)")[1].suggestedfix, nil)
		assert.eq(check("local _ = Color3.new(-1, 0, 0)")[1].suggestedfix, nil)
		assert.eq(check("local _ = Color3.new(255, 0)")[1].suggestedfix, nil)
		assert.eq(check("local _ = Color3.new(r, 255, b)")[1].suggestedfix, nil)
		assert.eq(check("local _ = Color3.new(255, 0, 0, 0)")[1].suggestedfix, nil)
	end)

	suite:case("reports each call", function(assert)
		assert.eq(#check("local a, b = Color3.new(255, 0, 0), Color3.new(0, 255, 0)"), 2)
		assert.eq(#check("local t = { Color3.new(255, 0, 0), Color3.new(0.5, 0.5, 0.5) }"), 1)
	end)
end)
