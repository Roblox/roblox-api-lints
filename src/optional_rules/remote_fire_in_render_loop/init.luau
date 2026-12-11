-- Checks for `RemoteEvent` fires inside `RunService` per-frame callbacks.

local api = require("@api")
local calls = require("@util/calls")
local lintTypes = require("@std/commands/lint/types")
local literal = require("@util/literal")
local path = require("@std/path")
local resolve = require("@util/resolve")
local syntax = require("@std/syntax")
local violation = require("@util/violation")
local visit = require("@util/visit")
local visitor = require("@std/syntax/visitor")

local name = "remote_fire_in_render_loop"

local FRAME_EVENTS: { [string]: true } = table.freeze({
	Heartbeat = true,
	RenderStepped = true,
	Stepped = true,
	PreRender = true,
	PreAnimation = true,
	PreSimulation = true,
	PostSimulation = true,
})

local CONNECT_METHODS: { [string]: true } = table.freeze({
	Connect = true,
	ConnectParallel = true,
})

local FIRE_METHODS: { [string]: true } = table.freeze({
	FireServer = true,
	FireClient = true,
	FireAllClients = true,
})

local function lint(
	root: syntax.CstStatBlock,
	sourcepath: path.Path?,
	context: lintTypes.RuleContext
): { lintTypes.LintViolation }
	api.use(context)
	local violations = {}
	local resolver = resolve.create(root)
	local targetUrl = api.classUrl("UnreliableRemoteEvent")

	local function scanFrameCallback(fn: syntax.CstExprFunction, eventName: string)
		local inner = visit.skipFunctions(visitor.create())
		inner.visitExprCall = function(call: syntax.CstExprCall)
			if call.func.tag ~= "indexname" then
				return true
			end
			local func = call.func :: syntax.CstExprIndexName
			if func.accessor.text ~= ":" then
				return true
			end
			local method = api.canonicalName(func.index.text)
			if not FIRE_METHODS[method] then
				return true
			end
			local receiver = resolver.classOf(func.expression)
			if not receiver or receiver.className ~= "RemoteEvent" then
				return true
			end
			table.insert(
				violations,
				violation(
					name,
					sourcepath,
					func.indexLocation,
					`Calling \`RemoteEvent:{method}\` inside \`{eventName}\` may send a reliable packet every frame. Use \`UnreliableRemoteEvent\` for high-frequency state or throttle updates.`,
					"warning",
					targetUrl
				)
			)
			return true
		end
		visitor.visit(fn.body, inner)
	end

	local v = visitor.create()
	v.visitExprCall = function(call: syntax.CstExprCall)
		if call.func.tag ~= "indexname" then
			return true
		end
		local func = call.func :: syntax.CstExprIndexName
		if func.accessor.text ~= ":" then
			return true
		end
		local method = api.canonicalName(func.index.text)
		local args = calls.args(call)

		if CONNECT_METHODS[method] then
			local signal = literal.unwrap(func.expression)
			if signal.tag == "indexname" then
				local sigIdx = signal :: syntax.CstExprIndexName
				local eventName = api.canonicalName(sigIdx.index.text)
				if sigIdx.accessor.text == "." and FRAME_EVENTS[eventName] then
					local owner = resolver.classOf(sigIdx.expression)
					if owner and owner.className == "RunService" and args[1] then
						local cb = literal.unwrap(args[1])
						if cb.tag == "function" then
							scanFrameCallback(cb :: syntax.CstExprFunction, `RunService.{eventName}`)
						end
					end
				end
			end
		elseif method == "BindToRenderStep" then
			local owner = resolver.classOf(func.expression)
			if owner and owner.className == "RunService" and args[3] then
				local cb = literal.unwrap(args[3])
				if cb.tag == "function" then
					scanFrameCallback(cb :: syntax.CstExprFunction, "RunService:BindToRenderStep")
				end
			end
		end

		return true
	end
	visitor.visit(root, v)

	return violations
end

return table.freeze({ name = name, lint = lint })
