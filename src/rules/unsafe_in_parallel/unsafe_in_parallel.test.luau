--!strict
local test = require("@std/test")

local unsafeInParallel = require("@rules/unsafe_in_parallel")

local helpers = require("@tests/helpers")
local docsOnly = helpers.docsOnly
local violations = helpers.violations

local PART = 'local p = Instance.new("Part")\n'

test.suite("unsafe_in_parallel", function(suite)
	suite:case("reports an Unsafe method and a property write in a ConnectParallel callback", function(assert)
		local src = PART
			.. "game:GetService('RunService').Heartbeat:ConnectParallel(function()\n\tp:ApplyImpulse(Vector3.one)\n\tp.Anchored = true\nend)"
		local found = violations(unsafeInParallel, src)
		assert.eq(#found, 2)
		assert.eq(found[1].severity, "error")
		assert.neq(
			string.find(found[1].message, "Part:ApplyImpulse is not safe to call in parallel code", 1, true),
			nil
		)
		assert.neq(string.find(found[2].message, "cannot be written in parallel code", 1, true), nil)
	end)

	suite:case("allows Safe methods and reading a ReadSafe property in parallel", function(assert)
		local src = PART
			.. "local e = game:GetService('RunService').Heartbeat\ne:ConnectParallel(function()\n\tlocal c = p:GetChildren()\n\tlocal a = p.Anchored\n\tp:FindFirstChild('x')\nend)"
		assert.eq(#violations(unsafeInParallel, src), 0)
	end)

	suite:case("reports an Unsafe property on a read", function(assert)
		local src =
			"local function f(g: Frame)\n\tg.Changed:ConnectParallel(function()\n\t\tlocal x = g.AbsolutePosition\n\tend)\nend"
		local found = violations(unsafeInParallel, src)
		assert.eq(#found, 1)
		assert.neq(string.find(found[1].message, "cannot be read in parallel code", 1, true), nil)
	end)

	suite:case("covers the statements between task.desynchronize and task.synchronize", function(assert)
		local src = PART
			.. "p.Anchored = true\ntask.desynchronize()\np.Anchored = false\ntask.synchronize()\np.Anchored = true"
		local found = violations(unsafeInParallel, src)
		assert.eq(#found, 1)
	end)

	suite:case("covers BindToMessageParallel", function(assert)
		local src = PART
			.. "local actor = script:GetActor()\nactor:BindToMessageParallel('m', function()\n\tp.Anchored = true\nend)"
		assert.eq(#violations(unsafeInParallel, src), 1)
	end)

	suite:case("stays quiet in serial code", function(assert)
		assert.eq(#violations(unsafeInParallel, PART .. "p.Anchored = true\np:ApplyImpulse(Vector3.one)"), 0)
	end)

	suite:case("does not scan a nested function, which runs in an unknown phase", function(assert)
		local src = PART
			.. "task.desynchronize()\nlocal later = function()\n\tp.Anchored = true\nend\nlocal function g()\n\tp:ApplyImpulse(Vector3.one)\nend"
		assert.eq(#violations(unsafeInParallel, src), 0)
	end)

	suite:case("skips a statement that changes the phase inside it", function(assert)
		local src = PART
			.. "task.desynchronize()\nif x then\n\ttask.synchronize()\n\tp.Anchored = true\nend\np.Anchored = false"
		assert.eq(#violations(unsafeInParallel, src), 0)
	end)

	suite:case("scans into the blocks of the parallel code", function(assert)
		local src = PART .. "task.desynchronize()\nfor _ = 1, 3 do\n\tif x then\n\t\tp.Anchored = true\n\tend\nend"
		assert.eq(#violations(unsafeInParallel, src), 1)
	end)

	suite:case("compound assignment is a write", function(assert)
		local src = PART .. "task.desynchronize()\np.Transparency += 0.1"
		assert.eq(#violations(unsafeInParallel, src), 1)
	end)

	suite:case("ignores a receiver it cannot resolve", function(assert)
		local src = "task.desynchronize()\nlocal t = {}\nt.Anchored = true\nt:ApplyImpulse(1)"
		assert.eq(#violations(unsafeInParallel, src), 0)
	end)

	suite:case("has no ThreadSafety data in a docs-only config, so reports nothing", function(assert)
		local src = PART .. "task.desynchronize()\np.Anchored = true"
		assert.eq(#violations(unsafeInParallel, src, nil, docsOnly()), 0)
	end)
end)
