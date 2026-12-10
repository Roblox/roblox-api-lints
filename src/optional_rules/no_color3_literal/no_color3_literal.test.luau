--!strict
local test = require("@std/test")

local rule = require("@optional_rules/no_color3_literal")

local helpers = require("@tests/helpers")
local violations = helpers.violations

local function check(src: string): { any }
	return violations(rule, src)
end

test.suite("no_color3_literal", function(suite)
	suite:case("reports all four Color3 constructors", function(assert)
		assert.eq(#check("local _ = Color3.new(1, 0, 0)"), 1)
		assert.eq(#check("local _ = Color3.fromRGB(255, 128, 0)"), 1)
		assert.eq(#check("local _ = Color3.fromHSV(0.5, 1, 1)"), 1)
		assert.eq(#check('local _ = Color3.fromHex("#ff00aa")'), 1)
	end)

	suite:case("is an info hint with a docs link and no fix", function(assert)
		local found = check("local _ = Color3.fromRGB(10, 20, 30)")
		assert.eq(#found, 1)
		assert.eq(found[1].severity, "info")
		assert.eq(found[1].lintname, "no_color3_literal")
		assert.neq(string.find(found[1].message, "Color3.fromRGB", 1, true), nil)
		assert.neq(found[1].target, nil)
		assert.eq(found[1].suggestedfix, nil)
	end)

	suite:case("leaves token references, Color3 methods, and shadowed locals alone", function(assert)
		assert.eq(#check("local c = Tokens.Color.Primary\nlocal _ = c:Lerp(Tokens.Color.Secondary, 0.5)"), 0)
		assert.eq(#check('local c = styleSheet:GetAttribute("Surface")'), 0)
		assert.eq(#check("local Color3 = { fromRGB = function() end }\nlocal _ = Color3.fromRGB(1, 2, 3)"), 0)
	end)
end)
