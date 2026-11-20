--!strict
-- A call that yields, inside a function the engine runs where yielding is not allowed. The thread throws
-- "thread is not yieldable" or "attempt to yield across metamethod/C-call boundary" (verified in
-- robloxdev-cli). Yielding is rejected in:
--
--   a table.sort comparator                   table.sort(t, function(a, b) task.wait() ... end)
--   a string.gsub replacement function        s:gsub("x", function() part:WaitForChild("y") end)
--   a metamethod, except __call               setmetatable(t, { __index = function() task.wait() end })
--   a generic-for iterator function           for x in function() task.wait() end do end
--
-- Event handlers, pcall bodies, coroutines, task.spawn and BindableFunction callbacks may yield, so they
-- are not checked.
--
-- Only a call written directly in the function is reported. A helper it calls may yield too, and a nested
-- function runs in its own context, so neither is followed.
--
--   error    wait, task.wait, coroutine.yield and event:Wait() always yield
--   warning  a method the Full API dump tags `Yields` can yield (`WaitForChild` returns at once for a child
--            that exists, so it only throws when the child is missing). Needs a Full API dump.

local api = require("@api")
local lintTypes = require("@std/commands/lint/types")
local path = require("@std/path")
local resolve = require("@util/resolve")
local syntax = require("@std/syntax")
local violation = require("@util/violation")
local visitor = require("@std/syntax/visitor")

local name = "yield_in_unyieldable"

-- Every metamethod but __call and __namecall, which are the engine's own call paths and do yield.
local UNYIELDABLE_METAMETHODS: { [string]: true } = {
	__index = true,
	__newindex = true,
	__len = true,
	__tostring = true,
	__concat = true,
	__unm = true,
	__add = true,
	__sub = true,
	__mul = true,
	__div = true,
	__mod = true,
	__pow = true,
	__idiv = true,
	__eq = true,
	__lt = true,
	__le = true,
	__iter = true,
}

-- `wait`, `task.wait`, `coroutine.yield`: calls that always suspend the thread.
local function alwaysYields(call: syntax.CstExprCall): string?
	local func = call.func
	if func.tag == "global" and (func :: syntax.CstExprGlobal).name.text == "wait" then
		return "wait"
	end
	if func.tag ~= "indexname" then
		return nil
	end
	local indexed = func :: syntax.CstExprIndexName
	if indexed.accessor.text ~= "." or indexed.expression.tag ~= "global" then
		return nil
	end
	local library = (indexed.expression :: syntax.CstExprGlobal).name.text
	local fname = indexed.index.text
	if (library == "task" and fname == "wait") or (library == "coroutine" and fname == "yield") then
		return `{library}.{fname}`
	end
	return nil
end

local function lint(
	root: syntax.CstStatBlock,
	sourcepath: path.Path?,
	context: lintTypes.RuleContext
): { lintTypes.LintViolation }
	api.use(context)
	local violations = {}
	local resolver = resolve.create(root)

	local function report(location: syntax.Span, message: string, severity: lintTypes.severity, target: string?)
		table.insert(violations, violation(name, sourcepath, location, message, severity, target))
	end

	-- Reports each yielding call written directly in `fn`. `where` completes "... in <where>".
	local function scan(fn: syntax.CstExprFunction, where: string)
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
			local library = alwaysYields(call)
			if library then
				report(call.func.location, `{library}() yields, which throws in {where}.`, "error", nil)
				return true
			end
			if call.func.tag ~= "indexname" then
				return true
			end
			local func = call.func :: syntax.CstExprIndexName
			if func.accessor.text ~= ":" then
				return true
			end

			-- `part.Touched:Wait()`: the receiver is an event member of a known class.
			if func.index.text == "Wait" and func.expression.tag == "indexname" then
				local event = func.expression :: syntax.CstExprIndexName
				local receiver = resolver.classOf(event.expression)
				if receiver then
					local member, owner, canonical = api.findMember(receiver.className, event.index.text)
					if member and owner and member.kind == "Event" then
						report(
							func.indexLocation,
							`{owner}.{canonical or event.index.text}:Wait() yields, which throws in {where}.`,
							"error",
							api.classUrl(owner, canonical or event.index.text)
						)
						return true
					end
				end
			end

			local receiver = resolver.classOf(func.expression)
			if receiver then
				local member, owner, canonical = api.findMember(receiver.className, func.index.text)
				if member and owner and member.kind == "Function" and member.yields then
					report(
						func.indexLocation,
						`{owner}:{canonical or func.index.text} can yield, which throws in {where}.`,
						"warning",
						api.classUrl(owner, canonical or func.index.text)
					)
				end
			end
			return true
		end
		visitor.visit(fn.body :: any, v)
	end

	local v = visitor.create()
	v.visitExprCall = function(call: syntax.CstExprCall)
		local func = call.func
		if func.tag ~= "indexname" then
			return true
		end
		local indexed = func :: syntax.CstExprIndexName
		local fname = indexed.index.text
		local args: { syntax.CstExpr } = {}
		for _, arg in call.arguments do
			table.insert(args, arg)
		end

		local fnArg: syntax.CstExpr? = nil
		local where = ""
		if indexed.accessor.text == "." and indexed.expression.tag == "global" then
			local library = (indexed.expression :: syntax.CstExprGlobal).name.text
			if library == "table" and fname == "sort" then
				fnArg, where = args[2], "a table.sort comparator"
			elseif library == "string" and fname == "gsub" then
				fnArg, where = args[3], "a string.gsub callback"
			end
		elseif indexed.accessor.text == ":" and fname == "gsub" then
			fnArg, where = args[2], "a string.gsub callback"
		end
		if fnArg and fnArg.tag == "function" then
			scan(fnArg :: syntax.CstExprFunction, where)
		end
		return true
	end

	-- `{ __index = function() ... end }`: any table constructor, since a metatable is rarely recognizable.
	v.visitExprTable = function(node: syntax.CstExprTable)
		for _, item in node.entries do
			if item.kind == "record" then
				local record = item :: syntax.CstTableExprRecordItem
				local key = (record.key :: any).text :: string
				if UNYIELDABLE_METAMETHODS[key] and record.value.tag == "function" then
					scan(record.value :: syntax.CstExprFunction, `the {key} metamethod`)
				end
			end
		end
		return true
	end

	-- `Class.__index = function() ... end`
	v.visitStatAssign = function(node: syntax.CstStatAssign)
		local values: { syntax.CstExpr } = {}
		for _, value in node.values do
			table.insert(values, value)
		end
		local i = 0
		for _, var in node.variables do
			i += 1
			local value = values[i]
			if var.tag == "indexname" and value and value.tag == "function" then
				local key = (var :: syntax.CstExprIndexName).index.text
				if UNYIELDABLE_METAMETHODS[key] then
					scan(value :: syntax.CstExprFunction, `the {key} metamethod`)
				end
			end
		end
		return true
	end

	-- `for x in function() ... end do`
	v.visitStatForIn = function(node: syntax.CstStatForIn)
		for _, value in node.values do
			if value.tag == "function" then
				scan(value :: syntax.CstExprFunction, "a generic-for iterator function")
			end
			break
		end
		return true
	end
	visitor.visit(root, v)

	return violations
end

return table.freeze({ name = name, lint = lint })
