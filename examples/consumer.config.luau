-- Example `.config.luau` for a project that installs the package under ./Packages (for example with Rotriever):
--
--   [dev_dependencies]
--   RobloxApiLints = "0.1.0"
--
-- Then run `lute lint <paths>` from the directory containing this file.
return {
	lute = {
		lint = {
			rulepaths = { "./Packages/_Index/RobloxApiLints/RobloxApiLints/rules" },
			ruleconfigs = {
				restricted_security = { options = { context = "game" } },
				unknown_datatype_member = { options = { allow = {} } },
			},
		},
	},
}
