-- Checks WCAG 2.1 contrast ratio when both `TextColor3` and `BackgroundColor3` are statically set.

local api = require("@api")
local datatypeCall = require("@util/datatype_call")
local lintTypes = require("@std/commands/lint/types")
local literal = require("@util/literal")
local path = require("@std/path")
local resolve = require("@util/resolve")
local syntax = require("@std/syntax")
local violation = require("@util/violation")
local visitor = require("@std/syntax/visitor")
local writes = require("@util/writes")

local name = "gui_color_contrast"

local DEFAULT_MIN_RATIO = 4.5
local WCAG_URL = "https://www.w3.org/TR/WCAG21/#contrast-minimum"

type RGB = { r: number, g: number, b: number }

local function clamp01(value: number): number
	if value < 0 then
		return 0
	elseif value > 1 then
		return 1
	end
	return value
end

local function parseHex(raw: string): RGB?
	local hex = if raw:sub(1, 1) == "#" then raw:sub(2) else raw
	if #hex == 6 and hex:match("^%x+$") then
		local r = tonumber(hex:sub(1, 2), 16)
		local g = tonumber(hex:sub(3, 4), 16)
		local b = tonumber(hex:sub(5, 6), 16)
		if r and g and b then
			return { r = r / 255, g = g / 255, b = b / 255 }
		end
	elseif #hex == 3 and hex:match("^%x+$") then
		local r = tonumber(hex:sub(1, 1), 16)
		local g = tonumber(hex:sub(2, 2), 16)
		local b = tonumber(hex:sub(3, 3), 16)
		if r and g and b then
			return { r = (r * 17) / 255, g = (g * 17) / 255, b = (b * 17) / 255 }
		end
	end
	return nil
end

local function hsvToRgb(h: number, s: number, v: number): RGB
	local hh = (h % 1) * 6
	local ss = clamp01(s)
	local vv = clamp01(v)
	local c = vv * ss
	local x = c * (1 - math.abs((hh % 2) - 1))
	local m = vv - c
	local r, g, b = 0, 0, 0
	if hh < 1 then
		r, g, b = c, x, 0
	elseif hh < 2 then
		r, g, b = x, c, 0
	elseif hh < 3 then
		r, g, b = 0, c, x
	elseif hh < 4 then
		r, g, b = 0, x, c
	elseif hh < 5 then
		r, g, b = x, 0, c
	else
		r, g, b = c, 0, x
	end
	return { r = r + m, g = g + m, b = b + m }
end

local function evalColor(expr: syntax.CstExpr, resolver: resolve.Resolver, depth: number?): RGB?
	local level = depth or 0
	if level > 8 then
		return nil
	end
	local inner = literal.unwrap(expr)
	if inner.tag == "local" then
		local init = resolver.initializerOf(inner)
		return if init then evalColor(init, resolver, level + 1) else nil
	end
	if inner.tag ~= "call" then
		return nil
	end
	local datatype, method, args = datatypeCall.staticName(inner :: syntax.CstExprCall)
	if datatype ~= "Color3" or not method or not args then
		return nil
	end

	if method == "new" then
		if #args == 0 then
			return { r = 0, g = 0, b = 0 }
		elseif #args == 3 then
			local r = datatypeCall.numberValue(args[1])
			local g = datatypeCall.numberValue(args[2])
			local b = datatypeCall.numberValue(args[3])
			-- Skip out-of-range `Color3.new` values (such as 0-255); `color3_new_out_of_range` owns those.
			if r and g and b and r >= 0 and r <= 1 and g >= 0 and g <= 1 and b >= 0 and b <= 1 then
				return { r = r, g = g, b = b }
			end
		end
	elseif method == "fromRGB" then
		if #args == 0 then
			return { r = 0, g = 0, b = 0 }
		elseif #args <= 3 then
			local r = datatypeCall.numberValue(args[1])
			local g = if args[2] then datatypeCall.numberValue(args[2]) else 0
			local b = if args[3] then datatypeCall.numberValue(args[3]) else 0
			if r and g and b then
				return { r = clamp01(r / 255), g = clamp01(g / 255), b = clamp01(b / 255) }
			end
		end
	elseif method == "fromHex" then
		if #args == 1 then
			local arg = literal.of(args[1])
			if arg and arg.kind == "string" and arg.text then
				return parseHex(arg.text)
			end
		end
	elseif method == "fromHSV" then
		if #args == 3 then
			local h = datatypeCall.numberValue(args[1])
			local s = datatypeCall.numberValue(args[2])
			local v = datatypeCall.numberValue(args[3])
			if h and s and v then
				return hsvToRgb(h, s, v)
			end
		end
	end
	return nil
end

local function linearize(channel: number): number
	if channel <= 0.04045 then
		return channel / 12.92
	end
	return ((channel + 0.055) / 1.055) ^ 2.4
end

local function relativeLuminance(rgb: RGB): number
	return 0.2126 * linearize(rgb.r) + 0.7152 * linearize(rgb.g) + 0.0722 * linearize(rgb.b)
end

local function contrastRatio(a: RGB, b: RGB): number
	local la = relativeLuminance(a)
	local lb = relativeLuminance(b)
	local lighter = math.max(la, lb)
	local darker = math.min(la, lb)
	return (lighter + 0.05) / (darker + 0.05)
end

local function isOpaqueOne(expr: syntax.CstExpr): boolean
	local n = datatypeCall.numberValue(expr)
	return n ~= nil and n >= 1
end

local function tableKey(item: any): string?
	if item.kind == "record" then
		return (item.key :: any).text
	elseif item.kind == "general" then
		local lit = literal.of(item.key)
		if lit and lit.kind == "string" then
			return lit.text
		end
	end
	return nil
end

local function lint(
	root: syntax.CstStatBlock,
	sourcepath: path.Path?,
	context: lintTypes.RuleContext
): { lintTypes.LintViolation }
	api.use(context)
	local violations = {}
	local resolver = resolve.create(root)
	local minRatio = if type(context.options.minRatio) == "number"
		then context.options.minRatio :: number
		else DEFAULT_MIN_RATIO

	local function reportIfLow(textColor: RGB, bgColor: RGB, location: syntax.Span)
		local ratio = contrastRatio(textColor, bgColor)
		if ratio + 1e-6 < minRatio then
			table.insert(
				violations,
				violation(
					name,
					sourcepath,
					location,
					string.format(
						"`TextColor3` and `BackgroundColor3` have a WCAG contrast ratio of %.2f:1, below the minimum %g:1.",
						math.floor(ratio * 100) / 100,
						minRatio
					),
					"warning",
					WCAG_URL
				)
			)
		end
	end

	local v = visitor.create()

	-- Table literals: `StyleRule:SetProperties({ TextColor3 = ..., BackgroundColor3 = ... })` and UI component props.
	v.visitExprTable = function(node: syntax.CstExprTable)
		local textColor: RGB? = nil
		local bgColor: RGB? = nil
		local textLoc: syntax.Span? = nil
		local bgTransparent = false
		local textTransparent = false

		for _, item in node.entries do
			local key = tableKey(item)
			local value = (item :: any).value :: syntax.CstExpr
			if key == "TextColor3" then
				textColor = evalColor(value, resolver)
				textLoc = value.location
			elseif key == "BackgroundColor3" then
				bgColor = evalColor(value, resolver)
			elseif key == "BackgroundTransparency" then
				bgTransparent = isOpaqueOne(value)
			elseif key == "TextTransparency" then
				textTransparent = isOpaqueOne(value)
			end
		end

		if not (bgTransparent or textTransparent) and textColor and bgColor and textLoc then
			reportIfLow(textColor, bgColor, textLoc)
		end
		return true
	end

	-- Same-block property assignments on the same local `GuiObject`.
	v.visitStatBlock = function(block: syntax.CstStatBlock)
		type Entry = {
			textColor: RGB?,
			bgColor: RGB?,
			textLoc: syntax.Span?,
			bgTransparent: boolean,
			textTransparent: boolean,
		}
		local byLocal: { [syntax.CstLocal]: Entry } = {}
		local order: { syntax.CstLocal } = {}

		local function entryFor(binding: syntax.CstLocal): Entry
			local existing = byLocal[binding]
			if existing then
				return existing
			end
			local created: Entry = { bgTransparent = false, textTransparent = false }
			byLocal[binding] = created
			table.insert(order, binding)
			return created
		end

		for _, stat in block.statements do
			if stat.tag == "assign" then
				for _, pair in writes.assignments(stat :: syntax.CstStatAssign) do
					if not pair.value then
						continue
					end
					local target = literal.unwrap(pair.target)
					if target.tag == "local" then
						-- Reassigning the local makes earlier property writes refer to a different object.
						local binding = (target :: syntax.CstExprLocal)["local"]
						local existing = byLocal[binding]
						if existing then
							existing.textColor = nil
							existing.bgColor = nil
							existing.textLoc = nil
							existing.bgTransparent = false
							existing.textTransparent = false
						end
						continue
					end
					if target.tag ~= "indexname" then
						continue
					end
					local idx = target :: syntax.CstExprIndexName
					if idx.accessor.text ~= "." then
						continue
					end
					local base = literal.unwrap(idx.expression)
					if base.tag ~= "local" then
						continue
					end
					local receiver = resolver.classOf(base)
					if
						receiver
						and not api.isA(receiver.className, "GuiObject")
						and not api.isA("GuiObject", receiver.className)
					then
						continue
					end

					local prop = api.canonicalName(idx.index.text)
					local binding = (base :: syntax.CstExprLocal)["local"]
					if prop == "TextColor3" then
						local entry = entryFor(binding)
						entry.textColor = evalColor(pair.value, resolver)
						entry.textLoc = pair.value.location
					elseif prop == "BackgroundColor3" then
						local entry = entryFor(binding)
						entry.bgColor = evalColor(pair.value, resolver)
					elseif prop == "BackgroundTransparency" then
						entryFor(binding).bgTransparent = isOpaqueOne(pair.value)
					elseif prop == "TextTransparency" then
						entryFor(binding).textTransparent = isOpaqueOne(pair.value)
					end
				end
			end
		end

		for _, binding in order do
			local entry = byLocal[binding]
			if
				not (entry.bgTransparent or entry.textTransparent)
				and entry.textColor
				and entry.bgColor
				and entry.textLoc
			then
				reportIfLow(entry.textColor, entry.bgColor, entry.textLoc)
			end
		end
		return true
	end

	visitor.visit(root, v)
	return violations
end

return table.freeze({ name = name, lint = lint })
