--!strict
local test = require("@std/test")
local api = require("@api")
local build = require("@api/build")
local fs = require("@std/fs")
local json = require("@std/json")

local unknownEnum = require("@rules/unknown_enum")

local helpers = require("./helpers")
local DUMP = helpers.DUMP
local DUMP2 = helpers.DUMP2
local config = helpers.config
local fixes = helpers.fixes

test.suite("enum suggestions and v2 items: the cases a review found", function(suite)
	suite:case("never suggest an item name that is not a valid identifier", function(assert)
		assert.eq(fixes(unknownEnum, "local m = Enum.Material.Corroded_Metal"), { "<none>" })
	end)

	suite:case("a v2 dump alone is rejected, since it has no classes", function(assert)
		local ok, err = pcall(api.use, { globals = config({ dump2 = DUMP2 }) })
		assert.eq(ok, false)
		assert.neq(string.find(tostring(err), "dump2 only adds enum items", 1, true), nil)
		api.use({ globals = {} })
	end)

	suite:case("v2 promotes an item the v1 dump has to deprecated", function(assert)
		local data = build.build({
			dump = json.deserialize(fs.readFileToString(DUMP)),
			dumpV2 = { enums = { { name = "Material", items = { Plastic = 256 }, deprecatedItems = { "Plastic" } } } },
		})
		assert.eq(data.enums.Material.Plastic.deprecated, true)
		assert.eq(data.enums.Material.Plastic.value, 256)
	end)

	suite:case("v2 deprecated items carry the documentation's message", function(assert)
		local docs = {
			classes = {},
			enums = { Material = { items = { { name = "Old", deprecation_message = "Old is gone. Use Plastic." } } } },
		}
		local data = build.build({
			dump = json.deserialize(fs.readFileToString(DUMP)),
			docs = docs,
			dumpV2 = json.deserialize(fs.readFileToString(DUMP2)),
		})
		assert.eq(data.enums.Material.Old.deprecationMessage, "Old is gone.")
	end)
end)
