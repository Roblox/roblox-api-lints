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
-- The DataModel is `game`, in parentheses or cast (`(game :: any).CoreGui`), or a local that holds it and is never
-- reassigned (`local DataModel = game`, fixed to `DataModel:GetService(...)`). The name may be written as an index with a
-- string (`game["Players"]`). A cast to `any` stays on the fixed call, so strict code that reads children the API does
-- not list still type-checks; any other cast is reported with no fix. Only a name that is a service class in the API
-- data is checked, so `game.Foo` and a child that happens to share a service's name in a place with no such service
-- are not reported. Left alone:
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
local lintTypes = require("@std/commands/lint/types")
local literal = require("@util/literal")
local parallel = require("@util/parallel")
local path = require("@std/path")
local resolve = require("@util/resolve")
local syntax = require("@std/syntax")
local violation = require("@util/violation")
local visit = require("@util/visit")
local visitor = require("@std/syntax/visitor")
local writes = require("@util/writes")

local name = "service_via_dot"

local function lint(
	root: syntax.CstStatBlock,
	sourcepath: path.Path?,
	context: lintTypes.RuleContext
): { lintTypes.LintViolation }
	api.use(context)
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
		local scan = visit.skipFunctions(visitor.create())
		scan.visitExprIndexName = function(node: syntax.CstExprIndexName)
			parallelReads[node] = true
			return true
		end
		scan.visitExprIndexExpr = function(node: syntax.CstExprIndexExpr)
			parallelReads[node] = true
			return true
		end
		visitor.visit(statement :: any, scan)
	end

	local resolver = resolve.create(root)
	-- True for `game` itself (in parentheses or not) and a never-reassigned local that holds it (`local DataModel = game`).
	local function isDataModel(expr: syntax.CstExpr): boolean
		local inner = literal.unwrap(expr)
		if inner.tag == "global" then
			return (inner :: syntax.CstExprGlobal).name.text == "game"
		elseif inner.tag == "local" then
			local held = resolver.initializerOf(inner)
			return held ~= nil and isDataModel(held)
		end
		return false
	end

	-- The text to call `GetService` on when `base` is the DataModel: `game`, or the name of the local that holds it.
	local function dataModelName(base: syntax.CstExpr): string?
		if not isDataModel(base) then
			return nil
		end
		local inner = literal.unwrap(base)
		if inner.tag == "local" then
			local binding = (inner :: syntax.CstExprLocal)["local"]
			return if binding.name then binding.name.text else nil
		end
		return "game"
	end

	-- How the fix keeps the type `base` was cast to: `(game :: any).CoreGui.RobloxGui` must stay `any`, or a strict
	-- script stops type-checking, so the fix casts the call instead. Returns false for a cast to any other type, whose
	-- meaning on the service the rule cannot know, so it offers no fix there.
	local function keepCast(base: syntax.CstExpr, call: string): string | false
		local toAny = false
		local cursor = base
		while cursor.tag == "group" or cursor.tag == "cast" do
			if cursor.tag == "cast" then
				local annotation = (cursor :: syntax.CstExprTypeAssertion).annotation
				if
					annotation.tag ~= "reference"
					or (annotation :: syntax.CstTypeReference).prefix
					or (annotation :: syntax.CstTypeReference).name.text ~= "any"
				then
					return false
				end
				toAny = true
				cursor = (cursor :: syntax.CstExprTypeAssertion).operand
			else
				cursor = (cursor :: syntax.CstExprGroup).expression
			end
		end
		return if toAny then `({call} :: any)` else call
	end

	-- Includes every `.` link of a function statement's name (`function game.A.B.c()`), which is part of the name, not a read.
	local written = writes.targets(root, true)

	-- Reports `node`, a read of `service` off `base`, when `base` is the DataModel and `service` a service class.
	-- `shown` is how the read is written in the message: `.Players` or `["Players"]`.
	local function check(node: syntax.CstExpr, base: syntax.CstExpr, service: string, shown: string)
		if written[node] or parallelReads[node] then
			return
		end
		local receiver = dataModelName(base)
		if not receiver then
			return
		end
		local cls = api.class(service)
		if not cls or cls.service ~= true or allowed[service] then
			return
		end
		-- `game.Workspace` and `game.RunService` are properties of DataModel, so there is no child lookup to go wrong.
		local member = api.findMember("DataModel", service)
		if member and member.kind == "Property" then
			return
		end

		local call = `{receiver}:GetService("{service}")`
		local fix = keepCast(base, call)
		table.insert(
			violations,
			violation(
				name,
				sourcepath,
				node.location,
				`{receiver}{shown} looks up a child of the DataModel by name, so it errors if the service has not been created yet and does not find it if it was renamed. Use {call}.`,
				"info",
				api.classUrl(service),
				if fix then { location = node.location, fix = fix } else nil
			)
		)
	end

	local v = visitor.create()
	v.visitExprIndexName = function(indexed: syntax.CstExprIndexName)
		if indexed.accessor.text == "." then
			check(indexed, indexed.expression, indexed.index.text, `.{indexed.index.text}`)
		end
		return true
	end
	v.visitExprIndexExpr = function(indexed: syntax.CstExprIndexExpr)
		local key = literal.unwrap(indexed.index)
		if key.tag == "string" then
			local service = (key :: syntax.CstExprConstantString).value.text
			check(indexed, indexed.expression, service, `["{service}"]`)
		end
		return true
	end
	visitor.visit(root, v)

	return violations
end

return table.freeze({ name = name, lint = lint })
