-- Feature code should take its colors from a shared palette, so they follow the theme and can be changed in one place.
-- This reports every call that builds a color from components:
--
--   Color3.new(1, 0, 0)               warning
--   Color3.fromRGB(255, 0, 0)         warning
--   Color3.fromHSV(0.5, 1, 1)         warning
--   Color3.fromHex("#282828")         warning
--   theme.Primary                     fine: a color from the palette
--
-- The arguments do not matter, and there is no fix: which palette entry replaces the color is the author's call. A
-- local named `Color3` is a different value and is left alone, and so is a reference that is not called
-- (`local make = Color3.fromRGB`).
--
-- The palette file itself has to build its colors somewhere. Exempt it with lute's per-rule `ignores`:
-- `ruleconfigs = { no_custom_color = { ignores = { "**/Palette.luau" } } }`.
--
-- It is off until asked for, because most projects define colors in feature code on purpose. That is why it lives in
-- optional_rules: add this file to lute's `rulepaths` to turn it on.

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
				`Color3.{method} defines a color in feature code. Use a color from the shared palette so it follows the theme.`,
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
