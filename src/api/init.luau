--!strict
-- Query layer over the generated engine API snapshot.

local generated = require("@self/generated") :: any

export type Member = {
	kind: "Property" | "Function" | "Event" | "Callback",
	security: string?,
	writeSecurity: string?,
	notScriptable: boolean?,
	readOnly: boolean?,
	deprecated: boolean?,
	deprecationMessage: string?,
	preferred: string?,
	valueClass: string?,
}

export type Class = {
	super: string?,
	service: boolean?,
	notCreatable: boolean?,
	deprecated: boolean?,
	deprecationMessage: string?,
	members: { [string]: Member },
}

export type EnumItem = { deprecated: boolean?, deprecationMessage: string? }

export type Datatype = { static: { [string]: true }, instance: { [string]: true } }

local classes: { [string]: Class } = generated.classes
local enums: { [string]: { [string]: EnumItem } } = generated.enums
local datatypes: { [string]: Datatype } = generated.datatypes
local libraries: { [string]: { [string]: true } } = generated.libraries

-- Methods every Enum object has, and properties/methods every EnumItem has.
local ENUM_METHODS = table.freeze({ GetEnumItems = true, FromName = true, FromValue = true })
local ENUM_ITEM_MEMBERS = table.freeze({ Name = true, Value = true, EnumType = true, IsA = true })

local api = {}

api.version = generated.version :: string
api.ENUM_METHODS = ENUM_METHODS
api.ENUM_ITEM_MEMBERS = ENUM_ITEM_MEMBERS

function api.class(name: string): Class?
	return classes[name]
end

function api.enum(name: string): { [string]: EnumItem }?
	return enums[name]
end

function api.datatype(name: string): Datatype?
	return datatypes[name]
end

function api.library(name: string): { [string]: true }?
	return libraries[name]
end

--- Whether `name` is `ancestor` or inherits from it.
function api.isA(name: string, ancestor: string): boolean
	local current: string? = name
	while current do
		if current == ancestor then
			return true
		end
		local cls = classes[current]
		current = cls and cls.super
	end
	return false
end

--- Finds `memberName` on `className` or any of its superclasses.
--- Returns the member and the class that declares it.
function api.findMember(className: string, memberName: string): (Member?, string?)
	local current: string? = className
	while current do
		local cls = classes[current]
		if not cls then
			return nil, nil
		end
		local member = cls.members[memberName]
		if member then
			return member, current
		end
		current = cls.super
	end
	return nil, nil
end

local descendantsCache: { [string]: { string } } = {}

--- All classes that inherit from `className` (excluding itself).
function api.descendants(className: string): { string }
	local cached = descendantsCache[className]
	if cached then
		return cached
	end
	local result = {}
	for name in classes do
		if name ~= className and api.isA(name, className) then
			table.insert(result, name)
		end
	end
	table.sort(result)
	descendantsCache[className] = result
	return result
end

--- Finds `memberName` on any class whose instances could statically be a
--- `className` — its ancestors or any descendant. Used when the receiver's
--- type is only known as a lower bound (e.g. `p: BasePart`).
function api.findMemberInHierarchy(className: string, memberName: string, kind: string?): Member?
	local member = api.findMember(className, memberName)
	if member and (not kind or member.kind == kind) then
		return member
	end
	local fallback = member
	for _, descendant in api.descendants(className) do
		local m = classes[descendant].members[memberName]
		if m then
			if not kind or m.kind == kind then
				return m
			end
			fallback = fallback or m
		end
	end
	-- Same name with a different kind elsewhere in the hierarchy: return it so
	-- callers can report "is a property, not a method".
	return fallback
end

--- Every member name reachable on `className` via inheritance.
function api.memberNames(className: string): { string }
	local seen: { [string]: true } = {}
	local names = {}
	local current: string? = className
	while current do
		local cls = classes[current]
		if not cls then
			break
		end
		for name in cls.members do
			if not seen[name] then
				seen[name] = true
				table.insert(names, name)
			end
		end
		current = cls.super
	end
	return names
end

function api.classNames(): { string }
	local names = {}
	for name in classes do
		table.insert(names, name)
	end
	return names
end

function api.enumNames(): { string }
	local names = {}
	for name in enums do
		table.insert(names, name)
	end
	return names
end

function api.keys(set: { [string]: any }): { string }
	local names = {}
	for name in set do
		table.insert(names, name)
	end
	return names
end

local DOCS = "https://create.roblox.com/docs/reference/engine"

function api.classUrl(className: string, memberName: string?): string
	return `{DOCS}/classes/{className}{if memberName then "#" .. memberName else ""}`
end

function api.enumUrl(enumName: string): string
	return `{DOCS}/enums/{enumName}`
end

function api.datatypeUrl(name: string): string
	return `{DOCS}/datatypes/{name}`
end

function api.libraryUrl(name: string): string
	return `{DOCS}/libraries/{name}`
end

return table.freeze(api)
