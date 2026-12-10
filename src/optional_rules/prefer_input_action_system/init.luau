-- Checks for uses of `ContextActionService` in favor of the Input Action System.

local api = require("@api")
local lintTypes = require("@std/commands/lint/types")
local literal = require("@util/literal")
local path = require("@std/path")
local resolve = require("@util/resolve")
local syntax = require("@std/syntax")
local violation = require("@util/violation")
local visitor = require("@std/syntax/visitor")

local name = "prefer_input_action_system"

local SERVICE = "ContextActionService"

local MESSAGE =
	"Use the Input Action System (`InputContext`, `InputAction`, and `InputBinding`) instead of `ContextActionService` for declarative, cross-platform input handling."

local function isServiceRetrieval(expr: syntax.CstExpr, resolver: resolve.Resolver): boolean
	local inner = literal.unwrap(expr)
	if inner.tag == "call" then
		local call = inner :: syntax.CstExprCall
		if call.func.tag ~= "indexname" then
			return false
		end
		local func = call.func :: syntax.CstExprIndexName
		if func.accessor.text ~= ":" then
			return false
		end
		local method = api.canonicalName(func.index.text)
		if method ~= "GetService" and method ~= "FindService" then
			return false
		end
		local receiver = resolver.classOf(func.expression)
		return receiver ~= nil
			and api.isA(receiver.className, "ServiceProvider")
			and resolver.stringArg(call, 1) == SERVICE
	elseif inner.tag == "indexname" then
		local idx = inner :: syntax.CstExprIndexName
		if idx.accessor.text ~= "." or idx.index.text ~= SERVICE then
			return false
		end
		local receiver = resolver.classOf(idx.expression)
		return receiver ~= nil and api.isA(receiver.className, "DataModel")
	end
	return false
end

local function lint(
	root: syntax.CstStatBlock,
	sourcepath: path.Path?,
	context: lintTypes.RuleContext
): { lintTypes.LintViolation }
	api.use(context)
	local violations = {}
	local resolver = resolve.create(root)
	local target = api.classUrl("InputAction")

	local v = visitor.create()

	v.visitExprIndexName = function(node: syntax.CstExprIndexName)
		if node.accessor.text == "." and node.index.text == SERVICE then
			local receiver = resolver.classOf(node.expression)
			if receiver and api.isA(receiver.className, "DataModel") then
				table.insert(violations, violation(name, sourcepath, node.indexLocation, MESSAGE, "info", target))
			end
		end
		return true
	end

	v.visitExprCall = function(call: syntax.CstExprCall)
		if call.func.tag ~= "indexname" then
			return true
		end
		local func = call.func :: syntax.CstExprIndexName
		if func.accessor.text ~= ":" then
			return true
		end
		local method = api.canonicalName(func.index.text)
		local receiver = resolver.classOf(func.expression)
		if not receiver then
			return true
		end

		if (method == "GetService" or method == "FindService") and api.isA(receiver.className, "ServiceProvider") then
			if resolver.stringArg(call, 1) == SERVICE then
				table.insert(violations, violation(name, sourcepath, call.location, MESSAGE, "info", target))
			end
			return true
		end

		if receiver.className == SERVICE then
			-- Avoid double-reporting when the receiver itself came from a flagged `GetService` / `game.ContextActionService`.
			if isServiceRetrieval(func.expression, resolver) then
				return true
			end
			local init = resolver.initializerOf(literal.unwrap(func.expression))
			if init and isServiceRetrieval(init, resolver) then
				return true
			end
			local member = api.findMember(SERVICE, func.index.text)
			if member and member.kind == "Function" then
				table.insert(violations, violation(name, sourcepath, func.indexLocation, MESSAGE, "info", target))
			end
		end

		return true
	end

	visitor.visit(root, v)
	return violations
end

return table.freeze({ name = name, lint = lint })
