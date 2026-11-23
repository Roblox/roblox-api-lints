--!strict
-- Members a parallel phase may not use. After `task.desynchronize()`, and in a `ConnectParallel` or
-- `BindToMessageParallel` callback, the engine throws "... is not safe to access in parallel" for a member
-- its ThreadSafety does not allow (verified in Studio against the Full API dump's tags):
--
--   Unsafe method        throws when called            (part:ApplyImpulse(v), part:GetTouchingParts())
--   Unsafe property      throws when read or written   (frame.AbsolutePosition)
--   ReadSafe property    throws when written           (part.Anchored = true)
--   Safe                 always allowed                (part:GetChildren(), part:FindFirstChild("x"))
--
-- The parallel phase is found by reading the code, not by running it: the callback body of a Parallel
-- connection, and the statements after `task.desynchronize()` up to a `task.synchronize()` in the same
-- block. A nested function is not scanned, because it runs later in an unknown phase. A statement that
-- itself contains a synchronize or desynchronize call is skipped, because the phase changes inside it.
-- Needs a Full API dump: a docs-only config has no ThreadSafety data and reports nothing.

local api = require("@api")
local ignore = require("@util/ignore")
local lintTypes = require("@std/commands/lint/types")
local parallel = require("@util/parallel")
local path = require("@std/path")
local resolve = require("@util/resolve")
local syntax = require("@std/syntax")
local violation = require("@util/violation")
local visitor = require("@std/syntax/visitor")

local name = "unsafe_in_parallel"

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
	local assignTargets: { [syntax.CstExpr]: true } = {}
	local reported: { [syntax.CstExpr]: true } = {}

	local collector = visitor.create()
	collector.visitStatAssign = function(node: syntax.CstStatAssign)
		for _, var in node.variables do
			assignTargets[var] = true
		end
		return true
	end
	collector.visitStatCompoundAssign = function(node: syntax.CstStatCompoundAssign)
		assignTargets[node.variable] = true
		return true
	end
	visitor.visit(root, collector)

	local function report(location: syntax.Span, node: syntax.CstExpr, message: string, owner: string, member: string)
		if reported[node] then
			return
		end
		reported[node] = true
		table.insert(violations, violation(name, sourcepath, location, message, "error", api.classUrl(owner, member)))
	end

	-- Checks what a statement does in a parallel phase. Nested functions are skipped: they run later.
	local function scan(statement: syntax.CstStat)
		local v = visitor.create()
		v.visitExprFunction = function()
			return false
		end
		v.visitStatFunction = function()
			return false
		end
		v.visitStatLocalFunction = function()
			return false
		end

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
			if member and owner and member.kind == "Function" and member.threadSafety == "Unsafe" then
				local shown = canonical or func.index.text
				report(
					func.indexLocation,
					func,
					`{owner}:{shown} is not safe to call in parallel code; it throws unless the script has synchronized.`,
					owner,
					shown
				)
			end
			return true
		end

		v.visitExprIndexName = function(node: syntax.CstExprIndexName)
			if node.accessor.text ~= "." then
				return true
			end
			local receiver = resolver.classOf(node.expression)
			if not receiver then
				return true
			end
			local member, owner, canonical = api.findMember(receiver.className, node.index.text)
			if not member or not owner or member.kind ~= "Property" or not member.threadSafety then
				return true
			end
			local shown = canonical or node.index.text
			if assignTargets[node] and member.threadSafety ~= "Safe" then
				report(
					node.indexLocation,
					node,
					`{owner}.{shown} cannot be written in parallel code; it is {if member.threadSafety == "ReadSafe" then "read-only" else "unavailable"} there.`,
					owner,
					shown
				)
			elseif member.threadSafety == "Unsafe" then
				report(
					node.indexLocation,
					node,
					`{owner}.{shown} cannot be read in parallel code.`,
					owner,
					shown
				)
			end
			return true
		end
		visitor.visit(statement :: any, v)
	end

	for _, statement in parallel.statements(root) do
		scan(statement)
	end

	return violations
end

return table.freeze({ name = name, lint = lint })
