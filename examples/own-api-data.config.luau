-- Lint against a build's own API data instead of only the bundled release snapshot.
--
-- `docs` is a documentation.json (for example the one a PR builds), `dump` is a Full API dump,
-- `dump2` is a v2 API dump (enum items only; not enough on its own).
-- Everything any listed source knows is accepted, so a rule reports only what none of them know.
-- `bundled = true` adds the release snapshot shipped with this package. Paths are relative to
-- the directory you run `lute lint` from.
return {
	lute = {
		lint = {
			rulepaths = { "./Packages/_Index/RobloxApiLints/RobloxApiLints/rules" },
			globals = {
				robloxApiLints = {
					docs = "build/hotrod/documentation.json",
					bundled = true,
				},
			},
		},
	},
}
