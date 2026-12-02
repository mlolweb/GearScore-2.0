-------------------------------------------------------------------------------
-- GearScoreX — bootstrap
-- Unique globals vs GearScoreLite. No Ace3.
-- No inspect/scan/tooltip/warm-up until login + loading screen gone + settle delay.
-------------------------------------------------------------------------------

local GSX = GearScoreX or {}
GearScoreX = GSX

GSX.VERSION = "1.0.0"
GSX.BOOT_SETTLE_SECONDS = 2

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
	chat:AddMessage("|cff66ccffGearScore X|r|cffffffff loaded.|r")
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

function GSX.IsRuntimeReady()
	return runtimeReady and true or false
end

local frame = CreateFrame("Frame", "GearScoreXFrame", UIParent)
GSX.frame = frame

local function initUiOnce()
	if uiInited then
		return
	end
	uiInited = true
	GSX.InitTooltips()
	GSX.InitCharacterUI()
	if inspectUiPending or IsAddOnLoaded("Blizzard_InspectUI") then
		inspectUiPending = false
		GSX.OnInspectUILoaded()
	end
end

local function becomeRuntimeReady()
	if runtimeReady then
		return
	end
	runtimeReady = true
	PrintLoadBanner()
	GSX.FlushAllCache()
	initUiOnce()
	if GSX.InitExtraFuncs then
		GSX.InitExtraFuncs()
	end
	GSX.ScheduleSlotTipCapture("player", 0.25, true)
	GSX.UpdateCharacterOverlay()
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
		settleDeadline = GetTime() + (GSX.BOOT_SETTLE_SECONDS or 2)
	end
	if GetTime() < settleDeadline then
		return
	end
	becomeRuntimeReady()
end

frame:SetScript("OnEvent", function(self, event, ...)
	if event == "ADDON_LOADED" then
		local name = ...
		if name == "GearScoreX" then
			-- ExtraFuncs is embedded below (client FrameXML-errors new TOC .lua files).
			if GSX.InitExtraFuncs then
				GSX.InitExtraFuncs()
			end
		elseif name == "Blizzard_InspectUI" then
			if runtimeReady then
				GSX.OnInspectUILoaded()
			else
				inspectUiPending = true
			end
		end
		-- Defer InitTooltips / InitCharacterUI until runtime ready.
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
		GSX.ScheduleSlotTipCapture("player", 0.25, true)
		GSX.UpdateCharacterOverlay()
		return
	end

	-- Everything below requires post-load settle.
	if not runtimeReady then
		return
	end

	if event == "PLAYER_EQUIPMENT_CHANGED" then
		GSX.InvalidatePlayer()
		GSX.ScheduleSlotTipCapture("player", 0.15, true)
		GSX.UpdateCharacterOverlay()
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
			GSX.ScoreInspectUnit(unit)
		elseif unit then
			GSX.ScheduleSlotTipCapture(unit, 0.15, true)
		end
		GSX.OnInspectReady(guid)
		GSX.UpdateInspectOverlay()
	elseif event == "UNIT_INVENTORY_CHANGED" then
		local unit = ...
		if unit == "player" then
			GSX.InvalidatePlayer()
			GSX.ScheduleSlotTipCapture("player", 0.15, true)
			GSX.UpdateCharacterOverlay()
		elseif InspectFrame and InspectFrame:IsShown() and InspectFrame.unit and UnitIsUnit(unit, InspectFrame.unit) then
			local guid = UnitGUID(unit)
			if guid then
				GSX.InvalidateGuid(guid)
			end
			GSX.ScoreInspectUnit(unit)
			GSX.UpdateInspectOverlay()
		end
	elseif event == "PLAYER_TARGET_CHANGED" then
		if InspectFrame and InspectFrame:IsShown() then
			GSX.UpdateInspectOverlay()
		end
		GSX.OnTargetChanged()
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
	GSX.OnCacheUpdate(elapsed)
end)

-- GSX_EXTRAFUNCS_BEGIN
-------------------------------------------------------------------------------
-- GearScoreX ExtraFuncs.lua (source; embedded into GearScoreX.lua on deploy)
-- DUEL_REQUESTED StaticPopup: GS, Resilience, icons 13/14/16
-------------------------------------------------------------------------------

local GSX = GearScoreX or {}
GearScoreX = GSX

local ICON_SLOTS = { 13, 14, 16 }
local ICON_SIZE = 26
local ICON_GAP = 6
local EXTRA_HEIGHT = 70
local BTN_BOTTOM_Y = 16
local BTN_LIFT = 58
local PANEL_NAME = "GSXExtraFuncsDuelPanel"
local ICON_ROW_WIDTH = ICON_SIZE * 3 + ICON_GAP * 2

local activePopup = nil
local activeName = nil
local activeGuid = nil
local activeUnit = nil
local resolveElapsed = 0
local cacheListenerBound = false
local hooksInstalled = false
local dialogOnShowWrapped = false
local inited = false
local framesBuilt = false

local panel, gsFS, resFS, icons
local ticker, eventFrame

local function findDuelPopup()
	local n = STATICPOPUP_NUMDIALOGS or 4
	for i = 1, n do
		local frame = _G["StaticPopup" .. i]
		if frame and frame:IsShown() and frame.which == "DUEL_REQUESTED" then
			return frame, i
		end
	end
	return nil, nil
end

local function namesMatch(a, b)
	if not a or not b then
		return false
	end
	return string.lower(a) == string.lower(b)
end

local function resolveUnitByName(name)
	if not name then
		return nil
	end
	local checks = { "target", "mouseover", "focus" }
	for _, u in ipairs(checks) do
		if UnitExists(u) and UnitIsPlayer(u) and namesMatch(UnitName(u), name) then
			return u
		end
	end
	local nRaid = GetNumRaidMembers and GetNumRaidMembers() or 0
	if nRaid > 0 then
		for i = 1, nRaid do
			local u = "raid" .. i
			if UnitExists(u) and UnitIsPlayer(u) and namesMatch(UnitName(u), name) then
				return u
			end
		end
	else
		local nParty = GetNumPartyMembers and GetNumPartyMembers() or 0
		for i = 1, nParty do
			local u = "party" .. i
			if UnitExists(u) and UnitIsPlayer(u) and namesMatch(UnitName(u), name) then
				return u
			end
		end
	end
	return nil
end

local function ensurePanel()
	if panel then
		return panel
	end

	panel = CreateFrame("Frame", PANEL_NAME, UIParent)
	panel:SetWidth(280)
	panel:SetHeight(EXTRA_HEIGHT - 8)
	panel:Hide()

	gsFS = panel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
	gsFS:SetPoint("TOP", panel, "TOP", 0, -2)
	gsFS:SetJustifyH("CENTER")
	gsFS:SetText("GearScore: ...")

	resFS = panel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
	resFS:SetPoint("TOP", gsFS, "BOTTOM", 0, -2)
	resFS:SetJustifyH("CENTER")
	resFS:SetText("Resilience: ...")

	icons = {}
	local row = CreateFrame("Frame", nil, panel)
	row:SetWidth(ICON_ROW_WIDTH)
	row:SetHeight(ICON_SIZE)
	row:SetPoint("TOP", resFS, "BOTTOM", 0, -4)
	panel.iconRow = row

	local prev
	for i, slot in ipairs(ICON_SLOTS) do
		local btn = CreateFrame("Button", PANEL_NAME .. "Icon" .. slot, row)
		btn:SetWidth(ICON_SIZE)
		btn:SetHeight(ICON_SIZE)
		if i == 1 then
			btn:SetPoint("LEFT", row, "LEFT", 0, 0)
		else
			btn:SetPoint("LEFT", prev, "RIGHT", ICON_GAP, 0)
		end
		btn.slot = slot
		btn.tex = btn:CreateTexture(nil, "ARTWORK")
		btn.tex:SetAllPoints(btn)
		btn.tex:Hide()
		btn:EnableMouse(true)
		btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
		btn:SetScript("OnEnter", function(self)
			if not self.link and not (activeUnit and UnitExists(activeUnit)) then
				return
			end
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			local inspectOpen = InspectFrame and InspectFrame:IsShown()
			if self.link then
				GameTooltip:SetHyperlink(self.link)
			elseif activeUnit and not inspectOpen then
				GameTooltip:SetInventoryItem(activeUnit, self.slot)
			elseif activeUnit then
				local link = GetInventoryItemLink(activeUnit, self.slot)
				if GSX.GetRememberedSlotTipLink then
					link = GSX.GetRememberedSlotTipLink(activeUnit, self.slot) or link
				end
				if link then
					GameTooltip:SetHyperlink(link)
				end
			end
			GameTooltip:Show()
		end)
		btn:SetScript("OnLeave", function()
			GameTooltip:Hide()
		end)
		btn:Hide()
		icons[i] = btn
		prev = btn
	end
	return panel
end

local function clearIcons()
	if not icons then
		return
	end
	for _, btn in ipairs(icons) do
		btn.link = nil
		if btn.tex then
			btn.tex:Hide()
		end
		btn:Hide()
	end
end

local function paintIcons(unit)
	ensurePanel()
	for i, slot in ipairs(ICON_SLOTS) do
		local btn = icons[i]
		local tex = unit and GetInventoryItemTexture(unit, slot) or nil
		local link = unit and GetInventoryItemLink(unit, slot) or nil
		if (not link or not tex) and GSX.GetRememberedSlotTipLink and unit then
			local tipLink = GSX.GetRememberedSlotTipLink(unit, slot)
			if tipLink then
				link = tipLink
				if not tex then
					tex = select(10, GetItemInfo(tipLink))
				end
			end
		end
		btn.link = link
		if tex then
			btn.tex:SetTexture(tex)
			btn.tex:Show()
			btn:Show()
		else
			btn.tex:Hide()
			btn:Hide()
		end
	end
end

local function paintLabels(entry, status)
	ensurePanel()
	local st = status or (entry and entry.status)
	if entry and entry.status == "ready" and entry.gs ~= nil then
		st = "ready"
	end

	if st == "ready" and entry then
		local gs = entry.gs or 0
		local r, g, b = 1, 0.82, 0
		if GSX.GetQualityRGB then
			r, g, b = GSX.GetQualityRGB(gs)
		end
		gsFS:SetText("GearScore: " .. gs)
		gsFS:SetTextColor(r, g, b)
		resFS:SetText("Resilience: " .. tostring(entry.resilience or 0))
		resFS:SetTextColor(1, 1, 1)
	elseif st == "oor" then
		gsFS:SetText("GearScore: " .. (GSX.OOR_TEXT or "...out of range"))
		gsFS:SetTextColor(0.5, 0.5, 0.5)
		resFS:SetText("Resilience: N/A")
		resFS:SetTextColor(0.5, 0.5, 0.5)
	else
		gsFS:SetText("GearScore: " .. (GSX.LOADING_TEXT or "..."))
		gsFS:SetTextColor(0.5, 0.5, 0.5)
		resFS:SetText("Resilience: ...")
		resFS:SetTextColor(0.5, 0.5, 0.5)
	end
end

local function restorePopupLayout(popup)
	popup = popup or activePopup
	if not popup then
		return
	end
	local name = popup:GetName()
	local btn1 = _G[name .. "Button1"]
	local btn2 = _G[name .. "Button2"]
	if btn1 then
		btn1:ClearAllPoints()
		btn1:SetPoint("BOTTOMRIGHT", popup, "BOTTOM", -6, BTN_BOTTOM_Y)
	end
	if btn2 then
		btn2:ClearAllPoints()
		btn2:SetPoint("BOTTOMLEFT", popup, "BOTTOM", 6, BTN_BOTTOM_Y)
	end
	if popup.efBaseHeight then
		popup:SetHeight(popup.efBaseHeight)
		popup.efBaseHeight = nil
	end
	popup.efDecorated = nil
end

local function detachPanel()
	local popup = activePopup
	if panel then
		panel:Hide()
		panel:SetParent(UIParent)
		panel:ClearAllPoints()
	end
	clearIcons()
	if popup then
		restorePopupLayout(popup)
	end
	activePopup = nil
	activeName = nil
	activeGuid = nil
	activeUnit = nil
	resolveElapsed = 0
end

local function attachPanel(popup)
	if not popup then
		return false
	end
	ensurePanel()

	local name = popup:GetName() or "?"
	local btn1 = _G[name .. "Button1"]
	local btn2 = _G[name .. "Button2"]
	local h = popup:GetHeight() or 85

	-- If Blizzard reset the height after an earlier attach, re-capture base.
	if not popup.efBaseHeight or h < (popup.efBaseHeight + (EXTRA_HEIGHT * 0.5)) then
		popup.efBaseHeight = h
	end
	popup:SetHeight(popup.efBaseHeight + EXTRA_HEIGHT)

	-- Stock anchors, then lift so GS/icons fit under Accept/Decline.
	if btn1 then
		btn1:ClearAllPoints()
		btn1:SetPoint("BOTTOMRIGHT", popup, "BOTTOM", -6, BTN_BOTTOM_Y + BTN_LIFT)
	end
	if btn2 then
		btn2:ClearAllPoints()
		btn2:SetPoint("BOTTOMLEFT", popup, "BOTTOM", 6, BTN_BOTTOM_Y + BTN_LIFT)
	end

	panel:SetParent(popup)
	panel:SetFrameStrata(popup:GetFrameStrata() or "DIALOG")
	panel:SetFrameLevel((popup:GetFrameLevel() or 1) + 10)
	panel:SetHeight(EXTRA_HEIGHT - 12)
	panel:ClearAllPoints()
	-- Anchor under the buttons (not popup bottom) so layout can't drift into the challenge text.
	if btn1 then
		panel:SetPoint("TOP", btn1, "BOTTOM", 0, -4)
	else
		panel:SetPoint("BOTTOM", popup, "BOTTOM", 0, 8)
	end
	panel:SetPoint("LEFT", popup, "LEFT", 16, 0)
	panel:SetPoint("RIGHT", popup, "RIGHT", -16, 0)
	panel:Show()

	activePopup = popup
	popup.efDecorated = true
	return true
end

local function requestScore(unit)
	if not unit then
		paintLabels(nil, "loading")
		return
	end
	if GSX.IsRuntimeReady and not GSX.IsRuntimeReady() then
		paintLabels(nil, "starting")
		paintIcons(unit)
		return
	end
	if not GSX.RequestUnitScore then
		paintLabels(nil, "loading")
		return
	end
	local entry, status = GSX.RequestUnitScore(unit, GSX.PRIORITY_MOUSEOVER or 100)
	paintLabels(entry, status or "loading")
	paintIcons(unit)
end

local function bindChallenger(name)
	if name and name ~= "" then
		activeName = name
	end
	local unit = resolveUnitByName(activeName)
	activeUnit = unit
	activeGuid = unit and UnitGUID(unit) or nil
	if unit then
		requestScore(unit)
	else
		paintLabels(nil, "loading")
		clearIcons()
	end
end

local function activateDuelPopup(name)
	if name and name ~= "" then
		activeName = name
	end
	local popup = findDuelPopup()
	if not popup then
		return false
	end
	-- Always re-apply layout: Blizzard may resize after the first OnShow hook.
	local ok = pcall(attachPanel, popup)
	if not ok then
		return false
	end
	bindChallenger(activeName)
	return true
end

local function scheduleActivate(name)
	if name and name ~= "" then
		activeName = name
	end
	activateDuelPopup(activeName)
	-- Re-apply for 2 frames so layout wins after Blizzard finishes StaticPopup sizing.
	local f = CreateFrame("Frame")
	local frames = 0
	local t = 0
	f:SetScript("OnUpdate", function(self, elapsed)
		t = t + elapsed
		frames = frames + 1
		activateDuelPopup(activeName)
		if frames >= 3 or t > 1.5 then
			self:SetScript("OnUpdate", nil)
		end
	end)
end

local function onCacheUpdate(guid, entry)
	if not activePopup or not activePopup:IsShown() then
		return
	end
	if activeGuid and guid ~= activeGuid then
		return
	end
	if not activeGuid and entry and activeName and namesMatch(entry.name, activeName) then
		activeGuid = guid
	end
	if activeGuid and guid == activeGuid then
		paintLabels(entry, entry and entry.status)
		if activeUnit then
			paintIcons(activeUnit)
		end
	end
end

local function wrapDialogOnShow()
	if dialogOnShowWrapped then
		return
	end
	if not StaticPopupDialogs or not StaticPopupDialogs["DUEL_REQUESTED"] then
		return
	end
	dialogOnShowWrapped = true
	local info = StaticPopupDialogs["DUEL_REQUESTED"]
	local prev = info.OnShow
	info.OnShow = function(self)
		if prev then
			prev(self)
		end
		local name = activeName
		if self and self.text_arg1 then
			name = self.text_arg1
		end
		scheduleActivate(name)
	end
end

local function installHooks()
	if hooksInstalled then
		return
	end
	hooksInstalled = true
	hooksecurefunc("StaticPopup_Show", function(which, text_arg1)
		if which ~= "DUEL_REQUESTED" then
			return
		end
		scheduleActivate(text_arg1)
	end)
	hooksecurefunc("StaticPopup_Hide", function(which)
		if which == "DUEL_REQUESTED" then
			detachPanel()
		end
	end)
	wrapDialogOnShow()
end

local function onEvent(self, event, arg1)
	if event == "DUEL_REQUESTED" then
		scheduleActivate(arg1)
	elseif event == "DUEL_FINISHED" then
		detachPanel()
	elseif event == "PLAYER_TARGET_CHANGED" and activeName and activePopup then
		local unit = resolveUnitByName(activeName)
		if unit and unit ~= activeUnit then
			activeUnit = unit
			activeGuid = UnitGUID(unit)
			requestScore(unit)
		end
	end
end

local function onTicker(self, elapsed)
	if not activePopup then
		return
	end
	if not activePopup:IsShown() or activePopup.which ~= "DUEL_REQUESTED" then
		detachPanel()
		return
	end
	resolveElapsed = resolveElapsed + elapsed
	if resolveElapsed < 0.25 then
		return
	end
	resolveElapsed = 0

	local entry = activeGuid and GSX.GetCached and GSX.GetCached(activeGuid)
	if entry and entry.status == "ready" then
		paintLabels(entry, "ready")
		if activeUnit then
			paintIcons(activeUnit)
		end
		return
	end

	if activeName and (not activeUnit or not UnitExists(activeUnit) or not namesMatch(UnitName(activeUnit), activeName)) then
		local unit = resolveUnitByName(activeName)
		if unit then
			activeUnit = unit
			activeGuid = UnitGUID(unit)
			requestScore(unit)
		end
	elseif activeUnit and GSX.IsRuntimeReady and GSX.IsRuntimeReady() then
		requestScore(activeUnit)
	end
end

local function buildFrames()
	if framesBuilt then
		return
	end
	framesBuilt = true
	ticker = CreateFrame("Frame")
	ticker:SetScript("OnUpdate", onTicker)
	eventFrame = CreateFrame("Frame")
	eventFrame:RegisterEvent("DUEL_REQUESTED")
	eventFrame:RegisterEvent("DUEL_FINISHED")
	eventFrame:RegisterEvent("PLAYER_TARGET_CHANGED")
	eventFrame:SetScript("OnEvent", onEvent)
end

local function bindCacheListener()
	if cacheListenerBound then
		return
	end
	if GSX.RegisterCacheListener then
		GSX.RegisterCacheListener(onCacheUpdate)
		cacheListenerBound = true
	end
end

function GSX.InitExtraFuncs()
	if inited and hooksInstalled then
		return
	end
	local ok = pcall(function()
		buildFrames()
		ensurePanel()
		bindCacheListener()
		installHooks()
	end)
	if ok then
		inited = true
	end
end
-- GSX_EXTRAFUNCS_END
