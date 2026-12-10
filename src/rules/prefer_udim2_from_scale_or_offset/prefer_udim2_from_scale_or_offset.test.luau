--!strict
local test = require("@std/test")

local preferUdim2 = require("@rules/prefer_udim2_from_scale_or_offset")

local helpers = require("@tests/helpers")
local violations = helpers.violations

local function check(src: string): { any }
	return violations(preferUdim2, src)
end

test.suite("prefer_udim2_from_scale_or_offset", function(suite)
	suite:case("reports a zero offset pair as fromScale and a zero scale pair as fromOffset", function(assert)
		local scale = check("local _ = UDim2.new(1, 0, 1, 0)")
		assert.eq(#scale, 1)
		assert.neq(string.find(scale[1].message, "UDim2.fromScale", 1, true), nil)
		local offset = check("local _ = UDim2.new(0, 8, 0, 8)")
		assert.eq(#offset, 1)
		assert.neq(string.find(offset[1].message, "UDim2.fromOffset", 1, true), nil)
	end)

	suite:case("is an info hint with a docs link", function(assert)
		local found = check("local _ = UDim2.new(1, 0, 1, 0)")
		assert.eq(found[1].severity, "info")
		assert.eq(found[1].lintname, "prefer_udim2_from_scale_or_offset")
		assert.neq(found[1].target, nil)
	end)

	suite:case("fixes to the two-argument form, keeping the arguments it keeps", function(assert)
		local function fixed(src: string): string
			return helpers.applyFix(src, check(src)[1])
		end
		assert.eq(fixed("local c = UDim2.new(1, 0, 1, 0)"), "local c = UDim2.fromScale(1, 1)")
		assert.eq(fixed("local c = UDim2.new(0.5, 0, 0.25, 0)"), "local c = UDim2.fromScale(0.5, 0.25)")
		assert.eq(fixed("local c = UDim2.new(0, 8, 0, 16)"), "local c = UDim2.fromOffset(8, 16)")
		assert.eq(fixed("local c = UDim2.new(0, w, 0, h + 4)"), "local c = UDim2.fromOffset(w, h + 4)")
		assert.eq(fixed("local c = UDim2.new(s, 0, 1 - s, 0)"), "local c = UDim2.fromScale(s, 1 - s)")
		-- A zero in the kept pair is fine: the other pair decides.
		assert.eq(fixed("local c = UDim2.new(0, 0, 0, 5)"), "local c = UDim2.fromOffset(0, 5)")
		assert.eq(fixed("local c = UDim2.new(0.0, 8, 0, 8)"), "local c = UDim2.fromOffset(8, 8)")
	end)

	suite:case("leaves a call where both pairs are used", function(assert)
		assert.eq(#check("local _ = UDim2.new(0.5, 4, 0.5, 4)"), 0)
		assert.eq(#check("local _ = UDim2.new(1, 0, 1, 4)"), 0)
		assert.eq(#check("local _ = UDim2.new(1, 4, 0, 0)"), 0)
	end)

	suite:case("leaves all zeros, which fits both forms", function(assert)
		assert.eq(#check("local _ = UDim2.new(0, 0, 0, 0)"), 0)
	end)

	suite:case("only counts the literal zero", function(assert)
		assert.eq(#check("local _ = UDim2.new(1, offset, 1, 0)"), 0)
		assert.eq(#check("local _ = UDim2.new(1, 0, 1, y)"), 0)
		assert.eq(#check("local _ = UDim2.new(a, zero, b, zero)"), 0)
	end)

	suite:case("leaves calls that do not have four arguments", function(assert)
		assert.eq(#check("local _ = UDim2.new()"), 0)
		assert.eq(#check("local _ = UDim2.new(1, 0)"), 0)
		assert.eq(#check("local _ = UDim2.new(1, 0, 1)"), 0)
		assert.eq(#check("local _ = UDim2.new(1, 0, 1, 0, 0)"), 0)
		assert.eq(#check("local _ = UDim2.new(unpack(args))"), 0)
		assert.eq(#check("local _ = UDim2.new(1, 0, 1, ...)"), 0)
	end)

	suite:case("leaves other constructors and receivers", function(assert)
		assert.eq(#check("local _ = UDim2.fromScale(1, 1)"), 0)
		assert.eq(#check("local _ = UDim.new(1, 0, 1, 0)"), 0)
		assert.eq(#check("local _ = other.UDim2.new(1, 0, 1, 0)"), 0)
		assert.eq(#check("local _ = UDim2:new(1, 0, 1, 0)"), 0)
	end)

	suite:case("still reports, without a fix, when a kept argument has a comment", function(assert)
		local commented = check("local _ = UDim2.new(1 --[[w]], 0, 1, 0)")
		assert.eq(#commented, 1)
		assert.eq(commented[1].suggestedfix, nil)
	end)

	suite:case("copies a kept argument that spans lines as it was written", function(assert)
		local found = check("local _ = UDim2.new(0, 0, 0, if open\n\tthen 10\n\telse 20)")
		assert.eq(#found, 1)
		assert.eq(found[1].suggestedfix.fix, "UDim2.fromOffset(0, if open\n\tthen 10\n\telse 20)")
		assert.eq(check("local _ = UDim2.new(1, 0, (\n1\n), 0)")[1].suggestedfix.fix, "UDim2.fromScale(1, (\n1\n))")
		-- A comment inside the kept text is still not copied.
		assert.eq(check("local _ = UDim2.new(1, 0, (\n1 -- one\n), 0)")[1].suggestedfix, nil)
	end)

	suite:case("offers no fix when any comment in the call would be deleted", function(assert)
		assert.eq(check("local _ = UDim2.new(1, 0 --[[drop]], 1, 0)")[1].suggestedfix, nil)
		local annotated = check("local _ = UDim2.new(\n\t1, -- width\n\t0,\n\t1, -- height\n\t0\n)")
		assert.eq(#annotated, 1)
		assert.eq(annotated[1].suggestedfix, nil)
		assert.eq(check("local _ = UDim2.new( -- size\n1, 0, 1, 0)")[1].suggestedfix, nil)
		assert.eq(check("local _ = UDim2.new(1, 0, 1, 0 --[[end]])")[1].suggestedfix, nil)
		-- A comment after the call is outside what the fix replaces.
		local src = "local c = UDim2.new(1, 0, 1, 0) -- full size"
		assert.eq(helpers.applyFix(src, check(src)[1]), "local c = UDim2.fromScale(1, 1) -- full size")
	end)

	suite:case("still fixes when the comment is only before the call", function(assert)
		local listed = check("local t = {\n-- c\nUDim2.new(1, 0, 1, 0)}")
		assert.eq(#listed, 1)
		assert.eq(listed[1].suggestedfix.fix, "UDim2.fromScale(1, 1)")
		local src = "local c = --[[full]] UDim2.new(1, 0, 1, 0)"
		assert.eq(helpers.applyFix(src, check(src)[1]), "local c = --[[full]] UDim2.fromScale(1, 1)")
	end)

	suite:case("fixes a call that spans several lines", function(assert)
		local found = check("local _ = UDim2.new(\n\t1,\n\t0,\n\t1,\n\t0\n)")
		assert.eq(#found, 1)
		assert.eq(found[1].suggestedfix.fix, "UDim2.fromScale(1, 1)")
	end)

	suite:case("reports each call", function(assert)
		assert.eq(#check("local a, b = UDim2.new(1, 0, 1, 0), UDim2.new(0, 4, 0, 4)"), 2)
		assert.eq(#check("local t = { UDim2.new(1, 0, 1, 0), UDim2.new(1, 1, 1, 1) }"), 1)
	end)
end)
