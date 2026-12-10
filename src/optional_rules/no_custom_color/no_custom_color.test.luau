--!strict
local test = require("@std/test")

local noCustomColor = require("@optional_rules/no_custom_color")

local helpers = require("@tests/helpers")
local violations = helpers.violations

local function check(src: string): { any }
	return violations(noCustomColor, src)
end

test.suite("no_custom_color", function(suite)
	suite:case("reports each way of building a color", function(assert)
		assert.eq(#check("local _ = Color3.new(1, 0, 0)"), 1)
		assert.eq(#check("local _ = Color3.new(255, 0, 0)"), 1)
		assert.eq(#check("local _ = Color3.new(255 / 255, 0, 0)"), 1)
		assert.eq(#check("local _ = Color3.new(a, b, c)"), 1)
		assert.eq(#check("local _ = Color3.new()"), 1)
		assert.eq(#check("local _ = Color3.fromRGB(255, 0, 0)"), 1)
		assert.eq(#check("local _ = Color3.fromHSV(0.5, 1, 1)"), 1)
		assert.eq(#check('local _ = Color3.fromHex("#282828")'), 1)
	end)

	suite:case("is a warning with the call's name, a docs link and no fix", function(assert)
		local found = check("local _ = Color3.fromRGB(1, 2, 3)")
		assert.eq(found[1].lintname, "no_custom_color")
		assert.eq(found[1].severity, "warning")
		assert.neq(string.find(found[1].message, "Color3.fromRGB", 1, true), nil)
		assert.neq(found[1].target, nil)
		assert.eq(found[1].suggestedfix, nil)
	end)

	suite:case("reports every call, including one inside another", function(assert)
		assert.eq(#check("local a, b = Color3.fromRGB(1, 2, 3), Color3.fromHex('#fff')"), 2)
		assert.eq(#check("local _ = Color3.new(Color3.fromRGB(1, 2, 3).R, 0, 0)"), 2)
		assert.eq(#check("local function f()\n\treturn Color3.fromRGB(1, 2, 3)\nend"), 1)
		assert.eq(#check("local _ = typeof(Color3.fromRGB(1, 2, 3))"), 1)
	end)

	suite:case("leaves colors that are not built from components", function(assert)
		assert.eq(#check("local _ = theme.Primary"), 0)
		assert.eq(#check("local _ = Color3.new"), 0)
		assert.eq(#check("local make = Color3.fromRGB\nlocal _ = make(1, 2, 3)"), 0)
		assert.eq(#check("local _ = part.Color:Lerp(other, 0.5)"), 0)
		assert.eq(#check("local _ = BrickColor.new(1, 0, 0)"), 0)
		assert.eq(#check("local _ = Color3.White()"), 0)
		assert.eq(#check("local _ = Color3.toHSV(theme.Primary)"), 0)
		assert.eq(#check("local _ = Color3:new(1, 0, 0)"), 0)
	end)

	suite:case("leaves a Color3 that is not the engine's", function(assert)
		assert.eq(#check("local Color3 = {}\nlocal _ = Color3.new(1, 0, 0)"), 0)
		assert.eq(#check("local _ = theme.Color3.new(1, 0, 0)"), 0)
		assert.eq(#check("local function f(Color3)\n\treturn Color3.fromRGB(1, 2, 3)\nend"), 0)
	end)

	suite:case("leaves a type-level typeof, which is never evaluated", function(assert)
		assert.eq(#check("type C = typeof(Color3.fromRGB(1, 2, 3))"), 0)
		assert.eq(#check("local c: typeof(Color3.fromRGB(1, 2, 3)) = nil"), 0)
	end)

	suite:case("still reports Color3 constructors under a dump-only config", function(assert)
		local dumpOnly = helpers.config({ dump = helpers.DUMP })
		assert.eq(#violations(noCustomColor, "local _ = Color3.fromRGB(255, 0, 0)", nil, dumpOnly), 1)
		assert.eq(#violations(noCustomColor, "local _ = Color3.toHSV(theme.Primary)", nil, dumpOnly), 0)
	end)
end)
