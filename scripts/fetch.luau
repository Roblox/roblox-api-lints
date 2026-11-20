--!strict
-- Downloads the public per-release API artifacts for the live (or a given)
-- Studio build from the setup CDN. Only public, unauthenticated files are used,
-- so the generated snapshot never contains unreleased API names.
--
--   data/download/dump/Full-API-Dump.json
--   data/download/dump2/API-Dump-2.json
--   data/download/docs/documentation.json   (extracted from Documentation.zip)
--   data/version.txt
--
-- The build hash comes from clientsettings; setup.rbxcdn.com/versionQTStudio
-- is a legacy endpoint frozen at a 2023 build and must not be used.
--
-- Each download lives in its own fresh directory and is only ever read as data.
--
-- Usage: lute run scripts/fetch.luau [clientVersionUpload]

local fs = require("@std/fs")
local json = require("@std/json")
local net = require("@std/net")
local process = require("@std/process")

local CLIENT_VERSION_URL = "https://clientsettings.roblox.com/v2/client-version/WindowsStudio64"
local SETUP_URL = "https://setup.rbxcdn.com"

local DOWNLOAD_DIR = "data/download"
local DUMP_DIR = `{DOWNLOAD_DIR}/dump`
local ZIP_DIR = `{DOWNLOAD_DIR}/docs-zip`
local DUMP2_DIR = `{DOWNLOAD_DIR}/dump2`
local DOCS_DIR = `{DOWNLOAD_DIR}/docs`

local function get(url: string): string
	local response = net.request(url)
	if response.status ~= 200 then
		error(`GET {url} failed with status {response.status}`)
	end
	return response.body
end

local requested: string? = nil
for i, arg in process.args do
	if arg:match("fetch%.luau$") then
		requested = process.args[i + 1]
	end
end

local version, upload
if requested then
	version, upload = requested, requested
else
	local info = json.deserialize(get(CLIENT_VERSION_URL)) :: any
	version, upload = info.version, info.clientVersionUpload
end
print(`Fetching {version} ({upload})`)

if fs.exists(DOWNLOAD_DIR) then
	fs.removeDirectory(DOWNLOAD_DIR, { recursive = true })
end
for _, dir in { DUMP_DIR, DUMP2_DIR, ZIP_DIR, DOCS_DIR } do
	fs.createDirectory(dir, { makeParents = true })
end

fs.writeStringToFile(`{DUMP_DIR}/Full-API-Dump.json`, get(`{SETUP_URL}/{upload}-Full-API-Dump.json`))
-- Only enum items come from the v2 dump, and not every build has one, so a miss is not fatal.
local haveV2, v2 = pcall(get, `{SETUP_URL}/{upload}-API-Dump-2.json`)
if haveV2 then
	fs.writeStringToFile(`{DUMP2_DIR}/API-Dump-2.json`, v2)
else
	print(`warning: no v2 dump for {upload}, enum items it lists will be missing ({v2})`)
end

local zipPath = `{ZIP_DIR}/Documentation.zip`
fs.writeStringToFile(zipPath, get(`{SETUP_URL}/{upload}-Documentation.zip`))

-- Name the single member to extract so nothing else in the archive is written.
local unzip = process.run({ "unzip", "-o", "-q", zipPath, "documentation.json", "-d", DOCS_DIR })
if not unzip.ok then
	error(`unzip failed: {unzip.stderr}`)
end

fs.writeStringToFile("data/version.txt", version)
