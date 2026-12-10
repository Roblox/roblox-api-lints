--!strict
local test = require("@std/test")

local assignToReadonly = require("@rules/assign_to_readonly")
local deprecatedApi = require("@rules/deprecated_api")
local preferCanonicalCase = require("@rules/prefer_canonical_case")

local helpers = require("@tests/helpers")
local DUMP = helpers.DUMP
local docsOnly = helpers.docsOnly
local config = helpers.config
local fixes = helpers.fixes
local violations = helpers.violations

test.suite("prefer_canonical_case", function(suite)
	local part = 'local p = Instance.new("Part")\n'

	suite:case("reports a lowercase member as info, with the capitalized name as the fix", function(assert)
		local found = violations(preferCanonicalCase, part .. "local a = p.anchored")
		assert.eq(#found, 1)
		assert.eq(found[1].severity, "info")
		assert.eq(found[1].suggestedfix.fix, "Anchored")
		assert.neq(string.find(found[1].message, "'anchored' works but is a nonstandard lowercase name", 1, true), nil)
	end)

	suite:case("covers methods and events", function(assert)
		-- `getChildren` and `getService` are listed in the dump as deprecated aliases, so deprecated_api owns them.
		local src = part .. "p:getAttribute('a')\nlocal t = p.touched\np:getFullName()"
		assert.eq(fixes(preferCanonicalCase, src), { "GetAttribute", "Touched", "GetFullName" })
	end)

	suite:case("is quiet about canonical names", function(assert)
		local src = part
			.. "p:GetFullName()\nlocal a = p.Anchored\nlocal runService = game:GetService('RunService')\nrunService.RenderStepped:Connect(f)"
		assert.eq(#violations(preferCanonicalCase, src), 0)
		assert.eq(#violations(preferCanonicalCase, src:gsub("RenderStepped", "renderStepped")), 1)
	end)

	suite:case("covers members read off game, workspace and script", function(assert)
		assert.eq(
			fixes(
				preferCanonicalCase,
				"local a = workspace.terrain\nlocal b = workspace.streamingEnabled\nlocal c = game.jobId"
			),
			{ "Terrain", "StreamingEnabled", "JobId" }
		)
	end)

	suite:case("does not rewrite to a canonical name that is itself deprecated", function(assert)
		assert.eq(#violations(preferCanonicalCase, "local a = workspace:findPartOnRay(r)"), 0)
	end)

	suite:case("does not keep a private list of datatype static spellings", function(assert)
		assert.eq(#violations(preferCanonicalCase, "local a = Vector3.fromAxis(x)"), 0)
		assert.eq(#violations(preferCanonicalCase, "local a = Vector3.fromAxis(x)", nil, docsOnly()), 0)
		assert.eq(
			#violations(preferCanonicalCase, "local a = Vector3.fromAxis(x)\nlocal b = Vector3.fromNormalId(y)"),
			0
		)
		assert.eq(
			#violations(
				preferCanonicalCase,
				"local a = Vector3.max(x, y)\nlocal b = Vector2.min(x, y)\nlocal c = BrickColor.random()"
			),
			0
		)
		assert.eq(#violations(preferCanonicalCase, "local Vector3 = {}\nlocal a = Vector3.fromAxis(x)"), 0)
	end)

	suite:case("leaves names the dump lists as deprecated aliases to deprecated_api", function(assert)
		local src = part .. "local a = p.archivable"
		assert.eq(#violations(preferCanonicalCase, src), 0)
		assert.eq(#violations(deprecatedApi, src), 1)
	end)

	suite:case("does not report names the engine does not tolerate", function(assert)
		assert.eq(#violations(preferCanonicalCase, part .. "local a = p.ANCHORED"), 0)
		assert.eq(#violations(preferCanonicalCase, part .. "local a = p.anchord"), 0)
	end)

	suite:case("leaves the names in a require path alone, they are modules, not members", function(assert)
		local src =
			"local a = require(script.capabilities)\nlocal b = require(script.Parent.getDescendants)\nlocal c = require(script.hasTag)"
		assert.eq(#violations(preferCanonicalCase, src), 0)
		-- Outside a require the same read is still reported.
		assert.eq(#violations(preferCanonicalCase, "local a = script.capabilities"), 1)
	end)

	suite:case("sees through a cast, parentheses and a bracket step in a require path", function(assert)
		local src =
			'local a = require(script.capabilities :: ModuleScript)\nlocal b = require((script.hasTag))\nlocal c = require(script.capabilities["child-module"])\nlocal d = require((script.Parent :: Instance).getDescendants)'
		assert.eq(#violations(preferCanonicalCase, src), 0)
	end)

	suite:case("works on configured data", function(assert)
		local src = part .. "local a = p.anchored"
		assert.eq(#violations(preferCanonicalCase, src, nil, config({ dump = DUMP })), 0)
		assert.eq(
			#violations(
				preferCanonicalCase,
				'local p = Instance.new("Part")\np:destroy()',
				nil,
				config({ dump = DUMP })
			),
			1
		)
	end)
end)

test.suite("lowercase names are read-only aliases", function(suite)
	local part = 'local p = Instance.new("Part")\n'

	suite:case("an assignment through a lowercase name is an error with a capitalizing fix", function(assert)
		local found = violations(preferCanonicalCase, part .. "p.anchored = true")
		assert.eq(#found, 1)
		assert.eq(found[1].severity, "error")
		assert.eq(found[1].suggestedfix.fix, "Anchored")
	end)

	suite:case("a compound assignment is an error too, and a read is still info", function(assert)
		assert.eq(violations(preferCanonicalCase, part .. "p.transparency += 0.1")[1].severity, "error")
		assert.eq(violations(preferCanonicalCase, part .. "local a = p.transparency")[1].severity, "info")
	end)

	suite:case("a lowercase write to a read-only property is left to assign_to_readonly", function(assert)
		local src = part .. 'p.className = "x"'
		assert.eq(#violations(preferCanonicalCase, src), 0)
		assert.eq(#violations(assignToReadonly, src), 1)
	end)

	suite:case("a dump-listed lowercase property is a real property and can be assigned", function(assert)
		assert.eq(#violations(preferCanonicalCase, part .. "p.archivable = false"), 0)
	end)
end)
