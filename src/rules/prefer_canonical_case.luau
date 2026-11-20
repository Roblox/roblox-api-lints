--!strict
-- The engine accepts a lowercase first letter on any member (`renderStepped`, `part.anchored`,
-- `game:getService`) and on a few datatype statics (`Vector3.fromAxis`), but the docs, the dumps and
-- the style guide use the capitalized name. The code works, so this is `info`, not a warning; raise
-- or silence it per project with `severity` or `off` in the rule's config.
--
-- Names the dump lists itself as deprecated aliases (`archivable`) are deprecated_api's, not this
-- rule's, so nothing is reported twice.

local api = require("@api")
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
	local violations = {}
	local resolver = resolve.create(root)

	local function report(node: syntax.CstExprIndexName, canonical: string, target: string)
		table.insert(
			violations,
			violation(
				name,
				sourcepath,
				node.indexLocation,
				`'{node.index.text}' works but is a nonstandard lowercase name. Use '{canonical}'.`,
				"info",
				target,
				{ location = node.index.location, fix = canonical }
			)
		)
	end

	local v = visitor.create()
	v.visitExprIndexName = function(node: syntax.CstExprIndexName)
		local key = node.index.text

		-- Vector3.fromAxis. A global that is not shadowed by a local has the engine's datatype.
		if node.expression.tag == "global" and node.accessor.text == "." then
			local datatype = (node.expression :: syntax.CstExprGlobal).name.text
			local canonical = api.legacyStaticAlias(datatype, key)
			if canonical then
				report(node, canonical, api.datatypeUrl(datatype))
			end
			return true
		end

		local receiver = resolver.classOf(node.expression)
		if not receiver then
			return true
		end
		local member, owner, canonical = api.findMember(receiver.className, key)
		if not member or not owner or not canonical then
			return true
		end
		-- deprecated_api would give this token a different fix, and two fixes on one token conflict.
		if member.deprecated and member.preferred and member.preferred ~= canonical then
			return true
		end
		report(node, canonical, api.classUrl(owner, canonical))
		return true
	end
	visitor.visit(root, v)

	return violations
end

return table.freeze({ name = name, lint = lint })
