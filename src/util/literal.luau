--!strict
-- What a literal expression is, for rules that check a value against a declared type. Parentheses and `:: T`
-- do not change a value. Anything that is not a plain literal (a call, a name, `-1`) is unknown, and a rule
-- must not report it.

local syntax = require("@std/syntax")

export type Kind = "string" | "number" | "boolean" | "nil" | "table"
export type Literal = { kind: Kind, text: string? }

local function unwrap(expr: syntax.CstExpr): syntax.CstExpr
	local cursor = expr
	while cursor.tag == "group" or cursor.tag == "cast" do
		cursor = if cursor.tag == "group"
			then (cursor :: syntax.CstExprGroup).expression
			else (cursor :: syntax.CstExprTypeAssertion).operand
	end
	return cursor
end

local function of(expr: syntax.CstExpr): Literal?
	local inner = unwrap(expr)
	local tag = inner.tag
	if tag == "string" then
		return { kind = "string", text = (inner :: syntax.CstExprConstantString).value.text }
	elseif tag == "number" or tag == "boolean" or tag == "table" then
		return { kind = tag :: Kind }
	elseif tag == "nil" then
		return { kind = "nil" }
	end
	return nil
end

return table.freeze({ of = of, unwrap = unwrap })
