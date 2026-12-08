--!strict
local parser = require("@std/syntax/parser")
local syntax = require("@std/syntax")
local test = require("@std/test")

local datatypeCall = require("@util/datatype_call")

-- The first call expression in `local _ = <src>`.
local function callOf(src: string): syntax.CstExprCall
	local root = parser.parse("local _ = " .. src).root
	local statement = root.statements[1] :: syntax.CstStatLocal
	return statement.values[1] :: syntax.CstExprCall
end

local function argsOf(src: string): { syntax.CstExpr }
	local args: { syntax.CstExpr } = {}
	for _, arg in callOf(src).arguments do
		table.insert(args, arg)
	end
	return args
end

local function valueOf(src: string): number?
	return datatypeCall.numberValue(
		(parser.parse("local _ = " .. src).root.statements[1] :: syntax.CstStatLocal).values[1]
	)
end

test.suite("datatype_call.staticCall", function(suite)
	suite:case("returns the arguments of a call on the named datatype global", function(assert)
		local args = datatypeCall.staticCall(callOf("Color3.new(1, 2, 3)"), "Color3", "new")
		assert.neq(args, nil)
		assert.eq(#(args :: { syntax.CstExpr }), 3)
		assert.eq(#(datatypeCall.staticCall(callOf("Color3.new()"), "Color3", "new") :: { syntax.CstExpr }), 0)
	end)

	suite:case("returns nil for any other shape", function(assert)
		assert.eq(datatypeCall.staticCall(callOf("Color3.fromRGB(1, 2, 3)"), "Color3", "new"), nil)
		assert.eq(datatypeCall.staticCall(callOf("UDim2.new(1, 2)"), "Color3", "new"), nil)
		assert.eq(datatypeCall.staticCall(callOf("other.Color3.new(1, 2, 3)"), "Color3", "new"), nil)
		assert.eq(datatypeCall.staticCall(callOf("Color3:new(1, 2, 3)"), "Color3", "new"), nil)
		assert.eq(datatypeCall.staticCall(callOf("f(1, 2, 3)"), "Color3", "new"), nil)
	end)

	suite:case("does not match a local that shares the datatype's name", function(assert)
		local root = parser.parse("local Color3 = {}\nlocal _ = Color3.new(1, 2, 3)").root
		local call = (root.statements[2] :: syntax.CstStatLocal).values[1] :: syntax.CstExprCall
		assert.eq(datatypeCall.staticCall(call, "Color3", "new"), nil)
	end)
end)

test.suite("datatype_call.staticName", function(suite)
	suite:case("returns the datatype, the name and the arguments of `Datatype.name(...)`", function(assert)
		local datatype, method, args = datatypeCall.staticName(callOf("Color3.fromRGB(1, 2, 3)"))
		assert.eq(datatype, "Color3")
		assert.eq(method, "fromRGB")
		assert.eq(#(args :: { syntax.CstExpr }), 3)
	end)

	suite:case("returns nil for a method call, a nested receiver and a plain call", function(assert)
		assert.eq(datatypeCall.staticName(callOf("Color3:new(1, 2, 3)")), nil)
		assert.eq(datatypeCall.staticName(callOf("other.Color3.new(1, 2, 3)")), nil)
		assert.eq(datatypeCall.staticName(callOf("f(1, 2, 3)")), nil)
	end)

	suite:case("does not match a local that shares a datatype's name", function(assert)
		local root = parser.parse("local Color3 = {}\nlocal _ = Color3.new(1, 2, 3)").root
		local call = (root.statements[2] :: syntax.CstStatLocal).values[1] :: syntax.CstExprCall
		assert.eq(datatypeCall.staticName(call), nil)
	end)
end)

test.suite("datatype_call.mayExpand", function(suite)
	suite:case("is true for a trailing vararg or unpack call", function(assert)
		assert.eq(datatypeCall.mayExpand(argsOf("f(1, ...)")), true)
		assert.eq(datatypeCall.mayExpand(argsOf("f(unpack(t))")), true)
		assert.eq(datatypeCall.mayExpand(argsOf("f(1, table.unpack(t))")), true)
		assert.eq(datatypeCall.mayExpand(argsOf("f((...))")), true)
	end)

	suite:case("is false for anything else, including other calls and an empty list", function(assert)
		assert.eq(datatypeCall.mayExpand(argsOf("f(1, 2, 3)")), false)
		assert.eq(datatypeCall.mayExpand(argsOf("f()")), false)
		assert.eq(datatypeCall.mayExpand(argsOf("f(string.lower(s))")), false)
		assert.eq(datatypeCall.mayExpand(argsOf("f(g(x))")), false)
		-- Only the last argument can expand.
		assert.eq(datatypeCall.mayExpand(argsOf("f(unpack(t), 1)")), false)
	end)
end)

test.suite("datatype_call.numberValue", function(suite)
	suite:case("reads a number literal, a negative one and a parenthesized one", function(assert)
		assert.eq(valueOf("5"), 5)
		assert.eq(valueOf("0.25"), 0.25)
		assert.eq(valueOf("-1"), -1)
		assert.eq(valueOf("(2)"), 2)
		assert.eq(valueOf("-(3)"), -3)
		assert.eq(valueOf("1e2"), 100)
		assert.eq(valueOf("0x10"), 16)
	end)

	suite:case("is nil for anything that is not a plain number", function(assert)
		assert.eq(valueOf("x"), nil)
		assert.eq(valueOf("1 + 1"), nil)
		assert.eq(valueOf("'5'"), nil)
		assert.eq(valueOf("-x"), nil)
		assert.eq(valueOf("not 1"), nil)
		assert.eq(valueOf("f(1)"), nil)
	end)
end)

test.suite("datatype_call.sourceText", function(suite)
	local function textOf(src: string): string?
		local args = argsOf(src)
		return datatypeCall.sourceText(args[1])
	end

	suite:case("returns an argument as written, without the whitespace around it", function(assert)
		assert.eq(textOf("f(1)"), "1")
		assert.eq(textOf("f(   x + 1   )"), "x + 1")
		assert.eq(textOf("f(a.b:c(d))"), "a.b:c(d)")
		assert.eq(textOf("f(-0.5)"), "-0.5")
	end)

	suite:case("is nil when a comment would not survive being copied", function(assert)
		assert.eq(textOf("f(1 --[[why]])"), nil)
		assert.eq(textOf("f((\n1 -- one\n))"), nil)
	end)

	suite:case("keeps a line break, which stays inside the call it is copied into", function(assert)
		assert.eq(textOf("f((\n1\n))"), "(\n1\n)")
		assert.eq(textOf("f(t[\n1\n])"), "t[\n1\n]")
	end)
end)

test.suite("datatype_call.hasComment", function(suite)
	suite:case("is true for a comment anywhere inside the call", function(assert)
		assert.eq(datatypeCall.hasComment(callOf("f(1 --[[a]], 2)")), true)
		assert.eq(datatypeCall.hasComment(callOf("f(1, --[[a]] 2)")), true)
		assert.eq(datatypeCall.hasComment(callOf("f( -- a\n1)")), true)
		assert.eq(datatypeCall.hasComment(callOf("f(1, -- a\n2\n)")), true)
	end)

	suite:case("is false with no comment, or only one outside the call", function(assert)
		assert.eq(datatypeCall.hasComment(callOf("f(1, 2)")), false)
		assert.eq(datatypeCall.hasComment(callOf("f(\n1,\n2\n)")), false)
		assert.eq(datatypeCall.hasComment(callOf("f(1, 2) -- after")), false)
		assert.eq(datatypeCall.hasComment(callOf("f(1, 2) --[[after]]")), false)
		assert.eq(datatypeCall.hasComment(callOf("-- before\nf(1, 2)")), false)
		assert.eq(datatypeCall.hasComment(callOf("--[[before]] f(1, 2)")), false)
	end)
end)
