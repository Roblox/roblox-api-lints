-- Checks for direct assignments to visual styling properties on `GuiObject` instances.

local api = require("@api")
local lintTypes = require("@std/commands/lint/types")
local literal = require("@util/literal")
local path = require("@std/path")
local resolve = require("@util/resolve")
local syntax = require("@std/syntax")
local violation = require("@util/violation")
local visitor = require("@std/syntax/visitor")
local writes = require("@util/writes")

local name = "prefer_stylesheet_styling"

local DEFAULT_PROPERTIES: { [string]: true } = table.freeze({
	BackgroundColor3 = true,
	BackgroundTransparency = true,
	BorderColor3 = true,
	BorderSizePixel = true,
	Font = true,
	FontFace = true,
	ImageColor3 = true,
	PlaceholderColor3 = true,
	ScrollBarImageColor3 = true,
	TextColor3 = true,
	TextSize = true,
	TextStrokeColor3 = true,
	TextStrokeTransparency = true,
	TextTransparency = true,
})

local function watchedProperties(options: { [string]: unknown }): { [string]: true }
	local custom = options.properties
	if type(custom) ~= "table" then
		return DEFAULT_PROPERTIES
	end
	local set: { [string]: true } = {}
	for _, prop in custom :: { unknown } do
		if type(prop) == "string" then
			set[prop] = true
		end
	end
	return set
end

local function lint(
	root: syntax.CstStatBlock,
	sourcepath: path.Path?,
	context: lintTypes.RuleContext
): { lintTypes.LintViolation }
	api.use(context)
	local violations = {}
	local resolver = resolve.create(root)
	local properties = watchedProperties(context.options)
	local targetUrl = api.classUrl("StyleSheet")

	local function checkTarget(expr: syntax.CstExpr)
		local inner = literal.unwrap(expr)
		if inner.tag ~= "indexname" then
			return
		end
		local idx = inner :: syntax.CstExprIndexName
		if idx.accessor.text ~= "." then
			return
		end
		local prop = api.canonicalName(idx.index.text)
		if not properties[prop] then
			return
		end
		local receiver = resolver.classOf(idx.expression)
		if not receiver or not api.isA(receiver.className, "GuiObject") then
			return
		end
		if not resolve.member(receiver, prop, "Property") then
			return
		end
		table.insert(
			violations,
			violation(
				name,
				sourcepath,
				idx.indexLocation,
				`Avoid setting \`{prop}\` directly on a \`{receiver.className}\`. Define it in a \`StyleSheet\` / \`StyleRule\` and apply it with tags (\`AddTag\`) or a \`StyleLink\`.`,
				"info",
				targetUrl
			)
		)
	end

	local v = visitor.create()
	v.visitStatAssign = function(node: syntax.CstStatAssign)
		for _, pair in writes.assignments(node) do
			checkTarget(pair.target)
		end
		return true
	end
	v.visitStatCompoundAssign = function(node: syntax.CstStatCompoundAssign)
		checkTarget(node.variable)
		return true
	end
	visitor.visit(root, v)

	return violations
end

return table.freeze({ name = name, lint = lint })
