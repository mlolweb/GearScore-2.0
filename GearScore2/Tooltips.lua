-------------------------------------------------------------------------------
-- GearScore2 — Tooltips.lua
-- Unit mouseover GS+iLevel; item tooltips; safe single-line refresh.
-------------------------------------------------------------------------------

local GS2 = GearScore2 or {}
GearScore2 = GS2

local tooltipUnitGuid = nil
local hookBusy = false
local lastAppliedGuid = nil
local lastAppliedStatus = nil
local lastAppliedGs = nil
local lastAppliedIlvl = nil

local string_find = string.find
local UnitExists = UnitExists
local UnitIsPlayer = UnitIsPlayer
local UnitGUID = UnitGUID
local IsEquippableItem = IsEquippableItem

local extrasBuf = {}

local function gray()
	return 0.5, 0.5, 0.5
end

-- Find GearScore: lines; reuse extrasBuf (wiped) to avoid allocs.
local function findGearScoreLines(tooltip)
	local tipName = tooltip:GetName()
	local firstLeft, firstRight
	for i = 1, #extrasBuf do
		extrasBuf[i] = nil
	end
	local extraCount = 0
	local n = tooltip:NumLines() or 0
	for i = 1, n do
		local left = _G[tipName .. "TextLeft" .. i]
		local text = left and left:GetText()
		if text and string_find(text, "^GearScore:", 1, false) then
			if not firstLeft then
				firstLeft = left
				firstRight = _G[tipName .. "TextRight" .. i]
			else
				extraCount = extraCount + 1
				extrasBuf[extraCount] = i
			end
		end
	end
	return firstLeft, firstRight, tipName, extraCount
end

local function clearExtraGearScoreLines(tipName, extraCount)
	for i = 1, extraCount do
		local idx = extrasBuf[i]
		local left = _G[tipName .. "TextLeft" .. idx]
		local right = _G[tipName .. "TextRight" .. idx]
		if left then
			left:SetText(nil)
			left:Hide()
		end
		if right then
			right:SetText(nil)
			right:Hide()
		end
	end
end

local function applyUnitScoreLine(tooltip, entry, status)
	local leftText, rightText, r, g, b
	local st = status or (entry and entry.status)

	-- Prefer a ready cached score even if a transient status sneaks through.
	if entry and entry.status == "ready" and entry.gs ~= nil and (st == "oor" or st == "failed" or st == "loading") then
		st = "ready"
	end

	if st == "ready" and entry then
		local gs = entry.gs or 0
		local ilvl = entry.ilvl or 0
		leftText = "GearScore: " .. gs
		rightText = "(iLevel: " .. ilvl .. ")"
		r, g, b = GS2.GetQualityRGB(gs)
	elseif st == "oor" or (entry and entry.reason == "oor") then
		leftText = "GearScore: " .. (GS2.OOR_TEXT or "...out of range")
		rightText = ""
		r, g, b = gray()
	elseif st == "loading" or st == "starting" then
		leftText = "GearScore: " .. GS2.LOADING_TEXT
		rightText = ""
		r, g, b = gray()
	else
		leftText = "GearScore: N/A"
		rightText = "(iLevel: N/A)"
		r, g, b = gray()
	end

	local left, right, tipName, extraCount = findGearScoreLines(tooltip)
	if extraCount > 0 then
		clearExtraGearScoreLines(tipName, extraCount)
	end

	if left then
		left:SetText(leftText)
		left:SetTextColor(r, g, b)
		left:Show()
		if right then
			right:SetText(rightText)
			right:SetTextColor(r, g, b)
			right:Show()
		end
	else
		tooltip:AddDoubleLine(leftText, rightText, r, g, b, r, g, b)
	end
end

local function setLastApplied(guid, status, gs, ilvl)
	lastAppliedGuid = guid
	lastAppliedStatus = status
	lastAppliedGs = gs
	lastAppliedIlvl = ilvl
end

local function isSameApplied(guid, status, gs, ilvl)
	return lastAppliedGuid == guid
		and lastAppliedStatus == status
		and lastAppliedGs == gs
		and lastAppliedIlvl == ilvl
end

function GS2.GetTooltipUnitGuid()
	return tooltipUnitGuid
end

function GS2.IsTooltipShowingLoading()
	return lastAppliedStatus == "loading" or lastAppliedStatus == "starting"
end

-- Target acquired: if unit tip is stuck on "..." for that player, score and refresh.
function GS2.OnTargetChanged()
	if GS2.IsRuntimeReady and not GS2.IsRuntimeReady() then
		return
	end
	if not UnitExists("target") or not UnitIsPlayer("target") then
		return
	end
	local targetGuid = UnitGUID("target")
	if not targetGuid then
		return
	end

	local mouseGuid = (UnitExists("mouseover") and UnitIsPlayer("mouseover")) and UnitGUID("mouseover") or nil
	local tipMatches = tooltipUnitGuid == targetGuid
	local mouseMatches = mouseGuid == targetGuid
	if not tipMatches and not mouseMatches then
		return
	end
	if not GameTooltip:IsShown() then
		return
	end
	if not GS2.IsTooltipShowingLoading() then
		return
	end

	-- Target token is stable for NotifyInspect; use mouseover if that is the tip unit.
	local unit = "target"
	local tipName, tipUnit = GameTooltip:GetUnit()
	if tipUnit and UnitExists(tipUnit) and UnitGUID(tipUnit) == targetGuid then
		unit = tipUnit
	elseif mouseMatches then
		unit = "mouseover"
	end

	tooltipUnitGuid = targetGuid
	hookBusy = true
	local entry, status = GS2.RequestUnitScore(unit, GS2.PRIORITY_MOUSEOVER)
	if tipUnit and UnitGUID(tipUnit) == targetGuid then
		applyUnitScoreLine(GameTooltip, entry, status)
		setLastApplied(
			targetGuid,
			status or (entry and entry.status),
			entry and entry.gs,
			entry and entry.ilvl
		)
		if status == "ready" or (entry and entry.status == "ready") then
			GameTooltip:Show()
		end
	end
	hookBusy = false
end

function GS2.HookSetUnit(tooltip)
	if hookBusy then
		return
	end
	if GS2.IsRuntimeReady and not GS2.IsRuntimeReady() then
		return
	end
	tooltip = tooltip or GameTooltip

	local name, unit = tooltip:GetUnit()
	if not name or not unit or not UnitExists(unit) then
		tooltipUnitGuid = nil
		setLastApplied(nil, nil, nil, nil)
		return
	end
	if not UnitIsPlayer(unit) then
		tooltipUnitGuid = nil
		setLastApplied(nil, nil, nil, nil)
		return
	end

	tooltipUnitGuid = UnitGUID(unit)

	hookBusy = true
	local entry, status = GS2.RequestUnitScore(unit, GS2.PRIORITY_MOUSEOVER)
	applyUnitScoreLine(tooltip, entry, status)
	setLastApplied(
		tooltipUnitGuid,
		status or (entry and entry.status),
		entry and entry.gs,
		entry and entry.ilvl
	)
	hookBusy = false
end

local function refreshUnitTooltipIfNeeded(guid, entry)
	if hookBusy then
		return
	end
	if not guid or guid ~= tooltipUnitGuid then
		return
	end
	if not entry then
		return
	end
	-- Skip pure loading spam; ready / oor / failed must refresh the visible line.
	if entry.status == "loading" then
		return
	end
	if not GameTooltip:IsShown() then
		return
	end
	local tipName, tipUnit = GameTooltip:GetUnit()
	if not tipUnit or UnitGUID(tipUnit) ~= guid then
		return
	end

	if isSameApplied(guid, entry.status, entry.gs, entry.ilvl) then
		return
	end

	applyUnitScoreLine(GameTooltip, entry, entry.status)
	setLastApplied(guid, entry.status, entry.gs, entry.ilvl)
	GameTooltip:Show()
end

GS2.RegisterCacheListener(function(guid, entry)
	refreshUnitTooltipIfNeeded(guid, entry)
end)

function GS2.HookItem(tooltip)
	if not tooltip then
		return
	end
	if GS2.IsRuntimeReady and not GS2.IsRuntimeReady() then
		return
	end
	local ItemName, ItemLink = tooltip:GetItem()
	if not ItemLink then
		return
	end
	if not IsEquippableItem(ItemLink) then
		return
	end

	-- Score the tip's own GetItem link (same item Blizzard shows). No SetInventoryItem.
	local left, right, tipName, extraCount = findGearScoreLines(tooltip)
	if extraCount > 0 then
		clearExtraGearScoreLines(tipName, extraCount)
	end

	local ItemScore, ItemLevel, _, Red, Green, Blue = GS2.GetItemScore(ItemLink)
	if ItemScore and ItemScore >= 0 then
		local leftText = "GearScore: " .. ItemScore
		local rightText = "(iLevel " .. (ItemLevel or 0) .. ")"
		if left then
			left:SetText(leftText)
			left:SetTextColor(Red, Blue, Green)
			left:Show()
			if right then
				right:SetText(rightText)
				right:SetTextColor(Red, Blue, Green)
				right:Show()
			end
		else
			tooltip:AddDoubleLine(leftText, rightText, Red, Blue, Green, Red, Blue, Green)
		end
	elseif ItemLevel and not left then
		tooltip:AddLine("iLevel " .. ItemLevel)
	end
end

function GS2.InitTooltips()
	GameTooltip:HookScript("OnTooltipSetUnit", function(tip)
		GS2.HookSetUnit(tip)
	end)
	GameTooltip:HookScript("OnTooltipSetItem", function(tip)
		GS2.HookItem(tip)
	end)
	if ItemRefTooltip then
		ItemRefTooltip:HookScript("OnTooltipSetItem", function(tip)
			GS2.HookItem(tip)
		end)
	end
	if ShoppingTooltip1 then
		ShoppingTooltip1:HookScript("OnTooltipSetItem", function(tip)
			GS2.HookItem(tip)
		end)
	end
	if ShoppingTooltip2 then
		ShoppingTooltip2:HookScript("OnTooltipSetItem", function(tip)
			GS2.HookItem(tip)
		end)
	end
	-- No SetInventoryItem → NotifyInspect hook (raced Blizzard Inspect and emptied slot tips).

	GameTooltip:HookScript("OnHide", function()
		tooltipUnitGuid = nil
		setLastApplied(nil, nil, nil, nil)
	end)
end
