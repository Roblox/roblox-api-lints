--!strict
local test = require("@std/test")

local rule = require("@optional_rules/gui_color_contrast")

local helpers = require("@tests/helpers")
local violations = helpers.violations

local function check(src: string, options: { [string]: unknown }?): { any }
	return violations(rule, src, options)
end

test.suite("gui_color_contrast", function(suite)
	suite:case("reports low-contrast assignments on a GuiObject", function(assert)
		local src = [[
local label = Instance.new("TextLabel")
label.TextColor3 = Color3.fromRGB(180, 180, 180)
label.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
]]
		local found = check(src)
		assert.eq(#found, 1)
		assert.eq(found[1].severity, "warning")
		assert.eq(found[1].lintname, "gui_color_contrast")
		assert.neq(string.find(found[1].message, "4.5:1", 1, true), nil)
		assert.neq(found[1].target, nil)
	end)

	suite:case("reports low-contrast pairs across all Color3 constructors and locals", function(assert)
		assert.eq(#check([[
local l = Instance.new("TextLabel")
l.TextColor3 = Color3.new(0.8, 0.8, 0.8)
l.BackgroundColor3 = Color3.new(1, 1, 1)
]]), 1)
		assert.eq(#check([[
local fg = Color3.fromHex("#aaaaaa")
local bg = Color3.fromHex("#fff")
local l = Instance.new("TextLabel")
l.TextColor3 = fg
l.BackgroundColor3 = bg
]]), 1)
		assert.eq(#check([[
local l = Instance.new("TextLabel")
l.TextColor3 = Color3.fromHSV(0, 0, 0.2)
l.BackgroundColor3 = Color3.new()
]]), 1)
	end)

	suite:case("reports low-contrast table literals such as StyleRule:SetProperties and UI props", function(assert)
		local src = [[
rule:SetProperties({
	TextColor3 = Color3.fromHex("#999999"),
	BackgroundColor3 = Color3.fromHex("#ffffff"),
})
]]
		assert.eq(#check(src), 1)
	end)

	suite:case("accepts high-contrast pairs", function(assert)
		assert.eq(#check([[
local l = Instance.new("TextLabel")
l.TextColor3 = Color3.fromRGB(0, 0, 0)
l.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
]]), 0)
		assert.eq(#check([[
local props = {
	TextColor3 = Color3.fromHex("#ffffff"),
	BackgroundColor3 = Color3.fromHex("#111111"),
}
]]), 0)
	end)

	suite:case("respects minRatio option", function(assert)
		-- #767676 on #ffffff has ~4.54:1 contrast: passes AA (4.5), fails AAA (7.0).
		local src = [[
local props = {
	TextColor3 = Color3.fromHex("#767676"),
	BackgroundColor3 = Color3.fromHex("#ffffff"),
}
]]
		assert.eq(#check(src), 0)
		assert.eq(#check(src, { minRatio = 7.0 }), 1)
	end)

	suite:case("skips when BackgroundTransparency or TextTransparency is 1", function(assert)
		assert.eq(#check([[
local l = Instance.new("TextLabel")
l.TextColor3 = Color3.fromRGB(255, 255, 255)
l.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
l.BackgroundTransparency = 1
]]), 0)
		assert.eq(#check([[
local props = {
	TextColor3 = Color3.fromRGB(255, 255, 255),
	BackgroundColor3 = Color3.fromRGB(255, 255, 255),
	TextTransparency = 1,
}
]]), 0)
	end)

	suite:case("a later opaque transparency write re-enables the check", function(assert)
		assert.eq(#check([[
local l = Instance.new("TextLabel")
l.TextColor3 = Color3.fromRGB(255, 255, 255)
l.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
l.BackgroundTransparency = 1
l.BackgroundTransparency = 0
]]), 1)
	end)

	suite:case("reassigning the local starts a new pair", function(assert)
		assert.eq(#check([[
local label = Instance.new("TextLabel")
label.TextColor3 = Color3.fromRGB(200, 200, 200)
local other = Instance.new("TextLabel")
label = other
label.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
]]), 0)
	end)

	suite:case("the minimum ratio in the message keeps its precision", function(assert)
		local found = check(
			[[
local l = Instance.new("TextLabel")
l.TextColor3 = Color3.fromRGB(180, 180, 180)
l.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
]],
			{ minRatio = 4.55 }
		)
		assert.eq(#found, 1)
		assert.neq(string.find(found[1].message, "minimum 4.55:1", 1, true), nil)
	end)

	suite:case("leaves dynamic colors and out-of-range Color3.new alone", function(assert)
		assert.eq(#check([[
local l = Instance.new("TextLabel")
l.TextColor3 = getThemeColor()
l.BackgroundColor3 = Color3.new(1, 1, 1)
]]), 0)
		assert.eq(#check([[
local l = Instance.new("TextLabel")
l.TextColor3 = Color3.new(255, 255, 255)
l.BackgroundColor3 = Color3.new(0, 0, 0)
]]), 0)
	end)

	suite:case("known gaps: colors assigned in separate blocks are not paired", function(assert)
		assert.eq(#check([[
local l = Instance.new("TextLabel")
l.TextColor3 = Color3.fromRGB(200, 200, 200)
if true then
	l.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
end
]]), 0)
	end)
end)
