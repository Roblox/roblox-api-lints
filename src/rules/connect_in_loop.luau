--!strict
-- An engine event connected on every iteration of a loop, with the connection thrown away. Each pass adds one more
-- handler to the same signal and nothing can disconnect them, so the handler runs once per iteration that came
-- before it, and all of them stay alive until the instance is destroyed.
--
--   while true do
--       task.wait(1)
--       workspace.ChildAdded:Connect(onChild)         warning: connected again every second
--   end
--
--   for i = 1, 3 do
--       button.Activated:Connect(onClick)             warning: onClick now runs three times per click
--   end
--
-- Only a case that is certain to repeat is reported:
--
--   * The call is a statement, so the connection is not kept. `local c = ev:Connect(f)` and
--     `table.insert(connections, ev:Connect(f))` are left alone.
--   * The receiver is a known event of a known class (`part.Touched`, `Players.PlayerAdded`) or a
--     `:GetPropertyChangedSignal("P")` / `:GetAttributeChangedSignal("A")` call, and it is the same signal on every
--     iteration: built only from globals, locals the loop does not declare and the file never assigns, `GetService` /
--     `FindFirstChild*` calls and property reads. `for _, part in parts do part.Touched:Connect(f) end` connects a
--     different signal each time, and so does `Instance.new("Part").Touched:Connect(f)`; neither is reported.
--   * The handler does not use a value that changes per iteration. `for _, a in actions do
--     input.InputBegan:Connect(function() use(a) end) end` makes one distinct handler per iteration on purpose.
--   * The connect is not followed by a `break` or `return` in its own block, which would run it only once.
--
-- A function written inside the loop is not searched (it may run later, or never), and a `Connect` in an event
-- handler that fires repeatedly is not a loop here. `Once` is not checked, since it disconnects itself.

local api = require("@api")
local ignore = require("@util/ignore")
local lintTypes = require("@std/commands/lint/types")
local path = require("@std/path")
local resolve = require("@util/resolve")
local syntax = require("@std/syntax")
local violation = require("@util/violation")
local visitor = require("@std/syntax/visitor")

local name = "connect_in_loop"

local CONNECT_METHODS: { [string]: true } = { Connect = true, ConnectParallel = true }

-- Methods that return the same instance or signal when called again with the same arguments.
local STABLE_METHODS: { [string]: true } = {
	GetService = true,
	FindService = true,
	FindFirstChild = true,
	FindFirstChildOfClass = true,
	FindFirstChildWhichIsA = true,
	FindFirstAncestor = true,
	FindFirstAncestorOfClass = true,
	FindFirstAncestorWhichIsA = true,
	WaitForChild = true,
	GetPropertyChangedSignal = true,
	GetAttributeChangedSignal = true,
}

local SIGNAL_METHODS: { [string]: true } = { GetPropertyChangedSignal = true, GetAttributeChangedSignal = true }

local CONSTANT_TAGS: { [string]: true } = { string = true, number = true, boolean = true, ["nil"] = true }

-- Parentheses and `:: T` do not change what a value is.
local function unwrap(expr: syntax.CstExpr): syntax.CstExpr
	local cursor = expr
	while cursor.tag == "group" or cursor.tag == "cast" do
		cursor = if cursor.tag == "group"
			then (cursor :: syntax.CstExprGroup).expression
			else (cursor :: syntax.CstExprTypeAssertion).operand
	end
	return cursor
end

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
	local reported: { [syntax.CstExprCall]: true } = {}

	-- A local assigned anywhere in the file can be swapped by a function the loop calls, so it is never trusted.
	local reassigned: { [syntax.CstLocal]: true } = {}
	local function markReassigned(target: syntax.CstExpr)
		if target.tag == "local" then
			reassigned[(target :: syntax.CstExprLocal)["local"]] = true
		end
	end
	local collector = visitor.create()
	collector.visitStatAssign = function(node: syntax.CstStatAssign)
		for _, var in node.variables do
			markReassigned(var)
		end
		return true
	end
	collector.visitStatCompoundAssign = function(node: syntax.CstStatCompoundAssign)
		markReassigned(node.variable)
		return true
	end
	collector.visitStatFunction = function(node: syntax.CstStatFunction)
		markReassigned(node.name)
		return true
	end
	visitor.visit(root, collector)

	-- The locals a loop makes new on each pass: its own variables and anything declared in its body.
	local function changingLocals(
		body: syntax.CstStatBlock,
		variables: { syntax.CstLocal }
	): { [syntax.CstLocal]: true }
		local changing: { [syntax.CstLocal]: true } = {}
		for _, var in variables do
			changing[var] = true
		end

		local declarations = visitor.create()
		declarations.visitStatLocalDeclaration = function(node: syntax.CstStatLocal)
			for _, var in node.variables do
				changing[var] = true
			end
			return true
		end
		declarations.visitStatConstDeclaration = function(node: syntax.CstStatConst)
			for _, var in node.variables do
				changing[var] = true
			end
			return true
		end
		declarations.visitStatFor = function(node: syntax.CstStatFor)
			changing[node.variable] = true
			return true
		end
		declarations.visitStatForIn = function(node: syntax.CstStatForIn)
			for _, var in node.variables do
				changing[var] = true
			end
			return true
		end
		-- A function's own parameters and locals are not the loop's, so stop at every function.
		declarations.visitStatLocalFunction = function(node: syntax.CstStatLocalFunction)
			changing[node.name] = true
			return false
		end
		declarations.visitStatFunction = function()
			return false
		end
		declarations.visitExprFunction = function()
			return false
		end
		visitor.visit(body :: any, declarations)

		return changing
	end

	-- True when `expr` names the same value on every iteration. Anything not listed is unknown, so it is not trusted.
	local function isStable(expr: syntax.CstExpr, changing: { [syntax.CstLocal]: true }): boolean
		local inner = unwrap(expr)
		local tag = inner.tag
		if CONSTANT_TAGS[tag] or tag == "global" then
			return true
		elseif tag == "local" then
			local binding = (inner :: syntax.CstExprLocal)["local"]
			return not changing[binding] and not reassigned[binding]
		elseif tag == "indexname" then
			return isStable((inner :: syntax.CstExprIndexName).expression, changing)
		elseif tag == "call" then
			local call = inner :: syntax.CstExprCall
			if call.func.tag ~= "indexname" then
				return false
			end
			local func = call.func :: syntax.CstExprIndexName
			if func.accessor.text ~= ":" or not STABLE_METHODS[api.canonicalName(func.index.text)] then
				return false
			end
			if not isStable(func.expression, changing) then
				return false
			end
			for _, arg in call.arguments do
				if not isStable(arg, changing) then
					return false
				end
			end
			return true
		end
		return false
	end

	-- The event a `:Connect` receiver names, as text for the message, and a docs link.
	local function describeEvent(receiver: syntax.CstExpr): (string?, string?)
		local inner = unwrap(receiver)
		if inner.tag == "indexname" then
			local indexed = inner :: syntax.CstExprIndexName
			local base = resolver.classOf(indexed.expression)
			if not base then
				return nil, nil
			end
			local member, owner, canonical = api.findMember(base.className, indexed.index.text)
			if member and owner and member.kind == "Event" then
				local shown = canonical or indexed.index.text
				return `{owner}.{shown}`, api.classUrl(owner, shown)
			end
		elseif inner.tag == "call" then
			local call = inner :: syntax.CstExprCall
			if call.func.tag == "indexname" then
				local func = call.func :: syntax.CstExprIndexName
				local method = api.canonicalName(func.index.text)
				local base = resolver.classOf(func.expression)
				if
					func.accessor.text == ":"
					and SIGNAL_METHODS[method]
					and base
					and api.isA(base.className, "Instance")
				then
					local argument = resolver.stringArg(call, 1)
					local shown = if argument then `{method}("{argument}")` else `{method}()`
					return shown, api.classUrl("Instance", method)
				end
			end
		end
		return nil, nil
	end

	-- A handler that uses a changing local is a different handler on each pass.
	local function usesChanging(args: { syntax.CstExpr }, changing: { [syntax.CstLocal]: true }): boolean
		local found = false
		local scan = visitor.create()
		scan.visitExprLocal = function(node: syntax.CstExprLocal)
			if changing[node["local"]] then
				found = true
			end
			return not found
		end
		for _, arg in args do
			visitor.visit(arg :: any, scan)
		end
		return found
	end

	local function checkLoop(body: syntax.CstStatBlock, variables: { syntax.CstLocal })
		local changing = changingLocals(body, variables)

		-- A connect followed by `break` or `return` in its own block runs once per entry to the loop.
		local exits: { [syntax.CstStat]: true } = {}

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
		v.visitStatBlock = function(block: syntax.CstStatBlock)
			local statements: { syntax.CstStat } = {}
			for _, statement in block.statements do
				table.insert(statements, statement)
			end
			local exitAt = 0
			for i = #statements, 1, -1 do
				local tag = statements[i].tag
				if tag == "break" or tag == "return" then
					exitAt = i
					break
				end
			end
			for i = 1, exitAt - 1 do
				exits[statements[i]] = true
			end
			return true
		end
		v.visitStatExpr = function(node: syntax.CstStatExpr)
			local call = node.expression
			if call.tag ~= "call" or reported[call :: syntax.CstExprCall] or exits[node] then
				return true
			end
			local connect = call :: syntax.CstExprCall
			if connect.func.tag ~= "indexname" then
				return true
			end
			local func = connect.func :: syntax.CstExprIndexName
			if func.accessor.text ~= ":" or not CONNECT_METHODS[func.index.text] then
				return true
			end
			if not isStable(func.expression, changing) then
				return true
			end
			local event, url = describeEvent(func.expression)
			if not event then
				return true
			end
			local args: { syntax.CstExpr } = {}
			for _, arg in connect.arguments do
				table.insert(args, arg)
			end
			if usesChanging(args, changing) then
				return true
			end

			reported[connect] = true
			table.insert(
				violations,
				violation(
					name,
					sourcepath,
					func.indexLocation,
					`{event}:{func.index.text}() runs on every pass of this loop and drops the connection, so a handler is added each time and none can be disconnected. Connect once before the loop, or keep the connection and Disconnect it.`,
					"warning",
					url
				)
			)
			return true
		end
		visitor.visit(body :: any, v)
	end

	local v = visitor.create()
	v.visitStatFor = function(node: syntax.CstStatFor)
		checkLoop(node.body, { node.variable })
		return true
	end
	v.visitStatForIn = function(node: syntax.CstStatForIn)
		local variables: { syntax.CstLocal } = {}
		for _, var in node.variables do
			table.insert(variables, var)
		end
		checkLoop(node.body, variables)
		return true
	end
	v.visitStatWhile = function(node: syntax.CstStatWhile)
		checkLoop(node.body, {})
		return true
	end
	v.visitStatRepeat = function(node: syntax.CstStatRepeat)
		checkLoop(node.body, {})
		return true
	end
	visitor.visit(root, v)

	return violations
end

return table.freeze({ name = name, lint = lint })
