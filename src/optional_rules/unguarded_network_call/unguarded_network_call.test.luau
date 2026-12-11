--!strict
local test = require("@std/test")

local rule = require("@optional_rules/unguarded_network_call")

local helpers = require("@tests/helpers")
local violations = helpers.violations

local function check(src: string): { any }
	return violations(rule, src)
end

test.suite("unguarded_network_call", function(suite)
	suite:case(
		"reports unguarded DataStore, HttpService, MessagingService, MemoryStore, and TeleportService calls",
		function(assert)
			local ds = check([[
local dss = game:GetService("DataStoreService")
local store = dss:GetDataStore("Players")
local _ = store:GetAsync("p1")
store:SetAsync("p1", 1)
]])
			assert.eq(#ds, 2)
			assert.eq(ds[1].severity, "warning")
			assert.eq(ds[1].lintname, "unguarded_network_call")
			assert.neq(string.find(ds[1].message, "pcall", 1, true), nil)
			assert.neq(ds[1].target, nil)

			assert.eq(
				#check(
					'local http = game:GetService("HttpService")\nhttp:RequestAsync({ Url = "https://example.com" })'
				),
				1
			)
			assert.eq(#check('local ms = game:GetService("MessagingService")\nms:PublishAsync("topic", "msg")'), 1)
			assert.eq(#check('local ts = game:GetService("TeleportService")\nts:TeleportAsync(123, {})'), 1)
			assert.eq(#check([[
local mss = game:GetService("MemoryStoreService")
local m = mss:GetSortedMap("scores")
m:GetAsync("a")
]]), 1)
		end
	)

	suite:case("reports yielding storage listing and size calls", function(assert)
		assert.eq(#check([[
local dss = game:GetService("DataStoreService")
local store = dss:GetDataStore("Players")
local _ = store:ListKeysAsync()
]]), 1)
		assert.eq(#check([[
local dss = game:GetService("DataStoreService")
local store = dss:GetDataStore("Players")
local _ = store:GetVersionAtTimeAsync("p1", 0)
]]), 1)
		assert.eq(#check([[
local dss = game:GetService("DataStoreService")
local _ = dss:GetGlobalDataStore():BatchGetAsync({ "p1" })
]]), 1)
		assert.eq(#check([[
local mss = game:GetService("MemoryStoreService")
local m = mss:GetHashMap("players")
local _ = m:ListItemsAsync(10)
]]), 1)
		assert.eq(#check([[
local mss = game:GetService("MemoryStoreService")
local q = mss:GetQueue("jobs")
local _ = q:GetSizeAsync()
]]), 1)
		assert.eq(#check([[
local mss = game:GetService("MemoryStoreService")
local m = mss:GetSortedMap("scores")
local _ = m:GetSizeAsync()
]]), 1)
	end)

	suite:case("leaves calls guarded by pcall or xpcall alone", function(assert)
		assert.eq(#check([[
local dss = game:GetService("DataStoreService")
local store = dss:GetDataStore("Players")
local ok, data = pcall(function()
	return store:GetAsync("p1")
end)
local ok2 = xpcall(function()
	store:UpdateAsync("p1", function(v) return v end)
end, warn)
local ok3 = pcall(store.GetAsync, store, "p1")
]]), 0)
	end)

	suite:case("reports calls inside nested functions within pcall that run later", function(assert)
		assert.eq(#check([[
local dss = game:GetService("DataStoreService")
local store = dss:GetDataStore("Players")
pcall(function()
	task.spawn(function()
		store:GetAsync("p1")
	end)
end)
]]), 1)
	end)

	suite:case("leaves non-network methods on those services alone", function(assert)
		assert.eq(#check('local http = game:GetService("HttpService")\nhttp:JSONEncode({})'), 0)
		assert.eq(#check('local dss = game:GetService("DataStoreService")\ndss:GetDataStore("Players")'), 0)
	end)

	suite:case("known gaps: helper function called inside pcall is still flagged locally", function(assert)
		assert.eq(#check([[
local dss = game:GetService("DataStoreService")
local store = dss:GetDataStore("Players")
local function load()
	return store:GetAsync("p1")
end
pcall(load)
]]), 1)
	end)
end)
