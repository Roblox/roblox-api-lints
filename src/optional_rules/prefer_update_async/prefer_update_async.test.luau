--!strict
local test = require("@std/test")

local rule = require("@optional_rules/prefer_update_async")

local helpers = require("@tests/helpers")
local violations = helpers.violations

local function check(src: string): { any }
	return violations(rule, src)
end

test.suite("prefer_update_async", function(suite)
	suite:case("reports SetAsync on DataStore, GlobalDataStore, and OrderedDataStore", function(assert)
		local found = check([[
local dss = game:GetService("DataStoreService")
local store = dss:GetDataStore("Players")
store:SetAsync("p1", { coins = 10 })
]])
		assert.eq(#found, 1)
		assert.eq(found[1].severity, "info")
		assert.eq(found[1].lintname, "prefer_update_async")
		assert.neq(string.find(found[1].message, "UpdateAsync", 1, true), nil)
		assert.neq(found[1].target, nil)

		assert.eq(#check([[
local dss = game:GetService("DataStoreService")
local ordered = dss:GetOrderedDataStore("Leaderboard")
ordered:SetAsync("p1", 100)
]]), 1)
	end)

	suite:case("leaves UpdateAsync and SetAsync on non-DataStore receivers alone", function(assert)
		assert.eq(#check([[
local dss = game:GetService("DataStoreService")
local store = dss:GetDataStore("Players")
store:UpdateAsync("p1", function(old) return old end)
]]), 0)
		assert.eq(#check([[
local mss = game:GetService("MemoryStoreService")
local m = mss:GetSortedMap("scores")
m:SetAsync("p1", 10, 60)
]]), 0)
		assert.eq(#check('local function f(x) x:SetAsync("a", 1) end'), 0)
	end)
end)
