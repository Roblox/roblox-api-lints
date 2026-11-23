--!strict
-- `Instance:WaitForChild(name)` with no timeout waits forever when the child never appears. The engine only prints
-- "Infinite yield possible on 'X:WaitForChild("name")'" after five seconds and keeps the thread suspended, so a
-- misspelled name, a child that was removed or one a server never replicates hangs the script silently.
--
--   local gui = player:WaitForChild("PlayerGui")           info: waits forever if PlayerGui never arrives
--   local gui = player:WaitForChild("PlayerGui", 10)       fine: gives up after 10 seconds and returns nil
--
-- A call is reported when it has exactly one argument. Any second argument counts as a timeout, even a variable or
-- `nil`. There is no fix: how long to wait, and what to do on a nil result, is the author's call.
-- `script:WaitForChild("Module")` is left alone: a script's own children ship with it.
--
-- The receiver does not have to be resolved. Most are not (an untyped parameter, `local x = helper()`), and no other
-- object has a method of this name in practice. `ruleconfigs = { wait_for_child_no_timeout = { options = {
-- resolvedOnly = true } } }` reports only receivers known to be an Instance.
--
-- This is a robustness hint, not a bug: waiting forever is correct for a child that is guaranteed to arrive (a
-- sibling module, a child the same script creates), so it is `info`. Raise it with
-- `ruleconfigs = { wait_for_child_no_timeout = { severity = "warning" } }`, or silence it with `{ off = true }`.

local api = require("@api")
local ignore = require("@util/ignore")
local lintTypes = require("@std/commands/lint/types")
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
	if ignore.skipped(sourcepath, context.options) then
		return {}
	end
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

		local count = 0
		for _ in call.arguments do
			count += 1
		end
		if count ~= 1 then
			return true
		end

		-- A script's own children ship with it, so `script:WaitForChild("Module")` always returns.
		if func.expression.tag == "global" and (func.expression :: syntax.CstExprGlobal).name.text == "script" then
			return true
		end

		-- A receiver the resolver cannot follow (an untyped parameter, the result of a project function, a reassigned
		-- local) is reported too: nothing but an Instance has a method of this name in practice. `resolvedOnly` skips it.
		local owner = "Instance"
		local receiver = resolver.classOf(func.expression)
		if receiver then
			local member, declaredOn = api.findMember(receiver.className, "WaitForChild")
			if not member or not declaredOn or member.kind ~= "Function" then
				return true
			end
			owner = declaredOn
		elseif context.options.resolvedOnly == true then
			return true
		end

		local child = resolver.stringArg(call, 1)
		local shown = if child then `WaitForChild("{child}")` else "WaitForChild(...)"
		table.insert(
			violations,
			violation(
				name,
				sourcepath,
				func.indexLocation,
				`{shown} has no timeout, so it waits forever if the child never appears (the engine only warns "Infinite yield possible" after 5 seconds). Pass a timeout, such as :WaitForChild("{child or "..."}", 5), and handle a nil result.`,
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
