-- Class-name string arguments must name a real class of the right kind:
--   Instance.new("X")         creatable class
--   game:GetService("X")      service
--   inst:IsA("X"), inst:FindFirstChildOfClass("X"), ...   any class
-- Method forms are only checked when the receiver resolves to an engine class,
-- since user objects commonly define their own `IsA`.
-- A close name is only a hint in the message ("Did you mean"); the autofix is only for a case-only
-- difference, since an unknown name may be real but missing from the API snapshot.

local api = require("@api")
local ignore = require("@util/ignore")
local lintTypes = require("@std/commands/lint/types")
local path = require("@std/path")
local resolve = require("@util/resolve")
local suggest = require("@util/suggest")
local syntax = require("@std/syntax")
local violation = require("@util/violation")
local visitor = require("@std/syntax/visitor")

local name = "invalid_class_name"

local CLASS_NAME_METHODS: { [string]: true } = {
	IsA = true,
	FindFirstChildOfClass = true,
	FindFirstChildWhichIsA = true,
	FindFirstAncestorOfClass = true,
	FindFirstAncestorWhichIsA = true,
	FindFirstDescendantWhichIsA = true,
}

local function firstArg(call: syntax.CstExprCall): syntax.CstExprConstantString?
	for _, arg in call.arguments do
		return if arg.tag == "string" then arg :: syntax.CstExprConstantString else nil
	end
	return nil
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

	-- The value token's location starts on the opening quote and runs for `#value` columns, so it is not the name.
	-- The literal's span is: one quote, or `2 + blockDepth` block brackets, on each side.
	local function nameSpan(arg: syntax.CstExprConstantString): syntax.Span
		local pad = if arg.quoteStyle == "block" then 2 + arg.blockDepth else 1
		return syntax.span.create({
			beginLine = arg.location.beginLine,
			beginColumn = arg.location.beginColumn + pad,
			endLine = arg.location.endLine,
			endColumn = arg.location.endColumn - pad,
		})
	end

	local function report(arg: syntax.CstExprConstantString, message: string, candidates: { string }?)
		local className = arg.value.text
		local suggestion, certain = nil, false
		if candidates then
			suggestion, certain = suggest(className, candidates)
		end
		table.insert(
			violations,
			violation(
				name,
				sourcepath,
				arg.location,
				if suggestion then `{message} Did you mean '{suggestion}'?` else message,
				"error",
				api.classUrl(suggestion or className),
				if suggestion and certain then { location = nameSpan(arg), fix = suggestion } else nil
			)
		)
	end

	local function checkExists(arg: syntax.CstExprConstantString): boolean
		if api.class(arg.value.text) then
			return true
		end
		report(arg, `'{arg.value.text}' is not a class.`, api.classNames())
		return false
	end

	local v = visitor.create()
	v.visitExprCall = function(call: syntax.CstExprCall)
		if call.func.tag ~= "indexname" then
			return true
		end
		local func = call.func :: syntax.CstExprIndexName
		local method = func.index.text
		local arg = firstArg(call)
		if not arg then
			return true
		end

		if func.accessor.text == "." then
			local isInstanceNew = func.expression.tag == "global"
				and (func.expression :: syntax.CstExprGlobal).name.text == "Instance"
				and method == "new"
			if isInstanceNew and checkExists(arg) then
				local cls = api.class(arg.value.text) :: api.Class
				if api.kindsKnown(arg.value.text) and (cls.service or cls.notCreatable) then
					report(
						arg,
						`'{arg.value.text}' cannot be created with Instance.new{if cls.service then "; it is a service, use game:GetService()" else ""}.`
					)
				end
			end
			return true
		end

		method = api.canonicalName(method)
		local receiver = resolver.classOf(func.expression)
		if not receiver then
			return true
		end

		if method == "FindService" and api.isA(receiver.className, "ServiceProvider") then
			-- FindService on a non-service is a legitimate way to get nil.
			checkExists(arg)
		elseif method == "GetService" and api.isA(receiver.className, "ServiceProvider") then
			if checkExists(arg) and api.kindsKnown(arg.value.text) and not (api.class(arg.value.text) :: api.Class).service then
				local services = {}
				for _, className in api.classNames() do
					if (api.class(className) :: api.Class).service then
						table.insert(services, className)
					end
				end
				report(arg, `'{arg.value.text}' is not a service.`, services)
			end
		elseif CLASS_NAME_METHODS[method] and api.isA(receiver.className, "Instance") then
			checkExists(arg)
		end
		return true
	end
	visitor.visit(root, v)

	return violations
end

return table.freeze({ name = name, lint = lint })
