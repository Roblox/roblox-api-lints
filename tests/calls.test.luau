--!strict
local parser = require("@std/syntax/parser")
local syntax = require("@std/syntax")
local test = require("@std/test")

local calls = require("@util/calls")

local function callOf(src: string): syntax.CstExprCall
	local statement = parser.parse("local _ = " .. src).root.statements[1] :: syntax.CstStatLocal
	return statement.values[1] :: syntax.CstExprCall
end

test.suite("calls.args", function(suite)
	suite:case("returns the arguments in order", function(assert)
		local args = calls.args(callOf("f(1, x, 'y')"))
		assert.eq(#args, 3)
		assert.eq(args[1].tag, "number")
		assert.eq(args[2].tag, "global")
		assert.eq(args[3].tag, "string")
	end)

	suite:case("returns an empty list for a call with none", function(assert)
		assert.eq(#calls.args(callOf("f()")), 0)
	end)

	suite:case("counts a nested call as one argument", function(assert)
		assert.eq(#calls.args(callOf("f(g(1, 2), h())")), 2)
	end)

	suite:case("reads a call written with a method colon or a string argument", function(assert)
		assert.eq(#calls.args(callOf("a:f(1, 2)")), 2)
		assert.eq(#calls.args(callOf("f 'x'")), 1)
	end)
end)

test.suite("calls.mayExpand", function(suite)
	suite:case("is true for a trailing vararg or unpack call", function(assert)
		assert.eq(calls.mayExpand(calls.args(callOf("f(1, ...)"))), true)
		assert.eq(calls.mayExpand(calls.args(callOf("f(unpack(t))"))), true)
		assert.eq(calls.mayExpand(calls.args(callOf("f(1, table.unpack(t))"))), true)
	end)

	suite:case("is false for anything else, including other calls and an empty list", function(assert)
		assert.eq(calls.mayExpand(calls.args(callOf("f(1, 2, 3)"))), false)
		assert.eq(calls.mayExpand(calls.args(callOf("f()"))), false)
		assert.eq(calls.mayExpand(calls.args(callOf("f(string.lower(s))"))), false)
		assert.eq(calls.mayExpand(calls.args(callOf("f(g(x))"))), false)
		-- Parentheses cut a list to one value.
		assert.eq(calls.mayExpand(calls.args(callOf("f((...))"))), false)
		assert.eq(calls.mayExpand(calls.args(callOf("f((unpack(t)))"))), false)
	end)

	suite:case("only looks at the last argument", function(assert)
		assert.eq(calls.mayExpand(calls.args(callOf("f(unpack(t), 1)"))), false)
		assert.eq(calls.mayExpand(calls.args(callOf("f(..., 1)"))), false)
	end)
end)
