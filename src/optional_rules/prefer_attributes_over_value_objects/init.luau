-- Checks for `Instance.new` calls creating `*Value` objects whose types attributes support.

local api = require("@api")
local datatypeCall = require("@util/datatype_call")
local lintTypes = require("@std/commands/lint/types")
local path = require("@std/path")
local resolve = require("@util/resolve")
local syntax = require("@std/syntax")
local violation = require("@util/violation")
local visitor = require("@std/syntax/visitor")

local name = "prefer_attributes_over_value_objects"

-- `ValueBase` subclasses whose value types are supported by `Instance:SetAttribute`. `ObjectValue` and `RayValue` are
-- intentionally excluded because attributes cannot store Instance references or Ray values.
local VALUE_CLASSES: { [string]: true } = table.freeze({
	BoolValue = true,
	BrickColorValue = true,
	CFrameValue = true,
	Color3Value = true,
	IntValue = true,
	NumberValue = true,
	StringValue = true,
	Vector3Value = true,
})

local function lint(
	root: syntax.CstStatBlock,
	sourcepath: path.Path?,
	context: lintTypes.RuleContext
): { lintTypes.LintViolation }
	api.use(context)
	local violations = {}
	local resolver = resolve.create(root)
	local targetUrl = api.classUrl("Instance", "SetAttribute")

	local v = visitor.create()
	v.visitExprCall = function(call: syntax.CstExprCall)
		local args = datatypeCall.staticCall(call, "Instance", "new")
		if not args then
			return true
		end
		local className = resolver.stringArg(call, 1)
		if className and VALUE_CLASSES[className] then
			table.insert(
				violations,
				violation(
					name,
					sourcepath,
					call.location,
					`Use \`Instance:SetAttribute\` / \`GetAttribute\` instead of \`Instance.new("{className}")\` to avoid extra instance overhead.`,
					"info",
					targetUrl
				)
			)
		end
		return true
	end
	visitor.visit(root, v)

	return violations
end

return table.freeze({ name = name, lint = lint })
