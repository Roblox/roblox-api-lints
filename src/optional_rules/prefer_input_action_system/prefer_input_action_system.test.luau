--!strict
local test = require("@std/test")

local rule = require("@optional_rules/prefer_input_action_system")

local helpers = require("@tests/helpers")
local violations = helpers.violations

local function check(src: string): { any }
	return violations(rule, src)
end

test.suite("prefer_input_action_system", function(suite)
	suite:case("reports GetService, FindService, and game.ContextActionService", function(assert)
		assert.eq(#check('local cas = game:GetService("ContextActionService")'), 1)
		assert.eq(#check('local cas = game:FindService("ContextActionService")'), 1)
		assert.eq(#check("local cas = game.ContextActionService"), 1)
	end)

	suite:case("does not double-report calls on a local whose GetService was already flagged", function(assert)
		local src = [[
local cas = game:GetService("ContextActionService")
cas:BindAction("Jump", function() end, false, Enum.KeyCode.Space)
cas:UnbindAction("Jump")
]]
		assert.eq(#check(src), 1)
		assert.eq(#check('game:GetService("ContextActionService"):BindAction("Jump", print, false)'), 1)
		assert.eq(#check('game.ContextActionService:BindAction("Jump", print, false)'), 1)
	end)

	suite:case("reports method calls on a ContextActionService parameter", function(assert)
		local src = [[
local function bind(cas: ContextActionService)
	cas:BindAction("Jump", print, true, Enum.KeyCode.Space)
end
]]
		local found = check(src)
		assert.eq(#found, 1)
		assert.eq(found[1].severity, "info")
		assert.eq(found[1].lintname, "prefer_input_action_system")
		assert.neq(string.find(found[1].message, "InputContext", 1, true), nil)
		assert.neq(found[1].target, nil)
	end)

	suite:case("leaves other services and InputAction usage alone", function(assert)
		assert.eq(#check('local uis = game:GetService("UserInputService")'), 0)
		assert.eq(#check('local action = Instance.new("InputAction")\naction.Pressed:Connect(print)'), 0)
		assert.eq(#check('local ctx = Instance.new("InputContext")\nctx.Enabled = true'), 0)
	end)

	suite:case("known gaps: untyped helper returning ContextActionService", function(assert)
		assert.eq(#check('local function f(cas) cas:BindAction("Jump", print, false) end'), 0)
	end)
end)
