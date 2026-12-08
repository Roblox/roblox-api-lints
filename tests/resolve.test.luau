--!strict
local test = require("@std/test")

local notScriptableMember = require("@rules/not_scriptable_member")
local preferCanonicalCase = require("@rules/prefer_canonical_case")

local api = require("@api")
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

test.suite("resolve.member", function(suite)
	local function kindOf(className: string, exact: boolean, name: string, kind: string?, exactName: boolean?): string?
		api.use({ globals = {} })
		local member = resolve.member({ className = className, exact = exact }, name, kind, exactName)
		return member and member.kind
	end

	suite:case("an exact receiver reads its class and ancestors", function(assert)
		assert.eq(kindOf("Part", true, "Position"), "Property")
		assert.eq(kindOf("Part", true, "Shape"), "Property")
		assert.eq(kindOf("WedgePart", true, "Shape"), nil)
		-- `Shape` is declared by a subclass, which an exact `BasePart` is not.
		assert.eq(kindOf("BasePart", true, "Shape"), nil)
	end)

	suite:case("a lower-bound receiver also reads its subclasses", function(assert)
		assert.eq(kindOf("BasePart", false, "Shape"), "Property")
		assert.eq(kindOf("BasePart", false, "NotAThing"), nil)
	end)

	suite:case("exactName turns off the lowercase alias", function(assert)
		assert.eq(kindOf("Part", true, "anchored"), "Property")
		assert.eq(kindOf("Part", true, "anchored", nil, true), nil)
		assert.eq(kindOf("BasePart", false, "anchored", "Property"), "Property")
		assert.eq(kindOf("BasePart", false, "anchored", "Property", true), nil)
	end)

	suite:case("kind picks between members, and a lower bound falls back to the other kind", function(assert)
		assert.eq(kindOf("BasePart", false, "Touched", "Property"), "Event")
		assert.eq(kindOf("BasePart", false, "Touched", "Event"), "Event")
		-- An exact receiver returns what it has and leaves the kind to the caller.
		assert.eq(kindOf("Part", true, "Touched", "Property"), "Event")
	end)
end)
