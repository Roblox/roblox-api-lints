--!strict
local test = require("@std/test")

local dotMethodCall = require("@rules/dot_method_call")

local helpers = require("@tests/helpers")
local violations = helpers.violations

test.suite("dot_method_call", function(suite)
	local part = 'local p = Instance.new("Part")\n'

	suite:case("reports a method called with a dot and no arguments, fixed to a colon", function(assert)
		local found = violations(dotMethodCall, part .. "p.Destroy()")
		assert.eq(#found, 1)
		assert.eq(found[1].severity, "error")
		assert.eq(found[1].suggestedfix.fix, ":")
	end)

	suite:case("reports a first argument that cannot be the instance", function(assert)
		local src = part
			.. 'p.FindFirstChild("x")\np.IsA(5)\nworkspace.Raycast(Vector3.zero, Vector3.one)\np.FindFirstChild(nil)\np.GetPropertyChangedSignal({})'
		assert.eq(#violations(dotMethodCall, src), 5)
	end)

	suite:case("accepts the receiver passed as self, and leaves an ambiguous first argument alone", function(assert)
		local src = part .. 'local q = p:Clone()\np.FindFirstChild(p, "x")\np.IsDescendantOf(q, p)'
		assert.eq(#violations(dotMethodCall, src), 0)
	end)

	suite:case("does not touch a colon call, a property or a signal", function(assert)
		local src = part .. "p:Destroy()\nlocal n = p.Name\nlocal s = p.Changed\nlocal t = {}\nt.Destroy()"
		assert.eq(#violations(dotMethodCall, src), 0)
	end)

	suite:case("covers the lowercase alias", function(assert)
		assert.eq(#violations(dotMethodCall, part .. "p.destroy()"), 1)
	end)
end)

test.suite("dot_method_call review fixes", function(suite)
	local part = 'local p = Instance.new("Part")\n'

	suite:case("an Instance created in the argument could be the explicit self", function(assert)
		local src =
			'workspace.FindFirstChild(Instance.new("Folder"), "x")\ngame.Destroy(Instance.new("Part"))\nlocal a = workspace.FindFirstChild(Instance.new("Model").PrimaryPart, "x")'
		assert.eq(#violations(dotMethodCall, src), 0)
	end)

	suite:case("an InstanceHandle unwraps to an Instance that could be the explicit self", function(assert)
		assert.eq(#violations(dotMethodCall, "workspace.FindFirstChild(InstanceHandle.new(x):Get(), 'y')"), 0)
	end)

	suite:case("a Vector3 or Enum value is still never the instance", function(assert)
		assert.eq(
			#violations(
				dotMethodCall,
				"workspace.Raycast(Vector3.new(0, 1, 0), Vector3.one)\nworkspace.Raycast(Enum.Material.Plastic)"
			),
			2
		)
	end)

	suite:case("parentheses and casts do not hide a literal first argument", function(assert)
		local src = part .. 'p.FindFirstChild(("x"))\np.IsA("Part" :: string)\nworkspace.Raycast((Vector3.zero), d)'
		assert.eq(#violations(dotMethodCall, src), 3)
	end)

	suite:case("a lower-bound receiver is checked against methods its subclasses declare", function(assert)
		assert.eq(#violations(dotMethodCall, "local function f(p: BasePart)\n\tp.ApplyImpulse(Vector3.one)\nend"), 1)
		assert.eq(#violations(dotMethodCall, "local function f(i: Instance)\n\ti.PivotTo(CFrame.identity)\nend"), 1)
	end)

	suite:case("a name that is a property on some subclass is left alone", function(assert)
		-- `Value` is a property of the *Value classes and is not a method anywhere.
		assert.eq(#violations(dotMethodCall, "local function f(i: Instance)\n\ti.Value(1)\nend"), 0)
	end)
end)
