-- Checks for `GlobalDataStore:SetAsync` calls in favor of `UpdateAsync`.

local api = require("@api")
local lintTypes = require("@std/commands/lint/types")
local path = require("@std/path")
local resolve = require("@util/resolve")
local syntax = require("@std/syntax")
local violation = require("@util/violation")
local visitor = require("@std/syntax/visitor")

local name = "prefer_update_async"

local function lint(
	root: syntax.CstStatBlock,
	sourcepath: path.Path?,
	context: lintTypes.RuleContext
): { lintTypes.LintViolation }
	api.use(context)
	local violations = {}
	local resolver = resolve.create(root)
	local targetUrl = api.classUrl("GlobalDataStore", "UpdateAsync")

	local v = visitor.create()
	v.visitExprCall = function(call: syntax.CstExprCall)
		if call.func.tag ~= "indexname" then
			return true
		end
		local func = call.func :: syntax.CstExprIndexName
		if func.accessor.text ~= ":" or api.canonicalName(func.index.text) ~= "SetAsync" then
			return true
		end
		local receiver = resolver.classOf(func.expression)
		if not receiver or not api.isA(receiver.className, "GlobalDataStore") then
			return true
		end
		table.insert(
			violations,
			violation(
				name,
				sourcepath,
				func.indexLocation,
				`Use \`UpdateAsync\` instead of \`{receiver.className}:SetAsync\` so concurrent servers do not overwrite each other's writes.`,
				"info",
				targetUrl
			)
		)
		return true
	end
	visitor.visit(root, v)

	return violations
end

return table.freeze({ name = name, lint = lint })
