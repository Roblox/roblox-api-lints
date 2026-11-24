-- The engine accepts a lowercase first letter when a member is read, called or connected (`part.anchored`,
-- `game:getService`, `renderStepped:Connect`) and on a few datatype statics (`Vector3.fromAxis`), but the
-- docs, the dumps and the style guide use the capitalized name. That code works, so it is `info`; raise
-- or silence it per project with `severity` or `off` in the rule's config.
--
-- Assigning to a property is different: `part.anchored = true` and `part.size += v` throw "is not a valid
-- member" (verified against the engine), so those are errors.
--
-- A name inside `require(...)` is left alone: `require(script.capabilities)` names a sibling ModuleScript, not
-- the `Capabilities` member, and the fix would point at a module that does not exist.
--
-- Names the dump lists itself as deprecated aliases (`archivable`) are deprecated_api's, not this
-- rule's, so nothing is reported twice.

local api = require("@api")
local calls = require("@util/calls")
local ignore = require("@util/ignore")
local lintTypes = require("@std/commands/lint/types")
local literal = require("@util/literal")
local path = require("@std/path")
local resolve = require("@util/resolve")
local syntax = require("@std/syntax")
local violation = require("@util/violation")
local visitor = require("@std/syntax/visitor")
local writes = require("@util/writes")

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
	local assignTargets = writes.targets(root)
	-- Every `.name` in the path a `require(...)` is given.
	local requirePaths: { [syntax.CstExprIndexName]: true } = {}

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
	local v = visitor.create()
	v.visitExprCall = function(call: syntax.CstExprCall)
		if call.func.tag == "global" and (call.func :: syntax.CstExprGlobal).name.text == "require" then
			local first = calls.args(call)[1]
			-- Look through `(...)` and `:: ModuleScript`, and through a `["child-module"]` step, which has no name
			-- of its own to mark.
			local node = if first then literal.unwrap(first) else nil
			while node and (node.tag == "indexname" or node.tag == "index") do
				if node.tag == "indexname" then
					requirePaths[node :: syntax.CstExprIndexName] = true
				end
				node = literal.unwrap((node :: any).expression)
			end
		end
		return true
	end
	v.visitExprIndexName = function(node: syntax.CstExprIndexName)
		if requirePaths[node] then
			return true
		end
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
