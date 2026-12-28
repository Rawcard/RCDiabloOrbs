-- RC Diablo Orbs: its page in the game's own options (Options > AddOns), next
-- to the other addons', and its entry in the minimap's addon menu. Every option
-- of the orb window is here too; the orb window keeps the color and texture
-- editing, and opens from a button on this page.

local ADDON_NAME = ...
if type(ADDON_NAME) ~= "string" then ADDON_NAME = "RCDiabloOrbs" end
local TITLE = "RC Diablo Orbs"
local PREFIX = "|cFF00FF00[RCDiabloOrbs]|r "

local panel, category

local function inCombat()
	return InCombatLockdown and InCombatLockdown() and true or false
end

local function data() return RC32CharacterData or {} end

local function showTip(owner, title, text)
	if not GameTooltip or not text then return end
	pcall(function()
		GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
		GameTooltip:SetText(title, 1, 0.82, 0)
		GameTooltip:AddLine(text, 1, 1, 1, true)
		GameTooltip:Show()
	end)
end
local function hideTip() if GameTooltip then GameTooltip:Hide() end end

-- A box that works one of the orb window's own boxes: it sets that box and runs
-- its click, so both windows do exactly the same thing and stay in step.
local function windowBox(name)
	return function(on)
		local b = _G[name]
		if not b then return end
		b:SetChecked(on)
		local click = b:GetScript("OnClick")
		if click then click(b, "LeftButton", false) end
	end
end

local function addCheck(o)
	local cb = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
	cb:SetSize(24, 24)
	cb:SetPoint("TOPLEFT", panel, "TOPLEFT", o.x, o.y)
	local text = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
	text:SetPoint("LEFT", cb, "RIGHT", 2, 1)
	text:SetText(o.label)
	cb:SetScript("OnClick", function(self)
		local on = self:GetChecked() and true or false
		-- the orbs and the Blizzard player frame are protected frames: the game
		-- doesn't let an addon show or hide them during a fight
		if o.notInCombat and inCombat() then
			self:SetChecked(not on)
			print(PREFIX .. "\"" .. o.label .. "\" can't be changed during a fight. Try again after it.")
			return
		end
		o.set(on)
		if panel.refresh then panel:refresh() end
	end)
	cb:SetScript("OnEnter", function(self) showTip(self, o.label, o.tip) end)
	cb:SetScript("OnLeave", hideTip)
	cb.rc32key, cb.rc32get, cb.rc32available, cb.rc32text = o.key, o.get, o.available, text
	panel.checks[#panel.checks + 1] = cb
	panel.byKey[o.key] = cb
	return cb
end

local sliderCount = 0
local function addSlider(o)
	sliderCount = sliderCount + 1
	local name = "RC32OptionsSlider" .. sliderCount
	local s = CreateFrame("Slider", name, panel, "OptionsSliderTemplate")
	s:SetPoint("TOPLEFT", panel, "TOPLEFT", o.x, o.y)
	s:SetSize(190, 17)
	if s.SetOrientation then s:SetOrientation("HORIZONTAL") end
	s:SetMinMaxValues(o.min, o.max)
	if s.SetValueStep then s:SetValueStep(o.step or 1) end
	if s.SetObeyStepOnDrag then s:SetObeyStepOnDrag(true) end
	for suffix, value in pairs({ Text = o.label, Low = "", High = "" }) do
		local fs = _G[name .. suffix] or s[suffix]
		if fs and fs.SetText then fs:SetText(value) end
	end
	local value = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	value:SetPoint("LEFT", s, "RIGHT", 8, 0)
	s:SetScript("OnValueChanged", function(self, v)
		v = math.floor((v or self:GetValue() or 0) + 0.5)
		value:SetText(v .. (o.unit or ""))
		if panel.refreshing then return end
		o.set(v)
	end)
	s:SetScript("OnEnter", function(self) showTip(self, o.label, o.tip) end)
	s:SetScript("OnLeave", hideTip)
	s.rc32key, s.rc32get, s.rc32available, s.rc32value, s.rc32unit = o.key, o.get, o.available, value, o.unit
	panel.sliders[#panel.sliders + 1] = s
	panel.byKey[o.key] = s
	return s
end

-- a button that opens a list to pick from
local openList
local function closeList()
	if openList then openList:Hide() end
	openList = nil
end
local function paint(tex, r, g, b, a)
	if tex.SetColorTexture then tex:SetColorTexture(r, g, b, a) else tex:SetTexture(r, g, b, a) end
end
local function addCycle(o)
	local b = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
	b:SetSize(250, 22)
	b:SetPoint("TOPLEFT", panel, "TOPLEFT", o.x, o.y)
	local list = CreateFrame("Frame", nil, b)
	list:SetFrameStrata("FULLSCREEN_DIALOG")
	list:SetPoint("TOPLEFT", b, "BOTTOMLEFT", 0, -2)
	if list.SetClampedToScreen then list:SetClampedToScreen(true) end
	if list.EnableMouse then list:EnableMouse(true) end
	local edge = list:CreateTexture(nil, "BACKGROUND")
	edge:SetAllPoints()
	paint(edge, 0.6, 0.5, 0.2, 1)
	local bg = list:CreateTexture(nil, "BORDER")
	bg:SetPoint("TOPLEFT", 1, -1)
	bg:SetPoint("BOTTOMRIGHT", -1, 1)
	paint(bg, 0.05, 0.05, 0.05, 0.97)
	list:Hide()
	list.items = {}
	local ITEM = 18
	local function fill()
		local n, current = o.count(), o.get()
		for i = 1, n do
			local item = list.items[i]
			if not item then
				item = CreateFrame("Button", nil, list)
				item:SetSize(242, ITEM)
				item:SetPoint("TOPLEFT", list, "TOPLEFT", 4, -4 - (i - 1) * ITEM)
				local hl = item:CreateTexture(nil, "HIGHLIGHT")
				hl:SetAllPoints()
				paint(hl, 1, 0.82, 0, 0.25)
				item.text = item:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
				item.text:SetPoint("LEFT", 6, 0)
				item:SetScript("OnClick", function()
					closeList()
					o.set(i)
					if panel.refresh then panel:refresh() end
				end)
				list.items[i] = item
			end
			item.text:SetText(tostring(o.name(i) or i))
			if i == current then item.text:SetTextColor(1, 0.82, 0) else item.text:SetTextColor(1, 1, 1) end
			item:Show()
		end
		for i = n + 1, #list.items do list.items[i]:Hide() end
		list:SetSize(250, n * ITEM + 8)
	end
	b:SetScript("OnClick", function()
		if openList == list then closeList() return end
		closeList()
		if o.count() < 1 then return end
		fill()
		list:Show()
		openList = list
	end)
	b:SetScript("OnHide", function() if openList == list then closeList() end end)
	b:SetScript("OnEnter", function(self) showTip(self, o.label, o.tip) end)
	b:SetScript("OnLeave", hideTip)
	b.rc32key, b.rc32label, b.rc32get, b.rc32name, b.rc32available, b.rc32list, b.rc32visible = o.key, o.label, o.get, o.name, o.available, list, o.visible
	panel.cycles[#panel.cycles + 1] = b
	panel.byKey[o.key] = b
	return b
end

local function refresh(self)
	self.refreshing = true
	for _, cb in ipairs(self.checks) do
		cb:SetChecked(cb.rc32get() and true or false)
		local usable = not cb.rc32available or cb.rc32available()
		if cb.SetEnabled then cb:SetEnabled(usable and true or false) end
		local c = usable and 1 or 0.5
		cb.rc32text:SetTextColor(c, c, c)
	end
	for _, s in ipairs(self.sliders) do
		local v = math.floor((s.rc32get() or 0) + 0.5)
		s:SetValue(v)
		s.rc32value:SetText(v .. (s.rc32unit or ""))
		local usable = not s.rc32available or s.rc32available()
		if s.SetEnabled then s:SetEnabled(usable and true or false) end
		s:SetAlpha(usable and 1 or 0.4)
	end
	for _, b in ipairs(self.cycles) do
		b:SetText(b.rc32label .. ": " .. tostring(b.rc32name(b.rc32get()) or "?"))
		local usable = not b.rc32available or b.rc32available()
		if b.SetEnabled then b:SetEnabled(usable and true or false) end
	end
	-- With the original orb window in use this page is bare: only the switch.
	local bare = RC32_UsesOrbWindow()
	local function show(region, on)
		if not region then return end
		if on then region:Show() else region:Hide() end
	end
	for _, cb in ipairs(self.checks) do
		local on = not bare or cb.rc32key == "window"
		show(cb, on); show(cb.rc32text, on)
	end
	for _, s in ipairs(self.sliders) do show(s, not bare); show(s.rc32value, not bare) end
	for _, b in ipairs(self.cycles) do
		show(b, not bare)
		if bare and b.rc32list then b.rc32list:Hide() end
	end
	show(self.rc32hint, not bare)
	show(self.rc32bareNote, bare)
	self.refreshing = false
end

-- the orb window's sliders run upside down (their value is 225 minus the percent)
local function windowScale(sliderName, orbType)
	return function(v)
		if RC32SetOrbScale then RC32SetOrbScale(orbType, v) end
		local s = _G[sliderName]
		if s and s.SetValue then s:SetValue(225 - v) end
	end
end

local function build()
	if panel then return panel end
	panel = CreateFrame("Frame", "RC32OptionsPanel", UIParent)
	panel.name = TITLE
	panel.checks, panel.sliders, panel.cycles, panel.byKey = {}, {}, {}, {}
	panel:Hide()

	local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
	title:SetPoint("TOPLEFT", 16, -14)
	title:SetText(TITLE)
	local version = panel:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
	version:SetPoint("LEFT", title, "RIGHT", 8, -1)
	local meta = (type(C_AddOns) == "table" and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
	local ok, v = pcall(function() return meta and meta(ADDON_NAME, "Version") end)
	version:SetText(ok and type(v) == "string" and ("version " .. v) or "")

	-- the original orb window, as a switch: on shows it, off hides it
	addCheck({ key = "window", x = 14, y = -38, label = "Use the original orb window",
		tip = "On: /rcm and the minimap's addon menu open the original orb window (colors, textures, Battle Rez, profiles). Off: they open this page. /rcm window and /rcm options always open one or the other.",
		get = function() return RC32_UsesOrbWindow() end,
		set = function(on)
			if not RC32AccountData then RC32AccountData = {} end
			RC32AccountData.useOrbWindow = on and true or false
			if not RC32GUI or not Handle_RC32GUI then return end
			if (RC32GUI:IsShown() and true or false) ~= on then Handle_RC32GUI() end
			if on then
				-- in front of the game's Options window
				pcall(function() RC32GUI:SetFrameStrata("FULLSCREEN_DIALOG") end)
				pcall(function() RC32GUI:Raise() end)
			end
		end })
	local hint = panel:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
	hint:SetPoint("TOPLEFT", panel, "TOPLEFT", 330, -44)
	hint:SetText("Shift+drag the orbs, pet orb and number box to move them.")
	panel.rc32hint = hint
	local note = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
	note:SetPoint("TOPLEFT", panel, "TOPLEFT", 18, -72)
	note:SetText("The original orb window is in use: type /rcm to open it.\nUntick the box above to set everything on this page instead.")
	if note.SetJustifyH then note:SetJustifyH("LEFT") end
	note:Hide()
	panel.rc32bareNote = note

	local L, R, ROW = 14, 310, 26
	local y = -72
	local function row() local at = y; y = y - ROW; return at end

	-- left column: the orbs
	local y0 = y
	addCheck({ key = "health", x = L, y = row(), label = "Show health orb", notInCombat = true,
		tip = "Shows or hides the health orb.",
		get = function() return (data().healthOrb or {}).show ~= false end, set = windowBox("ShowHealthOrbCheckButton") })
	addCheck({ key = "mana", x = L, y = row(), label = "Show mana orb", notInCombat = true,
		tip = "Shows or hides the mana (energy, rage) orb.",
		get = function() return (data().manaOrb or {}).show ~= false end, set = windowBox("ShowManaOrbCheckButton") })
	addCheck({ key = "smooth", x = L, y = row(), label = "Smooth animate",
		tip = "On: the orbs slide to a new level. Off: they jump straight to it.",
		get = function() return data().smoothing ~= false end, set = windowBox("AnimateOrbValuesCheckButton") })
	addCheck({ key = "artwork", x = L, y = row(), label = "Show artwork",
		tip = "The angel and demon beside the orbs.",
		get = function() return (data().artwork or {}).show and true or false end, set = windowBox("ShowArtworkCheckButton") })
	addCheck({ key = "combat", x = L, y = row(), label = "Track combat",
		tip = "The health orb changes to its combat colors while you're in a fight, and back afterwards.",
		get = function() return (data().combat or {}).enabled and true or false end, set = windowBox("TrackCombatCheckButton") })
	addCheck({ key = "playerframe", x = L, y = row(), label = "Show Blizzard player frame", notInCombat = true,
		tip = "Shows the game's own player frame as well as the orbs.",
		get = function() return (data().defaultPlayerFrame or {}).show and true or false end, set = windowBox("ShowBlizzPlayerFrameCheckButton") })
	addCheck({ key = "dots", x = L, y = row(), label = "Show DoT tracker",
		available = function() return rawget(_G, "RC32_ToggleDotTracker") ~= nil end, -- only classes with DoTs have one
		tip = "Icons with timers for your damage-over-time effects on the target. In a fight on WoW Forever and Retail the game hides which effect is which, so the icons then show your effects in the game's order.",
		get = function() return data().dotTrackerEnabled ~= false end, set = windowBox("ShowDotTrackerCheckButton") })
	addCheck({ key = "glow", x = L, y = row(), label = "Orb glow",
		tip = "A drifting haze over the health and mana orbs, as in Mistra's Diablo Orbs. /rcm glowtune sets its strength.",
		get = function() return RC32_GetGlow() end, set = function(on) RC32_SetGlow(on) end })
	addCheck({ key = "swirls", x = L, y = row(), label = "Classic swirls",
		tip = "On: the swirls turn over the whole orb and fade as it empties (Mistra's style). Off: they only show over the filled part.",
		get = function() return RC32_GetSwirls() == "classic" end, set = function(on) RC32_SetSwirls(on and "classic" or "clipped") end })
	local leftEnd = y

	-- right column: the pet orb and the power tracker
	y = y0
	addCheck({ key = "pet", x = R, y = row(), label = "Use pet orb", notInCombat = true,
		tip = "A small orb beside the health orb with your pet's health and power.",
		get = function() return (data().petOrb or {}).enabled and true or false end, set = windowBox("UsePetOrbCheckButton") })
	addCheck({ key = "petvalues", x = R, y = row(), label = "Show pet values",
		tip = "The pet's health and power as numbers on the pet orb.",
		get = function() return (data().petOrb or {}).showValue and true or false end, set = windowBox("ShowPetOrbValuesCheckButton") })
	addCheck({ key = "petpercent", x = R, y = row(), label = "Show pet percentage",
		tip = "The pet's health and power as percentages on the pet orb.",
		get = function() return (data().petOrb or {}).showPercentage and true or false end, set = windowBox("ShowPetOrbPercentagesCheckButton") })
	addCheck({ key = "petwarning", x = R, y = row(), label = "Show pet warning",
		tip = "A warning on screen when your pet is missing or dead.",
		get = function() return data().petWarningEnabled and true or false end, set = windowBox("ShowPetWarningCheckButton") })
	addCheck({ key = "ep", x = R, y = row(), label = "Use extra power orb",
		tip = "A small orb beside the mana orb with rage in its left half and energy in its right, as in Mistra's Diablo Orbs. Shift+drag to move it.",
		get = function() return RC32_GetExtraPower("enabled") end, set = function(on) RC32_SetExtraPower("enabled", on) end })
	addCheck({ key = "epvalues", x = R, y = row(), label = "Show extra power values",
		tip = "Rage and energy as numbers on the extra power orb.",
		get = function() return RC32_GetExtraPower("showValue") end, set = function(on) RC32_SetExtraPower("showValue", on) end })
	addCheck({ key = "eppercent", x = R, y = row(), label = "Show extra power percentage",
		tip = "Rage and energy as percentages on the extra power orb.",
		get = function() return RC32_GetExtraPower("showPercentage") end, set = function(on) RC32_SetExtraPower("showPercentage", on) end })
	local hasTracker = function() return RC32_HasPowerTracker() end
	addCheck({ key = "tracker", x = R, y = row(), label = "Use power tracker", available = hasTracker,
		tip = "Shows your combo points (or class resource). Only for classes that have one.",
		get = function() return (data().powerFrame or {}).show ~= false end, set = windowBox("UsePowerTrackerCheckButton") })
	addCheck({ key = "numberbox", x = R, y = row(), label = "Power tracker as a number box",
		available = function() return RC32_HasPowerNumberBox() end,
		tip = "On: a number in a box beside the mana orb, flashing when full (Mistra's style). Off: segments around the health orb.",
		get = function() return RC32_PowerStyle() == "number" end, set = function(on) RC32_SetPowerStyle(on and "number" or "segments") end })
	addCycle({ key = "sound", x = R + 4, y = row() - 4, label = "Max stack sound", available = hasTracker,
		tip = "The sound played when your combo points (or class resource) fill up. Click to pick from the list.",
		count = function() return RC32_MaxStackSounds and #RC32_MaxStackSounds or 0 end,
		get = function() return (data().powerFrame or {}).maxStackSound or 1 end,
		name = function(i) return RC32_MaxStackSounds and RC32_MaxStackSounds[i] and RC32_MaxStackSounds[i].name end,
		set = function(i)
			if not data().powerFrame then return end
			RC32CharacterData.powerFrame.maxStackSound = i
			local snd = RC32_MaxStackSounds[i]
			if snd and snd.id and snd.id > 0 and PlaySound then pcall(PlaySound, snd.id, "Master") end
			if RC32MaxStackSoundDropdown and UIDropDownMenu_SetText and snd then pcall(UIDropDownMenu_SetText, RC32MaxStackSoundDropdown, snd.name) end
		end })

	-- sizes
	y = math.min(leftEnd, y - 8) - 22
	local SROW = 44
	local sy = y
	addSlider({ key = "healthscale", x = L + 6, y = sy, label = "Health orb size", min = 50, max = 175, unit = "%",
		tip = "The size of the health orb.",
		get = function() return ((data().healthOrb or {}).scale or 1) * 100 end, set = windowScale("RC32HealthScaleSlider", "health") })
	addSlider({ key = "manascale", x = L + 6, y = sy - SROW, label = "Mana orb size", min = 50, max = 175, unit = "%",
		tip = "The size of the mana orb.",
		get = function() return ((data().manaOrb or {}).scale or 1) * 100 end, set = windowScale("RC32ManaScaleSlider", "mana") })
	addSlider({ key = "petscale", x = L + 6, y = sy - 2 * SROW, label = "Pet orb size", min = 50, max = 175, unit = "%",
		tip = "The size of the pet orb.",
		get = function() return ((data().petOrb or {}).scale or 1) * 100 end, set = windowScale("RC32PetScaleSlider", "pet") })
	addSlider({ key = "trackerscale", x = R + 6, y = sy, label = "Power tracker size", min = 50, max = 175, unit = "%", available = hasTracker,
		tip = "The size of the number box, or of the segments.",
		get = function() return RC32AccountData and RC32AccountData.powerTrackerScale or 100 end,
		set = function(v)
			if RC32SetPowerTrackerScale then RC32SetPowerTrackerScale(v) end
			local s = RC32PowerTrackerScaleSlider
			if s and s.SetValue then s:SetValue(225 - v) end
		end })
	addSlider({ key = "trackerrotation", x = R + 6, y = sy - SROW, label = "Power tracker rotation", min = 0, max = 360, unit = "\194\176", available = hasTracker,
		tip = "Turns the number box around the mana orb, or the segments around the health orb.",
		get = function() return ((RC32AccountData and RC32AccountData.powerTrackerRotation or 270) - 270) % 360 end,
		set = function(v)
			if RC32SetPowerTrackerRotation then RC32SetPowerTrackerRotation((v + 270) % 360) end
			local s = RC32PowerTrackerRotationSlider
			if s and s.SetValue then s:SetValue(v) end
		end })

	panel:SetScript("OnShow", refresh)
	-- keep the page in step when the orb window is opened or closed elsewhere
	if RC32GUI and RC32GUI.HookScript then
		local function sync() if panel:IsShown() then refresh(panel) end end
		pcall(RC32GUI.HookScript, RC32GUI, "OnShow", sync)
		pcall(RC32GUI.HookScript, RC32GUI, "OnHide", sync)
	end
	panel.refresh = refresh
	return panel
end

local function register()
	build()
	if category ~= nil then return end
	category = false
	-- the modern Settings window (Retail, WoW Forever, current Classic clients)
	if type(Settings) == "table" and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory then
		local ok, cat = pcall(Settings.RegisterCanvasLayoutCategory, panel, TITLE)
		if ok and cat then
			pcall(Settings.RegisterAddOnCategory, cat)
			category = cat
			return
		end
	end
	-- the older Interface Options window
	if InterfaceOptions_AddCategory then
		if pcall(InterfaceOptions_AddCategory, panel) then category = panel end
	end
end

-- opens the game's options at this addon's page ("/rcm options")
function RC32_OpenGameOptions()
	register()
	if inCombat() then
		print(PREFIX .. "The game's options can't be opened by an addon during a fight. Try again after it, or use /rcm.")
		return false
	end
	if category and category ~= panel and type(Settings) == "table" and Settings.OpenToCategory then
		local id = category
		if type(category) == "table" then
			if category.GetID then id = category:GetID() elseif category.ID then id = category.ID end
		end
		if pcall(Settings.OpenToCategory, id) then return true end
	end
	if category == panel and InterfaceOptionsFrame_OpenToCategory then
		-- called twice: the first call only opens the window on some clients
		pcall(InterfaceOptionsFrame_OpenToCategory, panel)
		pcall(InterfaceOptionsFrame_OpenToCategory, panel)
		return true
	end
	print(PREFIX .. "Open the game's Options and pick RC Diablo Orbs under AddOns.")
	return false
end

-- Which of the two is the default: the original orb window, or this page.
function RC32_UsesOrbWindow()
	return RC32AccountData and RC32AccountData.useOrbWindow and true or false
end
local function toggleWindow()
	if Handle_RC32GUI then Handle_RC32GUI() end
end
local function openPage()
	-- the orb window if the page can't be opened (an addon can't open the
	-- game's Options during a fight)
	if not RC32_OpenGameOptions() and RC32GUI and not RC32GUI:IsShown() then toggleWindow() end
end
-- what plain /rcm and a left click in the minimap's addon menu do
function RC32_OpenConfig()
	if RC32_UsesOrbWindow() then toggleWindow() else openPage() end
end

-- The minimap's addon menu (the list with DBM, Questie...). The game reads
-- these function names from the TOC file. Left click: this options page.
-- Right click: the orb window.
function RC32_OnAddonCompartmentClick(_, buttonName)
	-- left click: the default; right click: the other one
	if (buttonName == "RightButton") ~= RC32_UsesOrbWindow() then toggleWindow() else openPage() end
end
function RC32_OnAddonCompartmentEnter(_, menuButton)
	if not GameTooltip or not menuButton then return end
	pcall(function()
		GameTooltip:SetOwner(menuButton, "ANCHOR_LEFT")
		GameTooltip:SetText(TITLE, 1, 0.82, 0)
		local window = RC32_UsesOrbWindow()
		GameTooltip:AddLine("Left click: " .. (window and "orb window" or "options page"), 1, 1, 1)
		GameTooltip:AddLine("Right click: " .. (window and "options page" or "orb window"), 1, 1, 1)
		GameTooltip:Show()
	end)
end
function RC32_OnAddonCompartmentLeave()
	hideTip()
end

-- a button under the orb window that leads to this page
local function addWindowButton()
	if not RC32GUI or RC32GUI.rc32moreButton then return end
	-- a strip under the window with the three settings it never had
	local strip = CreateFrame("Frame", nil, RC32GUI)
	strip:SetSize(400, 56)
	strip:SetPoint("TOP", RC32GUI, "BOTTOM", 0, -2)
	local bg = strip:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	paint(bg, 0, 0, 0, 0.8)
	strip.checks = {}
	local function stripCheck(key, x, label, tip, get, set, available, second)
		local cb = CreateFrame("CheckButton", nil, strip, "UICheckButtonTemplate")
		cb:SetSize(24, 24)
		cb:SetPoint("LEFT", strip, "LEFT", x, second and -13 or 13)
		local text = strip:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
		text:SetPoint("LEFT", cb, "RIGHT", 0, 1)
		text:SetText(label)
		cb:SetScript("OnClick", function(self)
			set(self:GetChecked() and true or false)
			strip.refresh()
			if panel and panel:IsShown() then panel:refresh() end
		end)
		cb:SetScript("OnEnter", function(self) showTip(self, label, tip) end)
		cb:SetScript("OnLeave", hideTip)
		cb.rc32get, cb.rc32available, cb.rc32text = get, available, text
		strip.checks[key] = cb
	end
	stripCheck("glow", 8, "Orb glow",
		"A drifting haze over the health and mana orbs, as in Mistra's Diablo Orbs. /rcm glowtune sets its strength.",
		function() return RC32_GetGlow() end, function(on) RC32_SetGlow(on) end)
	stripCheck("swirls", 110, "Classic swirls",
		"On: the swirls turn over the whole orb and fade as it empties (Mistra's style). Off: they only show over the filled part.",
		function() return RC32_GetSwirls() == "classic" end, function(on) RC32_SetSwirls(on and "classic" or "clipped") end)
	stripCheck("numberbox", 232, "Tracker as number box",
		"On: your combo points as a number in a box beside the mana orb, flashing when full (Mistra's style). Off: segments around the health orb.",
		function() return RC32_PowerStyle() == "number" end, function(on) RC32_SetPowerStyle(on and "number" or "segments") end,
		function() return RC32_HasPowerNumberBox() end)
	stripCheck("ep", 8, "Extra power orb",
		"A small orb beside the mana orb with rage in its left half and energy in its right, as in Mistra's Diablo Orbs. Shift+drag to move it.",
		function() return RC32_GetExtraPower("enabled") end, function(on) RC32_SetExtraPower("enabled", on) end, nil, true)
	stripCheck("epvalues", 138, "EP values",
		"Rage and energy as numbers on the extra power orb.",
		function() return RC32_GetExtraPower("showValue") end, function(on) RC32_SetExtraPower("showValue", on) end, nil, true)
	stripCheck("eppercent", 250, "EP percentage",
		"Rage and energy as percentages on the extra power orb.",
		function() return RC32_GetExtraPower("showPercentage") end, function(on) RC32_SetExtraPower("showPercentage", on) end, nil, true)
	strip.refresh = function()
		for _, cb in pairs(strip.checks) do
			cb:SetChecked(cb.rc32get() and true or false)
			local usable = not cb.rc32available or cb.rc32available()
			if cb.SetEnabled then cb:SetEnabled(usable and true or false) end
			local c = usable and 1 or 0.5
			cb.rc32text:SetTextColor(c, c, c)
		end
	end
	strip:SetScript("OnShow", strip.refresh)
	strip.refresh()
	RC32GUI.rc32strip = strip

	local b = CreateFrame("Button", nil, RC32GUI, "UIPanelButtonTemplate")
	b:SetSize(170, 22)
	b:SetPoint("TOP", strip, "BOTTOM", 0, -4)
	b:SetText("Game options page...")
	b:SetScript("OnClick", function()
		-- the page replaces the window on screen (the window would sit in front of it)
		if RC32_OpenGameOptions() and RC32GUI:IsShown() and Handle_RC32GUI then Handle_RC32GUI() end
	end)
	b:SetScript("OnEnter", function(self) showTip(self, "Game options page", "Closes this window and opens RC Diablo Orbs in the game's Options, where you can switch between this window and that page.") end)
	b:SetScript("OnLeave", hideTip)
	RC32GUI.rc32moreButton = b
end

-- /rcm glowtune: sliders that place the glow model inside the orbs, live. The
-- modern engine frames the fog model differently from the old clients, and
-- only looking at it in game shows where it has to sit. What's chosen here is
-- kept for the whole account.
local GLOW_SOURCES = {
	{ id = 0, name = "Fog effect (Mistra's)" },
	{ id = 17010, name = "Red fog" },
	{ id = 17054, name = "Purple fog" },
	{ id = 17055, name = "Green fog" },
	{ id = 17286, name = "Yellow fog" },
	{ id = 18075, name = "Turquoise fog" },
}
local GLOW_SLIDERS = {
	{ key = "alpha", label = "Strength", min = 0, max = 1.3, step = 0.05 },
	{ key = "cam", label = "Camera distance", min = 0.1, max = 6, step = 0.05 },
	{ key = "scale", label = "Model size", min = 0.1, max = 6, step = 0.05 },
	{ key = "x", label = "Depth (x)", min = -15, max = 15, step = 0.1 },
	{ key = "y", label = "Left / right (y)", min = -6, max = 6, step = 0.05 },
	{ key = "z", label = "Down / up (z)", min = -6, max = 6, step = 0.05 },
	{ key = "facing", label = "Turn", min = 0, max = 6.3, step = 0.05 },
}
local tuner
local function glowLine()
	local parts = { "source=" .. RC32_GetGlowTune("source") }
	for _, d in ipairs(GLOW_SLIDERS) do parts[#parts + 1] = d.key .. "=" .. string.format("%.2f", RC32_GetGlowTune(d.key)) end
	return table.concat(parts, " ")
end
local function buildTuner()
	if tuner then return tuner end
	tuner = CreateFrame("Frame", "RC32GlowTuner", UIParent)
	tuner:SetSize(300, 120 + #GLOW_SLIDERS * 40)
	tuner:SetPoint("CENTER", UIParent, "CENTER", 0, 120)
	tuner:SetFrameStrata("DIALOG")
	tuner:EnableMouse(true)
	tuner:SetMovable(true)
	tuner:RegisterForDrag("LeftButton")
	tuner:SetScript("OnDragStart", tuner.StartMoving)
	tuner:SetScript("OnDragStop", tuner.StopMovingOrSizing)
	if tuner.SetClampedToScreen then tuner:SetClampedToScreen(true) end
	local edge = tuner:CreateTexture(nil, "BACKGROUND")
	edge:SetAllPoints()
	paint(edge, 0.6, 0.5, 0.2, 1)
	local bg = tuner:CreateTexture(nil, "BORDER")
	bg:SetPoint("TOPLEFT", 1, -1)
	bg:SetPoint("BOTTOMRIGHT", -1, 1)
	paint(bg, 0.05, 0.05, 0.05, 0.95)
	local title = tuner:CreateFontString(nil, "ARTWORK", "GameFontNormal")
	title:SetPoint("TOP", 0, -8)
	title:SetText(RC32_GlowUsesTextures() and "Orb glow strength (drag to move)" or "Orb glow placement (drag to move)")

	local source = CreateFrame("Button", nil, tuner, "UIPanelButtonTemplate")
	source:SetSize(260, 22)
	source:SetPoint("TOP", 0, -28)
	local function sourceIndex()
		local id = RC32_GetGlowTune("source")
		for i, s in ipairs(GLOW_SOURCES) do if s.id == id then return i end end
		return 1
	end
	source:SetScript("OnClick", function()
		local i = sourceIndex() + 1
		if i > #GLOW_SOURCES then i = 1 end
		RC32_SetGlowTune("source", GLOW_SOURCES[i].id)
		tuner.refresh()
	end)
	source:SetScript("OnEnter", function(self) showTip(self, "Effect", "Which effect is drawn. Click for the next one. If one shows nothing, this game client doesn't have it.") end)
	source:SetScript("OnLeave", hideTip)

	tuner.sliders = {}
	for i, d in ipairs(GLOW_SLIDERS) do
		local name = "RC32GlowTunerSlider" .. i
		local s = CreateFrame("Slider", name, tuner, "OptionsSliderTemplate")
		s:SetPoint("TOP", tuner, "TOP", -20, -34 - i * 40)
		s:SetSize(200, 17)
		if s.SetOrientation then s:SetOrientation("HORIZONTAL") end
		s:SetMinMaxValues(d.min, d.max)
		if s.SetValueStep then s:SetValueStep(d.step) end
		if s.SetObeyStepOnDrag then s:SetObeyStepOnDrag(true) end
		for suffix, value in pairs({ Text = d.label, Low = "", High = "" }) do
			local fs = _G[name .. suffix] or s[suffix]
			if fs and fs.SetText then fs:SetText(value) end
		end
		local value = tuner:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
		value:SetPoint("LEFT", s, "RIGHT", 8, 0)
		s:SetScript("OnValueChanged", function(self, v)
			v = v or self:GetValue() or 0
			v = math.floor(v / d.step + 0.5) * d.step
			value:SetText(string.format("%.2f", v))
			if tuner.refreshing then return end
			RC32_SetGlowTune(d.key, v)
		end)
		s.rc32key, s.rc32value = d.key, value
		tuner.sliders[d.key] = s
	end

	local function button(text, x, onClick)
		local b = CreateFrame("Button", nil, tuner, "UIPanelButtonTemplate")
		b:SetSize(86, 22)
		b:SetPoint("BOTTOMLEFT", tuner, "BOTTOMLEFT", x, 10)
		b:SetText(text)
		b:SetScript("OnClick", onClick)
		return b
	end
	button("Reset", 12, function() RC32_SetGlowTune() tuner.refresh() end)
	button("Print", 107, function() print(PREFIX .. "glow: " .. glowLine()) end)
	button("Close", 202, function() tuner:Hide() end)

	tuner.refresh = function()
		tuner.refreshing = true
		-- where the glow is drawn from pictures (Retail, WoW Forever) there's no
		-- model to place: only its strength
		local model = not RC32_GlowUsesTextures()
		if model then source:Show() else source:Hide() end
		for key, s in pairs(tuner.sliders) do
			if model or key == "alpha" then s:Show(); s.rc32value:Show() else s:Hide(); s.rc32value:Hide() end
		end
		-- only as tall as what's in it: the strength slider sits first
		if model then
			tuner:SetHeight(120 + #GLOW_SLIDERS * 40)
		else
			tuner:SetHeight(125)
			local st = tuner.sliders.alpha
			st:ClearAllPoints()
			st:SetPoint("TOP", tuner, "TOP", -20, -48)
		end
		source:SetText("Effect: " .. GLOW_SOURCES[sourceIndex()].name)
		for key, s in pairs(tuner.sliders) do
			local v = RC32_GetGlowTune(key)
			s:SetValue(v)
			s.rc32value:SetText(string.format("%.2f", v))
		end
		tuner.refreshing = false
	end
	tuner:SetScript("OnShow", tuner.refresh)
	tuner:Hide()
	return tuner
end
function RC32_ToggleGlowTuner()
	buildTuner()
	if tuner:IsShown() then
		tuner:Hide()
		return
	end
	-- there's nothing to place with the glow off
	if not RC32_GetGlow() then
		RC32_SetGlow(true)
		print(PREFIX .. "Orb glow switched on so you can see it while placing it.")
	end
	tuner:Show()
	tuner.refresh()
end

local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN")
f:SetScript("OnEvent", function(self)
	self:UnregisterAllEvents()
	register()
	addWindowButton()
end)
