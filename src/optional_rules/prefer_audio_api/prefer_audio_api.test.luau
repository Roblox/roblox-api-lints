--!strict
local test = require("@std/test")

local rule = require("@optional_rules/prefer_audio_api")

local helpers = require("@tests/helpers")
local violations = helpers.violations

local function check(src: string): { any }
	return violations(rule, src)
end

test.suite("prefer_audio_api", function(suite)
	suite:case("reports Instance.new for Sound and SoundGroup", function(assert)
		local sound = check('local s = Instance.new("Sound")')
		assert.eq(#sound, 1)
		assert.eq(sound[1].severity, "info")
		assert.eq(sound[1].lintname, "prefer_audio_api")
		assert.neq(string.find(sound[1].message, "AudioPlayer", 1, true), nil)
		assert.neq(sound[1].target, nil)

		local group = check('local g = Instance.new("SoundGroup")')
		assert.eq(#group, 1)
		assert.neq(string.find(group[1].message, "AudioFader", 1, true), nil)
	end)

	suite:case("leaves Audio API classes and other Instance.new calls alone", function(assert)
		assert.eq(#check('local p = Instance.new("AudioPlayer")'), 0)
		assert.eq(#check('local w = Instance.new("Wire")'), 0)
		assert.eq(#check('local p = Instance.new("Part")'), 0)
		assert.eq(#check('local Instance = { new = function() end }\nlocal _ = Instance.new("Sound")'), 0)
	end)
end)
