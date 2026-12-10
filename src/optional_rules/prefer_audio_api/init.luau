-- Checks for `Instance.new("Sound")` and `Instance.new("SoundGroup")` in favor of the Audio API.

local api = require("@api")
local datatypeCall = require("@util/datatype_call")
local lintTypes = require("@std/commands/lint/types")
local path = require("@std/path")
local resolve = require("@util/resolve")
local syntax = require("@std/syntax")
local violation = require("@util/violation")
local visitor = require("@std/syntax/visitor")

local name = "prefer_audio_api"

local REPLACEMENTS: { [string]: string } = table.freeze({
	Sound = "Use the Audio API (`AudioPlayer`, `AudioEmitter` / `AudioDeviceOutput`, and `Wire`) instead of `Sound`.",
	SoundGroup = "Use the Audio API (`AudioFader` and `Wire` routing) instead of `SoundGroup`.",
})

local function lint(
	root: syntax.CstStatBlock,
	sourcepath: path.Path?,
	context: lintTypes.RuleContext
): { lintTypes.LintViolation }
	api.use(context)
	local violations = {}
	local resolver = resolve.create(root)
	local targetUrl = api.classUrl("AudioPlayer")

	local v = visitor.create()
	v.visitExprCall = function(call: syntax.CstExprCall)
		local args = datatypeCall.staticCall(call, "Instance", "new")
		if not args then
			return true
		end
		local className = resolver.stringArg(call, 1)
		local message = if className then REPLACEMENTS[className] else nil
		if message then
			table.insert(violations, violation(name, sourcepath, call.location, message, "info", targetUrl))
		end
		return true
	end
	visitor.visit(root, v)

	return violations
end

return table.freeze({ name = name, lint = lint })
