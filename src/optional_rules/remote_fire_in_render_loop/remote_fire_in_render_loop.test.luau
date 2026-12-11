--!strict
local test = require("@std/test")

local rule = require("@optional_rules/remote_fire_in_render_loop")

local helpers = require("@tests/helpers")
local violations = helpers.violations

local function check(src: string): { any }
	return violations(rule, src)
end

test.suite("remote_fire_in_render_loop", function(suite)
	suite:case("reports RemoteEvent fires inside RunService frame callbacks", function(assert)
		local found = check([[
local rs = game:GetService("RunService")
local remote = Instance.new("RemoteEvent")
rs.Heartbeat:Connect(function()
	remote:FireServer(1, 2, 3)
end)
]])
		assert.eq(#found, 1)
		assert.eq(found[1].severity, "warning")
		assert.eq(found[1].lintname, "remote_fire_in_render_loop")
		assert.neq(string.find(found[1].message, "UnreliableRemoteEvent", 1, true), nil)
		assert.neq(string.find(found[1].message, "may send", 1, true), nil)
		assert.neq(found[1].target, nil)

		assert.eq(#check([[
local rs = game:GetService("RunService")
local remote = Instance.new("RemoteEvent")
rs.RenderStepped:Connect(function()
	remote:FireAllClients()
end)
]]), 1)
		assert.eq(#check([[
local rs = game:GetService("RunService")
local remote = Instance.new("RemoteEvent")
rs:BindToRenderStep("Sync", 1, function()
	remote:FireServer()
end)
]]), 1)
	end)

	suite:case("leaves UnreliableRemoteEvent, nested callbacks, and non-frame code alone", function(assert)
		assert.eq(#check([[
local rs = game:GetService("RunService")
local unreliable = Instance.new("UnreliableRemoteEvent")
rs.Heartbeat:Connect(function()
	unreliable:FireServer()
end)
]]), 0)
		assert.eq(#check([[
local rs = game:GetService("RunService")
local remote = Instance.new("RemoteEvent")
local part = Instance.new("Part")
rs.Heartbeat:Connect(function()
	part.Touched:Connect(function()
		remote:FireServer()
	end)
end)
]]), 0)
		assert.eq(#check('local remote = Instance.new("RemoteEvent")\nremote:FireServer()'), 0)
	end)

	suite:case("known gaps: named callback passed by reference is not followed", function(assert)
		assert.eq(#check([[
local rs = game:GetService("RunService")
local remote = Instance.new("RemoteEvent")
local function onStep()
	remote:FireServer()
end
rs.Heartbeat:Connect(onStep)
]]), 0)
	end)
end)
