-------------------------------------------------------------------------------
-- GearScore2 — CharacterUI.lua
-- PaperDoll + Inspect overlays (GS: / ILevel:). No per-slot icon overlays.
-------------------------------------------------------------------------------

local GS2 = GearScore2 or {}
GearScore2 = GS2

local charGS, charILvl
local inspectGS, inspectILvl
local inspectBoundGuid = nil
local inspectWatchElapsed = 0

local function makeOverlayFont(parent, name)
	local fs = parent:CreateFontString(name, "OVERLAY", "GameFontNormal")
	fs:SetFont("Fonts\\FRIZQT__.TTF", 10)
	fs:SetJustifyH("LEFT")
	return fs
end

local function colorFor(gs)
	local r, g, b = GS2.GetQualityRGB(gs or 0)
	return r, g, b
end

local function updateOverlayTexts(gsFS, ilvlFS, gs, ilvl, loading)
	if not gsFS or not ilvlFS then
		return
	end
	if loading then
		local load = GS2.GetLoadingDisplay()
		gsFS:SetText("GS: " .. load)
		ilvlFS:SetText("ILevel: " .. load)
		gsFS:SetTextColor(0.5, 0.5, 0.5, 1)
		ilvlFS:SetTextColor(0.5, 0.5, 0.5, 1)
		return
	end
	if gs == nil then
		gsFS:SetText("GS: N/A")
		ilvlFS:SetText("ILevel: N/A")
		gsFS:SetTextColor(0.5, 0.5, 0.5, 1)
		ilvlFS:SetTextColor(0.5, 0.5, 0.5, 1)
		return
	end
	local r, g, b = colorFor(gs)
	gsFS:SetText("GS: " .. tostring(gs))
	ilvlFS:SetText("ILevel: " .. tostring(ilvl or 0))
	gsFS:SetTextColor(r, g, b, 1)
	ilvlFS:SetTextColor(r, g, b, 1)
end

local function getInspectUnit()
	if not InspectFrame then
		return nil
	end
	local unit = InspectFrame.unit
	if unit and UnitExists(unit) then
		return unit
	end
	if UnitExists("target") and UnitIsPlayer("target") then
		return "target"
	end
	return nil
end

function GS2.UpdateCharacterOverlay()
	local entry = GS2.RequestUnitScore("player")
	if entry and entry.status == "ready" then
		updateOverlayTexts(charGS, charILvl, entry.gs or 0, entry.ilvl or 0, false)
	else
		updateOverlayTexts(charGS, charILvl, nil, nil, true)
	end
end

function GS2.UpdateInspectOverlay()
	if not InspectFrame or not InspectFrame:IsShown() then
		inspectBoundGuid = nil
		return
	end
	local unit = getInspectUnit()
	if not unit or not UnitIsPlayer(unit) then
		inspectBoundGuid = nil
		updateOverlayTexts(inspectGS, inspectILvl, nil, nil, false)
		return
	end

	local guid = UnitGUID(unit)
	if not guid then
		updateOverlayTexts(inspectGS, inspectILvl, nil, nil, false)
		return
	end

	-- Unit swapped: show cached GS immediately if present, then refresh in background.
	if inspectBoundGuid ~= guid then
		inspectBoundGuid = guid
		local cached = GS2.GetCached(guid)
		if cached and cached.status == "ready" then
			updateOverlayTexts(inspectGS, inspectILvl, cached.gs or 0, cached.ilvl or 0, false)
		else
			updateOverlayTexts(inspectGS, inspectILvl, nil, nil, true)
		end
		GS2.ScoreInspectUnit(unit)
	else
		inspectBoundGuid = guid
	end

	-- Observe Blizzard inspect data only — never RequestUnitScore/NotifyInspect here.
	local entry, status = GS2.RefreshFromInspectUI(unit)
	if entry and entry.status == "ready" then
		updateOverlayTexts(inspectGS, inspectILvl, entry.gs or 0, entry.ilvl or 0, false)
	elseif status == "loading" or (entry and entry.status == "loading") then
		-- Keep cached numbers if we already painted them; only show ... when nothing ready.
		if not (entry and entry.gs) then
			updateOverlayTexts(inspectGS, inspectILvl, nil, nil, true)
		end
	elseif status == "failed" or (entry and entry.status == "failed") then
		updateOverlayTexts(inspectGS, inspectILvl, nil, nil, false)
	else
		updateOverlayTexts(inspectGS, inspectILvl, nil, nil, true)
	end
end

-- Blizzard NotifyInspect / InspectUnit / Watch while Inspect UI is up.
function GS2.OnInspectUnitChanged(unit)
	if not InspectFrame or not InspectFrame:IsShown() then
		return
	end
	unit = unit or InspectFrame.unit
	if not unit or not UnitExists(unit) then
		return
	end
	GS2.ScoreInspectUnit(unit)
	GS2.UpdateInspectOverlay()
end

local function createCharacterOverlay()
	if not PaperDollFrame then
		return
	end
	charGS = makeOverlayFont(PaperDollFrame, "GearScore2_CharGS")
	charILvl = makeOverlayFont(PaperDollFrame, "GearScore2_CharILvl")
	-- Yellow-rect zone: left of model, above Spell stats (unchanged).
	charGS:SetPoint("BOTTOMLEFT", PaperDollFrame, "TOPLEFT", 72, -253)
	charILvl:SetPoint("BOTTOMLEFT", PaperDollFrame, "TOPLEFT", 72, -265)
	charGS:SetText("GS: 0")
	charILvl:SetText("ILevel: 0")
	charGS:Show()
	charILvl:Show()

	PaperDollFrame:HookScript("OnShow", function()
		GS2.UpdateCharacterOverlay()
	end)
end

local function createInspectOverlay()
	local parent = InspectPaperDollFrame or InspectFrame
	if not parent then
		return
	end
	if inspectGS then
		return
	end
	inspectGS = makeOverlayFont(parent, "GearScore2_InspectGS")
	inspectILvl = makeOverlayFont(parent, "GearScore2_InspectILvl")
	-- Inspect-only: lower toward bottom of central model pane (not mid-model).
	local anchor = InspectModelFrame or parent
	inspectGS:ClearAllPoints()
	inspectILvl:ClearAllPoints()
	inspectGS:SetPoint("BOTTOMLEFT", anchor, "BOTTOMLEFT", 10, 28)
	inspectILvl:SetPoint("BOTTOMLEFT", anchor, "BOTTOMLEFT", 10, 16)
	inspectGS:SetText("GS: 0")
	inspectILvl:SetText("ILevel: 0")
	inspectGS:Show()
	inspectILvl:Show()

	if InspectFrame then
		InspectFrame:HookScript("OnShow", function()
			inspectBoundGuid = nil
			local unit = getInspectUnit()
			-- Abort other-unit GS work immediately so Inspect slot tips are not delayed.
			if unit then
				GS2.OnBlizzardNotifyInspect(unit)
			end
			GS2.UpdateInspectOverlay()
		end)
		InspectFrame:HookScript("OnHide", function()
			inspectBoundGuid = nil
			-- Resume mouseover / warm-up queue paused while Inspect owned NotifyInspect.
			GS2.ProcessQueue()
		end)
	end
	if InspectPaperDollFrame then
		InspectPaperDollFrame:HookScript("OnShow", function()
			GS2.UpdateInspectOverlay()
		end)
	end

	-- Observe Blizzard's NotifyInspect — ignore our mouseover-preempt notifies.
	hooksecurefunc("NotifyInspect", function(unit)
		if GS2.IsOwnNotifyInspect() then
			return
		end
		if InspectFrame and InspectFrame:IsShown() then
			GS2.OnInspectUnitChanged(unit)
		end
	end)

	if InspectUnit then
		hooksecurefunc("InspectUnit", function(unit)
			if InspectFrame and InspectFrame:IsShown() then
				-- InspectUnit sets up the frame; Blizzard will NotifyInspect.
				-- Clear stale overlay GUID; score after NotifyInspect / READY / gear poll.
				if unit and UnitGUID(unit) and UnitGUID(unit) ~= inspectBoundGuid then
					inspectBoundGuid = nil
					updateOverlayTexts(inspectGS, inspectILvl, nil, nil, true)
				end
				GS2.UpdateInspectOverlay()
			end
		end)
	end
end

function GS2.InitCharacterUI()
	createCharacterOverlay()
	-- When Blizzard builds a slot tip, remember that link for aggregates.
	if GameTooltip and GameTooltip.SetInventoryItem then
		hooksecurefunc(GameTooltip, "SetInventoryItem", function(self, unit, slot)
			if GS2.IsRuntimeReady and not GS2.IsRuntimeReady() then
				return
			end
			local _, link = self:GetItem()
			if link then
				GS2.RememberSlotTipLink(unit, slot, link)
				GS2.RescoreIfAggregateMismatch(unit)
			end
		end)
	end
	GS2.UpdateCharacterOverlay()

	if IsAddOnLoaded("Blizzard_InspectUI") then
		createInspectOverlay()
	end
end

function GS2.OnInspectUILoaded()
	createInspectOverlay()
	GS2.UpdateInspectOverlay()
end

-- Always track InspectFrame unit changes (swap without relying only on NotifyInspect).
function GS2.WatchInspectUnit(elapsed)
	if not InspectFrame or not InspectFrame:IsShown() then
		inspectWatchElapsed = 0
		return
	end
	inspectWatchElapsed = inspectWatchElapsed + (elapsed or 0)
	if inspectWatchElapsed < 0.1 then
		return
	end
	inspectWatchElapsed = 0
	local unit = getInspectUnit()
	local guid = unit and UnitGUID(unit) or nil
	if guid and guid ~= inspectBoundGuid then
		GS2.OnInspectUnitChanged(unit)
	end
end

GS2.RegisterCacheListener(function(guid, entry)
	if not InspectFrame or not InspectFrame:IsShown() then
		return
	end
	local unit = getInspectUnit()
	if unit and UnitGUID(unit) == guid then
		if entry and entry.status == "loading" then
			updateOverlayTexts(inspectGS, inspectILvl, nil, nil, true)
		elseif entry and entry.status == "ready" then
			updateOverlayTexts(inspectGS, inspectILvl, entry.gs or 0, entry.ilvl or 0, false)
		elseif entry and entry.status == "failed" then
			updateOverlayTexts(inspectGS, inspectILvl, nil, nil, false)
		else
			GS2.UpdateInspectOverlay()
		end
	end
end)
