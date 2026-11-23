--!strict
local test = require("@std/test")

local waitForChildNoTimeout = require("@rules/wait_for_child_no_timeout")

local helpers = require("./helpers")
local violations = helpers.violations

local PRELUDE = 'local Players = game:GetService("Players")\nlocal part = Instance.new("Part")\n'

local function check(src: string): { any }
	return violations(waitForChildNoTimeout, PRELUDE .. src)
end

test.suite("wait_for_child_no_timeout", function(suite)
	suite:case("reports a WaitForChild with one argument on a known Instance", function(assert)
		assert.eq(#check('local _ = workspace:WaitForChild("Baseplate")'), 1)
		assert.eq(#check('local _ = part:WaitForChild("Mesh")'), 1)
		assert.eq(#check('local _ = script.Parent:WaitForChild("Sibling")'), 1)
		assert.eq(#check('local _ = Players.LocalPlayer:WaitForChild("PlayerGui")'), 1)
		assert.eq(#check('local _ = game:GetService("Workspace"):WaitForChild("Folder")'), 1)
	end)

	suite:case("is an info hint with the name, a docs link and no fix", function(assert)
		local found = check('local _ = part:WaitForChild("Mesh")')
		assert.eq(found[1].severity, "info")
		assert.eq(found[1].lintname, "wait_for_child_no_timeout")
		assert.neq(string.find(found[1].message, 'WaitForChild("Mesh") has no timeout', 1, true), nil)
		assert.neq(found[1].target, nil)
		assert.eq(found[1].suggestedfix, nil)
	end)

	suite:case("reports each call in a chain", function(assert)
		assert.eq(#check('local _ = workspace:WaitForChild("A"):WaitForChild("B")'), 2)
		assert.eq(#check('local _ = workspace:WaitForChild("A", 5):WaitForChild("B")'), 1)
	end)

	suite:case("reports a name that is not a literal, and the lowercase spelling", function(assert)
		local found = check("local n = 'x'\nlocal _ = part:WaitForChild(n)")
		assert.eq(#found, 1)
		assert.neq(string.find(found[1].message, "WaitForChild(...) has no timeout", 1, true), nil)
		assert.eq(#check('local _ = part:waitForChild("Mesh")'), 1)
	end)

	suite:case("reports a receiver whose class comes from an annotation", function(assert)
		assert.eq(#check('local function f(character: Model) return character:WaitForChild("Humanoid") end'), 1)
	end)

	suite:case("leaves a call that has a timeout", function(assert)
		assert.eq(#check('local _ = part:WaitForChild("Mesh", 5)'), 0)
		-- Any second argument is a timeout, even a variable or nil.
		assert.eq(#check('local t = 3\nlocal _ = part:WaitForChild("Mesh", t)'), 0)
		assert.eq(#check('local _ = part:WaitForChild("Mesh", nil)'), 0)
	end)

	suite:case("leaves a wait on the script's own children, which ship with it", function(assert)
		assert.eq(#check('local _ = script:WaitForChild("Module")'), 0)
		assert.eq(#check('local _ = script:WaitForChild("Module"):WaitForChild("Inner")'), 1)
	end)

	suite:case("leaves a call with no arguments, which wrong_argument_count reports", function(assert)
		assert.eq(#check("local _ = part:WaitForChild()"), 0)
	end)

	suite:case("leaves a call written with a dot, which dot_method_call reports", function(assert)
		assert.eq(#check('local _ = part.WaitForChild("Mesh")'), 0)
	end)

	suite:case("reports a receiver the resolver cannot follow", function(assert)
		-- An untyped parameter, the result of a project function, a table index, a reassigned local, a field.
		assert.eq(#check('local function f(character) return character:WaitForChild("Humanoid") end'), 1)
		assert.eq(#check('local function get() return part end\nlocal _ = get():WaitForChild("Mesh")'), 1)
		assert.eq(#check('local c = { part }\nlocal _ = c[1]:WaitForChild("Mesh")'), 1)
		assert.eq(#check('local cur = part\ncur = workspace\nlocal _ = cur:WaitForChild("A")'), 1)
		assert.eq(#check('local _ = self.model:WaitForChild("A")'), 1)
		assert.eq(#check('local _ = unknown:WaitForChild("A")'), 1)
	end)

	suite:case("resolvedOnly reports only a receiver known to be an Instance", function(assert)
		local function resolved(src: string): number
			return #violations(waitForChildNoTimeout, PRELUDE .. src, { resolvedOnly = true })
		end
		assert.eq(resolved('local _ = part:WaitForChild("Mesh")'), 1)
		assert.eq(resolved('local function f(character) return character:WaitForChild("Humanoid") end'), 0)
		assert.eq(resolved('local _ = unknown:WaitForChild("A")'), 0)
	end)

	suite:case("still leaves a call with a timeout when the receiver is unresolved", function(assert)
		assert.eq(#check('local _ = unknown:WaitForChild("A", 5)'), 0)
	end)

	suite:case("leaves a method that is not WaitForChild", function(assert)
		assert.eq(#check('local _ = part:FindFirstChild("Mesh")'), 0)
		assert.eq(#check('local _ = part:WaitForChildOfClass("Mesh")'), 0)
	end)
end)
