-------------------------------------------------------------------------------
-- GearScore2 — bootstrap
-- Unique globals vs GearScoreLite. No Ace3.
-- No inspect/scan/tooltip/warm-up until login + loading screen gone + settle delay.
-------------------------------------------------------------------------------

local GS2 = GearScore2 or {}
GearScore2 = GS2

GS2.VERSION = "0.1.0"
GS2.BOOT_SETTLE_SECONDS = 2

local loadPrinted = false
local loggedIn = false
local sawEnteringWorld = false
local settleDeadline = nil
local runtimeReady = false
local uiInited = false
local inspectUiPending = false

local function PrintLoadBanner()
	if loadPrinted then
		return
	end
	loadPrinted = true
	local chat = DEFAULT_CHAT_FRAME
	if not chat then
		return
	end
	chat:AddMessage("|cff66ccffGearScore 2.0|r|cffffffff loaded.|r")
	chat:AddMessage("|cff888888- by Sorcher@Icecrown|r")
end

local function loadingScreenVisible()
	if LoadingScreenFrame and LoadingScreenFrame.IsShown and LoadingScreenFrame:IsShown() then
		return true
	end
	-- Some private servers expose alternate loading frames.
	if AwesomeLoadingScreen and AwesomeLoadingScreen.IsShown and AwesomeLoadingScreen:IsShown() then
		return true
	end
	return false
end

function GS2.IsRuntimeReady()
	return runtimeReady and true or false
end

local frame = CreateFrame("Frame", "GearScore2Frame", UIParent)
GS2.frame = frame

local function initUiOnce()
	if uiInited then
		return
	end
	uiInited = true
	GS2.InitTooltips()
	GS2.InitCharacterUI()
	if inspectUiPending or IsAddOnLoaded("Blizzard_InspectUI") then
		inspectUiPending = false
		GS2.OnInspectUILoaded()
	end
end

local function becomeRuntimeReady()
	if runtimeReady then
		return
	end
	runtimeReady = true
	PrintLoadBanner()
	GS2.FlushAllCache()
	initUiOnce()
	GS2.ScheduleSlotTipCapture("player", 0.25, true)
	GS2.UpdateCharacterOverlay()
end

local function tryArmRuntimeReady()
	if runtimeReady then
		return
	end
	if not loggedIn or not sawEnteringWorld then
		return
	end
	if loadingScreenVisible() then
		settleDeadline = nil
		return
	end
	if not settleDeadline then
		settleDeadline = GetTime() + (GS2.BOOT_SETTLE_SECONDS or 2)
	end
	if GetTime() < settleDeadline then
		return
	end
	becomeRuntimeReady()
end

frame:SetScript("OnEvent", function(self, event, ...)
	if event == "ADDON_LOADED" then
		local name = ...
		if name == "Blizzard_InspectUI" then
			if runtimeReady then
				GS2.OnInspectUILoaded()
			else
				inspectUiPending = true
			end
		end
		-- GearScore2 itself: defer InitTooltips / InitCharacterUI until runtime ready.
		return
	end

	if event == "PLAYER_LOGIN" then
		loggedIn = true
		tryArmRuntimeReady()
		return
	end

	if event == "PLAYER_ENTERING_WORLD" then
		sawEnteringWorld = true
		loggedIn = true
		-- Loading screen may still be up briefly after PEW; settle clock starts when it clears.
		settleDeadline = nil
		tryArmRuntimeReady()
		if not runtimeReady then
			return
		end
		GS2.ScheduleSlotTipCapture("player", 0.25, true)
		GS2.UpdateCharacterOverlay()
		return
	end

	-- Everything below requires post-load settle.
	if not runtimeReady then
		return
	end

	if event == "PLAYER_EQUIPMENT_CHANGED" then
		GS2.InvalidatePlayer()
		GS2.ScheduleSlotTipCapture("player", 0.15, true)
		GS2.UpdateCharacterOverlay()
	elseif event == "INSPECT_READY" then
		local guid = ...
		local unit = nil
		local isInspectUnit = false
		if InspectFrame and InspectFrame:IsShown() and InspectFrame.unit and UnitGUID(InspectFrame.unit) == guid then
			unit = InspectFrame.unit
			isInspectUnit = true
		elseif UnitExists("mouseover") and UnitGUID("mouseover") == guid then
			unit = "mouseover"
		elseif UnitExists("target") and UnitGUID("target") == guid then
			unit = "target"
		end
		-- Inspect UI: ScoreInspectUnit waits for readable links (no SetInventoryItem).
		if isInspectUnit then
			GS2.ScoreInspectUnit(unit)
		elseif unit then
			GS2.ScheduleSlotTipCapture(unit, 0.15, true)
		end
		GS2.OnInspectReady(guid)
		GS2.UpdateInspectOverlay()
	elseif event == "UNIT_INVENTORY_CHANGED" then
		local unit = ...
		if unit == "player" then
			GS2.InvalidatePlayer()
			GS2.ScheduleSlotTipCapture("player", 0.15, true)
			GS2.UpdateCharacterOverlay()
		elseif InspectFrame and InspectFrame:IsShown() and InspectFrame.unit and UnitIsUnit(unit, InspectFrame.unit) then
			local guid = UnitGUID(unit)
			if guid then
				GS2.InvalidateGuid(guid)
			end
			GS2.ScoreInspectUnit(unit)
			GS2.UpdateInspectOverlay()
		end
	elseif event == "PLAYER_TARGET_CHANGED" then
		if InspectFrame and InspectFrame:IsShown() then
			GS2.UpdateInspectOverlay()
		end
		GS2.OnTargetChanged()
	elseif event == "PARTY_MEMBERS_CHANGED" or event == "RAID_ROSTER_UPDATE" then
		-- warm-up tick will enqueue group members
	end
end)

frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_LOGIN")
frame:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
frame:RegisterEvent("PLAYER_ENTERING_WORLD")
frame:RegisterEvent("UNIT_INVENTORY_CHANGED")
frame:RegisterEvent("PLAYER_TARGET_CHANGED")
frame:RegisterEvent("PARTY_MEMBERS_CHANGED")
frame:RegisterEvent("RAID_ROSTER_UPDATE")

pcall(function()
	frame:RegisterEvent("INSPECT_READY")
end)

-- Boot OnUpdate only arms readiness; real work starts after settle.
frame:SetScript("OnUpdate", function(self, elapsed)
	if not runtimeReady then
		tryArmRuntimeReady()
		return
	end
	GS2.OnCacheUpdate(elapsed)
end)

SLASH_GEARSCORE21 = "/gs2"
SLASH_GEARSCORE22 = "/gearscore2"
SlashCmdList["GEARSCORE2"] = function(msg)
	msg = strlower(strtrim(msg or ""))
	if not GS2.IsRuntimeReady() then
		print("GearScore2 — still starting up, try again in a moment.")
		return
	end
	if msg == "cache" then
		local entry = GS2.RequestUnitScore("player")
		print(string.format("GearScore2 v%s — your GS: %s iLvl: %s", GS2.VERSION, tostring(entry and entry.gs), tostring(entry and entry.ilvl)))
		return
	end
	if msg == "dump" or msg == "dump mouseover" or msg == "dump target" or msg == "dump player" then
		local unit = "player"
		if msg == "dump mouseover" or (msg == "dump" and UnitExists("mouseover")) then
			unit = UnitExists("mouseover") and "mouseover" or "player"
		elseif msg == "dump target" then
			unit = "target"
		elseif msg == "dump player" then
			unit = "player"
		end
		GS2.DebugDumpSlotSources(unit, "slash")
		return
	end
	if msg == "dump off" then
		GS2.DEBUG_TRANSMOG_DUMP = false
		print("GS2 transmog dump off")
		return
	end
	if msg == "dump on" then
		GS2.DEBUG_TRANSMOG_DUMP = true
		print("GS2 transmog dump on")
		return
	end
	print("GearScore2 v" .. GS2.VERSION .. " — /gs2 cache | dump [mouseover|target|player] | dump on|off")
	print("Disable GearScoreLite to avoid double tooltip lines.")
end
