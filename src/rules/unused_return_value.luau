-- A statement that calls a function which only builds and returns a value, and throws the value away:
--
--   Vector3.new(1, 2, 3)           warning: the new vector is never used
--   CFrame.lookAt(a, b)            warning
--   Instance.new("Part")           warning: nothing keeps the instance
--   Instance.new("Part", parent)   fine: the parent argument is what makes the call do something
--   local part = Instance.new("Part")   fine
--   local _ = Vector3.new()        fine: a deliberate discard
--   return Vector3.new()           fine
--
-- Which functions count comes from the API data, not a list of names. A constructor counts, and so does a
-- function whose documented return is a value (`Color3.toHSV`); a function documented as returning `()` does not
-- (`SharedTable.clear`). The datatype has to be the engine's global: a local named `Vector3` is a different value.
-- A name the data does not list is left to unknown_datatype_member.
--
-- Left alone on purpose: `game:GetService("X")`, which is not a datatype static (a bare call is sometimes how a
-- script makes sure a service has loaded). `Instance.new` is reported only when its one argument is the class name;
-- a second argument, a trailing `...` or a trailing call may supply the parent, and that parent is the effect.
-- `SharedTable.increment` adds to the table and also returns the old number. Dropping that number is normal, and
-- the docs have no field that says the update is the effect, so the call is left alone.
--
-- It is a `warning`: the call has no effect on its own, which nearly always means a missing assignment or `return`,
-- but an argument of the call can itself be a call that runs.

local api = require("@api")
local datatypeCall = require("@util/datatype_call")
local lintTypes = require("@std/commands/lint/types")
local path = require("@std/path")
local syntax = require("@std/syntax")
local violation = require("@util/violation")
local visitor = require("@std/syntax/visitor")

local name = "unused_return_value"

local function returnsValue(datatype: string, method: string): boolean
	local found = api.datatype(datatype)
	return found ~= nil and found.returns ~= nil and found.returns[method] == true
end

local function lint(
	root: syntax.CstStatBlock,
	sourcepath: path.Path?,
	context: lintTypes.RuleContext
): { lintTypes.LintViolation }
	api.use(context)
	local violations = {}

	local v = visitor.create()
	v.visitStatExpr = function(statement: syntax.CstStatExpr)
		local call = statement.expression
		if call.tag ~= "call" then
			return true
		end
		local datatype, method, args = datatypeCall.staticName(call :: syntax.CstExprCall)
		if not datatype or not method or not args or not returnsValue(datatype, method) then
			return true
		end
		-- The update is the effect. The returned number is the old value, and dropping it is normal.
		if datatype == "SharedTable" and method == "increment" then
			return true
		end
		if datatype == "Instance" and method == "new" then
			-- The second argument is the parent, and a trailing call or `...` may supply it.
			local last = args[#args]
			if #args ~= 1 or (last :: syntax.CstExpr).tag == "call" or (last :: syntax.CstExpr).tag == "vararg" then
				return true
			end
		end
		table.insert(
			violations,
			violation(
				name,
				sourcepath,
				call.location,
				`The value {datatype}.{method} returns is never used. Assign it to a variable, return it, or remove the call.`,
				"warning",
				api.datatypeUrl(datatype)
			)
		)
		return true
	end
	visitor.visit(root, v)

	return violations
end

return table.freeze({ name = name, lint = lint })
