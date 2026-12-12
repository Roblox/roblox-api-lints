--!strict
local test = require("@std/test")
local build = require("@api/build")
local fs = require("@std/fs")
local json = require("@std/json")

local deprecatedApi = require("@rules/deprecated_api")
local unknownEnum = require("@rules/unknown_enum")

local helpers = require("./helpers")
local FIXTURE = helpers.FIXTURE
local DUMP = helpers.DUMP
local DUMP2 = helpers.DUMP2
local config = helpers.config
local messages = helpers.messages
local dumpWith = helpers.dumpWith
local fn = helpers.fn
local param = helpers.param

test.suite("build from documentation only", function(suite)
	local data = build.build({ docs = json.deserialize(fs.readFileToString(FIXTURE)) })

	suite:case("does not claim to know class kinds", function(assert)
		assert.eq(data.classes.Part.kindUnknown, true)
	end)

	suite:case("reads inheritance, members and kinds", function(assert)
		assert.eq(data.classes.Part.super, "BasePart")
		assert.eq(data.classes.BasePart.members.Anchored.kind, "Property")
		assert.eq(data.classes.BasePart.members.ApplyImpulse.kind, "Function")
		assert.eq(data.classes.Instance.super, "Object")
		assert.eq(data.classes.Object.members.Changed.kind, "Event")
		assert.eq(data.classes.Instance.members.Changed, nil)
	end)

	suite:case("reads security and deprecation", function(assert)
		assert.eq(data.classes.Instance.members.PluginOnlyMethod.security, "PluginSecurity")
		assert.eq(data.classes.Instance.members.Name.security, nil)
		assert.eq(data.classes.Instance.members.OldProp.deprecated, true)
		assert.eq(data.classes.Instance.members.OldProp.deprecationMessage, "This property is deprecated.")
		assert.eq(data.classes.Message.deprecated, true)
		assert.eq(data.enums.Material.Old.deprecated, true)
		assert.eq(data.enums.Material.Plastic.value, 256)
		assert.eq(data.enums.Material.Old.value, 1)
	end)

	suite:case("follows class-valued properties and returns", function(assert)
		assert.eq(data.classes.Instance.members.Parent.valueClass, "Instance")
		assert.eq(data.classes.ServiceProvider.members.GetService.valueClass, "Instance")
		assert.eq(data.classes.Workspace.members.Gravity.valueClass, nil)
	end)

	suite:case("reads datatypes, libraries and globals", function(assert)
		assert.eq(data.datatypes.Vector3.static.new, build.StaticKind.Constructor)
		assert.eq(data.datatypes.Vector3.instance.X, true)
		assert.eq(data.datatypes.Vector3.instance.zero, nil)
		assert.eq(data.datatypes.Vector3.returns.new, true)
		assert.eq(data.datatypes.Vector3.returns.clamp, true)
		assert.eq(data.datatypes.Vector3.static.max, nil)
		assert.eq(data.datatypes.Vector3.returns.max, nil)
		assert.eq(data.datatypes.Vector3.returns.drop, nil)
		assert.eq(data.datatypes.Vector3.static.drop, build.StaticKind.Function)
		assert.eq(data.datatypes.Vector3.returns.zero, nil)
		assert.eq(data.datatypes.Vector3.static.zero, build.StaticKind.Constant)
		assert.eq(data.datatypes.Vector3.instance.zero, nil)
		assert.eq(data.libraries.task.members.wait, true)
		assert.eq(data.libraries.math.members.pi, true)
		assert.eq(data.libraries.math.members.abs, true)
		assert.eq(data.libraries.math.properties.pi, true)
		assert.eq(data.libraries.math.properties.abs, nil)
		assert.eq(data.libraries.task.properties.wait, nil)
		assert.eq(data.globals.game.page, "RobloxGlobals")
		assert.eq(data.globals.game.deprecationMessage, nil)
		assert.eq(data.globals.wait.page, "RobloxGlobals")
		assert.neq(string.find(data.globals.wait.deprecationMessage :: string, "task.wait()", 1, true), nil)
		assert.neq(string.find(data.libraries.table.deprecations.getn, "length operator", 1, true), nil)
		assert.eq(data.libraries.table.deprecations.insert, nil)
		assert.eq(data.libraries.task.deprecations.wait, nil)
	end)

	suite:case("requires some input", function(assert)
		assert.throws(function()
			build.build({})
		end)
	end)
end)

test.suite("enum items from the v2 dump", function(suite)
	suite:case("adds items and marks the deprecated ones", function(assert)
		local data = build.build({
			dump = json.deserialize(fs.readFileToString(DUMP)),
			dumpV2 = json.deserialize(fs.readFileToString(DUMP2)),
		})
		assert.eq(data.enums.Material.Plastic.deprecated, nil)
		assert.eq(data.enums.Material.Plastic.value, 256)
		assert.eq(data.enums.Material.Old.deprecated, true)
		assert.eq(data.enums.V2OnlyEnum.X.value, 0)
	end)

	suite:case("fills a value the v1 dump left out", function(assert)
		local data = build.build({
			dump = {
				Classes = {},
				Enums = { { Name = "Material", Items = { { Name = "Plastic", Value = 256 }, { Name = "Foil" } } } },
			},
			dumpV2 = {
				enums = {
					{
						name = "Material",
						items = { Plastic = 999, Foil = 1072, Aluminum = 1072 },
						deprecatedItems = { "Aluminum" },
					},
				},
			},
		})
		assert.eq(data.enums.Material.Plastic.value, 256)
		assert.eq(data.enums.Material.Foil.value, 1072)
		assert.eq(data.enums.Material.Aluminum.value, 1072)
		assert.eq(data.enums.Material.Aluminum.deprecated, true)
	end)

	suite:case("can be the only source", function(assert)
		local data = build.build({ dumpV2 = json.deserialize(fs.readFileToString(DUMP2)) })
		assert.eq(next(data.classes), nil)
		assert.eq(data.enums.Material.Old.deprecated, true)
		assert.eq(data.enums.Material.Old.value, 1)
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

test.suite("deprecation message links", function(suite)
	suite:case("self-named link with a () target keeps only the member name and one pair of parens", function(assert)
		local data = build.build({
			docs = {
				classes = {
					Player = {
						name = "Player",
						inherits = {},
						deprecation_message = "",
						properties = {},
						methods = {
							{
								name = "GetRoleInGroup",
								security = "None",
								returns = {},
								deprecation_message = "Use Class.Player:GetRoleInGroupAsync()|GetRoleInGroup() instead.",
							},
						},
						events = {},
						callbacks = {},
					},
				},
			},
		})
		assert.eq(data.classes.Player.members.GetRoleInGroup.deprecationMessage, "Use GetRoleInGroupAsync() instead.")
	end)
end)
