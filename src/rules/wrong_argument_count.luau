--!strict
-- Calls of an engine method with a number of arguments its signature does not allow, from the parameter
-- lists in the Full API dump (a docs-only config has no argument data and reports nothing).
--
--   inst:FindFirstChild()            error: "Argument 1 missing or nil" at runtime
--   inst:FindFirstChild("a", true, 1)   warning with options.reportExtra: the engine ignores the extra argument
--   inst:SetAttribute("a")           fine: a Variant value may be omitted
--
-- Extra arguments are off by default: the engine ignores them, and the dump can lag behind it (a plugin
-- passes a default to `GetFastFlag` that the dump does not list).
--
-- Only `:` calls on a receiver that resolves to an engine class are checked, and a call whose last
-- argument is a call or `...` is skipped, because it may supply any number of values.

local api = require("@api")
local lintTypes = require("@std/commands/lint/types")
local path = require("@std/path")
local resolve = require("@util/resolve")
local syntax = require("@std/syntax")
local violation = require("@util/violation")
local visitor = require("@std/syntax/visitor")

local name = "wrong_argument_count"

local function plural(count: number): string
	return if count == 1 then "1 argument" else `{count} arguments`
end

local function lint(
	root: syntax.CstStatBlock,
	sourcepath: path.Path?,
	context: lintTypes.RuleContext
): { lintTypes.LintViolation }
	api.use(context)
	local violations = {}
	local resolver = resolve.create(root)
	local reportExtra = context.options.reportExtra == true

	local v = visitor.create()
	v.visitExprCall = function(call: syntax.CstExprCall)
		if call.func.tag ~= "indexname" then
			return true
		end
		local func = call.func :: syntax.CstExprIndexName
		if func.accessor.text ~= ":" then
			return true
		end
		local receiver = resolver.classOf(func.expression)
		if not receiver then
			return true
		end
		local member, owner, canonical = api.findMember(receiver.className, func.index.text)
		if not member or not owner or member.kind ~= "Function" or not member.minArgs then
			return true
		end

		local count = 0
		local last: syntax.CstExpr? = nil
		for _, arg in call.arguments do
			count += 1
			last = arg
		end
		if last and (last.tag == "call" or last.tag == "vararg") then
			return true
		end

		local shown = canonical or func.index.text
		local problem: string? = nil
		local severity: lintTypes.severity = "error"
		if count < member.minArgs then
			problem = `{owner}:{shown} needs at least {plural(member.minArgs)}, but is called with {count}.`
		elseif reportExtra and member.maxArgs and count > member.maxArgs then
			problem = `{owner}:{shown} takes {plural(member.maxArgs)}, but is called with {count}; the extra are ignored.`
			severity = "warning"
		end
		if problem then
			table.insert(
				violations,
				violation(name, sourcepath, func.indexLocation, problem, severity, api.classUrl(owner, shown))
			)
		end
		return true
	end
	visitor.visit(root, v)

	return violations
end

return table.freeze({ name = name, lint = lint })
