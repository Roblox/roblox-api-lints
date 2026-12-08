--!strict
local parser = require("@std/syntax/parser")
local syntax = require("@std/syntax")
local test = require("@std/test")
local visitor = require("@std/syntax/visitor")

local visit = require("@util/visit")

-- The names of the functions called in `src`, in order, with or without stopping at nested functions.
local function calledNames(src: string, skip: boolean): { string }
	local names: { string } = {}
	local v = visitor.create()
	if skip then
		visit.skipFunctions(v)
	end
	v.visitExprCall = function(call: syntax.CstExprCall)
		if call.func.tag == "global" then
			table.insert(names, (call.func :: syntax.CstExprGlobal).name.text)
		end
		return true
	end
	visitor.visit(parser.parse(src).root, v)
	return names
end

test.suite("visit.skipFunctions", function(suite)
	suite:case("without it a visitor sees calls inside every kind of function", function(assert)
		local src = "a()\nlocal f = function() b() end\nlocal function g() c() end\nfunction h() d() end\ne()"
		assert.eq(calledNames(src, false), { "a", "b", "c", "d", "e" })
	end)

	suite:case(
		"with it a visitor stops at a function expression, a function statement and a local function",
		function(assert)
			local src = "a()\nlocal f = function() b() end\nlocal function g() c() end\nfunction h() d() end\ne()"
			assert.eq(calledNames(src, true), { "a", "e" })
		end
	)

	suite:case("still sees the arguments of a call and the code around a function", function(assert)
		assert.eq(calledNames("a(b(), function() c() end, d())", true), { "a", "b", "d" })
		assert.eq(calledNames("if x then a() else b() end", true), { "a", "b" })
	end)

	suite:case("returns the visitor it was given", function(assert)
		local v = visitor.create()
		assert.eq(visit.skipFunctions(v), v)
	end)
end)
