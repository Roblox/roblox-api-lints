-- Reports `Color3` constructors in feature code, which should take their colors from a shared palette.

local api = require("@api")
local datatypeCall = require("@util/datatype_call")
local lintTypes = require("@std/commands/lint/types")
local path = require("@std/path")
local syntax = require("@std/syntax")
local violation = require("@util/violation")
local visitor = require("@std/syntax/visitor")

local name = "no_custom_color"

local CONSTRUCTORS: { [string]: true } = { new = true, fromRGB = true, fromHSV = true, fromHex = true }

local function lint(
	root: syntax.CstStatBlock,
	sourcepath: path.Path?,
	context: lintTypes.RuleContext
): { lintTypes.LintViolation }
	api.use(context)
	local violations = {}

	local v = visitor.create()
	v.visitTypeTypeof = function()
		return false
	end
	v.visitExprCall = function(call: syntax.CstExprCall)
		local datatype, method = datatypeCall.staticName(call)
		if datatype ~= "Color3" or not method or not CONSTRUCTORS[method] then
			return true
		end
		table.insert(
			violations,
			violation(
				name,
				sourcepath,
				call.location,
				`Color3.{method} defines a color in feature code. Use a color from a shared palette or StyleSheet attribute (GetAttribute) so it follows the theme.`,
				"warning",
				api.datatypeUrl("Color3")
			)
		)
		return true
	end
	visitor.visit(root, v)

	return violations
end

return table.freeze({ name = name, lint = lint })
