--!strict
local test = require("@std/test")

local wrongArgumentCount = require("@rules/wrong_argument_count")

local helpers = require("@tests/helpers")
local DUMP = helpers.DUMP
local docsOnly = helpers.docsOnly
local config = helpers.config
local violations = helpers.violations

test.suite("wrong_argument_count", function(suite)
	local part = 'local p = Instance.new("Part")\n'

	suite:case("reports a call with too few arguments as an error", function(assert)
		local found = violations(wrongArgumentCount, part .. "p:FindFirstChild()")
		assert.eq(#found, 1)
		assert.eq(found[1].severity, "error")
		assert.neq(
			string.find(
				found[1].message,
				"Instance:FindFirstChild needs at least 1 argument, but is called with 0",
				1,
				true
			),
			nil
		)
	end)

	suite:case("reports extra arguments as a warning when asked to", function(assert)
		local found = violations(wrongArgumentCount, part .. "p:GetChildren(true)", { reportExtra = true })
		assert.eq(#found, 1)
		assert.eq(found[1].severity, "warning")
	end)

	suite:case("ignores extra arguments by default", function(assert)
		assert.eq(#violations(wrongArgumentCount, part .. "p:GetChildren(true)"), 0)
	end)

	suite:case("accepts omitted defaults and Variant values", function(assert)
		local src = part .. "p:FindFirstChild('a')\np:FindFirstChild('a', true)\np:SetAttribute('a')\np:GetChildren()"
		assert.eq(#violations(wrongArgumentCount, src), 0)
	end)

	suite:case("counts through the lowercase alias", function(assert)
		assert.eq(#violations(wrongArgumentCount, part .. "p:findFirstChild()"), 1)
	end)

	suite:case("skips a call whose last argument may supply several values", function(assert)
		assert.eq(
			#violations(
				wrongArgumentCount,
				part .. "p:FindFirstChild(...)\nlocal function f(g) return p:FindFirstChild(g()) end"
			),
			0
		)
	end)

	suite:case("only checks method calls on a resolved receiver", function(assert)
		assert.eq(
			#violations(wrongArgumentCount, "local t = {}\nt:FindFirstChild()\nlocal f = Instance.FindFirstChild\nf()"),
			0
		)
	end)

	suite:case("has nothing to report without a dump", function(assert)
		assert.eq(
			#violations(wrongArgumentCount, 'local p = Instance.new("Part")\np:FindFirstChild()', nil, docsOnly()),
			0
		)
	end)

	suite:case("uses the dump's parameters when one is configured", function(assert)
		-- The mini dump's Instance:OldName takes no parameters.
		assert.eq(
			#violations(
				wrongArgumentCount,
				'local p = Instance.new("Part")\np:OldName(1)',
				{ reportExtra = true },
				config({ dump = DUMP })
			),
			1
		)
	end)
end)

test.suite("wrong_argument_count and hand-parsed functions", function(suite)
	suite:case(
		"does not check a CustomLuaState function, whose dump parameters understate what it accepts",
		function(assert)
			-- WaitForChild lists `timeOut` with no default, but WaitForChild("a") works.
			assert.eq(#violations(wrongArgumentCount, 'local p = Instance.new("Part")\np:WaitForChild("a")'), 0)
		end
	)
end)

test.suite("wrong_argument_count on receivers and trailing values", function(suite)
	suite:case("a lower-bound receiver is skipped when a subclass declares the method unchecked", function(assert)
		-- CollectionService:AddTag is CustomLuaState; Instance:AddTag is 1..1.
		assert.eq(
			#violations(
				wrongArgumentCount,
				'local function f(i: Instance)\n\ti:AddTag(1, "t")\nend',
				{ reportExtra = true }
			),
			0
		)
	end)

	suite:case("a lower-bound receiver is still checked when every declaration rejects the call", function(assert)
		assert.eq(#violations(wrongArgumentCount, "local function f(i: Instance)\n\ti:FindFirstChild()\nend"), 1)
	end)

	suite:case("a method declared only on subclasses is checked against all of them", function(assert)
		assert.eq(#violations(wrongArgumentCount, "local function f(i: Instance)\n\ti:PivotTo()\nend"), 1)
	end)

	suite:case("a trailing call exempts the too-few check but not the extra check", function(assert)
		local part = 'local p = Instance.new("Part")\n'
		assert.eq(#violations(wrongArgumentCount, part .. "p:FindFirstChild(f())\np:FindFirstChild(...)"), 0)
		assert.eq(#violations(wrongArgumentCount, part .. "p:GetChildren(1, f())", { reportExtra = true }), 1)
		assert.eq(#violations(wrongArgumentCount, part .. "p:GetChildren(f())", { reportExtra = true }), 0)
	end)
end)
