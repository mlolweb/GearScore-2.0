-------------------------------------------------------------------------------
-- GearScore2 ExtraFuncs.lua (source; embedded into GearScore2.lua on deploy)
-- DUEL_REQUESTED StaticPopup: GS, Resilience, icons 13/14/16
-------------------------------------------------------------------------------

local GS2 = GearScore2 or {}
GearScore2 = GS2

local ICON_SLOTS = { 13, 14, 16 }
local ICON_SIZE = 26
local ICON_GAP = 6
local EXTRA_HEIGHT = 70
local BTN_BOTTOM_Y = 16
local BTN_LIFT = 58
local PANEL_NAME = "GS2ExtraFuncsDuelPanel"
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
				if GS2.GetRememberedSlotTipLink then
					link = GS2.GetRememberedSlotTipLink(activeUnit, self.slot) or link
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
		if (not link or not tex) and GS2.GetRememberedSlotTipLink and unit then
			local tipLink = GS2.GetRememberedSlotTipLink(unit, slot)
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
		if GS2.GetQualityRGB then
			r, g, b = GS2.GetQualityRGB(gs)
		end
		gsFS:SetText("GearScore: " .. gs)
		gsFS:SetTextColor(r, g, b)
		resFS:SetText("Resilience: " .. tostring(entry.resilience or 0))
		resFS:SetTextColor(1, 1, 1)
	elseif st == "oor" then
		gsFS:SetText("GearScore: " .. (GS2.OOR_TEXT or "...out of range"))
		gsFS:SetTextColor(0.5, 0.5, 0.5)
		resFS:SetText("Resilience: N/A")
		resFS:SetTextColor(0.5, 0.5, 0.5)
	else
		gsFS:SetText("GearScore: " .. (GS2.LOADING_TEXT or "..."))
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
	if GS2.IsRuntimeReady and not GS2.IsRuntimeReady() then
		paintLabels(nil, "starting")
		paintIcons(unit)
		return
	end
	if not GS2.RequestUnitScore then
		paintLabels(nil, "loading")
		return
	end
	local entry, status = GS2.RequestUnitScore(unit, GS2.PRIORITY_MOUSEOVER or 100)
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

	local entry = activeGuid and GS2.GetCached and GS2.GetCached(activeGuid)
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
	elseif activeUnit and GS2.IsRuntimeReady and GS2.IsRuntimeReady() then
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
	if GS2.RegisterCacheListener then
		GS2.RegisterCacheListener(onCacheUpdate)
		cacheListenerBound = true
	end
end

function GS2.InitExtraFuncs()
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
