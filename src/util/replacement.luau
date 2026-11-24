-- Whether a deprecated member can be rewritten to its PreferredDescriptorName by renaming it alone.
--
-- The dump's preferred name only says where to look next, not that the two are interchangeable: `RemoveSelectionGroup`
-- prefers `SelectionGroup`, a property of another class; `FontSize` (an enum) prefers `TextSize` (a number);
-- `FindPartOnRay` prefers `Raycast`, which takes other arguments and returns other values; `Preload` prefers a
-- `PreloadAsync` that yields. A rename is only safe when the dump shows the replacement takes and gives the same things,
-- so anything it cannot show (a docs-only configuration has no types) gets no fix.

local api = require("@api")

local function sameProperty(old: api.Member, new: api.Member): boolean
	if old.valueType == nil or old.valueType ~= new.valueType or old.valueClass ~= new.valueClass then
		return false
	end
	-- A writable property cannot move to a read-only one, and a script cannot reach a not-scriptable one.
	return not (new.readOnly and not old.readOnly) and not new.notScriptable
end

local function sameFunction(old: api.Member, new: api.Member): boolean
	if old.argsUnchecked or new.argsUnchecked or old.minArgs == nil or new.minArgs == nil then
		return false
	end
	return old.minArgs == new.minArgs
		and old.maxArgs == new.maxArgs
		and old.paramTypes == new.paramTypes
		and old.valueClass == new.valueClass
		-- `GetProductInfo` -> `GetProductInfoAsync` is a rename, but it suspends the thread, which callers must know.
		and (old.yields or false) == (new.yields or false)
end

-- `className` is the receiver's class, `old` the deprecated member found on it.
local function dropIn(className: string, old: api.Member): boolean
	local preferred = old.preferred
	if not preferred then
		return false
	end
	local new = api.findMember(className, preferred)
	if not new or new.deprecated or new.kind ~= old.kind or new.security ~= old.security then
		return false
	end
	if old.kind == "Property" then
		return sameProperty(old, new)
	elseif old.kind == "Function" then
		return sameFunction(old, new)
	end
	-- Events and callbacks have no signature in the data, so a rename cannot be checked.
	return false
end

return table.freeze({ dropIn = dropIn })
