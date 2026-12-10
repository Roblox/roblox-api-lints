--!strict
local test = require("@std/test")

local instanceNewParentArgument = require("@rules/instance_new_parent_argument")

local helpers = require("@tests/helpers")
local violations = helpers.violations

local function check(src: string): { any }
	return violations(instanceNewParentArgument, src)
end

test.suite("instance_new_parent_argument", function(suite)
	suite:case("reports a parent argument, and any argument past it", function(assert)
		assert.eq(#check('Instance.new("Part", workspace)'), 1)
		assert.eq(#check("Instance.new(className, parent)"), 1)
		assert.eq(#check('local part = Instance.new("Part", workspace)'), 1)
		assert.eq(#check('Instance.new("Part", workspace, extra)'), 1)
		assert.eq(#check('Instance.new("Part", workspace, ...)'), 1)
		assert.eq(#check('Instance.new("Part", workspace, unpack(t))'), 1)
		assert.eq(#check('Instance.new("Part", (unpack(args)))'), 1)
	end)

	suite:case("is info, names the remedy, links the datatype, and has no fix", function(assert)
		local found = check('Instance.new("Part", workspace)')
		assert.eq(found[1].severity, "info")
		assert.eq(found[1].lintname, "instance_new_parent_argument")
		assert.neq(string.find(found[1].message, "assign Parent last", 1, true), nil)
		assert.neq(found[1].target, nil)
		assert.eq(found[1].suggestedfix, nil)
	end)

	suite:case("leaves a call with no parent argument", function(assert)
		assert.eq(#check('Instance.new("Part")'), 0)
		assert.eq(#check("Instance.new()"), 0)
		assert.eq(#check('Instance.new("Part", nil)'), 0)
		assert.eq(#check('Instance.new("Part", (nil))'), 0)
		assert.eq(#check('Instance.new("Part", nil :: Instance?)'), 0)
	end)

	suite:case("leaves a call whose argument list may supply the parent", function(assert)
		assert.eq(#check("Instance.new(...)"), 0)
		assert.eq(#check("Instance.new(unpack(args))"), 0)
		assert.eq(#check("Instance.new(table.unpack(args))"), 0)
		assert.eq(#check('Instance.new("Part", ...)'), 0)
		assert.eq(#check('Instance.new("Part", unpack(args))'), 0)
		assert.eq(#check('Instance.new("Part", table.unpack(args))'), 0)
	end)

	suite:case("leaves a call erased by typeof", function(assert)
		assert.eq(#check('type P = typeof(Instance.new("Part", workspace))'), 0)
	end)

	suite:case("leaves other call forms", function(assert)
		assert.eq(#check('Instance:new("Part", workspace)'), 0)
		assert.eq(#check('local Instance = {}\nInstance.new("Part", workspace)'), 0)
		assert.eq(#check('game:GetService("Workspace")'), 0)
	end)

	suite:case("leaves a docs-only configuration that does not list Instance.new", function(assert)
		assert.eq(#violations(instanceNewParentArgument, 'Instance.new("Part", workspace)', nil, helpers.docsOnly()), 0)
	end)
end)
