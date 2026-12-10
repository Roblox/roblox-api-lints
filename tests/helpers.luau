--!strict
-- Shared setup for the rule and data tests. Paths are relative to the repository root, where `lute test src tests` runs.

local parser = require("@std/syntax/parser")
local path = require("@std/path")

local unknownEnum = require("@rules/unknown_enum")

export type Rule = typeof(unknownEnum)

local FIXTURE = "tests/fixtures/mini-documentation.json"
local DUMP = "tests/fixtures/mini-dump.json"
local DUMP2 = "tests/fixtures/mini-dump2.json"
local SOURCE = path.resolve("test.luau")

-- A docs-only configuration.
local function docsOnly(): { [string]: unknown }
	return { robloxApiLints = { docs = FIXTURE } }
end

local function config(fields: { [string]: unknown }): { [string]: unknown }
	return { robloxApiLints = fields }
end

local function messages(rule: Rule, src: string, globals: { [string]: unknown }?): { string }
	local out = {}
	for _, v in rule.lint(parser.parse(src).root, SOURCE, { globals = globals or {}, options = {} }) do
		table.insert(out, v.message)
	end
	return out
end

local function fixes(rule: Rule, src: string, globals: { [string]: unknown }?): { string }
	local out = {}
	for _, v in rule.lint(parser.parse(src).root, SOURCE, { globals = globals or {}, options = {} }) do
		table.insert(out, if v.suggestedfix then v.suggestedfix.fix else "<none>")
	end
	return out
end

local function violations(
	rule: Rule,
	src: string,
	options: { [string]: unknown }?,
	globals: { [string]: unknown }?
): { any }
	return rule.lint(parser.parse(src).root, SOURCE, { globals = globals or {}, options = options or {} })
end

-- A raw Full API dump with one class, for building argument ranges and merges from known parameter lists.
local function dumpWith(members: { any }): any
	return { Classes = { { Name = "C", Superclass = "<<<ROOT>>>", Tags = {}, Members = members } }, Enums = {} }
end

local function fn(fnName: string, params: { any }, tags: { string }?): any
	return { MemberType = "Function", Name = fnName, Tags = tags or {}, Parameters = params }
end

local function param(paramName: string, typeName: string, default: string?): any
	return { Name = paramName, Type = { Category = "Primitive", Name = typeName }, Default = default }
end

-- Applies a violation's suggested fix to a one-line source, as `lute lint --auto-fix` would.
local function applyFix(src: string, found: any): string
	local fix = found.suggestedfix
	return src:sub(1, fix.location.beginColumn - 1) .. fix.fix .. src:sub(fix.location.endColumn)
end

return table.freeze({
	applyFix = applyFix,
	FIXTURE = FIXTURE,
	DUMP = DUMP,
	DUMP2 = DUMP2,
	SOURCE = SOURCE,
	docsOnly = docsOnly,
	config = config,
	messages = messages,
	fixes = fixes,
	violations = violations,
	dumpWith = dumpWith,
	fn = fn,
	param = param,
})
