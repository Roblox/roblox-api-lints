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
		assert.eq(data.datatypes.Vector3.static.new, true)
		assert.eq(data.datatypes.Vector3.instance.X, true)
		assert.eq(data.datatypes.Vector3.instance.zero, nil)
		assert.eq(data.datatypes.Vector3.returns.new, true)
		assert.eq(data.datatypes.Vector3.returns.clamp, true)
		assert.eq(data.datatypes.Vector3.static.max, nil)
		assert.eq(data.datatypes.Vector3.returns.max, nil)
		assert.eq(data.datatypes.Vector3.returns.drop, nil)
		assert.eq(data.datatypes.Vector3.static.drop, true)
		assert.eq(data.datatypes.Vector3.returns.zero, nil)
		assert.eq(data.datatypes.Vector3.static.zero, true)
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

test.suite("argument ranges for datatype constructors and functions", function(suite)
	local data = build.build({ docs = json.deserialize(fs.readFileToString(FIXTURE)) })
	local args = data.datatypes

	suite:case("a default makes a parameter optional, and overloads are merged", function(assert)
		assert.eq(args.Font.args.new, { minArgs = 1, maxArgs = 3 })
		assert.eq(args.Font.args.fromName, { minArgs = 1, maxArgs = 1 })
		assert.eq(args.Rect.args.new, { minArgs = 0, maxArgs = 4 })
	end)

	suite:case("a Tuple or a parameter named with dots makes the maximum unbounded", function(assert)
		assert.eq(args.Axes.args.new, { minArgs = 0 })
		assert.eq(args.Faces.args.new, { minArgs = 0 })
	end)

	suite:case("a name with no parameter list, or with one overload that has none, has no range", function(assert)
		assert.eq(args.Vector3.args.new, nil)
		assert.eq(args.Mixed.args.listed, nil)
		assert.eq(args.Mixed.static.listed, true)
	end)

	suite:case("a default counts even when its value is empty", function(assert)
		local docs = {
			datatypes = {
				Waypoint = {
					constructors = {
						{
							name = "Waypoint.new",
							parameters = {
								{ name = "position", type = "Vector3", default = "" },
								{ name = "label", type = "string" },
							},
						},
					},
				},
			},
		}
		assert.eq(build.build({ docs = docs }).datatypes.Waypoint.args.new, { minArgs = 2, maxArgs = 2 })
		docs.datatypes.Waypoint.constructors[1].parameters[2].default = ""
		assert.eq(build.build({ docs = docs }).datatypes.Waypoint.args.new, { minArgs = 0, maxArgs = 2 })
	end)

	suite:case("a T? parameter may be omitted", function(assert)
		local docs = {
			datatypes = {
				Handle = {
					constructors = {
						{ name = "Handle.new", parameters = { { name = "instance", type = "Instance?" } } },
					},
				},
			},
		}
		assert.eq(build.build({ docs = docs }).datatypes.Handle.args.new, { minArgs = 0, maxArgs = 1 })
	end)

	suite:case("merging sources widens a name's range and fills in the others", function(assert)
		local function docsWith(functions: { any }): any
			return { datatypes = { Box = { functions = functions } } }
		end
		local function listed(fnName: string, count: number): any
			local parameters = {}
			for i = 1, count do
				table.insert(parameters, { name = `p{i}`, type = "number" })
			end
			return { name = `Box.{fnName}`, parameters = parameters }
		end
		local merged = build.merge({
			build.build({ docs = docsWith({ listed("a", 1), { name = "Box.unlisted" } }) }),
			build.build({ docs = docsWith({ listed("a", 3), listed("b", 2), listed("unlisted", 1) }) }),
		})
		assert.eq(merged.datatypes.Box.args.a, { minArgs = 1, maxArgs = 3 })
		assert.eq(merged.datatypes.Box.args.b, { minArgs = 2, maxArgs = 2 })
		assert.eq(merged.datatypes.Box.args.unlisted, { minArgs = 1, maxArgs = 1 })
	end)

	suite:case("merging sources leaves a range unbounded when either source is", function(assert)
		local function docsWith(parameters: { any }): any
			return { datatypes = { Box = { constructors = { { name = "Box.new", parameters = parameters } } } } }
		end
		local variadic = { { name = "values...", type = "number" } }
		local merged = build.merge({
			build.build({ docs = docsWith({ { name = "a", type = "number" } }) }),
			build.build({ docs = docsWith(variadic) }),
		})
		assert.eq(merged.datatypes.Box.args.new, { minArgs = 0, maxArgs = nil })
	end)
end)
