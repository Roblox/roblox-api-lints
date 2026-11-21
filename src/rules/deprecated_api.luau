--!strict
-- Flags deprecated classes, members, enum items and global or library functions (`wait`), with the reference docs'
-- deprecation message. Members whose dump entry names a PreferredDescriptorName
-- (e.g. `archivable` -> `Archivable`) get an autofix. Lowercase names the engine merely tolerates
-- (`renderStepped`) are not deprecated in the data; prefer_canonical_case reports those.
--
-- `options.samplesRoot` is for linting the docs' own code samples. A sample the docs attach to a deprecated API
-- exists to show that API, so nothing is reported in a file under that directory whose name without its extension
-- is such a sample (as the docs name it). That keeps `Instance:Remove` from being flagged in
-- `Instance-Remove1.lua` with no ignore comment in the sample, which the docs would render. A sample that uses a
-- deprecated API only incidentally is not attached to it and is still reported. Without the option nothing is
-- skipped, because an ordinary project file can share a name with a sample (`AnimationController.luau`).

local api = require("@api")
local lintTypes = require("@std/commands/lint/types")
local path = require("@std/path")
local resolve = require("@util/resolve")
local syntax = require("@std/syntax")
local violation = require("@util/violation")
local visitor = require("@std/syntax/visitor")

local name = "deprecated_api"

local function lint(
	root: syntax.CstStatBlock,
	sourcepath: path.Path?,
	context: lintTypes.RuleContext
): { lintTypes.LintViolation }
	api.use(context)
	local violations = {}
	local samplesRoot = context.options.samplesRoot
	if type(samplesRoot) == "string" and sourcepath then
		local file = path.format(sourcepath):gsub("\\", "/")
		local inRoot = file:find(`/{samplesRoot:gsub("^/+", ""):gsub("/+$", "")}/`, 1, true) ~= nil
		if inRoot and api.isDeprecatedSample(file:match("([^/]+)%.[%w]+$") or "") then
			return violations
		end
	end
	local resolver = resolve.create(root)

	local function report(location: syntax.Span, what: string, message: string?, target: string, fix: { location: syntax.Span, fix: string }?)
		local v = violation(
			name,
			sourcepath,
			location,
			`{what} is deprecated.{if message then " " .. message else ""}{if fix then ` Use '{fix.fix}' instead.` else ""}`,
			"warning",
			target,
			fix
		)
		v.tags = { "deprecated" }
		table.insert(violations, v)
	end

	local v = visitor.create()
	v.visitExprIndexName = function(node: syntax.CstExprIndexName)
		local key = node.index.text

		-- table.getn: a library function the docs deprecate.
		if node.expression.tag == "global" and node.accessor.text == "." then
			local library = (node.expression :: syntax.CstExprGlobal).name.text
			local entry = api.deprecatedGlobal(`{library}.{key}`)
			if entry then
				report(node.indexLocation, `{library}.{key}`, entry.message, api.libraryUrl(library))
				return true
			end
		end

		-- Enum.X.Y
		if node.expression.tag == "indexname" and node.accessor.text == "." then
			local parent = node.expression :: syntax.CstExprIndexName
			if parent.expression.tag == "global" and (parent.expression :: syntax.CstExprGlobal).name.text == "Enum" then
				local items = api.enum(parent.index.text)
				local item = items and items[key]
				if item and item.deprecated then
					report(node.indexLocation, `Enum.{parent.index.text}.{key}`, item.deprecationMessage, api.enumUrl(parent.index.text))
				end
				return true
			end
		end

		local receiver = resolver.classOf(node.expression)
		if not receiver then
			return true
		end
		-- Only the declared hierarchy: a deprecated member on some subclass says
		-- nothing about a non-exact receiver.
		local member, owner, canonical = api.findMember(receiver.className, key)
		-- Messages and doc links use the real name; `findPartOnRay` has no anchor of its own.
		local shown = canonical or key
		local deprecationFix = if member and member.deprecated and member.preferred and member.preferred ~= shown
			then { location = node.index.location, fix = member.preferred }
			else nil
		if member and member.deprecated and owner then
			report(
				node.indexLocation,
				`{owner}.{shown}`,
				member.deprecationMessage,
				api.classUrl(owner, shown),
				deprecationFix
			)
		end
		return true
	end

	v.visitExprGlobal = function(node: syntax.CstExprGlobal)
		local entry = api.deprecatedGlobal(node.name.text)
		if entry then
			report(node.location, node.name.text, entry.message, api.globalUrl(node.name.text, entry.page))
		end
		return true
	end

	v.visitExprCall = function(call: syntax.CstExprCall)
		if call.func.tag ~= "indexname" then
			return true
		end
		local func = call.func :: syntax.CstExprIndexName
		local method = if func.accessor.text == ":" then api.canonicalName(func.index.text) else func.index.text
		if method ~= "new" and method ~= "GetService" then
			return true
		end
		local resolved = resolver.classOf(call)
		local cls = resolved and resolved.exact and api.class(resolved.className)
		if resolved and cls and cls.deprecated then
			for _, arg in call.arguments do
				report(arg.location, `Class {resolved.className}`, cls.deprecationMessage, api.classUrl(resolved.className))
				break
			end
		end
		return true
	end
	visitor.visit(root, v)

	return violations
end

return table.freeze({ name = name, lint = lint })
