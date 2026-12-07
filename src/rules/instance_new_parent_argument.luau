-- `Instance.new("Part", parent)` parents the instance before the property writes that follow the call,
-- so each of those writes replicates on its own. The docs say to create the instance, set its properties,
-- and assign `Parent` last. The call works, so this is `info`.
--
-- One argument has no parent. A trailing `...` or `unpack` may supply one, so that call is left alone.
-- There is no fix: moving the parent out of the call changes when the instance enters the game.

local api = require("@api")
local calls = require("@util/calls")
local datatypeCall = require("@util/datatype_call")
local lintTypes = require("@std/commands/lint/types")
local path = require("@std/path")
local syntax = require("@std/syntax")
local violation = require("@util/violation")
local visitor = require("@std/syntax/visitor")

local name = "instance_new_parent_argument"

local function lint(
	root: syntax.CstStatBlock,
	sourcepath: path.Path?,
	context: lintTypes.RuleContext
): { lintTypes.LintViolation }
	api.use(context)
	local instance = api.datatype("Instance")
	if not instance or not instance.static.new then
		return {}
	end
	local violations = {}

	local v = visitor.create()
	v.visitExprCall = function(call: syntax.CstExprCall)
		local args = datatypeCall.staticCall(call, "Instance", "new")
		if not args or #args < 2 or calls.mayExpand(args) then
			return true
		end
		table.insert(
			violations,
			violation(
				name,
				sourcepath,
				call.location,
				"Instance.new's parent argument puts the instance in the game before its properties are set. Create it, set the properties, and assign Parent last.",
				"info",
				api.datatypeUrl("Instance")
			)
		)
		return true
	end
	visitor.visit(root, v)

	return violations
end

return table.freeze({ name = name, lint = lint })
