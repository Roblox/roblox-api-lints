-- Static access on engine datatypes and libraries must exist:
-- `Vector3.new`, `CFrame.identity`, `task.wait`, `math.pi`.
--
-- Data comes from the hand-written reference docs, so a miss can also mean the
-- docs are incomplete; `options.allow` takes `"lib.member"` names to accept.
-- A close name is only a hint in the message ("Did you mean"); the autofix is only for a case-only
-- difference, since an unknown name may be real but missing from the API snapshot.

local api = require("@api")
local ignore = require("@util/ignore")
local lintTypes = require("@std/commands/lint/types")
local path = require("@std/path")
local suggest = require("@util/suggest")
local syntax = require("@std/syntax")
local violation = require("@util/violation")
local visitor = require("@std/syntax/visitor")

local name = "unknown_datatype_member"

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
	local allow: { [string]: true } = {}
	for _, entry in (context.options.allow :: { string }?) or {} do
		allow[entry] = true
	end

	local v = visitor.create()
	v.visitExprIndexName = function(node: syntax.CstExprIndexName)
		if node.expression.tag ~= "global" or node.accessor.text ~= "." then
			return true
		end
		local owner = (node.expression :: syntax.CstExprGlobal).name.text
		-- `Enum` is documented as a datatype but is checked by unknown_enum.
		if owner == "Enum" then
			return true
		end
		local key = node.index.text
		if allow[`{owner}.{key}`] then
			return true
		end

		local known: { [string]: true }?, target
		local datatype = api.datatype(owner)
		if datatype then
			known, target = datatype.static, api.datatypeUrl(owner)
		else
			known, target = api.library(owner), api.libraryUrl(owner)
		end
		if not known or known[key] then
			return true
		end

		local suggestion, certain = suggest(key, api.keys(known))
		table.insert(
			violations,
			violation(
				name,
				sourcepath,
				node.indexLocation,
				`'{key}' is not a member of {owner}.{if suggestion then ` Did you mean '{suggestion}'?` else ""}`,
				"error",
				target,
				if suggestion and certain then { location = node.index.location, fix = suggestion } else nil
			)
		)
		return true
	end
	visitor.visit(root, v)

	return violations
end

return table.freeze({ name = name, lint = lint })
