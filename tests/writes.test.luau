--!strict
local parser = require("@std/syntax/parser")
local syntax = require("@std/syntax")
local test = require("@std/test")
local visitor = require("@std/syntax/visitor")

local writes = require("@util/writes")

-- Every expression in `src` that `targets` marks as written, as the source text of its last name: `a.b` -> "b".
local function writtenNames(src: string, functionNames: boolean?): { string }
	local root = parser.parse(src).root
	local written = writes.targets(root, functionNames)
	local names: { string } = {}
	local v = visitor.create()
	v.visitExprIndexName = function(node: syntax.CstExprIndexName)
		if written[node] then
			table.insert(names, node.index.text)
		end
		return true
	end
	visitor.visit(root, v)
	table.sort(names)
	return names
end

test.suite("writes.targets", function(suite)
	suite:case("marks the variables of an assignment and of a compound assignment", function(assert)
		assert.eq(writtenNames("a.b = 1"), { "b" })
		assert.eq(writtenNames("a.b += 1"), { "b" })
		assert.eq(writtenNames("a.b ..= 'x'"), { "b" })
		assert.eq(writtenNames("a.b, c.d = 1, 2"), { "b", "d" })
	end)

	suite:case("does not mark a read, or the object a write goes through", function(assert)
		assert.eq(writtenNames("local _ = a.b"), {})
		assert.eq(writtenNames("f(a.b)"), {})
		-- `a.b` is read to reach `.c`; only `.c` is written.
		assert.eq(writtenNames("a.b.c = 1"), { "c" })
		assert.eq(writtenNames("a.b[k] = 1"), {})
	end)

	suite:case("finds writes nested in functions and blocks", function(assert)
		assert.eq(writtenNames("local function f() if x then a.b = 1 end end"), { "b" })
		assert.eq(writtenNames("for i = 1, 2 do a.b += i end"), { "b" })
	end)

	suite:case("leaves the name in a function statement alone unless asked", function(assert)
		assert.eq(writtenNames("function a.b.c() end"), {})
		assert.eq(writtenNames("function a.b:m() end"), {})
	end)

	suite:case("with functionNames marks every dot link of a function statement's name", function(assert)
		assert.eq(writtenNames("function a.b.c() end", true), { "b", "c" })
		-- The method name is a link of the name too: `a.b:m` is an index node.
		assert.eq(writtenNames("function a.b:m() end", true), { "b", "m" })
		assert.eq(writtenNames("function a.b() end", true), { "b" })
		-- A read inside the body is still a read.
		assert.eq(writtenNames("function a.b() return x.y end", true), { "b" })
	end)
end)

test.suite("writes.assignments", function(suite)
	local function assignmentOf(src: string): syntax.CstStatAssign
		return parser.parse(src).root.statements[1] :: syntax.CstStatAssign
	end

	suite:case("pairs each target with the value it receives", function(assert)
		local pairs = writes.assignments(assignmentOf("a, b = 1, 2"))
		assert.eq(#pairs, 2)
		assert.eq(pairs[1].target.tag, "global")
		assert.eq((pairs[1].value :: syntax.CstExpr).tag, "number")
		assert.eq((pairs[2].value :: syntax.CstExpr).tag, "number")
	end)

	suite:case("leaves the value nil for a target the list does not reach", function(assert)
		local pairs = writes.assignments(assignmentOf("a, b, c = 1, 2"))
		assert.eq(#pairs, 3)
		assert.neq(pairs[2].value, nil)
		assert.eq(pairs[3].value, nil)
		-- A call fills the rest at runtime, but only the first target is paired with it here.
		local spread = writes.assignments(assignmentOf("a, b = f()"))
		assert.eq((spread[1].value :: syntax.CstExpr).tag, "call")
		assert.eq(spread[2].value, nil)
	end)

	suite:case("handles a single assignment", function(assert)
		local pairs = writes.assignments(assignmentOf("a.b = f"))
		assert.eq(#pairs, 1)
		assert.eq(pairs[1].target.tag, "indexname")
	end)
end)

test.suite("writes.compoundTargets", function(suite)
	suite:case("marks only the variable of a compound assignment, which reads before it writes", function(assert)
		local root = parser.parse("a.b += 1\na.c = 2\na.d ..= 'x'").root
		local compound = writes.compoundTargets(root)
		local names: { string } = {}
		local v = visitor.create()
		v.visitExprIndexName = function(node: syntax.CstExprIndexName)
			if compound[node] then
				table.insert(names, node.index.text)
			end
			return true
		end
		visitor.visit(root, v)
		table.sort(names)
		assert.eq(names, { "b", "d" })
	end)
end)
