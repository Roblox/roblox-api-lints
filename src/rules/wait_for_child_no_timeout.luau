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
-- sibling module, a child the same script creates), so it is `info`, and it is off until asked for: most code that
-- waits does so on purpose, so the hint is noise unless a project wants to audit its waits. Turn it on with the
-- `enabled` option every rule has (see @util/ignore): `ruleconfigs = { wait_for_child_no_timeout = { options = {
-- enabled = true } } }`, and raise it with `severity = "warning"`.

local api = require("@api")
local ignore = require("@util/ignore")
local lintTypes = require("@std/commands/lint/types")
local literal = require("@util/literal")
local path = require("@std/path")
local resolve = require("@util/resolve")
local syntax = require("@std/syntax")
local violation = require("@util/violation")
local visitor = require("@std/syntax/visitor")

local name = "wait_for_child_no_timeout"

-- An argument that can stand for several values: `...`, or `unpack(args)` / `table.unpack(args)`.
local function expandsToManyValues(arg: syntax.CstExpr): boolean
	local inner = literal.unwrap(arg)
	if inner.tag == "vararg" then
		return true
	elseif inner.tag == "call" then
		local func = (inner :: syntax.CstExprCall).func
		if func.tag == "global" then
			return (func :: syntax.CstExprGlobal).name.text == "unpack"
		elseif func.tag == "indexname" then
			local indexed = func :: syntax.CstExprIndexName
			return indexed.index.text == "unpack"
				and indexed.expression.tag == "global"
				and (indexed.expression :: syntax.CstExprGlobal).name.text == "table"
		end
	end
	return false
end

local function lint(
	root: syntax.CstStatBlock,
	sourcepath: path.Path?,
	context: lintTypes.RuleContext
): { lintTypes.LintViolation }
	api.use(context)
	if ignore.skipped(sourcepath, context.options, false) then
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
		local last: syntax.CstExpr? = nil
		for _, arg in call.arguments do
			count += 1
			last = arg
		end
		if count ~= 1 or not last then
			return true
		end
		-- `inst:WaitForChild(...)` and `inst:WaitForChild(table.unpack(args))` can pass a timeout, so the argument
		-- count is not known.
		if expandsToManyValues(last) then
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
