--!strict
local test = require("@std/test")

local preferEnumItem = require("@rules/prefer_enum_item")

local helpers = require("@tests/helpers")
local config = helpers.config
local docsOnly = helpers.docsOnly
local violations = helpers.violations

local TYPES = config({ dump = "tests/fixtures/types-dump.json" })

local function check(src: string): { any }
	return violations(preferEnumItem, 'local p = Instance.new("Part")\n' .. src, nil, TYPES)
end

test.suite("prefer_enum_item", function(suite)
	suite:case("reports an item name assigned to an enum property, with a fix", function(assert)
		local found = check("p.Material = 'Plastic'")
		assert.eq(#found, 1)
		assert.eq(found[1].severity, "info")
		assert.eq(found[1].suggestedfix.fix, "Enum.Material.Plastic")
		assert.neq(
			string.find(
				found[1].message,
				'BasePart.Material accepts the item name "Plastic" as a string, but the standard form is Enum.Material.Plastic',
				1,
				true
			),
			nil
		)
	end)

	suite:case("reports an item name passed to an enum parameter", function(assert)
		local found = check("p:SetMaterial('Brick')")
		assert.eq(#found, 1)
		assert.eq(found[1].suggestedfix.fix, "Enum.Material.Brick")
		assert.neq(string.find(found[1].message, "BasePart:SetMaterial", 1, true), nil)
	end)

	suite:case("puts the fix in parentheses for a call written without them", function(assert)
		local compact = check("p:SetMaterial'Brick'")
		assert.eq(#compact, 1)
		assert.eq(compact[1].suggestedfix.fix, "(Enum.Material.Brick)")
		assert.eq(check("p:SetMaterial 'Brick'")[1].suggestedfix.fix, "(Enum.Material.Brick)")
		assert.eq(check("p:SetMaterial('Brick')")[1].suggestedfix.fix, "Enum.Material.Brick")
		assert.eq(check("p.Material = 'Brick'")[1].suggestedfix.fix, "Enum.Material.Brick")
	end)

	suite:case("leaves the enum item form alone", function(assert)
		assert.eq(#check("p.Material = Enum.Material.Plastic\np:SetMaterial(Enum.Material.Brick)"), 0)
	end)

	suite:case("leaves numbers, booleans, nil and non-literals alone", function(assert)
		assert.eq(
			#check("local m = 'Plastic'\np.Material = 256\np.Material = m\np.Material = nil\np.Material = true"),
			0
		)
	end)

	suite:case("leaves a string that is not an item to the other rules", function(assert)
		assert.eq(#check("p.Material = 'Plastc'\np:SetMaterial('Nope')"), 0)
	end)

	suite:case("does not report a deprecated item, whose replacement would be as deprecated", function(assert)
		assert.eq(#check("p.Material = 'Old'\np:SetMaterial('Old')"), 0)
	end)

	suite:case("does not report a string for a property that is not an enum", function(assert)
		assert.eq(#check("p.Name = 'Plastic'\np:FindFirstChild('Plastic')"), 0)
	end)

	suite:case("sees through parentheses and casts", function(assert)
		assert.eq(#check("p.Material = ('Plastic')\np:SetMaterial('Brick' :: any)"), 2)
	end)

	suite:case("offers no fix when a local named Enum is declared", function(assert)
		local found = check("local Enum = {}\np.Material = 'Plastic'")
		assert.eq(#found, 1)
		assert.eq(found[1].suggestedfix, nil)
	end)

	suite:case("does not crash on a method definition, whose implicit self has no name", function(assert)
		local found = check("local C = {}\nfunction C:run() local _ = self; p.Material = 'Plastic' end")
		assert.eq(#found, 1)
		assert.eq(found[1].suggestedfix.fix, "Enum.Material.Plastic")
	end)

	suite:case("leaves a lowercase property name to prefer_canonical_case", function(assert)
		assert.eq(#check("p.material = 'Plastic'"), 0)
	end)

	suite:case("only checks receivers that resolve to an engine class", function(assert)
		assert.eq(#check("local t = {}\nt.Material = 'Plastic'\nt:SetMaterial('Brick')"), 0)
	end)

	suite:case("has nothing to report without a dump", function(assert)
		assert.eq(
			#violations(preferEnumItem, 'local p = Instance.new("Part")\np.Material = "Plastic"', nil, docsOnly()),
			0
		)
	end)
end)
