--!strict
-- The `enabled` option every rule accepts, checked by the one `skipped` call each rule makes first.
--
-- `enabled`: `false` turns the rule off and `true` turns it on, whatever the rule's default. Most rules are on by
-- default; a rule that is too noisy for that passes `false` as `skipped`'s third argument, so it reports only where
-- a project asks (`options = { enabled = true }`). lute's own `off = true` still turns any rule off.
--
--   ruleconfigs = { wait_for_child_no_timeout = { options = { enabled = true } } }
--
-- There is no option for skipping files: lute lint has one per rule, `ruleconfigs = { deprecated_api = { ignores = {
-- "legacy/**", "Instance-Remove1.lua" } } }`, which skips the rule before it runs.

local path = require("@std/path")

--- Whether a rule returns no violations: `enabled` in its options, else `enabledByDefault`, which is true unless the
--- rule says otherwise. `sourcepath` is not used; it stays so a rule's call keeps its shape.
local function skipped(sourcepath: path.Path?, options: { [string]: unknown }, enabledByDefault: boolean?): boolean
	local enabled = if type(options) == "table" then options.enabled else nil
	if type(enabled) ~= "boolean" then
		enabled = enabledByDefault ~= false
	end
	return not enabled
end

return table.freeze({ skipped = skipped })
