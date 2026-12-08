--!strict
local test = require("@std/test")

local connectInLoop = require("@rules/connect_in_loop")

local helpers = require("./helpers")
local violations = helpers.violations

local PRELUDE =
	'local Players = game:GetService("Players")\nlocal part = Instance.new("Part")\nlocal function f() end\n'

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
		assert.eq(#check("local c\nwhile true do c = part.Touched:Connect(f) if c.Connected then break end end"), 0)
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

	suite:case("follows a signal held in a local that never changes", function(assert)
		local found = check("local touched = part.Touched\nwhile true do touched:Connect(f) end")
		assert.eq(#found, 1)
		assert.neq(string.find(found[1].message, "BasePart.Touched:Connect()", 1, true), nil)
		assert.eq(#check("local a = part.Touched\nlocal b = a\nwhile true do b:Connect(f) end"), 1)
		assert.eq(#check('local sig = part:GetPropertyChangedSignal("Name")\nfor i = 1, 3 do sig:Connect(f) end'), 1)
		assert.eq(#check("local sig = Players.PlayerAdded\nwhile true do task.wait() sig:Connect(f) end"), 1)
		-- Kept, or a handler that differs per pass, is still left alone.
		assert.eq(#check("local sig = part.Touched\nwhile true do local c = sig:Connect(f) end"), 0)
		assert.eq(#check("local sig = part.Touched\nfor _, a in {1} do sig:Connect(function() print(a) end) end"), 0)
	end)

	suite:case("leaves a signal local the loop declares or the file assigns", function(assert)
		assert.eq(#check("while true do local sig = part.Touched sig:Connect(f) end"), 0)
		assert.eq(#check("local sig = part.Touched\nwhile true do sig:Connect(f) sig = part.Changed end"), 0)
		assert.eq(#check("local sig = part.Touched\nfunction sig() end\nwhile true do sig:Connect(f) end"), 0)
		-- A local with no value, or one set to something that is not a signal, is not followed.
		assert.eq(#check("local sig\nwhile true do sig:Connect(f) end"), 0)
		assert.eq(#check("local sig = part.Name\nwhile true do sig:Connect(f) end"), 0)
		assert.eq(#check("local sig = getSignal()\nwhile true do sig:Connect(f) end"), 0)
		-- A signal read off a per-pass instance differs each time, even through a local.
		assert.eq(#check("for _, p: BasePart in {part} do local sig = p.Touched sig:Connect(f) end"), 0)
		assert.eq(
			#check("for _, p: BasePart in {part} do local sig = p.Touched while true do sig:Connect(f) end end"),
			1
		)
	end)

	suite:case("leaves a receiver it cannot prove is an event", function(assert)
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

	suite:case("reports a connection that each pass overwrites", function(assert)
		local found = check("local conn\nwhile true do conn = part.Touched:Connect(f) end")
		assert.eq(#found, 1)
		assert.eq(found[1].severity, "warning")
		assert.neq(string.find(found[1].message, "BasePart.Touched:Connect()", 1, true), nil)
		assert.neq(string.find(found[1].message, "`conn`", 1, true), nil)
		assert.eq(#check("local conn\nfor i = 1, 3 do conn = part.Touched:Connect(f) end"), 1)
		assert.eq(#check("local conn\nwhile true do conn = part.Touched:Connect(f) :: RBXScriptConnection end"), 1)
		-- Inside a function, with the signal in a local.
		assert.eq(
			#check(
				"local sig = part.Touched\nlocal conn\nlocal function run() while true do conn = sig:Connect(f) end end"
			),
			1
		)
		-- The last connection is disconnected after the loop, but the earlier ones are not.
		assert.eq(#check("local conn\nfor i = 1, 3 do conn = part.Touched:Connect(f) end\nconn:Disconnect()"), 1)
		-- The same inside the function that holds the loop: its own reads do not silence it.
		assert.eq(
			#check(
				"local function run()\n\tlocal conn\n\tfor i = 1, 3 do conn = part.Touched:Connect(f) end\n\tconn:Disconnect()\nend"
			),
			1
		)
		assert.eq(
			#check(
				"local function run()\n\tlocal conn\n\tif conn then end\n\twhile true do conn = part.Touched:Connect(f) end\nend"
			),
			1
		)
		-- `typeof` is erased, so naming the local there is not a read.
		assert.eq(#check("local conn\nwhile true do conn = part.Touched:Connect(f) type C = typeof(conn) end"), 1)
		-- The implicit `self` of a method has no name token. Naming it in the message must not throw.
		local method = check("function C:run()\n\twhile true do self = workspace.ChildAdded:Connect(f) end\nend")
		assert.eq(#method, 1)
		assert.neq(string.find(method[1].message, "`self`", 1, true), nil)
		assert.eq(
			#check(
				"local conn\nlocal function stop(c: typeof(conn)) end\nwhile true do conn = part.Touched:Connect(f) end"
			),
			1
		)
	end)

	suite:case("leaves an overwritten connection that something may disconnect", function(assert)
		-- Another function reads it, even when the loop is inside a function too.
		assert.eq(
			#check(
				"local conn\nlocal function stop() conn:Disconnect() end\nlocal function run()\n\twhile true do conn = part.Touched:Connect(f) end\nend"
			),
			0
		)
		-- The chunk is another scope, so a read there can disconnect a connection a function overwrites.
		assert.eq(
			#check(
				"local conn\nlocal function run()\n\twhile true do conn = part.Touched:Connect(f) end\nend\nconn:Disconnect()"
			),
			0
		)
		assert.eq(
			#check(
				"local function run()\n\tlocal conn\n\twhile true do conn = part.Touched:Connect(f) task.defer(function() conn:Disconnect() end) end\nend"
			),
			0
		)
		assert.eq(
			#check("local conn\nwhile true do if conn then conn:Disconnect() end conn = part.Touched:Connect(f) end"),
			0
		)
		assert.eq(#check("local conn\nwhile true do conn = part.Touched:Connect(f) conn:Disconnect() end"), 0)
		assert.eq(#check("local conn\nwhile true do conn = part.Touched:Connect(f) cleanup(conn) end"), 0)
		assert.eq(
			#check("local conn\nwhile true do if f() then conn:Disconnect() end conn = part.Touched:Connect(f) end"),
			0
		)
		assert.eq(#check("local conn\nwhile true do conn = part.Touched:Connect(f) conn = nil end"), 1)
		-- A function that disconnects it, called from the loop or kept for later.
		assert.eq(
			#check(
				"local conn\nlocal function stop() if conn then conn:Disconnect() end end\nwhile true do stop() conn = part.Touched:Connect(f) end"
			),
			0
		)
		assert.eq(
			#check(
				"local conn\nwhile true do conn = part.Touched:Connect(f) task.delay(1, function() conn:Disconnect() end) end"
			),
			0
		)
		-- The loop's own condition is a read too: this one runs once.
		assert.eq(#check("local conn\nwhile not conn do conn = part.Touched:Connect(f) end"), 0)
		assert.eq(#check("local conn\nrepeat conn = part.Touched:Connect(f) until conn.Connected"), 0)
	end)

	suite:case("leaves an overwritten connection it cannot judge", function(assert)
		-- A table field, a global, a local the loop declares, a multiple assignment.
		assert.eq(#check("local t = {}\nwhile true do t.conn = part.Touched:Connect(f) end"), 0)
		assert.eq(#check("while true do conn = part.Touched:Connect(f) end"), 0)
		assert.eq(#check("while true do local conn conn = part.Touched:Connect(f) end"), 0)
		assert.eq(#check("local a, b\nwhile true do a, b = part.Touched:Connect(f), 1 end"), 0)
		assert.eq(#check("local conn\nwhile true do conn += part.Touched:Connect(f) end"), 0)
		-- Branches: a connect that runs once, or only on a changing condition.
		assert.eq(#check("local conn\nwhile true do conn = part.Touched:Connect(f) break end"), 0)
		assert.eq(#check("local conn\nwhile true do if not conn then conn = part.Touched:Connect(f) end end"), 0)
		assert.eq(#check("local conn\nfor i = 1, 3 do if i == 1 then conn = part.Touched:Connect(f) end end"), 0)
		-- A different receiver or handler each pass.
		assert.eq(#check("local conn\nfor _, p: BasePart in {part} do conn = p.Touched:Connect(f) end"), 0)
		assert.eq(#check("local conn\nfor _, a in {1} do conn = part.Touched:Connect(function() print(a) end) end"), 0)
		-- Not a connect.
		assert.eq(#check("local conn\nwhile true do conn = part.Touched:Once(f) end"), 0)
		assert.eq(#check("local conn\nwhile true do conn = f() end"), 0)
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

	suite:case("leaves a connect guarded by a flag the block sets", function(assert)
		-- The one-shot flag.
		assert.eq(
			#check(
				"local connected = false\nwhile true do task.wait(1) if not connected then connected = true Players.PlayerAdded:Connect(f) end end"
			),
			0
		)
		assert.eq(
			#check(
				"local state = {}\nwhile true do if not state.on then state.on = true part.Touched:Connect(f) end end"
			),
			0
		)
		assert.eq(#check("while true do if not done and f() then done = true part.Touched:Connect(f) end end"), 0)
		-- The flag may be set after the connect, or in a later branch.
		assert.eq(#check("local on = false\nwhile true do if not on then part.Touched:Connect(f) on = true end end"), 0)
		assert.eq(#check("local n = 0\nwhile true do if n < 3 then n += 1 part.Touched:Connect(f) end end"), 0)
		assert.eq(
			#check("local on = false\nwhile true do if on then else on = true part.Touched:Connect(f) end end"),
			0
		)
		-- The counter or key against a constant is true on one pass.
		assert.eq(#check("for i = 1, 3 do if i == 1 then part.Touched:Connect(f) end end"), 0)
		assert.eq(#check("for i = 1, 3 do if 1 == i then part.Touched:Connect(f) end end"), 0)
		-- A negative literal is a number too.
		assert.eq(#check("for i = -2, 2 do if i == -1 then part.Touched:Connect(f) end end"), 0)
		assert.eq(#check("for i = -2, 2 do if -1 == i then part.Touched:Connect(f) end end"), 0)
		-- A condition that is the same on every pass does not stop the repeat.
		assert.eq(#check("local on = true\nwhile true do if on then part.Touched:Connect(f) end end"), 1)
	end)

	suite:case("reports a connect under a condition it cannot judge as info", function(assert)
		local found = check("while true do if f() then part.Touched:Connect(f) end end")
		assert.eq(#found, 1)
		assert.eq(found[1].severity, "info")
		assert.neq(string.find(found[1].message, "BasePart.Touched:Connect() may run on every pass", 1, true), nil)
		assert.eq(check("while true do part.Touched:Connect(f) end")[1].severity, "warning")
		assert.eq(#check("while true do if part.Anchored then part.Touched:Connect(f) end end"), 1)
		assert.eq(#check("for i = 1, 3 do if i > 0 then part.Touched:Connect(f) end end"), 1)
		assert.eq(#check("for i = 1, 3 do if i ~= 1 then part.Touched:Connect(f) end end"), 1)
		assert.eq(#check("while true do if state.ready then part.Touched:Connect(f) end end"), 1)
		-- An unknown global may be set from another file.
		assert.eq(#check("while true do if debugMode then part.Touched:Connect(f) end end"), 1)
		-- A condition that is not a comparison (a call, an index, a local) under a numeric `for` is judged like any other.
		assert.eq(#check("for i = 1, 3 do if f() then part.Touched:Connect(f) end end"), 1)
		assert.eq(#check("for i = 1, #list do if list[i] then part.Touched:Connect(f) end end"), 1)
		assert.eq(#check("for i = 1, 3 do if i then part.Touched:Connect(f) end end"), 1)
		assert.eq(#check("for i = 1, 3 do if part.Anchored then part.Touched:Connect(f) end end"), 1)
		-- The branches after an `i == 1` run on every other pass.
		assert.eq(#check("for i = 1, 3 do if i == 1 then else part.Touched:Connect(f) end end"), 1)
		assert.eq(#check("for i = 1, 3 do if i == 1 then elseif i == 2 then part.Touched:Connect(f) end end"), 1)
		-- Only a numeric `for` counter the body leaves alone is one-pass: another iterator can repeat a value.
		assert.eq(#check('for word in text:gmatch("%a+") do if word == "on" then part.Touched:Connect(f) end end'), 1)
		assert.eq(#check("for _, k in items do if k == 1 then part.Touched:Connect(f) end end"), 1)
		assert.eq(#check("for i = 1, 3 do i = 1 if i == 1 then part.Touched:Connect(f) end end"), 1)
		-- Only the branch that sets the flag is one-shot; the others run on every later pass.
		assert.eq(
			#check("local on = false\nwhile true do if not on then on = true else part.Touched:Connect(f) end end"),
			1
		)
		assert.eq(#check("local n = 0\nwhile true do if n < 3 then n += 1 else part.Touched:Connect(f) end end"), 1)
		assert.eq(
			#check(
				"local on = false\nwhile true do if not on then on = true elseif f() then part.Touched:Connect(f) end end"
			),
			1
		)
		assert.eq(
			check("local on = false\nwhile true do if not on then on = true else part.Touched:Connect(f) end end")[1].severity,
			"info"
		)
		-- Not a loop counter, or not a constant.
		assert.eq(#check("for i = 1, 3 do local n = f() if n == 1 then part.Touched:Connect(f) end end"), 1)
		assert.eq(#check("for i = 1, 3 do if i == f() then part.Touched:Connect(f) end end"), 1)
		-- A connection stored over the last one is judged the same way.
		local kept = check("local conn\nwhile true do if f() then conn = part.Touched:Connect(f) end end")
		assert.eq(#kept, 1)
		assert.eq(kept[1].severity, "info")
	end)

	suite:case(
		"stays silent under a one-shot guard or an exit, and keeps a warning an inner loop earns",
		function(assert)
			assert.eq(#check("while true do if f() then part.Touched:Connect(f) break end end"), 0)
			assert.eq(
				#check(
					"local on = false\nwhile true do if not on then on = true if f() then part.Touched:Connect(f) end end end"
				),
				0
			)
			-- An inner loop repeats the connect whatever the outer guard says, so that stays a warning.
			local inner = check("while true do if f() then while true do part.Touched:Connect(f) end end end")
			assert.eq(#inner, 1)
			assert.eq(inner[1].severity, "warning")
		end
	)

	suite:case(
		"warns for a connect an inner loop runs once, since the outer loop enters it every pass",
		function(assert)
			local firstPass =
				check("while true do for i = 1, 3 do if i == 1 then Players.PlayerAdded:Connect(f) end end end")
			assert.eq(#firstPass, 1)
			assert.eq(firstPass[1].severity, "warning")
			assert.eq(
				check("for _, x in {1, 2} do for i = 1, n do if 1 == i then part.Touched:Connect(f) end end end")[1].severity,
				"warning"
			)
			-- A value other than the start may never come up, and a step can skip it.
			assert.eq(
				check("while true do for i = 1, 3 do if i == 2 then part.Touched:Connect(f) end end end")[1].severity,
				"info"
			)
			assert.eq(
				check("while true do for i = 1, 3, 2 do if i == 1 then part.Touched:Connect(f) end end end")[1].severity,
				"info"
			)
			assert.eq(#check("while true do for i = 3, 1 do if i == 3 then part.Touched:Connect(f) end end end"), 1)
			assert.eq(
				check("while true do for i = 3, 1 do if i == 3 then part.Touched:Connect(f) end end end")[1].severity,
				"info"
			)
			-- The branches after it, and a counter the body reassigns, stay unjudged.
			assert.eq(
				check("while true do for i = 1, 3 do if i == 1 then else part.Touched:Connect(f) end end end")[1].severity,
				"info"
			)
			assert.eq(
				check("while true do for i = 1, 3 do i = 1 if i == 1 then part.Touched:Connect(f) end end end")[1].severity,
				"info"
			)
		end
	)

	suite:case("follows a local function the loop calls, one call deep", function(assert)
		local setup = "local function setup() part.Touched:Connect(f) end\n"
		local found = check(setup .. "while true do setup() end")
		assert.eq(#found, 1)
		assert.eq(found[1].severity, "warning")
		assert.neq(string.find(found[1].message, "runs on every pass of a loop that calls `setup()`", 1, true), nil)
		-- Once however many loops call it, and info under a condition the loop cannot judge.
		assert.eq(#check(setup .. "while true do setup() end\nfor i = 1, 3 do setup() setup() end"), 1)
		assert.eq(check(setup .. "while true do if f() then setup() end end")[1].severity, "info")
		-- A `return` ends only the call.
		assert.eq(#check("local function setup() part.Touched:Connect(f) return end\nwhile true do setup() end"), 1)
		-- The function's own guard still counts, and so does the loop's guard or exit around the call.
		assert.eq(
			#check(
				"local on = false\nlocal function setup() if not on then on = true part.Touched:Connect(f) end end\nwhile true do setup() end"
			),
			0
		)
		assert.eq(#check(setup .. "local on = false\nwhile true do if not on then on = true setup() end end"), 0)
		assert.eq(#check(setup .. "while true do setup() break end"), 0)
	end)

	suite:case("leaves a called function whose connect depends on the call", function(assert)
		-- A receiver or handler from a parameter, or a local the function makes, is new on each call.
		assert.eq(#check("local function setup(p) p.Touched:Connect(f) end\nwhile true do setup(part) end"), 0)
		assert.eq(#check("local function setup(g) part.Touched:Connect(g) end\nwhile true do setup(f) end"), 0)
		assert.eq(
			#check("local function setup(...) part.Touched:Connect(...) end\nfor _, h in handlers do setup(h) end"),
			0
		)
		-- Inside the loop itself, `...` is the enclosing function's, the same on every pass.
		assert.eq(#check("local function run(...) while true do part.Touched:Connect(...) end end"), 1)
		assert.eq(
			#check(
				"local function setup() local p = Instance.new('Part') p.Touched:Connect(f) end\nwhile true do setup() end"
			),
			0
		)
		assert.eq(
			#check("local function setup() part.Touched:Connect(function() end) end\nwhile true do setup() end"),
			1
		)
		-- A kept connection may be read by the caller.
		assert.eq(
			#check("local conn\nlocal function setup() conn = part.Touched:Connect(f) end\nwhile true do setup() end"),
			0
		)
		-- Only a never-reassigned local function, not one the loop defines, and never two calls deep.
		assert.eq(
			#check("local function setup() part.Touched:Connect(f) end\nsetup = nil\nwhile true do setup() end"),
			0
		)
		assert.eq(#check("while true do local function setup() part.Touched:Connect(f) end setup() end"), 0)
		assert.eq(
			#check(
				"local function inner() part.Touched:Connect(f) end\nlocal function setup() inner() end\nwhile true do setup() end"
			),
			0
		)
		assert.eq(#check("local setup = function() part.Touched:Connect(f) end\nwhile true do setup() end"), 0)
	end)

	suite:case("judges what follows an early exit as the else of its if", function(assert)
		-- A guard that exits once it is set runs the rest once.
		assert.eq(
			#check("local done = false\nwhile true do if done then break end done = true part.Touched:Connect(f) end"),
			0
		)
		assert.eq(
			#check(
				"local done = false\nwhile true do task.wait() if done then continue end done = true part.Touched:Connect(f) end"
			),
			0
		)
		assert.eq(
			#check(
				"local done = false\nlocal function init() if done then return end done = true part.Touched:Connect(f) end\nwhile true do init() end"
			),
			0
		)
		-- A guard keyed by a value the loop or call makes new runs once per key.
		assert.eq(
			check(
				"local seen = {}\nfor _, p in players do if seen[p] then continue end seen[p] = true part.Touched:Connect(f) end"
			)[1].severity,
			"info"
		)
		assert.eq(
			check(
				"local seen = {}\nlocal function track(p) if seen[p] then return end seen[p] = true part.Touched:Connect(f) end\nfor _, p in players do track(p) end"
			)[1].severity,
			"info"
		)
		assert.eq(
			check(
				'local state = {}\nwhile true do if state.ready then continue end state["used"] = true part.Touched:Connect(f) end'
			)[1].severity,
			"info"
		)
		-- An exit under a condition that sets nothing is unjudged, and a constant one does not stop the repeat.
		local unjudged = check("while true do if f() then continue end part.Touched:Connect(f) end")
		assert.eq(#unjudged, 1)
		assert.eq(unjudged[1].severity, "info")
		assert.eq(
			check("local on = true\nwhile true do if on then continue end part.Touched:Connect(f) end")[1].severity,
			"warning"
		)
		-- Only an `if` whose only branch exits; an `else` runs the rest too.
		assert.eq(
			check(
				"local done = false\nwhile true do if done then continue else print() end done = true part.Touched:Connect(f) end"
			)[1].severity,
			"warning"
		)
	end)

	suite:case("counts a guard only when the block sets what the condition reads", function(assert)
		-- A different field of the same table.
		local field =
			check("local item = {}\nwhile true do if item.ready then item.used = true part.Touched:Connect(f) end end")
		assert.eq(#field, 1)
		assert.eq(field[1].severity, "info")
		assert.eq(
			check("while true do if self.enabled then self.lastTick = os.clock() part.Touched:Connect(f) end end")[1].severity,
			"info"
		)
		-- A value the loop makes new is a new guard each pass.
		local fresh =
			check("for _, item in items do if not item.ready then item.ready = true part.Touched:Connect(f) end end")
		assert.eq(#fresh, 1)
		assert.eq(fresh[1].severity, "info")
		assert.eq(
			check("while true do local done = false if not done then done = true part.Touched:Connect(f) end end")[1].severity,
			"info"
		)
		-- A write in a handler the block defines may never run.
		assert.eq(
			check(
				"local on = false\nwhile true do if not on then task.defer(function() on = true end) part.Touched:Connect(f) end end"
			)[1].severity,
			"info"
		)
		-- Replacing the table, writing a dynamic key, or adding to what the condition inspects all set it.
		assert.eq(
			#check(
				"local state = {}\nwhile true do if not state.on then state = { on = true } part.Touched:Connect(f) end end"
			),
			0
		)
		assert.eq(
			#check("local seen = {}\nwhile true do if not seen.a then seen[key] = true part.Touched:Connect(f) end end"),
			0
		)
		assert.eq(
			#check(
				"local conns = {}\nwhile true do if next(conns) == nil then conns.touched = true part.Touched:Connect(f) end end"
			),
			0
		)
		assert.eq(
			#check(
				"local state = {}\nwhile true do if not state.a.b then state.a.b = true part.Touched:Connect(f) end end"
			),
			0
		)
		-- A literal key is a field like any other.
		assert.eq(
			check(
				'local state = {}\nwhile true do if state.ready then state["used"] = true part.Touched:Connect(f) end end'
			)[1].severity,
			"info"
		)
		assert.eq(
			#check(
				'local state = {}\nwhile true do if not state["on"] then state.on = true part.Touched:Connect(f) end end'
			),
			0
		)
		-- A key the loop makes new is a new guard each pass: one handler per player.
		local perKey = check(
			"local seen = {}\nfor _, p in players do if not seen[p] then seen[p] = true part.Touched:Connect(f) end end"
		)
		assert.eq(#perKey, 1)
		assert.eq(perKey[1].severity, "info")
		assert.eq(
			#check(
				"local seen = {}\nfor _, p in players do if not seen[k] then seen[k] = true part.Touched:Connect(f) end end"
			),
			0
		)
	end)

	suite:case("does not trust a property read or child lookup to be the same instance", function(assert)
		local player = "local player = Players.LocalPlayer\n"
		assert.eq(
			#check(
				player
					.. "while true do player.CharacterAdded:Wait() player.Character.PrimaryPart.Touched:Connect(f) end"
			),
			0
		)
		assert.eq(
			#check(
				player .. 'while true do (player.Character:WaitForChild("Humanoid") :: Humanoid).Died:Connect(f) end'
			),
			0
		)
		assert.eq(#check('while true do workspace:FindFirstChildOfClass("Folder").ChildAdded:Connect(f) end'), 0)
		assert.eq(#check("while true do workspace.CurrentCamera.Changed:Connect(f) end"), 0)
		-- The player itself is a local that never changes.
		assert.eq(#check(player .. "while true do player.CharacterAdded:Connect(f) end"), 1)
		assert.eq(#check("while true do game.Players.PlayerAdded:Connect(f) end"), 1)
		assert.eq(#check("while true do workspace.ChildAdded:Connect(f) end"), 1)
	end)

	suite:case("does not trust a global the file assigns", function(assert)
		assert.eq(
			#check(
				'for _, attr in {"A", "B"} do signalName = attr part:GetAttributeChangedSignal(signalName):Connect(f) end'
			),
			0
		)
		assert.eq(
			#check("current = part\nwhile true do (current :: BasePart).Touched:Connect(f) current = part:Clone() end"),
			0
		)
		assert.eq(#check("function current() end\nwhile true do (current :: BasePart).Touched:Connect(f) end"), 0)
		assert.eq(#check("while true do (current :: BasePart).Touched:Connect(f) end"), 1)
	end)

	suite:case("skips a loop that runs at most once, but still checks the loops inside it", function(assert)
		assert.eq(#check("repeat part.Touched:Connect(f) until true"), 0)
		assert.eq(#check("while false do part.Touched:Connect(f) end"), 0)
		assert.eq(#check("for i = 1, 1 do part.Touched:Connect(f) end"), 0)
		assert.eq(#check("for i = 3, 1 do part.Touched:Connect(f) end"), 0)
		assert.eq(#check("for i = 1, 3, 2 do part.Touched:Connect(f) end"), 1)
		assert.eq(#check("repeat part.Touched:Connect(f) until false"), 1)
		assert.eq(#check("repeat while true do part.Touched:Connect(f) end until true"), 1)
	end)

	suite:case("counts a break only for the loop it leaves", function(assert)
		-- The inner loop connects once per entry, but the outer loop enters it three times.
		assert.eq(#check("for i = 1, 3 do while true do part.Touched:Connect(f) break end end"), 1)
		assert.eq(#check("for i = 1, 3 do while true do part.Touched:Connect(f) return end end"), 0)
		assert.eq(#check("while true do while true do part.Touched:Connect(f) break end break end"), 0)
	end)

	suite:case("matches the lowercase connect alias", function(assert)
		local found = check("while true do workspace.ChildAdded:connect(f) end")
		assert.eq(#found, 1)
		assert.neq(string.find(found[1].message, "Instance.ChildAdded:Connect()", 1, true), nil)
	end)

	suite:case("leaves a handler the loop defines or reassigns", function(assert)
		assert.eq(#check("while true do local function onTouch() end part.Touched:Connect(onTouch) end"), 0)
		assert.eq(#check("while true do function onTouch() end part.Touched:Connect(onTouch) end"), 0)
		assert.eq(#check("local M = {}\nwhile true do function M.onTouch() end part.Touched:Connect(M.onTouch) end"), 0)
		assert.eq(
			#check(
				"local handler\nfor _, a in {1} do handler = function() print(a) end part.Touched:Connect(handler) end"
			),
			0
		)
		-- A handler defined before the loop is the same one each pass.
		assert.eq(#check("local function onTouch() end\nwhile true do part.Touched:Connect(onTouch) end"), 1)
	end)
end)

-- Every case below is a real leak the rule does not report today, because telling it apart from the exempt cases
-- above needs more analysis than the rule does. They assert 0 on purpose: the rule favors missing a leak over
-- reporting a connect that is fine. When one of these starts being found, this test fails; move the case into the
-- suite above and change its count to 1. The plan for each is in the header of src/rules/connect_in_loop.luau.
test.suite("connect_in_loop known gaps", function(suite)
	suite:case("misses a connect in an event handler that fires repeatedly", function(assert)
		assert.eq(#check('game:GetService("RunService").Heartbeat:Connect(function() part.Touched:Connect(f) end)'), 0)
		assert.eq(#check("Players.PlayerAdded:Connect(function(p) Players.PlayerRemoving:Connect(f) end)"), 0)
	end)

	suite:case("misses an event read through a property chain or child lookup that does not change", function(assert)
		assert.eq(#check("while true do workspace.CurrentCamera.Changed:Connect(f) end"), 0)
		assert.eq(#check('while true do workspace:FindFirstChild("Folder").ChildAdded:Connect(f) end'), 0)
		assert.eq(
			#check("local player = Players.LocalPlayer\nwhile true do player.PlayerGui.ChildAdded:Connect(f) end"),
			0
		)
	end)

	suite:case("misses an event on a service named by a variable", function(assert)
		assert.eq(#check("local n = 'Players'\nwhile true do game:GetService(n).PlayerAdded:Connect(f) end"), 0)
	end)

	suite:case("misses a connect on a receiver the class resolver cannot follow", function(assert)
		assert.eq(#check("local function getPart() return part end\nwhile true do getPart().Touched:Connect(f) end"), 0)
		assert.eq(#check("local parts = { part }\nwhile true do parts[1].Touched:Connect(f) end"), 0)
	end)
end)
