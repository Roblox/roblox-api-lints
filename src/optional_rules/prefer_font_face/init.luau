-- Checks for assignments to the legacy `Font` property on `GuiObject` instances in favor of `FontFace`.

local api = require("@api")
local lintTypes = require("@std/commands/lint/types")
local literal = require("@util/literal")
local path = require("@std/path")
local resolve = require("@util/resolve")
local syntax = require("@std/syntax")
local violation = require("@util/violation")
local visitor = require("@std/syntax/visitor")
local writes = require("@util/writes")

local name = "prefer_font_face"

local function lint(
	root: syntax.CstStatBlock,
	sourcepath: path.Path?,
	context: lintTypes.RuleContext
): { lintTypes.LintViolation }
	api.use(context)
	local violations = {}
	local resolver = resolve.create(root)
	local targetUrl = api.classUrl("TextLabel", "FontFace")

	local v = visitor.create()
	v.visitStatAssign = function(node: syntax.CstStatAssign)
		for _, pair in writes.assignments(node) do
			local target = literal.unwrap(pair.target)
			if target.tag ~= "indexname" then
				continue
			end
			local idx = target :: syntax.CstExprIndexName
			if idx.accessor.text ~= "." or api.canonicalName(idx.index.text) ~= "Font" then
				continue
			end
			local receiver = resolver.classOf(idx.expression)
			if not receiver or not api.isA(receiver.className, "GuiObject") then
				continue
			end
			if not resolve.member(receiver, "FontFace", "Property") then
				continue
			end
			table.insert(
				violations,
				violation(
					name,
					sourcepath,
					idx.indexLocation,
					`Use \`FontFace\` (with \`Font.fromEnum\` or \`Font.fromId\`) instead of \`Font\` on \`{receiver.className}\` for weight, style, and custom font support.`,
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
