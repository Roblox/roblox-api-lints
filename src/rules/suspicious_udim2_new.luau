--!strict
-- `UDim2.new` has two forms: four numbers (`xScale, xOffset, yScale, yOffset`) or two `UDim` values. A call with one,
-- two or three arguments is neither, and usually means `UDim2.fromScale` or `UDim2.fromOffset` was meant.
--
--   UDim2.new(1, 1)                              warning: two numbers
--   UDim2.new(1, 0, 1)                           warning: three
--   UDim2.new(UDim.new(1, 0), UDim.new(0, 8))    fine: the two-UDim form
--   UDim2.new(a, b)                              fine: a and b may be UDim values
--   UDim2.new(1, 0, 1, 0)                        fine
--   UDim2.new()                                  fine: the zero UDim2
--
-- Two arguments are reported only when at least one is a number literal; with none, they may be the two `UDim` values
-- and nothing can be said. A call whose last argument is a call or `...` is left alone too, since that may supply the
-- rest. There is no fix: whether scale or offset was meant is a guess.
--
-- It is a `warning` because what the engine does with the other argument counts has not been verified for this rule:
-- the message only states the two documented forms.

local api = require("@api")
local datatypeCall = require("@util/datatype_call")
local ignore = require("@util/ignore")
local lintTypes = require("@std/commands/lint/types")
local path = require("@std/path")
local syntax = require("@std/syntax")
local violation = require("@util/violation")
local visitor = require("@std/syntax/visitor")

local name = "suspicious_udim2_new"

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
		if not args or datatypeCall.mayExpand(args) then
			return true
		end
		-- The rule judges only the count, and any trailing call (`UDim2.new(getSize())`) may return the missing values.
		local last = args[#args]
		if last and last.tag == "call" then
			return true
		end

		local count = #args
		if count < 1 or count > 3 then
			return true
		end
		if count == 2 then
			local hasNumber = datatypeCall.numberValue(args[1]) ~= nil or datatypeCall.numberValue(args[2]) ~= nil
			if not hasNumber then
				return true
			end
		end

		table.insert(
			violations,
			violation(
				name,
				sourcepath,
				call.location,
				`UDim2.new takes four numbers (xScale, xOffset, yScale, yOffset) or two UDim values, not {count}. UDim2.fromScale and UDim2.fromOffset take two numbers.`,
				"warning",
				api.datatypeUrl("UDim2")
			)
		)
		return true
	end
	visitor.visit(root, v)

	return violations
end

return table.freeze({ name = name, lint = lint })
