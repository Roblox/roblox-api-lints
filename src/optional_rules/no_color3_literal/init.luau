-- Checks for `Color3` constructor calls in code instead of design tokens or stylesheet attributes.

local api = require("@api")
local datatypeCall = require("@util/datatype_call")
local lintTypes = require("@std/commands/lint/types")
local path = require("@std/path")
local syntax = require("@std/syntax")
local violation = require("@util/violation")
local visitor = require("@std/syntax/visitor")

local name = "no_color3_literal"

local CONSTRUCTORS: { [string]: true } = table.freeze({
	new = true,
	fromRGB = true,
	fromHSV = true,
	fromHex = true,
})

local function lint(
	root: syntax.CstStatBlock,
	sourcepath: path.Path?,
	context: lintTypes.RuleContext
): { lintTypes.LintViolation }
	api.use(context)
	local violations = {}
	local targetUrl = api.datatypeUrl("Color3")

	local v = visitor.create()
	v.visitExprCall = function(call: syntax.CstExprCall)
		local datatype, method = datatypeCall.staticName(call)
		if datatype == "Color3" and method and CONSTRUCTORS[method] then
			table.insert(
				violations,
				violation(
					name,
					sourcepath,
					call.location,
					`Avoid constructing colors directly with \`Color3.{method}\`. Reference a color token from a \`StyleSheet\` attribute or design-token module instead.`,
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
