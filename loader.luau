local TARGET_PLACE_ID = 82432929049078
local LOADER_VERSION = "1.4.0"
local KEY_SERVER_URL = (getgenv and type(getgenv().ZENTH_KEY_SERVER_URL) == "string" and getgenv().ZENTH_KEY_SERVER_URL ~= "")
		and getgenv().ZENTH_KEY_SERVER_URL:gsub("/+$", "")
	or "https://zenth-key-server.zenth-api.workers.dev"
local UI_RAW_URL = "https://raw.githubusercontent.com/ZenthHub/zenth-ui/main/library_slim.lua"
local DEFAULT_VERSION_URL = "https://raw.githubusercontent.com/ZenthHub/Zenth/main/version.json"
local DEFAULT_BUY_URL = "https://discord.gg/zXsAMNdFsB"
local KEY_FILE = "Zenth/key.txt"

if not game:IsLoaded() then
	pcall(function()
		game.Loaded:Wait()
	end)
end

if game.PlaceId ~= TARGET_PLACE_ID then
	warn(string.format("[Zenth Loader v%s] Unsupported PlaceId (%s). Expected %s.", LOADER_VERSION, tostring(game.PlaceId), tostring(TARGET_PLACE_ID)))
	return
end

local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local RbxAnalytics = game:GetService("RbxAnalyticsService")
local lp = Players.LocalPlayer
while not lp do
	task.wait(0.1)
	lp = Players.LocalPlayer
end

local deadline = os.clock() + 30
while os.clock() < deadline do
	if lp:GetAttribute("TablesReady") == true and lp:GetAttribute("LoadingScreenDone") == true then
		break
	end
	task.wait(0.25)
end

if getgenv then
	getgenv().ZENTH_LOADER_VERSION = LOADER_VERSION
	getgenv().ZENTH_VERSION_URL = getgenv().ZENTH_VERSION_URL or DEFAULT_VERSION_URL
end

local httpRequest = (syn and syn.request) or (http and http.request) or http_request or request
local function postJson(url, payloadTable)
	if type(httpRequest) ~= "function" then
		return nil, "Executor does not support HTTP POST requests."
	end
	local okR, resp = pcall(httpRequest, {
		Url = url,
		Method = "POST",
		Headers = { ["Content-Type"] = "application/json" },
		Body = HttpService:JSONEncode(payloadTable),
	})
	if not okR or type(resp) ~= "table" then
		return nil, "Network error: " .. tostring(resp)
	end
	return resp, nil
end

local function getDeviceHwid()
	if type(gethwid) == "function" then
		local ok, h = pcall(gethwid)
		if ok and type(h) == "string" and #h >= 4 then
			return h
		end
	end
	local okC, cid = pcall(function()
		return RbxAnalytics:GetClientId()
	end)
	if okC and type(cid) == "string" and #cid >= 4 then
		return cid
	end
	return "rbx_" .. tostring(lp.UserId)
end

local function readSavedKey()
	if isfile and readfile and isfile(KEY_FILE) then
		local ok, raw = pcall(readfile, KEY_FILE)
		if ok and type(raw) == "string" then
			local trimmed = raw:gsub("%s+", "")
			if #trimmed >= 6 then
				return trimmed
			end
		end
	end
	return ""
end

local function saveKey(key)
	if writefile then
		pcall(function()
			if makefolder and isfolder and not isfolder("Zenth") then
				makefolder("Zenth")
			end
			writefile(KEY_FILE, tostring(key):gsub("%s+", ""))
		end)
	end
end

local function clearSavedKey()
	if delfile and isfile and isfile(KEY_FILE) then
		pcall(delfile, KEY_FILE)
	end
end

local function formatRemaining(remSec)
	if type(remSec) ~= "number" then
		return "Lifetime"
	end
	if remSec >= 86400 then
		return string.format("%.1fd left", remSec / 86400)
	elseif remSec >= 3600 then
		return string.format("%.1fh left", remSec / 3600)
	end
	return string.format("%dm left", math.max(1, math.floor(remSec / 60)))
end

local function mapKeyError(code)
	if code == "INVALID" then return "Invalid key. Double-check your code." end
	if code == "EXPIRED" then return "Key expired. Get a new Free (24h) or Premium key." end
	if code == "HWID_MISMATCH" then return "Key is bound to another device (HWID mismatch)." end
	if code == "REVOKED" then return "This key has been revoked." end
	if code == "MISSING_FIELDS" then return "Missing key or device ID." end
	if code == "PAYLOAD_UNAVAILABLE" then return "Script server failed to fetch payload (502)." end
	return tostring(code or "Verification failed.")
end

local function copyText(str)
	if type(setclipboard) == "function" then
		local ok = pcall(setclipboard, str)
		return ok
	end
	if type(toclipboard) == "function" then
		local ok = pcall(toclipboard, str)
		return ok
	end
	return false
end

local function loadUILib()
	local uiSrc = nil
	if (getgenv and getgenv().ZENTH_USE_LOCAL == true) and isfile and readfile and isfile("aether_slim.lua") then
		local okL, rawL = pcall(readfile, "aether_slim.lua")
		if okL and type(rawL) == "string" and #rawL > 1000 then
			uiSrc = rawL
		end
	end
	if not uiSrc then
		local bustUrl = UI_RAW_URL .. "?v=" .. tostring(os.time())
		local okH, rawH = pcall(game.HttpGet, game, bustUrl)
		if okH and type(rawH) == "string" and #rawH > 1000 then
			uiSrc = rawH
		else
			return nil, "Failed to load UI library."
		end
	end
	local fn, err = loadstring(uiSrc)
	if not fn then
		return nil, "UI compile error: " .. tostring(err)
	end
	local okRun, lib = pcall(fn)
	if not okRun or type(lib) ~= "table" then
		return nil, "UI runtime error: " .. tostring(lib)
	end
	return lib, nil
end

local function getLogoUri()
	if getcustomasset and isfile and isfile("Zenth/logo.png") then
		local okA, uri = pcall(getcustomasset, "Zenth/logo.png")
		if okA and type(uri) == "string" and uri ~= "" then
			return uri
		end
	end
	return "rbxthumb://type=Asset&id=140403507748147&w=150&h=150"
end

local function fetchAndRunPayload(key, hwid)
	if (getgenv and getgenv().ZENTH_USE_LOCAL == true) and isfile and readfile and isfile("zenth.luau") then
		local okL, rawL = pcall(readfile, "zenth.luau")
		if okL and type(rawL) == "string" and #rawL > 1000 then
			local fn, ce = loadstring(rawL)
			if fn then
				local okRun, re = pcall(fn)
				if not okRun then warn("[Zenth Loader] Local runtime error:", tostring(re)) end
				return okRun, re
			end
			return false, ce
		end
	end

	local resp, reqErr = postJson(KEY_SERVER_URL .. "/api/payload", { key = key, hwid = hwid })
	if not resp then
		return false, "HTTP request failed: " .. tostring(reqErr)
	end
	local status = tonumber(resp.StatusCode or resp.status) or 0
	local body = tostring(resp.Body or resp.body or "")
	if status ~= 200 or #body < 1000 then
		local okJ, data = pcall(HttpService.JSONDecode, HttpService, body)
		local code = (okJ and type(data) == "table" and data.error) or string.format("HTTP %d (%d bytes)", status, #body)
		return false, mapKeyError(code)
	end

	local fn, compileErr = loadstring(body)
	if not fn then
		return false, string.format("Compile error (%dB): %s", #body, tostring(compileErr):sub(1, 140))
	end
	local okRun, runErr = pcall(fn)
	if not okRun then
		warn("[Zenth Loader] Runtime error:", tostring(runErr))
		return false, string.format("Runtime error: %s", tostring(runErr):sub(1, 140))
	end
	return true
end

local function showLaunchError(msg, gateObj)
	local text = tostring(msg or "Unknown launch error")
	warn("[Zenth Loader] Launch failed:", text)
	pcall(function()
		if gateObj and type(gateObj.SetStatus) == "function" then
			gateObj:SetStatus(text, "error")
		end
	end)
	pcall(function()
		game:GetService("StarterGui"):SetCore("SendNotification", {
			Title = "Zenth Launch Error",
			Text = text:sub(1, 180),
			Duration = 10,
		})
	end)
end

local Lib, uiErr = loadUILib()
if not Lib then
	warn("[Zenth Loader]", tostring(uiErr))
	return
end

local hwid = getDeviceHwid()
local savedKey = readSavedKey()

if Lib.SetAccent then
	pcall(Lib.SetAccent, Lib, Color3.fromRGB(86, 182, 170))
end

local gate = nil
gate = Lib:CreateKeyGate({
	Title = "Zenth Key System",
	Subtitle = "v" .. LOADER_VERSION .. "  ·  Enter a Free (24h) or Premium key to launch.",
	Logo = getLogoUri(),
	DefaultKey = savedKey,
	AutoVerify = (savedKey ~= ""),
	OnVerify = function(key)
		local resp, reqErr = postJson(KEY_SERVER_URL .. "/api/verify", { key = key, hwid = hwid })
		if not resp then
			return false, reqErr
		end
		local status = tonumber(resp.StatusCode or resp.status) or 0
		local body = tostring(resp.Body or resp.body or "")
		local okJ, data = pcall(HttpService.JSONDecode, HttpService, body)
		if not okJ or type(data) ~= "table" then
			return false, "Unexpected server response (HTTP " .. tostring(status) .. ")."
		end
		if data.ok ~= true then
			if key == savedKey and (data.error == "EXPIRED" or data.error == "INVALID" or data.error == "REVOKED") then
				clearSavedKey()
			end
			return false, mapKeyError(data.error)
		end

		saveKey(data.code or key)
		if getgenv then
			getgenv().ZENTH_KEY_INFO = {
				code = data.code or key,
				tier = data.tier or "free",
				expiresAt = data.expiresAt,
				remainingSec = data.remainingSec,
			}
		end
		local tierLabel = (data.tier == "premium") and "Premium" or "Free"
		return true, string.format("%s · %s — Launching...", tierLabel, formatRemaining(data.remainingSec))
	end,
	OnGetFreeKey = function(api)
		local url = KEY_SERVER_URL .. "/getkey?hwid=" .. HttpService:UrlEncode(hwid)
		if copyText(url) then
			api:SetStatus("Free key link copied! Open it in your browser.", "success")
		else
			api:SetStatus("Open in browser: " .. url, "info")
		end
	end,
	OnBuyPremium = function(api)
		local buyUrl = (getgenv and type(getgenv().ZENTH_BUY_URL) == "string" and getgenv().ZENTH_BUY_URL ~= "")
				and getgenv().ZENTH_BUY_URL
			or DEFAULT_BUY_URL
		if copyText(buyUrl) then
			api:SetStatus("Discord invite copied! Join to buy Premium.", "success")
		else
			api:SetStatus(buyUrl, "info")
		end
	end,
	OnSuccess = function(key)
		task.spawn(function()
			local ok, err = fetchAndRunPayload(key, hwid)
			if not ok then
				showLaunchError(err, gate)
			end
		end)
	end,
})
