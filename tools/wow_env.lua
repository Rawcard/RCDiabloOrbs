-- WoW client simulation for tools/test_clients.py.
-- Widgets are permissive stubs (any unknown widget method is a no-op). Game
-- APIs follow the flavor being tested (FLAVOR): APIs a client doesn't have are
-- missing, and on Retail and WoW Forever combat values are secret.
-- Globals set by the runner: FLAVOR, BUILD_TOC, CLASS_FILE, CLASS_ID
local unpack = unpack or table.unpack

local function perm(name)
	local o = { __name = name, shown = false, scripts = {}, hooks = {}, level = 1, w = 36, h = 36, scale = 1, pts = {} }
	local function fire(s, e, ...)
		if s.scripts[e] then s.scripts[e](s, ...) end
		for _, fn in ipairs(s.hooks[e] or {}) do fn(s, ...) end
	end
	local known = {
		Show = function(s) local was = s.shown; s.shown = true; if not was then fire(s, "OnShow") end end,
		Hide = function(s) local was = s.shown; s.shown = false; if was then fire(s, "OnHide") end end,
		SetScale = function(s, v) s.scale = v end,
		ClearAllPoints = function(s) s.pts = {} end,
		SetPoint = function(s, ...) s.pts[#s.pts + 1] = { ... } end,
		IsShown = function(s) return s.shown end,
		IsVisible = function(s) return s.shown end,
		SetShown = function(s, v) s.shown = v and true or false end,
		GetWidth = function(s) return s.w end,
		GetHeight = function(s) return s.h end,
		GetSize = function(s) return s.w, s.h end,
		SetWidth = function(s, v) s.w = v end,
		SetHeight = function(s, v) s.h = v end,
		SetSize = function(s, w, h) s.w, s.h = w, h end,
		GetFrameLevel = function(s) return s.level end,
		SetFrameLevel = function(s, v) s.level = v end,
		GetScale = function(s) return s.scale end,
		GetEffectiveScale = function() return 1 end,
		GetName = function(s) return s.__gname end,
		GetParent = function() return UIParent end,
		GetScript = function(s, e) return s.scripts[e] end,
		SetScript = function(s, e, f) s.scripts[e] = f end,
		HookScript = function(s, e, fn) s.hooks[e] = s.hooks[e] or {}; table.insert(s.hooks[e], fn) end,
		GetText = function(s) return s.text or "" end,
		SetText = function(s, t) s.text = t end,
		GetStringWidth = function() return 50 end,
		GetStringHeight = function() return 12 end,
		GetNumPoints = function() return 0 end,
		GetPoint = function() return "CENTER", UIParent, "CENTER", 0, 0 end,
		GetCenter = function() return 500, 400 end,
		GetLeft = function() return 100 end,
		GetTop = function() return 500 end,
		GetRight = function() return 300 end,
		GetBottom = function() return 100 end,
		GetAttribute = function() return nil end,
		GetChildren = function() return end,
		GetRegions = function() return end,
		IsMouseOver = function() return false end,
		GetChecked = function(s) return s.checked end,
		SetChecked = function(s, v) s.checked = v end,
		GetValue = function(s) return s.value or 0 end,
		SetValue = function(s, v)
			-- Blizzard's tooltip health bar compares the value in its own script
			if s == GameTooltipStatusBar and rawtype(v) == "table" and getmetatable(v) == "secret" then
				error("Blizzard_GameTooltip/HealthBar.lua:8: attempt to compare local 'value' (a secret number value, while execution tainted by 'RCDiabloOrbs')")
			end
			s.value = v
		end,
		GetMinMaxValues = function(s) return s.min or 0, s.max or 100 end,
		SetMinMaxValues = function(s, a, b) s.min, s.max = a, b end,
		GetStatusBarTexture = function(s) s.sbtex = s.sbtex or perm("statusbartexture"); return s.sbtex end,
		SetStatusBarTexture = function(s, t) s.sbfile = t end,
		GetVertexColor = function(s) return s.r or 1, s.g or 1, s.b or 1, s.a or 1 end,
		SetVertexColor = function(s, r, g, b, a) s.r, s.g, s.b, s.a = r, g, b, a end,
		GetTexture = function(s) return s.tex end,
		SetTexture = function(s, t) s.tex = t end,
		GetVerticalScroll = function() return 0 end,
		GetVerticalScrollRange = function() return 0 end,
		GetObjectType = function() return "Frame" end,
		IsObjectType = function() return true end,
		GetAlpha = function() return 1 end,
		GetNumLines = function() return 0 end,
		GetFont = function() return "Fonts\\FRIZQT__.TTF", 12, "" end,
		CreateAnimationGroup = function() return perm("anim") end,
		GetFrameStrata = function(s) return s.strata or "MEDIUM" end,
		SetFrameStrata = function(s, v) s.strata = v end,
	}
	setmetatable(o, { __index = function(t, k)
		if known[k] then return known[k] end
		if type(k) == "string" and (k:match("^Create") ) then
			return function() return perm(k) end
		end
		if type(k) ~= "string" or not k:match("^%u") or k:match("^RC32") or k:match("^rc32") then
			return nil -- plain fields are nil on real frames
		end
		return function() return nil end
	end })
	return o
end

ALLFRAMES = {}
function CreateFrame(kind, gname, parent, template)
	local f = perm(kind)
	f.parent = parent
	f.kind = kind
	f.RegisterEvent = function(self, ev)
		if type(ev) ~= "string" then error("RegisterEvent: bad event") end
		if SECRET_CLIENT and (ev == "COMBAT_LOG_EVENT_UNFILTERED" or ev == "COMBAT_LOG_EVENT") then
			-- forbidden: the game shows its "blocked from an action" popup, pcall or not
			FORBIDDEN_CALLS = (FORBIDDEN_CALLS or 0) + 1
			error(FLAVOR .. ": registering " .. ev .. " is not allowed")
		end
		self.events = self.events or {}
		self.events[ev] = true
	end
	f.RegisterUnitEvent = f.RegisterEvent
	if kind == "PlayerModel" then
		-- WoW Forever doesn't have the old spell effect models
		f.SetModel = function(self, file)
			-- the modern engine loads models by file ID; a path gives ID 0
			if (FLAVOR == "forever" or FLAVOR == "retail") and type(file) == "string" then
				error("PlayerModel:SetModel(): Invalid model file: FileData ID 0")
			end
			self.model = file
		end
		f.GetModelFileID = function(self) return self.model and 1 or nil end
	end
	f.UnregisterEvent = function(self, ev) if self.events then self.events[ev] = nil end end
	f.UnregisterAllEvents = function(self) self.events = {} end
	f.IsEventRegistered = function(self, ev) return self.events and self.events[ev] or false end
	f.GetParent = function(self) return self.parent or UIParent end
	ALLFRAMES[#ALLFRAMES + 1] = f
	if gname then f.__gname = gname; _G[gname] = f end
	-- the named children Blizzard templates create ($parentText, $parentLow...)
	if gname and template and template ~= "" then
		for _, c in ipairs({ "Text", "Low", "High", "Button", "Left", "Middle", "Right", "Icon", "TextLeft1", "TextRight1" }) do
			if rawget(_G, gname .. c) == nil then
				local child = perm("child"); child.__gname = gname .. c
				_G[gname .. c] = child
			end
		end
		f.Text = _G[gname .. "Text"]
	end
	return f
end

-- ====================================================================== base
UIParent = perm("UIParent"); UIParent.w, UIParent.h = 1365, 768; UIParent.shown = true
WorldFrame = perm("WorldFrame")
Minimap = perm("Minimap"); Minimap.shown = true
GameTooltip = perm("GameTooltip")
GameTooltipStatusBar = perm("GameTooltipStatusBar")
for _, n in ipairs({ "GameFontNormal", "GameFontHighlight", "GameFontHighlightSmall", "GameFontNormalSmall", "GameFontNormalLarge",
	"NumberFontNormalHuge", "BossEmoteNormalHuge", "SystemFont_Shadow_Large", "GameFontDisable", "GameFontWhite" }) do
	_G[n] = perm(n)
end
DEFAULT_CHAT_FRAME = perm("chat")
PlayerFrame, TargetFrame, FocusFrame, PetFrame, ComboFrame, CastingBarFrame, PlayerCastingBarFrame, MainMenuBar, MainMenuBarArtFrame =
	perm("PlayerFrame"), perm("TargetFrame"), perm("FocusFrame"), perm("PetFrame"), perm("ComboFrame"), perm("CastingBarFrame"),
	perm("PlayerCastingBarFrame"), perm("MainMenuBar"), perm("MainMenuBarArtFrame")
SlashCmdList = {}
UISpecialFrames = {}
StaticPopupDialogs = {}
function StaticPopup_Show() end
RAID_CLASS_COLORS = setmetatable({}, { __index = function() return { r = 1, g = 1, b = 1, colorStr = "ffffffff" } end })
PRINTED = {}
function print(...) local t = {} for i = 1, select("#", ...) do t[#t + 1] = tostring(select(i, ...)) end PRINTED[#PRINTED + 1] = table.concat(t, " ") end
function GetLocale() return "enUS" end
NOW = 100
function GetTime() return NOW end
function GetServerTime() return 1000 end
function time() return 1000 end
function date() return "2026-10-25" end
function debugprofilestop() return 0 end
function wipe(t) for k in pairs(t) do t[k] = nil end return t end
table.wipe = wipe
function strtrim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
string.trim = strtrim
function strsplit(sep, s, n) local t = {} for part in (s .. sep):gmatch("(.-)" .. sep:gsub("%p", "%%%0")) do t[#t + 1] = part end return unpack(t) end
string.split = function(s, sep) return strsplit(sep, s) end
strjoin = function(sep, ...) return table.concat({ ... }, sep) end
strlower, strupper, strsub, strfind, strmatch, strlen, strrep, format, tinsert, tremove, floor, ceil, abs, min, max, gsub, mod =
	string.lower, string.upper, string.sub, string.find, string.match, string.len, string.rep, string.format, table.insert, table.remove,
	math.floor, math.ceil, math.abs, math.min, math.max, string.gsub, math.fmod
-- WoW's global math helpers (trig in degrees)
sqrt, random, exp, log, deg, rad, atan, atan2 = math.sqrt, math.random, math.exp, math.log, math.deg, math.rad, math.atan, math.atan2
function cos(d) return math.cos(math.rad(d)) end
function sin(d) return math.sin(math.rad(d)) end
function tan(d) return math.tan(math.rad(d)) end
function tContains(t, v) for _, x in pairs(t) do if x == v then return true end end return false end
function CopyTable(t) local o = {} for k, v in pairs(t) do o[k] = type(v) == "table" and CopyTable(v) or v end return o end
function hooksecurefunc(t, m, fn)
	if type(t) == "string" then t, m, fn = _G, t, m end
	local orig = t[m]
	if type(orig) == "function" then
		t[m] = function(...) local a, b, c, d = orig(...); fn(...); return a, b, c, d end
	end
end
function securecall(fn, ...) if type(fn) == "string" then fn = _G[fn] end return fn(...) end
function GetBuildInfo() return "x", "1", "Oct 1 2026", BUILD_TOC end
COMBAT = false
TARGET = false
PET = false
function InCombatLockdown() return COMBAT end
function GetCursorPosition() return 0, 0 end
function PlaySound() end
function IsShiftKeyDown() return false end
function IsControlKeyDown() return false end
function IsAltKeyDown() return false end
function ReloadUI() end
function GetRealmName() return "Realm" end
function GetRealZoneText() return "Elwynn Forest" end
function GetZoneText() return "Elwynn Forest" end
function IsInInstance() return false, "none" end
function GetInstanceInfo() return "Elwynn", "none", 0, "", 5 end
function IsInRaid() return false end
function IsInGroup() return false end
function GetNumGroupMembers() return 0 end
function GetNumSubgroupMembers() return 0 end
function IsMounted() return false end
function GetShapeshiftForm() return 0 end
function GetGuildInfo() return nil end
function GetAverageItemLevel() return 100, 100 end
function RegisterUnitWatch() end
function UnregisterUnitWatch() end
function SecureUnitButton_OnLoad() end
TIMERS = {}
C_Timer = {
	After = function(_, fn) TIMERS[#TIMERS + 1] = fn end,
	NewTicker = function(_, fn) TIMERS[#TIMERS + 1] = fn; return { Cancel = function() end, IsCancelled = function() return false end } end,
	NewTimer = function(_, fn) TIMERS[#TIMERS + 1] = fn; return { Cancel = function() end } end,
}
C_ChatInfo = { RegisterAddonMessagePrefix = function() return true end, SendAddonMessage = function() end }
C_AddOns = { IsAddOnLoaded = function() return false end, GetAddOnMetadata = function() return nil end, LoadAddOn = function() end }
-- the old dropdown library (Classic and, as a compatibility layer, Retail)
UIDROPDOWNMENU_MENU_LEVEL = 1
function UIDropDownMenu_Initialize(frame, fn) frame.initfn = fn end
function UIDropDownMenu_CreateInfo() return {} end
function UIDropDownMenu_AddButton() end
function UIDropDownMenu_SetWidth() end
function UIDropDownMenu_SetButtonWidth() end
function UIDropDownMenu_SetText() end
function UIDropDownMenu_JustifyText() end
function UIDropDownMenu_SetSelectedID(frame, id) frame.selectedID = id end
function UIDropDownMenu_GetSelectedID(frame) return frame.selectedID end
function UIDropDownMenu_CreateFrames() end
function ToggleDropDownMenu() end
function CloseDropDownMenus() end
function GameTooltip_SetDefaultAnchor() end

Enum = {
	PowerType = { Mana = 0, Rage = 1, Focus = 2, Energy = 3, ComboPoints = 4, Runes = 5, RunicPower = 6, SoulShards = 7, LunarPower = 8,
		HolyPower = 9, Maelstrom = 11, Chi = 12, Insanity = 13, BurningEmbers = 14, DemonicFury = 15, ArcaneCharges = 16, Fury = 17, Pain = 18, Essence = 19 },
}
-- ================================================================ secrets
local rawtype = type
local SECRET = {}
SECRET.__index = function() error(FLAVOR .. ": indexed a secret value", 2) end
SECRET.__newindex = function() error(FLAVOR .. ": assigned into a secret value", 2) end
SECRET.__call = function() error(FLAVOR .. ": called a secret value", 2) end
SECRET.__concat = function() return NEWSECRET("") end
SECRET.__tostring = function() return "<secret>" end
SECRET.__metatable = "secret"
local SECRET_TYPE = setmetatable({}, { __mode = "k" })
-- the real value behind a secret, for the tests only (addons can't see it)
SECRET_REAL = setmetatable({}, { __mode = "k" })
local function secret(v)
	local o = setmetatable({}, SECRET)
	SECRET_TYPE[o] = rawtype(v)
	SECRET_REAL[o] = v
	return o
end
NEWSECRET = secret
local function isSecret(v) return rawtype(v) == "table" and getmetatable(v) == "secret" end
-- type() of a secret gives its real type, as in the game
function type(v) if isSecret(v) then return SECRET_TYPE[v] end return rawtype(v) end
local rawformat = string.format
string.format = function(fmt, ...)
	for i = 1, select("#", ...) do
		if isSecret((select(i, ...))) then return secret("") end
	end
	return rawformat(fmt, ...)
end
format = string.format
local rawtonumber = tonumber
function tonumber(v, ...) if isSecret(v) then return v end return rawtonumber(v, ...) end
local function S(v) if COMBAT and SECRET_CLIENT then return secret(v) end return v end

-- ================================================================ units
local enemyUnits = { target = true, targettarget = true, focus = true }
function UnitExists(u)
	if u == "player" then return true end
	if u == "pet" then return PET end
	if u == "target" or u == "targettarget" then return TARGET end
	return false
end
function UnitClass(u)
	if u == "player" or u == "vehicle" then return CLASS_NAME, CLASS_FILE, CLASS_ID end
	return "Warrior", "WARRIOR", 1
end
function UnitClassBase() return CLASS_FILE end
function UnitRace() return "Human", "Human", 1 end
function UnitFactionGroup() return "Alliance", "Alliance" end
function UnitLevel() return 60 end
function UnitName(u) if u == "player" then return "Rob", nil end return S("Bandit"), nil end
function UnitPVPName() return "Rob" end
function UnitGUID(u) return u == "player" and "Player-1-1" or "Creature-0-1-1-1-1-1" end
function UnitIsUnit(a, b) return a == b end
function UnitIsPlayer(u) return u == "player" end
function UnitIsDead(u) return false end
function UnitIsGhost() return false end
function UnitIsDeadOrGhost() return false end
function UnitIsAFK() return false end
function UnitIsDND() return false end
function UnitIsPVP() return false end
function UnitIsConnected() return true end
function UnitIsVisible() return true end
function UnitInRange() return true, true end
function UnitPosition() return 0, 0, 0, 0 end
function UnitAffectingCombat(u) return COMBAT end
function UnitCanAttack(a, u) return enemyUnits[u] == true end
function UnitIsFriend(a, u) return not enemyUnits[u] end
function UnitReaction(a, b) if enemyUnits[a] or enemyUnits[b] then return 2 end return 5 end
function UnitClassification() return "normal" end
function UnitCreatureType() return "Humanoid" end
function UnitCreatureFamily() return nil end
function UnitGroupRolesAssigned() return "DAMAGER" end
function UnitInVehicle() return false end
function UnitHasVehicleUI() return false end
function UnitCastingInfo() return nil end
function UnitChannelInfo() return nil end
function UnitAttackSpeed() return 2.4, nil end
function UnitSelectionColor() return 1, 0, 0, 1 end
HEALTH, HEALTHMAX, POWER, POWERMAX = 7000, 10000, 40, 100
function UnitHealth(u) return S(u == "player" and HEALTH or 3000) end
function UnitHealthMax(u) return S(u == "player" and HEALTHMAX or 6000) end
function UnitPower(u, t) return S(POWER) end
function UnitPowerMax(u, t) return S(POWERMAX) end
function UnitPowerType(u) return POWERTYPE or 0, "MANA" end
function GetComboPoints() return S(2) end
function GetSpellCooldown() return S(0), S(0), 1, 1 end
function GetSpellInfo(id) if rawtype(id) == "number" or rawtype(id) == "string" then return "Spell" .. tostring(id), nil, 134400, 0, 0, 30, id end end
function IsUsableSpell() return true, false end
function GetSpellCharges() return nil end
function UnitAura() return nil end
function UnitBuff() return nil end
function UnitDebuff() return nil end
function CombatLogGetCurrentEventInfo() return 0, "SPELL_DAMAGE" end
C_Spell = {
	GetSpellInfo = function(id) return { name = "Spell" .. tostring(id), iconID = 134400, spellID = id, castTime = 0 } end,
	GetSpellName = function(id) return "Spell" .. tostring(id) end,
	GetSpellTexture = function() return 134400 end,
	GetSpellCooldown = function() return { startTime = S(0), duration = S(0), isEnabled = true, modRate = 1 } end,
	GetSpellCharges = function() return nil end,
	IsSpellUsable = function() return true, false end,
}
C_UnitAuras = {
	GetAuraDataByIndex = function() return nil end,
	-- Forever / Retail in combat: reading a target's auras can be refused outright
	GetDebuffDataByIndex = function(unit, i)
		if SECRET_CLIENT and COMBAT and TARGET then error("GetDebuffDataByIndex(): Auras cannot be accessed when secret while tainted by 'RCDiabloOrbs'") end
		if TARGET and i == 1 then return { name = "Shadow Word: Pain", icon = 136207, applications = 0, duration = 18, expirationTime = NOW + 10, sourceUnit = "player", spellId = 589 } end
		return nil
	end,
	GetBuffDataByIndex = function() return nil end,
	GetPlayerAuraBySpellID = function() return nil end,
}
AuraUtil = { FindAuraByName = function() return nil end, ForEachAura = function() end, UnpackAuraData = function() return nil end }
function GetSpecialization() return 1 end
function GetSpecializationInfo(i) return 1, "Spec", "", 134400, "DAMAGER" end
function GetSpecializationInfoByID() return 1, "Spec" end
function GetInspectSpecialization() return 0 end
function GetNumTalentTabs() return 3 end
function GetTalentTabInfo(i) return "Tree" .. i, nil, 0 end

-- ======================================================== flavor tweaks
CLASS_NAME = ({ WARRIOR = "Warrior", PALADIN = "Paladin", HUNTER = "Hunter", ROGUE = "Rogue", PRIEST = "Priest", DEATHKNIGHT = "Death Knight",
	SHAMAN = "Shaman", MAGE = "Mage", WARLOCK = "Warlock", MONK = "Monk", DRUID = "Druid", DEMONHUNTER = "Demon Hunter", EVOKER = "Evoker" })[CLASS_FILE]
-- Titan Reforged is the Chinese Wrath client: test it in Chinese
if FLAVOR == "titan" then
	function GetLocale() return "zhCN" end
	CLASS_NAME = ({ WARRIOR = "战士", PALADIN = "圣骑士", HUNTER = "猎人", ROGUE = "潜行者", PRIEST = "牧师", DEATHKNIGHT = "死亡骑士",
		SHAMAN = "萨满祭司", MAGE = "法师", WARLOCK = "术士", DRUID = "德鲁伊" })[CLASS_FILE]
end

SECRET_CLIENT = (FLAVOR == "retail" or FLAVOR == "forever")
if SECRET_CLIENT then
	-- removed on Retail (11.0+) and so on WoW Forever
	for _, k in ipairs({ "GetSpellInfo", "GetSpellCooldown", "IsUsableSpell", "GetSpellCharges", "UnitAura", "UnitBuff", "UnitDebuff",
		"CombatLogGetCurrentEventInfo", "GetSpellTexture", "GetAddOnMetadata", "IsAddOnLoaded" }) do
		_G[k] = nil
	end
	-- readable percentages for display (secret-safe)
	CurveConstants = { ScaleTo100 = 1, Reverse = 2 }
	-- In combat the percentage calls aren't dependable for addons: WoW Forever
	-- refuses them (PERCENT_MODE "refuse") and Retail hides the result ("secret").
	PERCENT_MODE = (FLAVOR == "forever") and "refuse" or "secret"
	local function pctOut(p, curve)
		if curve == CurveConstants.ScaleTo100 then p = p * 100 end
		if COMBAT then
			if PERCENT_MODE == "refuse" then error(FLAVOR .. ": UnitHealthPercent is not allowed for addons here", 3) end
			return secret(p)
		end
		return p
	end
	function UnitHealthPercent(u, predicted, curve)
		local h, m = (u == "player" and HEALTH or 3000), (u == "player" and HEALTHMAX or 6000)
		return pctOut(h / m, curve)
	end
	-- the real signature: (unit, powerType, usePredicted, curve)
	function UnitPowerPercent(u, t, predicted, curve)
		return pctOut(POWER / POWERMAX, curve)
	end
	function AbbreviateNumbers(v) if isSecret(v) then return "1.2K" end return tostring(v) end
	C_StringUtil = { TruncateWhenZero = function(v) if isSecret(v) then return secret("") end return tostring(v) end }
	function issecretvalue(v) return isSecret(v) end
	function canaccessvalue(v) return not isSecret(v) end
	function issecrettable() return false end
	function canaccesstable() return true end
	-- The new menu system replaced UnitPopup on Retail
	UnitPopup_ShowMenu = nil
	MenuUtil = { CreateContextMenu = function() end }
end
if FLAVOR == "era" or FLAVOR == "tbc" or FLAVOR == "forever" then
	GetSpecialization, GetSpecializationInfo, GetSpecializationInfoByID, GetInspectSpecialization = nil, nil, nil, nil
end
if FLAVOR == "wrath" or FLAVOR == "titan" or FLAVOR == "cata" then
	GetSpecialization, GetSpecializationInfo, GetSpecializationInfoByID = nil, nil, nil
	function GetPrimaryTalentTree() return 1 end
end
if FLAVOR == "retail" then
	GetNumTalentTabs, GetTalentTabInfo = nil, nil
end

-- APIs this client doesn't have: never stubbed
ABSENT = {}
if SECRET_CLIENT then
	for _, k in ipairs({ "GetSpellInfo", "GetSpellCooldown", "IsUsableSpell", "GetSpellCharges", "UnitAura", "UnitBuff", "UnitDebuff",
		"CombatLogGetCurrentEventInfo", "GetSpellTexture", "GetAddOnMetadata", "IsAddOnLoaded", "UnitPopup_ShowMenu" }) do ABSENT[k] = true end
else
	for _, k in ipairs({ "UnitHealthPercent", "UnitPowerPercent", "CurveConstants", "issecretvalue", "canaccessvalue", "MenuUtil", "C_StringUtil",
		"CreateUnitHealPredictionCalculator", "C_CurveUtil", "C_Secrets", "C_RestrictedActions" }) do ABSENT[k] = true end
end
if FLAVOR ~= "mists" and FLAVOR ~= "retail" then
	for _, k in ipairs({ "GetSpecialization", "GetSpecializationInfo", "GetSpecializationInfoByID" }) do ABSENT[k] = true end
end
if FLAVOR == "era" or FLAVOR == "tbc" or FLAVOR == "forever" then ABSENT.GetInspectSpecialization = true end
if FLAVOR == "retail" then ABSENT.GetNumTalentTabs = true; ABSENT.GetTalentTabInfo = true end

-- any other global API -> a no-op (recorded); frames named RC32* are never stubbed
MISSING = {}
setmetatable(_G, { __index = function(t, k)
	if rawtype(k) ~= "string" then return nil end
	-- an unknown C_ namespace: a table of no-op functions
	if k:match("^C_%u") and not ABSENT[k] then
		MISSING[k] = true
		local ns = setmetatable({}, { __index = function() return function() return nil end end })
		rawset(t, k, ns)
		return ns
	end
	if ABSENT[k] or (rawget(_G, "XMLNAMES") and rawget(_G, "XMLNAMES")[k]) or k:match("^RC32") or k:match("^rc32") or k:match("^SLASH_") or k:match("^[A-Z_0-9]+$") or k:match("DB$") then return nil end
	-- names that look like frames (the addon's own, created later or never) stay nil
	for _, suffix in ipairs({ "Button", "Slider", "Frame", "Label", "Text", "Dropdown", "DropDown", "Backdrop", "Box", "Panel", "Bar", "Orb", "Icon" }) do
		if k:sub(-#suffix) == suffix then return nil end
	end
	if k:match("^[A-Z]") and not k:match("Button%d") and not k:match("^DropDownList") then
		MISSING[k] = true
		return function() return nil end
	end
end })
