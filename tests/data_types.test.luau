--!strict
local test = require("@std/test")
local build = require("@api/build")
local fs = require("@std/fs")
local json = require("@std/json")

local helpers = require("./helpers")
local dumpWith = helpers.dumpWith
local fn = helpers.fn

local function prop(propName: string, category: string, typeName: string): any
	return { MemberType = "Property", Name = propName, Tags = {}, ValueType = { Category = category, Name = typeName } }
end

local function typed(paramName: string, category: string, typeName: string, default: string?): any
	return { Name = paramName, Type = { Category = category, Name = typeName }, Default = default }
end

test.suite("build value and parameter types", function(suite)
	local data = build.build({
		dump = dumpWith({
			prop("S", "Primitive", "string"),
			prop("B", "Primitive", "bool"),
			prop("I", "Primitive", "int"),
			prop("I64", "Primitive", "int64"),
			prop("F", "Primitive", "float"),
			prop("D", "Primitive", "double"),
			prop("Inst", "Class", "BasePart"),
			prop("E", "Enum", "Material"),
			prop("V", "DataType", "Vector3"),
			prop("Id", "DataType", "ContentId"),
			prop("Brick", "DataType", "BrickColor"),
			prop("Arr", "Group", "Array"),
			fn("Mixed", {
				typed("a", "Primitive", "string"),
				typed("b", "Group", "Variant"),
				typed("c", "Class", "Instance"),
				typed("d", "Primitive", "string?"),
			}),
			fn("Opaque", { typed("a", "Group", "Tuple") }),
			fn("Hand", { typed("a", "Primitive", "string") }, { "CustomLuaState" }),
			fn("None", {}),
		}),
	})
	local members = data.classes.C.members

	suite:case("reduces property types to the ones a literal can be checked against", function(assert)
		assert.eq(members.S.valueType, "string")
		assert.eq(members.B.valueType, "bool")
		assert.eq(
			{ members.I.valueType, members.I64.valueType, members.F.valueType, members.D.valueType },
			{ "number", "number", "number", "number" }
		)
		assert.eq(members.Inst.valueType, "Instance")
		assert.eq(members.E.valueType, "Enum.Material")
		assert.eq(members.V.valueType, "Vector3")
	end)

	suite:case("leaves out types that take other literals or have no simple type", function(assert)
		assert.eq(members.Id.valueType, nil)
		assert.eq(members.Brick.valueType, nil)
		assert.eq(members.Arr.valueType, nil)
	end)

	suite:case("lists parameter types in order, marking unchecked ones and nilable ones", function(assert)
		assert.eq(members.Mixed.paramTypes, "string,-,Instance,string?")
	end)

	suite:case(
		"keeps no types for a function with nothing to check, or one that parses its own arguments",
		function(assert)
			assert.eq(members.Opaque.paramTypes, nil)
			assert.eq(members.Hand.paramTypes, nil)
			assert.eq(members.None.paramTypes, nil)
		end
	)

	suite:case("takes types from a source that has them when the other cannot say", function(assert)
		local docs = build.build({ docs = json.deserialize(fs.readFileToString(helpers.FIXTURE)) })
		assert.eq(docs.classes.Instance.members.Name.typesUnknown, true)
		local merged = build.merge({ docs, data })
		assert.eq(merged.classes.C.members.S.valueType, "string")
		assert.eq(merged.classes.C.members.Mixed.paramTypes, "string,-,Instance,string?")
		local other = build.merge({ data, docs })
		assert.eq(other.classes.C.members.Mixed.paramTypes, "string,-,Instance,string?")
		assert.eq(other.classes.C.members.S.typesUnknown, nil)
	end)

	suite:case(
		"does not check a member the sources type differently, or one that parses its own arguments",
		function(assert)
			local project = build.build({
				dump = dumpWith({
					prop("S", "Group", "Variant"),
					fn("Mixed", { typed("a", "Group", "Variant") }),
					fn("Hand", { typed("a", "Primitive", "string") }, { "CustomLuaState" }),
				}),
			})
			for _, merged in { build.merge({ project, data }), build.merge({ data, project }) } do
				local m = merged.classes.C.members
				assert.eq(m.S.valueType, nil)
				assert.eq(m.Mixed.paramTypes, nil)
				assert.eq(m.Hand.paramTypes, nil)
				-- Members the project does not change keep their types.
				assert.eq(m.B.valueType, "bool")
			end
		end
	)

	suite:case("keeps types both sources agree on", function(assert)
		local merged = build.merge({ data, data })
		assert.eq(merged.classes.C.members.Mixed.paramTypes, "string,-,Instance,string?")
	end)
end)

test.suite("build yielding functions", function(suite)
	local data = build.build({
		dump = dumpWith({
			fn("Fetch", {}, { "Yields" }),
			fn("Wait", {}, { "CanYield" }),
			fn("Quick", {}),
			{ MemberType = "Property", Name = "Odd", Tags = { "Yields" } },
		}),
	})
	local members = data.classes.C.members

	suite:case("marks a function tagged Yields or CanYield", function(assert)
		assert.eq(members.Fetch.yields, true)
		assert.eq(members.Wait.yields, true)
		assert.eq(members.Quick.yields, nil)
	end)

	suite:case("ignores the tag on anything but a function", function(assert)
		assert.eq(members.Odd.yields, nil)
	end)

	suite:case("keeps the flag through a merge", function(assert)
		local bare = build.build({ dump = dumpWith({ fn("Fetch", {}) }) })
		assert.eq(build.merge({ bare, data }).classes.C.members.Fetch.yields, true)
	end)
end)
