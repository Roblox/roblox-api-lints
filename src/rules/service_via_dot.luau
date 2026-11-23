--!strict
-- A service read as a child of `game` (`game.Players`) instead of through `game:GetService("Players")`.
--
--   local players = game.Players                           info: fixed to game:GetService("Players")
--   local players = game:GetService("Players")             fine
--
-- `game.Players` looks up a child of the DataModel by name. That works for the services that exist at startup, but a
-- service that has not been created yet is nil (`game.TweenService` before anything asked for it), and a service whose
-- name was changed is not found under its class name. `GetService` creates the service on demand and finds it by class.
--
-- Only a bare `game` is checked, and only a name that is a service class in the API data, so `game.Foo` and a child
-- that happens to share a service's name in a place with no such service are not reported. Writing to it
-- (`game.Players = x`, `function game.Players() end`) is not reported either, since the fix would not be valid there.
--
-- `game.Workspace` is not reported by default: Workspace always exists, so neither hazard applies, and the `workspace`
-- global is the usual spelling anyway. `options.allow` is the list of services to leave alone and replaces that
-- default: `allow = {}` reports Workspace too, and `allow = { "Workspace", "Players" }` leaves both.
--
-- This is a robustness hint, so it is `info`, and the fix is the call that does what the author meant. Raise it with
-- `ruleconfigs = { service_via_dot = { severity = "warning" } }`, or silence it with `{ off = true }`.

local api = require("@api")
local ignore = require("@util/ignore")
local lintTypes = require("@std/commands/lint/types")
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

	-- Services that are left alone. Workspace is the default: it always exists and has the `workspace` global, so
	-- `game.Workspace` has neither hazard below, and it is most of the `game.X` reads in real code.
	local allowed: { [string]: true } = { Workspace = true }
	local option = context.options.allow
	if type(option) == "table" then
		allowed = {}
		for _, service in option :: { unknown } do
			if type(service) == "string" then
				allowed[service] = true
			end
		end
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
		written[node.name] = true
		return true
	end
	v.visitExprIndexName = function(indexed: syntax.CstExprIndexName)
		if indexed.accessor.text ~= "." or written[indexed] then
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

		table.insert(
			violations,
			violation(
				name,
				sourcepath,
				indexed.location,
				`game.{service} looks up a child of the DataModel by name, so it is nil if the service has not been created yet and is not found if it was renamed. Use game:GetService("{service}").`,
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
