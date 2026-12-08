-- `tests/fixtures/smoke.luau` is a sample of code the rules should flag, so it is not itself a clean file.
return {
	lute = {
		lint = {
			rulepaths = { "src/rules", "src/optional_rules" },
			ignores = { "tests/fixtures/smoke.luau" },
		},
	},
}
