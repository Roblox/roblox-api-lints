--!strict
local test = require("@std/test")

local changedEventSingleProperty = require("@rules/changed_event_single_property")

local helpers = require("./helpers")
local violations = helpers.violations

local PART = 'local p = Instance.new("Part")\n'

local function check(src: string, globals: { [string]: unknown }?): { any }
	return violations(changedEventSingleProperty, src, nil, globals)
end

test.suite("changed_event_single_property", function(suite)
	suite:case("reports a callback that acts on one property", function(assert)
		local found = check(PART .. 'p.Changed:Connect(function(prop) if prop == "Position" then update() end end)')
		assert.eq(#found, 1)
		assert.eq(found[1].severity, "info")
		assert.eq(found[1].lintname, "changed_event_single_property")
		assert.neq(string.find(found[1].message, 'GetPropertyChangedSignal("Position")', 1, true), nil)
		assert.neq(found[1].target, nil)
		assert.eq(found[1].suggestedfix, nil)
	end)

	suite:case("reports the forms the same callback is written in", function(assert)
		local body = 'if prop == "Position" then update() end'
		assert.eq(#check(PART .. `p.Changed:Connect(function(prop: string) {body} end)`), 1)
		assert.eq(#check(PART .. `p.Changed:Connect(function(prop) \n{body}\nend)`), 1)
		assert.eq(#check(PART .. 'p.Changed:Connect(function(prop) if "Position" == prop then end end)'), 1)
		assert.eq(#check(PART .. 'p.Changed:Connect(function(prop) if (prop == "Position") then end end)'), 1)
		assert.eq(#check(PART .. `local c = p.Changed:Connect(function(prop) {body} end)`), 1)
		assert.eq(#check(PART .. `p.changed:Connect(function(prop) {body} end)`), 1)
		assert.eq(#check(`workspace.Changed:Connect(function(prop) if prop == "Gravity" then update() end end)`), 1)
		assert.eq(#check(`local function f(b: BasePart) b.Changed:Connect(function(prop) {body} end) end`), 1)
		assert.eq(#check(PART .. `p.Changed:connect(function(prop) {body} end)`), 1)
	end)

	suite:case("leaves a value class, whose Changed passes the new value", function(assert)
		local body = 'if v == "x" then update() end'
		assert.eq(#check(`local v = Instance.new("StringValue")\nv.Changed:Connect(function(v) {body} end)`), 0)
		assert.eq(#check(`local v = Instance.new("IntValue")\nv.Changed:Connect(function(v) {body} end)`), 0)
		-- A base class says nothing about which value class the variable holds.
		assert.eq(#check(`local function f(x: ValueBase) x.Changed:Connect(function(v) {body} end) end`), 0)
	end)

	suite:case("leaves a callback that does more than watch one property", function(assert)
		local function changed(callback: string): number
			return #check(PART .. `p.Changed:Connect({callback})`)
		end
		assert.eq(changed('function(prop) if prop == "A" then a() end b() end'), 0)
		assert.eq(changed('function(prop) b() if prop == "A" then a() end end'), 0)
		assert.eq(changed('function(prop) if prop == "A" then a() else b() end end'), 0)
		assert.eq(changed('function(prop) if prop == "A" then a() elseif prop == "B" then b() end end'), 0)
		assert.eq(changed('function(prop) if prop == "A" or prop == "B" then a() end end'), 0)
		assert.eq(changed('function(prop) if prop ~= "A" then return end a() end'), 0)
		assert.eq(changed('function(prop) if prop ~= "A" then a() end end'), 0)
		assert.eq(changed('function(prop) if other == "Position" then a() end end'), 0)
		assert.eq(changed('function(prop, other) if other == "Position" then a() end end'), 0)
		assert.eq(changed("function(prop) if prop == other then a() end end"), 0)
		assert.eq(changed("function(prop) if prop == 5 then a() end end"), 0)
		assert.eq(changed('function() if prop == "A" then a() end end'), 0)
		assert.eq(changed("function(prop) end"), 0)
		assert.eq(changed('function(prop) if (prop):lower() == "a" then a() end end'), 0)
		assert.eq(changed("handler"), 0)
		assert.eq(changed('function(prop) if prop == "A" then a() end end, extra'), 0)
	end)

	suite:case("leaves a comparison with a local that is not the parameter", function(assert)
		local src = PART
			.. 'local wanted = "Position"\np.Changed:Connect(function(prop) if wanted == "Position" then update() end end)'
		assert.eq(#check(src), 0)
	end)

	suite:case("leaves a string that is not a property of the receiver", function(assert)
		local function changed(property: string, receiver: string?): number
			local source = (receiver or PART)
				.. `p.Changed:Connect(function(prop) if prop == "{property}" then end end)`
			return #check(source)
		end
		assert.eq(changed("Position"), 1)
		-- `Changed` passes the canonical name, so a misspelling or a lowercase name is a callback that never acts, and
		-- `GetPropertyChangedSignal` would throw for it.
		assert.eq(changed("Positon"), 0)
		assert.eq(changed("position"), 0)
		-- A method or an event is not a property either.
		assert.eq(changed("Touched"), 0)
		assert.eq(changed("Destroy"), 0)
		assert.eq(changed("NotAThing"), 0)
		-- `Shape` is declared on `Part` only.
		assert.eq(changed("Shape"), 1)
		assert.eq(changed("Shape", 'local p = Instance.new("WedgePart")\n'), 0)
		-- A property from a subclass is accepted for a receiver typed as its base class.
		assert.eq(changed("Shape", "local p: BasePart = nil\n"), 1)
		assert.eq(changed("Positon", "local p: BasePart = nil\n"), 0)
	end)

	suite:case("leaves a type-level typeof, which is never evaluated", function(assert)
		local body = 'function(prop) if prop == "Position" then update() end end'
		assert.eq(#check(PART .. `type C = typeof(p.Changed:Connect({body}))`), 0)
		assert.eq(#check(PART .. `local c: typeof(p.Changed:Connect({body})) = nil`), 0)
		assert.eq(#check(PART .. `local c = typeof(p.Changed:Connect({body}))`), 1)
	end)

	suite:case("leaves other events and receivers", function(assert)
		local body = 'function(prop) if prop == "Position" then update() end end'
		assert.eq(#check(PART .. `p.Touched:Connect({body})`), 0)
		assert.eq(#check(PART .. `p:GetPropertyChangedSignal("Position"):Connect({body})`), 0)
		assert.eq(#check(PART .. `p.Changed:Wait({body})`), 0)
		assert.eq(#check(`unknown.Changed:Connect({body})`), 0)
		assert.eq(#check(PART .. `;(p :: any).Changed:Connect({body})`), 0)
		assert.eq(#check(`local t = \{\}\nt.Changed:Connect({body})`), 0)
		assert.eq(#check(`local Instance = \{\}\nlocal p = Instance.new("Part")\np.Changed:Connect({body})`), 0)
		assert.eq(#check(`Changed:Connect({body})`), 0)
	end)

	suite:case("reads the event from the docs", function(assert)
		local src = PART .. 'p.Changed:Connect(function(prop) if prop == "Anchored" then update() end end)'
		assert.eq(#check(src, helpers.docsOnly()), 1)
		assert.eq(
			#check(PART .. 'p.Changed:Connect(function(prop) if prop == "Nope" then end end)', helpers.docsOnly()),
			0
		)
	end)

	suite:case("known gaps", function(assert)
		local body = 'function(prop) if prop == "Position" then update() end end'
		assert.eq(#check(PART .. `local ev = p.Changed\nev:Connect({body})`), 0)
		assert.eq(#check(PART .. `p.Changed:Once({body})`), 0)
		assert.eq(#check(PART .. `p.Changed:ConnectParallel({body})`), 0)
		assert.eq(#check(PART .. 'p.Changed:Connect(function(prop) if prop ~= "Position" then return end go() end)'), 0)
	end)
end)
