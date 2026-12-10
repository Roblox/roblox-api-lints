--!strict
local test = require("@std/test")

local yieldInUnyieldable = require("@rules/yield_in_unyieldable")

local helpers = require("@tests/helpers")
local config = helpers.config
local docsOnly = helpers.docsOnly
local violations = helpers.violations

local TYPES = config({ dump = "tests/fixtures/types-dump.json" })

local function check(src: string, options: { [string]: unknown }?, globals: { [string]: unknown }?): { any }
	return violations(yieldInUnyieldable, 'local p = Instance.new("Part")\n' .. src, options, globals or TYPES)
end

test.suite("yield_in_unyieldable", function(suite)
	suite:case("reports a yield in a table.sort comparator as an error", function(assert)
		local found = check("table.sort({}, function(a, b) task.wait() return a < b end)")
		assert.eq(#found, 1)
		assert.eq(found[1].severity, "error")
		assert.neq(
			string.find(found[1].message, "task.wait() yields, which throws in a table.sort comparator", 1, true),
			nil
		)
	end)

	suite:case("finds each library call that always yields", function(assert)
		assert.eq(#check("table.sort({}, function(a, b) wait() return true end)"), 1)
		assert.eq(#check("table.sort({}, function(a, b) coroutine.yield() return true end)"), 1)
	end)

	suite:case("reports an event's Wait", function(assert)
		local found = check("table.sort({}, function(a, b) p.Changed:Wait() return true end)")
		assert.eq(#found, 1)
		assert.eq(found[1].severity, "error")
		assert.neq(string.find(found[1].message, "Instance.Changed:Wait()", 1, true), nil)
	end)

	suite:case("warns about a method the dump says can yield", function(assert)
		local found = check("table.sort({}, function(a, b) p:Fetch() return true end)")
		assert.eq(#found, 1)
		assert.eq(found[1].severity, "warning")
		assert.eq(#check("table.sort({}, function(a, b) p:WaitForChild('x') return true end)"), 1)
		assert.eq(#check("table.sort({}, function(a, b) p:Peek() return true end)"), 0)
	end)

	suite:case("has no method data without a dump but still finds the library calls", function(assert)
		local src = "table.sort({}, function(a, b) p:Fetch() task.wait() return true end)"
		local found = check(src, nil, docsOnly())
		assert.eq(#found, 1)
		assert.eq(found[1].severity, "error")
	end)

	suite:case("checks string.gsub callbacks, called either way", function(assert)
		assert.eq(#check("local _ = ('abc'):gsub('b', function() task.wait() return 'x' end)"), 1)
		assert.eq(#check("local _ = string.gsub('abc', 'b', function() task.wait() return 'x' end)"), 1)
		assert.eq(#check("local _ = ('abc'):gsub('b', function() return 'x' end)"), 0)
	end)

	suite:case("checks metamethods in a table constructor, but not __call", function(assert)
		assert.eq(#check("local t = setmetatable({}, { __index = function() task.wait() return 1 end })"), 1)
		assert.eq(
			#check(
				"local t = setmetatable({}, { __newindex = function() task.wait() end, __tostring = function() wait() return '' end })"
			),
			2
		)
		assert.eq(#check("local t = setmetatable({}, { __call = function() task.wait() end })"), 0)
		assert.eq(#check("local t = setmetatable({}, { __index = {} })"), 0)
	end)

	suite:case("checks a metamethod assigned to a field", function(assert)
		local found = check("local C = {}\nC.__index = function() task.wait() return 1 end")
		assert.eq(#found, 1)
		assert.neq(string.find(found[1].message, "the __index metamethod", 1, true), nil)
		assert.eq(#check("local C = {}\nC.method = function() task.wait() end"), 0)
	end)

	suite:case("checks a metamethod declared with function syntax", function(assert)
		assert.eq(#check("local C = {}\nfunction C.__tostring(self) task.wait() return '' end"), 1)
		assert.eq(#check("local C = {}\nfunction C:__len() wait() return 1 end"), 1)
		assert.eq(#check("local C = {}\nfunction C.__call(self) task.wait() end"), 0)
		assert.eq(#check("local C = {}\nfunction C.method(self) task.wait() end"), 0)
		assert.eq(#check("function plain() task.wait() end"), 0)
	end)

	suite:case("checks a metamethod written with a bracketed string key", function(assert)
		assert.eq(#check("local C = {}\nC['__index'] = function() task.wait() return 1 end"), 1)
		assert.eq(#check("local t = { ['__newindex'] = function() task.wait() end }"), 1)
		assert.eq(#check("local C = {}\nC['other'] = function() task.wait() end"), 0)
		assert.eq(#check("local C, k = {}, 'x'\nC[k] = function() task.wait() end"), 0)
	end)

	suite:case("checks a function literal as the generic-for iterator", function(assert)
		assert.eq(#check("for _ in function() task.wait() end do end"), 1)
		assert.eq(#check("for _ in pairs({}) do task.wait() end"), 0)
	end)

	suite:case("does not report a yield in a nested function, which runs in its own context", function(assert)
		assert.eq(#check("table.sort({}, function(a, b) task.spawn(function() task.wait() end) return true end)"), 0)
		assert.eq(#check("table.sort({}, function(a, b) local function f() task.wait() end return true end)"), 0)
	end)

	suite:case("does not report yields where yielding is allowed", function(assert)
		local src =
			"task.wait()\np.Changed:Connect(function() task.wait() end)\ntable.sort({}, function(a, b) return a < b end)\nlocal f = function() wait() end"
		assert.eq(#check(src), 0)
	end)

	suite:case("only checks a function literal, not a named one", function(assert)
		assert.eq(#check("local function cmp(a, b) task.wait() return true end\ntable.sort({}, cmp)"), 0)
	end)
end)
