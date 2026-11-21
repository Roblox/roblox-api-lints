--!strict
-- Assigning a literal of the wrong type to an engine property, from the value types in the Full API dump
-- (a docs-only config has no type data and reports nothing).
--
--   part.Size = 5            error: "Unable to assign property Size. Vector3 expected, got number"
--   part.Name = true         error
--   part.Parent = "x"        error
--   part.Material = "Plastc" error: not an item of Enum.Material (`"Plastic"` is accepted)
--   part.Transparency = true warning: the engine warns and stores 0
--
-- Only plain assignments whose right side is a literal are checked, to a property reached through a
-- receiver that resolves to an engine class. See src/util/valuecheck.luau for what each type accepts.

local api = require("@api")
local declarations = require("@util/declarations")
local ignore = require("@util/ignore")
local lintTypes = require("@std/commands/lint/types")
local literal = require("@util/literal")
local path = require("@std/path")
local resolve = require("@util/resolve")
local syntax = require("@std/syntax")
local valuecheck = require("@util/valuecheck")
local violation = require("@util/violation")
local visitor = require("@std/syntax/visitor")

local name = "property_type_mismatch"

local function valueTypeOf(member: api.Member): string?
	return if member.kind == "Property" and not member.readOnly and not member.notScriptable then member.valueType else nil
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

	local v = visitor.create()
	v.visitStatAssign = function(node: syntax.CstStatAssign)
		local values = {}
		for _, value in node.values do
			table.insert(values, value)
		end
		local i = 0
		for _, var in node.variables do
			i += 1
			local value = values[i]
			if not value or var.tag ~= "indexname" then
				continue
			end
			local target = var :: syntax.CstExprIndexName
			local lit = literal.of(value)
			local receiver = if lit and target.accessor.text == "." then resolver.classOf(target.expression) else nil
			if not lit or not receiver then
				continue
			end
			local found = declarations.declarations(receiver, target.index.text)
			local declared = declarations.agreed(found, valueTypeOf)
			-- A lowercase name cannot be assigned at all; prefer_canonical_case reports that.
			if not declared or declared.canonical then
				continue
			end
			local verdict = valuecheck.check(declared.member.valueType :: string, lit, "assign")
			if verdict then
				table.insert(
					violations,
					violation(
						name,
						sourcepath,
						value.location,
						`{declared.owner}.{declared.shown}: {verdict.reason}.`,
						verdict.severity,
						api.classUrl(declared.owner, declared.shown)
					)
				)
			end
		end
		return true
	end
	visitor.visit(root, v)

	return violations
end

return table.freeze({ name = name, lint = lint })
