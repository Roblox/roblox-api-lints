-- `UDim2.new(xScale, xOffset, yScale, yOffset)` where the scale pair or the offset pair is the literal `0` says in four
-- numbers what `UDim2.fromScale` or `UDim2.fromOffset` says in two.
--
--   UDim2.new(1, 0, 1, 0)         info: fixed to UDim2.fromScale(1, 1)
--   UDim2.new(0, 8, 0, 8)         info: fixed to UDim2.fromOffset(8, 8)
--   UDim2.new(0.5, 4, 0.5, 4)     fine: both parts are used
--   UDim2.new(0, 0, 0, 0)         fine: either form fits, and neither reads better
--
-- Only the literal `0` counts, so `UDim2.new(1, offset, 1, 0)` is not simplified: `offset` may not be zero. The fix
-- rewrites the call from the text of the two arguments it keeps, so it is left out when the call holds a comment
-- anywhere, which the rewrite would delete (the message is still reported). A kept argument may span lines: its text is
-- copied as written.
--
-- This is style, not a bug, so it is `info`. Raise it with `ruleconfigs = { prefer_udim2_from_scale_or_offset = {
-- severity = "warning" } }`, or silence it with `{ off = true }`.

local api = require("@api")
local datatypeCall = require("@util/datatype_call")
local ignore = require("@util/ignore")
local lintTypes = require("@std/commands/lint/types")
local path = require("@std/path")
local syntax = require("@std/syntax")
local violation = require("@util/violation")
local visitor = require("@std/syntax/visitor")

local name = "prefer_udim2_from_scale_or_offset"

local function lint(
	root: syntax.CstStatBlock,
	sourcepath: path.Path?,
	context: lintTypes.RuleContext
): { lintTypes.LintViolation }
	api.use(context)
	if ignore.skipped(sourcepath, context.options) then
		return {}
	end
	local violations = {}

	local v = visitor.create()
	v.visitExprCall = function(call: syntax.CstExprCall)
		local args = datatypeCall.staticCall(call, "UDim2", "new")
		if not args or #args ~= 4 or datatypeCall.mayExpand(args) then
			return true
		end

		local function isZero(expr: syntax.CstExpr): boolean
			return datatypeCall.numberValue(expr) == 0
		end
		local scaleOnly = isZero(args[2]) and isZero(args[4])
		local offsetOnly = isZero(args[1]) and isZero(args[3])
		-- All four zero fits both forms equally, so neither is suggested.
		if scaleOnly == offsetOnly then
			return true
		end

		local method = if scaleOnly then "fromScale" else "fromOffset"
		local first, second = args[if scaleOnly then 1 else 2], args[if scaleOnly then 3 else 4]
		local firstText, secondText = datatypeCall.sourceText(first), datatypeCall.sourceText(second)
		local fix = if firstText and secondText and not datatypeCall.hasComment(call)
			then { location = call.location, fix = `UDim2.{method}({firstText}, {secondText})` }
			else nil

		table.insert(
			violations,
			violation(
				name,
				sourcepath,
				call.location,
				`UDim2.new with a zero {if scaleOnly then "offset" else "scale"} pair reads more clearly as UDim2.{method}.`,
				"info",
				api.datatypeUrl("UDim2"),
				fix
			)
		)
		return true
	end
	visitor.visit(root, v)

	return violations
end

return table.freeze({ name = name, lint = lint })
