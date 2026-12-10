-- Checks for `Instance:WaitForChild` called with no timeout.
-- Docs: docs/rules/wait_for_child_no_timeout.md

local api = require("@api")
local calls = require("@util/calls")
local lintTypes = require("@std/commands/lint/types")
local literal = require("@util/literal")
local path = require("@std/path")
local resolve = require("@util/resolve")
local syntax = require("@std/syntax")
local violation = require("@util/violation")
local visitor = require("@std/syntax/visitor")

local name = "wait_for_child_no_timeout"

local function lint(
	root: syntax.CstStatBlock,
	sourcepath: path.Path?,
	context: lintTypes.RuleContext
): { lintTypes.LintViolation }
	api.use(context)
	local violations = {}
	local resolver = resolve.create(root)

	local v = visitor.create()
	v.visitExprCall = function(call: syntax.CstExprCall)
		if call.func.tag ~= "indexname" then
			return true
		end
		local func = call.func :: syntax.CstExprIndexName
		-- The engine accepts `waitForChild`, so the lowercase spelling is the same call.
		if func.accessor.text ~= ":" or api.canonicalName(func.index.text) ~= "WaitForChild" then
			return true
		end

		local args = calls.args(call)
		if #args ~= 1 then
			return true
		end
		-- `inst:WaitForChild(...)` and `inst:WaitForChild(table.unpack(args))` can pass a timeout, so the argument
		-- count is not known.
		if calls.mayExpand(args) then
			return true
		end

		-- A script's own children ship with it, so `script:WaitForChild("Module")` always returns.
		local target = literal.unwrap(func.expression)
		if target.tag == "global" and (target :: syntax.CstExprGlobal).name.text == "script" then
			return true
		end

		-- A receiver the resolver cannot follow (an untyped parameter, the result of a project function, a reassigned
		-- local) is reported too: nothing but an Instance has a method of this name in practice. `resolvedOnly` skips
		-- it. So is one annotated above Instance (`x: Object`), which the lookup cannot walk down from.
		local owner = "Instance"
		local resolved = false
		local receiver = resolver.classOf(func.expression)
		if receiver then
			local member, declaredOn = api.findMember(receiver.className, "WaitForChild")
			if member and declaredOn and member.kind == "Function" then
				owner, resolved = declaredOn, true
			elseif not api.isA("Instance", receiver.className) then
				-- A class that is not an Instance or one of its ancestors does not have this method.
				return true
			end
		end
		if not resolved and context.options.resolvedOnly == true then
			return true
		end

		local child = resolver.stringArg(call, 1)
		local shown = if child then `WaitForChild("{child}")` else "WaitForChild(...)"
		local example = if child then `:WaitForChild("{child}", 5)` else ":WaitForChild(name, 5)"
		table.insert(
			violations,
			violation(
				name,
				sourcepath,
				func.indexLocation,
				`{shown} has no timeout, so it waits forever if the child never appears (the engine only warns "Infinite yield possible" after 5 seconds). Pass a timeout, such as {example}, and handle a nil result.`,
				"info",
				api.classUrl(owner, "WaitForChild")
			)
		)
		return true
	end
	visitor.visit(root, v)

	return violations
end

return table.freeze({ name = name, lint = lint })
