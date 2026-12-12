--!strict
local test = require("@std/test")

local rule = require("@optional_rules/prefer_font_face")

local helpers = require("@tests/helpers")
local violations = helpers.violations

local function check(src: string): { any }
	return violations(rule, src)
end

test.suite("prefer_font_face", function(suite)
	suite:case("reports Font assignments on TextLabel, TextButton, and TextBox", function(assert)
		local found = check('local label = Instance.new("TextLabel")\nlabel.Font = Enum.Font.GothamBold')
		assert.eq(#found, 1)
		assert.eq(found[1].severity, "info")
		assert.eq(found[1].lintname, "prefer_font_face")
		assert.neq(string.find(found[1].message, "FontFace", 1, true), nil)
		assert.neq(found[1].target, nil)

		assert.eq(#check('local btn = Instance.new("TextButton")\nbtn.Font = Enum.Font.SourceSans'), 1)
		assert.eq(#check('local box = Instance.new("TextBox")\nbox.Font = Enum.Font.RobotoMono'), 1)
	end)

	suite:case("leaves FontFace assignments, reads, and unrelated receivers alone", function(assert)
		assert.eq(
			#check('local label = Instance.new("TextLabel")\nlabel.FontFace = Font.fromEnum(Enum.Font.GothamBold)'),
			0
		)
		assert.eq(#check('local label = Instance.new("TextLabel")\nlocal _ = label.Font'), 0)
		assert.eq(#check("local function f(x) x.Font = Enum.Font.SourceSans end"), 0)
		assert.eq(#check('local frame = Instance.new("Frame")\nframe.Font = Enum.Font.SourceSans'), 0)
	end)
end)
