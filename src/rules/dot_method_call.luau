--!strict
-- An engine method called with `.` instead of `:` throws "Expected ':' not '.' calling member function X".
--
--   part.Destroy()                      error, fixed to part:Destroy()
--   part.FindFirstChild("x")            error: "x" cannot be the instance
--   workspace.Raycast(Vector3.zero, d)  error: a Vector3 cannot be the instance
--   part.FindFirstChild(part, "x")      fine: the receiver is passed as self
--
-- When the first argument could be an instance (`a.Method(b)`), the call is left alone.

local api = require("@api")
local lintTypes = require("@std/commands/lint/types")
local path = require("@std/path")
local resolve = require("@util/resolve")
local syntax = require("@std/syntax")
local violation = require("@util/violation")
local visitor = require("@std/syntax/visitor")

local name = "dot_method_call"

-- Expressions that are never an Instance.
local LITERAL_TAGS: { [string]: true } = {
	string = true,
	number = true,
	boolean = true,
	nil_ = true,
	table = true,
	["function"] = true,
	interpolatedstring = true,
	unary = true,
}

-- `Vector3.new(...)`, `CFrame.identity`, `Enum.Material.Plastic`: rooted in a datatype or Enum global.
local function isDatatypeValue(expr: syntax.CstExpr): boolean
	local cursor = expr
	while true do
		if cursor.tag == "call" then
			cursor = (cursor :: syntax.CstExprCall).func
		elseif cursor.tag == "indexname" then
			cursor = (cursor :: syntax.CstExprIndexName).expression
		elseif cursor.tag == "global" then
			local global = (cursor :: syntax.CstExprGlobal).name.text
			return global == "Enum" or api.datatype(global) ~= nil
		else
			return false
		end
	end
end

local function cannotBeInstance(arg: syntax.CstExpr): boolean
	return LITERAL_TAGS[if arg.tag == "nil" then "nil_" else arg.tag] == true or isDatatypeValue(arg)
end

local function lint(
	root: syntax.CstStatBlock,
	sourcepath: path.Path?,
	context: lintTypes.RuleContext
): { lintTypes.LintViolation }
	api.use(context)
	local violations = {}
	local resolver = resolve.create(root)

	local v = visitor.create()
	v.visitExprCall = function(call: syntax.CstExprCall)
		if call.func.tag ~= "indexname" then
			return true
		end
		local func = call.func :: syntax.CstExprIndexName
		if func.accessor.text ~= "." then
			return true
		end
		local receiver = resolver.classOf(func.expression)
		if not receiver then
			return true
		end
		local member, owner, canonical = api.findMember(receiver.className, func.index.text)
		if not member or not owner or member.kind ~= "Function" then
			return true
		end

		local first: syntax.CstExpr? = nil
		for _, arg in call.arguments do
			first = arg
			break
		end
		if first and not cannotBeInstance(first) then
			return true
		end

		local shown = canonical or func.index.text
		table.insert(
			violations,
			violation(
				name,
				sourcepath,
				func.indexLocation,
				`{owner}.{shown} is a method; call it with ':' (it throws "Expected ':' not '.'").`,
				"error",
				api.classUrl(owner, shown),
				{ location = func.accessor.location, fix = ":" }
			)
		)
		return true
	end
	visitor.visit(root, v)

	return violations
end

return table.freeze({ name = name, lint = lint })
