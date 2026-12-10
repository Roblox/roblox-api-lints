--!strict
local parser = require("@std/syntax/parser")
local path = require("@std/path")
local test = require("@std/test")

local unknownMember = require("@rules/unknown_member")

local SOURCE = path.resolve("test.luau")

local function lint(src: string, options: { [string]: unknown }?)
	return unknownMember.lint(parser.parse(src).root, SOURCE, { globals = {}, options = options or {} })
end

local function messages(src: string, options: { [string]: unknown }?): { string }
	local out = {}
	for _, v in lint(src, options) do
		table.insert(out, v.message)
	end
	return out
end

local function fixes(src: string): { string }
	local out = {}
	for _, v in lint(src) do
		table.insert(out, if v.suggestedfix then v.suggestedfix.fix else "<none>")
	end
	return out
end

test.suite("unknown_member", function(suite)
	suite:case("accepts real members, children and reassigned locals", function(assert)
		assert.eq(#messages([[
			local part = Instance.new("Part")
			part.Anchored = true
			part:Destroy()
			local _ = workspace.Baseplate
			local _ = game.ReplicatedStorage
			local _ = game.AssetService
			local other = Instance.new("Part")
			other = {}
			other:Whatever()
		]]), 0)
	end)

	suite:case("flags unknown methods and property writes", function(assert)
		assert.eq(
			fixes([[
			local part = Instance.new("Part")
			part:Destory()
			part.Ancored = true
		]]),
			{ "<none>", "<none>" }
		)
	end)

	suite:case("fixes a member that differs only in case, for each form", function(assert)
		assert.eq(
			fixes([[
			local part = Instance.new("Part")
			part:FINDFIRSTCHILD("x")
			part.ANCHORED = true
			part:GetPropertyChangedSignal("COLOR"):Connect(print)
			local _ = workspace.GRAVITY
		]]),
			{ "FindFirstChild", "Anchored", "Color", "Gravity" }
		)
	end)

	suite:case("a string-argument fix replaces the name between the quotes, not the quote", function(assert)
		for _, quoted in { `"COLOR"`, `'COLOR'`, "[[COLOR]]", "[=[COLOR]=]" } do
			local src = `local p = Instance.new("Part") p:GetPropertyChangedSignal({quoted})`
			local found = lint(src)
			assert.eq(#found, 1)
			local fix = found[1].suggestedfix
			assert.neq(fix, nil)
			-- One-line source: splice the fix in as `lute lint --auto-fix` does.
			local fixed = src:sub(1, fix.location.beginColumn - 1) .. fix.fix .. src:sub(fix.location.endColumn)
			assert.eq(fixed, (src:gsub("COLOR", "Color")))
		end
	end)

	suite:case("flags calling a non-function member", function(assert)
		local m = messages("local p = Instance.new('Part')\np:Touched()")
		assert.eq(#m, 1)
		assert.neq(string.find(m[1], "an event", 1, true), nil)
	end)

	suite:case("only flags near-miss reads", function(assert)
		assert.eq(fixes("local a = workspace.Gravty\nlocal b = workspace.Floor"), { "<none>" })
	end)

	suite:case("follows annotations and accepts subclass members on non-exact receivers", function(assert)
		assert.eq(#messages([[
			local function f(x: BasePart, i: Instance)
				x:ApplyImpulse(Vector3.one)
				i:IsFocused()
			end
		]]), 0)
		assert.eq(#messages("local function f(x: BasePart) x:NotAThing() end"), 1)
	end)

	suite:case("checks GetPropertyChangedSignal", function(assert)
		assert.eq(
			fixes([[
			local p = Instance.new("Part")
			p:GetPropertyChangedSignal("Color"):Connect(print)
			p:GetPropertyChangedSignal("Colr"):Connect(print)
		]]),
			{ "<none>" }
		)
	end)
end)
