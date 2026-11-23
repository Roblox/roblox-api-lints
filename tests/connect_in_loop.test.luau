--!strict
local test = require("@std/test")

local connectInLoop = require("@rules/connect_in_loop")

local helpers = require("./helpers")
local violations = helpers.violations

local PRELUDE = 'local Players = game:GetService("Players")\nlocal part = Instance.new("Part")\nlocal function f() end\n'

local function check(src: string): { any }
	return violations(connectInLoop, PRELUDE .. src)
end

test.suite("connect_in_loop", function(suite)
	suite:case("reports a discarded connect on an invariant event in each kind of loop", function(assert)
		assert.eq(#check("while true do task.wait() Players.PlayerAdded:Connect(f) end"), 1)
		assert.eq(#check("for i = 1, 3 do part.Touched:Connect(f) end"), 1)
		-- An outer local the handler shares is the same handler each pass.
		assert.eq(#check("local hits = 0\nwhile true do part.Touched:Connect(function() hits += 1 end) end"), 1)
		assert.eq(#check("for _, x in {1, 2} do part.Touched:Connect(f) end"), 1)
		assert.eq(#check("repeat part.Touched:Connect(f) until false"), 1)
	end)

	suite:case("words the message with the event and is a warning", function(assert)
		local found = check("while true do part.Touched:Connect(f) end")
		assert.eq(found[1].severity, "warning")
		assert.eq(found[1].lintname, "connect_in_loop")
		assert.neq(string.find(found[1].message, "BasePart.Touched:Connect()", 1, true), nil)
		assert.neq(found[1].target, nil)
	end)

	suite:case("covers ConnectParallel, property signals and attribute signals", function(assert)
		assert.eq(#check("while true do part.Touched:ConnectParallel(f) end"), 1)
		assert.eq(#check('while true do part:GetPropertyChangedSignal("Name"):Connect(f) end'), 1)
		assert.eq(#check('while true do part:GetAttributeChangedSignal("A"):Connect(f) end'), 1)
	end)

	suite:case("follows a receiver built from stable calls and outer locals", function(assert)
		assert.eq(#check('while true do game:GetService("RunService").Heartbeat:Connect(f) end'), 1)
		assert.eq(#check('local rs = game:GetService("RunService")\nwhile true do rs.Heartbeat:Connect(f) end'), 1)
		-- The class comes from the literal name, so a variable one is not resolved and not reported.
		assert.eq(#check("local n = 'Players'\nwhile true do game:GetService(n).PlayerAdded:Connect(f) end"), 0)
	end)

	suite:case("reports a loop nested in a loop once", function(assert)
		assert.eq(#check("for i = 1, 2 do for j = 1, 2 do part.Touched:Connect(f) end end"), 1)
	end)

	suite:case("reports an inner connect on an outer loop's receiver", function(assert)
		assert.eq(#check("for _, p: BasePart in {part} do for j = 1, 2 do p.Touched:Connect(f) end end"), 1)
		-- Directly in the outer loop the same receiver is a new instance each pass.
		assert.eq(#check("for _, p: BasePart in {part} do p.Touched:Connect(f) end"), 0)
	end)

	suite:case("leaves a connection that is kept", function(assert)
		assert.eq(#check("while true do local c = part.Touched:Connect(f) end"), 0)
		assert.eq(#check("local t = {}\nwhile true do table.insert(t, part.Touched:Connect(f)) end"), 0)
		assert.eq(#check("local c\nwhile true do c = part.Touched:Connect(f) end"), 0)
	end)

	suite:case("leaves a receiver that is different on each pass", function(assert)
		assert.eq(#check("for _, p: BasePart in {part} do p.Touched:Connect(f) end"), 0)
		assert.eq(#check("for i = 1, 3 do local p = Instance.new('Part') p.Touched:Connect(f) end"), 0)
		assert.eq(#check("while true do local p: BasePart = part p.Touched:Connect(f) end"), 0)
		assert.eq(#check("while true do Instance.new('Part').Touched:Connect(f) end"), 0)
		assert.eq(#check("while true do part:Clone().Touched:Connect(f) end"), 0)
		-- A local the loop assigns changes per pass, even from a closure.
		assert.eq(#check("local cur: BasePart = part\nwhile true do cur.Touched:Connect(f) cur = part:Clone() end"), 0)
		-- Or from a function the loop calls: any local the file assigns is not trusted.
		assert.eq(
			#check(
				"local cur: BasePart = part\nlocal function swap() cur = part:Clone() end\nwhile true do cur.Touched:Connect(f) swap() end"
			),
			0
		)
		assert.eq(
			#check(
				"local cur: BasePart = part\nwhile true do cur.Touched:Connect(f) task.defer(function() cur = part:Clone() end) end"
			),
			0
		)
		-- A local the loop only reads is the same signal each pass.
		assert.eq(#check("local cur: BasePart = part\nwhile true do cur.Touched:Connect(f) end"), 1)
	end)

	suite:case("leaves a receiver it cannot prove is an event", function(assert)
		assert.eq(#check("local sig = part.Touched\nwhile true do sig:Connect(f) end"), 0)
		assert.eq(#check("while true do unknown.Touched:Connect(f) end"), 0)
		assert.eq(#check("while true do part.Name:Connect(f) end"), 0)
		assert.eq(#check("while true do part.Bogus:Connect(f) end"), 0)
		assert.eq(#check("while true do part.Touched:Once(f) end"), 0)
		assert.eq(#check("while true do part.Touched.Connect(f) end"), 0)
	end)

	suite:case("leaves a handler that uses a per-iteration value", function(assert)
		assert.eq(#check("for _, a in {1} do part.Touched:Connect(function() print(a) end) end"), 0)
		assert.eq(#check("while true do local n = 1 part.Touched:Connect(function() print(n) end) end"), 0)
		assert.eq(#check("for i = 1, 3 do part.Touched:Connect(function(hit) print(hit) end) end"), 1)
	end)

	suite:case("leaves a connect that is followed by break or return", function(assert)
		assert.eq(#check("while true do part.Touched:Connect(f) break end"), 0)
		assert.eq(#check("while true do if f then part.Touched:Connect(f) return end end"), 0)
		assert.eq(#check("while true do part.Touched:Connect(f) if f then break end end"), 1)
	end)

	suite:case("does not look inside a function written in the loop", function(assert)
		assert.eq(#check("while true do task.spawn(function() part.Touched:Connect(f) end) end"), 0)
		assert.eq(#check("for i = 1, 3 do local function g() part.Touched:Connect(f) end end"), 0)
	end)

	suite:case("leaves a connect outside any loop", function(assert)
		assert.eq(#check("part.Touched:Connect(f)"), 0)
		assert.eq(#check("local function g() part.Touched:Connect(f) end"), 0)
	end)
end)
