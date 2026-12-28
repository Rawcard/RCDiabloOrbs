#!/usr/bin/env python3
"""Load RC Diablo Orbs on every WoW client and every class, the way the game
would (TOC -> XML -> Lua, XML frames and their scripts), and play a short
session: login, out of combat, a fight (with secret values on Retail and WoW
Forever), target and pet changes, the options window and slash commands.

  pip install lupa
  python3 tools/test_clients.py            all clients
  python3 tools/test_clients.py retail     one client

Fails on any Lua error.
"""
import os
import re
import sys
import xml.etree.ElementTree as ET

import lupa.luajit21 as lupa_mod

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

CLASSIC9 = [("WARRIOR", 1), ("PALADIN", 2), ("HUNTER", 3), ("ROGUE", 4), ("PRIEST", 5), ("SHAMAN", 7), ("MAGE", 8), ("WARLOCK", 9), ("DRUID", 11)]
DK = [("DEATHKNIGHT", 6)]
MONK = [("MONK", 10)]
RETAIL_EXTRA = [("DEMONHUNTER", 12), ("EVOKER", 13)]

# flavor -> (TOC file, interface number, classes)
CLIENTS = {
    "era": ("RCDiabloOrbs_Vanilla.toc", 11508, CLASSIC9),
    "tbc": ("RCDiabloOrbs_TBC.toc", 20505, CLASSIC9),
    "wrath": ("RCDiabloOrbs_Wrath.toc", 30405, CLASSIC9 + DK),
    "titan": ("RCDiabloOrbs_Wrath.toc", 38002, CLASSIC9 + DK),
    "cata": ("RCDiabloOrbs_Cata.toc", 40402, CLASSIC9 + DK),
    "mists": ("RCDiabloOrbs.toc", 50504, CLASSIC9 + DK + MONK),
    "retail": ("RCDiabloOrbs_Mainline.toc", 120005, CLASSIC9 + DK + MONK + RETAIL_EXTRA),
    "forever": ("RCDiabloOrbs_Camelot.toc", 16001, CLASSIC9),
}

ARGS = {
    "OnLoad": "self", "OnShow": "self", "OnHide": "self", "OnClick": "self, button, down",
    "OnEnter": "self, motion", "OnLeave": "self, motion", "OnMouseDown": "self, button", "OnMouseUp": "self, button",
    "OnValueChanged": "self, value, userInput", "OnDragStart": "self, button", "OnDragStop": "self",
    "OnUpdate": "self, elapsed", "OnEvent": "self, event, ...", "OnTextChanged": "self, userInput",
    "OnEnterPressed": "self", "OnEscapePressed": "self",
}
FRAME_TAGS = {"Frame", "Button", "CheckButton", "Slider", "EditBox", "ScrollFrame", "StatusBar", "GameTooltip", "Cooldown", "Model"}
REGION_TAGS = {"Texture", "FontString", "HighlightTexture", "NormalTexture", "PushedTexture", "CheckedTexture", "DisabledTexture"}
TEMPLATE_CHILDREN = ["Text", "Low", "High", "Button", "Left", "Middle", "Right", "Icon", "TextLeft1", "TextRight1"]


def strip(tag):
    return tag.split("}", 1)[-1]


def lua_str(s):
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"').replace("\r", "").replace("\n", "\\n") + '"'


def xml_to_lua(path):
    """Turn a WoW UI XML file into Lua that builds the same named frames."""
    tree = ET.parse(path)
    out = []
    loads = []
    counter = [0]

    def var():
        counter[0] += 1
        return "f%d" % counter[0]

    def walk(el, parent_var, parent_name):
        tag = strip(el.tag)
        if tag == "Script":
            f = el.get("file")
            if f:
                out.append("LOADFILE(%s)" % lua_str(f))
            elif el.text and el.text.strip():
                out.append("RUNCHUNK(%s, %s)" % (lua_str(el.text), lua_str(os.path.basename(path))))
            return
        if tag in FRAME_TAGS or tag in REGION_TAGS:
            name = el.get("name")
            if name and parent_name:
                name = name.replace("$parent", parent_name).replace("$Parent", parent_name)
            v = var()
            nm = lua_str(name) if name else "nil"
            if tag in FRAME_TAGS:
                parent = el.get("parent")
                pv = "_G[%s]" % lua_str(parent) if parent else (parent_var or "UIParent")
                out.append("local %s = CreateFrame(%s, %s, %s, %s)" % (v, lua_str(tag), nm, pv, lua_str(el.get("inherits") or "")))
                if el.get("hidden") != "true":
                    out.append("%s.shown = true" % v)
            else:
                out.append("local %s = %s:Create%s(%s)" % (v, parent_var or "UIParent", "FontString" if tag == "FontString" else "Texture", nm))
                if name:
                    out.append("_G[%s] = %s" % (lua_str(name), v))
            if el.get("parentKey"):
                owner = "_G[%s]" % lua_str(el.get("parent")) if el.get("parent") else parent_var
                if owner:
                    out.append("%s[%s] = %s" % (owner, lua_str(el.get("parentKey")), v))
            if name and el.get("inherits"):
                for child in TEMPLATE_CHILDREN:
                    out.append("if not _G[%s] then _G[%s] = CreateFrame('Frame', nil, %s) end" % (
                        lua_str(name + child), lua_str(name + child), v))
                out.append("%s.Text = _G[%s]" % (v, lua_str(name + "Text")))
            for child in el:
                ctag = strip(child.tag)
                if ctag == "Scripts":
                    for sc in child:
                        stag = strip(sc.tag)
                        body = sc.text or ""
                        fn = sc.get("function")
                        if fn:
                            out.append("%s:SetScript(%s, function(...) return _G[%s](...) end)" % (v, lua_str(stag), lua_str(fn)))
                        elif body.strip():
                            args = ARGS.get(stag, "self, ...")
                            out.append("%s:SetScript(%s, COMPILE(%s, %s, %s))" % (
                                v, lua_str(stag), lua_str(args), lua_str(body), lua_str("%s:%s" % (name or tag, stag))))
                            if stag == "OnLoad":
                                loads.append(v)
                else:
                    walk(child, v, name or parent_name)
            return
        for child in el:
            walk(child, parent_var, parent_name)

    walk(tree.getroot(), None, None)
    # OnLoad runs after the frame and its children exist
    body = "\n".join(out)
    body += "\n" + "\n".join("ONLOAD(%s)" % v for v in loads)
    return "do\n" + body + "\nend\n"


XML_NAMES = set()

RUN = r"""
local ADDON = "RCDiabloOrbs"
local function chunkFor(file)
	local f = assert(io.open(ADDON_DIR .. "/" .. file, "rb"))
	local src = f:read("*a"); f:close()
	src = src:gsub("^\239\187\191", "")
	return src
end
function LOADFILE(file)
	local fn, err = loadstring(chunkFor(file), "@" .. file)
	if not fn then error("LOAD " .. file .. ": " .. tostring(err)) end
	local ok, e = pcall(fn, ADDON, NS)
	if not ok then error("LOAD " .. file .. ": " .. tostring(e)) end
end
function RUNCHUNK(src, name)
	local fn = assert(loadstring(src, "@" .. name))
	fn(ADDON, NS)
end
function COMPILE(args, body, name)
	local fn, err = loadstring("return function(" .. args .. ")\n" .. body .. "\nend", "@" .. name)
	if not fn then error("XML script " .. name .. ": " .. tostring(err)) end
	return fn()
end
function ONLOAD(f)
	local fn = f.scripts.OnLoad
	if fn then
		local ok, err = pcall(fn, f)
		if not ok then error("OnLoad " .. tostring(f.__gname) .. ": " .. tostring(err)) end
	end
end
NS = {}

local function fire(ev, ...)
	for _, f in ipairs(ALLFRAMES) do
		local fn = f.scripts.OnEvent
		if fn and (not f.events or f.events[ev]) then
			local ok, err = pcall(fn, f, ev, ...)
			if not ok then error("EVENT " .. ev .. " (" .. tostring(f.__gname) .. "): " .. tostring(err)) end
		end
	end
end
FIRE = fire
local function update(dt)
	local due = TIMERS
	TIMERS = {}
	for _, fn in ipairs(due) do
		local ok, err = pcall(fn)
		if not ok then error("timer: " .. tostring(err)) end
	end
	for i = 1, #ALLFRAMES do
		local f = ALLFRAMES[i]
		local fn = f.scripts.OnUpdate
		if fn and f.shown then
			local ok, err = pcall(fn, f, dt)
			if not ok then error("OnUpdate (" .. tostring(f.__gname) .. "): " .. tostring(err)) end
		end
	end
end
local function step(label, fn, ...)
	local ok, err = pcall(fn, ...)
	if not ok then error(label .. ": " .. tostring(err)) end
end

-- load the TOC's files in order
for line in io.lines(ADDON_DIR .. "/" .. TOC_FILE) do
	line = line:gsub("\r", ""):gsub("^\239\187\191", "")
	if line ~= "" and not line:match("^#") then
		if line:match("%.xml$") then
			local code = XML[line]
			assert(code, "no XML loader output for " .. line)
			local fn, err = loadstring(code, "@" .. line)
			if not fn then error("XML " .. line .. ": " .. tostring(err)) end
			step("XML " .. line, fn)
		elseif line:match("%.lua$") then
			LOADFILE(line)
		end
	end
end

if (FORBIDDEN_CALLS or 0) > 0 then error(FLAVOR .. ": the addon tried to register the combat log, which puts up the game's blocked-action popup") end
fire("ADDON_LOADED", ADDON)
-- another addon loading later (Blizzard's load-on-demand ones do, in combat
-- too) must not set this one up again
do
	local saved = RC32CharacterData.healthOrb
	RC32CharacterData.healthOrb = nil
	fire("ADDON_LOADED", "Blizzard_SomethingElse")
	if RC32CharacterData.healthOrb ~= nil then error(FLAVOR .. ": another addon's load re-ran the setup") end
	fire("ADDON_LOADED", ADDON) -- no longer listening: also ignored
	if RC32CharacterData.healthOrb ~= nil then error(FLAVOR .. ": the setup ran twice") end
	RC32CharacterData.healthOrb = saved
end
fire("VARIABLES_LOADED")
fire("PLAYER_LOGIN")
fire("PLAYER_ENTERING_WORLD", true, false)
fire("PLAYER_SPECIALIZATION_CHANGED", "player")
for i = 1, 10 do NOW = NOW + 0.1; update(0.1) end

-- out of combat, then a target and a pet
TARGET = true; fire("PLAYER_TARGET_CHANGED")
PET = true; fire("UNIT_PET", "player")
for i = 1, 10 do NOW = NOW + 0.1; update(0.1) end

-- a fight
COMBAT = true
fire("PLAYER_REGEN_DISABLED")
fire("PLAYER_ENTER_COMBAT")
for t = 1, 60 do
	NOW = NOW + 0.1
	if t % 10 == 0 then
		HEALTH = HEALTH - 700; POWER = (POWER + 13) % 100
		fire("UNIT_HEALTH", "player"); fire("UNIT_POWER_UPDATE", "player", "MANA"); fire("UNIT_POWER_FREQUENT", "player", "MANA")
		fire("UNIT_HEALTH", "target"); fire("UNIT_AURA", "target"); fire("UNIT_AURA", "player")
		fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-1", 116)
		fire("UNIT_COMBO_POINTS", "player")
	end
	if t == 30 then TARGET = false; fire("PLAYER_TARGET_CHANGED") end
	if t == 35 then TARGET = true; fire("PLAYER_TARGET_CHANGED") end
	update(0.1)
end
-- in combat with hidden values the orbs must still follow health and power
if SECRET_CLIENT then
	for _, o in ipairs({ { RC32_HealthOrb, HEALTH, "health" }, { RC32_ManaOrb, POWER, "power" } }) do
		local orb, want, what = o[1], o[2], o[3]
		local bar = orb and orb.rc32bar
		if not (bar and bar.shown) then error(FLAVOR .. ": the " .. what .. " orb doesn't show hidden values in combat") end
		if orb.filling.shown then error(FLAVOR .. ": the " .. what .. " orb shows both fills") end
		-- classic swirls (the default) turn over the whole orb...
		local clip = orb.galaxyClip
		if not clip then error(FLAVOR .. ": the " .. what .. " orb has no swirl frame") end
		if clip.rc32bar or math.abs(clip:GetHeight() - orb:GetHeight()) > 0.01 then
			error(FLAVOR .. ": the " .. what .. " orb's classic swirls don't cover the whole orb in combat")
		end
		-- ...and the clipped style keeps them under the top of the fill
		RC32CharacterData.swirls = "clipped"
		update(0.1)
		if clip.rc32bar ~= bar then error(FLAVOR .. ": the " .. what .. " orb swirls aren't clipped to the fill in combat") end
		RC32CharacterData.swirls = nil
		update(0.1)
		if clip.rc32bar then error(FLAVOR .. ": the " .. what .. " orb swirls stayed clipped after switching back to classic") end
		if SECRET_REAL[bar.value] ~= want then
			error(FLAVOR .. ": the " .. what .. " orb shows " .. tostring(SECRET_REAL[bar.value]) .. ", should be " .. want)
		end
	end
end
-- combo points hidden along with their percentage (WoW Forever): counted from
-- your casts (Sinister Strike builds, Eviscerate spends)
if SECRET_CLIENT and (CLASS_FILE == "ROGUE" or CLASS_FILE == "DRUID") then
	local savedPct = UnitPowerPercent
	UnitPowerPercent = function() return NEWSECRET(40) end
	local build, spend = 1752, 2098 -- Sinister Strike, Eviscerate
	if CLASS_FILE == "DRUID" then build, spend = 1082, 22568 end -- Claw, Ferocious Bite
	-- a readable count out of combat starts the model, then combat hides it
	COMBAT = false; RC32_ComboPoints(); COMBAT = true
	local start = RC32_ComboPoints()
	for i = 1, 3 do fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-cp" .. i, build) end
	local got = RC32_ComboPoints()
	if got ~= math.min(5, start + 3) then error(FLAVOR .. ": combo points from casts: " .. tostring(got) .. ", should be " .. math.min(5, start + 3)) end
	fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-cp9", spend)
	if RC32_ComboPoints() ~= 0 then error(FLAVOR .. ": a finisher spends the combo points") end
	UnitPowerPercent = savedPct
end
COMBAT = false
fire("PLAYER_REGEN_ENABLED")
fire("PLAYER_LEAVE_COMBAT")
for i = 1, 120 do NOW = NOW + 0.1; update(0.1) end
-- the mana orb's number is the percentage (it read 0 when the curve was
-- passed as UnitPowerPercent's 3rd argument instead of its 4th)
do
	local fs = RC32_ManaOrb and RC32_ManaOrb.font1
	local want = tostring(math.floor(POWER / POWERMAX * 100))
	if fs and fs.text and tostring(fs.text) ~= "" and tostring(fs.text) ~= want then
		error(FLAVOR .. ": mana orb says " .. tostring(fs.text) .. ", should be " .. want)
	end
	MANA_TEXT = fs and fs.text
end
-- out of combat: back to the normal fill, at the right height
do
	local orb = RC32_HealthOrb
	if orb.rc32bar and orb.rc32bar.shown then error(FLAVOR .. ": the hidden-value fill stayed up after combat") end
	if not orb.filling.shown then error(FLAVOR .. ": the health orb fill is hidden after combat") end
	local want = HEALTH / HEALTHMAX * orb.filling:GetWidth()
	if math.abs(orb.filling:GetHeight() - want) > 1 then
		error(FLAVOR .. ": health orb fill is " .. orb.filling:GetHeight() .. " high, should be " .. want)
	end
	local clip = orb.galaxyClip
	if not clip then error(FLAVOR .. ": the health orb has no swirl frame") end
	if clip.rc32bar or math.abs(clip:GetHeight() - orb:GetHeight()) > 0.01 then
		error(FLAVOR .. ": the health orb's classic swirls are " .. clip:GetHeight() .. " high, the orb " .. orb:GetHeight())
	end
	RC32CharacterData.swirls = "clipped"
	update(0.1)
	if clip.rc32bar or math.abs(clip:GetHeight() - orb.filling:GetHeight()) > 0.01 then
		error(FLAVOR .. ": the health orb swirls are " .. clip:GetHeight() .. " high, the fill " .. orb.filling:GetHeight())
	end
	RC32CharacterData.swirls = nil
	update(0.1)
end

-- the options window and every slash command it registered
if RC32GUI then
	step("open options", function() RC32GUI:Show() end)
	for i = 1, 3 do update(0.1) end
	step("close options", function() RC32GUI:Hide() end)
end
local cmds = {}
for k in pairs(SlashCmdList) do cmds[#cmds + 1] = k end
table.sort(cmds)
for _, k in ipairs(cmds) do
	for _, arg in ipairs({ "", "test", "reset" }) do
		step("slash " .. k .. " " .. arg, SlashCmdList[k], arg)
		update(0.1)
	end
end
update(0.1)

-- WoW Forever / Retail: the player frame (Edit Mode's) is only faded, never moved
-- or stripped of its scripts (that taints the Blizzard UI)
if FLAVOR == "forever" or FLAVOR == "retail" then
	if #PlayerFrame.pts > 0 then error(FLAVOR .. ": the addon moved PlayerFrame (taints the Blizzard UI)") end
	if PlayerFrame.scripts.OnEvent == nil and PlayerFrame.scriptsTouched then error(FLAVOR .. ": PlayerFrame scripts removed") end
	-- the orbs start where Mistra's did: at the bottom of the screen
	local p = RC32_HealthOrb and RC32_HealthOrb.pts[1]
	if not p or (p[#p] or 0) ~= 0 then
		error(FLAVOR .. ": the orbs don't start at the bottom of the screen (y " .. tostring(p and p[#p]) .. ")")
	end
end
-- 5 combo points: 5 separate bars (30 degrees apart), not 4
if segmentedPowerTracker and segmentedPowerTracker.numSegments == 5 then
	local seen = {}
	for i = 1, 5 do
		local tex = segmentedPowerTracker.segments[i].tex or segmentedPowerTracker.segments[i]:GetTexture()
		local key = tostring(tex) .. "@" .. tostring(segmentedPowerTracker.offsets[i])
		if seen[key] then error(FLAVOR .. ": combo point bar " .. i .. " sits on top of another") end
		seen[key] = true
	end
end
-- the orb glow loads on every client (by file ID on the modern engine), and
-- "/rcm glow" turns it off and on
if SECRET_CLIENT then
	-- off by default on the modern engine (it draws as a white patch there)
	if RC32_HealthOrb.glow and RC32_HealthOrb.glow.model then error(FLAVOR .. ": the glow is on by default") end
	SlashCmdList["RCM"]("glow on")
end
for _, orb in ipairs({ RC32_HealthOrb, RC32_ManaOrb }) do
	local glow = orb and orb.glow
	if SECRET_CLIENT then
		-- drawn from pictures there: the fog model shows as a white shape
		if not orb.rc32fogShown or #orb.rc32fog ~= 2 then error(FLAVOR .. ": an orb has no picture glow") end
		if glow.model then error(FLAVOR .. ": the fog model was loaded on the modern engine") end
		SlashCmdList["RCM"]("glow off")
		if orb.rc32fogShown then error(FLAVOR .. ": /rcm glow off leaves the picture glow showing") end
		SlashCmdList["RCM"]("glow on")
		if not orb.rc32fogShown then error(FLAVOR .. ": /rcm glow on doesn't bring the picture glow back") end
	elseif not glow or not glow.model then error(FLAVOR .. ": an orb has no glow") end
end
SlashCmdList["RCM"]("glow off")
if RC32CharacterData.glow ~= false then error(FLAVOR .. ": /rcm glow off didn't stick") end
SlashCmdList["RCM"]("glow on")
if RC32CharacterData.glow ~= true then error(FLAVOR .. ": /rcm glow on didn't stick") end
if SECRET_CLIENT then SlashCmdList["RCM"]("glow off") end
-- the page in the game's options: registered, its boxes follow the settings
-- and change them, and the orb window has a button that leads to it
do
	local p = RC32OptionsPanel
	if not p then error(FLAVOR .. ": no page for the game's options") end
	if not (RC32GUI and RC32GUI.rc32moreButton) then error(FLAVOR .. ": the orb window has no button to the options page") end
	local onShow = p:GetScript("OnShow")
	onShow(p)
	for i, cb in ipairs(p.checks) do
		if (cb.checked and true or false) ~= (cb.rc32get() and true or false) then error(FLAVOR .. ": options box " .. i .. " doesn't show its setting") end
	end
	local function click(key, on)
		local cb = p.byKey[key]
		if not cb then error(FLAVOR .. ": the options page has no '" .. key .. "' box") end
		cb.checked = on; cb:GetScript("OnClick")(cb, "LeftButton")
	end
	click("swirls", false)
	if RC32_GetSwirls() ~= "clipped" then error(FLAVOR .. ": the swirls box doesn't change the setting") end
	click("swirls", true)
	if RC32_GetSwirls() ~= "classic" then error(FLAVOR .. ": the swirls box doesn't change the setting back") end
	-- every box of the orb window is on the page and works that window's own box
	for _, key in ipairs({ "health", "mana", "smooth", "artwork", "combat", "playerframe", "dots", "pet", "petvalues", "petpercent", "petwarning" }) do
		local cb = p.byKey[key]
		if not cb then error(FLAVOR .. ": the options page has no '" .. key .. "' box") end
		local was = cb.rc32get() and true or false
		if not cb.rc32available or cb.rc32available() then
			click(key, not was)
			if (cb.rc32get() and true or false) == was then error(FLAVOR .. ": the '" .. key .. "' box doesn't change its setting") end
			click(key, was)
			if (cb.rc32get() and true or false) ~= was then error(FLAVOR .. ": the '" .. key .. "' box doesn't change its setting back") end
		end
	end
	-- Track Combat ticked out of combat leaves the orb its normal color
	do
		click("combat", true)
		local r, g, b = RC32_HealthOrb.filling:GetVertexColor()
		local want = RC32CharacterData.healthOrb.orbColor
		if r and want and (math.abs(r - want.r) > 0.01 or math.abs(g - want.g) > 0.01 or math.abs(b - want.b) > 0.01) then
			error(FLAVOR .. ": ticking Track Combat out of combat recolored the health orb")
		end
	end
	-- sizes
	local hs = p.byKey["healthscale"]
	hs:GetScript("OnValueChanged")(hs, 120)
	if math.abs((RC32CharacterData.healthOrb.scale or 0) - 1.2) > 0.001 then error(FLAVOR .. ": the health size slider doesn't change the size") end
	hs:GetScript("OnValueChanged")(hs, 100)
	-- the stepping buttons
	local snd = p.byKey["sound"]
	local before = RC32CharacterData.powerFrame.maxStackSound or 1
	snd:GetScript("OnClick")(snd, "LeftButton")
	local items = snd.rc32list.items
	if #items < 2 then error(FLAVOR .. ": the sound button doesn't open a list") end
	local pick = (before == 2) and 1 or 2
	items[pick]:GetScript("OnClick")(items[pick], "LeftButton")
	if (RC32CharacterData.powerFrame.maxStackSound or 1) ~= pick then error(FLAVOR .. ": picking from the sound list doesn't set the sound") end
	RC32CharacterData.powerFrame.maxStackSound = before
	onShow(p)
	SlashCmdList["RCM"]("options")
	SlashCmdList["RCM"]("debug")
	-- a druid's orb follows the form by its spell, whatever slot it's in
	if CLASS_FILE == "DRUID" then
		local f, fi, pt = GetShapeshiftForm, GetShapeshiftFormInfo, UnitPowerType
		GetShapeshiftForm = function() return 2 end
		GetShapeshiftFormInfo = function() return 132115, true, true, 768 end
		UnitPowerType = function() return 0, "MANA" end
		if RC32_PlayerPowerType() ~= 3 then error(FLAVOR .. ": Cat Form doesn't switch the orb to energy") end
		GetShapeshiftForm = function() return 0 end
		if RC32_PlayerPowerType() ~= 0 then error(FLAVOR .. ": caster form doesn't switch the orb back to mana") end
		GetShapeshiftForm, GetShapeshiftFormInfo, UnitPowerType = f, fi, pt
	end
	-- the size slider reaches the number box
	if RC32_HasPowerNumberBox() then
		local ts = p.byKey["trackerscale"]
		ts:GetScript("OnValueChanged")(ts, 150)
		if RC32AccountData.powerTrackerScale ~= 150 then error(FLAVOR .. ": the tracker size slider doesn't reach the number box") end
		ts:GetScript("OnValueChanged")(ts, 100)
		local tr = p.byKey["trackerrotation"]
		tr:GetScript("OnValueChanged")(tr, 90)
		if not (RC32CharacterData.powerFrame and RC32CharacterData.powerFrame.boxPos) then error(FLAVOR .. ": the rotation slider doesn't move the number box") end
		RC32CharacterData.powerFrame.boxPos = nil
		tr:GetScript("OnValueChanged")(tr, 0)
		RC32CharacterData.powerFrame.boxPos = nil
	end
	-- the orb window is a switch on the page; plain /rcm opens the page, not the window
	do
		if RC32GUI.shown then Handle_RC32GUI() end
		click("window", true)
		if not RC32GUI.shown then error(FLAVOR .. ": the orb window switch doesn't show the window") end
		if p.byKey["health"].shown or p.byKey["healthscale"].shown or p.byKey["sound"].shown then error(FLAVOR .. ": the page isn't bare with the orb window in use") end
		if not p.byKey["window"].shown then error(FLAVOR .. ": the orb window switch is hidden on the bare page") end
		click("window", false)
		if RC32GUI.shown then error(FLAVOR .. ": the orb window switch doesn't hide the window") end
		if not (p.byKey["health"].shown and p.byKey["healthscale"].shown and p.byKey["sound"].shown) then error(FLAVOR .. ": the page's options don't come back when the orb window isn't in use") end
		-- off: plain /rcm goes to the page; on: to the orb window
		SlashCmdList["RCM"]("")
		if RC32GUI.shown and RC32_UsesOrbWindow() then error(FLAVOR .. ": the orb window is the default without being chosen") end
		if RC32GUI.shown then Handle_RC32GUI() end
		click("window", true)
		if RC32GUI.shown then Handle_RC32GUI() end
		SlashCmdList["RCM"]("")
		if not RC32GUI.shown then error(FLAVOR .. ": /rcm doesn't open the orb window when it's chosen as the default") end
		RC32_OnAddonCompartmentClick(ADDON, "LeftButton")
		if RC32GUI.shown then error(FLAVOR .. ": the addon menu doesn't toggle the orb window when it's the default") end
		click("window", false)
		if RC32_UsesOrbWindow() then error(FLAVOR .. ": the orb window default doesn't switch off") end
		SlashCmdList["RCM"]("window")
		if not RC32GUI.shown then error(FLAVOR .. ": /rcm window doesn't show the orb window") end
		SlashCmdList["RCM"]("window")
		if RC32GUI.shown then error(FLAVOR .. ": /rcm window doesn't hide the orb window") end
	end
	-- the orb window's own boxes for glow, swirls and the number box
	do
		local strip = RC32GUI.rc32strip
		if not strip then error(FLAVOR .. ": the orb window has no strip of extra boxes") end
		local sw = strip.checks.swirls
		sw.checked = false; sw:GetScript("OnClick")(sw, "LeftButton")
		if RC32_GetSwirls() ~= "clipped" then error(FLAVOR .. ": the orb window's swirls box doesn't change the setting") end
		sw.checked = true; sw:GetScript("OnClick")(sw, "LeftButton")
		if RC32_GetSwirls() ~= "classic" then error(FLAVOR .. ": the orb window's swirls box doesn't change the setting back") end
		local gl = strip.checks.glow
		local was = RC32_GetGlow() and true or false
		gl.checked = not was; gl:GetScript("OnClick")(gl, "LeftButton")
		if (RC32_GetGlow() and true or false) == was then error(FLAVOR .. ": the orb window's glow box doesn't change the setting") end
		gl.checked = was; gl:GetScript("OnClick")(gl, "LeftButton")
		if RC32_HasPowerNumberBox() then
			local nb = strip.checks.numberbox
			nb.checked = false; nb:GetScript("OnClick")(nb, "LeftButton")
			if RC32_PowerStyle() ~= "segments" then error(FLAVOR .. ": the orb window's number box switch doesn't change the style") end
			nb.checked = true; nb:GetScript("OnClick")(nb, "LeftButton")
			if RC32_PowerStyle() ~= "number" then error(FLAVOR .. ": the orb window's number box switch doesn't change the style back") end
		end
	end
	-- placing the glow: the values are kept, reach the model, and reset
	do
		local wasGlow = RC32_GetGlow() and true or false
		SlashCmdList["RCM"]("glowtune")
		if not RC32GlowTuner or not RC32GlowTuner.shown then error(FLAVOR .. ": /rcm glowtune doesn't open the placement window") end
		if not RC32_GetGlow() then error(FLAVOR .. ": the placement window doesn't switch the glow on") end
		local sl = RC32GlowTuner.sliders.alpha
		sl:GetScript("OnValueChanged")(sl, 0.4)
		if math.abs(RC32_GetGlowTune("alpha") - 0.4) > 0.001 then error(FLAVOR .. ": the strength slider doesn't change the glow") end
		RC32_SetGlowTune("source", 17010)
		if RC32_GetGlowTune("source") ~= 17010 then error(FLAVOR .. ": the glow effect choice isn't kept") end
		RC32_SetGlowTune()
		if RC32_GetGlowTune("alpha") ~= 1 or RC32_GetGlowTune("source") ~= 0 then error(FLAVOR .. ": resetting the glow placement doesn't") end
		SlashCmdList["RCM"]("glowtune")
		if RC32GlowTuner.shown then error(FLAVOR .. ": /rcm glowtune doesn't close the placement window") end
		RC32_SetGlow(wasGlow)
	end
	-- the extra power orb (rage and energy): on for druids only, and its boxes work
	do
		local ep = RC32_ExtraPowerOrb
		if not ep then error(FLAVOR .. ": there is no extra power orb") end
		local druid = CLASS_FILE == "DRUID"
		if RC32_GetExtraPower("enabled") ~= druid then error(FLAVOR .. ": the extra power orb's default is wrong for this class") end
		click("ep", true)
		if not ep.shown then error(FLAVOR .. ": the extra power box doesn't show the orb") end
		ep:GetScript("OnUpdate")(ep, 0.1)
		click("epvalues", true); click("eppercent", false)
		if not RC32_GetExtraPower("showValue") or RC32_GetExtraPower("showPercentage") then error(FLAVOR .. ": the extra power number boxes don't change their settings") end
		ep:GetScript("OnUpdate")(ep, 0.1)
		click("epvalues", false); click("eppercent", true)
		click("ep", false)
		if ep.shown then error(FLAVOR .. ": the extra power box doesn't hide the orb") end
		SlashCmdList["RCM"]("ep on")
		if not ep.shown then error(FLAVOR .. ": /rcm ep on doesn't show the orb") end
		SlashCmdList["RCM"]("ep off")
		click("ep", druid)
	end
	-- the minimap's addon menu entry
	RC32_OnAddonCompartmentClick(ADDON, "LeftButton")
	RC32_OnAddonCompartmentClick(ADDON, "RightButton")
	if RC32GUI.shown then Handle_RC32GUI() end
	RC32_OnAddonCompartmentEnter(ADDON, RC32GUI)
	RC32_OnAddonCompartmentLeave(ADDON, RC32GUI)
end
-- a blocked action is named in chat and kept for /rcm blocked
fire("ADDON_ACTION_FORBIDDEN", "SomeOtherAddon", "Foo()")
if #RC32_BlockedActions ~= 0 then error(FLAVOR .. ": recorded another addon's blocked action") end
fire("ADDON_ACTION_FORBIDDEN", ADDON, "TestProtected()")
if #RC32_BlockedActions ~= 1 or RC32_BlockedActions[1].what ~= "TestProtected()" then error(FLAVOR .. ": a blocked action wasn't recorded") end
SlashCmdList["RCM"]("blocked")
-- power tracker: Mistra's number box by default, the segments on request, never both
if powerFrame then
	update(0.1)
	if not powerFrame.shown then error(FLAVOR .. ": the power number box isn't shown by default") end
	if segmentedPowerTracker and segmentedPowerTracker.shown then error(FLAVOR .. ": the number box and the segments both show") end
	SlashCmdList["RCM"]("power segments")
	update(0.1)
	if powerFrame.shown then error(FLAVOR .. ": the number box stayed up after switching to segments") end
	if segmentedPowerTracker and not segmentedPowerTracker.shown then error(FLAVOR .. ": the segments don't show after switching to them") end
	SlashCmdList["RCM"]("power number")
	update(0.1)
	if not powerFrame.shown or (segmentedPowerTracker and segmentedPowerTracker.shown) then error(FLAVOR .. ": switching back to the number box failed") end
end
-- Battle Rez panel: out of combat with nobody dead it's really hidden (an
-- invisible frame would still block mouse clicks where it sits)
if RC32BattleRezPanel then
	COMBAT = false
	if SlashCmdList.RCREZ then SlashCmdList.RCREZ("hide") end
	for i = 1, 3 do update(0.25) end
	if RC32BattleRezPanel:IsShown() then error(FLAVOR .. ": Battle Rez panel invisible but still shown (blocks clicks)") end
end

local missing = {}
for k in pairs(MISSING) do missing[#missing + 1] = k end
table.sort(missing)
REPORT_MISSING = table.concat(missing, " ")
"""


def run(flavor, cls, cid, xml_code):
    toc, build, _ = CLIENTS[flavor]
    L = lupa_mod.LuaRuntime(unpack_returned_tuples=True)
    g = L.globals()
    g.ADDON_DIR = ROOT
    g.TOC_FILE = toc
    g.BUILD_TOC = build
    g.FLAVOR = flavor
    g.CLASS_FILE = cls
    g.CLASS_ID = cid
    L.execute(open(os.path.join(ROOT, "tools", "wow_env.lua"), encoding="utf-8").read())
    xml_table = L.eval("{}")
    for k, v in xml_code.items():
        xml_table[k] = v
    g.XML = xml_table
    names = L.eval("{}")
    for n in XML_NAMES:
        names[n] = True
    g.XMLNAMES = names
    L.execute(RUN)
    return str(g.REPORT_MISSING)


def main():
    flavors = sys.argv[1:] or list(CLIENTS)
    xml_code = {}
    for fn in os.listdir(ROOT):
        if fn.endswith(".xml"):
            xml_code[fn] = xml_to_lua(os.path.join(ROOT, fn))
            XML_NAMES.update(re.findall(r'name="([A-Za-z_][A-Za-z0-9_]*)"', open(os.path.join(ROOT, fn), encoding="utf-8-sig").read()))
    failed = 0
    for flavor in flavors:
        toc = CLIENTS[flavor][0]
        if not os.path.exists(os.path.join(ROOT, toc)):
            failed += 1
            print("FAIL %-7s no %s" % (flavor, toc))
            continue
        missing = set()
        bad = []
        for cls, cid in CLIENTS[flavor][2]:
            try:
                missing.update(run(flavor, cls, cid, xml_code).split())
            except Exception as e:  # noqa: BLE001
                bad.append((cls, str(e).split("\nstack traceback")[0][:500]))
        if bad:
            failed += 1
            print("FAIL %-7s %d/%d classes" % (flavor, len(bad), len(CLIENTS[flavor][2])))
            seen = set()
            for cls, err in bad:
                if err in seen:
                    print("       %-11s (same)" % cls)
                    continue
                seen.add(err)
                print("       %-11s %s" % (cls, err))
        else:
            print("OK   %-7s all %d classes" % (flavor, len(CLIENTS[flavor][2])))
        if missing and os.environ.get("SHOW_MISSING"):
            print("       not modelled: " + " ".join(sorted(missing)))
    print("ALL PASS" if not failed else "%d FAILED" % failed)
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
