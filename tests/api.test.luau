--!strict
local api = require("@api")
local build = require("@api/build")
local fs = require("@std/fs")
local json = require("@std/json")
local parser = require("@std/syntax/parser")
local path = require("@std/path")
local test = require("@std/test")

local deprecatedApi = require("@rules/deprecated_api")
local dotMethodCall = require("@rules/dot_method_call")
local invalidClassName = require("@rules/invalid_class_name")
local assignToReadonly = require("@rules/assign_to_readonly")
local preferCanonicalCase = require("@rules/prefer_canonical_case")
local notScriptableMember = require("@rules/not_scriptable_member")
local unknownEnum = require("@rules/unknown_enum")
local unknownMember = require("@rules/unknown_member")
local wrongArgumentCount = require("@rules/wrong_argument_count")

type Rule = typeof(unknownEnum)

local FIXTURE = "tests/fixtures/mini-documentation.json"
local SOURCE = path.resolve("test.luau")

local function docsOnly(): { [string]: unknown }
	return { robloxApiLints = { docs = FIXTURE } }
end

local function messages(rule: Rule, src: string, globals: { [string]: unknown }?): { string }
	local out = {}
	for _, v in rule.lint(parser.parse(src).root, SOURCE, { globals = globals or {}, options = {} }) do
		table.insert(out, v.message)
	end
	return out
end

local function fixes(rule: Rule, src: string, globals: { [string]: unknown }?): { string }
	local out = {}
	for _, v in rule.lint(parser.parse(src).root, SOURCE, { globals = globals or {}, options = {} }) do
		table.insert(out, if v.suggestedfix then v.suggestedfix.fix else "<none>")
	end
	return out
end

test.suite("build from documentation only", function(suite)
	local data = build.build({ docs = json.deserialize(fs.readFileToString(FIXTURE)) })

	suite:case("does not claim to know class kinds", function(assert)
		assert.eq(data.classes.Part.kindUnknown, true)
	end)

	suite:case("reads inheritance, members and kinds", function(assert)
		assert.eq(data.classes.Part.super, "BasePart")
		assert.eq(data.classes.BasePart.members.Anchored.kind, "Property")
		assert.eq(data.classes.BasePart.members.ApplyImpulse.kind, "Function")
		assert.eq(data.classes.Instance.members.Changed.kind, "Event")
	end)

	suite:case("reads security and deprecation", function(assert)
		assert.eq(data.classes.Instance.members.PluginOnlyMethod.security, "PluginSecurity")
		assert.eq(data.classes.Instance.members.Name.security, nil)
		assert.eq(data.classes.Instance.members.OldProp.deprecated, true)
		assert.eq(data.classes.Instance.members.OldProp.deprecationMessage, "This property is deprecated.")
		assert.eq(data.classes.Message.deprecated, true)
		assert.eq(data.enums.Material.Old.deprecated, true)
	end)

	suite:case("follows class-valued properties and returns", function(assert)
		assert.eq(data.classes.Instance.members.Parent.valueClass, "Instance")
		assert.eq(data.classes.ServiceProvider.members.GetService.valueClass, "Instance")
		assert.eq(data.classes.Workspace.members.Gravity.valueClass, nil)
	end)

	suite:case("reads datatypes, libraries and globals", function(assert)
		assert.eq(data.datatypes.Vector3.static.new, true)
		assert.eq(data.datatypes.Vector3.instance.X, true)
		assert.eq(data.datatypes.Vector3.instance.zero, nil)
		assert.eq(data.libraries.task.wait, true)
		assert.eq(data.globals.game, true)
	end)

	suite:case("requires some input", function(assert)
		assert.throws(function()
			build.build({})
		end)
	end)
end)

test.suite("api.use", function(suite)
	suite:case("defaults to the bundled snapshot", function(assert)
		api.use({ globals = {} })
		assert.eq(api.kindsKnown("Players"), true)
		assert.neq(api.class("Players"), nil)
		assert.eq(api.class("Instance") ~= nil and api.class("Instance").members.FixtureOnlyMethod, nil)
	end)

	suite:case("switches to configured data and back", function(assert)
		api.use({ globals = docsOnly() })
		assert.eq(api.kindsKnown("Part"), false)
		assert.eq(api.version(), FIXTURE)
		assert.neq(api.findMember("Part", "FixtureOnlyMethod"), nil)
		assert.eq(api.isA("Part", "Instance"), true)

		api.use({ globals = {} })
		assert.eq(api.kindsKnown("Part"), true)
		assert.eq(api.findMember("Part", "FixtureOnlyMethod"), nil)
	end)

	suite:case("reports an unreadable file by name", function(assert)
		local ok, err = pcall(api.use, { globals = { robloxApiLints = { docs = "tests/fixtures/does-not-exist.json" } } })
		assert.eq(ok, false)
		assert.neq(string.find(tostring(err), "does-not-exist.json", 1, true), nil)
		api.use({ globals = {} })
	end)
end)

test.suite("rules on configured data", function(suite)
	suite:case("unknown_member uses the supplied classes", function(assert)
		local src = "local p = Instance.new('Part')\np:FixtureOnlyMethod()\np:Destory()"
		assert.eq(#messages(unknownMember, src), 2)
		assert.eq(fixes(unknownMember, src, docsOnly()), { "Destroy" })
	end)

	suite:case("unknown_enum uses the supplied enums", function(assert)
		local src = "local a = Enum.FixtureOnlyEnum.A\nlocal b = Enum.Material.Plastik"
		assert.eq(#messages(unknownEnum, src), 2)
		assert.eq(fixes(unknownEnum, src, docsOnly()), { "Plastic" })
	end)

	suite:case("invalid_class_name checks existence but not kinds without class kinds", function(assert)
		local src = [[
			local a = Instance.new("Prat")
			local b = Instance.new("BasePart")
			local c = game:GetService("Part")
		]]
		assert.eq(fixes(invalidClassName, src, docsOnly()), { "Part" })
		assert.eq(#messages(invalidClassName, src), 3)
	end)

	suite:case("members called on a service from GetService still resolve", function(assert)
		local src = 'local players = game:GetService("Players")\nplayers:Destory()'
		assert.eq(fixes(unknownMember, src, docsOnly()), { "Destroy" })
	end)

	suite:case("deprecated_api reads deprecations from the supplied data", function(assert)
		local fixtureOnly = "local p = Instance.new('Part')\nlocal s = p.OldProp\nlocal e = Enum.Material.Old"
		assert.eq(#messages(deprecatedApi, fixtureOnly, docsOnly()), 2)
		assert.eq(#messages(deprecatedApi, fixtureOnly), 0)
		assert.eq(#messages(deprecatedApi, "local m = Instance.new('Message')", docsOnly()), 1)
	end)
end)

local DUMP = "tests/fixtures/mini-dump.json"

local function config(fields: { [string]: unknown }): { [string]: unknown }
	return { robloxApiLints = fields }
end

test.suite("a Full API dump as the source", function(suite)
	suite:case("knows class kinds from the dump", function(assert)
		api.use({ globals = config({ dump = DUMP }) })
		assert.eq(api.kindsKnown("BasePart"), true)
		assert.eq(api.class("BasePart").notCreatable, true)
		assert.eq(api.class("Players").service, true)
		assert.neq(api.findMember("Part", "DumpOnlyMethod"), nil)
		api.use({ globals = {} })
	end)

	suite:case("rules report kinds from the dump", function(assert)
		local src = 'local a = Instance.new("BasePart")\nlocal b = game:GetService("Part")'
		assert.eq(#messages(invalidClassName, src, config({ dump = DUMP })), 2)
	end)

	suite:case("a dump and documentation together accept both", function(assert)
		local src = "local p = Instance.new('Part')\np:DumpOnlyMethod()\np:FixtureOnlyMethod()\np:Destory()"
		assert.eq(fixes(unknownMember, src, config({ dump = DUMP, docs = FIXTURE })), { "Destroy" })
	end)
end)

test.suite("merging with the bundled snapshot", function(suite)
	local both = config({ docs = FIXTURE, bundled = true })

	suite:case("accepts what either source knows", function(assert)
		api.use({ globals = both })
		assert.neq(api.findMember("Part", "FixtureOnlyMethod"), nil)
		assert.neq(api.findMember("Players", "GetPlayerByUserId"), nil)
		assert.neq(api.enum("FixtureOnlyEnum"), nil)
		assert.neq(api.enum("KeyCode"), nil)
		api.use({ globals = {} })
	end)

	suite:case("keeps class kinds the bundled snapshot knows", function(assert)
		api.use({ globals = both })
		assert.eq(api.kindsKnown("Players"), true)
		assert.eq(api.class("Players").service, true)
		assert.eq(api.class("BasePart").notCreatable, true)
		api.use({ globals = {} })
	end)

	suite:case("rules flag only what no source knows", function(assert)
		local src = "local p = Instance.new('Part')\np:FixtureOnlyMethod()\np:Destory()\nlocal e = Enum.KeyCode.E\nlocal n = Enum.FixtureOnlyEnum.A"
		assert.eq(fixes(unknownMember, src, both), { "Destroy" })
		assert.eq(#messages(unknownEnum, src, both), 0)
		assert.eq(#messages(invalidClassName, 'local a = Instance.new("BasePart")', both), 1)
	end)

	suite:case("a source with nothing to read is an error", function(assert)
		local ok, err = pcall(api.use, { globals = config({}) })
		assert.eq(ok, false)
		assert.neq(string.find(tostring(err), "at least one of", 1, true), nil)
		api.use({ globals = {} })
	end)
end)

test.suite("merging keeps what any source reports", function(suite)
	local function data(member: { [string]: unknown }, enumItem: { [string]: unknown }): any
		return {
			version = "v",
			classes = { X = { members = { m = member } } },
			enums = { E = { i = enumItem } },
			datatypes = {},
			libraries = {},
			globals = {},
			deprecatedGlobals = {},
		}
	end

	local plain = data({ kind = "Function" }, {})
	local deprecated = data({ kind = "Function", deprecated = true, deprecationMessage = "Use n." }, { deprecated = true })

	suite:case("a deprecation in a later source is kept", function(assert)
		local merged = build.merge({ plain, deprecated })
		assert.eq(merged.classes.X.members.m.deprecated, true)
		assert.eq(merged.classes.X.members.m.deprecationMessage, "Use n.")
		assert.eq(merged.enums.E.i.deprecated, true)
	end)

	suite:case("a deprecation in an earlier source is kept", function(assert)
		local merged = build.merge({ deprecated, plain })
		assert.eq(merged.classes.X.members.m.deprecated, true)
		assert.eq(merged.enums.E.i.deprecated, true)
	end)

	suite:case("the sources are not modified", function(assert)
		build.merge({ plain, deprecated })
		assert.eq(plain.classes.X.members.m.deprecated, nil)
		assert.eq(plain.enums.E.i.deprecated, nil)
	end)

	suite:case("the earlier source wins on security", function(assert)
		local locked = data({ kind = "Function", security = "PluginSecurity" }, {})
		assert.eq(build.merge({ plain, locked }).classes.X.members.m.security, nil)
		assert.eq(build.merge({ locked, plain }).classes.X.members.m.security, "PluginSecurity")
	end)
end)

local DUMP2 = "tests/fixtures/mini-dump2.json"

local function violations(rule: Rule, src: string, options: { [string]: unknown }?, globals: { [string]: unknown }?): { any }
	return rule.lint(parser.parse(src).root, SOURCE, { globals = globals or {}, options = options or {} })
end

test.suite("lowercase-first-letter member names", function(suite)
	suite:case("are accepted on members, as the engine does", function(assert)
		local src = [[
			local p = Instance.new("Part")
			local a = p.anchored
			p:getChildren()
			local g = workspace.gravity
		]]
		assert.eq(#messages(unknownMember, src), 0)
	end)

	suite:case("do not extend to other casings or typos", function(assert)
		assert.eq(#messages(unknownMember, 'local p = Instance.new("Part")\nlocal a = p.ANCHORED'), 1)
		assert.eq(#messages(unknownMember, 'local p = Instance.new("Part")\nlocal a = p.anChored'), 1)
		assert.eq(#messages(unknownMember, 'local p = Instance.new("Part")\nlocal a = p.anchord'), 1)
	end)

	suite:case("apply to datatype statics", function(assert)
		local unknownDatatypeMember = require("@rules/unknown_datatype_member")
		assert.eq(#messages(unknownDatatypeMember, "local v = Vector3.fromAxis(Enum.Axis.X)"), 0)
		assert.eq(#messages(unknownDatatypeMember, "local v = Vector3.nwe(1, 2, 3)"), 1)
	end)

	suite:case("still resolve the receiver of a lowercase GetService", function(assert)
		local src = 'local players = game:getService("Players")\nplayers:Destory()'
		assert.eq(fixes(unknownMember, src), { "Destroy" })
	end)

	suite:case("do not apply to enum items or class names", function(assert)
		assert.eq(#messages(unknownEnum, "local m = Enum.Material.plastic"), 1)
		assert.eq(#messages(invalidClassName, 'local p = Instance.new("part")'), 1)
	end)

	suite:case("are not deprecations, which prefer_canonical_case reports instead", function(assert)
		local src = 'local p = Instance.new("Part")\nlocal a = p.anchored'
		assert.eq(#violations(deprecatedApi, src), 0)
		assert.eq(#violations(preferCanonicalCase, src), 1)
	end)
end)

test.suite("enum items from the v2 dump", function(suite)
	suite:case("adds items and marks the deprecated ones", function(assert)
		local data = build.build({
			dump = json.deserialize(fs.readFileToString(DUMP)),
			dumpV2 = json.deserialize(fs.readFileToString(DUMP2)),
		})
		assert.eq(data.enums.Material.Plastic.deprecated, nil)
		assert.eq(data.enums.Material.Old.deprecated, true)
		assert.neq(data.enums.V2OnlyEnum.X, nil)
	end)

	suite:case("can be the only source", function(assert)
		local data = build.build({ dumpV2 = json.deserialize(fs.readFileToString(DUMP2)) })
		assert.eq(next(data.classes), nil)
		assert.eq(data.enums.Material.Old.deprecated, true)
	end)

	suite:case("are accepted by rules as deprecated", function(assert)
		local globals = config({ dump2 = DUMP2, bundled = true })
		local src = "local a = Enum.Material.Old\nlocal b = Enum.V2OnlyEnum.X"
		assert.eq(#messages(unknownEnum, src, globals), 0)
		assert.eq(#messages(deprecatedApi, src, globals), 1)
	end)

	suite:case("make the bundled snapshot accept real deprecated items", function(assert)
		local src = "local a = Enum.KeyCode.Unknown\nlocal b = Enum.RaycastFilterType.Blacklist"
		assert.eq(#messages(unknownEnum, src), 0)
		assert.eq(#messages(deprecatedApi, src), 2)
	end)
end)

test.suite("statics the engine has but the data does not list", function(suite)
	local unknownDatatypeMember = require("@rules/unknown_datatype_member")

	suite:case("accepts the lowercase min and max statics", function(assert)
		local src = "local a = Vector2.max(x, y)\nlocal b = Vector3.min(x, y)\nlocal c = Vector3.max(x, y)"
		assert.eq(#messages(unknownDatatypeMember, src), 0)
	end)

	suite:case("does not accept lowercase statics the engine lacks", function(assert)
		assert.eq(#messages(unknownDatatypeMember, "local a = Vector3.dot(x, y)\nlocal b = Vector2.lerp(x, y, 0.5)"), 2)
	end)

	suite:case("adds them to documentation-only data too", function(assert)
		local globals = config({ docs = FIXTURE })
		assert.eq(#messages(unknownDatatypeMember, "local a = Vector3.max(x, y)", globals), 0)
		assert.eq(#messages(unknownDatatypeMember, "local a = Vector3.dot(x, y)", globals), 1)
	end)
end)

local restrictedSecurity = require("@rules/restricted_security")

test.suite("lowercase names: the cases a review found", function(suite)
	suite:case("a member declared only in lowercase still resolves", function(assert)
		local src = 'local players = game:GetService("Players")\nlocal p = players:playerFromCharacter(c)\np:Destory()'
		assert.eq(fixes(unknownMember, src), { "Destroy" })
	end)

	suite:case("GetPropertyChangedSignal: the method name may be lowercase, the property string may not", function(assert)
		local part = 'local p = Instance.new("Part")\n'
		assert.eq(fixes(unknownMember, part .. 'p:getPropertyChangedSignal("Colr")'), { "Color" })
		assert.eq(#messages(unknownMember, part .. 'p:GetPropertyChangedSignal("anchored")'), 1)
		assert.eq(#messages(unknownMember, part .. 'p:getPropertyChangedSignal("Anchored")'), 0)
	end)

	suite:case("invalid_class_name sees through a lowercase method but keeps class names strict", function(assert)
		assert.eq(#messages(invalidClassName, 'local a = game:getService("Part")'), 1)
		assert.eq(#messages(invalidClassName, 'local a = game:getService("players")'), 1)
		assert.eq(#messages(invalidClassName, 'local a = workspace:isA("Modle")'), 1)
		assert.eq(#messages(invalidClassName, 'local a = workspace:isA("Model")'), 0)
	end)

	suite:case("a member declared on a descendant is found for a non-exact receiver", function(assert)
		assert.eq(#messages(unknownMember, "local function f(i: Instance) i:isFocused() end"), 0)
		assert.eq(#messages(unknownMember, "local function f(i: Instance) i:ISFOCUSED() end"), 1)
	end)

	suite:case("datatype statics are an explicit list, not a rule", function(assert)
		local unknownDatatypeMember = require("@rules/unknown_datatype_member")
		assert.eq(#messages(unknownDatatypeMember, "local a = Vector3.fromNormalId(x)\nlocal b = BrickColor.random()"), 0)
		assert.eq(#messages(unknownDatatypeMember, "local a = CFrame.angles(0, 0, 0)\nlocal b = BrickColor.red()"), 2)
	end)

	suite:case("deprecated_api sees a deprecated class through a lowercase getService", function(assert)
		local function classFindings(src: string): number
			local n = 0
			for _, m in messages(deprecatedApi, src) do
				if string.find(m, "Class JointsService", 1, true) then
					n += 1
				end
			end
			return n
		end
		-- `getService` is also listed as a deprecated member, so the lowercase form has a second finding.
		assert.eq(classFindings('local a = game:getService("JointsService")'), 1)
		assert.eq(classFindings('local a = game:GetService("JointsService")'), 1)
	end)

	suite:case("messages and links name the real member, not the alias", function(assert)
		-- `OldProp` has no lowercase entry in the fixture, so `oldProp` is found only through the rule.
		local deprecated = messages(deprecatedApi, "local p = Instance.new('Part')\nlocal s = p.oldProp", docsOnly())
		assert.eq(#deprecated, 1)
		assert.neq(string.find(deprecated[1], "Instance.OldProp is deprecated", 1, true), nil)
		assert.eq(string.find(deprecated[1], "oldProp", 1, true), nil)

		local security = messages(restrictedSecurity, 'local s = game:GetService("StudioService"):getUserId()')
		assert.eq(#security, 1)
		assert.neq(string.find(security[1], "StudioService.GetUserId requires", 1, true), nil)
	end)

	suite:case("prefer_canonical_case yields to a preferred name so two fixes never share a token", function(assert)
		local src = "local p = Instance.new('Part')\np:oldName()"
		local found = violations(deprecatedApi, src, nil, config({ dump = DUMP }))
		assert.eq(#found, 1)
		assert.eq(found[1].suggestedfix.fix, "NewName")
		assert.neq(string.find(found[1].message, "Instance.OldName is deprecated", 1, true), nil)
		assert.eq(#violations(preferCanonicalCase, src, nil, config({ dump = DUMP })), 0)
	end)
end)

test.suite("enum suggestions and v2 items: the cases a review found", function(suite)
	suite:case("never suggest an item name that is not a valid identifier", function(assert)
		assert.eq(fixes(unknownEnum, "local m = Enum.Material.Corroded_Metal"), { "CorrodedMetal" })
	end)

	suite:case("a v2 dump alone is rejected, since it has no classes", function(assert)
		local ok, err = pcall(api.use, { globals = config({ dump2 = DUMP2 }) })
		assert.eq(ok, false)
		assert.neq(string.find(tostring(err), "dump2 only adds enum items", 1, true), nil)
		api.use({ globals = {} })
	end)

	suite:case("v2 promotes an item the v1 dump has to deprecated", function(assert)
		local data = build.build({
			dump = json.deserialize(fs.readFileToString(DUMP)),
			dumpV2 = { enums = { { name = "Material", items = { Plastic = 256 }, deprecatedItems = { "Plastic" } } } },
		})
		assert.eq(data.enums.Material.Plastic.deprecated, true)
	end)

	suite:case("v2 deprecated items carry the documentation's message", function(assert)
		local docs = { classes = {}, enums = { Material = { items = { { name = "Old", deprecation_message = "Old is gone. Use Plastic." } } } } }
		local data = build.build({
			dump = json.deserialize(fs.readFileToString(DUMP)),
			docs = docs,
			dumpV2 = json.deserialize(fs.readFileToString(DUMP2)),
		})
		assert.eq(data.enums.Material.Old.deprecationMessage, "Old is gone.")
	end)
end)

test.suite("merging fills every field a source can leave out", function(suite)
	local function data(cls: any, item: any): any
		return { version = "v", classes = { X = cls }, enums = { E = { i = item } }, datatypes = {}, libraries = {}, globals = {}, deprecatedGlobals = {} }
	end
	local bare = data({ members = { m = { kind = "Property" } } }, {})
	local rich = data({
		super = "Base",
		deprecated = true,
		deprecationMessage = "Gone.",
		members = { m = { kind = "Property", preferred = "N", valueClass = "Player", notScriptable = true, readOnly = true } },
	}, { deprecated = true, deprecationMessage = "Item gone." })

	suite:case("class, member and enum item fields come from a later source", function(assert)
		local merged = build.merge({ bare, rich })
		assert.eq(merged.classes.X.super, "Base")
		assert.eq(merged.classes.X.deprecated, true)
		assert.eq(merged.classes.X.deprecationMessage, "Gone.")
		local m = merged.classes.X.members.m
		assert.eq(m.preferred, "N")
		assert.eq(m.valueClass, "Player")
		assert.eq(m.notScriptable, true)
		assert.eq(m.readOnly, true)
		assert.eq(merged.enums.E.i.deprecationMessage, "Item gone.")
	end)

	suite:case("the sources are left as they were", function(assert)
		build.merge({ bare, rich })
		assert.eq(bare.classes.X.deprecated, nil)
		assert.eq(bare.classes.X.members.m.preferred, nil)
		assert.eq(bare.enums.E.i.deprecationMessage, nil)
	end)
end)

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
		local src = part .. "p:GetFullName()\nlocal a = p.Anchored\nlocal runService = game:GetService('RunService')\nrunService.RenderStepped:Connect(f)"
		assert.eq(#violations(preferCanonicalCase, src), 0)
		assert.eq(#violations(preferCanonicalCase, src:gsub("RenderStepped", "renderStepped")), 1)
	end)

	suite:case("covers members read off game, workspace and script", function(assert)
		assert.eq(fixes(preferCanonicalCase, "local a = workspace.terrain\nlocal b = workspace.streamingEnabled\nlocal c = game.jobId"), { "Terrain", "StreamingEnabled", "JobId" })
	end)

	suite:case("does not rewrite to a canonical name that is itself deprecated", function(assert)
		assert.eq(#violations(preferCanonicalCase, "local a = workspace:findPartOnRay(r)"), 0)
	end)

	suite:case("offers a static fix only when the configured data lists the new name", function(assert)
		local src = "local a = Vector3.fromAxis(x)"
		assert.eq(#violations(preferCanonicalCase, src), 1)
		-- The mini docs list no `FromAxis`, so the fix would be an unknown member.
		assert.eq(#violations(preferCanonicalCase, src, nil, docsOnly()), 0)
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

	suite:case("covers the datatype statics that have an older lowercase name", function(assert)
		local found = violations(preferCanonicalCase, "local a = Vector3.fromAxis(x)\nlocal b = Vector3.fromNormalId(y)")
		assert.eq(#found, 2)
		assert.eq(found[1].suggestedfix.fix, "FromAxis")
		assert.eq(found[2].suggestedfix.fix, "FromNormalId")
	end)

	suite:case("does not report lowercase statics that have no canonical twin", function(assert)
		-- `Vector2.Max(a, b)` fails in the engine, so `max` is the only name there is.
		assert.eq(#violations(preferCanonicalCase, "local a = Vector3.max(x, y)\nlocal b = Vector2.min(x, y)\nlocal c = BrickColor.random()"), 0)
	end)

	suite:case("ignores a local that shadows a datatype", function(assert)
		assert.eq(#violations(preferCanonicalCase, "local Vector3 = {}\nlocal a = Vector3.fromAxis(x)"), 0)
	end)

	suite:case("works on configured data", function(assert)
		local src = part .. "local a = p.anchored"
		assert.eq(#violations(preferCanonicalCase, src, nil, config({ dump = DUMP })), 0)
		assert.eq(#violations(preferCanonicalCase, 'local p = Instance.new("Part")\np:destroy()', nil, config({ dump = DUMP })), 1)
	end)
end)

test.suite("assign_to_readonly", function(suite)
	local part = 'local p = Instance.new("Part")\n'

	suite:case("reports an assignment to a read-only property", function(assert)
		local found = violations(assignToReadonly, part .. 'p.ClassName = "Foo"')
		assert.eq(#found, 1)
		assert.eq(found[1].severity, "error")
		assert.neq(string.find(found[1].message, "Object.ClassName is read-only", 1, true), nil)
	end)

	suite:case("covers compound assignment and the lowercase spelling", function(assert)
		assert.eq(#violations(assignToReadonly, part .. 'p.className ..= "x"'), 1)
	end)

	suite:case("allows reads and writable properties", function(assert)
		assert.eq(#violations(assignToReadonly, part .. "local c = p.ClassName\np.Anchored = true\np.Name = 'x'"), 0)
	end)

	suite:case("does not report a receiver it cannot resolve", function(assert)
		assert.eq(#violations(assignToReadonly, "local t = {}\nt.ClassName = 'x'"), 0)
	end)
end)

test.suite("not_scriptable_member", function(suite)
	suite:case("reports a member the dump marks NotScriptable", function(assert)
		local found = violations(notScriptableMember, 'local h = Instance.new("Accessory")\nlocal s = h.BackendAccoutrementState')
		assert.eq(#found, 1)
		assert.eq(found[1].severity, "error")
		assert.neq(string.find(found[1].message, "Accoutrement.BackendAccoutrementState is not scriptable", 1, true), nil)
	end)

	suite:case("allows scriptable members", function(assert)
		assert.eq(#violations(notScriptableMember, 'local h = Instance.new("Accessory")\nlocal s = h.AccessoryType'), 0)
	end)
end)

test.suite("deprecated globals", function(suite)
	suite:case("reports wait, spawn and delay with the docs' replacement", function(assert)
		local found = violations(deprecatedApi, "wait(1)\nspawn(f)\ndelay(1, f)")
		assert.eq(#found, 3)
		assert.neq(string.find(found[1].message, "task.wait()", 1, true), nil)
	end)

	suite:case("is quiet about task.wait and a local named wait", function(assert)
		assert.eq(#violations(deprecatedApi, "task.wait(1)\nlocal wait = function() end\nwait()"), 0)
	end)

	suite:case("is quiet without documentation data", function(assert)
		assert.eq(#violations(deprecatedApi, "wait(1)", nil, config({ dump = DUMP })), 0)
	end)
end)

test.suite("receiver resolution", function(suite)
	suite:case("ignores an annotation that names a type the file declares", function(assert)
		-- StyleRule is also an engine class, but here it is the file's own table type.
		local src = "type StyleRule = { attributes: { number }? }\nlocal function f(rule: StyleRule)\n\tlocal a = rule.attributes\nend"
		assert.eq(#violations(notScriptableMember, src), 0)
		assert.eq(#violations(preferCanonicalCase, src), 0)
	end)

	suite:case("still resolves an annotation that names an engine class", function(assert)
		assert.eq(#violations(preferCanonicalCase, "local function f(p: Part)\n\tlocal a = p.anchored\nend"), 1)
	end)
end)

test.suite("dot_method_call", function(suite)
	local part = 'local p = Instance.new("Part")\n'

	suite:case("reports a method called with a dot and no arguments, fixed to a colon", function(assert)
		local found = violations(dotMethodCall, part .. "p.Destroy()")
		assert.eq(#found, 1)
		assert.eq(found[1].severity, "error")
		assert.eq(found[1].suggestedfix.fix, ":")
	end)

	suite:case("reports a first argument that cannot be the instance", function(assert)
		local src = part .. 'p.FindFirstChild("x")\np.IsA(5)\nworkspace.Raycast(Vector3.zero, Vector3.one)\np.FindFirstChild(nil)\np.GetPropertyChangedSignal({})'
		assert.eq(#violations(dotMethodCall, src), 5)
	end)

	suite:case("accepts the receiver passed as self, and leaves an ambiguous first argument alone", function(assert)
		local src = part .. 'local q = p:Clone()\np.FindFirstChild(p, "x")\np.IsDescendantOf(q, p)'
		assert.eq(#violations(dotMethodCall, src), 0)
	end)

	suite:case("does not touch a colon call, a property or a signal", function(assert)
		local src = part .. "p:Destroy()\nlocal n = p.Name\nlocal s = p.Changed\nlocal t = {}\nt.Destroy()"
		assert.eq(#violations(dotMethodCall, src), 0)
	end)

	suite:case("covers the lowercase alias", function(assert)
		assert.eq(#violations(dotMethodCall, part .. "p.destroy()"), 1)
	end)
end)

test.suite("wrong_argument_count", function(suite)
	local part = 'local p = Instance.new("Part")\n'

	suite:case("reports a call with too few arguments as an error", function(assert)
		local found = violations(wrongArgumentCount, part .. "p:FindFirstChild()")
		assert.eq(#found, 1)
		assert.eq(found[1].severity, "error")
		assert.neq(string.find(found[1].message, "Instance:FindFirstChild needs at least 1 argument, but is called with 0", 1, true), nil)
	end)

	suite:case("reports extra arguments as a warning when asked to", function(assert)
		local found = violations(wrongArgumentCount, part .. "p:GetChildren(true)", { reportExtra = true })
		assert.eq(#found, 1)
		assert.eq(found[1].severity, "warning")
	end)

	suite:case("ignores extra arguments by default", function(assert)
		assert.eq(#violations(wrongArgumentCount, part .. "p:GetChildren(true)"), 0)
	end)

	suite:case("accepts omitted defaults and Variant values", function(assert)
		local src = part .. "p:FindFirstChild('a')\np:FindFirstChild('a', true)\np:SetAttribute('a')\np:GetChildren()"
		assert.eq(#violations(wrongArgumentCount, src), 0)
	end)

	suite:case("counts through the lowercase alias", function(assert)
		assert.eq(#violations(wrongArgumentCount, part .. "p:findFirstChild()"), 1)
	end)

	suite:case("skips a call whose last argument may supply several values", function(assert)
		assert.eq(#violations(wrongArgumentCount, part .. "p:FindFirstChild(...)\nlocal function f(g) return p:FindFirstChild(g()) end"), 0)
	end)

	suite:case("only checks method calls on a resolved receiver", function(assert)
		assert.eq(#violations(wrongArgumentCount, "local t = {}\nt:FindFirstChild()\nlocal f = Instance.FindFirstChild\nf()"), 0)
	end)

	suite:case("has nothing to report without a dump", function(assert)
		assert.eq(#violations(wrongArgumentCount, 'local p = Instance.new("Part")\np:FindFirstChild()', nil, docsOnly()), 0)
	end)

	suite:case("uses the dump's parameters when one is configured", function(assert)
		-- The mini dump's Instance:OldName takes no parameters.
		assert.eq(#violations(wrongArgumentCount, 'local p = Instance.new("Part")\np:OldName(1)', { reportExtra = true }, config({ dump = DUMP })), 1)
	end)
end)

test.suite("wrong_argument_count and hand-parsed functions", function(suite)
	suite:case("does not check a CustomLuaState function, whose dump parameters understate what it accepts", function(assert)
		-- WaitForChild lists `timeOut` with no default, but WaitForChild("a") works.
		assert.eq(#violations(wrongArgumentCount, 'local p = Instance.new("Part")\np:WaitForChild("a")'), 0)
	end)
end)

local function dumpWith(members: { any }): any
	return { Classes = { { Name = "C", Superclass = "<<<ROOT>>>", Tags = {}, Members = members } }, Enums = {} }
end

local function fn(fnName: string, params: { any }, tags: { string }?): any
	return { MemberType = "Function", Name = fnName, Tags = tags or {}, Parameters = params }
end

local function param(paramName: string, typeName: string, default: string?): any
	return { Name = paramName, Type = { Category = "Primitive", Name = typeName }, Default = default }
end

test.suite("argument ranges from a dump's parameter lists", function(suite)
	local data = build.build({
		dump = dumpWith({
			fn("Defaulted", { param("a", "string"), param("b", "bool", "false") }),
			fn("Variadic", { param("a", "string"), param("b", "Variant") }),
			fn("Nilable", { param("a", "string"), param("b", "Dictionary?") }),
			fn("Spread", { param("a", "string"), param("rest", "Tuple") }),
			fn("RequiredAfterOptional", { param("a", "bool", "false"), param("b", "string") }),
			fn("HandParsed", { param("a", "string"), param("b", "double") }, { "CustomLuaState" }),
			fn("NoParameters", {}),
		}),
	})
	local members = data.classes.C.members

	suite:case("a default makes a parameter optional", function(assert)
		assert.eq({ members.Defaulted.minArgs, members.Defaulted.maxArgs }, { 1, 2 })
	end)

	suite:case("Variant and T? may be omitted", function(assert)
		assert.eq({ members.Variadic.minArgs, members.Variadic.maxArgs }, { 1, 2 })
		assert.eq({ members.Nilable.minArgs, members.Nilable.maxArgs }, { 1, 2 })
	end)

	suite:case("a Tuple makes the maximum unbounded", function(assert)
		assert.eq(members.Spread.minArgs, 1)
		assert.eq(members.Spread.maxArgs, nil)
	end)

	suite:case("a required parameter after an omittable one still counts everything before it", function(assert)
		assert.eq(members.RequiredAfterOptional.minArgs, 2)
	end)

	suite:case("a CustomLuaState function is marked unchecked and has no counts", function(assert)
		assert.eq(members.HandParsed.argsUnchecked, true)
		assert.eq(members.HandParsed.minArgs, nil)
	end)

	suite:case("a function without parameters takes none", function(assert)
		assert.eq({ members.NoParameters.minArgs, members.NoParameters.maxArgs }, { 0, 0 })
	end)
end)

test.suite("merging argument ranges", function(suite)
	local function member(source: any, fnName: string): any
		return source.classes.C.members[fnName]
	end

	suite:case("keeps the widest range any source accepts", function(assert)
		local older = build.build({ dump = dumpWith({ fn("F", { param("a", "string"), param("b", "string") }) }) })
		local newer = build.build({ dump = dumpWith({ fn("F", { param("a", "string"), param("b", "string", "x") }) }) })
		local merged = member(build.merge({ older, newer }), "F")
		assert.eq({ merged.minArgs, merged.maxArgs }, { 1, 2 })
		local reversed = member(build.merge({ newer, older }), "F")
		assert.eq({ reversed.minArgs, reversed.maxArgs }, { 1, 2 })
	end)

	suite:case("an unbounded maximum stays unbounded", function(assert)
		local bounded = build.build({ dump = dumpWith({ fn("F", { param("a", "string") }) }) })
		local spread = build.build({ dump = dumpWith({ fn("F", { param("a", "string"), param("r", "Tuple") }) }) })
		assert.eq(member(build.merge({ bounded, spread }), "F").maxArgs, nil)
	end)

	suite:case("a hand-parsed function cannot be filled in by another source", function(assert)
		local custom = build.build({ dump = dumpWith({ fn("F", { param("a", "string"), param("b", "double") }, { "CustomLuaState" }) }) })
		local plain = build.build({ dump = dumpWith({ fn("F", { param("a", "string"), param("b", "double") }) }) })
		for _, merged in { build.merge({ custom, plain }), build.merge({ plain, custom }) } do
			assert.eq(member(merged, "F").argsUnchecked, true)
			assert.eq(member(merged, "F").minArgs, nil)
		end
	end)
end)

test.suite("wrong_argument_count on receivers and trailing values", function(suite)
	suite:case("a lower-bound receiver is skipped when a subclass declares the method unchecked", function(assert)
		-- CollectionService:AddTag is CustomLuaState; Instance:AddTag is 1..1.
		assert.eq(#violations(wrongArgumentCount, 'local function f(i: Instance)\n\ti:AddTag(1, "t")\nend', { reportExtra = true }), 0)
	end)

	suite:case("a lower-bound receiver is still checked when every declaration rejects the call", function(assert)
		assert.eq(#violations(wrongArgumentCount, "local function f(i: Instance)\n\ti:FindFirstChild()\nend"), 1)
	end)

	suite:case("a method declared only on subclasses is checked against all of them", function(assert)
		assert.eq(#violations(wrongArgumentCount, "local function f(i: Instance)\n\ti:PivotTo()\nend"), 1)
	end)

	suite:case("a trailing call exempts the too-few check but not the extra check", function(assert)
		local part = 'local p = Instance.new("Part")\n'
		assert.eq(#violations(wrongArgumentCount, part .. "p:FindFirstChild(f())\np:FindFirstChild(...)"), 0)
		assert.eq(#violations(wrongArgumentCount, part .. "p:GetChildren(1, f())", { reportExtra = true }), 1)
		assert.eq(#violations(wrongArgumentCount, part .. "p:GetChildren(f())", { reportExtra = true }), 0)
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

test.suite("NotScriptable lowercase serialization entries", function(suite)
	local part = 'local p = Instance.new("Part")\n'

	suite:case("reading `size` is not reported as unscriptable; it is the lowercase alias of Size", function(assert)
		assert.eq(#violations(notScriptableMember, part .. "local s = p.size"), 0)
		local found = violations(preferCanonicalCase, part .. "local s = p.size")
		assert.eq(#found, 1)
		assert.eq(found[1].suggestedfix.fix, "Size")
	end)

	suite:case("writing `size` is an error that suggests Size", function(assert)
		local found = violations(preferCanonicalCase, part .. "p.size += Vector3.new(1, 1, 1)")
		assert.eq(#found, 1)
		assert.eq(found[1].severity, "error")
		assert.eq(violations(notScriptableMember, part .. "p.size = Vector3.one")[1], nil)
	end)

	suite:case("a member that is NotScriptable under its only name is still reported", function(assert)
		local src = 'local h = Instance.new("Accessory")\nlocal s = h.BackendAccoutrementState'
		assert.eq(#violations(notScriptableMember, src), 1)
	end)
end)

test.suite("one report per token", function(suite)
	suite:case("not_scriptable_member and assign_to_readonly do not both report", function(assert)
		-- PortalInvalidReason is NotScriptable and ReadOnly.
		local src = "local function f(a: AdPortal)\n\ta.PortalInvalidReason = 1\nend"
		assert.eq(#violations(notScriptableMember, src), 1)
		assert.eq(#violations(assignToReadonly, src), 0)
	end)

	suite:case("restricted_security leaves unscriptable and read-only writes to the other rules", function(assert)
		local restrictedSecurity = require("@rules/restricted_security")
		local src = "local function f(a: AdPortal)\n\ta.PortalInvalidReason = 1\n\ta.PortalVersion = 2\nend"
		assert.eq(#violations(restrictedSecurity, src), 0)
		assert.eq(#violations(assignToReadonly, src), 1)
	end)
end)

test.suite("deprecated globals from configured docs", function(suite)
	suite:case("are read from a docs-only config, with the page they are documented on", function(assert)
		local found = violations(deprecatedApi, "wait(1)", nil, docsOnly())
		assert.eq(#found, 1)
		assert.neq(string.find(found[1].message, "task.wait()", 1, true), nil)
		assert.eq(found[1].target, "https://create.roblox.com/docs/reference/engine/globals/RobloxGlobals#wait")
	end)

	suite:case("include library functions under their qualified name", function(assert)
		local found = violations(deprecatedApi, "local n = table.getn(t)", nil, docsOnly())
		assert.eq(#found, 1)
		assert.eq(found[1].target, "https://create.roblox.com/docs/reference/engine/libraries/table")
		assert.eq(#violations(deprecatedApi, "local n = table.insert(t, 1)", nil, docsOnly()), 0)
	end)

	suite:case("survive merging with a dump", function(assert)
		local merged = { robloxApiLints = { docs = FIXTURE, dump = DUMP } }
		assert.eq(#violations(deprecatedApi, "wait(1)\nlocal n = table.getn(t)", nil, merged), 2)
	end)

	suite:case("link a Luau global to the Luau page", function(assert)
		local found = violations(deprecatedApi, "getfenv(1)")
		assert.eq(found[1].target, "https://create.roblox.com/docs/reference/engine/globals/LuaGlobals#getfenv")
	end)
end)

test.suite("dot_method_call review fixes", function(suite)
	local part = 'local p = Instance.new("Part")\n'

	suite:case("an Instance created in the argument could be the explicit self", function(assert)
		local src = 'workspace.FindFirstChild(Instance.new("Folder"), "x")\ngame.Destroy(Instance.new("Part"))\nlocal a = workspace.FindFirstChild(Instance.new("Model").PrimaryPart, "x")'
		assert.eq(#violations(dotMethodCall, src), 0)
	end)

	suite:case("an InstanceHandle unwraps to an Instance that could be the explicit self", function(assert)
		assert.eq(#violations(dotMethodCall, "workspace.FindFirstChild(InstanceHandle.new(x):Get(), 'y')"), 0)
	end)

	suite:case("a Vector3 or Enum value is still never the instance", function(assert)
		assert.eq(#violations(dotMethodCall, "workspace.Raycast(Vector3.new(0, 1, 0), Vector3.one)\nworkspace.Raycast(Enum.Material.Plastic)"), 2)
	end)

	suite:case("parentheses and casts do not hide a literal first argument", function(assert)
		local src = part .. 'p.FindFirstChild(("x"))\np.IsA("Part" :: string)\nworkspace.Raycast((Vector3.zero), d)'
		assert.eq(#violations(dotMethodCall, src), 3)
	end)

	suite:case("a lower-bound receiver is checked against methods its subclasses declare", function(assert)
		assert.eq(#violations(dotMethodCall, "local function f(p: BasePart)\n\tp.ApplyImpulse(Vector3.one)\nend"), 1)
		assert.eq(#violations(dotMethodCall, "local function f(i: Instance)\n\ti.PivotTo(CFrame.identity)\nend"), 1)
	end)

	suite:case("a name that is a property on some subclass is left alone", function(assert)
		-- `Value` is a property of the *Value classes and is not a method anywhere.
		assert.eq(#violations(dotMethodCall, "local function f(i: Instance)\n\ti.Value(1)\nend"), 0)
	end)
end)

test.suite("unlisted datatype statics", function(suite)
	local unknownDatatypeMember = require("@rules/unknown_datatype_member")

	suite:case("CatalogSearchParams.new exists although the docs list no constructor", function(assert)
		assert.eq(#violations(unknownDatatypeMember, "local p = CatalogSearchParams.new()"), 0)
		assert.eq(#violations(unknownDatatypeMember, "local p = CatalogSearchParams.nwe()"), 1)
	end)
end)
