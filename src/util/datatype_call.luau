--!strict
-- Reading a call to a datatype's constructor from syntax: `UDim2.new(1, 0, 1, 0)`, `Color3.new(255, 0, 0)`.
-- Rules that check the arguments of such a call share this, so each one only says what is wrong with them.

local literal = require("@util/literal")
local printer = require("@std/syntax/printer")
local syntax = require("@std/syntax")

-- The arguments of `Datatype.method(...)` when `call` is exactly that (the global `Datatype`, a `.` call), else nil.
local function staticCall(call: syntax.CstExprCall, datatype: string, method: string): { syntax.CstExpr }?
	if call.func.tag ~= "indexname" then
		return nil
	end
	local func = call.func :: syntax.CstExprIndexName
	if func.accessor.text ~= "." or func.index.text ~= method then
		return nil
	end
	if func.expression.tag ~= "global" or (func.expression :: syntax.CstExprGlobal).name.text ~= datatype then
		return nil
	end
	local args: { syntax.CstExpr } = {}
	for _, arg in call.arguments do
		table.insert(args, arg)
	end
	return args
end

-- True when the last argument can stand for several values (`...`, `unpack(t)`, `table.unpack(t)`), so the number of
-- arguments the call really passes is not known.
local function mayExpand(args: { syntax.CstExpr }): boolean
	local last = args[#args]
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

-- The value of a number literal, `-` included (`-1`), or nil for anything that is not one.
local function numberValue(expr: syntax.CstExpr): number?
	local inner = literal.unwrap(expr)
	if inner.tag == "number" then
		return (inner :: syntax.CstExprConstantNumber).value
	elseif inner.tag == "unary" then
		local unary = inner :: syntax.CstExprUnary
		if unary.operator.text == "-" then
			local operand = literal.unwrap(unary.operand)
			if operand.tag == "number" then
				return -(operand :: syntax.CstExprConstantNumber).value
			end
		end
	end
	return nil
end

-- An argument as source text, for rebuilding a call in a fix. nil when it cannot be copied safely: a comment or a
-- line break in it would change or break the line it is copied into.
local function sourceText(expr: syntax.CstExpr): string?
	local text = printer.printNode(expr):gsub("^%s+", ""):gsub("%s+$", "")
	if text:find("--", 1, true) or text:find("\n", 1, true) then
		return nil
	end
	return text
end

-- True when a comment sits anywhere from the start of `call` to its closing parenthesis. A fix that rewrites the
-- whole call would delete it. A comment after the closing parenthesis is outside the call and does not count.
local function hasComment(call: syntax.CstExprCall): boolean
	local text = printer.printNode(call)
	if call.closeParens then
		local trailing = {}
		for _, trivia in call.closeParens.trailingTrivia do
			table.insert(trailing, trivia.text)
		end
		local suffix = table.concat(trailing)
		if suffix ~= "" and text:sub(-#suffix) == suffix then
			text = text:sub(1, -#suffix - 1)
		end
	end
	return text:find("--", 1, true) ~= nil
end

return table.freeze({
	staticCall = staticCall,
	mayExpand = mayExpand,
	numberValue = numberValue,
	sourceText = sourceText,
	hasComment = hasComment,
})
