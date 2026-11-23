--!strict
-- The options every rule accepts, checked by the one `skipped` call each rule makes first.
--
-- `enabled`: `false` turns the rule off and `true` turns it on, whatever the rule's default. Most rules are on by
-- default; a rule that is too noisy for that passes `false` as `skipped`'s third argument, so it reports only where
-- a project asks (`options = { enabled = true }`). lute's own `off = true` still turns any rule off.
--
--   ruleconfigs = { wait_for_child_no_timeout = { options = { enabled = true } } }
--
-- `ignoreFiles`: a list of globs for files the rule leaves alone, so one rule can skip a directory the others still
-- check (lute's own `ignores` skips every rule).
--
--   ruleconfigs = { deprecated_api = { options = { ignoreFiles = { "legacy/**", "**/compat.luau", "Instance-Remove1.lua" } } } }
--
-- A glob is matched against the file's path relative to the directory lute runs from, or the absolute path when
-- the file is outside it. `*` matches within one path segment, `?` one character of one segment, and `**` any
-- number of segments, including none. A glob with no `/` matches the file name in any directory, as in a
-- .gitignore, and a glob ending in `/` names a directory (`legacy/` is `legacy/**`). A glob starting with `/`
-- or a drive letter (`C:/`) is matched against the absolute path. `?` is one UTF-8 character.

local path = require("@std/path")
local process = require("@std/process")

-- process.cwd() is a string in newer lute and a Path in older ones.
local function currentDirectory(): string
	local cwd: any = process.cwd()
	local text: string = if type(cwd) == "string" then cwd else path.format(cwd)
	return (text:gsub("\\", "/"):gsub("/+$", ""))
end

local function segmentMatches(glob: string, segment: string): boolean
	-- Escape Lua pattern characters, then turn the two glob wildcards into patterns.
	local escaped = glob:gsub("[%^%$%(%)%%%.%[%]%+%-]", "%%%0")
	-- `?` is a whole UTF-8 character: a lead byte followed by its continuation bytes.
	local pattern = "^" .. escaped:gsub("%*", ".*"):gsub("%?", "[\0-\127\194-\253][\128-\191]*") .. "$"
	return segment:find(pattern) ~= nil
end

local function split(s: string): { string }
	local out = {}
	for part in s:gmatch("[^/]+") do
		table.insert(out, part)
	end
	return out
end

-- Whether glob segments `globs[gi..]` match path segments `parts[pi..]`.
local function matchFrom(globs: { string }, gi: number, parts: { string }, pi: number): boolean
	if gi > #globs then
		return pi > #parts
	end
	if globs[gi] == "**" then
		for skip = pi, #parts + 1 do
			if matchFrom(globs, gi + 1, parts, skip) then
				return true
			end
		end
		return false
	end
	if pi > #parts or not segmentMatches(globs[gi], parts[pi]) then
		return false
	end
	return matchFrom(globs, gi + 1, parts, pi + 1)
end

local function globMatches(glob: string, absolute: string, relative: string): boolean
	-- A trailing slash names a directory.
	if glob:sub(-1) == "/" then
		glob ..= "**"
	end
	if glob:sub(1, 1) == "/" or glob:match("^%a:/") ~= nil then
		return matchFrom(split(glob), 1, split(absolute), 1)
	end
	glob = glob:gsub("^%./", "")
	local parts = split(relative)
	if not glob:find("/", 1, true) then
		return segmentMatches(glob, parts[#parts] or "")
	end
	return matchFrom(split(glob), 1, parts, 1)
end

--- Whether a rule returns no violations for this file: it is disabled (`enabled` in its options, else `enabledByDefault`,
--- which is true unless the rule says otherwise), or `ignoreFiles` names the file.
local function skipped(sourcepath: path.Path?, options: { [string]: unknown }, enabledByDefault: boolean?): boolean
	local enabled = if type(options) == "table" then options.enabled else nil
	if enabled == nil or type(enabled) ~= "boolean" then
		enabled = enabledByDefault ~= false
	end
	if not enabled then
		return true
	end
	local globs = if type(options) == "table" then options.ignoreFiles else nil
	if sourcepath == nil or type(globs) ~= "table" then
		return false
	end
	local absolute = path.format(sourcepath):gsub("\\", "/")
	local cwd = currentDirectory()
	local relative = if absolute:sub(1, #cwd + 1) == cwd .. "/" then absolute:sub(#cwd + 2) else absolute
	for _, glob in globs :: { unknown } do
		if type(glob) == "string" and globMatches(glob, absolute, relative) then
			return true
		end
	end
	return false
end

return table.freeze({ skipped = skipped, globMatches = globMatches })
