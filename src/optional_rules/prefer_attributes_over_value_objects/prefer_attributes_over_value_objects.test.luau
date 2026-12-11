--!strict
local test = require("@std/test")

local rule = require("@optional_rules/prefer_attributes_over_value_objects")

local helpers = require("@tests/helpers")
local violations = helpers.violations

local function check(src: string): { any }
	return violations(rule, src)
end

test.suite("prefer_attributes_over_value_objects", function(suite)
	suite:case("reports ValueBase classes whose types attributes support", function(assert)
		for _, className in
			{
				"BoolValue",
				"BrickColorValue",
				"CFrameValue",
				"Color3Value",
				"IntValue",
				"NumberValue",
				"StringValue",
				"Vector3Value",
			}
		do
			local found = check(`local _ = Instance.new("{className}")`)
			assert.eq(#found, 1, `expected {className} to be reported`)
			assert.eq(found[1].severity, "info")
			assert.eq(found[1].lintname, "prefer_attributes_over_value_objects")
			assert.neq(string.find(found[1].message, "SetAttribute", 1, true), nil)
			assert.neq(found[1].target, nil)
		end
	end)

	suite:case("leaves ObjectValue, RayValue, and non-ValueBase classes alone", function(assert)
		assert.eq(#check('local _ = Instance.new("ObjectValue")'), 0)
		assert.eq(#check('local _ = Instance.new("RayValue")'), 0)
		assert.eq(#check('local _ = Instance.new("Folder")'), 0)
		assert.eq(#check('local Instance = { new = function() end }\nlocal _ = Instance.new("StringValue")'), 0)
	end)

	suite:case("leaves ValueBase instances parented to a leaderstats folder alone", function(assert)
		-- Local Folder whose Name is set to "leaderstats", then .Parent = leaderstats.
		assert.eq(#check([[
local leaderstats = Instance.new("Folder")
leaderstats.Name = "leaderstats"
leaderstats.Parent = player

local coins = Instance.new("IntValue")
coins.Name = "Coins"
coins.Value = 0
coins.Parent = leaderstats
]]), 0)

		-- Two-argument Instance.new("IntValue", leaderstats).
		assert.eq(#check([[
local leaderstats = Instance.new("Folder")
leaderstats.Name = "leaderstats"
local coins = Instance.new("IntValue", leaderstats)
]]), 0)

		-- Parented via FindFirstChild / WaitForChild("leaderstats"), directly or through a local.
		assert.eq(#check([[
local coins = Instance.new("IntValue")
coins.Parent = player:FindFirstChild("leaderstats")
]]), 0)
		assert.eq(#check([[
local ls = player:WaitForChild("leaderstats")
local score = Instance.new("NumberValue")
score.Parent = ls
]]), 0)

		-- Parented via direct property or bracket index named "leaderstats".
		assert.eq(#check([[
local rank = Instance.new("StringValue")
rank.Parent = player.leaderstats
]]), 0)
		assert.eq(#check([[
local vip = Instance.new("BoolValue")
vip.Parent = player["leaderstats"]
]]), 0)
	end)

	suite:case("still reports ValueBase instances parented to unrelated folders or instances", function(assert)
		assert.eq(#check([[
local stats = Instance.new("Folder")
stats.Name = "Stats"
stats.Parent = player

local coins = Instance.new("IntValue")
coins.Parent = stats
]]), 1)
		assert.eq(#check('local coins = Instance.new("IntValue", workspace)'), 1)
	end)
end)
