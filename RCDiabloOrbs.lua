-- Author      : John Rubin - "Mistra50"
-- Create Date : 8/8/2012 9:03:35 PM
-- Mistra's D3Orbs - rewrite of the previous oUF_D3Orbs_LightWeight
-- The orbs originally appeared in the RothUI by "Zork" and permissive use of all assets and code was given by the original author. 
-- The code in this addon has small chunks of the original still within, but the majority has been rewritten to be free of any external API by John Rubin, aka "Mistra"

--Copyright (C) 2012 John Rubin

--Standard DBAD License.  A mix of MIT and please get my permission before you copy this code license.

--Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

--The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.
--The above copyright holder is notified of the intent of redistribution prior to the release of said redistribution.

--THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.

local RC32_ADDON_NAME = ...
-- what the game let the addon know about auras last time it looked
RC32_AuraState = { hidden = false, generic = "not needed yet" }
if type(RC32_ADDON_NAME) ~= "string" then RC32_ADDON_NAME = "RCDiabloOrbs" end

-- Blocked actions --------------------------------------------------------------
-- When the game stops the addon from doing something reserved for the Blizzard
-- UI, its popup doesn't say what. The game does tell addons, so this writes the
-- name of the blocked action in chat and keeps the last few ("/rcm blocked"
-- lists them), to make the cause findable.
RC32_BlockedActions = {}
do
	local f = CreateFrame("Frame")
	pcall(f.RegisterEvent, f, "ADDON_ACTION_FORBIDDEN")
	pcall(f.RegisterEvent, f, "ADDON_ACTION_BLOCKED")
	local said = {}
	f:SetScript("OnEvent", function(_, event, addon, func)
		if addon ~= RC32_ADDON_NAME then return end
		func = tostring(func)
		local where = ""
		if debugstack then
			local ok, stack = pcall(debugstack, 2, 12, 0)
			if ok and type(stack) == "string" then where = stack end
		end
		local entry = {
			what = func,
			kind = (event == "ADDON_ACTION_FORBIDDEN") and "forbidden" or "blocked in combat",
			combat = InCombatLockdown and InCombatLockdown() and true or false,
			stack = where,
		}
		table.insert(RC32_BlockedActions, entry)
		if #RC32_BlockedActions > 10 then table.remove(RC32_BlockedActions, 1) end
		if RC32AccountData then RC32AccountData.blockedActions = RC32_BlockedActions end
		if not said[func] then
			said[func] = true
			print("|cFF00FF00[RCDiabloOrbs]|r The game blocked this action: |cFFFFCC00" .. func .. "|r (" .. entry.kind .. "). Type /rcm blocked for the details to report.")
		end
	end)
end

-- Client compatibility -------------------------------------------------------
-- Retail (11.0+) and WoW Forever removed some old spell and aura functions, so
-- rebuild them from the newer C_Spell / C_UnitAuras ones where they're missing.
-- They're locals: other addons never see them.
local GetSpellInfo = GetSpellInfo or function(spell)
	if spell == nil or not (C_Spell and C_Spell.GetSpellInfo) then return nil end
	local info = C_Spell.GetSpellInfo(spell)
	if info then
		return info.name, nil, info.iconID, info.castTime, info.minRange, info.maxRange, info.spellID
	end
end
local GetSpellCooldown = GetSpellCooldown or function(spell)
	if not (C_Spell and C_Spell.GetSpellCooldown) then return 0, 0, 1 end
	local info = C_Spell.GetSpellCooldown(spell)
	if info then
		return info.startTime, info.duration, info.isEnabled and 1 or 0, info.modRate
	end
	return 0, 0, 1
end
local IsUsableSpell = IsUsableSpell or function(spell)
	if C_Spell and C_Spell.IsSpellUsable then
		return C_Spell.IsSpellUsable(spell)
	end
	return false, false
end
local UnitDebuff = UnitDebuff or function(unit, index, filter)
	if C_UnitAuras and C_UnitAuras.GetDebuffDataByIndex then
		-- In combat WoW Forever / Retail can refuse aura reads outright ("Auras
		-- cannot be accessed when secret") instead of handing back hidden values.
		-- Treat that as "no debuff to show" rather than an error.
		local ok, a = pcall(C_UnitAuras.GetDebuffDataByIndex, unit, index, filter)
		if not ok or RC32_Secret(a) then
			RC32_AuraState.hidden = true
			return nil
		end
		if a then
			return a.name, a.icon, a.applications, a.dispelName, a.duration, a.expirationTime, a.sourceUnit, nil, nil, a.spellId
		end
	end
end

-- Retail and WoW Forever hide some combat values from addons ("secret
-- values"): they can be shown but not compared or used in math. RC32_Secret
-- tells them apart; on other clients it's always false.
function RC32_Secret(v)
	return issecretvalue ~= nil and issecretvalue(v) or false
end
-- a yes/no answer we can trust (a hidden one counts as "no")
function RC32_True(v)
	return not RC32_Secret(v) and v and true or false
end

-- Version detection and compatibility layer
local _, _, _, tocVersion = GetBuildInfo()
RC32_TOC_VERSION = tocVersion or 0

-- Expansion detection
RC32_IS_VANILLA = RC32_TOC_VERSION < 20000
RC32_IS_TBC = RC32_TOC_VERSION >= 20000 and RC32_TOC_VERSION < 30000
RC32_IS_WRATH = RC32_TOC_VERSION >= 30000 and RC32_TOC_VERSION < 40000
RC32_IS_CATA = RC32_TOC_VERSION >= 40000 and RC32_TOC_VERSION < 50000
RC32_IS_MOP = RC32_TOC_VERSION >= 50000 and RC32_TOC_VERSION < 60000
RC32_IS_MOP_OR_LATER = RC32_TOC_VERSION >= 50000
RC32_IS_CATA_OR_LATER = RC32_TOC_VERSION >= 40000

-- Show the standard Blizzard unit right-click menu
-- Uses MenuUtil on Dragonflight UI, ToggleDropDownMenu on Classic
-- Unit menu system
local RC32_IS_RETAIL = RC32_TOC_VERSION >= 100000
-- WoW Forever reports a 1.x interface number but runs the modern (Retail
-- style) UI: Edit Mode, protected unit frames, action bars drawn higher up.
RC32_MODERN_UI = RC32_IS_RETAIL or issecretvalue ~= nil or EditModeManagerFrame ~= nil


if not ToggleDropDownMenu then
    ToggleDropDownMenu = function() end
end
if not UIDropDownMenu_Initialize then
    UIDropDownMenu_Initialize = function() end
end

-- Create our own player dropdown if Blizzard's was removed (e.g. by ElvUI)
local RC32_PlayerDropDown = nil
local function RC32_GetPlayerDropDown()
    if RC32_PlayerDropDown then return RC32_PlayerDropDown end
    -- Try Blizzard's first
    if PlayerFrameDropDown then
        RC32_PlayerDropDown = PlayerFrameDropDown
        return RC32_PlayerDropDown
    end
    -- Create our own and initialize it with the SELF unit menu
    RC32_PlayerDropDown = CreateFrame("Frame", "RC32PlayerDropDown", UIParent, "UIDropDownMenuTemplate")
    UIDropDownMenu_Initialize(RC32_PlayerDropDown, function(self, level)
        local info = UIDropDownMenu_CreateInfo()
        -- Use Blizzard's built-in unit popup initialization if available
        if UnitPopup_ShowMenu then
            UnitPopup_ShowMenu(self, "SELF", "player")
        end
    end, "MENU")
    return RC32_PlayerDropDown
end

local function RC32_ShowUnitMenu(self, unit)
    if not unit then return end

    if RC32_IS_RETAIL and MenuUtil and MenuUtil.CreateContextMenu then
        self.unit = unit
        self.name = UnitName(unit)
        pcall(MenuUtil.CreateContextMenu, self, function(ownerRegion, rootDescription)
            rootDescription:SetTag("MENU_UNIT_SELF")
        end)
        return
    end

    -- MoP Classic: find or create the dropdown
    local dropdown = nil
    if UnitIsUnit(unit, "player") then
        dropdown = RC32_GetPlayerDropDown()
    elseif unit:match("^pet$") and PetFrameDropDown then
        dropdown = PetFrameDropDown
    elseif unit:match("^party(%d+)$") then
        local n = unit:match("%d+")
        dropdown = _G["PartyMemberFrame"..n.."DropDown"] or PartyMemberFrame1DropDown
    end
    if not dropdown then dropdown = PartyMemberFrame1DropDown end
    if dropdown then
        dropdown.unit = unit
        ToggleDropDownMenu(1, nil, dropdown, self, 0, 0)
    end
end


RC32_ADDON_VERSION = "2.1.8.6"

-- Safe dropdown toggle function (fixes ElvUI compatibility issue)
-- ElvUI skinning can interfere with dropdown button creation, causing nil errors
local function RC32_SafeToggleDropDownMenu(level, value, dropDownFrame, anchorName, xOffset, yOffset)
    -- Force Blizzard to create the dropdown frames/buttons if they don't exist
    if UIDropDownMenu_CreateFrames then
        -- This is Blizzard's function to ensure dropdown list frames exist
        local listFrameName = "DropDownList" .. (level or 1)
        local listFrame = _G[listFrameName]
        if listFrame and (listFrame.numButtons == 0 or listFrame.numButtons == nil) then
            -- Call CreateFrames multiple times to ensure buttons are created
            for i = 1, 8 do
                UIDropDownMenu_CreateFrames(level or 1, i)
            end
        end
    end
    
    -- Now safely call the original function
    if ToggleDropDownMenu then
        ToggleDropDownMenu(level, value, dropDownFrame, anchorName, xOffset, yOffset)
    end
end

-- Power type constants - MoP uses numbers, earlier versions use strings
RC32_POWER_MANA = RC32_IS_MOP_OR_LATER and 0 or "MANA"
RC32_POWER_RAGE = RC32_IS_MOP_OR_LATER and 1 or "RAGE"
RC32_POWER_FOCUS = RC32_IS_MOP_OR_LATER and 2 or "FOCUS"
RC32_POWER_ENERGY = RC32_IS_MOP_OR_LATER and 3 or "ENERGY"
RC32_POWER_RUNIC_POWER = RC32_IS_MOP_OR_LATER and 6 or "RUNIC_POWER"
RC32_POWER_SOUL_SHARDS = RC32_IS_CATA_OR_LATER and (RC32_IS_MOP_OR_LATER and 7 or "SOUL_SHARDS") or nil
RC32_POWER_HOLY_POWER = RC32_IS_CATA_OR_LATER and (RC32_IS_MOP_OR_LATER and 9 or "HOLY_POWER") or nil
RC32_POWER_CHI = RC32_IS_MOP_OR_LATER and 12 or nil
-- Shadow Orbs power index differs between the original MoP client and the modern
-- MoP Classic engine, so resolve it from the game's own enum when available.
RC32_POWER_SHADOW_ORBS = RC32_IS_CATA_OR_LATER and (
	(Enum and Enum.PowerType and Enum.PowerType.ShadowOrbs)
	or SPELL_POWER_SHADOW_ORBS
	or (RC32_IS_MOP_OR_LATER and 13 or "SHADOW_ORBS")
) or nil
RC32_POWER_BURNING_EMBERS = RC32_IS_MOP_OR_LATER and 14 or nil
RC32_POWER_DEMONIC_FURY = RC32_IS_MOP_OR_LATER and 15 or nil

-- Safe UnitPower wrapper that handles version differences
local function rawUnitPower(unit, powerType)
	if powerType == nil then
		return UnitPower(unit)
	end
	-- For pre-MoP, if we got a number, don't pass it
	if not RC32_IS_MOP_OR_LATER and type(powerType) == "number" then
		return UnitPower(unit)
	end
	return UnitPower(unit, powerType)
end

local function rawUnitPowerMax(unit, powerType)
	if powerType == nil then
		return UnitPowerMax(unit)
	end
	-- For pre-MoP, if we got a number, don't pass it
	if not RC32_IS_MOP_OR_LATER and type(powerType) == "number" then
		return UnitPowerMax(unit)
	end
	return UnitPowerMax(unit, powerType)
end

-- These always return plain numbers. When Retail / WoW Forever hide the values
-- in combat, the max is the last one seen out of combat and the current value
-- comes from the readable percentage.
local RC32_powerMaxSeen = {}
function RC32_UnitPowerMax(unit, powerType)
	local mx = rawUnitPowerMax(unit, powerType)
	local key = tostring(unit) .. ":" .. tostring(powerType)
	if RC32_Secret(mx) then
		return RC32_powerMaxSeen[key] or 5
	end
	if mx then RC32_powerMaxSeen[key] = mx end
	return mx
end

function RC32_UnitPower(unit, powerType)
	local v = rawUnitPower(unit, powerType)
	if not RC32_Secret(v) then
		return v
	end
	local mx = RC32_UnitPowerMax(unit, powerType) or 5
	local curve = CurveConstants and CurveConstants.ScaleTo100
	local ok, pct = false, nil
	if UnitPowerPercent then
		ok, pct = pcall(UnitPowerPercent, unit, powerType, false, curve)
	end
	if not ok or type(pct) ~= "number" or RC32_Secret(pct) then
		return 0
	end
	if not curve then pct = pct * 100 end
	return math.floor(pct / 100 * mx + 0.5)
end

-- Combo points counted from your own casts, for when the game hides both the
-- count and its percentage (WoW Forever in combat): a builder adds one, a
-- finisher spends them all, a new target starts at 0. Spell names come from
-- the game, so this works in every language.
local RC32_comboModel = { cp = 0, guid = nil }
local RC32_comboKind
local RC32_COMBO_BUILDERS = {
	1082, 1822, 5221, 6785, 9005, -- Claw, Rake, Shred, Ravage, Pounce
	1752, 53, 1776, 703, 16511, 14278, 1833, -- Sinister Strike, Backstab, Gouge, Garrote, Hemorrhage, Ghostly Strike, Cheap Shot
}
local RC32_COMBO_FINISHERS = {
	1079, 22568, -- Rip, Ferocious Bite
	2098, 5171, 1943, 408, 8647, -- Eviscerate, Slice and Dice, Rupture, Kidney Shot, Expose Armor
}
-- WoW Forever's own and later builders/finishers, by English name
local RC32_COMBO_NAMES = { ["Shank"] = 1, ["Mutilate"] = 1, ["Primal Bite"] = 1, ["Mangle"] = 1,
	["Maim"] = 0, ["Savage Roar"] = 0, ["Envenom"] = 0 }

local function RC32_SpellNameOf(id)
	if C_Spell and C_Spell.GetSpellName then
		local ok, n = pcall(C_Spell.GetSpellName, id)
		if ok and type(n) == "string" and not RC32_Secret(n) then return n end
	end
	if GetSpellInfo then
		local ok, n = pcall(GetSpellInfo, id)
		if ok and type(n) == "string" and not RC32_Secret(n) then return n end
	end
	return nil
end

local function RC32_ComboKindOf(spellID)
	if not RC32_comboKind then
		RC32_comboKind = {}
		for n, k in pairs(RC32_COMBO_NAMES) do RC32_comboKind[n] = k end
		for _, id in ipairs(RC32_COMBO_BUILDERS) do
			local n = RC32_SpellNameOf(id)
			if n then RC32_comboKind[n] = 1 end
		end
		for _, id in ipairs(RC32_COMBO_FINISHERS) do
			local n = RC32_SpellNameOf(id)
			if n then RC32_comboKind[n] = 0 end
		end
	end
	local n = RC32_SpellNameOf(spellID)
	return n and RC32_comboKind[n]
end

local function RC32_TargetGUID()
	local ok, g = pcall(UnitGUID, "target")
	if ok and g ~= nil and not RC32_Secret(g) then return g end
	return nil
end

function RC32_NoteComboCast(spellID)
	if spellID == nil or RC32_Secret(spellID) then return end
	local kind = RC32_ComboKindOf(spellID)
	if kind == nil then return end
	local g = RC32_TargetGUID()
	if g ~= RC32_comboModel.guid then
		RC32_comboModel.guid, RC32_comboModel.cp = g, 0
	end
	if kind == 1 then
		RC32_comboModel.cp = math.min(5, RC32_comboModel.cp + 1)
	else
		RC32_comboModel.cp = 0
	end
end

do
	local f = CreateFrame("Frame")
	if not (f.RegisterUnitEvent and pcall(f.RegisterUnitEvent, f, "UNIT_SPELLCAST_SUCCEEDED", "player")) then
		f:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED")
	end
	f:SetScript("OnEvent", function(_, _, unit, _, spellID)
		if unit == "player" then
			RC32_NoteComboCast(spellID)
		end
	end)
end

-- combo points as a plain number on every client
function RC32_ComboPoints()
	local cp = GetComboPoints and GetComboPoints("player", "target")
	if cp == nil then cp = UnitPower("player", 4) end
	if RC32_Secret(cp) then
		local mx = RC32_powerMaxSeen["player:4"] or 5
		local curve = CurveConstants and CurveConstants.ScaleTo100
		local ok, pct = false, nil
		if UnitPowerPercent then ok, pct = pcall(UnitPowerPercent, "player", 4, false, curve) end
		if ok and type(pct) == "number" and not RC32_Secret(pct) then
			if not curve then pct = pct * 100 end
			return math.floor(pct / 100 * mx + 0.5)
		end
		-- the game hides the percentage too: count from your casts
		if RC32_TargetGUID() ~= RC32_comboModel.guid then return 0 end
		return RC32_comboModel.cp
	end
	cp = tonumber(cp) or 0
	-- readable: keep the cast count in step with the game
	RC32_comboModel.cp, RC32_comboModel.guid = cp, RC32_TargetGUID()
	return cp
end

-- Resolve the Shadow Orbs power index at runtime as a safety net: probe known
-- candidates and cache the one that actually reports a max (Shadow spec only).
-- This self-corrects if the hardcoded/enum index is wrong on this client.
local RC32_shadowOrbPT
function RC32_GetShadowOrbPower()
	if RC32_shadowOrbPT ~= nil then return RC32_shadowOrbPT end
	local cands = {}
	if Enum and Enum.PowerType and Enum.PowerType.ShadowOrbs then cands[#cands+1] = Enum.PowerType.ShadowOrbs end
	if SPELL_POWER_SHADOW_ORBS then cands[#cands+1] = SPELL_POWER_SHADOW_ORBS end
	cands[#cands+1] = RC32_POWER_SHADOW_ORBS or 13
	for _, c in ipairs(cands) do
		if type(c) == "number" then
			local mx = UnitPowerMax("player", c)
			if mx and not RC32_Secret(mx) and mx > 0 then
				RC32_shadowOrbPT = c   -- confirmed valid; cache it
				return c
			end
		end
	end
	return cands[1]  -- best guess; not cached, keep re-checking until Shadow spec
end

-- Check if a class exists in this version
function RC32_ClassExists(className)
	if className == "Monk" then
		return RC32_IS_MOP_OR_LATER
	elseif className == "Death Knight" then
		return RC32_TOC_VERSION >= 30000 -- Wrath+
	end
	return true
end

-- Check if a power type is supported
function RC32_PowerTypeSupported(powerType)
	if powerType == RC32_POWER_HOLY_POWER or powerType == RC32_POWER_SOUL_SHARDS or powerType == RC32_POWER_SHADOW_ORBS then
		return RC32_IS_CATA_OR_LATER
	elseif powerType == RC32_POWER_CHI or powerType == RC32_POWER_BURNING_EMBERS or powerType == RC32_POWER_DEMONIC_FURY then
		return RC32_IS_MOP_OR_LATER
	end
	return true
end

--register the addon message prefix
if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
	C_ChatInfo.RegisterAddonMessagePrefix("RC32")
end

--variable setup
RC32localizedDisplayName, RC32className, RC32classNumber = UnitClass("player")
local charClassNumber = 0
local playerInVehicle --bool for detecting whether or not a player is in a vehicle
local defaultOrbSize = 150
local orbFillingTexture = "MDO_orb_filling8.tga"
local fillRotationTexture = "orb_fillRotation"
local images = "Interface\\AddOns\\RCDiabloOrbs\\images\\"
local fonts = "Interface\\Addons\\RCDiabloOrbs\\fonts\\"
healthOrb = nil 

-- Safe SetScale: defers execution to escape tainted call chains
-- (e.g. Blizzard's LoadAddOn triggers ADDON_LOADED in a tainted path where
-- SetScale is blocked even though InCombatLockdown() returns false)
local function safeSetScale(frame, scale)
	C_Timer.After(1, function()
		if InCombatLockdown() then
			local f = CreateFrame("Frame")
			f:RegisterEvent("PLAYER_REGEN_ENABLED")
			f:SetScript("OnEvent", function(self)
				self:UnregisterAllEvents()
				frame:SetScale(scale)
			end)
		else
			frame:SetScale(scale)
		end
	end)
end
manaOrb = nil
local vehicleInUse

--smooth animation variables
local lastHealthValue, newHealthValue

--color preset definitions per class and assignment
orbClassColors = {
	[0] = {health = {r = 0.78, g = 0.61, b = 0.43, a= 1}, mana = {r = 0.8, g = 0, b = 0, a= 1}, animation = "SPELLS\\WhiteRadiationFog.m2", name = "Warrior"}, --warrior preset

	[1] = {health = {r = 0.96, g = 0.55, b = 0.73, a = 1},mana = {r = 0.0, g = 0.44, b = 0.87, a = 1}, animation = "SPELLS\\WhiteRadiationFog.m2", name = "Paladin"}, --paladin preset

	[2] = {health = {r = 0.67, g = 0.83, b = 0.45, a = 1},mana = {r = 1.1, g = 0.5, b = 0.25, a = 1}, animation = "SPELLS\\WhiteRadiationFog.m2", name = "Hunter"}, --hunter preset

	[3] = {health = {r = 1.00, g = 0.96, b = 0.41, a = 1},mana = {r = 1.00, g = 0.96, b = 0.41, a = 1}, animation = "SPELLS\\WhiteRadiationFog.m2", name = "Rogue"}, --rogue preset

	[4] = {health = {r = 1.00, g = 1.00, b = 1.00, a = 1},mana = {r = 0.0, g = 0.44, b = 0.87, a = 1}, animation = "SPELLS\\WhiteRadiationFog.m2", name = "Priest"}, --priest preset

	[5] = {health = {r = 0.77, g = 0.12, b = 0.23, a = 1},mana = {r = 0.35, g = 0.9, b = 0.9, a = 1}, animation = "SPELLS\\WhiteRadiationFog.m2", name = "Death Knight"}, --death knight preset

	[6] = {health = {r = 0.0, g = 0.44, b = 0.87, a = 1},mana = {r = 0.0, g = 0.44, b = 0.87, a = 1}, animation = "SPELLS\\WhiteRadiationFog.m2", name = "Shaman"}, -- shaman preset

	[7] = {health = {r = 0.41, g = 0.80, b = 0.94, a = 1},mana = {r = 0.0, g = 0.44, b = 0.87, a = 1},  animation = "SPELLS\\WhiteRadiationFog.m2", name = "Mage"}, --mage preset

	[8] = {health = {r = 0.58, g = 0.51, b = 0.79, a = 1},mana = {r = 0.0, g = 0.44, b = 0.87, a = 1},  animation = "SPELLS\\WhiteRadiationFog.m2", name = "Warlock"}, --warlock preset

	[9] = {health = {r = 0.33, g = 0.54, b = 0.52, a = 1},mana = {r = 1.00, g = 1.00, b = 1.00, a = 1},  animation = "SPELLS\\GreenRadiationFog.m2", name = "Monk"}, --monk preset

	[10] = {health = {r = 1.00, g = 0.49, b = 0.04, a = 1},mana = {r = 0.0, g = 0.44, b = 0.87, a = 1},  animation = "SPELLS\\WhiteRadiationFog.m2", name = "Druid"}, --druid preset

	[11] = {health = {r = 0.64, g = 0.19, b = 0.79, a = 1},mana = {r = 0.79, g = 0.26, b = 0.99, a = 1},  animation = "SPELLS\\GreenRadiationFog.m2", name = "Demon Hunter"}, --demon hunter preset (Retail)

	[12] = {health = {r = 0.20, g = 0.58, b = 0.50, a = 1},mana = {r = 0.0, g = 0.44, b = 0.87, a = 1},  animation = "SPELLS\\WhiteRadiationFog.m2", name = "Evoker"} --evoker preset (Retail)
}

local fontChoices = {
	[0] = "Interface\\AddOns\\RCDiabloOrbs\\fonts\\Of Wildflowers and Wings.ttf",
	[1] = "FONTS\\FRIZQT__.ttf"  
}


local function getClassColor()
	if RC32classNumber and orbClassColors[RC32classNumber - 1] then
		-- the English class name, so class checks work in every client language
		RC32className = orbClassColors[RC32classNumber - 1].name
		return RC32classNumber - 1
	else
		local num = table.getn(orbClassColors)
		for i=0,num,1 do
			if orbClassColors[i].name == UnitClass("player") then
				RC32className = UnitClass("player")
				return i 
			end
		end
		print("Did not find the class.  "..tostring(UnitClass("player")))
		RC32className = RC32className or RC32localizedDisplayName
		return 0
	end
end
charClassNumber = getClassColor()

--load preset RC32CharacterData default in the event existing data cannot be recovered
local Hr,Hg,Hb,Ha = orbClassColors[charClassNumber].health.r, orbClassColors[charClassNumber].health.g, orbClassColors[charClassNumber].health.b, orbClassColors[charClassNumber].health.a
local Mr,Mg,Mb,Ma = orbClassColors[charClassNumber].mana.r, orbClassColors[charClassNumber].mana.g, orbClassColors[charClassNumber].mana.b, orbClassColors[charClassNumber].mana.a

local defaultsTable = {
	--health orb vars
	healthOrb = {show = true, scale = 1,textures = {fill = "MDO_orb_filling2.tga", rotation = "orb_rotation_bubbles"}, orbColor = {r = Hr, g = Hg, b = Hb, a= Ha}, galaxy = {r = Hr, g = Hg, b = Hb, a= Ha}, font1 = {r=1,g=1,b=1,a=1,show = true}, font2 = {r=1,g=1,b=1,a=1,show = true}, formatting = {truncated = true, commaSeparated = false}},

	--mana orb vars
	manaOrb = {show = true, scale = 1, textures = {fill = "MDO_orb_filling2.tga", rotation = "orb_rotation_bubbles"}, orbColor = {r = Mr, g = Mg, b = Mb, a = Ma},galaxy = {r = Mr, g = Mg, b = Mb, a = Ma}, font1 = {r=1,g=1,b=1,a=1,show = true}, font2 = {r=1,g=1,b=1,a=1,show = true}, formatting = {truncated = true, commaSeparated = false}},
	
	--pet orb vars
	petOrb = {scale = 1, enabled = true, showValue = false, showPercentage = true, healthOrb = {r=Hr,g=Hg,b=Hb,a=Ha}, manaOrb={r=Mr,g=Mg,b=Mb,a=Ma}},
	
	--orb fonts
	font = fontChoices[1],
	
	values = {formatted=true},
	
	artwork = {show = true},
	
	powerFrame = {show = true, rotation = 270, maxStackSound = 12},

	combat = {enabled = true, orbColor = {r = 0.8, g = 0, b = 0, a = 1}, galaxy = {r = 0.8, g = 0, b = 0, a = 1}, font1 = {r=1,g=1,b=1,a=1}, font2 = {r=1,g=1,b=1,a=1}},

	druidColors = {
		cat = {orbColor = {r = 1.00, g = 0.96, b = 0.41, a = 1}, galaxy = {r = 1.00, g = 0.96, b = 0.41, a = 1}, font1 = {r=1,g=1,b=1,a=1}, font2 = {r=1,g=1,b=1,a=1}},
		bear = {orbColor = {r = 0.8, g = 0, b = 0, a= 1}, galaxy = {r = 0.8, g = 0, b = 0, a= 1}, font1 = {r=1,g=1,b=1,a=1}, font2 = {r=1,g=1,b=1,a=1}},
		moonkin = {orbColor = {r = 0.0, g = 0.44, b = 0.87, a = 1}, galaxy = {r = 0.0, g = 0.44, b = 0.87, a = 1}, font1 = {r=1,g=1,b=1,a=1}, font2 = {r=1,g=1,b=1,a=1}}, 
		tree = {orbColor = {r = 0.0, g = 0.44, b = 0.87, a = 1}, galaxy = {r = 0.0, g = 0.44, b = 0.87, a = 1}, font1 = {r=1,g=1,b=1,a=1}, font2 = {r=1,g=1,b=1,a=1}}
	},

	defaultPlayerFrame = {show = false}
}

-- Sound options for max stack notification
RC32_MaxStackSounds = {
	{name = "None", id = 0},
	{name = "Power Up", id = 12889},
	{name = "Level Up", id = 888},
	{name = "Ready Check", id = 8960},
	{name = "Raid Warning", id = 8959},
	{name = "PvP Flag", id = 8174},
	{name = "Quest Complete", id = 878},
	{name = "Loot Coin", id = 120},
	{name = "Horn", id = 8457},
	{name = "War Horn", id = 11466},
	{name = "Ding", id = 6674},
	{name = "Bell", id = 5274},
	{name = "Gong", id = 6595},
	{name = "Alarm", id = 8046},
	{name = "Chime", id = 3332},
	{name = "Fanfare", id = 8455},
	{name = "Auction Open", id = 5274},
	{name = "Map Ping", id = 8458},
	{name = "Tell Message", id = 3081},
	{name = "Friend Online", id = 4620},
	{name = "Achievement", id = 12891},
	{name = "Boss Emote", id = 11965},
	{name = "PvP Victory", id = 8454},
	{name = "Humm", id = 6678},
}

local defaultTextures = {
	healthOrb = {fill = "MDO_orb_filling2.tga", rotation = "orb_rotation_bubbles"},
	manaOrb = {fill = "MDO_orb_filling2.tga", rotation = "orb_rotation_bubbles"}
}

RC32FillTextureChoices = {
	[0] = images.. "MDO_orb_filling1.tga",
	[1] = images.. "MDO_orb_filling2.tga",
	[2] = images.. "MDO_orb_filling3.tga",
	[3] = images.. "MDO_orb_filling4.tga",
	[4] = images.. "MDO_orb_filling5.tga",
	[5] = images.. "MDO_orb_filling6.tga",
	[6] = images.. "MDO_orb_filling7.tga",
}

RC32RotationTextureChoices = {
	[0] = images.. "orb_rotation_galaxy",
	[1] = images.. "orb_rotation_bubbles",
	[2] = images.. "orb_rotation_iris"
}

-- Track selected texture indices from dropdowns
RC32SelectedFillIndex = nil
RC32SelectedRotationIndex = nil

-- Texture file names (without path) for saving
RC32FillTextureNames = {
	[0] = "MDO_orb_filling1.tga",
	[1] = "MDO_orb_filling2.tga",
	[2] = "MDO_orb_filling3.tga",
	[3] = "MDO_orb_filling4.tga",
	[4] = "MDO_orb_filling5.tga",
	[5] = "MDO_orb_filling6.tga",
	[6] = "MDO_orb_filling7.tga",
}

RC32RotationTextureNames = {
	[0] = "orb_rotation_galaxy",
	[1] = "orb_rotation_bubbles",
	[2] = "orb_rotation_iris"
}

----------------------------------------------------------Main Data Table for each character -----------------------------------------------------------------
RC32CharacterData = defaultsTable
RC32Textures = defaultTextures
---------------------------------------------------------------------------------------------------------------------------------------------------------------

---------------------------------------------------------------------------------------------------------------------------------------------------------------
-- Welcome/Info Popup
---------------------------------------------------------------------------------------------------------------------------------------------------------------
local function CreateWelcomePopup()
	-- Create the main popup frame
	local popup = CreateFrame("Frame", "RC32WelcomePopup", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
	popup:SetSize(500, 520)
	popup:SetPoint("CENTER", UIParent, "CENTER", 0, 50)
	popup:SetFrameStrata("DIALOG")
	popup:SetMovable(true)
	popup:EnableMouse(true)
	popup:RegisterForDrag("LeftButton")
	popup:SetScript("OnDragStart", popup.StartMoving)
	popup:SetScript("OnDragStop", popup.StopMovingOrSizing)
	popup:SetClampedToScreen(true)
	
	-- Backdrop
	popup:SetBackdrop({
		bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
		edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Gold-Border",
		tile = true, tileSize = 32, edgeSize = 32,
		insets = { left = 11, right = 12, top = 12, bottom = 11 }
	})
	
	-- Title
	local title = popup:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	title:SetPoint("TOP", popup, "TOP", 0, -20)
	title:SetText("|cFFFF6600RC Diablo Orbs|r")
	title:SetFont("Interface\\AddOns\\RCDiabloOrbs\\fonts\\Of Wildflowers and Wings.ttf", 28)
	
	-- Subtitle
	local subtitle = popup:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	subtitle:SetPoint("TOP", title, "BOTTOM", 0, -5)
	subtitle:SetText("|cFFFFCC00Diablo-Style Health & Mana Orbs for WoW|r")
	
	-- Scrollframe for content
	local scrollFrame = CreateFrame("ScrollFrame", "RC32WelcomeScrollFrame", popup, "UIPanelScrollFrameTemplate")
	scrollFrame:SetPoint("TOPLEFT", popup, "TOPLEFT", 20, -70)
	scrollFrame:SetPoint("BOTTOMRIGHT", popup, "BOTTOMRIGHT", -40, 70)
	
	-- Content frame
	local content = CreateFrame("Frame", nil, scrollFrame)
	content:SetSize(440, 1500)
	scrollFrame:SetScrollChild(content)
	
	-- Info text
	local infoText = content:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	infoText:SetPoint("TOPLEFT", content, "TOPLEFT", 5, 0)
	-- a fixed height: the WoW Forever client can freeze measuring wrapped text
	infoText:SetSize(430, 1490)
	infoText:SetJustifyH("LEFT")
	infoText:SetJustifyV("TOP")
	infoText:SetSpacing(3)
	infoText:SetText(
		"|cFFFFFFFFWelcome to RC Diablo Orbs v" .. RC32_ADDON_VERSION .. "!|r\n\n" ..
		"|cFFFF4444=== WHAT'S NEW (v2.1.8.6) ===|r\n\n" ..
		"|cFF00FF00Works on every WoW client|r\n" ..
		"  • Now also Wrath Titan Reforged\n" ..
		"  • Warlock resources detected in every game language\n" ..
		"  • Retail (Midnight), MoP, Cata, Wrath, TBC, Classic Era\n" ..
		"    and WoW Forever\n" ..
		"  • Retail & Forever: orbs keep working in combat, where\n" ..
		"    the game hides exact health and power from addons\n" ..
		"  • Retail: fixed errors at login, Demon Hunter & Evoker\n" ..
		"    colors added, Warlocks use Soul Shards in every spec\n" ..
		"  • Class detection works in every game language\n\n" ..
		"|cFFFF4444=== EARLIER (v1.18) ===|r\n\n" ..
		"|cFF00FF00Battle Rez Panel (NEW!)|r\n" ..
		"  • VuhDo-style raid frame for one-click battle rezzing\n" ..
		"  • 5x5 grid layout (25 players) - configurable via sliders\n" ..
		"  • Class-colored bars with left stripe indicators\n" ..
		"  • Auto-appears when party/raid members die\n" ..
		"  • Tracks your rez spell cooldown and raid charges\n" ..
		"  • Supports: Druid, Death Knight, Warlock\n" ..
		"  • Shift+drag to reposition, clamped to screen\n" ..
		"  • Settings shared account-wide\n" ..
		"  • Type |cFFFFCC00/rcrez|r for commands\n\n" ..
		"|cFF00FF00Settings Profiles|r\n" ..
		"  • Share addon settings across all characters\n" ..
		"  • Save/Load via the Profiles button in menu\n\n" ..
		"|cFF00FF00Enhanced Druid Tooltip|r\n" ..
		"  • Full player info: Title, Guild, Realm, Level/Race/Class\n" ..
		"  • Spec detection via talent tree inspection\n" ..
		"  • Role, Faction, PvP status, Item Level, Zone\n" ..
		"  • Health bar with K/M formatting and percentage\n\n" ..
		"|cFF00FF00Pet Warning Improvements|r\n" ..
		"  • Auto-enabled for Hunters & Warlocks only\n" ..
		"  • DK spec-swap popup asks to enable per spec\n" ..
		"  • X button dismisses and syncs with menu checkbox\n" ..
		"|cFF00FF00Battle Rez Panel Fix|r\n" ..
		"  • Fixed ADDON_ACTION_BLOCKED errors in combat\n" ..
		"  • Panel position now re-applies after combat ends\n\n" ..
		"|cFF00FF00PlayerFrame Fix|r\n" ..
		"  • Fixed blocked PlayerFrame calls when combat\n" ..
		"    started mid-update; now retries after combat\n\n" ..
		"|cFF00FF00Battle Rez Panel|r\n" ..
		"  • Rez count now capped by raid size:\n" ..
		"    10-player = 1, 25-player = 3 (MoP/Cata rules)\n" ..
		"  • Reads live availability from your own rez spell\n" ..
		"  • Out-of-range dead players dim (class colour kept)\n" ..
		"  • Removed skull/coffin box glyphs\n\n" ..
		"|cFF00FF00Power Tracker Fix|r\n" ..
		"  • Fixed Shadow Priest orbs not tracking (power\n" ..
		"    index now resolved from the game, not hardcoded)\n" ..
		"  • Fixed Affliction Soul Shards showing only 1/4\n" ..
		"  • Warlock resource now detected by spec\n" ..
		"    (Soul Shards / Burning Embers / Demonic Fury)\n\n" ..
		"|cFF00FF00Pet Warning|r\n" ..
		"  • Banner shows whenever you're missing a pet\n" ..
		"  • Yes/No dialog now works for all pet classes\n" ..
		"    (Hunter, Warlock, Death Knight)\n" ..
		"  • Dialog only appears at login and spec change\n\n" ..
		"|cFF00FF00Pet Orb Right-Click Menu|r\n" ..
		"  • Right-click the pet orb for a Dismiss Pet menu\n" ..
		"  • Custom menu that works even with ElvUI loaded\n\n" ..
		"|cFF00FF00Bug Fixes|r\n" ..
		"  • Fixed all taint/protected function errors\n" ..
		"  • Fixed orb translucency when changing colors\n" ..
		"  • Safe deferred SetScale to prevent loading errors\n" ..
		"  • Removed TacoTip inspect interference\n\n" ..
		"|cFFFF6600=== FEATURES ===|r\n\n" ..
		"|cFFFFCC00Health & Mana Orbs|r\n" ..
		"  • Large, animated orbs displaying your health and mana\n" ..
		"  • Class-colored by default with full color customization\n" ..
		"  • Multiple fill textures and swirl animations\n" ..
		"  • Adjustable scale for each orb\n" ..
		"  • Show/hide percentage and current values\n\n" ..
		"|cFFFFCC00Pet Orb|r\n" ..
		"  • Combined health/mana orb for your pet\n" ..
		"  • Shows pet health on the left, pet power on the right\n" ..
		"  • Automatically appears when you have an active pet\n" ..
		"  • Can be disabled if not needed\n\n" ..
		"|cFFFFCC00DoT Tracker|r\n" ..
		"  • Tracks your personal debuffs on your current target\n" ..
		"  • Supported classes:\n" ..
		"    |cFFC41F3BDeath Knight|r - Frost Fever, Blood Plague\n" ..
		"    |cFF9482C9Warlock|r - Corruption, Immolate, Agony,\n" ..
		"      Unstable Affliction, Doom\n" ..
		"    |cFFFF7D0AHunter|r - Serpent Sting, Black Arrow\n" ..
		"    |cFFFF7D0ADruid|r - Moonfire, Sunfire, Rake, Rip, Lacerate, Thrash\n" ..
		"    |cFFFFFFFFPriest|r - Shadow Word: Pain, Vampiric Touch,\n" ..
		"      Devouring Plague\n" ..
		"    |cFF69CCF0Mage|r - Living Bomb, Nether Tempest, Frost Bomb\n" ..
		"    |cFFC79C6EWarrior|r - Rend, Deep Wounds\n" ..
		"    |cFFFFF569Rogue|r - Rupture, Garrote\n" ..
		"    |cFFF58CBAPaladin|r - Censure\n" ..
		"    |cFF0070DEShaman|r - Flame Shock\n" ..
		"    |cFF00FF96Monk|r - Rising Sun Kick\n" ..
		"  • Shift+drag to move  |  /rcdots scale 50-200\n\n" ..
		"|cFFFFCC00Battle Rez Panel|r\n" ..
		"  • One-click battle rezzing for Druids, DKs, Warlocks\n" ..
		"  • Configurable grid: columns, rows, button size\n" ..
		"  • Cooldown timer and raid charge counter\n" ..
		"  • Account-wide settings with options panel\n" ..
		"  • /rcrez test - preview mode  |  /rcrez - help\n\n" ..
		"|cFFFFCC00Combat Color Change|r\n" ..
		"  • Health orb changes color when you enter combat\n" ..
		"  • Visual indicator to know you're in danger!\n" ..
		"  • Can be toggled on/off\n\n" ..
		"|cFFFFCC00Power Tracker|r\n" ..
		"  • Segmented display for combo points, chi, holy power, etc.\n" ..
		"  • Ember-style animated segments\n" ..
		"  • Rotatable and scalable\n" ..
		"  • Optional sound alert when at max stacks\n\n" ..
		"|cFFFFCC00Decorative Artwork|r\n" ..
		"  • Angel and Demon artwork flanking your orbs\n" ..
		"  • Can be shown or hidden\n\n" ..
		"|cFFFF6600=== HOW TO USE ===|r\n\n" ..
		"  • |cFFFFFFFFOpen Menu:|r Click the minimap button or type |cFF00FF00/rc32|r\n" ..
		"  • |cFFFFFFFFMove Orbs:|r Simply drag them with your mouse\n" ..
		"  • |cFFFFFFFFMove DoTs:|r Shift+drag the DoT tracker icons\n" ..
		"  • |cFFFFFFFFMove BRez:|r Shift+drag the Battle Rez panel\n" ..
		"  • |cFFFFFFFFDoT Commands:|r Type |cFF00FF00/rcdots|r for options\n" ..
		"  • |cFFFFFFFFBRez Commands:|r Type |cFF00FF00/rcrez|r for options\n" ..
		"  • |cFFFFFFFFCustomize:|r Click Health/Mana Orb buttons in menu\n" ..
		"  • |cFFFFFFFFProfiles:|r Click Profiles button to share settings\n" ..
		"  • |cFFFFFFFFSave:|r All settings save automatically!\n\n" ..
		"|cFF888888Tip: All frames are movable - just click and drag!|r"
	)
	
	-- "Don't show again" checkbox
	local dontShowCheck = CreateFrame("CheckButton", "RC32DontShowWelcomeCheckButton", popup, "UICheckButtonTemplate")
	dontShowCheck:SetPoint("BOTTOMLEFT", popup, "BOTTOMLEFT", 15, 15)
	dontShowCheck.text = dontShowCheck:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	dontShowCheck.text:SetPoint("LEFT", dontShowCheck, "RIGHT", 2, 0)
	dontShowCheck.text:SetText("Don't show this on login")
	dontShowCheck:SetScript("OnClick", function(self)
		if not RC32AccountData then RC32AccountData = {} end
		RC32AccountData.hideWelcomePopup = self:GetChecked()
	end)
	
	-- Close button
	local closeBtn = CreateFrame("Button", nil, popup, "UIPanelButtonTemplate")
	closeBtn:SetSize(100, 25)
	closeBtn:SetPoint("BOTTOM", popup, "BOTTOM", 0, 15)
	closeBtn:SetText("Got it!")
	closeBtn:SetScript("OnClick", function()
		popup:Hide()
	end)
	
	-- Open Menu button
	local openMenuBtn = CreateFrame("Button", nil, popup, "UIPanelButtonTemplate")
	openMenuBtn:SetSize(100, 25)
	openMenuBtn:SetPoint("RIGHT", closeBtn, "LEFT", -10, 0)
	openMenuBtn:SetText("Open Menu")
	openMenuBtn:SetScript("OnClick", function()
		popup:Hide()
		if RC32GUI then
			RC32GUI:Show()
		end
	end)
	
	popup:Hide()
	return popup
end

-- Create the popup (will be available globally)
local RC32WelcomePopup = CreateWelcomePopup()

-- Function to show the welcome popup
function RC32_ShowWelcomePopup()
	if RC32WelcomePopup then
		-- Update checkbox state
		if RC32DontShowWelcomeCheckButton and RC32AccountData then
			RC32DontShowWelcomeCheckButton:SetChecked(RC32AccountData.hideWelcomePopup or false)
		end
		RC32WelcomePopup:Show()
	end
end

-- Function to show popup on login (respects "don't show again" but always shows on new version)
function RC32_ShowWelcomePopupOnLogin()
	if not RC32AccountData then RC32AccountData = {} end
	-- Always show if version changed
	if RC32AccountData.lastSeenVersion ~= RC32_ADDON_VERSION then
		RC32AccountData.lastSeenVersion = RC32_ADDON_VERSION
		RC32AccountData.hideWelcomePopup = false -- Reset the checkbox on new version
		RC32_ShowWelcomePopup()
		return
	end
	if RC32AccountData.hideWelcomePopup then
		return
	end
	RC32_ShowWelcomePopup()
end
---------------------------------------------------------------------------------------------------------------------------------------------------------------

-- Store original PlayerFrame position for restoration
local playerFrameOriginalPoint = nil

-- PlayerFrame is a protected Blizzard frame: EnableMouse/ClearAllPoints/SetPoint
-- on it are blocked in combat. Re-run the whole call once combat drops.
local function retryPlayerFrameAfterCombat(show)
	local f = CreateFrame("Frame")
	f:RegisterEvent("PLAYER_REGEN_ENABLED")
	f:SetScript("OnEvent", function(self)
		self:UnregisterAllEvents()
		handlePlayerFrame(show)
	end)
end

-- Modern UI (Retail, WoW Forever): the player frame belongs to Edit Mode.
-- Moving it or taking its scripts away taints the Blizzard UI, and the game
-- then blocks something and says the addon is interfering. There it's only
-- faded out and made click-through; nothing else is touched.
local function handlePlayerFrameModern(show)
	if not PlayerFrame then return end
	C_Timer.After(0, function()
		if InCombatLockdown() then
			retryPlayerFrameAfterCombat(show)
			return
		end
		PlayerFrame:SetAlpha(show and 1 or 0)
		PlayerFrame:EnableMouse(show and true or false)
	end)
end

function handlePlayerFrame(show)
	if InCombatLockdown() then
		retryPlayerFrameAfterCombat(show)
		return
	end
	if RC32_MODERN_UI then
		handlePlayerFrameModern(show)
		return
	end
	if show then
		-- Restore PlayerFrame visibility (deferred to avoid taint from addon loading)
		C_Timer.After(0, function()
			-- Combat can start during the 1-frame defer, so re-check here.
			if InCombatLockdown() then
				retryPlayerFrameAfterCombat(show)
				return
			end
			PlayerFrame:SetScript("OnEvent", PlayerFrame_OnEvent)
			PlayerFrame:SetAlpha(1)
			PlayerFrame:EnableMouse(true)
			if playerFrameOriginalPoint then
				PlayerFrame:ClearAllPoints()
				PlayerFrame:SetPoint(unpack(playerFrameOriginalPoint))
			end
		end)
	else
		-- Hide PlayerFrame without using protected Hide() function
		-- Save original position first
		if not playerFrameOriginalPoint then
			local point, relativeTo, relativePoint, xOfs, yOfs = PlayerFrame:GetPoint(1)
			if point then
				playerFrameOriginalPoint = {point, relativeTo, relativePoint, xOfs, yOfs}
			end
		end
		C_Timer.After(0, function()
			-- Combat can start during the 1-frame defer, so re-check here.
			if InCombatLockdown() then
				retryPlayerFrameAfterCombat(show)
				return
			end
			PlayerFrame:SetScript("OnEvent", nil)
			PlayerFrame:SetAlpha(0)
			PlayerFrame:EnableMouse(false)
			PlayerFrame:ClearAllPoints()
			PlayerFrame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -9999, 9999)
		end)
	end
end

--hide the player frame by default... we have a pet orb now, so people shouldn't be asking for it anymore.... maybe
--handlePlayerFrame(RC32CharacterData.defaultPlayerFrame.show)


-- Rich tooltip builder - works for any unit ID and version of WoW
-- Adds comprehensive player info: name, title, guild, realm, level/race/class,
-- spec (using talent point distribution for MoP and earlier), role, item level, HP bar
function RC32_BuildRichTooltip(unit)
	if not unit or not UnitExists(unit) then return end
	local isPlayer = UnitIsPlayer(unit)

	-- Format a number with K/M suffixes
	local function shortNum(v)
		if v >= 1000000 then return string.format("%.1fM", v/1000000)
		elseif v >= 1000 then return string.format("%.1fK", v/1000)
		else return tostring(v) end
	end

	-- Name (with title if available)
	local name = UnitName(unit) or "Unknown"
	local title = UnitPVPName and UnitPVPName(unit) or name
	GameTooltip:AddLine(title or name, 1, 1, 1)

	if isPlayer then
		-- Guild + Realm
		local guild, guildRank = GetGuildInfo(unit)
		local _, realm = UnitName(unit)
		if not realm or realm == "" then
			realm = GetRealmName and GetRealmName() or ""
		end
		if guild and realm and realm ~= "" then
			GameTooltip:AddLine("<"..guild.."> ["..realm.."]", 0.65, 0.65, 1)
		elseif guild then
			GameTooltip:AddLine("<"..guild..">", 0.65, 0.65, 1)
		elseif realm and realm ~= "" then
			GameTooltip:AddLine("["..realm.."]", 0.65, 0.65, 1)
		end

		-- Level, Race, Class
		local level = UnitLevel(unit) or 0
		local race = UnitRace and UnitRace(unit) or ""
		local className, classFile = UnitClass(unit)
		local classColor = RAID_CLASS_COLORS and classFile and RAID_CLASS_COLORS[classFile]
		local cr, cg, cb = 1, 1, 1
		if classColor then cr, cg, cb = classColor.r, classColor.g, classColor.b end
		local levelStr = level > 0 and tostring(level) or "??"
		GameTooltip:AddLine(levelStr.." "..race.." "..(className or ""), cr, cg, cb)

		-- Spec detection: try modern API first, fall back to talent points for older versions
		local specName = nil
		if UnitIsUnit(unit, "player") then
			-- Self: use GetSpecialization if available (MoP+)
			if GetSpecialization and GetSpecializationInfo then
				local specIndex = GetSpecialization()
				if specIndex then
					local _, sName = GetSpecializationInfo(specIndex)
					specName = sName
				end
			end
			-- Fall back: inspect talent tabs and find the one with most points
			if not specName and GetNumTalentTabs and GetTalentTabInfo then
				local best, bestPts = nil, 0
				for i = 1, (GetNumTalentTabs() or 3) do
					local n, _, pts = GetTalentTabInfo(i)
					if n and pts and pts > bestPts then
						best, bestPts = n, pts
					end
				end
				if best and bestPts > 0 then
					specName = best .. " (" .. bestPts .. ")"
				end
			end
		else
			-- Other players: GetInspectSpecialization needs an inspect request (won't block here)
			if GetInspectSpecialization then
				local specID = GetInspectSpecialization(unit)
				if specID and specID > 0 and GetSpecializationInfoByID then
					local _, sName = GetSpecializationInfoByID(specID)
					specName = sName
				end
			end
		end

		-- Role
		local role = UnitGroupRolesAssigned and UnitGroupRolesAssigned(unit) or "NONE"
		local roleText = nil
		if role == "TANK" then roleText = "Tank"
		elseif role == "HEALER" then roleText = "Healer"
		elseif role == "DAMAGER" then roleText = "Damage"
		end

		if specName then
			GameTooltip:AddDoubleLine("Spec:", specName, 0.8, 0.8, 0.8, 1, 1, 1)
		end
		if roleText then
			GameTooltip:AddDoubleLine("Role:", roleText, 0.8, 0.8, 0.8, 1, 1, 1)
		end

		-- PvP / Faction
		local faction = UnitFactionGroup and UnitFactionGroup(unit)
		if faction then
			local fr, fg, fb = 1, 1, 1
			if faction == "Alliance" then fr, fg, fb = 0.4, 0.5, 1
			elseif faction == "Horde" then fr, fg, fb = 1, 0.3, 0.3 end
			GameTooltip:AddDoubleLine("Faction:", faction, 0.8, 0.8, 0.8, fr, fg, fb)
		end
		if UnitIsPVP and UnitIsPVP(unit) then
			GameTooltip:AddDoubleLine("PvP:", "|cFFFFCC00Enabled|r", 0.8, 0.8, 0.8, 1, 1, 1)
		end

		-- Item Level (self only - GetAverageItemLevel is player-only)
		if UnitIsUnit(unit, "player") and GetAverageItemLevel then
			local overall, equipped = GetAverageItemLevel()
			if equipped and equipped > 0 then
				GameTooltip:AddDoubleLine("Item Level:", string.format("%.2f", equipped), 0.8, 0.8, 0.8, 1, 1, 1)
			end
		end

		-- Zone
		local zone = GetRealZoneText and GetRealZoneText() or nil
		if zone and UnitIsUnit(unit, "player") then
			GameTooltip:AddDoubleLine("Zone:", zone, 0.8, 0.8, 0.8, 0.9, 0.9, 0.7)
		end

		-- Status
		if UnitIsDead and RC32_True(UnitIsDead(unit)) then
			GameTooltip:AddLine("|cFFFF4444Dead|r", 1, 1, 1)
		elseif UnitIsGhost and RC32_True(UnitIsGhost(unit)) then
			GameTooltip:AddLine("|cFFAAAAAAGhost|r", 1, 1, 1)
		elseif UnitIsAFK and RC32_True(UnitIsAFK(unit)) then
			GameTooltip:AddLine("|cFFFFCC00<AFK>|r", 1, 1, 1)
		elseif UnitIsDND and RC32_True(UnitIsDND(unit)) then
			GameTooltip:AddLine("|cFFFFCC00<DND>|r", 1, 1, 1)
		end

	else
		-- NPC
		local classification = UnitClassification and UnitClassification(unit)
		local level = UnitLevel(unit) or 0
		local levelStr = level > 0 and tostring(level) or "??"
		local classText = ""
		if classification == "elite" then classText = " Elite"
		elseif classification == "rare" then classText = " |cFFFFCC00Rare|r"
		elseif classification == "rareelite" then classText = " |cFFFFCC00Rare Elite|r"
		elseif classification == "worldboss" then classText = " |cFFFF4444Boss|r"
		end
		GameTooltip:AddLine(levelStr..classText, 1, 1, 1)
		local creatureType = UnitCreatureType and UnitCreatureType(unit)
		if creatureType then
			GameTooltip:AddDoubleLine("Type:", creatureType, 0.8, 0.8, 0.8, 1, 1, 1)
		end
	end

	-- Health bar with numbers
	local hp, hpMax = UnitHealth(unit), UnitHealthMax(unit)
	if RC32_Secret(hp) or RC32_Secret(hpMax) then
		-- Hidden in combat (Retail / WoW Forever). The tooltip's health bar is
		-- Blizzard's: handing it a hidden value from addon code makes Blizzard's
		-- own bar script error ("attempt to compare a secret number"). So the
		-- bar is left alone here and only our text on it is cleared.
		local statusBar = _G["GameTooltipStatusBar"]
		if statusBar and statusBar.rc32text then statusBar.rc32text:Hide() end
	elseif hpMax and hpMax > 0 then
		GameTooltip:AddLine(" ")
		local statusBar = _G["GameTooltipStatusBar"]
		if statusBar then
			statusBar:SetMinMaxValues(0, hpMax)
			statusBar:SetValue(hp)
			statusBar:Show()
			local hpText = shortNum(hp).." / "..shortNum(hpMax).." ("..math.floor((hp/hpMax)*100).."%)"
			if not statusBar.rc32text then
				statusBar.rc32text = statusBar:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
				statusBar.rc32text:SetPoint("CENTER")
			end
			statusBar.rc32text:SetText(hpText)
			statusBar.rc32text:Show()
		end
	end
end


--function to make any frame object movable
local function makeFrameMovable(frame,button)
	local btnString = "LeftButton"
	if button then
		btnString = button
	end

	frame:SetClampedToScreen(true)
	frame:SetMovable(true)
	frame:EnableMouse(true)
	frame:RegisterForDrag(btnString)
	frame:SetScript("OnDragStart", function(self) 
		if IsShiftKeyDown() then
			self:StartMoving()
		end
	 end)
	frame:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
end

local function valueFormat(val,petOverride)
	local newVal = val
	if RC32CharacterData.values.formatted == true then
		if val > 1000000 then
			newVal = (floor((val/1000000)*10)/10) .."m"
		elseif val > 99999 then
			newVal = (floor((val/1000)*10)/10) .."k"
		end
	end
	if petOverride then
		if val > 10000 then
			newVal = (floor((val/1000)*10)/10).."k"
		end
	end
	return newVal
end

-- Readable numbers for the orb math. On Retail and WoW Forever the game hides
-- exact health and power in combat (secret values) but still gives a readable
-- percentage, so then the orbs fill from that, on a 0-100 scale. The third
-- value is the real current value (maybe secret) for the number on the orb.
local function RC32_Percent(fn, ...)
	if not fn then return nil end
	local ok, pct = pcall(fn, ...)
	if ok and type(pct) == "number" and not RC32_Secret(pct) then return pct end
	return nil
end
function RC32_ReadHealth(unit)
	local cur, mx = UnitHealth(unit), UnitHealthMax(unit)
	if RC32_Secret(cur) or RC32_Secret(mx) then
		local curve = CurveConstants and CurveConstants.ScaleTo100
		local pct = RC32_Percent(UnitHealthPercent, unit, false, curve)
		if pct and not curve then pct = pct * 100 end
		return pct or 100, 100, cur
	end
	cur, mx = tonumber(cur), tonumber(mx)
	return cur, mx, cur
end
function RC32_ReadPower(unit, powerType)
	local cur, mx
	if powerType then
		cur, mx = UnitPower(unit, powerType), UnitPowerMax(unit, powerType)
	else
		cur, mx = UnitPower(unit), UnitPowerMax(unit)
	end
	if RC32_Secret(cur) or RC32_Secret(mx) then
		local curve = CurveConstants and CurveConstants.ScaleTo100
		local pct = RC32_Percent(UnitPowerPercent, unit, powerType or (UnitPowerType and UnitPowerType(unit)), false, curve)
		if pct and not curve then pct = pct * 100 end
		return pct or 0, 100, cur
	end
	cur, mx = tonumber(cur), tonumber(mx)
	return cur, mx, cur
end
-- the number shown on an orb; a secret value is shown as the game formats it
local function RC32_ValueText(real, value, petOverride)
	if RC32_Secret(real) then
		if AbbreviateNumbers then
			local ok, text = pcall(AbbreviateNumbers, real)
			if ok and text then return text end
		end
		return real -- FontString:SetText accepts a secret value
	end
	return valueFormat(value or 0, petOverride)
end
local function RC32_IsDead(unit)
	local dead = UnitIsDead(unit)
	return not RC32_Secret(dead) and dead and true or false
end
local function RC32_Readable(v, fallback)
	if RC32_Secret(v) or not tonumber(v) then return fallback end
	return v
end

-- Hidden health / power (Retail and WoW Forever in combat): addon code can't do
-- math on the values, and the percentage call can be refused too, so the fill
-- is drawn by a StatusBar instead, which takes hidden values as they are. It
-- uses the orb's own fill texture and color and crops it from the bottom up,
-- the same way the normal fill does.
-- Which resource the mana orb shows for the player. nil = whatever the game
-- reports as the main one. A druid's follows the form: Cat Form is energy,
-- Bear Form rage. It's read from the form itself (its spell), because the
-- game's "main resource" answer can lag behind (logging in already in Cat
-- Form showed mana), and the form's slot number depends on which forms the
-- druid has learned.
local RC32_BEAR_FORM_SPELLS = { [5487] = true, [9634] = true }
RC32_FormState = {}
function RC32_PlayerPowerType()
	if RC32className ~= "Druid" then return nil end
	local st = RC32_FormState
	st.form, st.spell, st.gameType = nil, nil, nil
	local okF, form = pcall(GetShapeshiftForm)
	if okF and type(form) == "number" and not RC32_Secret(form) then
		st.form = form
		if form > 0 and GetShapeshiftFormInfo then
			local ok, _, _, _, spellID = pcall(GetShapeshiftFormInfo, form)
			if ok and type(spellID) == "number" and not RC32_Secret(spellID) then
				st.spell = spellID
				local want = (spellID == 768 and 3) or (RC32_BEAR_FORM_SPELLS[spellID] and 1) or nil
				if want then
					-- only if this client really has that resource
					local okM, mx = pcall(UnitPowerMax, "player", want)
					if okM and (RC32_Secret(mx) or (type(mx) == "number" and mx > 0)) then
						return want
					end
				end
			end
		end
	end
	local ok, pt = pcall(UnitPowerType, "player")
	if ok and type(pt) == "number" and not RC32_Secret(pt) then
		st.gameType = pt
		return pt
	end
	return nil
end

local function RC32_RawValues(unit, power, powerType)
	local cur, mx
	if power then
		if powerType then
			cur, mx = UnitPower(unit, powerType), UnitPowerMax(unit, powerType)
		else
			cur, mx = UnitPower(unit), UnitPowerMax(unit)
		end
	else
		cur, mx = UnitHealth(unit), UnitHealthMax(unit)
	end
	return cur, mx, RC32_Secret(cur) or RC32_Secret(mx)
end

-- UnitPowerPercent(unit, powerType, usePredicted, curve): the curve is the
-- 4th argument; given 3rd it was ignored and the mana orb read 0 (0.25 -> 0).
-- the orb percentage: a readable number, a hidden one, or nil if refused
local function RC32_PercentAny(unit, power, powerType)
	local curve = CurveConstants and CurveConstants.ScaleTo100
	local ok, pct
	if power then
		if not UnitPowerPercent then return nil end
		ok, pct = pcall(UnitPowerPercent, unit, powerType or (UnitPowerType and UnitPowerType(unit)), false, curve)
	else
		if not UnitHealthPercent then return nil end
		ok, pct = pcall(UnitHealthPercent, unit, false, curve)
	end
	if not ok or pct == nil then return nil end
	if not RC32_Secret(pct) then
		if type(pct) ~= "number" then return nil end
		if not curve then pct = pct * 100 end
	end
	return pct
end

local function RC32_PercentText(fs, pct)
	if pct == nil then fs:SetText("") return end
	if RC32_Secret(pct) then
		local ok, s = pcall(string.format, "%d", pct)
		if ok and s then fs:SetText(s) else fs:SetText("") end
		return
	end
	fs:SetText(math.floor(pct))
end

-- draws tex's fill with a StatusBar; size is the fill's full width and height
local function RC32_SecretFill(orb, key, tex, x, y, point, w, h, cur, mx)
	local bar = orb[key]
	if not bar then
		bar = CreateFrame("StatusBar", nil, orb)
		bar:EnableMouse(false)
		if bar.SetOrientation then bar:SetOrientation("VERTICAL") end
		bar:SetFrameLevel(orb:GetFrameLevel())
		orb[key] = bar
	end
	bar:ClearAllPoints()
	bar:SetPoint(point, orb, point, x, y)
	bar:SetSize(w, h)
	local file = tex:GetTexture()
	if bar.rc32file ~= file then
		bar:SetStatusBarTexture(file)
		bar.rc32file = file
		local st = bar:GetStatusBarTexture()
		if st and st.SetDrawLayer then st:SetDrawLayer("BACKGROUND") end
	end
	local st = bar:GetStatusBarTexture()
	if st then st:SetVertexColor(tex:GetVertexColor()) end
	bar:SetMinMaxValues(0, mx)
	-- The normal fill slides to a new level instead of jumping; have the game
	-- slide this one too (it can, without the addon seeing the numbers). The
	-- first frame after switching over jumps, so it doesn't slide from an old level.
	local slide = Enum and Enum.StatusBarInterpolation and Enum.StatusBarInterpolation.ExponentialEaseOut
	if slide == nil or RC32CharacterData.smoothing == false or not bar:IsShown() or not pcall(bar.SetValue, bar, cur, slide) then
		bar:SetValue(cur)
	end
	bar:Show()
	tex:Hide()
end

-- back to the normal fill
local function RC32_PlainFill(orb, key, tex)
	if orb[key] and orb[key]:IsShown() then orb[key]:Hide() end
	if not tex:IsShown() then tex:Show() end
end

-- The fill level as a fraction from 0 to mul, for the swirls' brightness. In
-- combat on Retail / WoW Forever it's a hidden value: addon code can't read
-- it, but a frame's SetAlpha can still be handed it. nil if the game refuses.
local RC32_alphaCurves = {}
local function RC32_AlphaCurve(mul)
	if mul == 1 then return nil, true end -- the plain call already gives 0..1
	local c = RC32_alphaCurves[mul]
	if c == nil then
		c = false
		if C_CurveUtil and C_CurveUtil.CreateCurve then
			local ok, curve = pcall(C_CurveUtil.CreateCurve)
			if ok and curve and pcall(curve.AddPoint, curve, 0, 0) and pcall(curve.AddPoint, curve, 1, mul) then
				c = curve
			end
		end
		RC32_alphaCurves[mul] = c
	end
	return c or nil, c ~= false
end
local function RC32_HiddenFraction(unit, power, mul)
	local curve, usable = RC32_AlphaCurve(mul)
	if not usable then return nil end
	local ok, frac
	if power then
		if not UnitPowerPercent then return nil end
		ok, frac = pcall(UnitPowerPercent, unit, UnitPowerType and UnitPowerType(unit), false, curve)
	else
		if not UnitHealthPercent then return nil end
		ok, frac = pcall(UnitHealthPercent, unit, false, curve)
	end
	if not ok or frac == nil then return nil end
	return frac
end

-- Swirl brightness follows the fill level, as in Mistra's orbs: a full orb
-- swirls brightly, an empty one is dark.
local RC32_hiddenAlphaRefused = false
local function RC32_GalaxyAlpha(orb, pct, mul, unit, power)
	local a = mul
	if pct ~= nil and not RC32_Secret(pct) then
		a = math.max(0, math.min(1, pct / 100)) * mul
	elseif unit and not RC32_hiddenAlphaRefused then
		local frac = RC32_HiddenFraction(unit, power, mul)
		if frac ~= nil then
			local ok = true
			for _, g in ipairs({ orb.galaxy1, orb.galaxy2, orb.galaxy3 }) do
				if g and not pcall(g.SetAlpha, g, frac) then ok = false break end
			end
			if ok then return end
			RC32_hiddenAlphaRefused = true -- this client won't take it: stop asking
		end
	end
	if orb.galaxy1 then orb.galaxy1:SetAlpha(a) end
	if orb.galaxy2 then orb.galaxy2:SetAlpha(a) end
	if orb.galaxy3 then orb.galaxy3:SetAlpha(a) end
end

-- Swirl style. "classic" (the default) is Mistra's: the swirls turn over the
-- whole orb and fade with the fill level. "clipped" only shows them over the
-- filled part. /rcm swirls switches between the two.
local function RC32_SwirlsClipped()
	return RC32CharacterData and RC32CharacterData.swirls == "clipped"
end

-- In the "clipped" style the swirls only show over the filled part of the orb,
-- so the empty top stays dark. They sit in a frame that clips them, from the
-- bottom of the orb up to the top of the fill ("classic": the whole orb).
local function RC32_ClipGalaxies(orb)
	if orb.galaxyClip or not orb.galaxy1 then return end
	local clip = CreateFrame("Frame", nil, orb)
	if not clip.SetClipsChildren then return end -- very old clients: unclipped
	clip:SetClipsChildren(true)
	clip:EnableMouse(false)
	clip:SetFrameLevel(math.max(1, (orb.galaxy1:GetFrameLevel() or 4) - 1))
	clip:SetPoint("BOTTOMLEFT", orb, "BOTTOMLEFT", 0, 3)
	clip:SetPoint("BOTTOMRIGHT", orb, "BOTTOMRIGHT", 0, 3)
	clip:SetHeight(orb:GetHeight())
	for _, g in ipairs({ orb.galaxy1, orb.galaxy2, orb.galaxy3 }) do
		if g then
			local level = g:GetFrameLevel()
			g:SetParent(clip)
			g:ClearAllPoints()
			g:SetPoint("CENTER", orb, "CENTER", 0, 0)
			g:SetFrameLevel(level)
		end
	end
	orb.galaxyClip = clip
end

-- clip the swirls to a fill of height h (a readable number)
local function RC32_ClipHeight(orb, h)
	local clip = orb.galaxyClip
	if not clip then return end
	if not RC32_SwirlsClipped() then h = orb:GetHeight() end
	if clip.rc32bar then
		clip:ClearAllPoints()
		clip:SetPoint("BOTTOMLEFT", orb, "BOTTOMLEFT", 0, 3)
		clip:SetPoint("BOTTOMRIGHT", orb, "BOTTOMRIGHT", 0, 3)
		clip.rc32bar = nil
	end
	clip:SetHeight(math.max(1, h))
end

-- clip the swirls to the top of a StatusBar fill (works with hidden values:
-- the game places it, the addon never reads the height)
local function RC32_ClipToBar(orb, bar)
	local clip = orb.galaxyClip
	if not RC32_SwirlsClipped() then
		RC32_ClipHeight(orb, orb:GetHeight())
		return
	end
	local st = bar and bar:GetStatusBarTexture()
	if not clip or not st then return end
	if clip.rc32bar ~= bar then
		clip:ClearAllPoints()
		clip:SetPoint("BOTTOMLEFT", orb, "BOTTOMLEFT", 0, 3)
		clip:SetPoint("BOTTOMRIGHT", orb, "BOTTOMRIGHT", 0, 3)
		clip:SetPoint("TOP", st, "TOP", 0, 0)
		clip.rc32bar = bar
	end
end

-- big orbs (health and mana): true when it drew the hidden values
local function RC32_DrawHidden(orb, unit, power)
	local powerType = power and unit == "player" and RC32_PlayerPowerType() or nil
	local cur, mx, hidden = RC32_RawValues(unit, power, powerType)
	if not hidden then
		RC32_PlainFill(orb, "rc32bar", orb.filling)
		return false
	end
	local w = orb.filling:GetWidth()
	RC32_SecretFill(orb, "rc32bar", orb.filling, 3, 3, "BOTTOMLEFT", w, w, cur, mx)
	RC32_ClipToBar(orb, orb.rc32bar)
	local pct = RC32_PercentAny(unit, power, powerType)
	RC32_PercentText(orb.font1, pct)
	orb.font2:SetText(RC32_ValueText(cur, cur))
	if RC32_IsDead(unit) then orb.font2:SetText("DEAD :'(") end
	RC32_GalaxyAlpha(orb, pct, 1, unit, power)
	return true
end

local previousHealthValue = RC32_Readable(UnitHealth("player"), 0)
local lastHealthScale
local function monitorHealth(orb)
	local unitHealthString = "player"
	if vehicleInUse == 1 then
		unitHealthString = "vehicle"
	end
	if RC32_DrawHidden(orb, unitHealthString, false) then
		lastHealthScale = nil
		return
	end
	local currentHealth, maxHealth, realHealth = RC32_ReadHealth(unitHealthString)
	if not maxHealth or maxHealth == 0 then maxHealth = 1 end
	if not currentHealth then currentHealth = 1 end
	-- switching between exact values and percentages (combat on Retail / Forever): jump, don't slide
	if lastHealthScale ~= maxHealth then
		previousHealthValue = currentHealth
		lastHealthScale = maxHealth
	end
	-- "Smooth Animate" off: the fill jumps straight to the new level
	if RC32CharacterData.smoothing == false then previousHealthValue = currentHealth end
	local healthPercentage = currentHealth/maxHealth
	local inverseHealthPercentage = math.abs(healthPercentage - 1)

	local step = 0
	local onePercentHealth = maxHealth / 100

	local newValue = previousHealthValue
	if previousHealthValue < currentHealth then
		step = 1
		if previousHealthValue + (onePercentHealth * step) > currentHealth then
			newValue = currentHealth
		else
			newValue = previousHealthValue + (onePercentHealth * step)
		end
	elseif previousHealthValue > currentHealth then
		step = -1
		if previousHealthValue + (onePercentHealth * step) < currentHealth then
			newValue = currentHealth
		else
			newValue = previousHealthValue + (onePercentHealth * step)
		end
	end
	previousHealthValue = newValue

	local targetTexHeight = (previousHealthValue/maxHealth * orb.filling:GetWidth())
	if targetTexHeight < 1 then targetTexHeight = 1 end
	local newDisplayPercentage = previousHealthValue/maxHealth
	if newDisplayPercentage > 1 then
		newDisplayPercentage = 1
		targetTexHeight = orb.filling:GetWidth()
	end
	local string1 = math.floor(newDisplayPercentage*100)
	if tonumber(string1) == nil then string1 = 0 end
	orb.font1:SetText(string1)

	local string = RC32_ValueText(realHealth, currentHealth)
	orb.font2:SetText(string)

	if RC32_IsDead(unitHealthString) then
		orb.font2:SetText("DEAD :'(")
	end

	orb.filling:SetHeight(targetTexHeight)
	RC32_ClipHeight(orb, targetTexHeight)
	orb.filling:SetTexCoord(0,1,math.abs(newDisplayPercentage - 1),1)
	orb.galaxy1:SetAlpha(newDisplayPercentage)
	orb.galaxy2:SetAlpha(newDisplayPercentage)
	orb.galaxy3:SetAlpha(newDisplayPercentage)
end

local previousPowerValue = RC32_Readable(UnitPower("player"), 0)
local lastPowerScale
local function monitorPower(orb)
	local unitPowerString = "player"
	if vehicleInUse == 1 then
		unitPowerString = "vehicle"
	end
	-- a druid changing form changes the resource: recolor the orb for it (also
	-- catches logging in already shifted, when no form event arrives)
	local powerType = unitPowerString == "player" and RC32_PlayerPowerType() or nil
	if powerType ~= orb.rc32powerType then
		orb.rc32powerType = powerType
		if RC32_OnPlayerPowerType then RC32_OnPlayerPowerType() end
	end
	if RC32_DrawHidden(orb, unitPowerString, true) then
		lastPowerScale = nil
		return
	end
	local currentPower, maxPower, realPower = RC32_ReadPower(unitPowerString, powerType)
	if not maxPower or maxPower == 0 then maxPower = 1 end
	if not currentPower then currentPower = 1 end
	if lastPowerScale ~= maxPower then
		previousPowerValue = currentPower
		lastPowerScale = maxPower
	end
	if RC32CharacterData.smoothing == false then previousPowerValue = currentPower end
	local powerPercentage = currentPower/maxPower
	local inversePowerPercentage = math.abs(powerPercentage - 1)

	local step = 0
	local fillPercentage = 100
	local onePercentPower = maxPower / fillPercentage

	local newValue = previousPowerValue
	if previousPowerValue < currentPower then
		step = 1
		if previousPowerValue + (onePercentPower * step) > currentPower then
			newValue = currentPower
		else
			newValue = previousPowerValue + (onePercentPower * step)
		end
	elseif previousPowerValue > currentPower then
		step = -1
		if previousPowerValue + (onePercentPower * step) < currentPower then
			newValue = currentPower
		else
			newValue = previousPowerValue + (onePercentPower * step)
		end
	end
	previousPowerValue = newValue

	local targetTexHeight = (previousPowerValue/maxPower * orb.filling:GetWidth())
	if targetTexHeight < 1 then targetTexHeight = 1 end
	local newDisplayPercentage = previousPowerValue / maxPower
	if newDisplayPercentage > 1 then
		newDisplayPercentage = 1
		targetTexHeight = orb.filling:GetWidth()
	end
	local string1 = math.floor(newDisplayPercentage*100)
	if tonumber(string1) == nil then string1 = 0 end
	orb.font1:SetText(string1)

	local string = RC32_ValueText(realPower, currentPower)
	orb.font2:SetText(string)

	if RC32_IsDead(unitPowerString) then
		orb.font2:SetText("DEAD :'(")
	end

	orb.filling:SetHeight(targetTexHeight)
	RC32_ClipHeight(orb, targetTexHeight)
	orb.filling:SetTexCoord(0,1,math.abs(newDisplayPercentage-1),1)
	orb.galaxy1:SetAlpha(newDisplayPercentage)
	orb.galaxy2:SetAlpha(newDisplayPercentage)
	orb.galaxy3:SetAlpha(newDisplayPercentage)
end

local previousPetHealth = RC32_Readable(UnitHealth("pet"), 0)
local lastPetHealthScale
local function PetHealthUpdate(orb)
	local unitHealthString = "pet"
	local hcur, hmx, hidden = RC32_RawValues("pet", false)
	if hidden then
		RC32_SecretFill(orb, "rc32bar1", orb.filling1, 3, 0, "BOTTOMLEFT", orb.filling1:GetWidth(), 85 * orb:GetScale(), hcur, hmx)
		local pct = RC32_PercentAny("pet", false)
		RC32_PercentText(orb.font1, pct)
		orb.font3:SetText(RC32_ValueText(hcur, hcur, true))
		RC32_GalaxyAlpha(orb, pct, 0.2, "pet", false)
		lastPetHealthScale = nil
		return
	end
	RC32_PlainFill(orb, "rc32bar1", orb.filling1)
	local currentHealth, maxHealth, realHealth = RC32_ReadHealth(unitHealthString)
	if not maxHealth or maxHealth == 0 then maxHealth = 1 end
	if not currentHealth then currentHealth = 0 end
	if lastPetHealthScale ~= maxHealth then
		previousPetHealth = currentHealth
		lastPetHealthScale = maxHealth
	end
	local healthPercentage = currentHealth/maxHealth
	local inverseHealthPercentage = math.abs(healthPercentage - 1)

	local step = 0
	local onePercentHealth = maxHealth / 100

	local newValue = previousPetHealth
	if previousPetHealth < currentHealth then
		step = 1
		if previousPetHealth + (onePercentHealth * step) > currentHealth then
			newValue = currentHealth
		else
			newValue = previousPetHealth + (onePercentHealth * step)
		end
	elseif previousPetHealth > currentHealth then
		step = -1
		if previousPetHealth + (onePercentHealth * step) < currentHealth then
			newValue = currentHealth
		else
			newValue = previousPetHealth + (onePercentHealth * step)
		end
	end
	previousPetHealth = newValue

	local targetTexHeight = (previousPetHealth/maxHealth * (85 * orb:GetScale()))
	if targetTexHeight < 1 then targetTexHeight = 1 end
	local newDisplayPercentage = previousPetHealth/maxHealth
	if newDisplayPercentage > 1 then
		newDisplayPercentage = 0
		targetTexHeight = 1
	end
	local string1 = math.floor(newDisplayPercentage*100)
	if tonumber(string1) == nil then string1 = 0 end
	orb.font1:SetText(string1)
	
	local string = RC32_ValueText(realHealth, currentHealth, true)
	orb.font3:SetText(string)

	orb.filling1:SetHeight(targetTexHeight)
	orb.filling1:SetTexCoord(0,1,math.abs(newDisplayPercentage - 1),1)
	orb.galaxy1:SetAlpha(newDisplayPercentage * 0.2)
	orb.galaxy2:SetAlpha(newDisplayPercentage * 0.2)
	orb.galaxy3:SetAlpha(newDisplayPercentage * 0.2)
end

local previousPetPower = RC32_Readable(UnitPower("pet"), 0)
local lastPetPowerScale
local function PetPowerUpdate(orb)
	local unitPowerString = "pet"
	local pcur, pmx, phidden = RC32_RawValues("pet", true)
	if phidden then
		RC32_SecretFill(orb, "rc32bar2", orb.filling2, -3, 0, "BOTTOMRIGHT", orb.filling2:GetWidth(), 85 * orb:GetScale(), pcur, pmx)
		RC32_PercentText(orb.font2, RC32_PercentAny("pet", true))
		orb.font4:SetText(RC32_ValueText(pcur, pcur, true))
		lastPetPowerScale = nil
		return
	end
	RC32_PlainFill(orb, "rc32bar2", orb.filling2)
	local currentPower, maxPower, realPower = RC32_ReadPower(unitPowerString)
	if not maxPower or maxPower == 0 then maxPower = 1 end
	if not currentPower then currentPower = 0 end
	if lastPetPowerScale ~= maxPower then
		previousPetPower = currentPower
		lastPetPowerScale = maxPower
	end
	local powerPercentage = currentPower/maxPower
	local inversePowerPercentage = math.abs(powerPercentage - 1)

	local step = 0
	local fillPercentage = 100
	local onePercentPower = maxPower / fillPercentage

	local newValue = previousPetPower
	if previousPetPower < currentPower then
		step = 1
		if previousPetPower + (onePercentPower * step) > currentPower then
			newValue = currentPower
		else
			newValue = previousPetPower + (onePercentPower * step)
		end
	elseif previousPetPower > currentPower then
		step = -1
		if previousPetPower + (onePercentPower * step) < currentPower then
			newValue = currentPower
		else
			newValue = previousPetPower + (onePercentPower * step)
		end
	end
	previousPetPower = newValue

	local targetTexHeight = (previousPetPower/maxPower * (85 * orb:GetScale()))
	if targetTexHeight < 1 then targetTexHeight = 1 end
	local newDisplayPercentage = previousPetPower / maxPower
	if newDisplayPercentage > 1 then
		newDisplayPercentage = 0
		targetTexHeight = 1
	end
	local string1 = math.floor(newDisplayPercentage*100)
	if tonumber(string1) == nil then string1 = 0 end
	orb.font2:SetText(string1)
	
	local string = RC32_ValueText(realPower, currentPower, true)
	orb.font4:SetText(string)	

	orb.filling2:SetHeight(targetTexHeight)
	orb.filling2:SetTexCoord(0,1,math.abs(newDisplayPercentage-1),1)
end

local function updatePetValues(orb)
	PetHealthUpdate(orb)
	PetPowerUpdate(orb)
end

local function CreateGalaxy(orb, file, duration,size,x,y)
	local galaxy = CreateFrame("Frame",nil,orb)
	galaxy:SetHeight(size)
	galaxy:SetWidth(size)
	galaxy:SetPoint("Center",x,y)
	galaxy:SetFrameLevel(4)

	local galTex = galaxy:CreateTexture()
	galTex:SetAllPoints(galaxy)
	galTex:SetTexture(file)
	galTex:SetBlendMode("ADD")
	galTex:SetAlpha(1)
	galaxy.texture = galTex
	
	local animGroup = galaxy:CreateAnimationGroup()
	galaxy.animGroup = animGroup

	local anim1 = galaxy.animGroup:CreateAnimation("Rotation")
	anim1:SetDegrees(360)
	anim1:SetDuration(duration)
	galaxy.animGroup.anim1 = anim1

	animGroup:Play()
	animGroup:SetLooping("REPEAT")
	
	return galaxy
end 

-- The glow is a spell effect model. Some clients (WoW Forever) don't have the
-- file, and SetModel then errors every time; the glow is left out there.
-- The modern engine (Retail, WoW Forever) loads models by file ID, not by
-- path: given the path it reports "Invalid model file: FileData ID 0". The
-- old clients only know the path. Each is tried once and the one that works
-- is remembered.
local GLOW_FILE_ID = {
	["SPELLS\\WhiteRadiationFog.m2"] = 167206,
	["SPELLS\\GreenRadiationFog.m2"] = 166280,
}
local glowMissing = {}
local glowAsset = {}
local function RC32_TryGlowAsset(glow, asset)
	if asset == nil then return false end
	local ok = pcall(glow.SetModel, glow, asset)
	if ok and glow.GetModelFileID then
		local okID, id = pcall(glow.GetModelFileID, glow)
		if okID and (id == nil or id == 0) then ok = false end
	end
	return ok
end
-- On the modern engine (Retail, WoW Forever) the fog model is drawn with a
-- different camera: it shows as a hard white patch across the bottom of the
-- orb instead of a soft fog inside it. Until that's tuned it's off there
-- unless asked for with "/rcm glow on".
local function RC32_GlowWanted()
	local want = RC32CharacterData and RC32CharacterData.glow
	if want == nil then return not RC32_MODERN_UI end
	return want and true or false
end
-- How the glow model is placed in its frame. The old clients draw the fog
-- right with everything at its default; the modern engine (Retail, WoW
-- Forever) frames the same model differently, so there these can be tuned in
-- game (/rcm glowtune) and are kept for the whole account. "source" 0 is the
-- fog effect file; any other number is a creature display to use instead.
local GLOW_TUNE_DEFAULT = { source = 0, alpha = 1, cam = 1, x = 0, y = 0, z = 0, scale = 1, facing = 0 }
function RC32_GetGlowTune(key)
	local t = RC32AccountData and RC32AccountData.glowTune
	local v = t and t[key]
	if type(v) ~= "number" then v = GLOW_TUNE_DEFAULT[key] end
	return v
end
local function RC32_ApplyGlowTune(glow)
	local g = RC32_GetGlowTune
	pcall(function() glow:SetCamDistanceScale(g("cam")) end)
	pcall(function() glow:SetModelScale(g("scale")) end)
	pcall(function() glow:SetPosition(g("x"), g("y"), g("z")) end)
	pcall(function() glow:SetFacing(g("facing")) end)
	glow:SetAlpha(math.min(1, g("alpha")))
end
-- On the modern engine (Retail, WoW Forever) the fog model draws as a flat
-- white shape, whatever is done to its camera or position. There the glow is
-- drawn from the addon's own swirl pictures instead: two white layers, added
-- on top of the orb, turning slowly against each other and breathing in and
-- out, which gives the same drifting haze. Round pictures, so nothing ever
-- shows outside the orb.
function RC32_GlowUsesTextures()
	return RC32_MODERN_UI and true or false
end
local FOG_STRENGTH = 0.75
local function RC32_FogLayer(orb, file, seconds, degrees)
	local size = (orb:GetWidth() or defaultOrbSize) - 5
	local layer = CreateFrame("Frame", nil, orb)
	layer:SetSize(size, size)
	layer:SetPoint("CENTER", 0, 0)
	layer:SetFrameLevel(4)
	local tex = layer:CreateTexture(nil, "OVERLAY")
	tex:SetAllPoints(layer)
	tex:SetTexture(file)
	tex:SetBlendMode("ADD")
	tex:SetVertexColor(1, 1, 1, 1)
	layer.texture = tex
	local turn = layer:CreateAnimationGroup()
	local rot = turn:CreateAnimation("Rotation")
	rot:SetDegrees(degrees)
	rot:SetDuration(seconds)
	turn:SetLooping("REPEAT")
	turn:Play()
	-- breathing: fades part of the way out and back
	pcall(function()
		local breathe = tex:CreateAnimationGroup()
		local a = breathe:CreateAnimation("Alpha")
		a:SetFromAlpha(1)
		a:SetToAlpha(0.6)
		a:SetDuration(seconds / 6)
		a:SetSmoothing("IN_OUT")
		breathe:SetLooping("BOUNCE")
		breathe:Play()
	end)
	return layer
end
local function RC32_ShowFog(orb, on)
	if not orb then return end
	if on and not orb.rc32fog then
		orb.rc32fog = {
			RC32_FogLayer(orb, images .. "orb_rotation_galaxy1.tga", 46, 360),
			RC32_FogLayer(orb, images .. "orb_rotation_galaxy3.tga", 61, -360),
		}
	end
	if not orb.rc32fog then return end
	local alpha = math.min(1, FOG_STRENGTH * RC32_GetGlowTune("alpha"))
	for _, layer in ipairs(orb.rc32fog) do
		layer:SetAlpha(alpha)
		if on then layer:Show() else layer:Hide() end
	end
	orb.rc32fogShown = on and true or false
end
local function RC32_SetGlowModel(glow)
	local entry = orbClassColors[charClassNumber] or orbClassColors[0]
	local file = entry and entry.animation
	if RC32_GlowUsesTextures() then
		glow:SetAlpha(0)
		RC32_ShowFog(glow.rc32orb, RC32_GlowWanted())
		return RC32_GlowWanted()
	end
	if not RC32_GlowWanted() then
		glow:SetAlpha(0)
		return false
	end
	local display = RC32_GetGlowTune("source")
	if display ~= 0 then
		pcall(function() glow:ClearModel() end)
		if pcall(function() glow:SetDisplayInfo(display) end) then
			RC32_ApplyGlowTune(glow)
			return true
		end
	end
	if not file or glowMissing[file] then
		glow:SetAlpha(0)
		return false
	end
	local ok
	if glowAsset[file] ~= nil then
		ok = RC32_TryGlowAsset(glow, glowAsset[file])
	else
		local id = GLOW_FILE_ID[file]
		local first, second = file, id
		if RC32_MODERN_UI then first, second = id, file end
		for _, asset in ipairs({ first or false, second or false }) do
			if asset and RC32_TryGlowAsset(glow, asset) then
				glowAsset[file] = asset
				ok = true
				break
			end
		end
	end
	if not ok then
		glowMissing[file] = true
		pcall(glow.ClearModel, glow)
		glow:SetAlpha(0)
		return false
	end
	RC32_ApplyGlowTune(glow)
	return true
end

local function CreateGlow(orb)
	local glow = CreateFrame("PlayerModel",nil, orb)
	glow:SetFrameStrata("BACKGROUND")
	glow:SetFrameLevel(5)
	glow:SetAllPoints(orb)
	glow.rc32orb = orb
	RC32_SetGlowModel(glow)
	glow:SetScript("OnShow",function() RC32_SetGlowModel(glow) end)
	-- the modern engine loads the model a moment later and then forgets where
	-- it was put: place it again once it has arrived
	pcall(function()
		glow:SetScript("OnModelLoaded", function()
			if RC32_GlowWanted() then RC32_ApplyGlowTune(glow) end
		end)
	end)
	orb.glow = glow
end

local function menu()
	ToggleDropDownMenu(1, nil,"PlayerFrameDropDown", "cursor", 0, 0)
end

--orb creation experiment
local function CreateOrb(parent,name,size,fillTexture,galaxyTexture,offsetX,offsetY,relativePoint,monitorFunc)
	local orb
	orb = CreateFrame("Button",name,UIParent,"SecureUnitButtonTemplate")
	orb:SetHeight(size)
	orb:SetWidth(size)
	orb:SetFrameStrata("LOW")
	orb.bg = orb:CreateTexture(nil,"OVERLAY")
	orb.bg:SetTexture(images .. "orb_gloss3.tga")
	orb.bg:SetAllPoints(orb)
	orb.filling = orb:CreateTexture(nil,"BACKGROUND")
	orb.filling:SetTexture(images..fillTexture)
	orb.filling:SetPoint("BOTTOMLEFT",3,3)
	orb.filling:SetWidth(defaultOrbSize - 6)
	orb.filling:SetHeight(defaultOrbSize - 6)
	orb.filling:SetAlpha(1)
	local orbGlossHolder = CreateFrame("Frame",nil,orb)
	orbGlossHolder:SetAllPoints(orb)
	orbGlossHolder:SetFrameStrata("BACKGROUND")
	local orbGlossOverlay = orbGlossHolder:CreateTexture(nil,"BACKGROUND")
	orbGlossOverlay:SetTexture(images .. "orb_gloss3.tga")
	orbGlossOverlay:SetAllPoints(orbGlossHolder)
	local newRand = math.random(20,50)
	orb.galaxy1 = CreateGalaxy(orb, images..galaxyTexture.."1.tga",newRand,defaultOrbSize-5,0,0)
	newRand = math.random(30,70)
	orb.galaxy2 = CreateGalaxy(orb,images..galaxyTexture.."2.tga", newRand,defaultOrbSize-5,0,0)
	newRand = math.random(18,27)
	orb.galaxy3 = CreateGalaxy(orb,images..galaxyTexture.."3.tga", newRand,defaultOrbSize-5,0,0)
	RC32_ClipGalaxies(orb)
	orb:SetScript("OnUpdate",monitorFunc)
	orb.fontHolder = CreateFrame("FRAME",nil,orb)
	orb.fontHolder:SetFrameStrata("LOW")
	orb.fontHolder:SetFrameLevel(orb:GetFrameLevel() + 5)
	-- Mistra's glow: a drifting fog over the orb, above the fill and the
	-- swirls, below the numbers. "/rcm glow" turns it off and on.
	CreateGlow(orb)
	orb.glow:SetFrameStrata("LOW")
	orb.glow:SetFrameLevel(math.max(1, orb.fontHolder:GetFrameLevel() - 1))
	if orb.glow.EnableMouse then orb.glow:EnableMouse(false) end
	orb.fontHolder:SetAllPoints(orb)
	orb.fontHolder:EnableMouse(false)
	orb.font1 = orb.fontHolder:CreateFontString(nil, "OVERLAY")
	orb.font1:SetFont(RC32CharacterData.font,28,"THINOUTLINE")
	orb.font1:SetPoint("CENTER",0,15)
	orb.font2 = orb.fontHolder:CreateFontString(nil,"OVERLAY")
	orb.font2:SetFont(RC32CharacterData.font,16,"THINOUTLINE")
	orb.font2:SetPoint("CENTER",0,-5)
	
	--position defaults
	orb:ClearAllPoints()
	orb:SetPoint(relativePoint,nil,relativePoint,offsetX,offsetY)
	
	--show the orb
	orb:Show()

	--fill the orb with colors! WOO!
	orb.filling:SetVertexColor(1,1,1,1)

	--setup mouseover/click/rightclick events
	-- Mirror RCPartyOrbs exactly: OnLoad first with no menu func, then set type attrs
	orb:SetAttribute("unit","player")
	orb:RegisterForClicks("AnyDown")
	orb.unit = "player"
	SecureUnitButton_OnLoad(orb, "player")
	orb:SetAttribute("type1","target")
	orb:SetAttribute("type2","togglemenu")
	orb.tooltip = CreateFrame("GameTooltip","PlayerTooltip",nil,"GameToolTipTemplate")
	orb:SetScript("OnEnter", function()
		GameTooltip_SetDefaultAnchor(GameTooltip, UIParent)
		if RC32className == "Druid" and not RC32_MODERN_UI then
			-- TacoTip/LibClassicInspector crashes on SetUnit for Druids after MoP 5.2
			-- (not on Retail / WoW Forever, where the game's own tooltip is used:
			-- it can show health in combat, which addon code can't read there)
			-- Build a rich tooltip manually to match SetUnit style
			GameTooltip:ClearLines()
			RC32_BuildRichTooltip("player")
			GameTooltip:Show()
		else
			if pcall(GameTooltip.SetUnit, GameTooltip, "player") then
				GameTooltip:Show()
			end
		end
	end)
	orb:SetScript("OnLeave",function()
		GameTooltip:Hide()
	end)


	--place setup the appropriate character events on the health orb
	return orb
end

-- Custom right-click menu for the pet orb.
-- Built from scratch (a plain frame with clickable rows) so it does NOT depend on
-- Blizzard's UIDropDownMenu / PetFrameDropDown, which get tainted/broken when ElvUI
-- is loaded. Same approach we used to get right-click working in RCDiabloUI.
local RC32_petOrbMenu
local function RC32_GetPetOrbMenu()
	if RC32_petOrbMenu then return RC32_petOrbMenu end

	-- Full-screen invisible catcher: any click outside the menu closes it.
	local catcher = CreateFrame("Button", "RC32PetOrbMenuCatcher", UIParent)
	catcher:SetAllPoints(UIParent)
	catcher:SetFrameStrata("FULLSCREEN_DIALOG")
	catcher:EnableMouse(true)
	catcher:RegisterForClicks("AnyUp")
	catcher:Hide()

	local m = CreateFrame("Frame", "RC32PetOrbMenu", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
	m:SetFrameStrata("FULLSCREEN_DIALOG")
	m:SetFrameLevel(catcher:GetFrameLevel() + 10)
	m:SetClampedToScreen(true)
	m:SetWidth(136)
	m:SetBackdrop({
		bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
		edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
		tile = true, tileSize = 16, edgeSize = 14,
		insets = { left = 3, right = 3, top = 3, bottom = 3 }
	})
	m:SetBackdropColor(0.05, 0.05, 0.05, 0.95)
	m:SetBackdropBorderColor(0.7, 0.6, 0.3, 1)
	m:EnableMouse(true)
	m:Hide()

	catcher:SetScript("OnClick", function() m:Hide() end)
	m:SetScript("OnHide", function() catcher:Hide() end)
	m.catcher = catcher

	m.title = m:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	m.title:SetPoint("TOP", 0, -8)
	m.title:SetTextColor(1, 0.82, 0)

	-- Helper: build one clickable row.
	local function makeRow(index, label, onClick)
		local b = CreateFrame("Button", nil, m)
		b:SetSize(124, 18)
		b:SetPoint("TOP", m, "TOP", 0, -24 - (index - 1) * 20)
		b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		b.text:SetPoint("LEFT", 8, 0)
		b.text:SetText(label)
		local hl = b:CreateTexture(nil, "HIGHLIGHT")
		hl:SetAllPoints()
		hl:SetColorTexture(1, 1, 1, 0.18)
		b:SetScript("OnClick", function()
			m:Hide()
			if onClick then onClick() end
		end)
		return b
	end

	makeRow(1, "Dismiss Pet", function()
		if not UnitExists("pet") then return end
		-- PetDismiss() is not a protected function, so this works from a click.
		-- Wrap in pcall in case combat lockdown blocks it on some clients.
		local ok = pcall(PetDismiss)
		if not ok then
			print("|cFF00FF00[RCDiabloOrbs]|r Couldn't dismiss the pet right now (try again out of combat).")
		end
	end)
	makeRow(2, "Cancel", nil)

	-- Height: top pad + title + 2 rows + bottom pad.
	m:SetHeight(24 + 2 * 20 + 8)

	RC32_petOrbMenu = m
	return m
end

-- Toggle the pet-orb menu open/closed, anchored at the cursor.
function RC32_TogglePetOrbMenu()
	local m = RC32_GetPetOrbMenu()
	if m:IsShown() then
		m:Hide()
		return
	end
	if not UnitExists("pet") then return end
	m.title:SetText(UnitName("pet") or "Pet")
	local scale = UIParent:GetEffectiveScale()
	local cx, cy = GetCursorPosition()
	m:ClearAllPoints()
	m:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", cx / scale, cy / scale)
	m.catcher:Show()
	m:Show()
end

local function CreatePetOrb(parent,name,size,offsetX,offsetY,monitorFunc)
	local orb
	orb = CreateFrame("Button",name,parent,"SecureUnitButtonTemplate")
	orb:SetHeight(size)
	orb:SetWidth(size)
	orb:SetFrameStrata("BACKGROUND")
	orb.bg = orb:CreateTexture(nil,"OVERLAY")
	orb.bg:SetTexture(images .. "orb_gloss3.tga")
	orb.bg:SetAllPoints(orb)
	orb.filling1 = orb:CreateTexture(nil,"BACKGROUND")
	orb.filling1:SetTexture(images.."petFilling_health.tga")
	orb.filling1:SetPoint("BOTTOMLEFT",3,0)
	orb.filling1:SetWidth(size / 2 - 3)
	orb.filling1:SetHeight(size - 6)
	orb.filling1:SetAlpha(1)
	orb.filling2 = orb:CreateTexture(nil,"BACKGROUND")
	orb.filling2:SetTexture(images.."petFilling_power.tga")
	orb.filling2:SetPoint("BOTTOMRIGHT",-3,0)
	orb.filling2:SetWidth(size / 2 - 3)
	orb.filling2:SetHeight(size - 6)
	orb.filling2:SetAlpha(1)
	local orbGlossHolder = CreateFrame("Frame",nil,orb)
	orbGlossHolder:SetAllPoints(orb)
	orbGlossHolder:SetFrameStrata("LOW")
	local orbGlossOverlay = orbGlossHolder:CreateTexture(nil,"BACKGROUND")
	orbGlossOverlay:SetTexture(images .. "orb_gloss3.tga")
	orbGlossOverlay:SetAllPoints(orbGlossHolder)
	
	orb.divider = CreateFrame("Frame",nil,orb)
	orb.divider.texture = orb.divider:CreateTexture(nil,"OVERLAY")
	orb.divider.texture:SetTexture(images.."middleBar.tga")
	orb.divider:SetAllPoints(true)
	orb.divider.texture:SetAllPoints(true)
	orb.galaxy1 = CreateGalaxy(orb, RC32RotationTextureChoices[1].."1.tga",36,size-8,0,0)
	orb.galaxy2 = CreateGalaxy(orb, RC32RotationTextureChoices[1].."2.tga", 22,size-8,0,0)
	orb.galaxy3 = CreateGalaxy(orb, RC32RotationTextureChoices[1].."3.tga", 29,size-8,0,0)
	orb.galaxy1:SetAlpha(0.3)
	orb.galaxy2:SetAlpha(0.3)
	orb.galaxy3:SetAlpha(0.3)
	-- Don't create glow for pet orb - the PlayerModel can cause white box issues
	-- CreateGlow(orb)
	
	orb.fontHolder = CreateFrame("FRAME",nil,orb)
	orb.fontHolder:SetFrameStrata("LOW")
	orb.fontHolder:SetFrameLevel(orb:GetFrameLevel() + 5)
	orb.fontHolder:SetAllPoints(orb)
	orb.fontHolder:EnableMouse(false)
	orb.font1 = orb.fontHolder:CreateFontString(nil, "OVERLAY")
	orb.font1:SetFont(RC32CharacterData.font,14,"THINOUTLINE")
	orb.font1:SetPoint("CENTER",-20,5)
	orb.font1:SetText("100")
	orb.font2 = orb.fontHolder:CreateFontString(nil,"OVERLAY")
	orb.font2:SetFont(RC32CharacterData.font,14,"THINOUTLINE")
	orb.font2:SetPoint("CENTER",20,5)
	orb.font2:SetText("100")
	orb.font3 = orb.fontHolder:CreateFontString(nil, "OVERLAY")
	orb.font3:SetFont(RC32CharacterData.font,9,"THINOUTLINE")
	orb.font3:SetPoint("CENTER",-20,-8)
	orb.font3:SetText("100")
	orb.font4 = orb.fontHolder:CreateFontString(nil,"OVERLAY")
	orb.font4:SetFont(RC32CharacterData.font,9,"THINOUTLINE")
	orb.font4:SetPoint("CENTER",20,-8)
	orb.font4:SetText("100")
	
	orb:SetScript("OnUpdate",updatePetValues)
	
	--position defaults
	orb:ClearAllPoints()
	orb:SetPoint("CENTER",offsetX,offsetY)
	
	--show the orb
	orb:Show()

	--fill the orb with colors! WOO!
	local r, g, b, a = healthOrb.filling:GetVertexColor()
	orb.filling1:SetVertexColor(r or 1, g or 1, b or 1, a or 1)
	r, g, b, a = manaOrb.filling:GetVertexColor()
	orb.filling2:SetVertexColor(r or 1, g or 1, b or 1, a or 1)
	
	-- Custom right-click menu for the pet orb (see RC32_GetPetOrbMenu above).
	-- Uses our own frame instead of Blizzard's PetFrameDropDown so it keeps working
	-- when ElvUI is loaded. Left click still targets the pet.
	orb.menu = function(self)
		RC32_TogglePetOrbMenu()
	end
	orb:RegisterForClicks("AnyUp")
	orb:SetAttribute("unit","pet")
	orb:SetAttribute("*type1","target")
	orb:SetAttribute("*type2","menu")
	SecureUnitButton_OnLoad(orb, "pet", orb.menu)
	orb.tooltip = CreateFrame("GameTooltip","PetToolTip",nil,"GameToolTipTemplate")
	orb:SetScript("OnEnter", function()
		if not UnitExists("pet") then return end
		GameTooltip_SetDefaultAnchor(GameTooltip, UIParent)
		if RC32className == "Druid" and not RC32_MODERN_UI then
			GameTooltip:ClearLines()
			GameTooltip:AddLine(UnitName("pet"), 1, 1, 1)
			local petType = UnitCreatureFamily("pet")
			if petType then GameTooltip:AddLine(petType, 0.8, 0.8, 0.8) end
			local hp, hpMax = UnitHealth("pet"), UnitHealthMax("pet")
			if not RC32_Secret(hp) and not RC32_Secret(hpMax) and hpMax and hpMax > 0 then GameTooltip:AddLine("HP: "..hp.." / "..hpMax, 0.2, 1, 0.2) end
			GameTooltip:Show()
		else
			if pcall(GameTooltip.SetUnit, GameTooltip, "pet") then
				GameTooltip:Show()
			end
		end
	end)
	orb:SetScript("OnLeave",function()
		GameTooltip:Hide()
	end)
	
	if RegisterUnitWatch then RegisterUnitWatch(orb) end

	--place setup the appropriate character events on the health orb
	return orb
end

local function CreateXMLOrb(parent,name,size,fillTexture,galaxyTexture)
	local orb
	orb = CreateFrame("Button",name,parent,nil)
	orb:SetHeight(size)
	orb:SetWidth(size)
	orb:SetFrameStrata("HIGH")
	orb.bg = orb:CreateTexture(nil,"OVERLAY")
	orb.bg:SetTexture(images .. "orb_gloss3.tga")
	orb.bg:SetAllPoints(orb)
	orb.filling = orb:CreateTexture(nil,"BACKGROUND")
	orb.filling:SetTexture(images..fillTexture)
	orb.filling:SetPoint("BOTTOMLEFT",3,3)
	orb.filling:SetWidth(size - 6)
	orb.filling:SetHeight(size-6)
	orb.filling:SetAlpha(1)
	local orbGlossHolder = CreateFrame("Frame",nil,orb)
	orbGlossHolder:SetAllPoints(orb)
	orbGlossHolder:SetFrameStrata("LOW")
	local orbGlossOverlay = orbGlossHolder:CreateTexture(nil,"BACKGROUND")
	orbGlossOverlay:SetTexture(images .. "orb_gloss3.tga")
	orbGlossOverlay:SetAllPoints(orbGlossHolder)
	local newRand = math.random(20,50)
	orb.galaxy1 = CreateGalaxy(orb, images..galaxyTexture.."1.tga",newRand,size-3,0,0)
	newRand = math.random(30,70)
	orb.galaxy2 = CreateGalaxy(orb,images..galaxyTexture.."2.tga", newRand,size-3,0,0)
	newRand = math.random(18,27)
	orb.galaxy3 = CreateGalaxy(orb,images..galaxyTexture.."3.tga", newRand,size-3,0,0)
	
	CreateGlow(orb)
	orb.fontHolder = CreateFrame("FRAME",nil,orb)
	orb.fontHolder:SetFrameStrata("LOW")
	orb.fontHolder:SetFrameLevel(orb:GetFrameLevel() + 5)
	orb.fontHolder:SetAllPoints(orb)
	orb.fontHolder:EnableMouse(false)
	orb.font1 = orb.fontHolder:CreateFontString(nil, "OVERLAY")
	orb.font1:SetFont(RC32CharacterData.font,28,"THINOUTLINE")
	orb.font1:SetText("100")
	orb.font1:SetPoint("CENTER",0,15)
	orb.font2 = orb.fontHolder:CreateFontString(nil,"OVERLAY")
	orb.font2:SetFont(RC32CharacterData.font,16,"THINOUTLINE")
	orb.font2:SetText("100000")
	orb.font2:SetPoint("CENTER",0,-5)
	
	--position defaults
	orb:ClearAllPoints()
	orb:SetAllPoints(xmlOrbDisplayFrame2)
	
	--show the orb
	orb:Show()

	--fill the orb with colors! WOO!
	orb.filling:SetVertexColor(1,1,1,1)
	return orb
end

local function addArtwork(file,orb,name,offsetX,offsetY,height,width)
	local art = CreateFrame("Frame","RC32"..name,orb)
	art:SetPoint("CENTER",offsetX,offsetY)
	art:SetHeight(height)
	art:SetWidth(width)
	art:SetFrameStrata("MEDIUM")
	art.texture = art:CreateTexture(nil,"OVERLAY")
	art.texture:SetTexture(file)
	art.texture:SetAllPoints(art)
	return art
end

function RC32SetGlobalScale(val)
	val = val/100
	RC32CharacterData.healthOrb.scale = val
	RC32CharacterData.manaOrb.scale = val
	safeSetScale(healthOrb, val)
	safeSetScale(manaOrb, val)
end

function RC32SetOrbScale(orbType, val)
	val = val/100
	if orbType == "health" then
		RC32CharacterData.healthOrb.scale = val
		safeSetScale(healthOrb, val)
	elseif orbType == "mana" then
		RC32CharacterData.manaOrb.scale = val
		safeSetScale(manaOrb, val)
	elseif orbType == "pet" then
		RC32CharacterData.petOrb.scale = val
		safeSetScale(petOrb, val)
	end
end

-- The number box sits beside the mana orb. Its place is kept as an offset from
-- the orb's center (in the orb's own units), so it stays put whatever its scale.
-- Rotate turns it around the orb; Shift+drag puts it anywhere.
local NUMBER_BOX_X, NUMBER_BOX_Y = 95, 50
function RC32_PlaceNumberBox()
	if not powerFrame or not manaOrb then return end
	local data = RC32CharacterData and RC32CharacterData.powerFrame
	local pos = data and data.boxPos
	local x, y = pos and pos.x or NUMBER_BOX_X, pos and pos.y or NUMBER_BOX_Y
	local s = powerFrame:GetScale()
	if not s or s <= 0 then s = 1 end
	powerFrame:ClearAllPoints()
	powerFrame:SetPoint("CENTER", manaOrb, "CENTER", x / s, y / s)
end
local function RC32_RotateNumberBox(degrees)
	if not powerFrame or not RC32CharacterData or not RC32CharacterData.powerFrame then return end
	-- the slider's 0 is a saved 270; 0 leaves the box at Mistra's spot
	local turn = (degrees - 270) % 360
	local r = math.sqrt(NUMBER_BOX_X * NUMBER_BOX_X + NUMBER_BOX_Y * NUMBER_BOX_Y)
	local a = math.atan2(NUMBER_BOX_Y, NUMBER_BOX_X) - math.rad(turn) -- clockwise
	RC32CharacterData.powerFrame.boxPos = { x = r * math.cos(a), y = r * math.sin(a) }
	RC32_PlaceNumberBox()
end

function RC32SetPowerTrackerRotation(degrees)
	if not RC32AccountData then RC32AccountData = {} end
	local changed = RC32AccountData.powerTrackerRotation ~= nil and RC32AccountData.powerTrackerRotation ~= degrees
	if segmentedPowerTracker then
		segmentedPowerTracker:SetRotation(degrees)
	end
	if segmentedPowerTracker or powerFrame then
		-- Save to account-wide data so all characters share the same position
		RC32AccountData.powerTrackerRotation = degrees
	end
	-- only when the slider is really moved: loading the saved value mustn't
	-- undo a spot the box was dragged to
	if changed then RC32_RotateNumberBox(degrees) end
end

function RC32SetPowerTrackerScale(val)
	if not RC32AccountData then RC32AccountData = {} end
	if segmentedPowerTracker then
		safeSetScale(segmentedPowerTracker, val / 100)
	end
	if powerFrame then
		powerFrame:SetScale(val / 100)
		RC32_PlaceNumberBox()
	end
	if segmentedPowerTracker or powerFrame then
		-- Save to account-wide data so all characters share the same scale
		RC32AccountData.powerTrackerScale = val
	end
end

-- Initialize the max stack sound dropdown
function RC32_InitMaxStackSoundDropdown()
	local dropdown = RC32MaxStackSoundDropdown
	if not dropdown then return end
	
	UIDropDownMenu_SetWidth(dropdown, 100)
	UIDropDownMenu_SetButtonWidth(dropdown, 124)
	
	local selectedIndex = RC32CharacterData.powerFrame.maxStackSound or 1
	UIDropDownMenu_SetText(dropdown, RC32_MaxStackSounds[selectedIndex].name)
	
	UIDropDownMenu_Initialize(dropdown, function(self, level)
		for i, sound in ipairs(RC32_MaxStackSounds) do
			local info = UIDropDownMenu_CreateInfo()
			info.text = sound.name
			info.value = i
			info.func = function(self)
				RC32CharacterData.powerFrame.maxStackSound = self.value
				UIDropDownMenu_SetText(dropdown, RC32_MaxStackSounds[self.value].name)
				-- Play preview sound on Master channel for louder volume
				if RC32_MaxStackSounds[self.value].id > 0 then
					PlaySound(RC32_MaxStackSounds[self.value].id, "Master")
				end
			end
			info.checked = (i == (RC32CharacterData.powerFrame.maxStackSound or 1))
			UIDropDownMenu_AddButton(info, level)
		end
	end)
end

-- Menu Background options
RC32_MenuBackgrounds = {
	[1] = {name = "Chicken", file = "CHICKEN_backdrop.tga"},
	[2] = {name = "Sindragosa", file = "Sindragosa.tga"},
	[3] = {name = "Lich King", file = "Lich_King.tga"},
	[4] = {name = "Lich King 2", file = "Lich_King_2.tga"},
	[5] = {name = "Illidan", file = "Illidan.tga"},
	[6] = {name = "Deathwing", file = "Deathwing.tga"},
	[7] = {name = "Alliance", file = "Alliance.tga"},
	[8] = {name = "Horde", file = "Horde.tga"},
}

function RC32_InitMenuBackgroundDropdown()
	local dropdown = RC32MenuBackgroundDropdown
	if not dropdown then return end
	
	UIDropDownMenu_SetWidth(dropdown, 120)
	UIDropDownMenu_SetButtonWidth(dropdown, 144)
	
	local selectedIndex = RC32AccountData and RC32AccountData.menuBackground or 1
	UIDropDownMenu_SetText(dropdown, RC32_MenuBackgrounds[selectedIndex].name)
	
	UIDropDownMenu_Initialize(dropdown, function(self, level)
		for i, bg in ipairs(RC32_MenuBackgrounds) do
			local info = UIDropDownMenu_CreateInfo()
			info.text = bg.name
			info.value = i
			info.func = function(self)
				if not RC32AccountData then RC32AccountData = {} end
				RC32AccountData.menuBackground = self.value
				UIDropDownMenu_SetText(dropdown, RC32_MenuBackgrounds[self.value].name)
				RC32_SetMenuBackground(self.value)
			end
			info.checked = (i == (RC32AccountData and RC32AccountData.menuBackground or 1))
			UIDropDownMenu_AddButton(info, level)
		end
	end)
end

function RC32_SetMenuBackground(index)
	local bg = RC32_MenuBackgrounds[index]
	if bg and RC32GUIBackground then
		RC32GUIBackground:SetTexture("Interface\\AddOns\\RCDiabloOrbs\\images\\"..bg.file)
	end
	-- Set border color based on background
	-- Chicken = white, Sindragosa/Lich King/Lich King 2 = purple, Illidan = yellow, Deathwing = red, Alliance = blue, Horde = red
	local borderColors = {
		[1] = {r = 1, g = 1, b = 1},           -- Chicken = white
		[2] = {r = 0.8, g = 0.3, b = 1},       -- Sindragosa = purple
		[3] = {r = 0.8, g = 0.3, b = 1},       -- Lich King = purple
		[4] = {r = 0.8, g = 0.3, b = 1},       -- Lich King 2 = purple
		[5] = {r = 1, g = 1, b = 0.3},         -- Illidan = yellow
		[6] = {r = 1, g = 0.3, b = 0.3},       -- Deathwing = red
		[7] = {r = 0.3, g = 0.5, b = 1},       -- Alliance = blue
		[8] = {r = 1, g = 0.3, b = 0.3},       -- Horde = red
	}
	local color = borderColors[index] or {r = 1, g = 1, b = 1}
	RC32_SetBorderColor(color.r, color.g, color.b)
end

function RC32MonitorPowers(frame)
	local powerType
	powerFrame.text:SetPoint("CENTER",-1,0)
	if RC32className == "Warlock" then
		if not RC32_IS_CATA_OR_LATER then
			-- Pre-Cata warlocks don't have these resource types
			frame.backDrop:Hide()
			frame.text:Hide()
			return
		end
		local maxResource = 0
		-- by spell ID (Cata and MoP versions), so it works in every game language
		local function usableAny(...)
			for i = 1, select("#", ...) do
				local u, n = IsUsableSpell((select(i, ...)))
				if u or n then return u, n end
			end
			return false, false
		end
		local usable, nomana = usableAny(47241, 103958) -- Metamorphosis
		if usable or (not usable and nomana) then
			powerType = RC32_IS_MOP_OR_LATER and 15 or nil
			maxResource = 1000
		end
		usable, nomana = usableAny(50796, 116858) -- Chaos Bolt
		if usable or (not usable and nomana) then
			powerType = RC32_IS_MOP_OR_LATER and 14 or nil
			maxResource = 3
		end
		usable, nomana = usableAny(74434) -- Soulburn
		if usable or (not usable and nomana) then
			powerType = RC32_POWER_SOUL_SHARDS
			maxResource = 3
		end
		if not powerType then
			frame.backDrop:Hide()
			frame.text:Hide()
			return
		end
		local numShards = RC32_UnitPower("player",powerType)
		if RC32_IS_MOP_OR_LATER and powerType == 14 then
			numShards = (RC32_UnitPower("player",powerType,true)/10)
		end
		if numShards > 0 then
			if not frame.backDrop:IsVisible() then
				frame.backDrop:Show()
				frame.text:Show()
			end
		else
			if frame.backDrop:IsVisible() then
				frame.backDrop:Hide()
				frame.text:Hide()
			end
		end
		if numShards > 999 then
			powerFrame.text:SetFont(RC32CharacterData.font,15,"THINOUTLINE")
		elseif numShards > 99 then
			powerFrame.text:SetFont(RC32CharacterData.font,18,"THINOUTLINE")
		elseif numShards > 9 then
			powerFrame.text:SetFont(RC32CharacterData.font,24,"THINOUTLINE")
		else
			powerFrame.text:SetFont(RC32CharacterData.font,26,"THINOUTLINE")
		end
		frame.text:SetText(numShards)
		if numShards > 1 then
			powerFrame.text:SetPoint("CENTER",1,0)
		else
			powerFrame.text:SetPoint("CENTER",0,0)
		end
		if numShards >= maxResource then
			powerFrame.fontHolder.animGroup:Play()
		else
			powerFrame.fontHolder.animGroup:Stop()
		end
	elseif RC32className == "Paladin" then
		if not RC32_IS_CATA_OR_LATER or not RC32_POWER_HOLY_POWER then
			frame.backDrop:Hide()
			frame.text:Hide()
			return
		end
		powerType = RC32_POWER_HOLY_POWER
		local numHolyPower = RC32_UnitPower("player",powerType)
		if numHolyPower > 0 then
			if not frame.backDrop:IsVisible() then
				frame.backDrop:Show()
				frame.text:Show()
			end
		else
			if frame.backDrop:IsVisible() then
				frame.backDrop:Hide()
				frame.text:Hide()
			end
		end
		frame.text:SetText(numHolyPower)
		if numHolyPower > 1 then
			powerFrame.text:SetPoint("CENTER",1,0)
		end
		if numHolyPower >=3 then
			powerFrame.fontHolder.animGroup:Play()
		else
			powerFrame.fontHolder.animGroup:Stop()
		end
	elseif RC32className == "Monk" then
		if not RC32_IS_MOP_OR_LATER or not RC32_POWER_CHI then
			frame.backDrop:Hide()
			frame.text:Hide()
			return
		end
		powerType = RC32_POWER_CHI
		local numHolyPower = RC32_UnitPower("player",powerType)
		if numHolyPower > 0 then
			if not frame.backDrop:IsVisible() then
				frame.backDrop:Show()
				frame.text:Show()
			end
		else
			if frame.backDrop:IsVisible() then
				frame.backDrop:Hide()
				frame.text:Hide()
			end
		end
		frame.text:SetText(numHolyPower)
		if numHolyPower > 1 then
			powerFrame.text:SetPoint("CENTER",1,0)
		end
		if numHolyPower >=4 then
			powerFrame.fontHolder.animGroup:Play()
		else
			powerFrame.fontHolder.animGroup:Stop()
		end
	elseif RC32className == "Priest" then
		if not RC32_IS_CATA_OR_LATER or not RC32_POWER_SHADOW_ORBS then
			frame.backDrop:Hide()
			frame.text:Hide()
			return
		end
		powerType = RC32_POWER_SHADOW_ORBS
		local numHolyPower = RC32_UnitPower("player",powerType)
		if numHolyPower > 0 then
			if not frame.backDrop:IsVisible() then
				frame.backDrop:Show()
				frame.text:Show()
			end
		else
			if frame.backDrop:IsVisible() then
				frame.backDrop:Hide()
				frame.text:Hide()
			end
		end
		frame.text:SetText(numHolyPower)
		if numHolyPower > 1 then
			powerFrame.text:SetPoint("CENTER",1,0)
		end
		if numHolyPower >=3 then
			powerFrame.fontHolder.animGroup:Play()
		else
			powerFrame.fontHolder.animGroup:Stop()
		end
	elseif RC32className == "Rogue" or RC32className == "Druid" then
		local comboPoints = RC32_ComboPoints()
		if comboPoints > 0 then
			if not frame.backDrop:IsVisible() then
				frame.backDrop:Show()
				frame.text:Show()
			end
		else
			if frame.backDrop:IsVisible() then
				frame.backDrop:Hide()
				frame.text:Hide()
			end
		end
		frame.text:SetText(comboPoints)
		if comboPoints > 1 then
			powerFrame.text:SetPoint("CENTER",1,0)
		end
		-- the "Max Stack Sound", once each time the points fill up
		if comboPoints >= 5 and not frame.rc32full then
			local soundIndex = RC32CharacterData.powerFrame.maxStackSound or 1
			local soundId = RC32_MaxStackSounds[soundIndex] and RC32_MaxStackSounds[soundIndex].id or 0
			if soundId > 0 then pcall(PlaySound, soundId, "Master") end
		end
		frame.rc32full = comboPoints >= 5
		if comboPoints >=5 then
			powerFrame.fontHolder.animGroup:Play()
		else
			powerFrame.fontHolder.animGroup:Stop()
		end
	elseif RC32className == "Mage" then
		--turns out there is no way to track the ice shards for Mage.  Stubbed for now.
	end

end

-- Segmented Power Tracker using curved arc segments
segmentedPowerTracker = nil  -- Global so XML can access it
local function CreateSegmentedPowerTracker(parentOrb, numSegments, orbSize)
	-- Create container frame, same size as the ring overlay
	local trackerSize = orbSize + 40
	local tracker = CreateFrame("Frame", "RC32SegmentedPowerTracker", parentOrb)
	tracker:SetSize(trackerSize, trackerSize)
	tracker:SetPoint("CENTER", parentOrb, "CENTER", 0, 0)
	-- above the Angel/Demon artwork (MEDIUM), so the artwork never covers the bars
	tracker:SetFrameStrata("MEDIUM")
	tracker:SetFrameLevel(parentOrb:GetFrameLevel() + 20)
	
	tracker.segments = {}
	tracker.backdropSegments = {}
	tracker.numSegments = numSegments
	tracker.baseRotation = 0
	
	-- Get colors with fallback defaults
	local r, g, b = 1, 1, 1
	if RC32CharacterData and RC32CharacterData.healthOrb and RC32CharacterData.healthOrb.orbColor then
		r = RC32CharacterData.healthOrb.orbColor.r or 1
		g = RC32CharacterData.healthOrb.orbColor.g or 1
		b = RC32CharacterData.healthOrb.orbColor.b or 1
	end
	
	-- We have 4 ember segment textures, each covering ~22.5 degrees
	-- For classes with 3, 4, or 5 segments, we map them appropriately
	-- Texture 1 = leftmost (10 o'clock area), Texture 4 = rightmost (2 o'clock area)
	
	-- The 4 textures sit at -45, -15, 15 and 45 degrees (0 = top, 30 apart).
	-- Any count is laid out 30 degrees apart around the top: each segment uses
	-- the nearest texture, turned the rest of the way (5 combo points = 5 bars).
	local TEX_CENTER = { -45, -15, 15, 45 }
	tracker.offsets = {}
	local texFor = {}
	for i = 1, numSegments do
		local want = (i - (numSegments + 1) / 2) * 30
		local best, bestD = 1, 999
		for t = 1, 4 do
			local d = math.abs(TEX_CENTER[t] - want)
			if d < bestD then best, bestD = t, d end
		end
		texFor[i] = best
		tracker.offsets[i] = want - TEX_CENTER[best]
	end

	-- Create backdrop segments (grey, always visible)
	for i = 1, numSegments do
		local backdrop = tracker:CreateTexture(nil, "BACKGROUND")
		backdrop:SetSize(trackerSize, trackerSize)
		backdrop:SetPoint("CENTER", tracker, "CENTER", 0, 0)
		local texIndex = texFor[i]
		backdrop:SetTexture("Interface\\AddOns\\RCDiabloOrbs\\images\\ember_segment_"..texIndex..".tga")
		backdrop:SetVertexColor(0.3, 0.3, 0.3, 0.6)  -- Grey, semi-transparent
		backdrop:Show()  -- Always visible
		tracker.backdropSegments[i] = backdrop
	end
	
	-- Create arc-shaped segments
	for i = 1, numSegments do
		local segment = tracker:CreateTexture(nil, "ARTWORK")
		segment:SetSize(trackerSize, trackerSize)
		segment:SetPoint("CENTER", tracker, "CENTER", 0, 0)
		local texIndex = texFor[i]
		segment:SetTexture("Interface\\AddOns\\RCDiabloOrbs\\images\\ember_segment_"..texIndex..".tga")
		-- Use the health orb's class color
		segment:SetVertexColor(r, g, b, 1)
		segment:Hide()  -- Start hidden
		tracker.segments[i] = segment
	end
	
	-- Track previous power for sound trigger
	tracker.previousPower = 0
	
	-- Update function - Fill segments based on power
	tracker.UpdateSegments = function(self, currentPower)
		for i = 1, self.numSegments do
			if i <= currentPower then
				self.segments[i]:Show()
			else
				self.segments[i]:Hide()
			end
		end
		
		-- Play sound when reaching max stacks (and wasn't already at max)
		if currentPower >= self.numSegments and self.previousPower < self.numSegments then
			local soundIndex = RC32CharacterData.powerFrame.maxStackSound or 1
			local soundId = RC32_MaxStackSounds[soundIndex] and RC32_MaxStackSounds[soundIndex].id or 0
			if soundId > 0 then
				PlaySound(soundId, "Master")
			end
		end
		self.previousPower = currentPower
	end
	
	-- Update colors function (accepts optional r,g,b or uses class color)
	tracker.UpdateColors = function(self, r, g, b)
		local cr, cg, cb = r, g, b
		if not r then
			-- Use class color
			local currentClassNumber = getClassColor()
			local classColor = orbClassColors[currentClassNumber].health
			cr = classColor.r or 1
			cg = classColor.g or 1
			cb = classColor.b or 1
		end
		for i = 1, self.numSegments do
			self.segments[i]:SetVertexColor(cr, cg, cb, 1)
		end
	end
	
	-- Set rotation (in degrees, clockwise) - rotates entire tracker around the orb
	-- This rotates each texture by the same amount, causing the whole arc to spin around
	tracker.SetRotation = function(self, degrees)
		self.baseRotation = degrees
		-- WoW's SetRotation uses radians, positive = counter-clockwise
		-- So we negate to make positive degrees = clockwise
		for i = 1, self.numSegments do
			local radians = -math.rad(degrees + (self.offsets[i] or 0))
			self.segments[i]:SetRotation(radians)
			self.backdropSegments[i]:SetRotation(radians)
		end
	end
	tracker:SetRotation(0)
	
	tracker:Show()
	return tracker
end

-- Segmented power tracker monitor function
-- Class power as a whole number of segments. If the game hides it (Retail /
-- WoW Forever in combat), work it out from the readable percentage instead.
local function RC32_SegmentsFrom(value, powerType)
	if not RC32_Secret(value) then
		return tonumber(value) or 0
	end
	local segs = segmentedPowerTracker and segmentedPowerTracker.numSegments or 5
	local curve = CurveConstants and CurveConstants.ScaleTo100
	local pct = RC32_Percent(UnitPowerPercent, "player", powerType, false, curve)
	if not pct then return 0 end
	if not curve then pct = pct * 100 end
	return math.floor(pct / 100 * segs + 0.5)
end

function RC32MonitorSegmentedPowers(frame)
	if not RC32CharacterData.powerFrame or not RC32CharacterData.powerFrame.show then
		return
	end
	
	local powerType
	local numPower = 0
	
	if RC32className == "Warlock" then
		if RC32_IS_MOP then
			-- Each MoP Warlock spec has its own secondary resource. Detect by spec
			-- (reliable) with a max-power probe as fallback. NOTE: Demonic Fury is
			-- power type 15, not 11 -- the old probe used 11, which is why
			-- Affliction (Soul Shards) never resolved correctly.
			local spec = GetSpecialization and GetSpecialization()
			if spec == 1 then
				powerType = RC32_POWER_SOUL_SHARDS      -- Affliction
			elseif spec == 2 then
				powerType = RC32_POWER_DEMONIC_FURY     -- Demonology
			elseif spec == 3 then
				powerType = RC32_POWER_BURNING_EMBERS   -- Destruction
			elseif RC32_UnitPowerMax("player", RC32_POWER_BURNING_EMBERS) > 0 then
				powerType = RC32_POWER_BURNING_EMBERS
			elseif RC32_UnitPowerMax("player", RC32_POWER_DEMONIC_FURY) > 0 then
				powerType = RC32_POWER_DEMONIC_FURY
			else
				powerType = RC32_POWER_SOUL_SHARDS
			end
			numPower = RC32_UnitPower("player", powerType)
			-- Soul Shards are already 0-4. Burning Embers and Demonic Fury are
			-- stored on larger scales, so convert them to a 0..numSegments fill.
			if powerType == RC32_POWER_BURNING_EMBERS or powerType == RC32_POWER_DEMONIC_FURY then
				local maxPower = RC32_UnitPowerMax("player", powerType)
				local segs = segmentedPowerTracker.numSegments or 4
				if maxPower and maxPower > 0 then
					numPower = math.floor((numPower / maxPower) * segs + 0.5)
				end
			end
		elseif RC32_IS_CATA_OR_LATER then
			-- Cata, and Retail where every spec uses Soul Shards
			powerType = RC32_POWER_SOUL_SHARDS
			numPower = RC32_UnitPower("player", powerType)
		end
	elseif RC32className == "Paladin" then
		if RC32_IS_CATA_OR_LATER and RC32_POWER_HOLY_POWER then
			powerType = RC32_POWER_HOLY_POWER
			numPower = RC32_UnitPower("player", powerType)
		end
	elseif RC32className == "Monk" then
		if RC32_IS_MOP_OR_LATER and RC32_POWER_CHI then
			powerType = RC32_POWER_CHI
			numPower = RC32_UnitPower("player", powerType)
		end
	elseif RC32className == "Rogue" or RC32className == "Druid" then
		numPower = RC32_ComboPoints()
		segmentedPowerTracker:UpdateSegments(numPower)
		return
	elseif RC32className == "Priest" then
		if RC32_IS_CATA_OR_LATER then
			powerType = RC32_GetShadowOrbPower()
			numPower = RC32_UnitPower("player", powerType)
		end
	elseif RC32className == "Shaman" then
		if RC32_IS_MOP_OR_LATER then
			powerType = 11  -- Maelstrom
			numPower = RC32_UnitPower("player", powerType)
		end
	end
	
	segmentedPowerTracker:UpdateSegments(RC32_SegmentsFrom(numPower, powerType))
end

local function createPowerFrame(file,orb,name,offsetX,offsetY,height,width)
	local powerFrame = CreateFrame("Frame","RC32"..name,orb)
	powerFrame:SetFrameStrata("BACKGROUND")
	powerFrame:SetPoint("CENTER",offsetX,offsetY)
	powerFrame:SetHeight(height)
	powerFrame:SetWidth(width)
	
	--gradient backdrop
	powerFrame.backDrop = CreateFrame("Frame","RC32"..name.."Backdrop",powerFrame)
	powerFrame.backDrop:SetAllPoints(true)
	powerFrame.backDrop.backTexture = powerFrame.backDrop:CreateTexture(nil,"BACKGROUND")
	powerFrame.backDrop.backTexture:SetTexture(images.."d32_powerFrame_backdrop.tga")
	powerFrame.backDrop.backTexture:SetAllPoints(powerFrame)
	
	--shadowed frame, colorizable
	powerFrame.texture = powerFrame.backDrop:CreateTexture(nil,"OVERLAY")
	powerFrame.texture:SetTexture(file)
	local orbColor = RC32CharacterData and RC32CharacterData.healthOrb and RC32CharacterData.healthOrb.orbColor
	if orbColor then
		powerFrame.texture:SetVertexColor(orbColor.r or 1, orbColor.g or 1, orbColor.b or 1, orbColor.a or 1)
	else
		powerFrame.texture:SetVertexColor(1, 1, 1, 1)
	end
	powerFrame.texture:SetAllPoints(true)
	
	--fontholder frame for animations
	powerFrame.fontHolder = CreateFrame("Frame",nil,powerFrame)
	powerFrame.fontHolder:SetFrameStrata("LOW")
	powerFrame.fontHolder:SetAllPoints(true)
	
	--text
	powerFrame.text = powerFrame.fontHolder:CreateFontString(nil,"OVERLAY")
	local fontPath = (RC32CharacterData and RC32CharacterData.font) or "Fonts\\FRIZQT__.TTF"
	powerFrame.text:SetFont(fontPath,29,"THINOUTLINE")
	powerFrame.text:SetPoint("CENTER",0,1)
	if orbColor then
		powerFrame.text:SetTextColor(orbColor.r or 1, orbColor.g or 1, orbColor.b or 1, orbColor.a or 1)
	else
		powerFrame.text:SetTextColor(1, 1, 1, 1)
	end
	powerFrame.text:SetText("1")
	
	local animGroup = powerFrame.fontHolder:CreateAnimationGroup()
	powerFrame.fontHolder.animGroup = animGroup
	
	local anim1 = powerFrame.fontHolder.animGroup:CreateAnimation("Alpha")
	anim1:SetFromAlpha(1)
	anim1:SetToAlpha(0)
	anim1:SetOrder(1)
	anim1:SetDuration(.7)
	powerFrame.fontHolder.anim1 = anim1
	
	local anim2 = powerFrame.fontHolder.animGroup:CreateAnimation("Alpha")
	anim2:SetFromAlpha(0)
	anim2:SetToAlpha(1)
	anim2:SetOrder(2)
	anim2:SetDuration(.7)
	powerFrame.fontHolder.anim2 = anim2
	
	animGroup:SetLooping("REPEAT")
	
	
	--updates and wh
	powerFrame:SetScript("OnUpdate",RC32MonitorPowers)
	powerFrame:Show()
	
	return powerFrame
end


function checkPetFontPlacement()
	if RC32CharacterData.petOrb.showValue and RC32CharacterData.petOrb.showPercentage then
		petOrb.font3:SetPoint("CENTER",-20,-8)
		petOrb.font4:SetPoint("CENTER",20,-8)
		petOrb.font1:SetPoint("CENTER",-20,5)
		petOrb.font2:SetPoint("CENTER",20,5)
		petOrb.font3:SetFont(RC32CharacterData.font,9,"THINOUTLINE")
		petOrb.font4:SetFont(RC32CharacterData.font,9,"THINOUTLINE")
	elseif RC32CharacterData.petOrb.showValue and not RC32CharacterData.petOrb.showPercentage then
		petOrb.font3:SetPoint("CENTER",-20,0)
		petOrb.font4:SetPoint("CENTER",20,0)
		petOrb.font3:SetFont(RC32CharacterData.font,11 * petOrb:GetScale(),"THINOUTLINE")
		petOrb.font4:SetFont(RC32CharacterData.font,11 * petOrb:GetScale(),"THINOUTLINE")
	elseif not RC32CharacterData.petOrb.showValue and RC32CharacterData.petOrb.showPercentage then
		petOrb.font1:SetPoint("CENTER",-20,0)
		petOrb.font2:SetPoint("CENTER",20,0)
	end
end

function setOrbFontPlacement(orb,orbData)
	orb.font1:Show()
	orb.font2:Show()
	if orbData.font1.show and orbData.font2.show then
		orb.font1:SetFont(RC32CharacterData.font,28,"THINOUTLINE")
		orb.font2:SetFont(RC32CharacterData.font,16,"THINOUTLINE")
		orb.font1:SetPoint("CENTER",0,15)
		orb.font2:SetPoint("CENTER",0,-5)
	elseif orbData.font1.show and not orbData.font2.show then
		orb.font1:SetFont(RC32CharacterData.font,28,"THINOUTLINE")
		orb.font1:SetPoint("CENTER",0,0)
		orb.font2:Hide()
	elseif orbData.font2.show and not orbData.font1.show then
		orb.font2:SetFont(RC32CharacterData.font,25,"THINOUTLINE")
		orb.font2:SetPoint("CENTER",0,0)
		orb.font1:Hide()
	else
		orb.font1:Hide()
		orb.font2:Hide()
	end
end

function checkXMLOrbFontPlacement()
	xmlOrbDisplayFrame2.orb.font1:Show()
	xmlOrbDisplayFrame2.orb.font2:Show()
	if RC32OrbPercentageCheckBox:GetChecked() and RC32OrbValueCheckBox:GetChecked() then
		xmlOrbDisplayFrame2.orb.font1:SetFont(RC32CharacterData.font,28,"THINOUTLINE")
		xmlOrbDisplayFrame2.orb.font2:SetFont(RC32CharacterData.font,16,"THINOUTLINE")
		xmlOrbDisplayFrame2.orb.font1:SetPoint("CENTER",0,15)
		xmlOrbDisplayFrame2.orb.font2:SetPoint("CENTER",0,-5)
	elseif RC32OrbPercentageCheckBox:GetChecked() and not RC32OrbValueCheckBox:GetChecked() then
		xmlOrbDisplayFrame2.orb.font1:SetFont(RC32CharacterData.font,32,"THINOUTLINE")
		xmlOrbDisplayFrame2.orb.font1:SetPoint("CENTER",0,0)
		xmlOrbDisplayFrame2.orb.font2:Hide()
	elseif RC32OrbValueCheckBox:GetChecked() and not RC32OrbPercentageCheckBox:GetChecked() then
		xmlOrbDisplayFrame2.orb.font2:SetFont(RC32CharacterData.font,32,"THINOUTLINE")
		xmlOrbDisplayFrame2.orb.font2:SetPoint("CENTER",0,0)
		xmlOrbDisplayFrame2.orb.font1:Hide()
	else
		xmlOrbDisplayFrame2.orb.font1:Hide()
		xmlOrbDisplayFrame2.orb.font2:Hide()
	end
end

function resetXMLTextBoxes()
	RC32OrbPercentageCheckBox:SetChecked(CommitButton.orbData.font1.show)
	RC32OrbValueCheckBox:SetChecked(CommitButton.orbData.font2.show)
end

local function checkDefaultsFromMemory()
	if not RC32CharacterData.healthOrb then RC32CharacterData.healthOrb = defaultsTable.healthOrb end
	if not RC32CharacterData.healthOrb.textures then RC32CharacterData.healthOrb.textures = defaultTextures.healthOrb end
	if not RC32CharacterData.healthOrb.textures.fill then RC32CharacterData.healthOrb.textures.fill = defaultTextures.healthOrb.fill end
	if not RC32CharacterData.healthOrb.textures.rotation then RC32CharacterData.healthOrb.textures.rotation = defaultTextures.healthOrb.rotation end
	if RC32CharacterData.healthOrb.font1.show == nil then RC32CharacterData.healthOrb.font1.show = defaultsTable.healthOrb.font1.show end
	if RC32CharacterData.healthOrb.font2.show == nil then RC32CharacterData.healthOrb.font2.show = defaultsTable.healthOrb.font2.show end
	if RC32CharacterData.healthOrb.show == nil then RC32CharacterData.healthOrb.show = defaultsTable.healthOrb.show end
	if not RC32CharacterData.healthOrb.formatting then RC32CharacterData.healthOrb.formatting = defaultsTable.healthOrb.formatting end
	if not RC32CharacterData.manaOrb then RC32CharacterData.manaOrb = defaultsTable.manaOrb end
	if not RC32CharacterData.manaOrb.textures then RC32CharacterData.manaOrb.textures = defaultTextures.manaOrb end
	if not RC32CharacterData.manaOrb.textures.fill then RC32CharacterData.manaOrb.textures.fill = defaultTextures.manaOrb.fill end
	if not RC32CharacterData.manaOrb.textures.rotation then RC32CharacterData.manaOrb.textures.rotation = defaultTextures.manaOrb.rotation end
	if RC32CharacterData.manaOrb.font1.show == nil then RC32CharacterData.manaOrb.font1.show = defaultsTable.manaOrb.font1.show end
	if RC32CharacterData.manaOrb.font2.show == nil then RC32CharacterData.manaOrb.font2.show = defaultsTable.manaOrb.font2.show end
	if RC32CharacterData.manaOrb.show == nil then RC32CharacterData.manaOrb.show = defaultsTable.manaOrb.show end
	if not RC32CharacterData.manaOrb.formatting then RC32CharacterData.manaOrb.formatting = defaultsTable.manaOrb.formatting end
	if not RC32CharacterData.druidColors then RC32CharacterData.druidColors = defaultsTable.druidColors end
	if not RC32CharacterData.combat then RC32CharacterData.combat = defaultsTable.combat end
	if not RC32CharacterData.combat.galaxy then RC32CharacterData.combat.galaxy = defaultsTable.combat.galaxy end
	if not RC32CharacterData.values then RC32CharacterData.values = defaultsTable.values  end
	if not RC32CharacterData.artwork then RC32CharacterData.artwork = defaultsTable.artwork end
	if not RC32CharacterData.font then RC32CharacterData.font = defaultsTable.font end
	if not RC32CharacterData.petOrb then RC32CharacterData.petOrb = defaultsTable.petOrb end
	if not RC32CharacterData.petOrb.scale then RC32CharacterData.petOrb.scale = defaultsTable.petOrb.scale end
	if RC32CharacterData.petWarningEnabled == nil then
		-- Auto-enable for classes that always have a permanent pet
		local cls = RC32className
		if cls == "Hunter" or cls == "Warlock" then
			RC32CharacterData.petWarningEnabled = true
		else
			RC32CharacterData.petWarningEnabled = false
		end
	end
	-- One-time migration: reset DK pet warning to off (was auto-true in older versions)
	if not RC32CharacterData.petWarningMigrated then
		RC32CharacterData.petWarningMigrated = true
		local cls = RC32className
		if cls == "Deathknight" or cls == "Death Knight" or cls == "DEATHKNIGHT" then
			RC32CharacterData.petWarningEnabled = false
		end
	end
	if RC32CharacterData.dotTrackerEnabled == nil then RC32CharacterData.dotTrackerEnabled = true end
	if not RC32CharacterData.powerFrame then RC32CharacterData.powerFrame = defaultsTable.powerFrame end
	if RC32CharacterData.powerFrame.maxStackSound == nil then RC32CharacterData.powerFrame.maxStackSound = defaultsTable.powerFrame.maxStackSound end
	if not RC32CharacterData.defaultPlayerFrame then RC32CharacterData.defaultPlayerFrame = defaultsTable.defaultPlayerFrame end
	if not RC32CharacterData.diseaseTracker then RC32CharacterData.diseaseTracker = { scale = 1.0 } end
	if not RC32CharacterData.dotTracker then RC32CharacterData.dotTracker = { scale = 1.0 } end
	-- Migrate old diseaseTracker positions to dotTracker
	if RC32CharacterData.diseaseTracker then
		local dt = RC32CharacterData.diseaseTracker
		if dt.diseaseFF and not RC32CharacterData.dotTracker.dot_FrostFever then
			RC32CharacterData.dotTracker.dot_FrostFever = dt.diseaseFF
		end
		if dt.diseaseBP and not RC32CharacterData.dotTracker.dot_BloodPlague then
			RC32CharacterData.dotTracker.dot_BloodPlague = dt.diseaseBP
		end
		if dt.scale and RC32CharacterData.dotTracker.scale == 1.0 then
			RC32CharacterData.dotTracker.scale = dt.scale
		end
	end
	
	-- Validate/repair color tables (fix any missing r, g, b, a components)
	local function validateColorTable(colorTable, defaultColor)
		if not colorTable then return defaultColor end
		colorTable.r = colorTable.r or (defaultColor and defaultColor.r) or 1
		colorTable.g = colorTable.g or (defaultColor and defaultColor.g) or 1
		colorTable.b = colorTable.b or (defaultColor and defaultColor.b) or 1
		colorTable.a = colorTable.a or (defaultColor and defaultColor.a) or 1
		return colorTable
	end
	
	-- Repair health orb colors
	RC32CharacterData.healthOrb.orbColor = validateColorTable(RC32CharacterData.healthOrb.orbColor, defaultsTable.healthOrb.orbColor)
	RC32CharacterData.healthOrb.galaxy = validateColorTable(RC32CharacterData.healthOrb.galaxy, defaultsTable.healthOrb.galaxy)
	RC32CharacterData.healthOrb.font1 = validateColorTable(RC32CharacterData.healthOrb.font1, defaultsTable.healthOrb.font1)
	RC32CharacterData.healthOrb.font2 = validateColorTable(RC32CharacterData.healthOrb.font2, defaultsTable.healthOrb.font2)
	
	-- Repair mana orb colors
	RC32CharacterData.manaOrb.orbColor = validateColorTable(RC32CharacterData.manaOrb.orbColor, defaultsTable.manaOrb.orbColor)
	RC32CharacterData.manaOrb.galaxy = validateColorTable(RC32CharacterData.manaOrb.galaxy, defaultsTable.manaOrb.galaxy)
	RC32CharacterData.manaOrb.font1 = validateColorTable(RC32CharacterData.manaOrb.font1, defaultsTable.manaOrb.font1)
	RC32CharacterData.manaOrb.font2 = validateColorTable(RC32CharacterData.manaOrb.font2, defaultsTable.manaOrb.font2)
	
	-- Repair combat colors
	if RC32CharacterData.combat then
		RC32CharacterData.combat.orbColor = validateColorTable(RC32CharacterData.combat.orbColor, defaultsTable.combat.orbColor)
		RC32CharacterData.combat.galaxy = validateColorTable(RC32CharacterData.combat.galaxy, defaultsTable.combat.galaxy)
		RC32CharacterData.combat.font1 = validateColorTable(RC32CharacterData.combat.font1, defaultsTable.combat.font1)
		RC32CharacterData.combat.font2 = validateColorTable(RC32CharacterData.combat.font2, defaultsTable.combat.font2)
	end
	
	-- Initialize account-wide data for power tracker rotation
	if not RC32AccountData then RC32AccountData = {} end
	if RC32AccountData.powerTrackerRotation == nil then RC32AccountData.powerTrackerRotation = 270 end
	if RC32AccountData.powerTrackerScale == nil then RC32AccountData.powerTrackerScale = 100 end
	
	
	if TruncatedValuesCheckButton then TruncatedValuesCheckButton:SetChecked(RC32CharacterData.values.formatted) end
	if ShowArtworkCheckButton then ShowArtworkCheckButton:SetChecked(RC32CharacterData.artwork.show) end
	if ShowHealthOrbCheckButton then ShowHealthOrbCheckButton:SetChecked(RC32CharacterData.healthOrb.show) end
	if ShowManaOrbCheckButton then ShowManaOrbCheckButton:SetChecked(RC32CharacterData.manaOrb.show) end
	if UsePetOrbCheckButton then UsePetOrbCheckButton:SetChecked(RC32CharacterData.petOrb.enabled) end
	if TrackCombatCheckButton then TrackCombatCheckButton:SetChecked(RC32CharacterData.combat.enabled) end
	if ShowPetOrbPercentagesCheckButton then ShowPetOrbPercentagesCheckButton:SetChecked(RC32CharacterData.petOrb.showPercentage) end
	if ShowPetOrbValuesCheckButton then ShowPetOrbValuesCheckButton:SetChecked(RC32CharacterData.petOrb.showValue) end
	if UsePowerTrackerCheckButton then UsePowerTrackerCheckButton:SetChecked(RC32CharacterData.powerFrame.show) end
	if ShowBlizzPlayerFrameCheckButton then ShowBlizzPlayerFrameCheckButton:SetChecked(RC32CharacterData.defaultPlayerFrame.show) end
	if ShowPetWarningCheckButton then ShowPetWarningCheckButton:SetChecked(RC32CharacterData.petWarningEnabled ~= false) end
	if ShowDotTrackerCheckButton then ShowDotTrackerCheckButton:SetChecked(RC32CharacterData.dotTrackerEnabled ~= false) end
	if AnimateOrbValuesCheckButton then AnimateOrbValuesCheckButton:SetChecked(RC32CharacterData.smoothing ~= false) end
		
	if not RC32CharacterData.petOrb.showValue then
		petOrb.font3:Hide()
		petOrb.font4:Hide()
	end
	if not RC32CharacterData.petOrb.showPercentage then
		petOrb.font1:Hide()
		petOrb.font2:Hide()
	end
	checkPetFontPlacement()
	
	if not RC32CharacterData.petOrb.enabled then
	 UnregisterUnitWatch(petOrb) 
	 petOrb:Hide()
	end
	if not RC32CharacterData.artwork.show then
		angelFrame:Hide()
		demonFrame:Hide()
	end
	
	-- Handle health orb visibility
	if not RC32CharacterData.healthOrb.show then
		healthOrb:SetScript("OnUpdate", nil)
		healthOrb:Hide()
		demonFrame:Hide()
		if segmentedPowerTracker then
			segmentedPowerTracker:SetScript("OnUpdate", nil)
			segmentedPowerTracker:Hide()
		end
	end
	
	-- Handle mana orb visibility
	if not RC32CharacterData.manaOrb.show then
		manaOrb:SetScript("OnUpdate", nil)
		manaOrb:Hide()
		angelFrame:Hide()
	end
	
	-- Power tracker: the number box or the segments, whichever is chosen
	RC32_ApplyPowerStyle()
end

-- Helper function to safely get color values with fallbacks
local function safeColor(colorTable, defaultR, defaultG, defaultB, defaultA)
	if not colorTable then return defaultR or 1, defaultG or 1, defaultB or 1, defaultA or 1 end
	return colorTable.r or defaultR or 1, colorTable.g or defaultG or 1, colorTable.b or defaultB or 1, colorTable.a or defaultA or 1
end

-- Functions to toggle health and mana orb visibility
function RC32_ToggleHealthOrb(show)
	RC32CharacterData.healthOrb.show = show
	if show then
		healthOrb:SetScript("OnUpdate", monitorHealth)
		healthOrb:Show()
		-- Show demon artwork if artwork is enabled
		if RC32CharacterData.artwork.show then
			demonFrame:Show()
		end
		-- Show power tracker if enabled
		if segmentedPowerTracker and RC32CharacterData.powerFrame.show then
			segmentedPowerTracker:SetScript("OnUpdate", RC32MonitorSegmentedPowers)
			segmentedPowerTracker:Show()
		end
	else
		healthOrb:SetScript("OnUpdate", nil)
		healthOrb:Hide()
		demonFrame:Hide()
		-- Hide power tracker when health orb is hidden
		if segmentedPowerTracker then
			segmentedPowerTracker:SetScript("OnUpdate", nil)
			segmentedPowerTracker:Hide()
		end
	end
	RC32_ApplyPowerStyle()
end

function RC32_ToggleManaOrb(show)
	RC32CharacterData.manaOrb.show = show
	if show then
		manaOrb:SetScript("OnUpdate", monitorPower)
		manaOrb:Show()
		-- Show angel artwork if artwork is enabled
		if RC32CharacterData.artwork.show then
			angelFrame:Show()
		end
	else
		manaOrb:SetScript("OnUpdate", nil)
		manaOrb:Hide()
		angelFrame:Hide()
	end
end

local function updateColorsFromMemory()
	--health orb fill, galaxy and font colors - USE SAVED COLORS
	local r,g,b,a = safeColor(RC32CharacterData.healthOrb.orbColor)
	healthOrb.filling:SetVertexColor(r,g,b,1)
	r,g,b,a = safeColor(RC32CharacterData.healthOrb.galaxy)
	healthOrb.galaxy1.texture:SetVertexColor(r,g,b,1)
	healthOrb.galaxy2.texture:SetVertexColor(r,g,b,1)
	healthOrb.galaxy3.texture:SetVertexColor(r,g,b,1)
	r,g,b,a = safeColor(RC32CharacterData.healthOrb.font1)
	healthOrb.font1:SetTextColor(r,g,b,a)
	r,g,b,a = safeColor(RC32CharacterData.healthOrb.font2)
	healthOrb.font2:SetTextColor(r,g,b,a)
	safeSetScale(healthOrb, RC32CharacterData.healthOrb.scale or 1)

	--mana orb fill, galaxy and font colors
	r,g,b,a = safeColor(RC32CharacterData.manaOrb.orbColor)
	manaOrb.filling:SetVertexColor(r,g,b,1)
	r,g,b,a = safeColor(RC32CharacterData.manaOrb.galaxy)
	manaOrb.galaxy1.texture:SetVertexColor(r,g,b,1)
	manaOrb.galaxy2.texture:SetVertexColor(r,g,b,1)
	manaOrb.galaxy3.texture:SetVertexColor(r,g,b,1)
	r,g,b,a = safeColor(RC32CharacterData.manaOrb.font1)
	manaOrb.font1:SetTextColor(r,g,b,a)
	r,g,b,a = safeColor(RC32CharacterData.manaOrb.font2)
	manaOrb.font2:SetTextColor(r,g,b,a)
	safeSetScale(manaOrb, RC32CharacterData.manaOrb.scale or 1)
	
	local pr, pg, pb, pa = healthOrb.filling:GetVertexColor()
	petOrb.filling1:SetVertexColor(pr or 1, pg or 1, pb or 1, 1)
	pr, pg, pb, pa = manaOrb.filling:GetVertexColor()
	petOrb.filling2:SetVertexColor(pr or 1, pg or 1, pb or 1, 1)
	petOrb.font1:SetTextColor(healthOrb.font1:GetTextColor())
	petOrb.font2:SetTextColor(manaOrb.font1:GetTextColor())
	petOrb.font3:SetTextColor(healthOrb.font2:GetTextColor())
	petOrb.font4:SetTextColor(manaOrb.font2:GetTextColor())
	safeSetScale(petOrb, RC32CharacterData.petOrb.scale)
	
	-- Update power tracker to class color and apply saved settings
	if segmentedPowerTracker then
		segmentedPowerTracker:UpdateColors()
		-- Apply saved rotation from account-wide data
		local savedRotation = RC32AccountData and RC32AccountData.powerTrackerRotation or 270
		segmentedPowerTracker:SetRotation(savedRotation)
		-- Apply saved scale from account-wide data
		local savedScale = RC32AccountData and RC32AccountData.powerTrackerScale or 75
		safeSetScale(segmentedPowerTracker, savedScale / 100)
	end
	if powerFrame then
		-- the number box: Mistra's size unless a scale was chosen, and its saved place
		local boxScale = RC32AccountData and RC32AccountData.powerTrackerScale or 100
		powerFrame:SetScale(boxScale / 100)
		RC32_PlaceNumberBox()
	end
	
	-- Initialize scale sliders with saved values (inverted for vertical sliders)
	if RC32HealthScaleSlider then
		RC32HealthScaleSlider:SetValue(225 - (RC32CharacterData.healthOrb.scale) * 100)
		if RC32HealthScaleValue then
			RC32HealthScaleValue:SetText(math.floor((RC32CharacterData.healthOrb.scale) * 100) .. "%")
		end
	end
	if RC32ManaScaleSlider then
		RC32ManaScaleSlider:SetValue(225 - (RC32CharacterData.manaOrb.scale) * 100)
		if RC32ManaScaleValue then
			RC32ManaScaleValue:SetText(math.floor((RC32CharacterData.manaOrb.scale) * 100) .. "%")
		end
	end
	if RC32PetScaleSlider then
		RC32PetScaleSlider:SetValue(225 - (RC32CharacterData.petOrb.scale) * 100)
		if RC32PetScaleValue then
			RC32PetScaleValue:SetText(math.floor((RC32CharacterData.petOrb.scale) * 100) .. "%")
		end
	end
	-- Initialize power tracker rotation slider (convert from actual rotation to slider value)
	if RC32PowerTrackerRotationSlider then
		local savedRotation = RC32AccountData and RC32AccountData.powerTrackerRotation or 270
		-- Convert rotation back to slider value: slider = rotation - 270 (wrapped)
		local sliderVal = savedRotation - 270
		if sliderVal < 0 then sliderVal = sliderVal + 360 end
		RC32PowerTrackerRotationSlider:SetValue(sliderVal)
		if RC32RotateValue then
			RC32RotateValue:SetText(sliderVal .. "°")
		end
	end
	-- Initialize power tracker scale slider
	if RC32PowerTrackerScaleSlider then
		local savedScale = RC32AccountData and RC32AccountData.powerTrackerScale or 100
		RC32PowerTrackerScaleSlider:SetValue(225 - savedScale)
		if RC32PowerTrackerScaleValue then
			RC32PowerTrackerScaleValue:SetText(savedScale .. "%")
		end
	end

	setOrbFontPlacement(healthOrb,RC32CharacterData.healthOrb)
	setOrbFontPlacement(manaOrb,RC32CharacterData.manaOrb)
end

function RC32UpdateOrbColor(orb,orbColor,galaxyColor,font1Color,font2Color)
	local r, g, b, a = safeColor(orbColor)
	orb.filling:SetVertexColor(r, g, b, 1) -- Always full alpha on filling
	r, g, b, a = safeColor(galaxyColor)
	orb.galaxy1.texture:SetVertexColor(r, g, b, 1) -- Always full alpha on galaxy
	orb.galaxy2.texture:SetVertexColor(r, g, b, 1)
	orb.galaxy3.texture:SetVertexColor(r, g, b, 1)
	r, g, b, a = safeColor(font1Color)
	orb.font1:SetTextColor(r, g, b, a)
	r, g, b, a = safeColor(font2Color)
	orb.font2:SetTextColor(r, g, b, a)
end 

local function TryNewColors(restore)
	local r, g, b, a
	
	if restore then
		r, g, b, a = unpack(restore)
	else
		r, g, b = ColorPickerFrame:GetColorRGB()
		-- Handle opacity - newer API uses GetColorAlpha() which returns actual alpha (not inverted)
		if ColorPickerFrame.GetColorAlpha then
			a = ColorPickerFrame:GetColorAlpha()
		elseif OpacitySliderFrame and OpacitySliderFrame:IsShown() then
			a = 1 - OpacitySliderFrame:GetValue() -- Invert because old slider is inverted
		else
			a = ColorPickerFrame.currentAlpha or 1
		end
	end
	
	-- Ensure we have valid values
	r = r or 1
	g = g or 1
	b = b or 1
	a = a or 1

	if ColorPickerFrame.elementToChange == "Filling" then
		xmlOrbDisplayFrame2.orb.filling:SetVertexColor(r,g,b,1)
	elseif ColorPickerFrame.elementToChange == "Swirl" then
		xmlOrbDisplayFrame2.orb.galaxy1.texture:SetVertexColor(r,g,b,1)
		xmlOrbDisplayFrame2.orb.galaxy2.texture:SetVertexColor(r,g,b,1)
		xmlOrbDisplayFrame2.orb.galaxy3.texture:SetVertexColor(r,g,b,1)
	elseif ColorPickerFrame.elementToChange == "Font1" then
		xmlOrbDisplayFrame2.orb.font1:SetTextColor(r,g,b,a)
	elseif ColorPickerFrame.elementToChange == "Font2" then
		xmlOrbDisplayFrame2.orb.font2:SetTextColor(r,g,b,a) 
	end
end

function TryNewTextures(fillTexture,swirlTexture)
	if fillTexture then
		xmlOrbDisplayFrame2.orb.filling:SetTexture(fillTexture)
	end
	if swirlTexture then
		xmlOrbDisplayFrame2.orb.galaxy1.texture:SetTexture(swirlTexture.."1.tga")
		xmlOrbDisplayFrame2.orb.galaxy2.texture:SetTexture(swirlTexture.."2.tga")
		xmlOrbDisplayFrame2.orb.galaxy3.texture:SetTexture(swirlTexture.."3.tga")
	end
end

local function checkShapeShiftInfo()
		-- Which form: go by the resource in use (rage = bear, energy = cat). The
		-- form's slot number depends on which forms the druid has learned so far
		-- (no Aquatic Form yet and Cat Form is slot 2, not 3), so it can't be trusted.
		local druidFormTable = RC32CharacterData.manaOrb
		local resource = RC32_PlayerPowerType()
		if resource == 1 then
			druidFormTable = RC32CharacterData.druidColors.bear
		elseif resource == 3 then
			druidFormTable = RC32CharacterData.druidColors.cat
		end
		-- start the fill from the new resource's level, not the old one's
		local okP, level
		if resource then okP, level = pcall(UnitPower, "player", resource) else okP, level = pcall(UnitPower, "player") end
		previousPowerValue = RC32_Readable(okP and level or nil, 0)
		RC32UpdateOrbColor(manaOrb,druidFormTable.orbColor,druidFormTable.galaxy,druidFormTable.font1,druidFormTable.font2)
end

RC32_OnPlayerPowerType = function()
	if RC32className == "Druid" and RC32CharacterData and RC32CharacterData.druidColors then checkShapeShiftInfo() end
end

-- Border Color Functions
function RC32_SetBorderColor(r, g, b)
	-- Try multiple ways to access the border texture
	local border = _G["RC32GUIBorder"]
	if border and border.SetVertexColor then
		border:SetVertexColor(r, g, b)
	end
end

local function UpdateOrbTextures()
	-- Ensure textures exist with fallback defaults
	local healthFill = (RC32CharacterData.healthOrb.textures and RC32CharacterData.healthOrb.textures.fill) or defaultTextures.healthOrb.fill
	local healthRotation = (RC32CharacterData.healthOrb.textures and RC32CharacterData.healthOrb.textures.rotation) or defaultTextures.healthOrb.rotation
	local manaFill = (RC32CharacterData.manaOrb.textures and RC32CharacterData.manaOrb.textures.fill) or defaultTextures.manaOrb.fill
	local manaRotation = (RC32CharacterData.manaOrb.textures and RC32CharacterData.manaOrb.textures.rotation) or defaultTextures.manaOrb.rotation
	
	healthOrb.filling:SetTexture(images..healthFill)
	healthOrb.galaxy1.texture:SetTexture(images..healthRotation.."1.tga")
	healthOrb.galaxy2.texture:SetTexture(images..healthRotation.."2.tga")
	healthOrb.galaxy3.texture:SetTexture(images..healthRotation.."3.tga")
	
	manaOrb.filling:SetTexture(images..manaFill)
	manaOrb.galaxy1.texture:SetTexture(images..manaRotation.."1.tga")
	manaOrb.galaxy2.texture:SetTexture(images..manaRotation.."2.tga")
	manaOrb.galaxy3.texture:SetTexture(images..manaRotation.."3.tga")
end

function shouldEnabledCheckboxBeChecked()
	if CommitButton and RC32OrbEnabledCheckbox then
		RC32OrbEnabledCheckbox:SetChecked(CommitButton.orbData.enabled)
	end
end

function RC32ApplyChanges()
	local activeElement = CommitButton.activeElement
	local r,g,b,a = xmlOrbDisplayFrame2.orb.filling:GetVertexColor()
	local fillColors = {r=0,g=0,b=0,a=0}
	fillColors.r, fillColors.g, fillColors.b, fillColors.a = r,g,b,a
	activeElement.orbColor.r, activeElement.orbColor.g, activeElement.orbColor.b, activeElement.orbColor.a = r,g,b,a

	local galaxyColors = {r=0,g=0,b=0,a=0}
	r,g,b,a = xmlOrbDisplayFrame2.orb.galaxy1.texture:GetVertexColor()
	galaxyColors.r, galaxyColors.g, galaxyColors.b, galaxyColors.a = r,g,b,a
	activeElement.galaxy.r, activeElement.galaxy.g, activeElement.galaxy.b, activeElement.galaxy.a = r,g,b,a
	
	local font1Color = {r=0,g=0,b=0,a=0}
	r,g,b,a = xmlOrbDisplayFrame2.orb.font1:GetTextColor()
	font1Color.r,font1Color.g,font1Color.b,font1Color.a = r,g,b,a
	activeElement.font1.r, activeElement.font1.g, activeElement.font1.b, activeElement.font1.a = r,g,b,a
	
	local font2Color = {r=0,g=0,b=0,a=0}
	r,g,b,a = xmlOrbDisplayFrame2.orb.font2:GetTextColor()
	font2Color.r,font2Color.g,font2Color.b,font2Color.a = r,g,b,a
	activeElement.font2.r, activeElement.font2.g, activeElement.font2.b, activeElement.font2.a = r,g,b,a
	
	-- Update the actual orb being edited with its saved colors
	RC32UpdateOrbColor(CommitButton.orb, activeElement.orbColor, activeElement.galaxy, activeElement.font1, activeElement.font2)
	
	-- Use stored texture indices from dropdown selections
	if RC32SelectedFillIndex ~= nil then
		CommitButton.textureElement.fill = RC32FillTextureNames[RC32SelectedFillIndex]
	end
	if RC32SelectedRotationIndex ~= nil then
		CommitButton.textureElement.rotation = RC32RotationTextureNames[RC32SelectedRotationIndex]
	end
	UpdateOrbTextures()

	if RC32OrbPercentageCheckBox:GetChecked() then
		CommitButton.orbData.font1.show = true
	else
		CommitButton.orbData.font1.show = false
	end

	if RC32OrbValueCheckBox:GetChecked() then
		CommitButton.orbData.font2.show = true
	else
		CommitButton.orbData.font2.show = false
	end

	setOrbFontPlacement(CommitButton.orb,CommitButton.orbData)
	
	--set pet fill colors to that of the fill colors of the health/mana orbs
	local pr, pg, pb, pa = healthOrb.filling:GetVertexColor()
	petOrb.filling1:SetVertexColor(pr or 1, pg or 1, pb or 1, 1)
	pr, pg, pb, pa = manaOrb.filling:GetVertexColor()
	petOrb.filling2:SetVertexColor(pr or 1, pg or 1, pb or 1, 1)
	petOrb.font1:SetTextColor(healthOrb.font1:GetTextColor())
	petOrb.font2:SetTextColor(manaOrb.font1:GetTextColor())
	petOrb.font3:SetTextColor(healthOrb.font2:GetTextColor())
	petOrb.font4:SetTextColor(manaOrb.font2:GetTextColor())
end

function RC32ColorPicker(xmlElement)
	local r,g,b,a
	if xmlElement == "Filling" then
		r,g,b,a = xmlOrbDisplayFrame2.orb.filling:GetVertexColor()
	elseif xmlElement == "Swirl" then
		r,g,b,a = xmlOrbDisplayFrame2.orb.galaxy1.texture:GetVertexColor()
	elseif xmlElement == "Font1" then
		r,g,b,a = xmlOrbDisplayFrame2.orb.font1:GetTextColor()
	elseif xmlElement == "Font2" then
		r,g,b,a = xmlOrbDisplayFrame2.orb.font2:GetTextColor()
	end
	
	-- Store which element we're changing
	ColorPickerFrame.elementToChange = xmlElement
	ColorPickerFrame.previousValues = {r, g, b, a}
	ColorPickerFrame.currentAlpha = a
	
	-- Use the modern ColorPickerFrame API (MoP Remix and later)
	if ColorPickerFrame.SetupColorPickerAndShow then
		local info = {
			swatchFunc = function() TryNewColors() end,
			opacityFunc = function() TryNewColors() end,
			cancelFunc = function() TryNewColors(ColorPickerFrame.previousValues) end,
			r = r,
			g = g,
			b = b,
			opacity = a and (1 - a) or 0, -- Invert for slider (0 = opaque, 1 = transparent)
			hasOpacity = true,
		}
		ColorPickerFrame:SetupColorPickerAndShow(info)
	else
		-- Fallback for older API
		ColorPickerFrame.func = TryNewColors
		ColorPickerFrame.opacityFunc = TryNewColors
		ColorPickerFrame.cancelFunc = function() TryNewColors(ColorPickerFrame.previousValues) end
		ColorPickerFrame:SetColorRGB(r, g, b)
		ColorPickerFrame.hasOpacity = true
		ColorPickerFrame.opacity = a and (1 - a) or 0
		ColorPickerFrame:Show()
	end
	
	makeFrameMovable(ColorPickerFrame, "RightButton")
	ColorPickerFrame:EnableKeyboard(false)
end

function RC32ResetToClassColors()
	-- Get the class colors based on which orb is being edited
	local classColor
	local isHealthOrb = (CommitButton.orb == healthOrb)
	
	if isHealthOrb then
		classColor = orbClassColors[charClassNumber].health
	else
		classColor = orbClassColors[charClassNumber].mana
	end
	
	-- Update the preview orb with class colors
	xmlOrbDisplayFrame2.orb.filling:SetVertexColor(classColor.r, classColor.g, classColor.b, classColor.a)
	xmlOrbDisplayFrame2.orb.galaxy1.texture:SetVertexColor(classColor.r, classColor.g, classColor.b, classColor.a)
	xmlOrbDisplayFrame2.orb.galaxy2.texture:SetVertexColor(classColor.r, classColor.g, classColor.b, classColor.a)
	xmlOrbDisplayFrame2.orb.galaxy3.texture:SetVertexColor(classColor.r, classColor.g, classColor.b, classColor.a)
	xmlOrbDisplayFrame2.orb.font1:SetTextColor(1, 1, 1, 1)
	xmlOrbDisplayFrame2.orb.font2:SetTextColor(1, 1, 1, 1)
end

function UpdateXMLTextures(orb)
	xmlOrbDisplayFrame2.orb.filling:SetTexture(orb.filling:GetTexture())
	xmlOrbDisplayFrame2.orb.galaxy1.texture:SetTexture(orb.galaxy1.texture:GetTexture())
	xmlOrbDisplayFrame2.orb.galaxy2.texture:SetTexture(orb.galaxy2.texture:GetTexture())
	xmlOrbDisplayFrame2.orb.galaxy3.texture:SetTexture(orb.galaxy3.texture:GetTexture())
	
	-- Reset selected texture indices when opening config
	RC32SelectedFillIndex = nil
	RC32SelectedRotationIndex = nil
	
	UIDropDownMenu_SetText(FillTexturesDropDown,"Choose one...")
	UIDropDownMenu_SetText(RotationTexturesDropDown,"Choose one...")
end

function UpdateXMLColors(orbColor,galaxyColor,font1,font2)
	xmlOrbDisplayFrame2.orb.filling:SetVertexColor(orbColor.r,orbColor.g,orbColor.b,orbColor.a)
	xmlOrbDisplayFrame2.orb.galaxy1.texture:SetVertexColor(galaxyColor.r,galaxyColor.g,galaxyColor.b,galaxyColor.a)
	xmlOrbDisplayFrame2.orb.galaxy2.texture:SetVertexColor(galaxyColor.r,galaxyColor.g,galaxyColor.b,galaxyColor.a)
	xmlOrbDisplayFrame2.orb.galaxy3.texture:SetVertexColor(galaxyColor.r,galaxyColor.g,galaxyColor.b,galaxyColor.a)
	xmlOrbDisplayFrame2.orb.font1:SetTextColor(font1.r,font1.g,font1.b,font1.a)
	xmlOrbDisplayFrame2.orb.font2:SetTextColor(font2.r,font2.g,font2.b,font2.a)
end

function UpdateXMLText(orb)
	xmlOrbDisplayFrame2.orb.font1:SetText(orb.font1:GetText())
	xmlOrbDisplayFrame2.orb.font2:SetText(orb.font2:GetText())
end

function FillXMLTemplate(frame)
	frame.orb = CreateXMLOrb(xmlOrbDisplayFrame2,"RC32_XMLOrb",150,defaultTextures.healthOrb.fill,defaultTextures.healthOrb.rotation)
	frame.orb.galaxy1.texture:SetAlpha(0.5)
	frame.orb.galaxy2.texture:SetAlpha(0.5)
	frame.orb.galaxy3.texture:SetAlpha(0.5)
	frame:SetScale(1.5)
end

------Health Orb Options Dropdown Stuff------
function CheckHealthOrbOptionValuesAgainstUIState()
	local selectedId = UIDropDownMenu_GetSelectedID(HealthOrbOptionsDropDown);
	if selectedId == 2 then
		CommitButton.activeElement = RC32CharacterData.combat
	elseif selectedId == 1 then
		CommitButton.activeElement = RC32CharacterData.healthOrb
		CommitButton.newActiveElement = RC32CharacterData.healthOrb
	end

	UpdateXMLColors(
		CommitButton.activeElement.orbColor,
		CommitButton.activeElement.galaxy,
		CommitButton.activeElement.font1,
		CommitButton.activeElement.font2)
end

function InitializeHealthOrbOptionsDropDown()
	CommitButton.activeElement = RC32CharacterData.healthOrb
	local fillOptions = {
	"Default",
	"Combat"
	}

	function HealthOrbOptionsDropDown:OnClick(value)
		UIDropDownMenu_SetSelectedID(HealthOrbOptionsDropDown,self:GetID())
		CheckHealthOrbOptionValuesAgainstUIState();
	end

	local function initMen(self, level)
		local stuff = UIDropDownMenu_CreateInfo()
		for k,v in pairs(fillOptions) do
		stuff = {}
		stuff.text = v
		stuff.value = v
		stuff.func = HealthOrbOptionsDropDown.OnClick
		UIDropDownMenu_AddButton(stuff, level)
		end
	end
	UIDropDownMenu_Initialize(HealthOrbOptionsDropDown, initMen)
	UIDropDownMenu_SetSelectedID(HealthOrbOptionsDropDown, 1)
	UIDropDownMenu_JustifyText(HealthOrbOptionsDropDown, "LEFT")
end

-------Mana Orb Options Dropdown Stuff-------
function CheckManaOrbOptionValuesAgainstUIState()
	local selectedId = UIDropDownMenu_GetSelectedID(ManaOrbOptionsDropDown);
	if selectedId == 3 then
		CommitButton.activeElement = RC32CharacterData.druidColors.cat
	elseif selectedId == 2 then
		CommitButton.activeElement = RC32CharacterData.druidColors.bear
	elseif selectedId == 1 then
		CommitButton.activeElement = RC32CharacterData.manaOrb
	end
	UpdateXMLColors(
		CommitButton.activeElement.orbColor,
		CommitButton.activeElement.galaxy,
		CommitButton.activeElement.font1,
		CommitButton.activeElement.font2)
end

function InitializeManaOrbOptionsDropDown()
	CommitButton.activeElement = RC32CharacterData.manaOrb
	local fillOptions2 = {
		"Default"
	}

	if RC32className == "Druid" then
		fillOptions2 = {
			"Default",
			"Bear",
			"Cat"
		}
	end

	function ManaOrbOptionsDropDown:OnClick(value)
		UIDropDownMenu_SetSelectedID(ManaOrbOptionsDropDown,self:GetID())
		CheckManaOrbOptionValuesAgainstUIState();
	end

	local function initMen(self, level)
	local stuff = UIDropDownMenu_CreateInfo()
	for k,v in pairs(fillOptions2) do
			stuff = {}
			stuff.text = v
			stuff.value = v
			stuff.func = ManaOrbOptionsDropDown.OnClick
			UIDropDownMenu_AddButton(stuff, level)
		end
	end
	UIDropDownMenu_Initialize(ManaOrbOptionsDropDown, initMen)
	UIDropDownMenu_SetSelectedID(ManaOrbOptionsDropDown, 1)
	UIDropDownMenu_JustifyText(ManaOrbOptionsDropDown, "LEFT")
end

--alloc the orbs and assign them to the health/mana orb variables, make them both movable from the get-go for testing
-- The orbs start where Mistra's did: at the bottom of the screen, either side
-- of the action bars. Once you move the orbs (Shift+drag), the game remembers
-- where you put them.
local orbStartY = 0
healthOrb = CreateOrb(nil,"RC32_HealthOrb",defaultOrbSize,defaultTextures.healthOrb.fill,defaultTextures.healthOrb.rotation,-250,orbStartY,"BOTTOM",monitorHealth)
manaOrb = CreateOrb(nil,"RC32_ManaOrb",defaultOrbSize,defaultTextures.manaOrb.fill,defaultTextures.manaOrb.rotation,250,orbStartY,"BOTTOM",monitorPower)
petOrb = CreatePetOrb(healthOrb,"RC32_PetOrb",87,-95,70,nil)

---------------------------------------------------------------------------------------------------------------------------------------------------------------
-- Extra Power ("EP") orb, from Mistra's Diablo Orbs: a small orb beside the
-- mana orb, built like the pet orb, with rage in its left half and energy in
-- its right. For a druid it shows both whatever form they're in. On by default
-- for druids only; other classes can switch it on.
---------------------------------------------------------------------------------------------------------------------------------------------------------------
local EP_SIZE, EP_FILL = 87, 85
local function RC32_ExtraPowerData()
	local c = RC32CharacterData
	if not c then return nil end
	if type(c.extraPowerOrb) ~= "table" then
		c.extraPowerOrb = { enabled = (RC32className == "Druid"), showValue = false, showPercentage = true }
	end
	return c.extraPowerOrb
end
local function RC32_ExtraPowerHalf(orb, st, powerType, fill, key, x, point, fontPct, fontVal)
	local ok, cur, mx, hidden = pcall(RC32_RawValues, "player", true, powerType)
	if not ok then cur, mx, hidden = 0, 0, false end
	if hidden then
		-- hidden in combat on Retail / WoW Forever: the game draws the level itself
		RC32_SecretFill(orb, key, fill, x, 0, point, fill:GetWidth(), EP_FILL, cur, mx)
		RC32_PercentText(fontPct, RC32_PercentAny("player", true, powerType))
		fontVal:SetText(RC32_ValueText(cur, cur, true))
		st.prev = nil
		return nil
	end
	RC32_PlainFill(orb, key, fill)
	cur, mx = tonumber(cur) or 0, tonumber(mx) or 0
	if mx <= 0 then
		-- this class doesn't have the resource: an empty half
		fill:SetHeight(1)
		fill:SetTexCoord(0, 1, 1, 1)
		fontPct:SetText("")
		fontVal:SetText("")
		st.prev = nil
		return 0
	end
	local prev = st.prev
	if not prev or st.max ~= mx or RC32CharacterData.smoothing == false then
		prev = cur
	else
		local step = mx / 100
		if prev < cur then prev = math.min(cur, prev + step) elseif prev > cur then prev = math.max(cur, prev - step) end
	end
	st.prev, st.max = prev, mx
	local pct = prev / mx
	if pct < 0 then pct = 0 elseif pct > 1 then pct = 1 end
	fill:SetHeight(math.max(1, pct * EP_FILL))
	fill:SetTexCoord(0, 1, 1 - pct, 1)
	fontPct:SetText(math.floor(pct * 100))
	fontVal:SetText(RC32_ValueText(cur, cur, true))
	return pct
end
local function RC32_UpdateExtraPower(orb)
	local a = RC32_ExtraPowerHalf(orb, orb.rc32rage, 1, orb.filling1, "rc32bar1", 3, "BOTTOMLEFT", orb.font1, orb.font3)
	local b = RC32_ExtraPowerHalf(orb, orb.rc32energy, 3, orb.filling2, "rc32bar2", -3, "BOTTOMRIGHT", orb.font2, orb.font4)
	local alpha = 0.2
	if a and b then alpha = math.max(a, b) * 0.2 end
	orb.galaxy1:SetAlpha(alpha)
	orb.galaxy2:SetAlpha(alpha)
	orb.galaxy3:SetAlpha(alpha)
end
-- its place is kept as an offset from the mana orb, like the number box's
function RC32_PlaceExtraPowerOrb()
	local orb = extraPowerOrb
	if not orb then return end
	local data = RC32_ExtraPowerData()
	local pos = data and data.pos
	-- Mistra's spot is 95,70; with the number box there it sits above the box
	local x, y = 95, 70
	if powerFrame and powerFrame:IsShown() then y = 125 end
	if pos then x, y = pos.x, pos.y end
	orb:ClearAllPoints()
	orb:SetPoint("CENTER", manaOrb, "CENTER", x, y)
end
local function CreateExtraPowerOrb()
	local size = EP_SIZE
	local orb = CreateFrame("Frame", "RC32_ExtraPowerOrb", manaOrb)
	orb:SetSize(size, size)
	orb:SetFrameStrata("BACKGROUND")
	orb.bg = orb:CreateTexture(nil, "OVERLAY")
	orb.bg:SetTexture(images .. "orb_gloss3.tga")
	orb.bg:SetAllPoints(orb)
	orb.filling1 = orb:CreateTexture(nil, "BACKGROUND")
	orb.filling1:SetTexture(images .. "petFilling_health.tga")
	orb.filling1:SetPoint("BOTTOMLEFT", 3, 0)
	orb.filling1:SetWidth(size / 2 - 3)
	orb.filling1:SetHeight(size - 6)
	orb.filling1:SetVertexColor(0.85, 0.12, 0.12, 1) -- rage
	orb.filling2 = orb:CreateTexture(nil, "BACKGROUND")
	orb.filling2:SetTexture(images .. "petFilling_power.tga")
	orb.filling2:SetPoint("BOTTOMRIGHT", -3, 0)
	orb.filling2:SetWidth(size / 2 - 3)
	orb.filling2:SetHeight(size - 6)
	orb.filling2:SetVertexColor(1, 0.85, 0.15, 1) -- energy
	local gloss = CreateFrame("Frame", nil, orb)
	gloss:SetAllPoints(orb)
	gloss:SetFrameStrata("LOW")
	local glossTex = gloss:CreateTexture(nil, "BACKGROUND")
	glossTex:SetTexture(images .. "orb_gloss3.tga")
	glossTex:SetAllPoints(gloss)
	orb.divider = CreateFrame("Frame", nil, orb)
	orb.divider.texture = orb.divider:CreateTexture(nil, "OVERLAY")
	orb.divider.texture:SetTexture(images .. "middleBar.tga")
	orb.divider:SetAllPoints(true)
	orb.divider.texture:SetAllPoints(true)
	orb.galaxy1 = CreateGalaxy(orb, RC32RotationTextureChoices[1] .. "1.tga", 36, size - 8, 0, 0)
	orb.galaxy2 = CreateGalaxy(orb, RC32RotationTextureChoices[1] .. "2.tga", 22, size - 8, 0, 0)
	orb.galaxy3 = CreateGalaxy(orb, RC32RotationTextureChoices[1] .. "3.tga", 29, size - 8, 0, 0)
	orb.fontHolder = CreateFrame("Frame", nil, orb)
	orb.fontHolder:SetFrameStrata("LOW")
	orb.fontHolder:SetFrameLevel(orb:GetFrameLevel() + 5)
	orb.fontHolder:SetAllPoints(orb)
	for i = 1, 4 do
		local fs = orb.fontHolder:CreateFontString(nil, "OVERLAY")
		fs:SetFont(RC32CharacterData.font, (i <= 2) and 14 or 9, "THINOUTLINE")
		fs:SetText("")
		orb["font" .. i] = fs
	end
	orb.rc32rage, orb.rc32energy = {}, {}
	makeFrameMovable(orb)
	orb:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		local px, py = self:GetCenter()
		local mx, my = manaOrb:GetCenter()
		local data = RC32_ExtraPowerData()
		if px and mx and data then
			-- a child of the mana orb: both are measured in the same units
			data.pos = { x = px - mx, y = py - my }
			RC32_PlaceExtraPowerOrb()
		end
	end)
	orb:SetScript("OnEnter", function(self)
		if not GameTooltip then return end
		pcall(function()
			GameTooltip:SetOwner(self, "ANCHOR_TOP")
			GameTooltip:SetText("Extra power", 1, 0.82, 0)
			GameTooltip:AddLine("Left: rage. Right: energy.", 1, 1, 1)
			GameTooltip:AddLine("Shift+drag to move.", 0.7, 0.7, 0.7)
			GameTooltip:Show()
		end)
	end)
	orb:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
	orb:Hide()
	return orb
end
extraPowerOrb = CreateExtraPowerOrb()

-- shows or hides the EP orb and its numbers to match the settings
function RC32_ApplyExtraPowerOrb()
	local orb, data = extraPowerOrb, RC32_ExtraPowerData()
	if not orb or not data then return end
	local big, small = 14, 9
	local values, percent = data.showValue and true or false, data.showPercentage and true or false
	for i = 1, 4 do orb["font" .. i]:ClearAllPoints() end
	if values and percent then
		orb.font1:SetPoint("CENTER", -20, 5); orb.font2:SetPoint("CENTER", 20, 5)
		orb.font3:SetPoint("CENTER", -20, -8); orb.font4:SetPoint("CENTER", 20, -8)
	else
		orb.font1:SetPoint("CENTER", -20, 0); orb.font2:SetPoint("CENTER", 20, 0)
		orb.font3:SetPoint("CENTER", -20, 0); orb.font4:SetPoint("CENTER", 20, 0)
		small = 11
	end
	orb.font1:SetFont(RC32CharacterData.font, big, "THINOUTLINE")
	orb.font2:SetFont(RC32CharacterData.font, big, "THINOUTLINE")
	orb.font3:SetFont(RC32CharacterData.font, small, "THINOUTLINE")
	orb.font4:SetFont(RC32CharacterData.font, small, "THINOUTLINE")
	for i = 1, 2 do if percent then orb["font" .. i]:Show() else orb["font" .. i]:Hide() end end
	for i = 3, 4 do if values then orb["font" .. i]:Show() else orb["font" .. i]:Hide() end end
	RC32_PlaceExtraPowerOrb()
	if data.enabled then
		orb:SetScript("OnUpdate", RC32_UpdateExtraPower)
		orb:Show()
	else
		orb:SetScript("OnUpdate", nil)
		orb:Hide()
	end
end
-- key: "enabled", "showValue" or "showPercentage"
function RC32_GetExtraPower(key)
	local data = RC32_ExtraPowerData()
	return data and data[key] and true or false
end
function RC32_SetExtraPower(key, on)
	local data = RC32_ExtraPowerData()
	if not data then return end
	data[key] = on and true or false
	RC32_ApplyExtraPowerOrb()
end
powerFrame = nil

-- Define segment counts per class (MoP 5.4.8)
-- Some classes/power types only exist in certain expansions
local classPowerSegments = {
	["Rogue"] = 5,      -- Combo Points (max 5) - all versions
	["Druid"] = 5,      -- Combo Points in cat form (max 5) - all versions
}

-- Add expansion-specific classes/power types
if RC32_IS_CATA_OR_LATER then
	classPowerSegments["Paladin"] = 3    -- Holy Power (max 3)
	classPowerSegments["Warlock"] = 4    -- Soul Shards (max 4)
	classPowerSegments["Priest"] = 3     -- Shadow Orbs (max 3)
end

if RC32_IS_MOP_OR_LATER then
	classPowerSegments["Monk"] = 4       -- Chi (max 4, can be 5 with talent)
	classPowerSegments["Shaman"] = 5     -- Maelstrom Weapon stacks (max 5)
end

-- Create segmented power tracker for supported classes
local numSegments = classPowerSegments[RC32className]
if numSegments then
	segmentedPowerTracker = CreateSegmentedPowerTracker(healthOrb, numSegments, defaultOrbSize)
	segmentedPowerTracker:SetScript("OnUpdate", RC32MonitorSegmentedPowers)
	-- Show the checkbox and rotation slider for classes that have power tracker
	if UsePowerTrackerCheckButton then
		UsePowerTrackerCheckButton:Show()
	end
	if RC32PowerTrackerRotationSlider then
		RC32PowerTrackerRotationSlider:Show()
	end
	if RC32PowerTrackerRotationSliderBackdrop then
		RC32PowerTrackerRotationSliderBackdrop:Show()
	end
	if RC32PowerTrackerResetButton then
		RC32PowerTrackerResetButton:Show()
	end
	if RC32PowerTrackerScaleSlider then
		RC32PowerTrackerScaleSlider:Show()
	end
	if RC32PowerTrackerScaleSliderBackdrop then
		RC32PowerTrackerScaleSliderBackdrop:Show()
	end
	if RC32PowerTrackerScaleResetButton then
		RC32PowerTrackerScaleResetButton:Show()
	end
	if RC32MaxStackSoundDropdown then
		RC32MaxStackSoundDropdown:Show()
	end
	if RC32MaxStackSoundLabelFrame then
		RC32MaxStackSoundLabelFrame:Show()
	end
else
	-- Hide the checkbox and rotation slider for classes that don't have power tracker
	if UsePowerTrackerCheckButton then
		UsePowerTrackerCheckButton:Hide()
	end
	if RC32PowerTrackerRotationSlider then
		RC32PowerTrackerRotationSlider:Hide()
	end
	if RC32PowerTrackerRotationSliderBackdrop then
		RC32PowerTrackerRotationSliderBackdrop:Hide()
	end
	if RC32PowerTrackerResetButton then
		RC32PowerTrackerResetButton:Hide()
	end
	if RC32PowerTrackerScaleSlider then
		RC32PowerTrackerScaleSlider:Hide()
	end
	if RC32PowerTrackerScaleSliderBackdrop then
		RC32PowerTrackerScaleSliderBackdrop:Hide()
	end
	if RC32PowerTrackerScaleResetButton then
		RC32PowerTrackerScaleResetButton:Hide()
	end
	if RC32MaxStackSoundDropdown then
		RC32MaxStackSoundDropdown:Hide()
	end
	if RC32MaxStackSoundLabelFrame then
		RC32MaxStackSoundLabelFrame:Hide()
	end
end
-- Mistra's power tracker: a small box beside the mana orb with the number of
-- combo points (or Holy Power, Soul Shards...) in it, flashing when full. It's
-- the default; "/rcm power" switches to the segments around the health orb and back.
local numberBoxClasses = { Rogue = true, Druid = true, Paladin = true, Warlock = true, Priest = true, Monk = true }
if numSegments and numberBoxClasses[RC32className] then
	powerFrame = createPowerFrame(images.."d32_powerFrame.tga",manaOrb,"PowerFrame",95,50,50,50)
	-- above the Angel artwork (MEDIUM), which would otherwise cover it
	powerFrame:SetFrameStrata("MEDIUM")
	powerFrame:SetFrameLevel(manaOrb:GetFrameLevel() + 20)
	powerFrame.backDrop:SetFrameStrata("MEDIUM")
	powerFrame.backDrop:SetFrameLevel(powerFrame:GetFrameLevel() + 1)
	powerFrame.fontHolder:SetFrameStrata("MEDIUM")
	powerFrame.fontHolder:SetFrameLevel(powerFrame:GetFrameLevel() + 5)
	makeFrameMovable(powerFrame)
	-- remember where it's dragged to, as an offset from the mana orb
	powerFrame:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		local px, py = self:GetCenter()
		local mx, my = manaOrb:GetCenter()
		local pe, me = self:GetEffectiveScale(), manaOrb:GetEffectiveScale()
		if px and mx and pe and me and me > 0 and RC32CharacterData and RC32CharacterData.powerFrame then
			RC32CharacterData.powerFrame.boxPos = { x = (px * pe - mx * me) / me, y = (py * pe - my * me) / me }
			RC32_PlaceNumberBox()
		end
	end)
end

-- Shows the chosen power tracker and hides the other one.
function RC32_PowerStyle()
	local style = RC32CharacterData and RC32CharacterData.powerFrame and RC32CharacterData.powerFrame.style
	if style ~= "segments" and powerFrame then return "number" end
	return "segments"
end
function RC32_ApplyPowerStyle()
	local data = RC32CharacterData and RC32CharacterData.powerFrame
	local on = not data or data.show ~= false
	local style = RC32_PowerStyle()
	if powerFrame then
		if on and style == "number" then
			powerFrame:SetScript("OnUpdate", RC32MonitorPowers)
			powerFrame:Show()
		else
			powerFrame:SetScript("OnUpdate", nil)
			powerFrame:Hide()
		end
	end
	if segmentedPowerTracker then
		local healthShown = not (RC32CharacterData and RC32CharacterData.healthOrb and RC32CharacterData.healthOrb.show == false)
		if on and style == "segments" and healthShown then
			segmentedPowerTracker:SetScript("OnUpdate", RC32MonitorSegmentedPowers)
			segmentedPowerTracker:Show()
		else
			segmentedPowerTracker:SetScript("OnUpdate", nil)
			segmentedPowerTracker:Hide()
		end
	end
	-- the EP orb sits above the number box when that's showing
	RC32_ApplyExtraPowerOrb()
end
RC32_ApplyPowerStyle()

angelFrame = addArtwork(images.."d3_angel2test.tga",manaOrb,"AngelFrame",70,5,160,160)
demonFrame = addArtwork(images.."d3_demon2test.tga",healthOrb,"DemonFrame",-90,5,160,160)
makeFrameMovable(healthOrb)
makeFrameMovable(manaOrb)
makeFrameMovable(petOrb)





-- DK Disease Box Tracker on mana orb (MoP only)
-- DoT Tracker - Tracks personal debuffs on target for all classes
-- Square spell icons with countdown timers, shift+drag to move
---------------------------------------------------------------------------------------------------------------------------------------------------------------
do
	local ICON_SIZE = 50

	-- Class DoT definitions: { name = debuff name, spellId = for icon texture, saveKey = unique save key }
	local classDoTs = {
		["Death Knight"] = {
			{ name = "Frost Fever",    spellId = 55095, saveKey = "dot_FrostFever" },
			{ name = "Blood Plague",   spellId = 55078, saveKey = "dot_BloodPlague" },
		},
		["Warlock"] = {
			{ name = "Corruption",           spellId = 172,   saveKey = "dot_Corruption" },
			{ name = "Immolate",             spellId = 348,   saveKey = "dot_Immolate" },
			{ name = "Agony",                spellId = 980,   saveKey = "dot_Agony" },
			{ name = "Unstable Affliction",  spellId = 30108, saveKey = "dot_UnstableAffliction" },
			{ name = "Doom",                 spellId = 603,   saveKey = "dot_Doom" },
			{ name = "Siphon Life",          spellId = 18265, saveKey = "dot_SiphonLife" },
		},
		["Hunter"] = {
			{ name = "Serpent Sting",  spellId = 1978,  saveKey = "dot_SerpentSting" },
			{ name = "Black Arrow",    spellId = 3674,  saveKey = "dot_BlackArrow" },
			{ name = "Explosive Shot", spellId = 53301, saveKey = "dot_ExplosiveShot" },
		},
		["Druid"] = {
			{ name = "Moonfire",  spellId = 8921,   saveKey = "dot_Moonfire" },
			{ name = "Sunfire",   spellId = 93402,  saveKey = "dot_Sunfire" },
			{ name = "Rake",      spellId = 1822,   saveKey = "dot_Rake" },
			{ name = "Rip",       spellId = 1079,   saveKey = "dot_Rip" },
			{ name = "Insect Swarm", spellId = 5570, saveKey = "dot_InsectSwarm" },
			-- Bear Form bleeds; Lacerate stacks (the count shows on its icon)
			{ name = "Lacerate",  spellId = 33745,  saveKey = "dot_Lacerate" },
			{ name = "Thrash",    spellId = 77758,  saveKey = "dot_Thrash" },
		},
		["Priest"] = {
			{ name = "Shadow Word: Pain",  spellId = 589,   saveKey = "dot_SWPain" },
			{ name = "Vampiric Touch",     spellId = 34914, saveKey = "dot_VampiricTouch" },
			{ name = "Devouring Plague",   spellId = 2944,  saveKey = "dot_DevouringPlague" },
		},
		["Mage"] = {
			{ name = "Living Bomb",    spellId = 44457,  saveKey = "dot_LivingBomb" },
			{ name = "Ignite",         spellId = 12654,  saveKey = "dot_Ignite" },
			{ name = "Pyroblast",      spellId = 11366,  saveKey = "dot_Pyroblast" },
			{ name = "Nether Tempest", spellId = 114923, saveKey = "dot_NetherTempest" },
			{ name = "Frost Bomb",     spellId = 112948, saveKey = "dot_FrostBomb" },
		},
		["Warrior"] = {
			{ name = "Rend",         spellId = 772,    saveKey = "dot_Rend" },
			{ name = "Deep Wounds",  spellId = 115767, saveKey = "dot_DeepWounds" },
			-- the same debuff under its older spell ID (only one of the two gets a box)
			{ name = "Deep Wounds",  spellId = 12721,  saveKey = "dot_DeepWounds" },
		},
		["Rogue"] = {
			{ name = "Rupture",  spellId = 1943, saveKey = "dot_Rupture" },
			{ name = "Garrote",  spellId = 703,  saveKey = "dot_Garrote" },
			{ name = "Deadly Poison", spellId = 2818, saveKey = "dot_DeadlyPoison" }, -- stacks
		},
		["Paladin"] = {
			{ name = "Censure",  spellId = 31803, saveKey = "dot_Censure" },
		},
		["Shaman"] = {
			{ name = "Flame Shock",  spellId = 8050, saveKey = "dot_FlameShock" },
		},
		["Monk"] = {
			{ name = "Rising Sun Kick",  spellId = 130320, saveKey = "dot_RisingSunKick" },
		},
	}

	-- Aliases for different class name formats
	classDoTs["Deathknight"] = classDoTs["Death Knight"]
	classDoTs["DEATHKNIGHT"] = classDoTs["Death Knight"]

	-- Find our class DoTs
	local myDoTs = classDoTs[RC32className]
	if not myDoTs then
		-- Try localized display name
		myDoTs = classDoTs[RC32localizedDisplayName]
	end

	if myDoTs and #myDoTs > 0 then
		-- Filter to only spells that exist in this game version
		local validDoTs = {}
		local seenDoT = {}
		for _, dot in ipairs(myDoTs) do
			local spellName, _, spellIcon = GetSpellInfo(dot.spellId)
			-- one box per debuff, even when it's listed under two spell IDs
			if spellName and spellIcon and not seenDoT[spellName] then
				seenDoT[spellName] = true
				table.insert(validDoTs, dot)
			end
		end

		if #validDoTs > 0 then
			local trackerFrames = {}

			for i, info in ipairs(validDoTs) do
				local box = CreateFrame("Frame", "RC32DotIcon"..i, UIParent)
				box:SetSize(ICON_SIZE, ICON_SIZE)
				box:SetFrameStrata("MEDIUM")
				box:SetFrameLevel(10)
				box:Hide()

				-- Default position: spread out from center
				local totalDots = #validDoTs
				local spacing = 55
				local totalWidth = (totalDots - 1) * spacing
				local defaultX = -totalWidth/2 + (i-1) * spacing
				box:SetPoint("CENTER", UIParent, "CENTER", defaultX, 80)

				-- Black border
				local border = box:CreateTexture(nil, "BACKGROUND")
				border:SetPoint("TOPLEFT", -2, 2)
				border:SetPoint("BOTTOMRIGHT", 2, -2)
				border:SetColorTexture(0, 0, 0, 1)

				-- Spell icon texture
				local icon = box:CreateTexture(nil, "ARTWORK")
				icon:SetAllPoints()
				icon:SetTexture(select(3, GetSpellInfo(info.spellId)))
				icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

				-- Darkened overlay for readability
				local darkOverlay = box:CreateTexture(nil, "ARTWORK", nil, 1)
				darkOverlay:SetAllPoints()
				darkOverlay:SetColorTexture(0, 0, 0, 0.3)

				-- Cooldown swipe overlay
				local cooldown = CreateFrame("Cooldown", "RC32DotCooldown"..i, box, "CooldownFrameTemplate")
				cooldown:SetAllPoints(icon)
				cooldown:SetFrameLevel(box:GetFrameLevel() + 1)
				pcall(function() cooldown:SetDrawEdge(true) end)
				pcall(function() cooldown:SetDrawSwipe(true) end)
				pcall(function() cooldown:SetHideCountdownNumbers(true) end)
				pcall(function() cooldown:SetSwipeColor(0, 0, 0, 0.6) end)
				-- Hide the built-in cooldown text if OmniCC or similar is present
				cooldown.noCooldownCount = true

				-- Text overlay frame (above cooldown swipe)
				local textOverlay = CreateFrame("Frame", nil, box)
				textOverlay:SetAllPoints()
				textOverlay:SetFrameLevel(cooldown:GetFrameLevel() + 2)

				-- Big timer text (on top of swipe)
				local timer = textOverlay:CreateFontString(nil, "OVERLAY")
				timer:SetFont("Fonts\\FRIZQT__.TTF", 22, "THICKOUTLINE")
				timer:SetPoint("CENTER", 0, 0)
				timer:SetTextColor(1, 1, 1, 1)
				timer:SetText("")

				-- Stack count (Lacerate and the like), bottom right like the game's own
				local stacks = textOverlay:CreateFontString(nil, "OVERLAY")
				stacks:SetFont("Fonts\\FRIZQT__.TTF", 14, "THICKOUTLINE")
				stacks:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -1, 1)
				stacks:SetTextColor(1, 0.82, 0, 1)
				stacks:SetText("")

				-- Expiring glow (flashes when ≤5 seconds remain)
				local glow = textOverlay:CreateTexture(nil, "OVERLAY")
				glow:SetPoint("TOPLEFT", box, "TOPLEFT", -6, 6)
				glow:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", 6, -6)
				glow:SetTexture("Interface\\SpellActivationOverlay\\IconAlert")
				glow:SetTexCoord(0.00781250, 0.50781250, 0.27734375, 0.52734375)
				glow:SetBlendMode("ADD")
				glow:Hide()

				-- Shift+drag to move
				box:SetMovable(true)
				box:EnableMouse(true)
				box:RegisterForDrag("LeftButton")
				box:SetScript("OnDragStart", function(self)
					if IsShiftKeyDown() then
						self:StartMoving()
					end
				end)
				box:SetScript("OnDragStop", function(self)
					self:StopMovingOrSizing()
					if RC32CharacterData.dotTracker then
						local point, _, relPoint, x, y = self:GetPoint(1)
						RC32CharacterData.dotTracker[info.saveKey] = {point=point, relPoint=relPoint, x=x, y=y}
					end
				end)

				trackerFrames[i] = {box=box, timer=timer, cooldown=cooldown, glow=glow, name=(GetSpellInfo(info.spellId)) or info.name, saveKey=info.saveKey, defaultX=defaultX, stacks=stacks, icon=icon, iconFile=select(3, GetSpellInfo(info.spellId))}
			end

			-- Apply saved positions/scale (called after ADDON_LOADED)
			function RC32_RefreshDotPositions()
				local dt = RC32CharacterData.dotTracker
				if not dt then return end
				for i, tf in ipairs(trackerFrames) do
					local savedPos = dt[tf.saveKey]
					if savedPos then
						tf.box:ClearAllPoints()
						tf.box:SetPoint(savedPos.point, UIParent, savedPos.relPoint, savedPos.x, savedPos.y)
					end
					tf.box:SetScale(dt.scale or 1.0)
				end
			end

			-- Scale function
			local function RC32_SetDotScale(val)
				if RC32CharacterData.dotTracker then
					RC32CharacterData.dotTracker.scale = val
				end
				for i, tf in ipairs(trackerFrames) do
					tf.box:SetScale(val)
				end
				print("|cFF00FF00[RCDiabloOrbs]|r DoT tracker scale set to |cFFFFCC00" .. math.floor(val * 100) .. "%|r")
			end

			-- Reset positions
			local function RC32_ResetDotPositions()
				for i, tf in ipairs(trackerFrames) do
					if RC32CharacterData.dotTracker then
						RC32CharacterData.dotTracker[tf.saveKey] = nil
					end
					tf.box:ClearAllPoints()
					tf.box:SetPoint("CENTER", UIParent, "CENTER", tf.defaultX, 80)
				end
				print("|cFF00FF00[RCDiabloOrbs]|r DoT tracker positions reset.")
			end

			-- Slash command
			SLASH_RCDOTS1 = "/rcdots"
			SlashCmdList["RCDOTS"] = function(msg)
				msg = msg:lower():trim()
				if msg == "reset" then
					RC32_ResetDotPositions()
				elseif msg:match("^scale") then
					local val = tonumber(msg:match("scale%s+(.+)"))
					if val then
						RC32_SetDotScale(val / 100)
					else
						print("|cFF00FF00[RCDiabloOrbs]|r Usage: /rcdots scale 50-200")
					end
				else
					print("|cFFFFCC00[RCDiabloOrbs] DoT Tracker Commands:|r")
					print("  |cFFFFCC00Shift+drag|r - Move the DoT tracker icons")
					print("  |cFFFFCC00/rcdots scale 100|r - Set scale (50-200)")
					print("  |cFFFFCC00/rcdots reset|r - Reset to default positions")
				end
			end

			-- Keep old slash command as alias
			SLASH_RCDISEASE1 = "/rcdisease"
			SlashCmdList["RCDISEASE"] = SlashCmdList["RCDOTS"]

			-- Debuff scanner: find player's debuff on target
			local function getDebuffInfo(spellName)
				local idx = 1
				while true do
					local name, _, count, _, duration, expirationTime, caster = UnitDebuff("target", idx)
					if not name then break end
					-- hidden in combat on Retail / WoW Forever: can't tell which is which
					if RC32_Secret(name) or RC32_Secret(caster) or RC32_Secret(expirationTime) then
						RC32_AuraState.hidden = true
						return nil
					end
					if name == spellName and caster == "player" then
						local rem = expirationTime - GetTime()
						if rem > 0 then
							return rem, duration, expirationTime, count
						end
						return 0, 0, 0
					end
					idx = idx + 1
				end
				return nil
			end

			-- Toggle function for menu checkbox
			function RC32_ToggleDotTracker(enabled)
				RC32CharacterData.dotTrackerEnabled = enabled
				if not enabled then
					for i, tf in ipairs(trackerFrames) do
						tf.box:Hide()
						tf.glow:Hide()
					end
				end
			end

			-- In combat on Retail / WoW Forever the game hides which debuff is
			-- which, so the icons can't each watch for their own spell. What an
			-- addon may still be given there is the list of your debuffs on the
			-- target, to show as they are: their icon and their timer, drawn by
			-- the game. So in that case the boxes show your debuffs in the game's
			-- order, each with its own icon and a countdown. If the game refuses
			-- even that, the boxes stay empty until the fight is over.
			local genericOn, genericRetry = false, 0
			local function leaveGeneric()
				if not genericOn then return end
				genericOn = false
				for _, tf in ipairs(trackerFrames) do
					if tf.iconFile then tf.icon:SetTexture(tf.iconFile) end
					tf.stacks:SetText("")
					pcall(function() tf.cooldown:SetHideCountdownNumbers(true) end)
					pcall(function() tf.cooldown:Clear() end)
					tf.lastStart = nil
				end
			end
			local function showGeneric(now)
				if now < genericRetry then return false end
				local getAuras = C_UnitAuras and C_UnitAuras.GetUnitAuras
				if not getAuras then
					RC32_AuraState.generic = "this client has no aura list call"
					genericRetry = now + 3600
					return false
				end
				local ok, list = pcall(getAuras, "target", "HARMFUL|PLAYER", #trackerFrames)
				if not ok or type(list) ~= "table" then
					RC32_AuraState.generic = "refused: " .. tostring(list)
					genericRetry = now + 5
					return false
				end
				local drawn = 0
				for i, tf in ipairs(trackerFrames) do
					local okA, aura = pcall(function() return list[i] end)
					local shown = false
					if okA and aura then
						-- the timer, drawn by the game from a value the addon can't read
						shown = pcall(function()
							local d = C_UnitAuras.GetAuraDuration("target", aura.auraInstanceID)
							if not d then error("no duration") end
							tf.cooldown:SetCooldownFromDurationObject(d)
						end) or pcall(function()
							tf.cooldown:SetCooldownFromExpirationTime(aura.expirationTime, aura.duration)
						end)
						if shown then
							-- stacks: text made by the game, shown without being read
							tf.stacks:SetText("")
							if not pcall(function()
								tf.stacks:SetText(C_UnitAuras.GetAuraApplicationDisplayCount("target", aura.auraInstanceID, 2, 99))
							end) then
								pcall(function() tf.stacks:SetText(aura.applications) end)
							end
							pcall(function() tf.cooldown:SetHideCountdownNumbers(false) end)
							-- its own icon if the game allows; else the box keeps its usual one
							pcall(function() tf.icon:SetTexture(aura.icon) end)
						end
					end
					if shown then
						drawn = drawn + 1
						tf.timer:SetText("")
						tf.glow:Hide()
						tf.box:Show()
					else
						tf.box:Hide()
					end
				end
				genericOn = true
				RC32_AuraState.generic = "works (" .. drawn .. " shown)"
				return true
			end

			-- Throttled OnUpdate scanner
			local elapsed_acc = 0
			local dotMonitor = CreateFrame("Frame")
			dotMonitor:SetScript("OnUpdate", function(self, elapsed)
				if RC32CharacterData and RC32CharacterData.dotTrackerEnabled == false then return end
				elapsed_acc = elapsed_acc + elapsed
				if elapsed_acc < 0.1 then return end
				elapsed_acc = 0
				local now = GetTime()
				RC32_AuraState.hidden = false
				getDebuffInfo("") -- finds out whether they're hidden right now
				if RC32_AuraState.hidden then
					if showGeneric(now) then return end
				end
				leaveGeneric()
				for i, tf in ipairs(trackerFrames) do
					local rem, duration, expirationTime, count = getDebuffInfo(tf.name)
					if rem and rem > 0 then
						tf.box:Show()
						tf.stacks:SetText((type(count) == "number" and count > 1) and count or "")
						tf.timer:SetText(string.format("%.0f", rem))
						-- Set cooldown swipe (startTime, duration)
						if duration and duration > 0 then
							local startTime = expirationTime - duration
							if not tf.lastStart or tf.lastStart ~= startTime then
								tf.cooldown:SetCooldown(startTime, duration)
								tf.lastStart = startTime
							end
						end
						-- Flash glow when ≤5 seconds remain (pulse every second)
						if rem <= 5 then
							local pulse = math.floor(now * 2) % 2 -- toggles 0/1 twice per second
							if pulse == 0 then
								tf.glow:SetAlpha(0.8)
								tf.glow:Show()
							else
								tf.glow:SetAlpha(0.3)
								tf.glow:Show()
							end
							tf.timer:SetTextColor(1, 0.2, 0.2, 1) -- red text
						else
							tf.glow:Hide()
							tf.timer:SetTextColor(1, 1, 1, 1) -- white text
						end
					else
						tf.box:Hide()
						tf.timer:SetText("")
						tf.glow:Hide()
						tf.timer:SetTextColor(1, 1, 1, 1)
						tf.lastStart = nil
					end
				end
			end)
		end -- #validDoTs > 0
	end -- myDoTs
end


---------------------------------------------------------------------------------------------------------------------------------------------------------------
-- Shared Profiles - account-wide settings sharing between characters
---------------------------------------------------------------------------------------------------------------------------------------------------------------
do
	-- Deep copy helper (ignores frames/functions, only copies pure data)
	local function deepCopy(t, seen)
		if type(t) ~= "table" then return t end
		seen = seen or {}
		if seen[t] then return seen[t] end
		local copy = {}
		seen[t] = copy
		for k, v in pairs(t) do
			if type(v) ~= "function" and type(v) ~= "userdata" then
				copy[k] = deepCopy(v, seen)
			end
		end
		return copy
	end

	-- Save current character settings as the shared profile
	function RC32_SaveSharedProfile()
		if not RC32AccountData then RC32AccountData = {} end
		if not RC32CharacterData then return false end
		RC32AccountData.sharedProfile = deepCopy(RC32CharacterData)
		RC32AccountData.sharedProfileTime = time()
		return true
	end

	-- Apply the shared profile to this character's data
	function RC32_LoadSharedProfile()
		if not RC32AccountData or not RC32AccountData.sharedProfile then return false end
		local copy = deepCopy(RC32AccountData.sharedProfile)
		-- Merge into RC32CharacterData (preserve the reference since it's saved-per-char)
		for k, v in pairs(copy) do
			RC32CharacterData[k] = v
		end
		return true
	end

	-- Popup confirmation dialog
	local function showConfirm(message, onYes)
		StaticPopupDialogs["RC32_PROFILE_CONFIRM"] = {
			text = message,
			button1 = "Yes",
			button2 = "Cancel",
			OnAccept = function() if onYes then onYes() end end,
			timeout = 0,
			whileDead = true,
			hideOnEscape = true,
			preferredIndex = 3,
		}
		StaticPopup_Show("RC32_PROFILE_CONFIRM")
	end

	-- Options frame
	local f = CreateFrame("Frame", "RC32ProfilesFrame", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
	f:SetSize(280, 260)
	f:SetFrameStrata("DIALOG")
	if f.SetBackdrop then
		f:SetBackdrop({
			bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
			edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Gold-Border",
			tile = true, tileSize = 32, edgeSize = 16,
			insets = { left = 5, right = 5, top = 5, bottom = 5 }
		})
	end
	f:Hide()

	local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	title:SetPoint("TOP", f, "TOP", 0, -14)
	title:SetText("|cFFFFCC00Settings Profiles|r")

	local desc = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	desc:SetPoint("TOP", title, "BOTTOM", 0, -8)
	desc:SetWidth(250)
	desc:SetJustifyH("CENTER")
	desc:SetText("Share your addon settings across\nall characters on this account.")

	-- Status line showing when the profile was last saved
	local status = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	status:SetPoint("TOP", desc, "BOTTOM", 0, -10)
	status:SetWidth(250)
	status:SetJustifyH("CENTER")

	local function updateStatus()
		if RC32AccountData and RC32AccountData.sharedProfile then
			local ts = RC32AccountData.sharedProfileTime
			local dateStr = ts and date("%Y-%m-%d %H:%M", ts) or "unknown"
			status:SetText("|cFF888888Shared profile last saved:|r\n|cFFFFFFFF" .. dateStr .. "|r")
		else
			status:SetText("|cFF888888No shared profile saved yet.|r")
		end
	end
	f:SetScript("OnShow", updateStatus)

	-- Save button
	local saveBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
	saveBtn:SetSize(230, 26)
	saveBtn:SetPoint("TOP", status, "BOTTOM", 0, -14)
	saveBtn:SetText("Save Current Settings as Shared")
	saveBtn:SetScript("OnClick", function()
		showConfirm(
			"Save this character's current settings\nas the shared profile?\n\nThis will overwrite any existing shared profile.",
			function()
				if RC32_SaveSharedProfile() then
					print("|cFF00FF00[RCDiabloOrbs]|r Shared profile saved.")
					updateStatus()
				else
					print("|cFFFF4444[RCDiabloOrbs]|r Failed to save shared profile.")
				end
			end)
	end)

	-- Load button
	local loadBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
	loadBtn:SetSize(230, 26)
	loadBtn:SetPoint("TOP", saveBtn, "BOTTOM", 0, -6)
	loadBtn:SetText("Load Shared Settings")
	loadBtn:SetScript("OnClick", function()
		if not RC32AccountData or not RC32AccountData.sharedProfile then
			print("|cFFFF4444[RCDiabloOrbs]|r No shared profile exists. Save one from another character first.")
			return
		end
		showConfirm(
			"Replace this character's settings\nwith the shared profile?\n\nYou'll need to /reload UI for all changes to apply.",
			function()
				if RC32_LoadSharedProfile() then
					print("|cFF00FF00[RCDiabloOrbs]|r Shared profile loaded. Type |cFFFFCC00/reload|r to apply all changes.")
				else
					print("|cFFFF4444[RCDiabloOrbs]|r Failed to load shared profile.")
				end
			end)
	end)

	-- Reload UI button
	local reloadBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
	reloadBtn:SetSize(230, 26)
	reloadBtn:SetPoint("TOP", loadBtn, "BOTTOM", 0, -6)
	reloadBtn:SetText("Reload UI")
	reloadBtn:SetScript("OnClick", function() ReloadUI() end)

	-- Close button
	local closeBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
	closeBtn:SetSize(80, 22)
	closeBtn:SetPoint("BOTTOM", f, "BOTTOM", 0, 12)
	closeBtn:SetText("Close")
	closeBtn:SetScript("OnClick", function() f:Hide() end)

	-- Toggle function called by the menu button
	function RC32_ToggleProfilesMenu()
		if f:IsShown() then
			f:Hide()
		else
			f:ClearAllPoints()
			if RC32GUI and RC32GUI:IsShown() then
				f:SetPoint("TOPLEFT", RC32GUI, "TOPRIGHT", 5, 0)
			else
				f:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
			end
			f:Show()
		end
	end
end

-- Battle Rez Panel - shows dead party/raid members for quick battle rez
-- Only active for Druids (Rebirth), Death Knights (Raise Ally), Warlocks (Soulstone)
---------------------------------------------------------------------------------------------------------------------------------------------------------------
do
	-- Spell IDs for battle rez spells (works across all locales)
	local BATTLE_REZ_IDS = {
		DRUID = 20484,       -- Rebirth
		DEATHKNIGHT = 61999, -- Raise Ally
		WARLOCK = 20707,     -- Soulstone
	}

	local _, classFile = UnitClass("player")
	local rezSpellID = BATTLE_REZ_IDS[classFile]
	local rezSpell = nil
	if rezSpellID then
		rezSpell = GetSpellInfo(rezSpellID) -- gets localized spell name, nil if spell doesn't exist in this version
	end

	if rezSpell then
		-- All Battle Rez settings are stored account-wide in RC32AccountData.battleRez
		-- so cols/rows/width/height/position/enabled are shared across all characters.
		-- One-time migration from RC32CharacterData for existing users:
		if not RC32AccountData then RC32AccountData = {} end
		if not RC32AccountData.battleRez then
			RC32AccountData.battleRez = {}
			-- Migrate any per-char settings we find
			if RC32CharacterData then
				local br = RC32AccountData.battleRez
				br.cols       = RC32CharacterData.battleRezCols
				br.rows       = RC32CharacterData.battleRezRows
				br.btnWidth   = RC32CharacterData.battleRezBtnWidth
				br.btnHeight  = RC32CharacterData.battleRezBtnHeight
				br.pos        = RC32CharacterData.battleRezPos
				br.enabled    = RC32CharacterData.battleRezEnabled
			end
		end
		-- Helper to access battle rez settings (creates with defaults if missing)
		local function brData()
			if not RC32AccountData then RC32AccountData = {} end
			if not RC32AccountData.battleRez then
				RC32AccountData.battleRez = {
					enabled = true,
					cols = 5,
					rows = 5,
					btnWidth = 100,
					btnHeight = 28,
				}
			end
			return RC32AccountData.battleRez
		end

		local MAX_SLOTS = 40
		local DEFAULT_BUTTON_HEIGHT = 28
		local DEFAULT_BUTTON_WIDTH = 100
		local BUTTON_GAP = 3
		local PANEL_WIDTH = DEFAULT_BUTTON_WIDTH + 16
		local PANEL_HEIGHT = MAX_SLOTS * (DEFAULT_BUTTON_HEIGHT + BUTTON_GAP) + 38

		-- Is this dead unit within battle-rez range? Prefer the actual rez spell's
		-- range, else UnitInRange (~40 yd). These range checks DO work inside
		-- instances (unlike UnitPosition). Returns true when range can't be
		-- determined, so we never dim spuriously.
		local function rezUnitInRange(unit)
			if not unit or not UnitExists(unit) then return true end
			if rezSpell then
				local ok, r = pcall(IsSpellInRange, rezSpell, unit)
				if ok then
					if r == 1 then return true end
					if r == 0 then return false end
				end
			end
			local inRange, checked = UnitInRange(unit)
			if RC32_Secret(inRange) or RC32_Secret(checked) then
				return true
			end
			if checked then
				return inRange and true or false
			end
			return true
		end

		-- Panel container (non-secure, so we can Show/Hide in combat)
		local panel = CreateFrame("Frame", "RC32BattleRezPanel", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
		panel:SetSize(PANEL_WIDTH, PANEL_HEIGHT)
		-- Anchor to the left of ElvUI main action bar if available, else default
		if _G["ElvUI_Bar1"] then
			panel:SetPoint("RIGHT", _G["ElvUI_Bar1"], "LEFT", -10, 0)
		else
			panel:SetPoint("BOTTOM", UIParent, "BOTTOM", -300, 150)
		end
		panel:SetFrameStrata("MEDIUM")
		panel:SetClampedToScreen(true) -- prevent dragging off-screen
		if panel.SetBackdrop then
			panel:SetBackdrop({
				bgFile = "Interface\\Buttons\\WHITE8X8",
				edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
				tile = false, edgeSize = 12,
				insets = { left = 3, right = 3, top = 3, bottom = 3 }
			})
			panel:SetBackdropColor(0.05, 0.05, 0.08, 0.92)
			panel:SetBackdropBorderColor(0.4, 0.1, 0.1, 1)
		end
		panel:SetMovable(true)
		panel:EnableMouse(true)
		panel:RegisterForDrag("LeftButton")
		panel:SetScript("OnDragStart", function(self)
			if IsShiftKeyDown() then self:StartMoving() end
		end)
		panel:SetScript("OnDragStop", function(self)
			self:StopMovingOrSizing()
			if RC32CharacterData then
				local point, _, relPoint, x, y = self:GetPoint(1)
				brData().pos = {point=point, relPoint=relPoint, x=x, y=y}
			end
		end)
		panel:SetAlpha(0)
		local titleBg = panel:CreateTexture(nil, "ARTWORK")
		titleBg:SetPoint("TOPLEFT", panel, "TOPLEFT", 4, -4)
		titleBg:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -4, -4)
		titleBg:SetHeight(34)
		titleBg:SetColorTexture(0.3, 0.05, 0.05, 0.95)

		local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		title:SetPoint("TOP", titleBg, "TOP", 0, -3)
		title:SetText("|cFFFFCC00Battle Rez|r")

		-- Cooldown and charges status line
		local statusLine = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
		statusLine:SetPoint("BOTTOM", titleBg, "BOTTOM", 0, 3)
		statusLine:SetText("")

		-- OnUpdate to track cooldown and charges
		local cdAccum = 0
		panel:SetScript("OnUpdate", function(self, elapsed)
			cdAccum = cdAccum + elapsed
			if cdAccum < 0.2 then return end
			cdAccum = 0

			local parts = {}

			-- Player's spell cooldown
			if rezSpellID then
				local start, duration, enabled = GetSpellCooldown(rezSpellID)
				if RC32_Secret(start) or RC32_Secret(duration) then
					start, duration = nil, nil -- hidden in combat on Retail / WoW Forever
				end
				if start and start > 0 and duration and duration > 1.5 then
					local remaining = (start + duration) - GetTime()
					if remaining > 0 then
						local mins = math.floor(remaining / 60)
						local secs = math.floor(remaining % 60)
						table.insert(parts, string.format("|cFFFF4444CD: %d:%02d|r", mins, secs))
					else
						table.insert(parts, "|cFF00FF00Ready|r")
					end
				else
					table.insert(parts, "|cFF00FF00Ready|r")
				end
			end

			-- How many combat rezzes the raid can use this encounter, and how many
			-- are left. MoP/Cata cap it per encounter: 1 in 10-player, 3 in 25-player
			-- (Flex 5.4 = 3 regardless of size). TBC/Wrath had no raid-wide cap
			-- (per-spell cooldowns only), so no count is shown there.
			local function readCharges(spellID)
				if not spellID then return nil end
				-- Live pool reads back from GetSpellCharges on a combat-rez spell, but
				-- only for a spell you actually KNOW (unknown spell returns nil).
				if C_Spell and C_Spell.GetSpellCharges then
					local info = C_Spell.GetSpellCharges(spellID)
					if type(info) == "table" and not RC32_Secret(info.maxCharges) and not RC32_Secret(info.currentCharges)
						and info.maxCharges and info.maxCharges > 0 then
						return info.currentCharges
					end
				end
				if GetSpellCharges then
					local cur, mx = GetSpellCharges(spellID)
					if cur and mx and mx > 0 then return cur end
				end
				return nil
			end

			local inInst, instType = IsInInstance()
			if RC32_IS_CATA_OR_LATER and inInst and instType == "raid" then
				-- Intended per-encounter cap by raid size.
				local maxRez
				local _, _, diffID, _, maxPlayers = GetInstanceInfo()
				if diffID == 14 then                         -- Flexible (5.4) = 3
					maxRez = 3
				elseif maxPlayers and maxPlayers > 0 then
					maxRez = (maxPlayers <= 10) and 1 or 3
				else
					local n = (GetNumGroupMembers and GetNumGroupMembers()) or 0
					maxRez = (n <= 10) and 1 or 3
				end

				if maxRez and maxRez > 0 then
					-- Live "available" from the shared pool if the client exposes it
					-- (read via the player's own known rez spell), capped to the cap.
					local cur = readCharges(rezSpellID) or readCharges(20484)
						or readCharges(61999) or readCharges(20707)
					local shown = cur or maxRez
					if shown > maxRez then shown = maxRez end
					local color = shown > 0 and "|cFF00FF00" or "|cFFFF4444"
					table.insert(parts, color .. "Rez: " .. shown .. "/" .. maxRez .. "|r")
				end
			end

			if #parts > 0 then
				statusLine:SetText(table.concat(parts, " |cFF666666|||r "))
			else
				statusLine:SetText("")
			end
		end)

		-- Create secure buttons with FIXED macrotext (never changes, so combat-safe)
		-- Each slot tries party then raid unit of the same index
		local buttons = {}

		-- Pure alpha-based visibility (panel & buttons stay Shown() forever, alpha hides).
		-- Required because Hide/Show are protected on secure buttons in combat,
		-- and the panel (which has secure children) inherits this restriction.
		-- The panel holds secure buttons, so in combat it can't be shown or
		-- hidden, only faded (alpha). A faded frame still catches the mouse,
		-- though: out of combat it's really hidden, so it never blocks clicks
		-- (turning with the mouse) where it would be. It's shown again, faded,
		-- as combat starts, only while you're in a group with Battle Rez on.
		local function safePanelShow()
			panel:SetAlpha(1)
			if not InCombatLockdown() then
				panel:Show()
			end
		end
		local function safePanelHide()
			panel:SetAlpha(0)
			if not InCombatLockdown() then
				panel:Hide()
			end
		end
		local function safeShowBtn(btn)
			btn:SetAlpha(1)
			if not InCombatLockdown() then
				btn:Show()
			end
		end
		local function safeHideBtn(btn)
			btn:SetAlpha(0)
			btn.unit = nil
			if not InCombatLockdown() then
				btn:Hide()
			end
		end
		-- entering combat: arm the panel (faded) so a death can show it
		function RC32_ArmBattleRez()
			if InCombatLockdown() or brData().enabled == false then
				return
			end
			if not (IsInGroup and IsInGroup()) then
				return
			end
			local inRaid = IsInRaid and IsInRaid()
			local prefix = inRaid and "raid" or "party"
			local any = false
			for i = 1, MAX_SLOTS do
				local btn = buttons[i]
				if btn and UnitExists(prefix .. i) and not UnitIsUnit(prefix .. i, "player") then
					btn:Show()
					any = true
				elseif btn and not btn.unit then
					btn:Hide()
				end
			end
			if any then
				panel:Show()
			end
		end
		for i = 1, MAX_SLOTS do
			local btn = CreateFrame("Button", "RC32RezBtn"..i, panel, "SecureActionButtonTemplate")
			btn:SetSize(DEFAULT_BUTTON_WIDTH, DEFAULT_BUTTON_HEIGHT)
			-- position set by RC32_RelayoutBattleRez below

			-- Outer frame border
			local outerBorder = btn:CreateTexture(nil, "BACKGROUND", nil, -2)
			outerBorder:SetPoint("TOPLEFT", btn, "TOPLEFT", -1, 1)
			outerBorder:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 1, -1)
			outerBorder:SetColorTexture(0, 0, 0, 1)

			-- Main background (will be tinted with class color)
			local bg = btn:CreateTexture(nil, "BACKGROUND")
			bg:SetAllPoints()
			bg:SetColorTexture(0.12, 0.12, 0.14, 0.95)
			btn.bg = bg

			-- Class color stripe on the left edge (Vuhdo-style indicator)
			local stripe = btn:CreateTexture(nil, "ARTWORK")
			stripe:SetPoint("TOPLEFT", btn, "TOPLEFT", 0, 0)
			stripe:SetPoint("BOTTOMLEFT", btn, "BOTTOMLEFT", 0, 0)
			stripe:SetWidth(5)
			stripe:SetColorTexture(0.5, 0.5, 0.5, 1)
			btn.stripe = stripe

			-- Subtle highlight gradient (top half lighter)
			local gloss = btn:CreateTexture(nil, "ARTWORK", nil, 1)
			gloss:SetPoint("TOPLEFT", btn, "TOPLEFT", 5, 0)
			gloss:SetPoint("TOPRIGHT", btn, "TOPRIGHT", 0, 0)
			gloss:SetHeight(DEFAULT_BUTTON_HEIGHT / 2)
			gloss:SetColorTexture(1, 1, 1, 0.06)

			-- Hover highlight
			local hl = btn:CreateTexture(nil, "HIGHLIGHT")
			hl:SetPoint("TOPLEFT", btn, "TOPLEFT", 5, 0)
			hl:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 0, 0)
			hl:SetColorTexture(1, 0.3, 0.3, 0.25)

			-- Name label (left-aligned, fills the button)
			local nameText = btn:CreateFontString(nil, "OVERLAY", "GameFontNormal")
			nameText:SetPoint("LEFT", btn, "LEFT", 10, 0)
			nameText:SetPoint("RIGHT", btn, "RIGHT", -8, 0)
			nameText:SetJustifyH("LEFT")
			nameText:SetWordWrap(false)
			nameText:SetText("")
			btn.text = nameText

			-- Store unit IDs for this slot (informational only)
			local partyUnit = "party"..i
			local raidUnit = "raid"..i

			-- Set FIXED secure attributes at creation (out of combat, safe to set).
			-- These NEVER change. Macro conditional [@unit,dead,help] picks the right target.
			btn:SetAttribute("type", "macro")
			btn:SetAttribute("macrotext", string.format(
				"/cast [@raid%d,dead,help][@party%d,dead,help] %s",
				i, i, rezSpell
			))
			btn:RegisterForClicks("AnyDown", "AnyUp")
			btn:RegisterForDrag("LeftButton")
			-- Shift+drag to move the panel (non-secure script, allowed)
			btn:SetScript("OnDragStart", function(self)
				-- StartMoving is blocked in combat (panel has secure children).
				if IsShiftKeyDown() and not InCombatLockdown() then panel:StartMoving() end
			end)
			btn:SetScript("OnDragStop", function(self)
				if not InCombatLockdown() then
					panel:StopMovingOrSizing()
				end
				if RC32CharacterData then
					local point, _, relPoint, x, y = panel:GetPoint(1)
					brData().pos = {point=point, relPoint=relPoint, x=x, y=y}
				end
			end)
			-- Start invisible via alpha (NOT Hide, because secure frames taint if Hide called in combat)
			btn:SetAlpha(0)

			-- Mouseover: show rez range, and distance when the API allows it.
			-- (UnitPosition/GetPlayerFacing return nil inside instances, so distance
			-- and any direction are only available in the open world.)
			btn:SetScript("OnEnter", function(self)
				if not self.unit or not UnitExists(self.unit) then return end
				GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
				GameTooltip:ClearLines()
				GameTooltip:AddLine(UnitName(self.unit) or "?", 1, 1, 1)
				if rezUnitInRange(self.unit) then
					GameTooltip:AddLine("|cFF00FF00In rez range|r")
				else
					GameTooltip:AddLine("|cFFFF4444Out of rez range|r")
				end
				local px, py = UnitPosition("player")
				local ux, uy = UnitPosition(self.unit)
				if px and ux then
					local dx, dy = ux - px, uy - py
					local dist = math.sqrt(dx * dx + dy * dy)
					GameTooltip:AddLine(string.format("Distance: ~%d yds", math.floor(dist + 0.5)), 0.8, 0.8, 0.8)
				else
					GameTooltip:AddLine("|cFF888888Distance only shown outside instances|r")
				end
				GameTooltip:Show()
			end)
			btn:SetScript("OnLeave", function()
				GameTooltip:Hide()
			end)

			buttons[i] = btn
		end

		-- Relayout buttons in a grid based on saved cols/rows settings.
		-- Panel dynamically shrinks to fit only visible (alpha-1) buttons.
		function RC32_RelayoutBattleRez(visibleCount)
			local cols = brData().cols or 5
			local rows = brData().rows or 5
			local bw = brData().btnWidth or DEFAULT_BUTTON_WIDTH
			local bh = brData().btnHeight or DEFAULT_BUTTON_HEIGHT
			if cols < 1 then cols = 1 end
			if rows < 1 then rows = 1 end
			local maxSlots = cols * rows
			if maxSlots > MAX_SLOTS then maxSlots = MAX_SLOTS end

			local sizeCount = visibleCount or maxSlots
			if sizeCount > maxSlots then sizeCount = maxSlots end
			if sizeCount < 1 then sizeCount = 1 end

			-- All frame operations guarded — parent panel inherits protection from secure children
			if not InCombatLockdown() then
				for i = 1, MAX_SLOTS do
					buttons[i]:ClearAllPoints()
					buttons[i]:SetSize(bw, bh)
					if i <= maxSlots then
						local col = (i - 1) % cols
						local row = math.floor((i - 1) / cols)
						local x = 8 + col * (bw + BUTTON_GAP)
						local y = -44 - row * (bh + BUTTON_GAP)
						buttons[i]:SetPoint("TOPLEFT", panel, "TOPLEFT", x, y)
					end
				end

				local usedCols = math.min(sizeCount, cols)
				local usedRows = math.ceil(sizeCount / cols)
				local newWidth = usedCols * bw + (usedCols - 1) * BUTTON_GAP + 16
				local newHeight = usedRows * (bh + BUTTON_GAP) + 50
				panel:SetSize(newWidth, newHeight)
			end
		end
		RC32_RelayoutBattleRez()

		-- Helper to set button visuals (class color stripe and background)
		local function setButtonPlayer(btn, name, classFile)
			local cc = RAID_CLASS_COLORS and RAID_CLASS_COLORS[classFile]
			if cc then
				btn.stripe:SetColorTexture(cc.r, cc.g, cc.b, 1)
				btn.bg:SetColorTexture(cc.r * 0.25, cc.g * 0.25, cc.b * 0.25, 0.95)
			else
				btn.stripe:SetColorTexture(0.5, 0.5, 0.5, 1)
				btn.bg:SetColorTexture(0.12, 0.12, 0.14, 0.95)
			end
			btn.text:SetText(name)
		end

		-- Update function: scans party/raid for dead members
		-- Each button[i] is permanently bound to party{i}/raid{i} via its fixed macrotext
		local testMode = false
		local function updateRezPanel()
			if testMode then return end -- skip real updates while testing
			if brData().enabled == false then
				safePanelHide()
				for i = 1, MAX_SLOTS do safeHideBtn(buttons[i]) end
				return
			end
			local inRaid = IsInRaid and IsInRaid()
			local scanMax = inRaid and 40 or 4
			local prefix = inRaid and "raid" or "party"
			local deadCount = 0

			for i = 1, MAX_SLOTS do
				local unit = prefix..i
				if i <= scanMax and UnitExists(unit) and RC32_True(UnitIsDeadOrGhost(unit)) and UnitIsPlayer(unit) and not UnitIsUnit(unit, "player") then
					local name = UnitName(unit) or "?"
					local _, unitClass = UnitClass(unit)
					setButtonPlayer(buttons[i], name, unitClass)
					safeShowBtn(buttons[i])
					buttons[i].unit = unit
					-- Dim immediately if already out of range (ticker keeps it updated).
					buttons[i]:SetAlpha(rezUnitInRange(unit) and 1.0 or 0.4)
					deadCount = deadCount + 1
				else
					safeHideBtn(buttons[i])
				end
			end

			-- Show full configured grid when anyone is dead (no dynamic shrinking)
			-- This prevents buttons at high slot indices from being off-screen
			if deadCount > 0 then
				RC32_RelayoutBattleRez() -- no arg = full grid size
				safePanelShow()
			else
				safePanelHide()
			end
		end

		-- Keep out-of-range dead players dimmed as you (or they) move. SetAlpha is
		-- not protected, so this is safe in combat. Class colour is preserved; only
		-- the button's alpha changes.
		local DIM_ALPHA = 0.4
		local function refreshRezRangeDim()
			if brData().enabled == false then return end
			for i = 1, MAX_SLOTS do
				local btn = buttons[i]
				if btn and btn.unit then
					btn:SetAlpha(rezUnitInRange(btn.unit) and 1.0 or DIM_ALPHA)
				end
			end
		end
		if C_Timer and C_Timer.NewTicker then
			C_Timer.NewTicker(0.25, refreshRezRangeDim)
		end

		-- Apply saved position
		-- The panel parents SecureActionButtonTemplate buttons, so it inherits
		-- their protection: ClearAllPoints/SetPoint on it are BLOCKED in combat.
		-- If we're locked down, remember it and re-apply on PLAYER_REGEN_ENABLED.
		function RC32_RefreshBattleRezPos()
			if brData().pos then
				local pos = brData().pos
				C_Timer.After(0, function()
					if InCombatLockdown() then
						RC32_battleRezPosPending = true
						return
					end
					RC32_battleRezPosPending = false
					panel:ClearAllPoints()
					panel:SetPoint(pos.point, UIParent, pos.relPoint, pos.x, pos.y)
				end)
			end
		end

		-- Events for death detection
		local ef = CreateFrame("Frame")
		ef:RegisterEvent("UNIT_HEALTH")
		ef:RegisterEvent("UNIT_FLAGS")
		ef:RegisterEvent("GROUP_ROSTER_UPDATE")
		ef:RegisterEvent("PLAYER_ENTERING_WORLD")
		ef:RegisterEvent("PLAYER_REGEN_ENABLED")
		ef:RegisterEvent("PLAYER_REGEN_DISABLED")
		-- Additional death detection events for MoP Classic compatibility
		pcall(function() ef:RegisterEvent("UNIT_HEALTH_FREQUENT") end) -- MoP variant
		pcall(function() ef:RegisterEvent("PARTY_MEMBER_DISABLE") end) -- party member dies
		pcall(function() ef:RegisterEvent("PARTY_MEMBER_ENABLE") end)  -- party member rezzes
		pcall(function() ef:RegisterEvent("UNIT_CONNECTION") end)      -- disconnect
		pcall(function() ef:RegisterEvent("INCOMING_RESURRECT_CHANGED") end)
		pcall(function() ef:RegisterEvent("UNIT_AURA") end)            -- aura changes on death
		-- Retail and WoW Forever don't let addons use the combat log. Even trying
		-- to register it is a forbidden action there: the game puts up its
		-- "blocked from an action only available to the Blizzard UI" popup, and
		-- pcall doesn't stop that. So it's not attempted on those clients; the
		-- OnUpdate scan below catches deaths anyway.
		if not RC32_MODERN_UI then
			pcall(ef.RegisterEvent, ef, "COMBAT_LOG_EVENT_UNFILTERED")
		end
		ef:SetScript("OnEvent", function(self, event, ...)
			if event == "PLAYER_REGEN_DISABLED" and RC32_ArmBattleRez then
				RC32_ArmBattleRez()
			end
			-- Combat ended: apply any position change we had to skip while locked down.
			if event == "PLAYER_REGEN_ENABLED" and RC32_battleRezPosPending then
				RC32_battleRezPosPending = false
				if RC32_RefreshBattleRezPos then RC32_RefreshBattleRezPos() end
			end
			if event == "COMBAT_LOG_EVENT_UNFILTERED" then
				-- Only trigger on death-related combat log events
				local _, subEvent = CombatLogGetCurrentEventInfo and CombatLogGetCurrentEventInfo() or select(1, ...)
				if not subEvent then subEvent = select(2, ...) end
				if subEvent == "UNIT_DIED" or subEvent == "UNIT_DESTROYED" or subEvent == "SPELL_RESURRECT" then
					updateRezPanel()
				end
			else
				updateRezPanel()
			end
		end)

		-- Fast OnUpdate scanner (0.2s) to catch deaths that events miss
		local accum = 0
		ef:SetScript("OnUpdate", function(self, elapsed)
			accum = accum + elapsed
			if accum >= 0.2 then
				accum = 0
				updateRezPanel()
			end
		end)

		-- Slash command for test mode
		SLASH_RCREZ1 = "/rcrez"
		SlashCmdList["RCREZ"] = function(msg)
			msg = (msg or ""):lower()
			msg = msg:gsub("^%s+", ""):gsub("%s+$", "")
			if msg == "test" then
				testMode = true
				local fakeNames = {
					{"Healbot",   "PRIEST"},
					{"Tankzilla", "WARRIOR"},
					{"Pewpew",    "MAGE"},
					{"Stabby",    "ROGUE"},
					{"Sneaky",    "HUNTER"},
					{"Zappy",     "SHAMAN"},
					{"Bubbles",   "PALADIN"},
					{"Doomguy",   "WARLOCK"},
				}
				for i = 1, MAX_SLOTS do
					if fakeNames[i] then
						setButtonPlayer(buttons[i], fakeNames[i][1], fakeNames[i][2])
						safeShowBtn(buttons[i])
					else
						safeHideBtn(buttons[i])
					end
				end
				safePanelShow()
				print("|cFF00FF00[RCDiabloOrbs]|r Battle Rez |cFFFFCC00TEST MODE|r active. Spell: |cFFFFCC00" .. rezSpell .. "|r")
				print("  Type |cFFFFCC00/rcrez hide|r to dismiss and resume normal operation.")
			elseif msg == "hide" or msg == "off" then
				testMode = false
				for i = 1, MAX_SLOTS do safeHideBtn(buttons[i]) end
				safePanelHide()
				updateRezPanel()
				print("|cFF00FF00[RCDiabloOrbs]|r Battle Rez test mode disabled.")
			else
				print("|cFFFFCC00[RCDiabloOrbs Battle Rez]|r - Spell: |cFFFFCC00" .. rezSpell .. "|r")
				print("  |cFFFFCC00/rcrez test|r - Show test panel with fake dead players")
				print("  |cFFFFCC00/rcrez hide|r - Dismiss test panel")
				print("  Shift+drag the panel to reposition it.")
			end
		end

		-- Battle Rez Options popup (anchored to right of main menu)
		local optionsFrame = CreateFrame("Frame", "RC32BattleRezOptions", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
		optionsFrame:SetSize(240, 500)
		optionsFrame:SetFrameStrata("DIALOG")
		if optionsFrame.SetBackdrop then
			optionsFrame:SetBackdrop({
				bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
				edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Gold-Border",
				tile = true, tileSize = 32, edgeSize = 16,
				insets = { left = 5, right = 5, top = 5, bottom = 5 }
			})
		end
		optionsFrame:Hide()

		-- Title
		local optTitle = optionsFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
		optTitle:SetPoint("TOP", optionsFrame, "TOP", 0, -14)
		optTitle:SetText("|cFFFF4444Battle Rez Options|r")

		-- Spell info line
		local spellInfo = optionsFrame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		spellInfo:SetPoint("TOP", optTitle, "BOTTOM", 0, -8)
		spellInfo:SetText("Spell: |cFFFFCC00" .. rezSpell .. "|r")

		-- Enable checkbox
		local enableCheck = CreateFrame("CheckButton", "RC32BattleRezEnableCheck", optionsFrame, "UICheckButtonTemplate")
		enableCheck:SetPoint("TOPLEFT", optionsFrame, "TOPLEFT", 15, -55)
		enableCheck.text = enableCheck:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		enableCheck.text:SetPoint("LEFT", enableCheck, "RIGHT", 2, 0)
		enableCheck.text:SetText("Enable Battle Rez Panel")
		enableCheck:SetScript("OnShow", function(self)
			self:SetChecked(brData().enabled ~= false)
		end)
		enableCheck:SetScript("OnClick", function(self)
			if not RC32CharacterData then RC32CharacterData = {} end
			brData().enabled = self:GetChecked()
			if not self:GetChecked() then
				safePanelHide()
				for i = 1, MAX_SLOTS do safeHideBtn(buttons[i]) end
			else
				updateRezPanel()
			end
		end)

		-- Test Mode button
		local testBtn = CreateFrame("Button", nil, optionsFrame, "UIPanelButtonTemplate")
		testBtn:SetSize(180, 24)
		testBtn:SetPoint("TOP", enableCheck, "BOTTOM", 70, -8)
		testBtn:SetText("Toggle Test Mode")
		testBtn:SetScript("OnClick", function()
			if testMode then
				testMode = false
				for i = 1, MAX_SLOTS do safeHideBtn(buttons[i]) end
				safePanelHide()
				updateRezPanel()
				print("|cFF00FF00[RCDiabloOrbs]|r Battle Rez test mode disabled.")
			else
				testMode = true
				local fakeNames = {
					{"Healbot", "PRIEST"}, {"Tankzilla", "WARRIOR"},
					{"Pewpew", "MAGE"}, {"Stabby", "ROGUE"},
					{"Sneaky", "HUNTER"}, {"Zappy", "SHAMAN"},
					{"Bubbles", "PALADIN"}, {"Doomguy", "WARLOCK"},
				}
				for i = 1, MAX_SLOTS do
					if fakeNames[i] then
						setButtonPlayer(buttons[i], fakeNames[i][1], fakeNames[i][2])
						safeShowBtn(buttons[i])
					else
						safeHideBtn(buttons[i])
					end
				end
				safePanelShow()
				print("|cFF00FF00[RCDiabloOrbs]|r Battle Rez test mode enabled.")
			end
		end)

		-- Columns slider
		local colsSlider = CreateFrame("Slider", "RC32BattleRezColsSlider", optionsFrame, "OptionsSliderTemplate")
		colsSlider:SetPoint("TOP", testBtn, "BOTTOM", 0, -24)
		colsSlider:SetWidth(180)
		colsSlider:SetMinMaxValues(1, 8)
		colsSlider:SetValueStep(1)
		colsSlider:SetObeyStepOnDrag(true)
		_G[colsSlider:GetName().."Low"]:SetText("1")
		_G[colsSlider:GetName().."High"]:SetText("8")
		local colsLabel = _G[colsSlider:GetName().."Text"]
		colsSlider:SetScript("OnShow", function(self)
			local v = brData().cols or 5
			self:SetValue(v)
			colsLabel:SetText("Columns: "..v)
		end)
		colsSlider:SetScript("OnValueChanged", function(self, value)
			value = math.floor(value + 0.5)
			brData().cols = value
			colsLabel:SetText("Columns: "..value)
			if RC32_RelayoutBattleRez then RC32_RelayoutBattleRez() end
		end)

		-- Rows slider
		local rowsSlider = CreateFrame("Slider", "RC32BattleRezRowsSlider", optionsFrame, "OptionsSliderTemplate")
		rowsSlider:SetPoint("TOP", colsSlider, "BOTTOM", 0, -22)
		rowsSlider:SetWidth(180)
		rowsSlider:SetMinMaxValues(1, 40)
		rowsSlider:SetValueStep(1)
		rowsSlider:SetObeyStepOnDrag(true)
		_G[rowsSlider:GetName().."Low"]:SetText("1")
		_G[rowsSlider:GetName().."High"]:SetText("40")
		local rowsLabel = _G[rowsSlider:GetName().."Text"]
		rowsSlider:SetScript("OnShow", function(self)
			local v = brData().rows or 5
			self:SetValue(v)
			rowsLabel:SetText("Rows: "..v)
		end)
		rowsSlider:SetScript("OnValueChanged", function(self, value)
			value = math.floor(value + 0.5)
			brData().rows = value
			rowsLabel:SetText("Rows: "..value)
			if RC32_RelayoutBattleRez then RC32_RelayoutBattleRez() end
		end)

		-- Width slider
		local widthSlider = CreateFrame("Slider", "RC32BattleRezWidthSlider", optionsFrame, "OptionsSliderTemplate")
		widthSlider:SetPoint("TOP", rowsSlider, "BOTTOM", 0, -22)
		widthSlider:SetWidth(180)
		widthSlider:SetMinMaxValues(60, 260)
		widthSlider:SetValueStep(5)
		widthSlider:SetObeyStepOnDrag(true)
		_G[widthSlider:GetName().."Low"]:SetText("60")
		_G[widthSlider:GetName().."High"]:SetText("260")
		local widthLabel = _G[widthSlider:GetName().."Text"]
		widthSlider:SetScript("OnShow", function(self)
			local v = brData().btnWidth or DEFAULT_BUTTON_WIDTH
			self:SetValue(v); widthLabel:SetText("Width: "..v)
		end)
		widthSlider:SetScript("OnValueChanged", function(self, value)
			value = math.floor(value/5 + 0.5) * 5
			brData().btnWidth = value
			widthLabel:SetText("Width: "..value)
			if RC32_RelayoutBattleRez then RC32_RelayoutBattleRez() end
		end)

		-- Height slider
		local heightSlider = CreateFrame("Slider", "RC32BattleRezHeightSlider", optionsFrame, "OptionsSliderTemplate")
		heightSlider:SetPoint("TOP", widthSlider, "BOTTOM", 0, -22)
		heightSlider:SetWidth(180)
		heightSlider:SetMinMaxValues(16, 48)
		heightSlider:SetValueStep(2)
		heightSlider:SetObeyStepOnDrag(true)
		_G[heightSlider:GetName().."Low"]:SetText("16")
		_G[heightSlider:GetName().."High"]:SetText("48")
		local heightLabel = _G[heightSlider:GetName().."Text"]
		heightSlider:SetScript("OnShow", function(self)
			local v = brData().btnHeight or DEFAULT_BUTTON_HEIGHT
			self:SetValue(v); heightLabel:SetText("Height: "..v)
		end)
		heightSlider:SetScript("OnValueChanged", function(self, value)
			value = math.floor(value/2 + 0.5) * 2
			brData().btnHeight = value
			heightLabel:SetText("Height: "..value)
			if RC32_RelayoutBattleRez then RC32_RelayoutBattleRez() end
		end)

		-- Reset Position button
		local resetBtn = CreateFrame("Button", nil, optionsFrame, "UIPanelButtonTemplate")
		resetBtn:SetSize(180, 24)
		resetBtn:SetPoint("TOP", heightSlider, "BOTTOM", 0, -14)
		resetBtn:SetText("Reset Panel Position")
		resetBtn:SetScript("OnClick", function()
			if InCombatLockdown() then
				print("|cFF00FF00[RCDiabloOrbs]|r Can't reposition the Battle Rez panel in combat - try again afterwards.")
				return
			end
			brData().pos = nil
			panel:ClearAllPoints()
			-- Anchor to the left of ElvUI main action bar if available, else default
		if _G["ElvUI_Bar1"] then
			panel:SetPoint("RIGHT", _G["ElvUI_Bar1"], "LEFT", -10, 0)
		else
			panel:SetPoint("BOTTOM", UIParent, "BOTTOM", -300, 150)
		end
			print("|cFF00FF00[RCDiabloOrbs]|r Battle Rez panel position reset.")
		end)

		-- Help text
		local helpText = optionsFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
		helpText:SetPoint("BOTTOM", optionsFrame, "BOTTOM", 0, 40)
		helpText:SetWidth(200)
		helpText:SetJustifyH("CENTER")
		helpText:SetText("|cFF888888Shift+drag the Battle Rez\npanel to reposition it.|r")

		-- Close button
		local closeBtn = CreateFrame("Button", nil, optionsFrame, "UIPanelButtonTemplate")
		closeBtn:SetSize(80, 22)
		closeBtn:SetPoint("BOTTOM", optionsFrame, "BOTTOM", 0, 12)
		closeBtn:SetText("Close")
		closeBtn:SetScript("OnClick", function() optionsFrame:Hide() end)

		-- Toggle function called by the menu button
		function RC32_ToggleBattleRezOptions()
			if optionsFrame:IsShown() then
				optionsFrame:Hide()
			else
				-- Anchor to the right of RC32GUI
				optionsFrame:ClearAllPoints()
				if RC32GUI and RC32GUI:IsShown() then
					optionsFrame:SetPoint("TOPLEFT", RC32GUI, "TOPRIGHT", 5, 0)
				else
					optionsFrame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
				end
				optionsFrame:Show()
			end
		end
	end
end


-- Pet missing warning flash
local RC32_petWarning = CreateFrame("Frame", "RC32PetWarning", UIParent)
RC32_petWarning:SetSize(400, 60)
RC32_petWarning:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 350)
RC32_petWarning:SetFrameStrata("HIGH")
RC32_petWarning:Hide()

-- X close button on the pet warning
local petWarningClose = CreateFrame("Button", nil, RC32_petWarning)
petWarningClose:SetSize(20, 20)
petWarningClose:SetPoint("TOPRIGHT", RC32_petWarning, "TOPRIGHT", -2, -2)
petWarningClose:SetNormalTexture("Interface\\Buttons\\UI-Panel-MinimizeButton-Up")
petWarningClose:SetPushedTexture("Interface\\Buttons\\UI-Panel-MinimizeButton-Down")
petWarningClose:SetHighlightTexture("Interface\\Buttons\\UI-Panel-MinimizeButton-Highlight")
petWarningClose:SetScript("OnClick", function()
    RC32CharacterData.petWarningEnabled = false
    RC32_petWarning:Hide()
    RC32_petWarningAnim:Stop()
    if ShowPetWarningCheckButton then ShowPetWarningCheckButton:SetChecked(false) end
    print("|cFF00FF00[RCDiabloOrbs]|r Pet warning disabled. Re-enable in the menu options.")
end)

local RC32_petWarningBG = RC32_petWarning:CreateTexture(nil, "BACKGROUND")
RC32_petWarningBG:SetAllPoints(RC32_petWarning)
RC32_petWarningBG:SetColorTexture(0.6, 0.1, 0.1, 0.85)

local RC32_petWarningText = RC32_petWarning:CreateFontString(nil, "OVERLAY")
RC32_petWarningText:SetFont(RC32CharacterData and RC32CharacterData.font or "Fonts\\FRIZQT__.TTF", 20, "THINOUTLINE")
RC32_petWarningText:SetAllPoints(RC32_petWarning)
RC32_petWarningText:SetJustifyH("CENTER")
RC32_petWarningText:SetJustifyV("MIDDLE")
RC32_petWarningText:SetText("⚠ No Pet!")

-- Flash animation
RC32_petWarningAnim = RC32_petWarning:CreateAnimationGroup()
RC32_petWarningAnim:SetLooping("REPEAT")
local RC32_petWarningFadeOut = RC32_petWarningAnim:CreateAnimation("Alpha")
RC32_petWarningFadeOut:SetFromAlpha(1)
RC32_petWarningFadeOut:SetToAlpha(0.2)
RC32_petWarningFadeOut:SetDuration(0.6)
RC32_petWarningFadeOut:SetOrder(1)
local RC32_petWarningFadeIn = RC32_petWarningAnim:CreateAnimation("Alpha")
RC32_petWarningFadeIn:SetFromAlpha(0.2)
RC32_petWarningFadeIn:SetToAlpha(1)
RC32_petWarningFadeIn:SetDuration(0.6)
RC32_petWarningFadeIn:SetOrder(2)

local function RC32_IsPetClass()
    local class = RC32className
    -- Only classes that ALWAYS have a permanent pet
    if class == "Hunter" or class == "Warlock" then return true end
    -- DKs are NOT auto-detected (only Unholy has a permanent pet and
    -- spec detection is unreliable in MoP Classic).
    -- DK players can manually enable via the "Show Pet Warning" checkbox.
    return false
end

-- Classes that can have a pet and therefore get the Yes/No reminder dialog.
-- Broader than RC32_IsPetClass() (which is only the always-pet classes used for
-- auto-enabling): this also includes DK, since only some DK specs have a pet.
local function RC32_ClassGetsPetDialog()
    local class = RC32className
    return class == "Hunter" or class == "Warlock"
        or class == "Deathknight" or class == "Death Knight" or class == "DEATHKNIGHT"
end

-- Reminder dialog: asks pet classes (Hunter, Warlock, DK) whether to show the pet warning
local RC32_specSwapPopup = CreateFrame("Frame", "RC32SpecSwapPopup", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
RC32_specSwapPopup:SetSize(300, 80)
RC32_specSwapPopup:SetPoint("TOP", UIParent, "TOP", 0, -200)
RC32_specSwapPopup:SetFrameStrata("DIALOG")
RC32_specSwapPopup:Hide()
RC32_specSwapPopup:SetBackdrop({
    bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
    edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Gold-Border",
    tile = true, tileSize = 32, edgeSize = 16,
    insets = { left = 5, right = 5, top = 5, bottom = 5 }
})

local specPopupText = RC32_specSwapPopup:CreateFontString(nil, "OVERLAY", "GameFontNormal")
specPopupText:SetPoint("TOP", RC32_specSwapPopup, "TOP", 0, -12)
specPopupText:SetWidth(270)
specPopupText:SetText("|cFFFF6600Enable pet reminder for this spec?|r")

local specPopupYes = CreateFrame("Button", nil, RC32_specSwapPopup, "UIPanelButtonTemplate")
specPopupYes:SetSize(80, 22)
specPopupYes:SetPoint("BOTTOMLEFT", RC32_specSwapPopup, "BOTTOMLEFT", 40, 10)
specPopupYes:SetText("Yes")
specPopupYes:SetScript("OnClick", function()
    RC32CharacterData.petWarningEnabled = true
    if ShowPetWarningCheckButton then ShowPetWarningCheckButton:SetChecked(true) end
    RC32_UpdatePetWarning()
    RC32_specSwapPopup:Hide()
end)

local specPopupNo = CreateFrame("Button", nil, RC32_specSwapPopup, "UIPanelButtonTemplate")
specPopupNo:SetSize(80, 22)
specPopupNo:SetPoint("BOTTOMRIGHT", RC32_specSwapPopup, "BOTTOMRIGHT", -40, 10)
specPopupNo:SetText("No")
specPopupNo:SetScript("OnClick", function()
    RC32CharacterData.petWarningEnabled = false
    if ShowPetWarningCheckButton then ShowPetWarningCheckButton:SetChecked(false) end
    RC32_petWarning:Hide()
    RC32_petWarningAnim:Stop()
    RC32_specSwapPopup:Hide()
end)

local RC32_loginTime = GetTime()

function RC32_ShowSpecSwapPopup(fromLogin)
    -- Show for any pet class (Hunter, Warlock, Death Knight)
    if not RC32_ClassGetsPetDialog() then return end
    -- Spec-change triggers are suppressed for 10s after login/reload/zone-in to
    -- avoid the game's own initialization spec events. A deliberate login trigger
    -- (fromLogin) is allowed through.
    if not fromLogin and (GetTime() - RC32_loginTime < 10) then return end
    RC32_specSwapPopup:Show()
    -- Auto-hide after 10 seconds if no response
    C_Timer.After(10, function()
        if RC32_specSwapPopup:IsShown() then
            RC32_specSwapPopup:Hide()
        end
    end)
end

function RC32_UpdatePetWarning()
    if RC32CharacterData and RC32CharacterData.petWarningEnabled == false then
        RC32_petWarning:Hide()
        RC32_petWarningAnim:Stop()
        return
    end
    -- Show for auto-pet classes (Hunter, Warlock) OR if user manually enabled
    local isPetClass = RC32_IsPetClass()
    local manuallyEnabled = RC32CharacterData and RC32CharacterData.petWarningEnabled == true and not isPetClass
    if not isPetClass and not manuallyEnabled then
        RC32_petWarning:Hide()
        RC32_petWarningAnim:Stop()
        return
    end
    if UnitExists("pet") or IsMounted() then
        RC32_petWarning:Hide()
        RC32_petWarningAnim:Stop()
    else
        -- Build label based on class
        local label = "⚠ No Pet!"
        if RC32className == "Hunter" then label = "⚠ Summon your pet!"
        elseif RC32className == "Warlock" then label = "⚠ Summon your demon!"
        elseif RC32className == "Deathknight" or RC32className == "Death Knight" or RC32className == "DEATHKNIGHT" then
            label = "⚠ Raise Dead!"
        end
        RC32_petWarningText:SetText(label)
        RC32_petWarning:Show()
        RC32_petWarningAnim:Play()
    end
end


-- Track Combat: the health orb (and the pet orb's health half) wear the combat
-- colors during a fight and the normal ones outside it. One function decides,
-- from whether there's a fight right now, so ticking the box out of combat
-- doesn't turn the orb red.
RC32_inCombat = InCombatLockdown and InCombatLockdown() and true or false
function RC32_ApplyCombatColor()
	if not (RC32CharacterData and RC32CharacterData.combat and healthOrb) then return end
	local c = RC32CharacterData
	if c.combat.enabled and RC32_inCombat then
		RC32UpdateOrbColor(healthOrb, c.combat.orbColor, c.combat.galaxy, c.combat.font1, c.combat.font2)
		local r, g, b = safeColor(c.combat.orbColor)
		if petOrb then petOrb.filling1:SetVertexColor(r, g, b, 1) end
	else
		RC32UpdateOrbColor(healthOrb, c.healthOrb.orbColor, c.healthOrb.galaxy, c.healthOrb.font1, c.healthOrb.font2)
		local r, g, b = safeColor(c.healthOrb.orbColor)
		if petOrb then petOrb.filling1:SetVertexColor(r, g, b, 1) end
	end
end

local eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("ADDON_LOADED")
eventFrame:RegisterEvent("VARIABLES_LOADED")
eventFrame:RegisterEvent("UNIT_ENTERED_VEHICLE")
eventFrame:RegisterEvent("UNIT_EXITED_VEHICLE")
eventFrame:RegisterEvent("PLAYER_REGEN_DISABLED")
eventFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
eventFrame:RegisterEvent("UNIT_PET")
eventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
eventFrame:RegisterEvent("PLAYER_MOUNT_DISPLAY_CHANGED")
eventFrame:RegisterEvent("PLAYER_ALIVE")
if RC32_IS_MOP_OR_LATER then
	pcall(function() eventFrame:RegisterEvent("PLAYER_SPECIALIZATION_CHANGED") end)
	pcall(function() eventFrame:RegisterEvent("ACTIVE_TALENT_GROUP_CHANGED") end)
	pcall(function() eventFrame:RegisterEvent("PLAYER_TALENT_UPDATE") end)
end
if RC32className == "Druid" then
	eventFrame:RegisterEvent("UPDATE_SHAPESHIFT_FORM")
end

local flagHide_PetFrame = false
function eventFrame:OnEvent(event,arg1,arg2)
	if event == "ADDON_LOADED" then
		-- This event fires for every addon that loads, Blizzard's own load-on-
		-- demand ones included, at login and later (in combat too). Only this
		-- addon's own load matters: its saved settings are ready then. Setting
		-- everything up again for each of the others re-did the Blizzard player
		-- frame, the orb scales and the pet orb at moments the game doesn't allow.
		if arg1 ~= RC32_ADDON_NAME then return end
		self:UnregisterEvent("ADDON_LOADED")
		checkDefaultsFromMemory()
		handlePlayerFrame(RC32CharacterData.defaultPlayerFrame.show)
		updateColorsFromMemory()
		UpdateOrbTextures()
		-- Health orb color is already set by updateColorsFromMemory() using class color
		local colorTable
		if RC32className == "Druid" then
			checkShapeShiftInfo()
		else
			RC32UpdateOrbColor(manaOrb,RC32CharacterData.manaOrb.orbColor,RC32CharacterData.manaOrb.galaxy,RC32CharacterData.manaOrb.font1,RC32CharacterData.manaOrb.font2)
		end
		-- Load saved menu background (also sets border color)
		if RC32AccountData and RC32AccountData.menuBackground then
			RC32_SetMenuBackground(RC32AccountData.menuBackground)
		else
			RC32_SetMenuBackground(1) -- Default to Chicken with white border
		end
		RC32GUI:Hide()
			-- Refresh DoT tracker positions from saved data
			if RC32_RefreshDotPositions then RC32_RefreshDotPositions() end
			-- Refresh Battle Rez panel position from saved data
			if RC32_RefreshBattleRezPos then RC32_RefreshBattleRezPos() end
			if RC32_RelayoutBattleRez then RC32_RelayoutBattleRez() end
			-- Show welcome popup after a short delay (to ensure UI is ready)
			C_Timer.After(1.5, function()
				RC32_ShowWelcomePopupOnLogin()
			end)
	elseif event == "VARIABLES_LOADED" then
		RC32MiniMapButtonPosition_LoadFromDefaults()
	elseif event == "UNIT_ENTERED_VEHICLE" then
		if arg1 == "player" then
			vehicleInUse = 1
			previousPowerValue = 0
			previousHealthValue = 0
		end
	elseif event == "UNIT_EXITED_VEHICLE" then
		if arg1 == "player" then
			vehicleInUse = 0
			previousHealthValue = 0
			previousPowerValue = 0
		end
	elseif event == "PLAYER_REGEN_DISABLED" then
		RC32_inCombat = true
		if RC32CharacterData.combat.enabled then RC32_ApplyCombatColor() end
	elseif event == "PLAYER_REGEN_ENABLED" then
		RC32_inCombat = false
		if RC32CharacterData.combat.enabled then RC32_ApplyCombatColor() end
	elseif event == "UPDATE_SHAPESHIFT_FORM" then
		checkShapeShiftInfo()
	elseif event == "UNIT_PET" then
		local name,realm = UnitName("pet")
		if not name then
			petOrb:SetScript("OnUpdate",nil)
		else
			petOrb:SetScript("OnUpdate",updatePetValues)
			previousPetHealth = RC32_Readable(UnitHealth("pet"), 0)
			previousPetPower = RC32_Readable(UnitPower("pet"), 0)
		end
		RC32_UpdatePetWarning()
	elseif event == "PLAYER_ENTERING_WORLD" then
		RC32_loginTime = GetTime()
		RC32_UpdatePetWarning()
		-- Detect a real login/reload (not every zone change) so the DK Yes/No
		-- dialog only appears at login. arg1 = isInitialLogin, arg2 = isReloadingUi.
		local isInitialLogin, isReloadingUi = arg1, arg2
		local isStartup
		if isInitialLogin == nil and isReloadingUi == nil then
			isStartup = not RC32_specPopupDidStartup
		else
			isStartup = (isInitialLogin == true) or (isReloadingUi == true)
		end
		if isStartup then RC32_specPopupDidStartup = true end
		C_Timer.After(3, function()
			RC32_UpdatePetWarning()
			-- Show the Yes/No dialog at login (DK-only guard is inside the function).
			if isStartup then RC32_ShowSpecSwapPopup(true) end
		end)
	elseif event == "PLAYER_ALIVE" then
		RC32_UpdatePetWarning()
	elseif event == "PLAYER_SPECIALIZATION_CHANGED" or event == "ACTIVE_TALENT_GROUP_CHANGED" then
		-- Real spec swap: refresh banner AND offer the Yes/No dialog.
		RC32_UpdatePetWarning()
		RC32_ShowSpecSwapPopup()
	elseif event == "PLAYER_TALENT_UPDATE" then
		-- Talent tweak is not a spec swap: refresh the banner only, no dialog.
		RC32_UpdatePetWarning()
	elseif event == "PLAYER_MOUNT_DISPLAY_CHANGED" then
		RC32_UpdatePetWarning()
	end
end

eventFrame:SetScript("OnEvent",eventFrame.OnEvent)

-- The newer settings, each with one function that the slash commands and the
-- game's options page (RC32Options.lua) both use. "say" prints the result in chat.
function RC32_GetSwirls()
	return RC32CharacterData.swirls == "clipped" and "clipped" or "classic"
end
function RC32_SetSwirls(style, say)
	RC32CharacterData.swirls = (style == "clipped") and "clipped" or "classic"
	if not say then return end
	if RC32CharacterData.swirls == "clipped" then
		print("|cFF00FF00[RCDiabloOrbs]|r Swirls: only over the filled part of the orb.")
	else
		print("|cFF00FF00[RCDiabloOrbs]|r Swirls: classic, over the whole orb, fading as it empties.")
	end
end
function RC32_HasPowerTracker()
	return (powerFrame or segmentedPowerTracker) and true or false
end
function RC32_HasPowerNumberBox()
	return powerFrame and true or false
end
function RC32_SetPowerStyle(style, say)
	RC32CharacterData.powerFrame.style = (style == "segments") and "segments" or "number"
	RC32_ApplyPowerStyle()
	if not say then return end
	if not RC32_HasPowerTracker() then
		print("|cFF00FF00[RCDiabloOrbs]|r This class has no power tracker.")
	elseif RC32_PowerStyle() == "number" then
		print("|cFF00FF00[RCDiabloOrbs]|r Power tracker: the number box beside the mana orb (Shift+drag to move it).")
	else
		print("|cFF00FF00[RCDiabloOrbs]|r Power tracker: the segments around the health orb.")
	end
end
function RC32_GetGlow()
	return RC32_GlowWanted()
end
-- /rcm glowtune: change one placement value, or with no key put them all back
function RC32_SetGlowTune(key, value)
	if not RC32AccountData then RC32AccountData = {} end
	if key == nil then
		RC32AccountData.glowTune = nil
	else
		if type(value) ~= "number" then return end
		RC32AccountData.glowTune = RC32AccountData.glowTune or {}
		RC32AccountData.glowTune[key] = value
	end
	for _, orb in ipairs({ healthOrb, manaOrb }) do
		if orb and orb.glow then RC32_SetGlowModel(orb.glow) end
	end
end
function RC32_SetGlow(on, say)
	on = on and true or false
	RC32CharacterData.glow = on
	local shown = false
	for _, orb in ipairs({ healthOrb, manaOrb }) do
		if orb and orb.glow and RC32_SetGlowModel(orb.glow) then
			shown = true
		end
	end
	if not say then return end
	if not on then
		print("|cFF00FF00[RCDiabloOrbs]|r Orb glow: off.")
	elseif shown then
		print("|cFF00FF00[RCDiabloOrbs]|r Orb glow: on.")
	else
		print("|cFF00FF00[RCDiabloOrbs]|r Orb glow: on, but this game client doesn't have the glow effect, so nothing is drawn.")
	end
end

--slash command method	
local function CommandFunc(cmd)
	if cmd == "disable" then
		healthOrb:SetScript("OnUpdate",nil)
		manaOrb:SetScript("OnUpdate",nil)
		healthOrb:Hide()
		manaOrb:Hide()
	elseif cmd == "enable" then
		healthOrb:SetScript("OnUpdate",monitorHealth)
		manaOrb:SetScript("OnUpdate",monitorPower)
		healthOrb:Show()
		manaOrb:Show()
	elseif cmd == "swirls" or cmd == "swirls classic" or cmd == "swirls clipped" then
		local want = cmd:match("^swirls%s+(%a+)$")
		if not want then want = RC32_GetSwirls() == "clipped" and "classic" or "clipped" end
		RC32_SetSwirls(want, true)
	elseif cmd == "power" or cmd == "power number" or cmd == "power segments" then
		local want = cmd:match("^power%s+(%a+)$")
		if not want then want = RC32_PowerStyle() == "number" and "segments" or "number" end
		RC32_SetPowerStyle(want, true)
	elseif cmd == "glow" or cmd == "glow on" or cmd == "glow off" then
		local want = cmd:match("^glow%s+(%a+)$")
		local on
		if want then on = (want == "on") else on = not RC32_GetGlow() end
		RC32_SetGlow(on, true)
	elseif cmd == "options" or cmd == "config" or cmd == "settings" then
		if RC32_OpenGameOptions then RC32_OpenGameOptions() end
	elseif cmd == "ep" or cmd:match("^ep%s") then
		local want = cmd:match("^ep%s+(%a+)")
		local on
		if want == "on" or want == "off" then on = (want == "on") else on = not RC32_GetExtraPower("enabled") end
		RC32_SetExtraPower("enabled", on)
		print("|cFF00FF00[RCDiabloOrbs]|r Extra power orb: " .. (on and "on (rage left, energy right; Shift+drag to move)." or "off."))
	elseif cmd == "glowtune" then
		if RC32_ToggleGlowTuner then RC32_ToggleGlowTuner() end
	elseif cmd == "debug" then
		local function show(label, fn, ...)
			local res = { pcall(fn, ...) }
			local out = {}
			for i = 2, #res do out[#out + 1] = RC32_Secret(res[i]) and "<hidden>" or tostring(res[i]) end
			print("  " .. label .. ": " .. (res[1] and table.concat(out, ", ") or ("error: " .. tostring(res[2]))))
		end
		print("|cFF00FF00[RCDiabloOrbs]|r debug (" .. tostring(RC32className) .. ", interface " .. tostring(RC32_TOC_VERSION) .. ", " .. (RC32_inCombat and "in combat" or "out of combat") .. ")")
		show("main resource per the game", UnitPowerType, "player")
		show("resource the orb uses", RC32_PlayerPowerType)
		show("form slot", GetShapeshiftForm)
		print("  form spell: " .. tostring(RC32_FormState.spell))
		show("power (default)", UnitPower, "player")
		show("mana", UnitPower, "player", 0)
		show("rage", UnitPower, "player", 1)
		show("energy", UnitPower, "player", 3)
		show("energy max", UnitPowerMax, "player", 3)
		show("combo points", UnitPower, "player", 4)
		show("health", UnitHealth, "player")
		print("  DoT tracker in combat: " .. tostring(RC32_AuraState.generic))
		print("  glow wanted: " .. tostring(RC32_GlowWanted()) .. ", power tracker: " .. tostring(RC32_PowerStyle()) .. ", swirls: " .. tostring(RC32_GetSwirls()))
	elseif cmd == "blocked" then
		local list = RC32_BlockedActions
		if #list == 0 and RC32AccountData and RC32AccountData.blockedActions then list = RC32AccountData.blockedActions end
		if #list == 0 then
			print("|cFF00FF00[RCDiabloOrbs]|r No blocked actions recorded.")
		end
		for i, e in ipairs(list) do
			print("|cFF00FF00[RCDiabloOrbs]|r " .. i .. ". |cFFFFCC00" .. tostring(e.what) .. "|r (" .. tostring(e.kind) .. (e.combat and ", in combat" or ", out of combat") .. ")")
			if e.stack and e.stack ~= "" then print(e.stack) end
		end
	elseif cmd == "help" then
		print("|cFF00FF00[RCDiabloOrbs]|r /rcm blocked lists actions the game stopped the addon from doing.")
		print("|cFF00FF00[RCDiabloOrbs]|r /rcm glow turns the orb glow off and on. /rcm glowtune opens sliders to place the glow. /rcm ep switches the extra power orb (rage and energy) on and off.")
		print("|cFF00FF00[RCDiabloOrbs]|r /rcm options opens the RC Diablo Orbs page in the game's Options.")
		print("|cFF00FF00[RCDiabloOrbs]|r /rcm opens the options page (or the original orb window, if that is chosen on the page). /rcm window shows or hides the original orb window (colors and textures). /rcm power switches the power tracker (number box or segments). /rcm swirls switches the swirl style (classic or clipped). /rcm disable and /rcm enable hide and show the orbs.")
	elseif cmd == "window" or cmd == "orbs" or cmd == "colors" or cmd == "colours" then
		Handle_RC32GUI()
	else
		-- the page in the game's Options, or the original orb window if that's
		-- chosen as the default on the page
		if RC32_OpenConfig then RC32_OpenConfig() else Handle_RC32GUI() end
	end
end

--setup the slash command stuff, hide the GUI
SlashCmdList["RCM"] = CommandFunc;
SLASH_RCM1 = "/rcm";
SLASH_RCM2 = "/rcdiablo";
SLASH_RCM3 = "/diabloorbs";
