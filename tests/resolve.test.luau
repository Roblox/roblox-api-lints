--!strict
local test = require("@std/test")

local notScriptableMember = require("@rules/not_scriptable_member")
local preferCanonicalCase = require("@rules/prefer_canonical_case")

local parser = require("@std/syntax/parser")
local resolve = require("@util/resolve")

local helpers = require("./helpers")
local violations = helpers.violations

test.suite("receiver resolution", function(suite)
	suite:case("ignores an annotation that names a type the file declares", function(assert)
		-- StyleRule is also an engine class, but here it is the file's own table type.
		local src =
			"type StyleRule = { attributes: { number }? }\nlocal function f(rule: StyleRule)\n\tlocal a = rule.attributes\nend"
		assert.eq(#violations(notScriptableMember, src), 0)
		assert.eq(#violations(preferCanonicalCase, src), 0)
	end)

	suite:case("still resolves an annotation that names an engine class", function(assert)
		assert.eq(#violations(preferCanonicalCase, "local function f(p: Part)\n\tlocal a = p.anchored\nend"), 1)
	end)

	suite:case("initializerOf stops at a local rebound by a function statement", function(assert)
		local function lastValueInitializer(src: string): any
			local root = parser.parse(src).root
			local last = root.statements[#root.statements] :: any
			return resolve.create(root).initializerOf(last.values[1].expression or last.values[1])
		end
		assert.neq(lastValueInitializer("local sig = part.Touched\nlocal x = sig"), nil)
		assert.eq(lastValueInitializer("local sig = part.Touched\nfunction sig() end\nlocal x = sig"), nil)
		assert.eq(lastValueInitializer("local sig = part.Touched\nsig = nil\nlocal x = sig"), nil)
	end)
end)
