--!strict
local test = require("@std/test")
local fs = require("@std/fs")
local json = require("@std/json")

local deprecatedApi = require("@rules/deprecated_api")

local helpers = require("@tests/helpers")
local FIXTURE = helpers.FIXTURE
local DUMP = helpers.DUMP
local docsOnly = helpers.docsOnly
local config = helpers.config
local violations = helpers.violations
local messages = helpers.messages
local fixes = helpers.fixes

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

test.suite("deprecated_api autofix", function(suite)
	-- These use the bundled snapshot, where the dump names a preferred member for each.
	local function fix(src: string): string?
		local found = violations(deprecatedApi, src)
		assert(#found == 1, `expected one report for {src}, got {#found}`)
		return if found[1].suggestedfix then found[1].suggestedfix.fix else nil
	end

	suite:case("offers a rename when the replacement takes and gives the same things", function(assert)
		assert.eq(fix("local c = Instance.new('Camera')\nlocal a = c.CoordinateFrame"), "CFrame")
		assert.eq(fix("local t = Instance.new('TextLabel')\nlocal a = t.TextWrap"), "TextWrapped")
		assert.eq(fix("local p = Instance.new('Part')\nlocal a = p.archivable"), "Archivable")
	end)

	suite:case("renames the engine's lowercase alias of a member whatever its type", function(assert)
		-- The dump gives these no `valueType` (BrickColor and events are "no check needed"), but they are the same member.
		assert.eq(fix("local p = Instance.new('Part')\nlocal a = p.brickColor"), "BrickColor")
		assert.eq(fix("local p = Instance.new('Part')\np.childAdded:Connect(f)"), "ChildAdded")
		assert.eq(fix("local v = Instance.new('BoolValue')\nv.changed:Connect(f)"), "Changed")
		assert.eq(fix("local p = Instance.new('Part')\np:getChildren()"), "GetChildren")
	end)

	suite:case("offers no fix when the replacement is a property of another class", function(assert)
		-- GuiService:RemoveSelectionGroup prefers `SelectionGroup`, which is a GuiObject property.
		assert.eq(fix("game:GetService('GuiService'):RemoveSelectionGroup('x')"), nil)
		assert.eq(fix("game:GetService('GuiService'):AddSelectionParent('x', workspace)"), nil)
	end)

	suite:case("offers no fix when the replacement takes other arguments", function(assert)
		assert.eq(fix("workspace:FindPartOnRayWithIgnoreList(ray, {})"), nil)
		assert.eq(fix("game:GetService('ContentProvider'):Preload('rbxassetid://1')"), nil)
	end)

	suite:case("offers no fix when the property type changes", function(assert)
		-- FontSize is an enum, TextSize a number.
		assert.eq(fix("local t = Instance.new('TextLabel')\nlocal a = t.FontSize"), nil)
	end)

	suite:case("still reports the deprecation without a fix", function(assert)
		local found = violations(deprecatedApi, "workspace:FindPartOnRayWithIgnoreList(ray, {})")
		assert.eq(#found, 1)
		assert.neq(string.find(found[1].message, "is deprecated", 1, true), nil)
		assert.eq(string.find(found[1].message, "Use '", 1, true), nil)
	end)
end)

test.suite("deprecated_api: fixes, counts and tags", function(suite)
	suite:case("flags deprecated members with preferred-name fix", function(assert)
		assert.eq(fixes(deprecatedApi, "local p = Instance.new('Part')\np.archivable = false"), { "Archivable" })
	end)

	suite:case("flags deprecated classes and enum items", function(assert)
		assert.eq(#messages(deprecatedApi, "local m = Instance.new('Message')\nlocal s = Enum.Status.Poison"), 2)
	end)

	suite:case("tags violations as deprecated", function(assert)
		local v = violations(deprecatedApi, "workspace:FindPartOnRay(ray)")
		assert.eq(#v, 1)
		assert.eq(v[1].tags, { "deprecated" })
	end)
end)

test.suite("deprecated_api: messages", function(suite)
	local function message(src: string): string
		local found = violations(deprecatedApi, src)
		assert(#found == 1, `expected one report for {src}, got {#found}`)
		return found[1].message
	end

	suite:case("say what to use once when the docs call it a deprecated variant", function(assert)
		assert.eq(
			message("local p = game:GetService('Players')\nprint(p:getPlayers())"),
			"Players.getPlayers is deprecated. Use Players:GetPlayers() instead."
		)
		assert.eq(
			message("local c = Instance.new('Camera')\nprint(c.focus)"),
			"Camera.focus is deprecated. Use Focus instead."
		)
	end)

	suite:case("continue the docs' own 'This property is deprecated' sentence", function(assert)
		assert.eq(
			message("local t = Instance.new('TextLabel')\nprint(t.FontSize)"),
			"TextLabel.FontSize is deprecated in favor of TextSize which is an integer and not an enum and thus offers far more options for sizes."
		)
		assert.eq(
			message("local m = Instance.new('CylinderMesh')"),
			"Class CylinderMesh is deprecated, and CylinderMeshes are no longer supported."
		)
	end)

	suite:case("put any other message that says deprecated after the name", function(assert)
		assert.eq(
			message("local w = Instance.new('FloorWire')"),
			"Class FloorWire: The FloorWire object has been deprecated and should not be used in new work."
		)
		assert.eq(
			message("local c = Instance.new('Camera')\nprint(c.PanUnits)"),
			"Camera.PanUnits: This method was used for legacy camera controls and has since been deprecated."
		)
		assert.eq(
			message("local g = Instance.new('GuiMain')"),
			"Class GuiMain: This deprecated class is the original name of the ScreenGui."
		)
		assert.eq(
			message("local h = Instance.new('HopperBin')"),
			"Class HopperBin: This deprecated class has been replaced by Tool."
		)
	end)

	suite:case("show a docs link as its text, and leave out the fix's name when the docs give it", function(assert)
		assert.eq(
			message("plugin:ImportFbxRig()"),
			"Plugin.ImportFbxRig is deprecated. This method has been superseded by ImportFbxRigAsync()."
		)
	end)

	suite:case("still add the fix's name when the docs only mention a longer identifier", function(assert)
		local dumpPath = "/tmp/deprecated_api_boundary_dump.json"
		local docsPath = "/tmp/deprecated_api_boundary_docs.json"
		fs.writeStringToFile(
			dumpPath,
			json.serialize({
				Classes = {
					{
						Name = "Part",
						Superclass = "<<<ROOT>>>",
						Tags = {},
						Members = {
							{
								MemberType = "Property",
								Name = "OldName",
								ValueType = { Category = "Primitive", Name = "string" },
								Tags = { "Deprecated", { PreferredDescriptorName = "NewName" } },
							},
							{
								MemberType = "Property",
								Name = "NewName",
								ValueType = { Category = "Primitive", Name = "string" },
								Tags = {},
							},
						},
					},
				},
				Enums = {},
			})
		)
		fs.writeStringToFile(
			docsPath,
			json.serialize({
				classes = {
					Part = {
						name = "Part",
						inherits = {},
						deprecation_message = "",
						properties = {
							{
								name = "OldName",
								type = "string",
								security = { read = "None", write = "None" },
								deprecation_message = "Replaced by NewNameAsync for asynchronous updates.",
							},
						},
						methods = {},
						events = {},
						callbacks = {},
					},
				},
			})
		)
		local ok, err = pcall(function()
			local found = violations(
				deprecatedApi,
				"local p = Instance.new('Part')\nprint(p.OldName)",
				nil,
				config({ dump = dumpPath, docs = docsPath })
			)
			assert.eq(#found, 1)
			assert.eq(
				found[1].message,
				"Part.OldName is deprecated. Replaced by NewNameAsync for asynchronous updates. Use 'NewName' instead."
			)
		end)
		pcall(fs.remove, dumpPath)
		pcall(fs.remove, docsPath)
		if not ok then
			error(err)
		end
	end)
end)
