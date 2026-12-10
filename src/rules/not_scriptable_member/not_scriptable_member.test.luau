--!strict
local test = require("@std/test")

local notScriptableMember = require("@rules/not_scriptable_member")
local preferCanonicalCase = require("@rules/prefer_canonical_case")

local helpers = require("@tests/helpers")
local violations = helpers.violations

test.suite("not_scriptable_member", function(suite)
	suite:case("reports a member the dump marks NotScriptable", function(assert)
		local found =
			violations(notScriptableMember, 'local h = Instance.new("Accessory")\nlocal s = h.BackendAccoutrementState')
		assert.eq(#found, 1)
		assert.eq(found[1].severity, "error")
		assert.neq(
			string.find(found[1].message, "Accoutrement.BackendAccoutrementState is not scriptable", 1, true),
			nil
		)
	end)

	suite:case("allows scriptable members", function(assert)
		assert.eq(#violations(notScriptableMember, 'local h = Instance.new("Accessory")\nlocal s = h.AccessoryType'), 0)
	end)
end)

test.suite("NotScriptable lowercase serialization entries", function(suite)
	local part = 'local p = Instance.new("Part")\n'

	suite:case("reading `size` is not reported as unscriptable; it is the lowercase alias of Size", function(assert)
		assert.eq(#violations(notScriptableMember, part .. "local s = p.size"), 0)
		local found = violations(preferCanonicalCase, part .. "local s = p.size")
		assert.eq(#found, 1)
		assert.eq(found[1].suggestedfix.fix, "Size")
	end)

	suite:case("writing `size` is an error that suggests Size", function(assert)
		local found = violations(preferCanonicalCase, part .. "p.size += Vector3.new(1, 1, 1)")
		assert.eq(#found, 1)
		assert.eq(found[1].severity, "error")
		assert.eq(violations(notScriptableMember, part .. "p.size = Vector3.one")[1], nil)
	end)

	suite:case("a member that is NotScriptable under its only name is still reported", function(assert)
		local src = 'local h = Instance.new("Accessory")\nlocal s = h.BackendAccoutrementState'
		assert.eq(#violations(notScriptableMember, src), 1)
	end)
end)
