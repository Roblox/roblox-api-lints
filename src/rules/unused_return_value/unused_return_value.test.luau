--!strict
local test = require("@std/test")

local unusedReturnValue = require("@rules/unused_return_value")

local helpers = require("@tests/helpers")
local violations = helpers.violations

local function check(src: string): { any }
	return violations(unusedReturnValue, src)
end

test.suite("unused_return_value", function(suite)
	suite:case("reports a datatype constructor used as a statement", function(assert)
		assert.eq(#check("Vector3.new(1, 2, 3)"), 1)
		assert.eq(#check("CFrame.new(0, 5, 0)"), 1)
		assert.eq(#check("Color3.new(1, 0, 0)"), 1)
		assert.eq(#check("TweenInfo.new(1)"), 1)
		assert.eq(#check("Random.new()"), 1)
		assert.eq(#check("UDim2.new(1, 0, 1, 0)"), 1)
	end)

	suite:case("reports a static the data says returns a value", function(assert)
		assert.eq(#check("Color3.fromRGB(255, 0, 0)"), 1)
		assert.eq(#check("UDim2.fromScale(1, 1)"), 1)
		assert.eq(#check('Font.fromName("Arial")'), 1)
		assert.eq(#check("CFrame.fromEulerAnglesXYZ(0, 1, 0)"), 1)
		assert.eq(#check("CFrame.lookAt(a, b)"), 1)
		assert.eq(#check("CFrame.Angles(0, 1, 0)"), 1)
		assert.eq(#check("Color3.toHSV(c)"), 1)
		assert.eq(#check("DateTime.now()"), 1)
		assert.eq(#check("Vector3.FromNormalId(Enum.NormalId.Top)"), 1)
		assert.eq(#check("BrickColor.random()"), 1)
		assert.eq(#check("User.fromId(1)"), 1)
		assert.eq(#check("SharedTable.clone(t)"), 1)
	end)

	suite:case("reports Instance.new with only a class name", function(assert)
		assert.eq(#check('Instance.new("Part")'), 1)
		assert.eq(#check("Instance.new(className)"), 1)
	end)

	suite:case("is a warning that names the function and the remedy, with a link and no fix", function(assert)
		local found = check("Vector3.new(1, 2, 3)")
		assert.eq(found[1].severity, "warning")
		assert.eq(found[1].lintname, "unused_return_value")
		assert.neq(string.find(found[1].message, "Vector3.new", 1, true), nil)
		assert.neq(string.find(found[1].message, "Assign it", 1, true), nil)
		assert.neq(found[1].target, nil)
		assert.eq(found[1].suggestedfix, nil)
	end)

	suite:case("reports the call, not the whole statement", function(assert)
		local found = check("do\n\tVector3.new(1, 2, 3)\nend")
		assert.eq(found[1].location.beginLine, 2)
		assert.eq(found[1].location.beginColumn, 2)
	end)

	suite:case("reports each statement", function(assert)
		assert.eq(#check("Vector3.new(1, 2, 3)\nCFrame.new()\nVector3.new()"), 3)
	end)

	suite:case("reports inside a function body and a loop", function(assert)
		assert.eq(#check("local function f()\n\tVector3.new()\nend"), 1)
		assert.eq(#check("for i = 1, 3 do\n\tCFrame.new(i, 0, 0)\nend"), 1)
	end)

	suite:case("leaves a result that is kept, returned or passed on", function(assert)
		assert.eq(#check("local v = Vector3.new(1, 2, 3)"), 0)
		assert.eq(#check("v = Vector3.new(1, 2, 3)"), 0)
		assert.eq(#check("part.Position = Vector3.new(1, 2, 3)"), 0)
		assert.eq(#check("local function f()\n\treturn Vector3.new()\nend"), 0)
		assert.eq(#check("print(Vector3.new())"), 0)
		assert.eq(#check("local t = { Vector3.new() }"), 0)
		assert.eq(#check("local _ = Vector3.new()"), 0)
	end)

	suite:case("leaves a method called on the result", function(assert)
		assert.eq(#check("Vector3.new(1, 2, 3):Cross(a)"), 0)
		assert.eq(#check('Instance.new("Part"):Destroy()'), 0)
	end)

	suite:case("leaves Instance.new with a parent, whose call has an effect", function(assert)
		assert.eq(#check('Instance.new("Part", workspace)'), 0)
		assert.eq(#check('Instance.new("Part", nil)'), 0)
	end)

	suite:case("leaves Instance.new whose argument list may carry a parent", function(assert)
		assert.eq(#check("Instance.new(...)"), 0)
		assert.eq(#check("Instance.new(unpack(args))"), 0)
		assert.eq(#check("Instance.new(classAndParent())"), 0)
		assert.eq(#check("Instance.new()"), 0)
	end)

	suite:case(
		"leaves a function the docs say returns nothing, and calls that are not datatype statics",
		function(assert)
			assert.eq(#check("SharedTable.clear(t)"), 0)
			assert.eq(#check("SharedTable.update(t, 'k', f)"), 0)
			assert.eq(#check("SharedTable.increment(t, 'k', 1)"), 0)
			assert.eq(#check("game:GetService('Players')"), 0)
			assert.eq(#check("table.insert(t, 1)"), 0)
			assert.eq(#check("print(1)"), 0)
		end
	)

	suite:case(
		"follows the docs: a constructor and a returning function, not a void function or a constant",
		function(assert)
			local globals = helpers.docsOnly()
			assert.eq(#violations(unusedReturnValue, "Vector3.new()", nil, globals), 1)
			assert.eq(#violations(unusedReturnValue, "Vector3.clamp(a, b)", nil, globals), 1)
			assert.eq(#violations(unusedReturnValue, "Vector3.drop(a)", nil, globals), 0)
			assert.eq(#violations(unusedReturnValue, "Vector3.zero()", nil, globals), 0)
		end
	)

	suite:case("leaves a name the datatype does not have, which unknown_datatype_member reports", function(assert)
		assert.eq(#check("Vector3.nwe(1, 2, 3)"), 0)
		assert.eq(#check("Vector3.fromNothing()"), 0)
		assert.eq(#check("NotADatatype.new()"), 0)
	end)

	suite:case("leaves other receivers and call forms", function(assert)
		assert.eq(#check("other.Vector3.new(1, 2, 3)"), 0)
		assert.eq(#check("Vector3:new(1, 2, 3)"), 0)
		assert.eq(#check("local Vector3 = require(script.Vector3)\nVector3.new(1, 2, 3)"), 0)
	end)

	suite:case("leaves a docs-only configuration whose datatype has no such name", function(assert)
		assert.eq(#violations(unusedReturnValue, "Instance.new('Part')", nil, helpers.docsOnly()), 0)
	end)

	suite:case("reports discarded values from a never-reassigned local alias", function(assert)
		local found = check("local make = Vector3.new\nmake(1, 2, 3)")
		assert.eq(#found, 1)
		assert.neq(string.find(found[1].message, "Vector3.new", 1, true), nil)
		assert.eq(found[1].location.beginLine, 2)
		assert.eq(#check("local make = (CFrame.new)\nmake()"), 1)
		assert.eq(#check("local make, other = Color3.fromRGB, print\nmake(255, 0, 0)\nother(1)"), 1)
	end)

	suite:case("leaves aliases that may no longer refer to the constructor", function(assert)
		assert.eq(#check("local make = Vector3.new\nmake = print\nmake(1)"), 0)
		assert.eq(#check("local make = Vector3.new\nlocal function f() make = print end\nmake(1)"), 0)
		assert.eq(#check("local make = Vector3.new\nfunction make() end\nmake()"), 0)
		assert.eq(#check("local Vector3 = other\nlocal make = Vector3.new\nmake()"), 0)
		assert.eq(#check("local make = Vector3.new\ndo local make = print\nmake(1) end"), 0)
		assert.eq(#check("local make = Vector3.new\nlocal function f(make) make() end"), 0)
		assert.eq(#check("local make = factory()\nmake()"), 0)
	end)

	suite:case("applies the existing effects and used-return exclusions to aliases", function(assert)
		assert.eq(#check("local make = Instance.new\nmake('Part')"), 1)
		assert.eq(#check("local make = Instance.new\nmake('Part', workspace)"), 0)
		assert.eq(#check("local make = Instance.new\nmake(...)"), 0)
		assert.eq(#check("local inc = SharedTable.increment\ninc(t, 'x', 1)"), 0)
		assert.eq(#check("local clear = SharedTable.clear\nclear(t)"), 0)
		assert.eq(#check("local make = Vector3.new\nlocal v = make()"), 0)
		assert.eq(#check("local make = Vector3.new\nreturn make()"), 0)
		assert.eq(#check("local make = Vector3.nwe\nmake()"), 0)
	end)

	suite:case("known gaps", function(assert)
		-- A value built by a call the rule does not know, or held in a variable it throws away later, is not found.
		-- `GetService` is not reported, since a bare call can be how a script makes a service load.
		assert.eq(#check("game:GetService('Players')"), 0)
		-- The docs do not list `Vector3.max` and `min` or `Vector2.max` and `min`, so nothing says they return a value.
		assert.eq(#check("Vector3.max(a, b)"), 0)
	end)
end)
