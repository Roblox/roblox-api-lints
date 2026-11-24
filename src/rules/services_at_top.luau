--!strict
-- Services are declared once, at the top of the file, in alphabetical order.
--
--   local Workspace = game:GetService("Workspace")         info: sorted below Players
--   local Players = game:GetService("Players")
--
--   local function onJoin()
--   	local n = #game:GetService("Players"):GetPlayers()   info: used inline instead of through a local at the top
--   end
--
-- Three things are reported. All are style, so the rule is off until a project asks for it
-- (`ruleconfigs = { services_at_top = { options = { enabled = true } } }`):
--
--   * a block of `local X = game:GetService("X")` lines that is not in alphabetical order by service name. A block is
--     the lines with no blank line between them; a blank line starts a new block, so groups the author kept apart are
--     sorted separately. A comment above a line moves with it, except the file header (a `--!` line, or everything up
--     to the last blank line before the first line of the block), which stays where it is.
--   * a `local X = game:GetService("X")` at the top level of the file after other code (the first statement that is not
--     a `local` or a type alias).
--   * `game:GetService("X")` used inline, as a value, instead of through a local: an unconditional use at the top level
--     of the file, or any use in a file that already declares the service's local at the top.
--
-- `lute lint --auto-fix` fixes all three in one pass. Each fix is a few edits that lute applies together:
--
--   * a sorted block is rewritten in place;
--   * a late declaration is deleted where it is and added to the block at the top (the first block of services, or a new
--     block inserted above the first statement of the file when there is none);
--   * an inline use becomes the local's name (`game:GetService("Players")` -> `Players`), and the local is added to the
--     top when the file has none for that service. The block's own violation carries the edit that writes the block.
--
-- What it leaves alone, because moving it would change what the code does:
--
--   * a `GetService` that may not run on load: inside a function (`local function` and `function M.f` included), the
--     body of an `if` / `while` / `for`, an `elseif` (its condition too), a branch of an `if` expression, the right
--     side of `and` / `or`, a `typeof` (types are erased and never run), or after a top-level `return` that can skip
--     it. The condition of an `if` or `while`, a `for`'s bounds and iterator, a `repeat` body and its `until`, and the
--     left of `and` / `or` do run when that statement is reached, so those are moved. Hoisting a call that may not run
--     makes it run on every load, and the code around it often guards it for a reason. In a Studio play test
--     `game:GetService("NetworkServer")` threw on the client ("lacking capability RobloxEngine"), `TaskScheduler` and
--     `LuaSettings` threw on both sides, and `LoginService` returned nil, so a hoisted call to any of them would break
--     the whole file at load. Such a use is still renamed to the local when the file already declares one at the top,
--     since that call runs at load anyway, and is otherwise left alone and not reported. A late declaration after a
--     top-level `return` is not reported either: the message would say to move it above the guard.
--   * a `GetService` inside the arguments of `pcall` or `xpcall`: the guard is the point, and moving the call out of it
--     would turn a handled error into one at load time.
--   * a name that cannot be added safely: the file already uses the service's name for something else, a late
--     declaration's name is used between the block and it, or the local's name is bound again or assigned anywhere
--     (a parameter, an inner local, `Players = nil`). These are still reported, without a fix.
--   * a use above the first block of services, which would come before the local it needs.
--   * a `game:GetService("X")` that is a statement of its own: a bare name there would not parse.
--   * a line another rule fixes (`game:getService`, a misspelled service, a class that is not a service such as
--     `"Player"`), and a block that reuses one local name for two services, whose order decides which one later code
--     sees. lute does not apply fixes that overlap.
--   * `game.Players` and `workspace`, which `service_via_dot` handles.
--
-- Hoisting an unconditional top-level call only reorders it among the other top-level statements. It runs once, at
-- load, either way, so nothing that did not fail before can fail now, for any service, and no list of services is needed.

local api = require("@api")
local ignore = require("@util/ignore")
local lintTypes = require("@std/commands/lint/types")
local path = require("@std/path")
local printer = require("@std/syntax/printer")
local resolve = require("@util/resolve")
local syntax = require("@std/syntax")
local violation = require("@util/violation")
local visitor = require("@std/syntax/visitor")

local name = "services_at_top"

type Position = { line: number, column: number }

-- A top-level statement as text. `leading` is the trivia before its first token, and `full` the statement with its trivia.
type Info = {
	stat: any,
	index: number,
	full: string,
	leading: { any },
	leadingText: string,
	start: Position,
	endsWithNewline: boolean,
	blankBefore: boolean,
	-- Set for `local X = game:GetService("S")`.
	service: string?,
	localName: string?,
}

type Piece = { service: string, text: string }
type Fix = { location: syntax.Span, fix: string }

local function isBlankLine(item: any): boolean
	return item.tag == "whitespace" and item.location.beginColumn == 1 and item.text:find("\n", 1, true) ~= nil
end

local function triviaText(list: { any }, from: number?): string
	local parts = {}
	for i = from or 1, #list do
		table.insert(parts, list[i].text)
	end
	return table.concat(parts)
end

-- Where the file header ends in `leading`: everything up to the last blank line or `--!` directive stays above a block.
local function headerEnd(list: { any }): number
	local boundary = 1
	for i, item in list do
		if isBlankLine(item) then
			boundary = i + 1
		elseif item.tag == "comment" and item.text:sub(1, 3) == "--!" then
			boundary = math.min(i + 2, #list + 1)
		end
	end
	return boundary
end

local function countNewlines(text: string): number
	local _, count = text:gsub("\n", "")
	return count
end

local function wordIn(text: string, word: string): boolean
	return text:find("%f[%w_]" .. word .. "%f[^%w_]") ~= nil
end

local function lint(
	root: syntax.CstStatBlock,
	sourcepath: path.Path?,
	context: lintTypes.RuleContext
): { lintTypes.LintViolation }
	api.use(context)
	if ignore.skipped(sourcepath, context.options, false) then
		return {}
	end
	local resolver = resolve.create(root)

	-- `game:GetService("S")` -> "S".
	local function serviceOf(call: any): string?
		if call.tag ~= "call" or call.func.tag ~= "indexname" then
			return nil
		end
		local func = call.func
		if
			func.accessor.text ~= ":"
			or api.canonicalName(func.index.text) ~= "GetService"
			or func.expression.tag ~= "global"
			or func.expression.name.text ~= "game"
		then
			return nil
		end
		return resolver.stringArg(call, 1)
	end

	-- Every top-level statement, with the text around it.
	local infos: { Info } = {}
	for index, stat in root.statements do
		local first: any = nil
		local collect = visitor.create()
		collect.visitToken = function(token: any)
			first = first or token
			return true
		end
		visitor.visit(stat :: any, collect)
		if not first then
			return {}
		end
		local list = first.leadingTrivia
		local begin = if #list > 0 then list[1].location else first.location
		local info: Info = {
			stat = stat,
			index = index,
			full = printer.printNode(stat :: any),
			leading = list,
			leadingText = triviaText(list),
			start = { line = begin.beginLine, column = begin.beginColumn },
			endsWithNewline = false,
			blankBefore = false,
			service = nil,
			localName = nil,
		}
		info.endsWithNewline = info.full:sub(-1) == "\n"
		for _, item in list do
			if isBlankLine(item) then
				info.blankBefore = true
			end
		end
		if stat.tag == "local" and #stat.variables == 1 and #stat.values == 1 then
			local service = serviceOf(stat.values[1])
			if service then
				info.service = service
				info.localName = stat.variables[1].name.text
			end
		end
		table.insert(infos, info)
	end
	if #infos == 0 then
		return {}
	end

	-- The top of the file: statements up to the first one that is not a local or a type alias.
	local topEnd = #infos + 1
	for i, info in infos do
		local tag = info.stat.tag
		if tag ~= "local" and tag ~= "typealias" then
			topEnd = i
			break
		end
	end

	-- Blocks of service declarations: consecutive, each on its own line, no blank line between.
	local runs: { { Info } } = {}
	local current: { Info }? = nil
	for i = 1, topEnd - 1 do
		local info = infos[i]
		if info.service and info.start.column == 1 and info.endsWithNewline then
			local last = if current then current[#current] else nil
			if current and last and last.index == i - 1 and not info.blankBefore then
				table.insert(current, info)
			else
				current = { info } :: { Info }
				table.insert(runs, current)
			end
		else
			current = nil
		end
	end

	-- The local that holds each service at the top, and the declarations after the top.
	local topBound: { [string]: string } = {}
	for i = 1, topEnd - 1 do
		local info = infos[i]
		if info.service and not topBound[info.service] then
			topBound[info.service] = info.localName
		end
	end
	local late: { Info } = {}
	for i = topEnd, #infos do
		if infos[i].service then
			table.insert(late, infos[i])
		end
	end

	-- The calls that initialise a `local X = game:GetService(...)` and the ones inside pcall / xpcall.
	local isDeclaration: { [any]: true } = {}
	local guarded: { [any]: true } = {}
	-- Calls that are a whole statement (`game:GetService("Chat")` on its own): a bare name there would not parse.
	local standalone: { [any]: true } = {}
	local calls: { any } = {}
	local statementOf: { [any]: number } = {}
	-- Calls that may not run when the file loads. See the header for which parts of a statement that is.
	local conditional: { [any]: true } = {}
	-- The first top-level statement that holds a `return` (outside nested functions); what follows may be skipped.
	local firstReturn: number? = nil
	for i, info in infos do
		local scan = visitor.create()
		local function markCalls(node: any)
			if not node then
				return
			end
			local inside = visitor.create()
			inside.visitExprCall = function(inner: any)
				if serviceOf(inner) then
					conditional[inner] = true
				end
				return true
			end
			visitor.visit(node, inside)
		end
		-- `local function` and `function M.f` are walked through `visitExprFunction`, so this covers both.
		scan.visitExprFunction = function(node: any)
			markCalls(node)
			return true
		end
		-- The condition, the bounds and the iterator run whenever the statement is reached. An `elseif` may not,
		-- so its condition is conditional too. A `repeat` body and its `until` run at least once, so neither is marked.
		scan.visitStatIf = function(node: any)
			markCalls(node.thenBlock)
			for _, branch in node.elseifs do
				markCalls(branch.condition)
				markCalls(branch.thenBlock)
			end
			markCalls(node.elseBlock)
			return true
		end
		scan.visitStatWhile = function(node: any)
			markCalls(node.body)
			return true
		end
		scan.visitStatFor = function(node: any)
			markCalls(node.body)
			return true
		end
		scan.visitStatForIn = function(node: any)
			markCalls(node.body)
			return true
		end
		scan.visitExprIfElse = function(node: any)
			markCalls(node.thenExpr)
			for _, branch in node.elseifs do
				markCalls(branch.condition)
				markCalls(branch.thenExpr)
			end
			markCalls(node.elseExpr)
			return true
		end
		scan.visitExprBinary = function(node: any)
			local operator = node.operator.text
			if operator == "and" or operator == "or" then
				markCalls(node.rhsOperand)
			end
			return true
		end
		-- `typeof` is erased. The operand never runs, so hoisting it would add a real call.
		scan.visitTypeTypeof = function(node: any)
			markCalls(node.expression)
			return true
		end
		if not firstReturn then
			local returns = visitor.create()
			returns.visitExprFunction = function()
				return false
			end
			returns.visitStatReturn = function()
				firstReturn = i
				return true
			end
			visitor.visit(info.stat :: any, returns)
		end
		scan.visitStatLocalDeclaration = function(node: any)
			if #node.values == 1 and serviceOf(node.values[1]) then
				isDeclaration[node.values[1]] = true
			end
			return true
		end
		scan.visitStatExpr = function(node: any)
			if serviceOf(node.expression) then
				standalone[node.expression] = true
			end
			return true
		end
		scan.visitExprCall = function(call: any)
			if serviceOf(call) then
				table.insert(calls, call)
				statementOf[call] = i
			end
			local func = call.func
			if func.tag == "global" and (func.name.text == "pcall" or func.name.text == "xpcall") then
				local inside = visitor.create()
				inside.visitExprCall = function(inner: any)
					if serviceOf(inner) then
						guarded[inner] = true
					end
					return true
				end
				visitor.visit(call, inside)
			end
			return true
		end
		visitor.visit(info.stat :: any, scan)
	end

	-- The file with every `GetService("S")` argument removed, to see whether a name is used for something else.
	local function strip(text: string): string
		return (text:gsub("GetService%s*%(%s*[\"'][%w_]+[\"']%s*%)", "GetService()"))
	end
	local stripped = strip(printer.printNode(root :: any))

	-- Every binding of each name (locals, parameters, loop variables) and the names that are ever assigned. A use can
	-- become a declaration's name only when that declaration is the name's one binding and it is never reassigned;
	-- otherwise the name may reach a different value where the use is.
	local bindings: { [string]: { any } } = {}
	local assigned: { [string]: true } = {}
	local counted: { [any]: true } = {}
	local names = visitor.create()
	names.visitLocal = function(node: any)
		-- The implicit `self` of `function C:method()` has no name token. A use of a local visits its binding again.
		if node.name and not counted[node] then
			counted[node] = true
			local list = bindings[node.name.text] or {}
			table.insert(list, node)
			bindings[node.name.text] = list
		end
		return true
	end
	local function markAssigned(target: any)
		if target.tag == "local" then
			assigned[target.token.text] = true
		elseif target.tag == "global" then
			assigned[target.name.text] = true
		end
	end
	names.visitStatAssign = function(node: any)
		for _, target in node.variables do
			markAssigned(target)
		end
		return true
	end
	names.visitStatCompoundAssign = function(node: any)
		markAssigned(node.variable)
		return true
	end
	names.visitStatFunction = function(node: any)
		markAssigned(node.name)
		return true
	end
	visitor.visit(root :: any, names)

	local function onlyBinding(info: Info): boolean
		local localName = info.localName :: string
		local list = bindings[localName]
		return list ~= nil and #list == 1 and list[1] == info.stat.variables[1] and not assigned[localName]
	end

	-- Other rules fix `game:getService` (deprecated_api) and a misspelled service (invalid_class_name) in place, and
	-- lute does not apply fixes that overlap, so a call like that is never part of an edit here.
	local function canonical(call: any): boolean
		return call.func.index.text == "GetService"
	end
	-- A class the data knows is not a service (`"Player"`) is fixed in place by invalid_class_name. Rewriting it
	-- here would overlap that fix. A class whose kind the data does not record is still accepted.
	local function knownService(service: string): boolean
		local cls = api.class(service)
		return cls ~= nil and not (api.kindsKnown(service) and not cls.service)
	end
	local function rewritable(info: Info): boolean
		return canonical(info.stat.values[1]) and knownService(info.service :: string)
	end
	-- A block can be rewritten when every line can, and no local name is reused for two services: sorting would
	-- change which one later code sees.
	local function runFixable(run: { Info }): boolean
		local serviceNamed: { [string]: string } = {}
		for _, info in run do
			local localName = info.localName :: string
			if not rewritable(info) or (serviceNamed[localName] and serviceNamed[localName] ~= info.service) then
				return false
			end
			serviceNamed[localName] = info.service :: string
		end
		return true
	end

	local violations: { lintTypes.LintViolation } = {}
	local function report(location: syntax.Span, message: string, fix: Fix?): lintTypes.LintViolation
		local found = violation(name, sourcepath, location, message, "info", nil, fix)
		table.insert(violations, found)
		return found
	end

	local target: { Info }? = runs[1]
	local firstInfo = infos[1]
	-- Where hoisted declarations go: the first block, or a new one above the first statement.
	local canHoist = if target then runFixable(target) else firstInfo.start.column == 1 and firstInfo.endsWithNewline
	-- A use can take a hoisted name only below the block, where the name is declared.
	local function belowBlock(call: any): boolean
		return target == nil or statementOf[call] > target[#target].index
	end
	-- A top-level statement that runs on every load: no earlier top-level `return` can skip it.
	local function reached(index: number): boolean
		local stop = firstReturn
		return stop == nil or index < stop or (index == stop and infos[stop].stat.tag == "return")
	end
	-- A call that runs once, at load, wherever the file is loaded, so moving it up only reorders it.
	local function unconditional(call: any): boolean
		return not conditional[call] and reached(statementOf[call])
	end

	-- What the top block needs added: service -> the name to use, and the late declaration that supplies it (if any).
	local need: { [string]: { name: string, moved: Info? } } = {}

	if canHoist then
		for _, info in late do
			local service = info.service :: string
			if reached(info.index) and topBound[service] == nil and need[service] == nil then
				-- Every statement from where the declaration lands down to where it was now sees it.
				local between = {}
				for i = if target then target[1].index else 1, info.index - 1 do
					table.insert(between, strip(infos[i].full))
				end
				if
					info.start.column == 1
					and info.endsWithNewline
					and rewritable(info)
					and onlyBinding(info)
					and not wordIn(table.concat(between), info.localName :: string)
				then
					need[service] = { name = info.localName :: string, moved = info }
				end
			end
		end
	end

	-- The inline uses in source order, and the name each would use.
	type Inline = { call: any, service: string, name: string? }
	local inlineUses: { Inline } = {}
	-- A call can be rewritten when nothing else fixes it in place (`game:getService`, a service that is not a class),
	-- and it is not a statement of its own.
	local function rewritableCall(call: any): boolean
		return canonical(call) and not standalone[call] and knownService(serviceOf(call) :: string)
	end
	-- First the new locals, which only an unconditional call may ask for. That call runs at load already, so the new
	-- local at the top changes nothing; a use in a function takes the local's name below.
	for _, call in calls do
		local service = serviceOf(call) :: string
		if
			not isDeclaration[call]
			and not guarded[call]
			and rewritableCall(call)
			and unconditional(call)
			and topBound[service] == nil
			and need[service] == nil
			and canHoist
			and belowBlock(call)
			and not wordIn(stripped, service)
		then
			need[service] = { name = service, moved = nil }
		end
	end
	for _, call in calls do
		local service = serviceOf(call) :: string
		if isDeclaration[call] or guarded[call] then
			continue
		end
		local useName: string? = nil
		if not rewritableCall(call) then
			useName = nil
		elseif topBound[service] then
			-- The local has to be declared before the statement that uses it.
			local declaredAt = 0
			for i = 1, topEnd - 1 do
				if infos[i].service == service then
					declaredAt = i
					break
				end
			end
			if statementOf[call] > declaredAt and onlyBinding(infos[declaredAt]) then
				useName = topBound[service]
			end
		elseif need[service] then
			if belowBlock(call) then
				useName = need[service].name
			end
		end
		-- A use that may not run at load is reported only when the file already declares the service at the top, where
		-- the advice is certain: elsewhere, moving it could break the code around it.
		if useName or topBound[service] or unconditional(call) then
			table.insert(inlineUses, { call = call, service = service, name = useName })
		end
	end

	local nl = if firstInfo.full:find("\r\n", 1, true) then "\r\n" else "\n"

	-- One piece of text per declaration: its attached comments and the line itself, without the line break.
	local function pieceOf(info: Info, fromIndex: number): Piece
		local attached = {}
		for i = fromIndex, #info.leading do
			if not isBlankLine(info.leading[i]) then
				table.insert(attached, info.leading[i].text)
			end
		end
		local body = info.full:sub(#info.leadingText + 1):gsub("\r?\n$", "")
		return { service = info.service :: string, text = table.concat(attached) .. body }
	end

	local function sortedText(pieces: { Piece }): string
		local keyed = {}
		for i, piece in pieces do
			keyed[i] = { piece = piece, order = i }
		end
		-- Stable, so two declarations of one service stay in the order they were written.
		table.sort(keyed, function(a, b)
			local left, right = a.piece.service :: string, b.piece.service :: string
			if left ~= right then
				return left < right
			end
			return (a.order :: number) < (b.order :: number)
		end)
		local lines = {}
		for _, item in keyed do
			table.insert(lines, item.piece.text)
		end
		return table.concat(lines, nl) .. nl
	end

	-- The span from `from` to just after the line break that ends `last`.
	local function through(from: Position, last: Info): syntax.Span
		return syntax.span.create({
			beginLine = from.line,
			beginColumn = from.column,
			endLine = last.start.line + countNewlines(last.full),
			endColumn = 1,
		})
	end

	local function startOfAttached(info: Info, fromIndex: number): Position
		local item = info.leading[fromIndex]
		if item then
			return { line = item.location.beginLine, column = item.location.beginColumn }
		end
		return { line = info.start.line + countNewlines(info.leadingText), column = 1 }
	end

	local function newPiece(service: string, localName: string): Piece
		return { service = service, text = `local {localName} = game:GetService("{service}")` }
	end

	local function needPieces(): { Piece }
		local pieces: { Piece } = {}
		for service, entry in need do
			local moved = entry.moved
			table.insert(pieces, if moved then pieceOf(moved, headerEnd(moved.leading)) else newPiece(service, entry.name))
		end
		return pieces
	end

	local hasNeed = next(need) ~= nil
	-- The edit that writes the top block when something is added to it.
	local blockFix: Fix? = nil
	local blockCarried = false

	-- Blocks that are out of order.
	for runIndex, run in runs do
		local isTarget = runIndex == 1
		local fromIndex = headerEnd(run[1].leading)
		local pieces: { Piece } = {}
		for i, info in run do
			table.insert(pieces, pieceOf(info, if i == 1 then fromIndex else 1))
		end
		local outOfOrder: Info? = nil
		local previous: Info? = nil
		for i = 2, #run do
			if (run[i].service :: string) < (run[i - 1].service :: string) then
				outOfOrder, previous = run[i], run[i - 1]
				break
			end
		end
		if isTarget then
			for _, piece in needPieces() do
				table.insert(pieces, piece)
			end
		end
		if not outOfOrder and not (isTarget and hasNeed) then
			continue
		end
		local fix: Fix? = if runFixable(run)
			then { location = through(startOfAttached(run[1], fromIndex), run[#run]), fix = sortedText(pieces) }
			else nil
		if outOfOrder and previous then
			report(
				outOfOrder.stat.location,
				`{outOfOrder.service} is declared after {previous.service}. Declare services in alphabetical order.`,
				fix
			)
			if isTarget then
				blockCarried = true
				blockFix = fix
			end
		else
			blockFix = fix
		end
	end

	-- No block yet: a new one is inserted above the first statement, after the file header. It is an insertion only, so
	-- it cannot overlap a fix inside that statement.
	if not target and hasNeed then
		local at = startOfAttached(firstInfo, headerEnd(firstInfo.leading))
		blockFix = {
			location = syntax.span.create({
				beginLine = at.line,
				beginColumn = at.column,
				endLine = at.line,
				endColumn = at.column,
			}),
			fix = sortedText(needPieces()) .. nl,
		}
	end

	-- The block edit gets a violation of its own when the out-of-order one is not carrying it.
	if hasNeed and not blockCarried and blockFix then
		local names = {}
		for service in need do
			table.insert(names, service)
		end
		table.sort(names)
		local anchor = if target then target[1] else firstInfo
		report(
			anchor.stat.location,
			`Declare {table.concat(names, ", ")} here, with the services at the top of the file, in alphabetical order.`,
			blockFix
		)
	end

	-- Late declarations: deleted where they are when the block adds them.
	for _, info in late do
		-- Following "move this to the top" would put the call above a `return` that can skip it.
		if not reached(info.index) then
			continue
		end
		local service = info.service :: string
		local entry = need[service]
		local fix: Fix? = nil
		if entry and entry.moved == info and blockFix ~= nil then
			-- The blank lines above it stay, like a block's file header: only the comments after them move.
			fix = { location = through(startOfAttached(info, headerEnd(info.leading)), info), fix = "" }
		end
		report(
			info.stat.location,
			`local {info.localName} = game:GetService("{service}") is declared after other code. Declare services at the top of the file.`,
			fix
		)
	end

	-- Inline uses: the call becomes the local's name.
	for _, use in inlineUses do
		local call = use.call
		local fix: Fix? = nil
		local blockReady = topBound[use.service] ~= nil or blockFix ~= nil
		if use.name and blockReady then
			fix = { location = call.location, fix = use.name }
		end
		local suffix = if use.name then ` and use {use.name} here` else ""
		report(
			call.location,
			`game:GetService("{use.service}") is used inline. Declare it with the services at the top of the file{suffix}.`,
			fix
		)
	end

	return violations
end

return table.freeze({ name = name, lint = lint })
