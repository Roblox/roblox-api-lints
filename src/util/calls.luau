--!strict
-- Reading the arguments of a call: the list, and whether the list can be trusted to be the whole story.

local literal = require("@util/literal")
local syntax = require("@std/syntax")

-- The arguments of `call` in order. `call.arguments` is iterable but has no length or index.
local function args(call: syntax.CstExprCall): { syntax.CstExpr }
	local found: { syntax.CstExpr } = {}
	for _, arg in call.arguments do
		table.insert(found, arg)
	end
	return found
end

-- True when the last argument can stand for several values (`...`, `unpack(t)`, `table.unpack(t)`), so the number of
-- arguments the call really passes is not known. A rule that judges an argument count must not report such a call.
local function mayExpand(arguments: { syntax.CstExpr }): boolean
	local last = arguments[#arguments]
	if not last then
		return false
	end
	local inner = literal.unwrap(last)
	if inner.tag == "vararg" then
		return true
	elseif inner.tag == "call" then
		local func = (inner :: syntax.CstExprCall).func
		if func.tag == "global" then
			return (func :: syntax.CstExprGlobal).name.text == "unpack"
		elseif func.tag == "indexname" then
			local indexed = func :: syntax.CstExprIndexName
			return indexed.index.text == "unpack"
				and indexed.expression.tag == "global"
				and (indexed.expression :: syntax.CstExprGlobal).name.text == "table"
		end
	end
	return false
end

return table.freeze({ args = args, mayExpand = mayExpand })
