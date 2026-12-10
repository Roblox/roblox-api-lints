return {
	registry = "https://apis.simulprod.com/luau-package-manager",
	package = {
		name = "RobloxApiLints",
		version = "0.6.0",
		content_root = "src",
		files = {
			"*",
			"!*.test.luau",
		},
		metadata = {
			authors = { "BitwiseAndrea <afletcher@roblox.com>" },
			description = "Lute lint rules that check Luau against the Roblox engine API.",
			repository = "https://github.com/Roblox/roblox-api-lints",
			keywords = { "lint", "lute", "roblox", "api" },
		},
		dependencies = {},
		dev_dependencies = {},
	},
}
