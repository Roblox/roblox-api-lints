-- Example consumer config. Point `rulepaths` at this repo's src/rules.
return {
	lute = {
		lint = {
			rulepaths = { "./src/rules" },
			ruleconfigs = {
				restricted_security = { options = { context = "game" } },
				unknown_datatype_member = { options = { allow = {} } },
			},
		},
	},
}
