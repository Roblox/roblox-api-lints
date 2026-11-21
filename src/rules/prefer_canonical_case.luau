--!strict
-- The engine accepts a lowercase first letter when a member is read, called or connected (`part.anchored`,
-- `game:getService`, `renderStepped:Connect`) and on a few datatype statics (`Vector3.fromAxis`), but the
-- docs, the dumps and the style guide use the capitalized name. That code works, so it is `info`; raise
-- or silence it per project with `severity` or `off` in the rule's config.
--
-- Assigning to a property is different: `part.anchored = true` and `part.size += v` throw "is not a valid
-- member" (verified against the engine), so those are errors.
--
-- Names the dump lists itself as deprecated aliases (`archivable`) are deprecated_api's, not this
-- rule's, so nothing is reported twice.

local api = require("@api")
local ignore = require("@util/ignore")
local lintTypes = require("@std/commands/lint/types")
local path = require("@std/path")
local resolve = require("@util/resolve")
local syntax = require("@std/syntax")
local violation = require("@util/violation")
local visitor = require("@std/syntax/visitor")

local name = "prefer_canonical_case"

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

	local function report(node: syntax.CstExprIndexName, canonical: string, target: string)
		local assigned = assignTargets[node]
		table.insert(
			violations,
			violation(
				name,
				sourcepath,
				node.indexLocation,
				if assigned
					then `'{node.index.text}' can't be assigned: the engine accepts a lowercase name only when reading or calling. Use '{canonical}'.`
					else `'{node.index.text}' works but is a nonstandard lowercase name. Use '{canonical}'.`,
				if assigned then "error" else "info",
				target,
				{ location = node.index.location, fix = canonical }
			)
		)
	end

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
		local key = node.index.text

		-- Vector3.fromAxis. A global that is not shadowed by a local has the engine's datatype.
		if node.expression.tag == "global" and node.accessor.text == "." then
			local datatype = (node.expression :: syntax.CstExprGlobal).name.text
			local canonical = api.legacyStaticAlias(datatype, key)
			if canonical then
				report(node, canonical, api.datatypeUrl(datatype))
				return true
			end
		end

		local receiver = resolver.classOf(node.expression)
		if not receiver then
			return true
		end
		local member, owner, canonical = api.findMember(receiver.className, key)
		if not member or not owner or not canonical then
			return true
		end
		-- assign_to_readonly owns this token; capitalizing it would only lead to that error.
		if assignTargets[node] and member.readOnly then
			return true
		end
		-- deprecated_api owns every deprecated member; a second fix on the token would conflict, and the
		-- capitalized name may itself be deprecated.
		if member.deprecated then
			return true
		end
		report(node, canonical, api.classUrl(owner, canonical))
		return true
	end
	visitor.visit(root, v)

	return violations
end

return table.freeze({ name = name, lint = lint })
