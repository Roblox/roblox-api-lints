--!strict
-- Assigning to a property the dump marks ReadOnly throws at runtime.
--
--   workspace.CurrentCamera = nil   fine
--   part.ClassName = "Foo"          error: ClassName is read-only
--   part.Position += v              fine

local api = require("@api")
local ignore = require("@util/ignore")
local lintTypes = require("@std/commands/lint/types")
local path = require("@std/path")
local resolve = require("@util/resolve")
local syntax = require("@std/syntax")
local violation = require("@util/violation")
local visitor = require("@std/syntax/visitor")

local name = "assign_to_readonly"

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
	local resolver = resolve.create(root)
	local assignTargets: { [syntax.CstExpr]: true } = {}

	local collector = visitor.create()
	collector.visitStatAssign = function(node: syntax.CstStatAssign)
		for _, var in node.variables do
			assignTargets[var] = true
		end
		return true
	end
	collector.visitStatCompoundAssign = function(node: syntax.CstStatCompoundAssign)
		assignTargets[node.variable] = true
		return true
	end
	visitor.visit(root, collector)

	local v = visitor.create()
	v.visitExprIndexName = function(node: syntax.CstExprIndexName)
		if not assignTargets[node] or node.accessor.text ~= "." then
			return true
		end
		local receiver = resolver.classOf(node.expression)
		if not receiver then
			return true
		end
		local member, owner, canonical = api.findMember(receiver.className, node.index.text)
		-- not_scriptable_member already reports a member scripts cannot use at all.
		if member and owner and member.kind == "Property" and member.readOnly and not member.notScriptable then
			local shown = canonical or node.index.text
			table.insert(
				violations,
				violation(
					name,
					sourcepath,
					node.indexLocation,
					`{owner}.{shown} is read-only and can't be assigned.`,
					"error",
					api.classUrl(owner, shown)
				)
			)
		end
		return true
	end
	visitor.visit(root, v)

	return violations
end

return table.freeze({ name = name, lint = lint })
