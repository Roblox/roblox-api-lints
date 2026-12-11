-- Checks for `Instance.new` calls creating `*Value` objects whose types attributes support.

local api = require("@api")
local datatypeCall = require("@util/datatype_call")
local lintTypes = require("@std/commands/lint/types")
local literal = require("@util/literal")
local path = require("@std/path")
local resolve = require("@util/resolve")
local syntax = require("@std/syntax")
local violation = require("@util/violation")
local visitor = require("@std/syntax/visitor")
local writes = require("@util/writes")

local name = "prefer_attributes_over_value_objects"

-- `ValueBase` subclasses whose value types are supported by `Instance:SetAttribute`. `ObjectValue` and `RayValue` are
-- intentionally excluded because attributes cannot store Instance references or Ray values.
local VALUE_CLASSES: { [string]: true } = table.freeze({
	BoolValue = true,
	BrickColorValue = true,
	CFrameValue = true,
	Color3Value = true,
	IntValue = true,
	NumberValue = true,
	StringValue = true,
	Vector3Value = true,
})

local LOOKUP_METHODS: { [string]: true } = table.freeze({
	FindFirstChild = true,
	WaitForChild = true,
})

local function isLeaderstatsString(expr: syntax.CstExpr): boolean
	local lit = literal.of(expr)
	return lit ~= nil and lit.kind == "string" and lit.text == "leaderstats"
end

local function isLeaderstatsExpr(
	expr: syntax.CstExpr,
	namedLeaderstats: { [syntax.CstLocal]: true },
	resolver: resolve.Resolver,
	depth: number?
): boolean
	local level = depth or 0
	if level > 8 then
		return false
	end
	local inner = literal.unwrap(expr)
	if inner.tag == "local" then
		local binding = (inner :: syntax.CstExprLocal)["local"]
		if namedLeaderstats[binding] then
			return true
		end
		local init = resolver.initializerOf(inner)
		return if init then isLeaderstatsExpr(init, namedLeaderstats, resolver, level + 1) else false
	elseif inner.tag == "indexname" then
		local idx = inner :: syntax.CstExprIndexName
		return idx.accessor.text == "." and idx.index.text == "leaderstats"
	elseif inner.tag == "index" then
		local idx = inner :: syntax.CstExprIndexExpr
		return isLeaderstatsString(idx.index)
	elseif inner.tag == "call" then
		local call = inner :: syntax.CstExprCall
		if call.func.tag == "indexname" then
			local func = call.func :: syntax.CstExprIndexName
			if func.accessor.text == ":" and LOOKUP_METHODS[api.canonicalName(func.index.text)] then
				return resolver.stringArg(call, 1) == "leaderstats"
			end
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
	local violations = {}
	local resolver = resolve.create(root)
	local targetUrl = api.classUrl("Instance", "SetAttribute")

	-- Roblox's built-in leaderboard only reads `*Value` children of a `leaderstats` folder, so exempt them.
	local namedLeaderstats: { [syntax.CstLocal]: true } = {}
	local reassigned: { [syntax.CstLocal]: true } = {}
	local callToLocal: { [syntax.CstExpr]: syntax.CstLocal } = {}
	local parentWrites: { { binding: syntax.CstLocal, value: syntax.CstExpr } } = {}

	local collector = visitor.create()
	collector.visitStatLocalDeclaration = function(node: syntax.CstStatLocal)
		local values = {}
		for _, v in node.values do
			table.insert(values, v)
		end
		local i = 0
		for _, var in node.variables do
			i += 1
			local value = values[i]
			if value and not (i == #values and i < #node.variables and value.tag == "call") then
				callToLocal[literal.unwrap(value)] = var
			end
		end
		return true
	end
	collector.visitStatAssign = function(node: syntax.CstStatAssign)
		for _, pair in writes.assignments(node) do
			local target = literal.unwrap(pair.target)
			if target.tag == "local" then
				reassigned[(target :: syntax.CstExprLocal)["local"]] = true
				continue
			end
			if not pair.value or target.tag ~= "indexname" then
				continue
			end
			local idx = target :: syntax.CstExprIndexName
			if idx.accessor.text ~= "." then
				continue
			end
			local base = literal.unwrap(idx.expression)
			if base.tag ~= "local" then
				continue
			end
			local prop = api.canonicalName(idx.index.text)
			local binding = (base :: syntax.CstExprLocal)["local"]
			if prop == "Name" and isLeaderstatsString(pair.value) then
				namedLeaderstats[binding] = true
			elseif prop == "Parent" then
				table.insert(parentWrites, { binding = binding, value = pair.value })
			end
		end
		return true
	end
	visitor.visit(root, collector)

	local parentedToLeaderstats: { [syntax.CstLocal]: true } = {}
	for _, entry in parentWrites do
		if not reassigned[entry.binding] and isLeaderstatsExpr(entry.value, namedLeaderstats, resolver) then
			parentedToLeaderstats[entry.binding] = true
		end
	end

	local v = visitor.create()
	v.visitExprCall = function(call: syntax.CstExprCall)
		local args = datatypeCall.staticCall(call, "Instance", "new")
		if not args then
			return true
		end
		local className = resolver.stringArg(call, 1)
		if className and VALUE_CLASSES[className] then
			if args[2] and isLeaderstatsExpr(args[2], namedLeaderstats, resolver) then
				return true
			end
			local binding = callToLocal[call]
			if binding and parentedToLeaderstats[binding] then
				return true
			end
			table.insert(
				violations,
				violation(
					name,
					sourcepath,
					call.location,
					`Use \`Instance:SetAttribute\` / \`GetAttribute\` instead of \`Instance.new("{className}")\` to avoid extra instance overhead.`,
					"info",
					targetUrl
				)
			)
		end
		return true
	end
	visitor.visit(root, v)

	return violations
end

return table.freeze({ name = name, lint = lint })
