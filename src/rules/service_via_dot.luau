--!strict
-- A service read as a child of `game` (`game.Players`) instead of through `game:GetService("Players")`.
--
--   local players = game.Players                           info: fixed to game:GetService("Players")
--   local players = game:GetService("Players")             fine
--
-- `game.Players` looks up a child of the DataModel by name. That works for the services that exist at startup, but
-- for a service that has not been created yet it errors ("TweenService is not a valid member of DataModel"), and a
-- service whose name was changed is not found under its class name. `GetService` creates the service on demand and
-- finds it by class.
--
-- Only a bare `game` is checked, and only a name that is a service class in the API data, so `game.Foo` and a child
-- that happens to share a service's name in a place with no such service are not reported. Left alone:
--
--   * `game.Workspace` and `game.RunService`, which are real read-only properties of DataModel, not child lookups.
--   * A write (`game.Players = x`) and a name in a function statement (`function game.Players.Remote.OnServerInvoke()`),
--     where the fix would not be valid code.
--   * Code in a parallel phase, where `GetService` is not safe to call (`unsafe_in_parallel` reports it) and reading
--     the child is. Get the service before `task.desynchronize()` instead.
--
-- `options.allow` is a list of services to leave alone too (`allow = { "CoreGui" }`).
--
-- This is a robustness hint, so it is `info`, and the fix is the call that does what the author meant. Raise it with
-- `ruleconfigs = { service_via_dot = { severity = "warning" } }`, or silence it with `{ off = true }`.

local api = require("@api")
local ignore = require("@util/ignore")
local lintTypes = require("@std/commands/lint/types")
local parallel = require("@util/parallel")
local path = require("@std/path")
local syntax = require("@std/syntax")
local violation = require("@util/violation")
local visitor = require("@std/syntax/visitor")

local name = "service_via_dot"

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

	local allowed: { [string]: true } = {}
	local option = context.options.allow
	if type(option) == "table" then
		for _, service in option :: { unknown } do
			if type(service) == "string" then
				allowed[service] = true
			end
		end
	end

	-- Reads in a parallel phase. A nested function runs later, in an unknown phase, so it is not part of it.
	local parallelReads: { [syntax.CstExpr]: true } = {}
	for _, statement in parallel.statements(root) do
		local scan = visitor.create()
		scan.visitExprFunction = function()
			return false
		end
		scan.visitStatFunction = function()
			return false
		end
		scan.visitStatLocalFunction = function()
			return false
		end
		scan.visitExprIndexName = function(node: syntax.CstExprIndexName)
			parallelReads[node] = true
			return true
		end
		visitor.visit(statement :: any, scan)
	end

	-- A statement is visited before the expressions inside it, so these are known by the time the target is reached.
	local written: { [syntax.CstExpr]: true } = {}

	local v = visitor.create()
	v.visitStatAssign = function(node: syntax.CstStatAssign)
		for _, var in node.variables do
			written[var] = true
		end
		return true
	end
	v.visitStatCompoundAssign = function(node: syntax.CstStatCompoundAssign)
		written[node.variable] = true
		return true
	end
	v.visitStatFunction = function(node: syntax.CstStatFunction)
		-- `function game.A.B.c()`: every `.` link of the name is part of the name, not a read.
		local cursor: syntax.CstExpr = node.name
		while true do
			written[cursor] = true
			if cursor.tag ~= "indexname" then
				break
			end
			cursor = (cursor :: syntax.CstExprIndexName).expression
		end
		return true
	end
	v.visitExprIndexName = function(indexed: syntax.CstExprIndexName)
		if indexed.accessor.text ~= "." or written[indexed] or parallelReads[indexed] then
			return true
		end
		local base = indexed.expression
		if base.tag ~= "global" or (base :: syntax.CstExprGlobal).name.text ~= "game" then
			return true
		end

		local service = indexed.index.text
		local cls = api.class(service)
		if not cls or cls.service ~= true or allowed[service] then
			return true
		end
		-- `game.Workspace` and `game.RunService` are properties of DataModel, so there is no child lookup to go wrong.
		local member = api.findMember("DataModel", service)
		if member and member.kind == "Property" then
			return true
		end

		table.insert(
			violations,
			violation(
				name,
				sourcepath,
				indexed.location,
				`game.{service} looks up a child of the DataModel by name, so it errors if the service has not been created yet and does not find it if it was renamed. Use game:GetService("{service}").`,
				"info",
				api.classUrl(service),
				{ location = indexed.location, fix = `game:GetService("{service}")` }
			)
		)
		return true
	end
	visitor.visit(root, v)

	return violations
end

return table.freeze({ name = name, lint = lint })
