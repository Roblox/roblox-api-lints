--!strict
local test = require("@std/test")

local rule = require("@optional_rules/prefer_stylesheet_styling")

local helpers = require("@tests/helpers")
local violations = helpers.violations

local function check(src: string, options: { [string]: unknown }?): { any }
	return violations(rule, src, options)
end

test.suite("prefer_stylesheet_styling", function(suite)
	suite:case("reports direct visual styling assignments on GuiObjects", function(assert)
		local found = check('local label = Instance.new("TextLabel")\nlabel.TextColor3 = Color3.new(1, 1, 1)')
		assert.eq(#found, 1)
		assert.eq(found[1].severity, "info")
		assert.eq(found[1].lintname, "prefer_stylesheet_styling")
		assert.neq(string.find(found[1].message, "StyleSheet", 1, true), nil)
		assert.neq(found[1].target, nil)

		assert.eq(#check('local frame = Instance.new("Frame")\nframe.BackgroundColor3 = Color3.new(0, 0, 0)'), 1)
		assert.eq(
			#check('local btn = Instance.new("TextButton")\nbtn.FontFace = Font.fromEnum(Enum.Font.SourceSans)'),
			1
		)
		assert.eq(#check('local img = Instance.new("ImageLabel")\nimg.ImageColor3 = Color3.new(1, 0, 0)'), 1)
		assert.eq(#check("local function style(g: GuiObject) g.BackgroundTransparency = 0.5 end"), 1)
	end)

	suite:case("leaves the legacy Font property to prefer_font_face", function(assert)
		assert.eq(#check('local label = Instance.new("TextLabel")\nlabel.Font = Enum.Font.GothamBold'), 0)
	end)

	suite:case("reports compound assignments to numeric styling properties", function(assert)
		assert.eq(#check('local label = Instance.new("TextLabel")\nlabel.TextSize += 2'), 1)
	end)

	suite:case("respects custom properties option", function(assert)
		local src = [[
local label = Instance.new("TextLabel")
label.TextColor3 = Color3.new(1, 1, 1)
label.BackgroundColor3 = Color3.new(0, 0, 0)
]]
		assert.eq(#check(src, { properties = { "TextColor3" } }), 1)
		assert.eq(#check(src, { properties = {} }), 0)
	end)

	suite:case("leaves reads, non-styling properties, non-GuiObjects, and StyleRule calls alone", function(assert)
		assert.eq(#check('local label = Instance.new("TextLabel")\nlocal _ = label.TextColor3'), 0)
		assert.eq(#check('local label = Instance.new("TextLabel")\nlabel.Text = "Hi"\nlabel.Visible = false'), 0)
		assert.eq(#check('local label = Instance.new("TextLabel")\nlabel:AddTag("Heading")'), 0)
		assert.eq(#check('local part = Instance.new("Part")\npart.Color = Color3.new(1, 0, 0)'), 0)
		assert.eq(
			#check('local rule = Instance.new("StyleRule")\nrule:SetProperty("TextColor3", Color3.new(1, 1, 1))'),
			0
		)
		assert.eq(#check("local function f(x) x.TextColor3 = Color3.new(1, 1, 1) end"), 0)
	end)

	suite:case("known gaps: plain props tables are not reported", function(assert)
		assert.eq(#check("local props = { TextColor3 = Color3.new(1, 1, 1) }"), 0)
	end)
end)
