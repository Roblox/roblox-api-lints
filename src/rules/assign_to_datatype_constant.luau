-- Assigning a documented datatype constant throws `attempt to modify a readonly table`:
-- `Vector3.zero = v`, `Vector3.one += Vector3.one`, `function Vector3.zero()`.
--
-- The names are the docs' constants. A static function such as `Vector3.new` throws the same way
-- and is left alone, and so is a bracket write (`Vector3["zero"] = v`). A local with the datatype's
-- name is a different table. There is no fix.

local api = require("@api")
local lintTypes = require("@std/commands/lint/types")
local literal = require("@util/literal")
local path = require("@std/path")
local syntax = require("@std/syntax")
local violation = require("@util/violation")
local visitor = require("@std/syntax/visitor")
local writes = require("@util/writes")

local name = "assign_to_datatype_constant"

local function globalName(expr: syntax.CstExpr): string?
	local inner = literal.unwrap(expr)
	if inner.tag ~= "global" then
		return nil
	end
	return (inner :: syntax.CstExprGlobal).name.text
end

local function lint(
	root: syntax.CstStatBlock,
	sourcepath: path.Path?,
	context: lintTypes.RuleContext
): { lintTypes.LintViolation }
	api.use(context)
	local violations = {}
	local assignTargets = writes.targets(root, true)

	local v = visitor.create()
	v.visitExprIndexName = function(node: syntax.CstExprIndexName)
		if not assignTargets[node] then
			return true
		end
		local owner = globalName(node.expression)
		if not owner then
			return true
		end
		local datatype = api.datatype(owner)
		if not datatype or not datatype.constants[node.index.text] then
			return true
		end
		local shown = node.index.text
		table.insert(
			violations,
			violation(
				name,
				sourcepath,
				node.indexLocation,
				`{owner}.{shown} is read-only and can't be assigned.`,
				"error",
				api.datatypeUrl(owner)
			)
		)
		return true
	end
	visitor.visit(root, v)

	return violations
end

return table.freeze({ name = name, lint = lint })
