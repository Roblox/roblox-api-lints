--!strict
local test = require("@std/test")

local assignToReadonly = require("@rules/assign_to_readonly")
local notScriptableMember = require("@rules/not_scriptable_member")
local restrictedSecurity = require("@rules/restricted_security")

local helpers = require("./helpers")
local violations = helpers.violations

test.suite("one report per token", function(suite)
	suite:case("not_scriptable_member and assign_to_readonly do not both report", function(assert)
		-- PortalInvalidReason is NotScriptable and ReadOnly.
		local src = "local function f(a: AdPortal)\n\ta.PortalInvalidReason = 1\nend"
		assert.eq(#violations(notScriptableMember, src), 1)
		assert.eq(#violations(assignToReadonly, src), 0)
	end)

	suite:case("restricted_security leaves unscriptable and read-only writes to the other rules", function(assert)
		local restrictedSecurity = require("@rules/restricted_security")
		local src = "local function f(a: AdPortal)\n\ta.PortalInvalidReason = 1\n\ta.PortalVersion = 2\nend"
		assert.eq(#violations(restrictedSecurity, src), 0)
		assert.eq(#violations(assignToReadonly, src), 1)
	end)
end)
