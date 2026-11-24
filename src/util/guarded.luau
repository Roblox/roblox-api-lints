-- Member accesses that are the guarded part of a `pcall` or `xpcall`.

local calls = require("@util/calls")
local syntax = require("@std/syntax")
local visit = require("@util/visit")
local visitor = require("@std/syntax/visitor")

-- Every member access (`a.b`, `a:b`) that `pcall` or `xpcall` guards, in `root`: the ones in the body of a function
-- passed as the first argument, and a member passed as the first argument itself (`pcall(game.GetEngineFeature, game)`).
-- A nested function in that body runs later and is not guarded by this call, and neither is an `xpcall` handler or any
-- other argument: they are evaluated before the call starts. Only the globals `pcall` and `xpcall` count.
local function members(root: syntax.CstStatBlock): { [syntax.CstExpr]: true }
	local found: { [syntax.CstExpr]: true } = {}

	local scan = visitor.create()
	scan.visitExprCall = function(call: syntax.CstExprCall)
		local func = call.func
		if func.tag ~= "global" then
			return true
		end
		local callee = (func :: syntax.CstExprGlobal).name.text
		if callee ~= "pcall" and callee ~= "xpcall" then
			return true
		end
		local first = calls.args(call)[1]
		if not first then
			return true
		end
		if first.tag == "indexname" then
			found[first] = true
		elseif first.tag == "function" then
			local inside = visit.skipFunctions(visitor.create())
			inside.visitExprIndexName = function(node: syntax.CstExprIndexName)
				found[node] = true
				return true
			end
			visitor.visit((first :: syntax.CstExprFunction).body, inside)
		end
		return true
	end
	visitor.visit(root, scan)

	return found
end

return table.freeze({ members = members })
