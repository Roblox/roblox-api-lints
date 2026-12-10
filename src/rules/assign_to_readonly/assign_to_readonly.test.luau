--!strict
local test = require("@std/test")

local assignToReadonly = require("@rules/assign_to_readonly")

local helpers = require("@tests/helpers")
local violations = helpers.violations

test.suite("assign_to_readonly", function(suite)
	local part = 'local p = Instance.new("Part")\n'

	suite:case("reports an assignment to a read-only property", function(assert)
		local found = violations(assignToReadonly, part .. 'p.ClassName = "Foo"')
		assert.eq(#found, 1)
		assert.eq(found[1].severity, "error")
		assert.neq(string.find(found[1].message, "Object.ClassName is read-only", 1, true), nil)
	end)

	suite:case("covers compound assignment and the lowercase spelling", function(assert)
		assert.eq(#violations(assignToReadonly, part .. 'p.className ..= "x"'), 1)
	end)

	suite:case("allows reads and writable properties", function(assert)
		assert.eq(#violations(assignToReadonly, part .. "local c = p.ClassName\np.Anchored = true\np.Name = 'x'"), 0)
	end)

	suite:case("does not report a receiver it cannot resolve", function(assert)
		assert.eq(#violations(assignToReadonly, "local t = {}\nt.ClassName = 'x'"), 0)
	end)
end)
