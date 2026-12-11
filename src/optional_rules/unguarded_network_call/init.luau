-- Checks for network and storage API calls made outside `pcall` or `xpcall`.

local api = require("@api")
local guarded = require("@util/guarded")
local lintTypes = require("@std/commands/lint/types")
local path = require("@std/path")
local resolve = require("@util/resolve")
local syntax = require("@std/syntax")
local violation = require("@util/violation")
local visitor = require("@std/syntax/visitor")

local name = "unguarded_network_call"

type MethodSet = { [string]: true }

local NETWORK_METHODS: { { base: string, methods: MethodSet } } = {
	{
		base = "GlobalDataStore",
		methods = table.freeze({
			GetAsync = true,
			SetAsync = true,
			UpdateAsync = true,
			IncrementAsync = true,
			RemoveAsync = true,
			GetVersionAsync = true,
			RemoveVersionAsync = true,
			ListVersionsAsync = true,
			GetSortedAsync = true,
			BatchGetAsync = true,
			ListKeysAsync = true,
			GetVersionAtTimeAsync = true,
		}),
	},
	{
		base = "HttpService",
		methods = table.freeze({
			RequestAsync = true,
			GetAsync = true,
			PostAsync = true,
		}),
	},
	{
		base = "MessagingService",
		methods = table.freeze({
			PublishAsync = true,
			SubscribeAsync = true,
		}),
	},
	{
		base = "MemoryStoreSortedMap",
		methods = table.freeze({
			GetAsync = true,
			SetAsync = true,
			UpdateAsync = true,
			RemoveAsync = true,
			GetRangeAsync = true,
			GetSizeAsync = true,
		}),
	},
	{
		base = "MemoryStoreHashMap",
		methods = table.freeze({
			GetAsync = true,
			SetAsync = true,
			UpdateAsync = true,
			RemoveAsync = true,
			ListItemsAsync = true,
		}),
	},
	{
		base = "MemoryStoreQueue",
		methods = table.freeze({
			AddAsync = true,
			ReadAsync = true,
			RemoveAsync = true,
			GetSizeAsync = true,
		}),
	},
	{
		base = "MemoryStoreDistributedCounter",
		methods = table.freeze({
			GetAsync = true,
			IncrementAsync = true,
		}),
	},
	{
		base = "TeleportService",
		methods = table.freeze({
			TeleportAsync = true,
			ReserveServerAsync = true,
		}),
	},
}

local function matchesNetworkCall(className: string, method: string): string?
	for _, entry in NETWORK_METHODS do
		if entry.methods[method] and api.isA(className, entry.base) then
			return entry.base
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
	local protected = guarded.members(root)

	local v = visitor.create()
	v.visitExprCall = function(call: syntax.CstExprCall)
		if call.func.tag ~= "indexname" then
			return true
		end
		local func = call.func :: syntax.CstExprIndexName
		if func.accessor.text ~= ":" then
			return true
		end
		if protected.body[func] or protected.direct[func] then
			return true
		end

		local receiver = resolver.classOf(func.expression)
		if not receiver then
			return true
		end

		local canonical = api.canonicalName(func.index.text)
		local owner = matchesNetworkCall(receiver.className, canonical)
		if not owner then
			return true
		end

		local _, declaredOn = api.findMember(receiver.className, canonical)
		local docClass = declaredOn or owner
		table.insert(
			violations,
			violation(
				name,
				sourcepath,
				func.indexLocation,
				`\`{receiver.className}:{canonical}\` performs a network request that can fail at runtime. Wrap it in \`pcall\` or \`xpcall\` and handle errors.`,
				"warning",
				api.classUrl(docClass, canonical)
			)
		)
		return true
	end
	visitor.visit(root, v)

	return violations
end

return table.freeze({ name = name, lint = lint })
