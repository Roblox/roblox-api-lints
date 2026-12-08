--!strict
local test = require("@std/test")

local deprecatedApi = require("@rules/deprecated_api")
local invalidClassName = require("@rules/invalid_class_name")
local preferCanonicalCase = require("@rules/prefer_canonical_case")
local restrictedSecurity = require("@rules/restricted_security")
local unknownEnum = require("@rules/unknown_enum")
local unknownMember = require("@rules/unknown_member")

local helpers = require("./helpers")
local DUMP = helpers.DUMP
local docsOnly = helpers.docsOnly
local config = helpers.config
local messages = helpers.messages
local fixes = helpers.fixes
local violations = helpers.violations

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

	suite:case("apply to datatype statics only when the docs list that spelling", function(assert)
		local unknownDatatypeMember = require("@rules/unknown_datatype_member")
		assert.eq(#messages(unknownDatatypeMember, "local v = Vector3.fromAxis(Enum.Axis.X)"), 1)
		assert.eq(#messages(unknownDatatypeMember, "local v = Vector3.nwe(1, 2, 3)"), 1)
	end)

	suite:case("still resolve the receiver of a lowercase GetService", function(assert)
		local src = 'local players = game:getService("Players")\nplayers:Destory()'
		assert.eq(fixes(unknownMember, src), { "<none>" })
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

test.suite("lowercase names: the cases a review found", function(suite)
	suite:case("a member declared only in lowercase still resolves", function(assert)
		local src = 'local players = game:GetService("Players")\nlocal p = players:playerFromCharacter(c)\np:Destory()'
		assert.eq(fixes(unknownMember, src), { "<none>" })
	end)

	suite:case(
		"GetPropertyChangedSignal: the method name may be lowercase, the property string may not",
		function(assert)
			local part = 'local p = Instance.new("Part")\n'
			assert.eq(fixes(unknownMember, part .. 'p:getPropertyChangedSignal("Colr")'), { "<none>" })
			assert.eq(#messages(unknownMember, part .. 'p:GetPropertyChangedSignal("anchored")'), 1)
			assert.eq(#messages(unknownMember, part .. 'p:getPropertyChangedSignal("Anchored")'), 0)
		end
	)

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

	suite:case("datatype statics use the spelling in the docs", function(assert)
		local unknownDatatypeMember = require("@rules/unknown_datatype_member")
		assert.eq(#messages(unknownDatatypeMember, "local a = Vector3.fromNormalId(x)"), 1)
		assert.eq(#messages(unknownDatatypeMember, "local b = BrickColor.random()"), 0)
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
