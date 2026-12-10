--!strict
local parser = require("@std/syntax/parser")
local path = require("@std/path")
local test = require("@std/test")

local invalidClassName = require("@rules/invalid_class_name")

local SOURCE = path.resolve("test.luau")

local function lint(src: string, options: { [string]: unknown }?)
	return invalidClassName.lint(parser.parse(src).root, SOURCE, { globals = {}, options = options or {} })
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

test.suite("invalid_class_name", function(suite)
	suite:case("accepts valid class strings", function(assert)
		assert.eq(#messages([[
			local Players = game:GetService("Players")
			local p = Instance.new("Part")
			local isModel = p:IsA("Model")
			local h = p:FindFirstChildOfClass("Humanoid")
			local s = game:FindService("Part")
		]]), 0)
	end)

	suite:case("flags unknown classes with fix", function(assert)
		assert.eq(
			fixes([[
			local a = game:GetService("Plyers")
			local b = Instance.new("Prat")
			local c = workspace:FindFirstChildWhichIsA("BasePrat")
			local d = Instance.new("ProcessService")
		]]),
			{ "<none>", "<none>", "<none>", "<none>" }
		)
	end)

	suite:case("still says what the closest class is, without offering it as a fix", function(assert)
		local m = messages("local a = Instance.new('ProcessService')")
		assert.eq(#m, 1)
		assert.neq(string.find(m[1], "Did you mean", 1, true), nil)
	end)

	suite:case("fixes a class name that differs only in case", function(assert)
		assert.eq(fixes("local a = Instance.new('part')\nlocal b = workspace:IsA('basepart')"), { "Part", "BasePart" })
	end)

	suite:case("the fix covers the class name and not the quotes", function(assert)
		local function applied(src: string): string
			local found = lint(src)[1]
			local fix = found.suggestedfix
			local location = fix.location
			return src:sub(1, location.beginColumn - 1) .. fix.fix .. src:sub(location.endColumn)
		end
		assert.eq(applied("local a = game:GetService('players')\n"), "local a = game:GetService('Players')\n")
		assert.eq(applied('local a = game:GetService("players")\n'), 'local a = game:GetService("Players")\n')
		assert.eq(applied("local a = game:GetService([[players]])\n"), "local a = game:GetService([[Players]])\n")
		assert.eq(applied("local a = game:GetService([=[players]=])\n"), "local a = game:GetService([=[Players]=])\n")
	end)

	suite:case("flags non-creatable and non-service classes", function(assert)
		local m = messages([[
			local a = Instance.new("BasePart")
			local b = Instance.new("Players")
			local c = game:GetService("Part")
		]])
		assert.eq(#m, 3)
		assert.neq(string.find(m[2], "service", 1, true), nil)
	end)

	suite:case("leaves IsA on unknown receivers alone", function(assert)
		assert.eq(#messages("local x = getThing()\nlocal ok = x:IsA('MyCustomClass')"), 0)
	end)
end)
