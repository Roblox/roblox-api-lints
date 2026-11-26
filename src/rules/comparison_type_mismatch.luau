-- Comparing a property with a literal of another type, which can never be equal (`==` is always false and
-- `~=` always true). Each result was checked against the engine's type checker, where `part.Material` is
-- `Enum.Material.Plastic`:
--
--   part.Material == "Plastic"   false: an EnumItem never equals a string (nor a number)
--   part.Name == 5               false
--   part.Anchored == "true"      false
--   part.Size == 5               false
--   part.Material.Name == "Plastic"   true
--
-- The property's type comes from the Full API dump (a docs-only config has no type data and reports
-- nothing). Only a plain literal on one side and a property read on the other is checked, and `nil` is left
-- alone: it is a valid comparison for an Instance property and for a value that may be unset.
--
-- A string that names an item of the property's enum has a fix: `part.Material == Enum.Material.Plastic`.

local api = require("@api")
local declarations = require("@util/declarations")
local ignore = require("@util/ignore")
local lintTypes = require("@std/commands/lint/types")
local literal = require("@util/literal")
local path = require("@std/path")
local resolve = require("@util/resolve")
local syntax = require("@std/syntax")
local violation = require("@util/violation")
local visitor = require("@std/syntax/visitor")

local name = "comparison_type_mismatch"

local function valueTypeOf(member: api.Member): string?
	return if member.kind == "Property" and not member.notScriptable then member.valueType else nil
end

-- What a literal of this kind is called in a message, and the token kinds that can equal it.
local KIND_NAMES: { [string]: string } = { string = "a string", number = "a number", boolean = "a boolean", table = "a table" }

-- Whether a value of the property type `token` can ever equal a literal of `kind`.
local function canEqual(token: string, kind: string): boolean
	local base = if token:sub(-1) == "?" then token:sub(1, -2) else token
	if base == "string" then
		return kind == "string"
	elseif base == "number" then
		return kind == "number"
	elseif base == "bool" then
		return kind == "boolean"
	end
	-- An Instance, an EnumItem or a datatype value equals no string, number, boolean or table literal.
	return false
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

	-- A local, parameter or loop variable named `Enum` anywhere in the file: a fix that writes `Enum.X.Y` could
	-- then index it instead of the global, so no fix is offered.
	local enumShadowed = false
	local locals = visitor.create()
	locals.visitLocal = function(node: syntax.CstLocal)
		-- The implicit `self` of `function C:method()` has no name token.
		if node.name and node.name.text == "Enum" then
			enumShadowed = true
		end
		return true
	end
	visitor.visit(root, locals)

	local function check(binary: syntax.CstExprBinary, operand: syntax.CstExpr, other: syntax.CstExpr)
		local lit = literal.of(other)
		local property = literal.unwrap(operand)
		if not lit or lit.kind == "nil" or property.tag ~= "indexname" then
			return
		end
		local read = property :: syntax.CstExprIndexName
		if read.accessor.text ~= "." then
			return
		end
		local receiver = resolver.classOf(read.expression)
		if not receiver then
			return
		end
		local declared = declarations.agreed(declarations.declarations(receiver, read.index.text), valueTypeOf)
		if not declared then
			return
		end
		local token = declared.member.valueType :: string
		if canEqual(token, lit.kind) then
			return
		end

		local always = if binary.operator.text == "==" then "false" else "true"
		local base = if token:sub(-1) == "?" then token:sub(1, -2) else token
		local typeName = if base:sub(1, 5) == "Enum." or base == "Instance" then `an {base}` else `a {base}`
		local fix: { location: syntax.Span, fix: string }? = nil
		if base:sub(1, 5) == "Enum." and lit.kind == "string" and not enumShadowed then
			local enumName = base:sub(6)
			local items = api.enum(enumName)
			if items and items[lit.text :: string] then
				fix = { location = other.location, fix = `Enum.{enumName}.{lit.text}` }
			end
		end
		table.insert(
			violations,
			violation(
				name,
				sourcepath,
				other.location,
				`{declared.owner}.{declared.shown} is {typeName}, so comparing it with {KIND_NAMES[lit.kind]} is always {always}.`,
				"error",
				api.classUrl(declared.owner, declared.shown),
				fix
			)
		)
	end

	local v = visitor.create()
	v.visitExprBinary = function(node: syntax.CstExprBinary)
		local op = node.operator.text
		if op == "==" or op == "~=" then
			check(node, node.lhsOperand, node.rhsOperand)
			check(node, node.rhsOperand, node.lhsOperand)
		end
		return true
	end
	visitor.visit(root, v)

	return violations
end

return table.freeze({ name = name, lint = lint })
