--!strict
-- `Color3.new(r, g, b)` takes components from 0 to 1. A number literal outside that range is almost always a 0 to 255
-- value meant for `Color3.fromRGB`, and it does not raise an error: it just does not give the color that was written.
--
--   Color3.new(255, 0, 0)         warning: fixed to Color3.fromRGB(255, 0, 0)
--   Color3.new(1, 0, 0)           fine: red
--   Color3.new(0.5, 0.5, 0.5)     fine
--
-- Only a number literal is judged, so `Color3.new(r, g, b)` with variables is left alone. The fix renames `new` to
-- `fromRGB`, and is offered only when all three arguments are whole-number literals from 0 to 255 and at least one is
-- above 25. A value above 1 can be deliberate (a brighter-than-white component), so the fix is a suggestion for the
-- common mistake, not a certainty, and a small overbright value or one that does not fit 0 to 255 gets the message
-- without a fix. Only the first three arguments are components, so an extra fourth one is not judged.
--
-- It is a `warning` because what the engine does with an out-of-range component has not been verified for this rule:
-- the message only states the documented range.

local api = require("@api")
local datatypeCall = require("@util/datatype_call")
local ignore = require("@util/ignore")
local lintTypes = require("@std/commands/lint/types")
local path = require("@std/path")
local syntax = require("@std/syntax")
local violation = require("@util/violation")
local visitor = require("@std/syntax/visitor")

local name = "color3_new_out_of_range"
-- Small values above 1 (`Color3.new(2, 2, 2)`) are often deliberate overbright colors for Neon or glow, and fromRGB
-- would turn them almost black, so the fix needs a component this large to be sure 0 to 255 was meant.
local FROM_RGB_ABOVE = 25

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
		local args = datatypeCall.staticCall(call, "Color3", "new")
		if not args or datatypeCall.mayExpand(args) then
			return true
		end

		-- The first literal outside 0 to 1, for the message; nil when every literal is in range.
		local offending: number? = nil
		local values: { number? } = {}
		for i = 1, math.min(#args, 3) do
			local value = datatypeCall.numberValue(args[i])
			values[i] = value
			if value and (value > 1 or value < 0) and not offending then
				offending = value
			end
		end
		if not offending then
			return true
		end

		-- fromRGB takes whole numbers from 0 to 255; offer it only when the call is clearly that.
		local fixable = #args == 3
		local largest = 0
		if fixable then
			for i = 1, 3 do
				local value = values[i]
				if not value or value ~= math.floor(value) or value < 0 or value > 255 then
					fixable = false
					break
				end
				largest = math.max(largest, value)
			end
		end
		if largest <= FROM_RGB_ABOVE then
			fixable = false
		end

		local func = call.func :: syntax.CstExprIndexName
		local suggestion = if fixable then " It looks like 0 to 255 values, so use Color3.fromRGB." else " For 0 to 255 values use Color3.fromRGB."
		table.insert(
			violations,
			violation(
				name,
				sourcepath,
				call.location,
				`Color3.new takes components from 0 to 1, but {offending} is outside that range.{suggestion}`,
				"warning",
				api.datatypeUrl("Color3"),
				if fixable then { location = func.indexLocation, fix = "fromRGB" } else nil
			)
		)
		return true
	end
	visitor.visit(root, v)

	return violations
end

return table.freeze({ name = name, lint = lint })
