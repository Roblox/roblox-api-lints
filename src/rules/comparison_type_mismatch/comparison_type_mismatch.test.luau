--!strict
local test = require("@std/test")

local comparisonTypeMismatch = require("@rules/comparison_type_mismatch")

local helpers = require("@tests/helpers")
local config = helpers.config
local docsOnly = helpers.docsOnly
local fixes = helpers.fixes
local violations = helpers.violations

local TYPES = config({ dump = "tests/fixtures/types-dump.json" })

local function check(src: string): { any }
	return violations(comparisonTypeMismatch, 'local p = Instance.new("Part")\n' .. src, nil, TYPES)
end

test.suite("comparison_type_mismatch", function(suite)
	suite:case("reports an enum property compared with a string, with a fix", function(assert)
		local found = check("local _ = p.Material == 'Plastic'")
		assert.eq(#found, 1)
		assert.eq(found[1].severity, "error")
		assert.neq(
			string.find(
				found[1].message,
				"BasePart.Material is an Enum.Material, so comparing it with a string is always false",
				1,
				true
			),
			nil
		)
		assert.eq(found[1].suggestedfix.fix, "Enum.Material.Plastic")
	end)

	suite:case("has no fix for a string that is not an item, or for a number", function(assert)
		assert.eq(check("local _ = p.Material == 'Nope'")[1].suggestedfix, nil)
		assert.eq(#check("local _ = p.Material == 256"), 1)
		assert.eq(check("local _ = p.Material == 256")[1].suggestedfix, nil)
	end)

	suite:case("says always true for ~=", function(assert)
		local found = check("local _ = p.Material ~= 'Plastic'")
		assert.eq(#found, 1)
		assert.neq(string.find(found[1].message, "is always true", 1, true), nil)
	end)

	suite:case("finds the literal on either side", function(assert)
		assert.eq(#check("local _ = 'Plastic' == p.Material"), 1)
		assert.eq(#check("local _ = 5 ~= p.Name"), 1)
	end)

	suite:case("reports mismatched primitives and datatypes", function(assert)
		assert.eq(#check("local _ = p.Name == 5"), 1)
		assert.eq(#check("local _ = p.Anchored == 'true'"), 1)
		assert.eq(#check("local _ = p.Anchored == 1"), 1)
		assert.eq(#check("local _ = p.Transparency == '0'"), 1)
		assert.eq(#check("local _ = p.Transparency == true"), 1)
		assert.eq(#check("local _ = p.Size == 5"), 1)
		assert.eq(#check("local _ = p.Parent == 'x'"), 1)
	end)

	suite:case("accepts a literal of the property's own type", function(assert)
		assert.eq(#check("local _ = p.Name == 'x'\nlocal _ = p.Anchored == true\nlocal _ = p.Transparency == 0"), 0)
	end)

	suite:case("accepts the correct enum forms and comparisons through a member", function(assert)
		assert.eq(#check("local _ = p.Material == Enum.Material.Plastic\nlocal _ = p.Material.Name == 'Plastic'"), 0)
	end)

	suite:case("leaves comparisons with nil alone", function(assert)
		assert.eq(#check("local _ = p.Parent == nil\nlocal _ = p.Name ~= nil\nlocal _ = p.Material == nil"), 0)
	end)

	suite:case("leaves other operators and non-literal sides alone", function(assert)
		assert.eq(
			#check("local x = 'a'\nlocal _ = p.Material == x\nlocal _ = p.Transparency < 'a'\nlocal _ = p.Name == f()"),
			0
		)
	end)

	suite:case("sees through parentheses and casts on either side", function(assert)
		assert.eq(#check("local _ = p.Material == ('Plastic')\nlocal _ = p.Name == (5 :: any)"), 2)
		assert.eq(#check("local _ = (p.Material) == 'Plastic'\nlocal _ = (p.Name :: any) == 5"), 2)
	end)

	suite:case("says an Instance, not a Instance", function(assert)
		local found = check("local _ = p.Parent == 'x'")
		assert.eq(#found, 1)
		assert.neq(string.find(found[1].message, "Instance.Parent is an Instance, so", 1, true), nil)
		assert.neq(string.find(check("local _ = p.Anchored == 1")[1].message, "is a bool, so", 1, true), nil)
	end)

	suite:case("offers no fix when a local named Enum is declared", function(assert)
		local found = check("local Enum = {}\nlocal _ = p.Material == 'Plastic'")
		assert.eq(#found, 1)
		assert.eq(found[1].suggestedfix, nil)
		assert.eq(#check("local function f(Enum) return p.Material == 'Plastic' end"), 1)
		assert.eq(check("local function f(Enum) return p.Material == 'Plastic' end")[1].suggestedfix, nil)
	end)

	suite:case("applies the fix", function(assert)
		assert.eq(
			fixes(comparisonTypeMismatch, 'local p = Instance.new("Part")\nlocal _ = p.Material == "Brick"'),
			{ "Enum.Material.Brick" }
		)
	end)

	suite:case("does not crash on a method definition, whose implicit self has no name", function(assert)
		local found = check("local C = {}\nfunction C:run() local _ = self; local _ = p.Material == 'Plastic' end")
		assert.eq(#found, 1)
		assert.eq(found[1].suggestedfix.fix, "Enum.Material.Plastic")
	end)

	suite:case("ignores receivers that are not engine instances and members it does not know", function(assert)
		assert.eq(#check("local t = {}\nlocal _ = t.Name == 5\nlocal _ = p.Nope == 5"), 0)
	end)

	suite:case("has nothing to report without a dump", function(assert)
		assert.eq(
			#violations(
				comparisonTypeMismatch,
				'local p = Instance.new("Part")\nlocal _ = p.Name == 5',
				nil,
				docsOnly()
			),
			0
		)
	end)
end)
