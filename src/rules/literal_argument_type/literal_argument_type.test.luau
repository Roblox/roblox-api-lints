--!strict
local test = require("@std/test")

local literalArgumentType = require("@rules/literal_argument_type")

local helpers = require("@tests/helpers")
local config = helpers.config
local docsOnly = helpers.docsOnly
local violations = helpers.violations

local TYPES = config({ dump = "tests/fixtures/types-dump.json" })

local function check(src: string): { any }
	return violations(literalArgumentType, 'local p = Instance.new("Part")\n' .. src, nil, TYPES)
end

test.suite("literal_argument_type", function(suite)
	suite:case("reports a string or table passed as a bool as an error", function(assert)
		local found = check("p:FindFirstChild('a', 'x')")
		assert.eq(#found, 1)
		assert.eq(found[1].severity, "error")
		assert.neq(
			string.find(found[1].message, "Instance:FindFirstChild argument #2: bool expected, got a string", 1, true),
			nil
		)
		assert.eq(#check("p:FindFirstChild('a', {})"), 1)
		assert.eq(#check("p:FindFirstChild('a', 1)"), 0)
		assert.eq(#check("p:FindFirstChild('a', nil)"), 0)
	end)

	suite:case("warns when a boolean or table is passed as a string, but not a number", function(assert)
		local found = check("p:FindFirstChild(true)")
		assert.eq(#found, 1)
		assert.eq(found[1].severity, "warning")
		assert.eq(#check("p:FindFirstChild({})"), 1)
		assert.eq(#check("p:FindFirstChild(5)"), 0)
	end)

	suite:case("reports a non-Instance literal passed as an Instance", function(assert)
		assert.eq(#check("p:IsDescendantOf('x')"), 1)
		assert.eq(#check("p:IsDescendantOf(5)"), 1)
		assert.eq(#check("p:IsDescendantOf(true)"), 1)
		assert.eq(#check("p:IsDescendantOf(nil)"), 0)
		assert.eq(#check("p:IsDescendantOf(workspace)"), 0)
	end)

	suite:case("reports a non-numeric string or a table passed as a number, but not a boolean", function(assert)
		assert.eq(#check("p:Scale('abc')"), 1)
		assert.eq(#check("p:Scale({})"), 1)
		assert.eq(#check("p:Scale('2')"), 0)
		assert.eq(#check("p:Scale(true)"), 0)
		assert.eq(#check("p:Scale(2)"), 0)
	end)

	suite:case("reports a primitive passed as a datatype", function(assert)
		assert.eq(#check("p:MoveTo(5)"), 1)
		assert.eq(#check("p:MoveTo('x')"), 1)
		assert.eq(#check("p:MoveTo(Vector3.zero)"), 0)
	end)

	suite:case("only rejects a boolean or table for an enum, not an unknown name", function(assert)
		assert.eq(#check("p:SetMaterial(true)"), 1)
		assert.eq(#check("p:SetMaterial('Plastic')"), 0)
		assert.eq(#check("p:SetMaterial('Nope')"), 0)
	end)

	suite:case("does not check a Variant parameter", function(assert)
		assert.eq(#check("p:SetAttribute('a', {})\np:SetAttribute('a', 1)"), 0)
	end)

	suite:case("does not check a hand-parsed function", function(assert)
		assert.eq(#check("p:WaitForChild(5)\np:WaitForChild({})"), 0)
	end)

	suite:case("skips arguments that are not literals or have no parameter", function(assert)
		assert.eq(#check("local s = 'x'\np:FindFirstChild('a', s)\np:FindFirstChild('a', true, 'extra', {})"), 0)
	end)

	suite:case("sees through parentheses and casts", function(assert)
		assert.eq(#check("p:IsDescendantOf(('x'))\np:IsDescendantOf('x' :: any)"), 2)
	end)

	suite:case("checks the lowercase alias like the engine", function(assert)
		assert.eq(#check("p:isDescendantOf('x')"), 1)
	end)

	suite:case("reports each bad argument", function(assert)
		assert.eq(#check("p:FindFirstChild({}, {})"), 2)
	end)

	suite:case("skips a call on a lower-bound receiver whose subclasses disagree on the type", function(assert)
		local src = "local function f(b: BasePart)\n\tb:Pick('x')\n\tb:Pick(1)\nend"
		assert.eq(#violations(literalArgumentType, src, nil, TYPES), 0)
		-- On an exact receiver the declaration is known.
		assert.eq(#check("p:Pick('x')"), 1)
	end)

	suite:case("only checks method calls on a resolved receiver", function(assert)
		assert.eq(#check("local t = {}\nt:IsDescendantOf('x')\np.IsDescendantOf(p, 'x')"), 0)
	end)

	suite:case("has nothing to report without a dump", function(assert)
		assert.eq(
			#violations(literalArgumentType, 'local p = Instance.new("Part")\np:IsDescendantOf("x")', nil, docsOnly()),
			0
		)
	end)
end)
