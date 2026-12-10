--!strict
local test = require("@std/test")

local propertyTypeMismatch = require("@rules/property_type_mismatch")

local helpers = require("@tests/helpers")
local config = helpers.config
local docsOnly = helpers.docsOnly
local violations = helpers.violations

local TYPES = config({ dump = "tests/fixtures/types-dump.json" })

local function check(src: string): { any }
	return violations(propertyTypeMismatch, 'local p = Instance.new("Part")\n' .. src, nil, TYPES)
end

test.suite("property_type_mismatch", function(suite)
	suite:case("reports a literal a datatype property cannot hold as an error", function(assert)
		local found = check("p.Size = 5")
		assert.eq(#found, 1)
		assert.eq(found[1].severity, "error")
		assert.neq(string.find(found[1].message, "BasePart.Size: Vector3 expected, got a number", 1, true), nil)
		assert.eq(#check("p.Size = 'x'"), 1)
		assert.eq(#check("p.Size = true"), 1)
		assert.eq(#check("p.Size = {}"), 1)
		assert.eq(#check("p.Size = nil"), 1)
	end)

	suite:case("reports a boolean or table assigned to a string property, but not a number", function(assert)
		assert.eq(#check("p.Name = true"), 1)
		assert.eq(#check("p.Name = {}"), 1)
		assert.eq(#check("p.Name = nil"), 1)
		assert.eq(#check("p.Name = 5"), 0)
	end)

	suite:case("reports a string, number or table assigned to an Instance property, but not nil", function(assert)
		assert.eq(#check("p.Parent = 'x'"), 1)
		assert.eq(#check("p.Parent = 5"), 1)
		assert.eq(#check("p.Parent = nil"), 0)
		assert.eq(#check("p.Parent = workspace"), 0)
	end)

	suite:case("warns when a number property would be set to 0", function(assert)
		local found = check("p.Transparency = true")
		assert.eq(#found, 1)
		assert.eq(found[1].severity, "warning")
		assert.eq(#check("p.Transparency = 'abc'"), 1)
		assert.eq(#check("p.Transparency = '0.5'"), 0)
		assert.eq(#check("p.Transparency = 0.5"), 0)
	end)

	suite:case("accepts any literal for a bool property, which the engine converts", function(assert)
		assert.eq(#check("p.Anchored = 'yes'\np.Anchored = 1\np.Anchored = nil\np.Anchored = {}"), 0)
	end)

	suite:case("checks an enum property's name against its items", function(assert)
		assert.eq(#check("p.Material = 'Plastic'"), 0)
		assert.eq(#check("p.Material = 256"), 0)
		assert.eq(#check("p.Material = Enum.Material.Brick"), 0)
		local found = check("p.Material = 'Plastc'")
		assert.eq(#found, 1)
		assert.neq(string.find(found[1].message, "'Plastc' is not an item of Enum.Material", 1, true), nil)
		assert.eq(#check("p.Material = true"), 1)
		assert.eq(#check("p.Material = nil"), 1)
	end)

	suite:case("skips datatypes that take strings", function(assert)
		assert.eq(#check("p.Texture = 'rbxassetid://1'"), 0)
	end)

	suite:case("skips values that are not literals", function(assert)
		assert.eq(#check("local v = 5\np.Size = v\np.Size = f()\np.Size = Vector3.one * 2"), 0)
	end)

	suite:case("sees through parentheses and casts", function(assert)
		assert.eq(#check("p.Size = (5)\np.Size = 5 :: any"), 2)
	end)

	suite:case("pairs targets with values in a multiple assignment", function(assert)
		local found = check("p.Anchored, p.Size = true, 5")
		assert.eq(#found, 1)
		assert.neq(string.find(found[1].message, "Size", 1, true), nil)
		assert.eq(#check("p.Size, p.Name = f()"), 0)
	end)

	suite:case("leaves read-only properties to assign_to_readonly", function(assert)
		assert.eq(#check("p.ClassName = 5\np.ClassName = true"), 0)
	end)

	suite:case("leaves lowercase names to prefer_canonical_case", function(assert)
		assert.eq(#check("p.size = 5"), 0)
	end)

	suite:case("ignores receivers that are not engine instances and members it does not know", function(assert)
		assert.eq(#check("local t = {}\nt.Size = 5\np.Nope = 5"), 0)
	end)

	suite:case("has nothing to report without a dump", function(assert)
		assert.eq(#violations(propertyTypeMismatch, 'local p = Instance.new("Part")\np.Size = 5', nil, docsOnly()), 0)
	end)
end)
