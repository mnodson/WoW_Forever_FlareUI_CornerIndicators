-- Corner Indicators: the /fci window, dressed as FlareUI's own windows (Settings/Panel.lua, the
-- Pick Your Colours window in Settings/ColorPicker.lua): the indicators on the left, the selected one's
-- settings in two columns in the middle, and a real FlareUI sample tile on the right with every
-- indicator painted on it, plus the layout's Spacing.
local _, CI = ...
if not CI.ok then return end
local L = CI.L
CI.Config = {}
local C = CI.Config
local D = CI.Data

local ns = FlareUI
local Panel = ns and ns.SettingsPanel
local FONT = Panel and Panel.FONT or {}
local function Font(name) return FONT[name] or name end

local WIDTH, HEIGHT = 1150, 620
local LIST_W, COL_W = 220, 300            -- the editor holds two columns of COL_W
local EDIT_W = 2 * COL_W
local TOP_Y, FOOT_H = 62, 62
local ROW_H, LIST_INSET = 38, 8          -- a list row: the name, its position under it
local LABEL_X, CONTROL_X = 16, 122
local CONTROL_W = COL_W - CONTROL_X - 14
local PREVIEW_MAX_SCALE, PREVIEW_FILL = 1.5, 0.75   -- the sample tile's zoom, and its share of the area
local LINE = { 0.65, 0.49, 0.27, 0.6 }   -- the bronze rule under a section head (ColorPicker.lua BuildList)
local EN_DASH = "\226\128\147"

local win, built
local controls = {}       -- enabled while an indicator is selected (Refresh greys some per kind)
local rows = {}           -- the list's row buttons, reused
local sample              -- the preview's tile: { holder, tile, layers, w, h }
local rebuildPending

C.selected = nil

local function Selected()
    return C.selected and D.Find(C.selected) or nil
end

local function Tiles() return CI.Tiles end

--------------------------------------------------
-- 1. WIDGETS (FlareUI's panel kit when it's there, Blizzard's plain ones if not)
--------------------------------------------------
local function Box(f)
    if Panel and Panel.Box then
        Panel.Box(f, 0.35)
    else
        f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
        f:SetBackdropColor(0, 0, 0, 0.35)
        f:SetBackdropBorderColor(0.4, 0.3, 0.2, 1)
    end
end

local function Button(parent, text, w, h)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(w, h)
    if Panel and Panel.SkinButton then Panel.SkinButton(b) end
    b:SetText(text)
    return b
end

local function Text(parent, font, text)
    local fs = parent:CreateFontString(nil, "OVERLAY", Font(font))
    if text then fs:SetText(text) end
    return fs
end

-- a column of the editor: a frame COL_W wide, x from the box's left
local function Column(box, x)
    local col = CreateFrame("Frame", nil, box)
    col:SetPoint("TOPLEFT", x, 0)
    col:SetPoint("BOTTOMLEFT", x, 0)
    col:SetWidth(COL_W)
    return col
end

-- a section head: the title in gold over a bronze rule, as the colour window's groups
local function Header(parent, text, y)
    local fs = Text(parent, "GameFontNormalLarge", text)
    fs:SetPoint("TOPLEFT", LABEL_X - 2, y)
    local line = parent:CreateTexture(nil, "ARTWORK")
    line:SetPoint("TOPLEFT", LABEL_X - 4, y - 22)
    line:SetPoint("TOPRIGHT", -12, y - 22)
    line:SetHeight(1)
    line:SetColorTexture(LINE[1], LINE[2], LINE[3], LINE[4])
    return fs
end

local function RowLabel(parent, text, y)
    local fs = Text(parent, "GameFontHighlightSmall", text)
    fs:SetPoint("TOPLEFT", LABEL_X, y - 6)
    return fs
end

local function Switch(parent, label)
    local s
    if Panel and Panel.Switch then
        s = Panel.Switch(parent)
    else
        s = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
        s:SetSize(26, 26)
    end
    s.label = Text(parent, "GameFontHighlightSmall", label)
    s.label:SetPoint("LEFT", s, "RIGHT", 4, 0)
    -- (the label greys with its switch; Put shows or hides both)
    s:HookScript("OnEnable", function(self) self.label:SetAlpha(1) end)
    s:HookScript("OnDisable", function(self) self.label:SetAlpha(0.45) end)
    function s:Put(shown)
        self:SetShown(shown)
        self.label:SetShown(shown)
    end
    return s
end

local function Dropdown(parent, width)
    local ok, dd = pcall(CreateFrame, "DropdownButton", nil, parent, "WowStyle2DropdownTemplate")
    if not ok then dd = CreateFrame("DropdownButton", nil, parent, "WowStyle1DropdownTemplate") end
    dd:SetWidth(width)
    return dd
end

-- a dropdown of radios bound to a field of the selected indicator
local function Choice(parent, y, values, labels, field)
    local dd = Dropdown(parent, CONTROL_W)
    dd:SetPoint("TOPLEFT", CONTROL_X, y)
    dd:SetupMenu(function(_, root)
        for _, value in ipairs(values) do
            root:CreateRadio(labels[value], function()
                local ind = Selected()
                return ind ~= nil and (ind[field] or values[1]) == value
            end, function()
                local ind = Selected()
                if ind then
                    ind[field] = value
                    C.Changed()
                end
            end)
        end
    end)
    controls[#controls + 1] = dd
    return dd
end

-- Blizzard's slider with steppers; onChange(value) runs only for the player's own moves
local function Slider(parent, y, minValue, maxValue, onChange)
    local s = CreateFrame("Frame", nil, parent, "MinimalSliderWithSteppersTemplate")
    s:SetWidth(CONTROL_W - 30)
    s:SetPoint("TOPLEFT", CONTROL_X, y)
    local M = MinimalSliderWithSteppersMixin
    local formatters = { [M.Label.Right] = CreateMinimalSliderFormatter(M.Label.Right, function(v) return tostring(math.floor(v + 0.5)) end) }
    s:Init(minValue, minValue, maxValue, maxValue - minValue, formatters)
    s:RegisterCallback(M.Event.OnValueChanged, function(_, value)
        if s.fciQuiet then return end
        onChange(math.floor(value + 0.5))
    end, s)
    function s:Show_(value)
        self.fciQuiet = true
        self:SetValue(value)
        self.fciQuiet = nil
    end
    controls[#controls + 1] = s
    return s
end

-- a colour swatch in a bronze rim (as the colour window's rows); get() returns { r, g, b, a }
local function ColorButton(parent, y, get, set)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(22, 22)
    b:SetPoint("TOPLEFT", CONTROL_X, y - 2)
    local rim = b:CreateTexture(nil, "ARTWORK", nil, 1)
    rim:SetAllPoints()
    rim:SetColorTexture(LINE[1], LINE[2], LINE[3], 1)
    local checker = b:CreateTexture(nil, "ARTWORK", nil, 2)   -- shows through a see-through colour
    checker:SetPoint("TOPLEFT", 2, -2)
    checker:SetPoint("BOTTOMRIGHT", -2, 2)
    checker:SetColorTexture(0.25, 0.25, 0.25, 1)
    b.swatch = b:CreateTexture(nil, "ARTWORK", nil, 3)
    b.swatch:SetAllPoints(checker)
    b.hex = Text(parent, "GameFontDisableSmall")
    b.hex:SetPoint("LEFT", b, "RIGHT", 8, 0)
    function b:Refresh()
        local c = get()
        if c then
            self.swatch:SetColorTexture(c[1], c[2], c[3], c[4] or 1)
            self.hex:SetFormattedText("%02X%02X%02X  %d%%", c[1] * 255 + 0.5, c[2] * 255 + 0.5, c[3] * 255 + 0.5, (c[4] or 1) * 100 + 0.5)
        else
            self.swatch:SetColorTexture(0.3, 0.3, 0.3, 1)
            self.hex:SetText("")
        end
    end
    b:SetScript("OnClick", function()
        local c = get()
        if not c then return end
        local before = { c[1], c[2], c[3], c[4] or 1 }
        local function Picked()
            local r, g, bl = ColorPickerFrame:GetColorRGB()
            set({ r, g, bl, ColorPickerFrame:GetColorAlpha() })
        end
        if ColorPickerFrame and ColorPickerFrame.SetupColorPickerAndShow then
            ColorPickerFrame:SetupColorPickerAndShow({
                r = before[1], g = before[2], b = before[3], hasOpacity = true, opacity = before[4],
                swatchFunc = Picked, opacityFunc = Picked,
                cancelFunc = function() set(before) end,
            })
        end
    end)
    b:SetScript("OnEnable", function(self) self:SetAlpha(1) self.hex:SetAlpha(1) end)
    b:SetScript("OnDisable", function(self) self:SetAlpha(0.4) self.hex:SetAlpha(0.4) end)
    controls[#controls + 1] = b
    return b
end

--------------------------------------------------
-- 2. CHANGES
--------------------------------------------------
-- the tiles rebuild a moment later (a slider drag sends a value every frame); the window at once
function C.Changed()
    if InCombatLockdown() and win then win.combatNote:Show() end
    if not rebuildPending then
        rebuildPending = true
        C_Timer.After(0.15, function()
            rebuildPending = nil
            local T = Tiles()
            if T and T.RebuildAll then T.RebuildAll() end
        end)
    end
    C.Refresh()
end

local function IDsText(ind)
    local ids = {}
    for id in pairs(D.IDs(ind)) do ids[#ids + 1] = id end
    table.sort(ids)
    if #ids == 0 then
        if (ind.spell or "") == "" then return L["Type a spell name or ID, then Enter."] end
        return L["|cffff8040Not found yet:|r cast it once out of combat."]
    end
    local icon = ""
    local tex = C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(ids[1])
    if tex and (not canaccessvalue or canaccessvalue(tex)) then icon = "|T" .. tex .. ":16:16:0:0:64:64:5:59:5:59|t  " end
    return icon .. L["Spell IDs: %s"]:format(table.concat(ids, ", "))
end

--------------------------------------------------
-- 3. THE LIST (left)
--------------------------------------------------
local function ListRow(i)
    local row = rows[i]
    if row then return row end
    row = CreateFrame("Button", nil, win.listChild)
    row:SetHeight(ROW_H)
    local hl = row:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    row.sel = row:CreateTexture(nil, "BACKGROUND")
    row.sel:SetAllPoints()
    if Panel and Panel.Rounded then
        Panel.Rounded(hl, 1, 0.82, 0.45, 0.10)
        Panel.Rounded(row.sel, 1, 0.82, 0.45, 0.22)
    else
        hl:SetColorTexture(1, 0.82, 0.45, 0.10)
        row.sel:SetColorTexture(1, 0.82, 0.45, 0.22)
    end
    -- the indicator itself, in its own look (a Frame Border one: a hollow square)
    local T = Tiles()
    if T and T.NewSwatch then
        row.sw = T.NewSwatch(row)
        row.sw:SetSize(14, 14)
        row.sw:SetPoint("LEFT", 8, 0)
    end
    row.ring = row:CreateTexture(nil, "ARTWORK", nil, 1)
    row.ring:SetSize(14, 14)
    row.ring:SetPoint("LEFT", 8, 0)
    row.hole = row:CreateTexture(nil, "ARTWORK", nil, 2)
    row.hole:SetPoint("TOPLEFT", row.ring, "TOPLEFT", 3, -3)
    row.hole:SetPoint("BOTTOMRIGHT", row.ring, "BOTTOMRIGHT", -3, 3)
    row.hole:SetColorTexture(0.06, 0.05, 0.04, 1)
    -- the name over the row's middle, its position under it, both the row's full width
    row.name = Text(row, "GameFontHighlight")
    row.name:SetPoint("BOTTOMLEFT", row, "LEFT", 32, 1)
    row.name:SetPoint("RIGHT", -6, 0)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)
    row.where = Text(row, "GameFontDisableSmall")
    row.where:SetPoint("TOPLEFT", row, "LEFT", 32, -2)
    row.where:SetPoint("RIGHT", -6, 0)
    row.where:SetJustifyH("LEFT")
    row.where:SetWordWrap(false)
    row:SetScript("OnClick", function(self)
        if ns and ns.ButtonSound then ns.ButtonSound() end
        C.selected = self.id
        C.Refresh()
    end)
    rows[i] = row
    return row
end

local function RefreshList()
    local list = D.List()
    local T = Tiles()
    for i, ind in ipairs(list) do
        local row = ListRow(i)
        row.id = ind.id
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
        row:SetPoint("TOPRIGHT", 0, -(i - 1) * ROW_H)
        row.name:SetText(D.Name(ind) or "|cff888888(new)|r")
        row.where:SetText(D.POSITION_LABELS[ind.position] or "")
        local color = D.ShownColor(ind)
        local border = ind.position == D.BORDER
        row.ring:SetShown(border or not row.sw)
        row.hole:SetShown(border)
        if border or not row.sw then
            row.ring:SetColorTexture(color[1], color[2], color[3], 1)
            if row.sw then row.sw:Hide() end
        else
            T.StyleSwatch(row.sw, ind, 14, color)
            row.sw:Show()
        end
        row.sel:SetShown(ind.id == C.selected)
        row:SetAlpha(ind.enabled and 1 or 0.45)
        row:Show()
    end
    for i = #list + 1, #rows do rows[i]:Hide() end
    win.listChild:SetHeight(math.max(1, #list * ROW_H))
    win.empty:SetShown(#list == 0)
end

--------------------------------------------------
-- 4. THE PREVIEW (right): a FlareUI party sample tile, as the settings pages' pictures
--------------------------------------------------
local function BuildSample()
    local PF = ns and ns.PartyFrames
    if not (PF and PF.SampleTile and PF.DrawSampleTile) then return nil end
    local holder = CreateFrame("Frame", nil, win.previewArea)
    local ok, tile = pcall(PF.SampleTile, holder, nil, nil, 1)
    if not (ok and tile and tile.Health) then holder:Hide() return nil end
    tile:ClearAllPoints()
    tile:SetPoint("TOPLEFT", holder, "TOPLEFT")
    return { holder = holder, tile = tile, layers = {} }
end

-- a plain stand-in when FlareUI's samples can't be made
local function BuildMock()
    local holder = CreateFrame("Frame", nil, win.previewArea, "BackdropTemplate")
    holder:SetSize(120, 54)
    Box(holder)
    local health = holder:CreateTexture(nil, "ARTWORK")
    health:SetPoint("TOPLEFT", 2, -2)
    health:SetPoint("BOTTOMRIGHT", -2, 2)
    health:SetColorTexture(0.1, 0.5, 0.1, 1)
    return { holder = holder, tile = { Health = health }, layers = {}, mock = true, w = 120, h = 54 }
end

local function RefreshPreview()
    sample = sample or BuildSample() or BuildMock()
    local s = sample
    -- drawn again each time: the frames' own settings may have changed since (FlareUI's look)
    if not s.mock then
        local ok, w, h = pcall(ns.PartyFrames.DrawSampleTile, s.tile)
        if ok and w and h then s.w, s.h = w, h end
        s.holder:SetSize(s.w or 1, s.h or 1)
    end
    -- a little larger than in play (PREVIEW_MAX_SCALE), and never more than PREVIEW_FILL of the area
    local aw, ah = win.previewArea:GetWidth() - 16, win.previewArea:GetHeight() - 16
    local scale = 1
    if s.w and s.h and s.w > 0 and s.h > 0 and aw > 0 and ah > 0 then
        scale = math.min(PREVIEW_MAX_SCALE, aw * PREVIEW_FILL / s.w, ah * PREVIEW_FILL / s.h)
    end
    s.holder:SetScale(scale)
    s.holder:ClearAllPoints()
    s.holder:SetPoint("CENTER", win.previewArea, "CENTER", 0, 0)
    local T = Tiles()
    -- by Layer, over the sample's own pieces as on the real frames
    local owner = s.mock and s.holder or s.tile
    if T and T.PaintLayered then T.PaintLayered(owner, s.tile.Health, s.layers, C.selected, owner) end
end

--------------------------------------------------
-- 5. REFRESH
--------------------------------------------------
local function SetEnabled(w, on)
    if w and w.SetEnabled then w:SetEnabled(on and true or false) end
end

function C.Refresh()
    if not built then return end
    local ind = Selected()
    if not ind then
        local first = D.List()[1]
        C.selected = first and first.id or nil
        ind = first
    end
    local has = ind ~= nil
    for _, w in ipairs(controls) do SetEnabled(w, has) end
    win.deleteBtn:SetEnabled(has)

    local debuff = has and D.IsDebuff(ind)
    local border = has and ind.position == D.BORDER
    local look = has and D.Look(ind) or nil
    local textured = look and look.borderStyle ~= D.SOLID
    -- what doesn't apply greys out: a Frame Border is drawn in its Colour, Solid at Thickness or a border
    -- texture at Border Size; a circle or a border texture has no Corner Radius; rounded corners fill
    -- with a solid colour
    if has then
        if border then
            for _, w in ipairs({ win.shapeDrop, win.radiusSlider, win.paddingSlider, win.textureDrop, win.borderColorBtn, win.timeDrop }) do
                SetEnabled(w, false)
            end
            SetEnabled(win.thickSlider, not textured)
            SetEnabled(win.borderSlider, textured)
        else
            SetEnabled(win.radiusSlider, not look.circle and not textured)
            SetEnabled(win.paddingSlider, textured)
            SetEnabled(win.textureDrop, look.radius == 0 or look.circle or textured)
        end
        SetEnabled(win.mineCheck, not debuff)
        SetEnabled(win.colorBtn, not (debuff and ind.typeColor ~= false))
    end

    -- Aura: a spell for a buff, the types for a debuff
    win.spellLabel:SetShown(not debuff)
    win.spellBox:SetShown(not debuff)
    win.idsText:SetShown(not debuff)
    local others = has and not debuff and D.Others(ind)
    win.familyCheck:Put(others and true or false)
    if others then
        win.familyCheck.label:SetText(L["Also match %s"]:format(table.concat(others, ", ")))
        win.familyCheck:SetChecked(ind.family ~= false)
    else
        win.familyCheck:SetChecked(false)
    end
    local cures = D.Cures()
    local anyCure = false
    local placed = 0
    for i, t in ipairs(D.DISPEL_TYPES) do
        local sw = win.typeChecks[i]
        local show = debuff and cures[t] and true or false
        sw:Put(show)
        -- the types the class cures, side by side in one row
        if show then
            sw:ClearAllPoints()
            sw:SetPoint("TOPLEFT", LABEL_X - 4 + placed * 92, -76)
            placed = placed + 1
        end
        if cures[t] then anyCure = true end
        sw:SetChecked(debuff and (not ind.dispelTypes or ind.dispelTypes[t]) or false)
    end
    win.cureNote:SetShown(debuff)
    win.cureNote:SetText(anyCure and L["Shows only while a debuff you can cure is on the unit."]
        or L["|cffff8040Your class can't cure debuffs.|r"])
    win.typeColorCheck:Put(debuff and true or false)
    win.typeColorCheck:SetChecked(debuff and ind.typeColor ~= false)
    win.sizeSlider:SetShown(not border)
    win.thickSlider:SetShown(border)
    win.sizeLabel:SetText(border and L["Thickness"] or L["Size"])

    RefreshList()
    if has then
        win.spellBox:SetText(ind.spell or "")
        win.idsText:SetText(IDsText(ind))
        win.sizeSlider:Show_(ind.size or D.SIZE_DEFAULT)
        win.thickSlider:Show_(ind.thickness or D.THICK_DEFAULT)
        win.insetSlider:Show_(D.Inset(ind.position))
        win.radiusSlider:Show_(ind.radius or 0)
        win.borderSlider:Show_(ind.borderSize or 1)
        win.paddingSlider:Show_(ind.padding or 0)
        win.mineCheck:SetChecked(ind.mine)
        win.enabledCheck:SetChecked(ind.enabled)
    else
        win.spellBox:SetText("")
        win.idsText:SetText(L["Click New to add an indicator."])
        win.mineCheck:SetChecked(false)
        win.enabledCheck:SetChecked(false)
    end
    for _, dd in ipairs({ win.kindDrop, win.posDrop, win.shapeDrop, win.timeDrop, win.textureDrop, win.styleDrop, win.layerDrop }) do dd:GenerateMenu() end
    win.colorBtn:Refresh()
    win.borderColorBtn:Refresh()
    win.spacingSlider:Show_(D.Spacing())
    local T = Tiles()
    win.testCheck:SetChecked(T and T.testing or false)
    RefreshPreview()
end

--------------------------------------------------
-- 6. THE EDITOR (two columns)
--------------------------------------------------
local function TextureMenu(_, root)
    pcall(root.SetScrollMode, root, 320)
    local function Pick(value)
        return function() local ind = Selected() return ind ~= nil and (ind.texture or "") == value end,
            function() local ind = Selected() if ind then ind.texture = value C.Changed() end end
    end
    local isSel, onPick = Pick("")
    root:CreateRadio(L["Solid Colour"], isSel, onPick)
    local K = ns and ns.UnitFrames and ns.UnitFrames.Kit
    local list = K and K.BuildTextureValues and K.BuildTextureValues()
    if type(list) == "function" then list = list() end
    if type(list) == "table" and #list > 0 then
        root:CreateDivider()
        for _, v in ipairs(list) do
            if v.isDivider then
                root:CreateDivider()
            elseif v.value then
                local s, p = Pick(v.value)
                root:CreateRadio(v.text or v.value, s, p)
            end
        end
    end
end

local function StyleMenu(_, root)
    pcall(root.SetScrollMode, root, 320)
    local T = Tiles()
    local styles = T and T.BorderStyles and T.BorderStyles() or { { L["Solid"], D.SOLID } }
    for _, v in ipairs(styles) do
        if v == "divider" then
            root:CreateDivider()
        else
            root:CreateRadio(v[1], function()
                local ind = Selected()
                return ind ~= nil and (ind.borderStyle or D.SOLID) == v[2]
            end, function()
                local ind = Selected()
                if not ind then return end
                ind.borderStyle = v[2]
                -- a border texture wants a larger edge than a solid line: a first pick starts it at 8
                if v[2] ~= D.SOLID and (ind.borderSize or 1) < 4 then ind.borderSize = 8 end
                -- and a little padding, so the texture's rounded corners cover the fill
                if v[2] ~= D.SOLID and ind.padding == nil then ind.padding = 2 end
                C.Changed()
            end)
        end
    end
end

local function BuildAura(col)
    Header(col, L["Aura"], -10)
    RowLabel(col, L["Kind"], -42)
    win.kindDrop = Choice(col, -42, D.KINDS, D.KIND_LABELS, "kind")

    -- a buff: its spell
    win.spellLabel = RowLabel(col, L["Spell"], -78)
    local spellBox = CreateFrame("EditBox", nil, col, "InputBoxTemplate")
    spellBox:SetSize(CONTROL_W - 6, 22)
    spellBox:SetPoint("TOPLEFT", CONTROL_X + 6, -78)
    spellBox:SetAutoFocus(false)
    local function Commit(self)
        local ind = Selected()
        if not ind then return end
        local text = strtrim(self:GetText() or "")
        if text == (ind.spell or "") then return end
        D.SetSpell(ind, text)
        C.Changed()
    end
    spellBox:SetScript("OnEnterPressed", function(self) Commit(self) self:ClearFocus() end)
    spellBox:SetScript("OnEditFocusLost", Commit)
    spellBox:SetScript("OnEscapePressed", function(self)
        local ind = Selected()
        self:SetText(ind and ind.spell or "")
        self:ClearFocus()
    end)
    win.spellBox = spellBox
    controls[#controls + 1] = spellBox
    local ids = Text(col, "GameFontDisableSmall")
    ids:SetPoint("TOPLEFT", LABEL_X, -108)
    ids:SetWidth(COL_W - 2 * LABEL_X)
    ids:SetJustifyH("LEFT")
    win.idsText = ids

    -- a buff with a group-wide version (or a single-target one): match that too
    win.familyCheck = Switch(col, "")
    win.familyCheck:SetPoint("TOPLEFT", LABEL_X - 4, -128)
    win.familyCheck:SetScript("OnClick", function(self)
        local ind = Selected()
        if ind then ind.family = self:GetChecked() and true or false C.Changed() end
    end)
    win.familyCheck:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(L["Also match"], 1, 0.82, 0)
        GameTooltip:AddLine(L["Shows for either version of this buff, the single-target one or the group-wide one. Only my casts still applies."], 1, 1, 1, true)
        GameTooltip:Show()
    end)
    win.familyCheck:HookScript("OnLeave", function() GameTooltip:Hide() end)
    win.familyCheck:Put(false)
    controls[#controls + 1] = win.familyCheck

    -- a debuff: the types it looks for, two to a row (only the ones the class cures show)
    win.typeChecks = {}
    for i, t in ipairs(D.DISPEL_TYPES) do
        local sw = Switch(col, t)
        local c = D.TypeColor(t)
        sw.label:SetTextColor(c[1], c[2], c[3])
        local slot = i - 1
        sw:SetPoint("TOPLEFT", LABEL_X - 4 + (slot % 2) * 130, -74 - math.floor(slot / 2) * 28)
        sw:SetScript("OnClick", function(self)
            local ind = Selected()
            if not ind then return end
            if not ind.dispelTypes then
                ind.dispelTypes = {}
                for _, x in ipairs(D.DISPEL_TYPES) do ind.dispelTypes[x] = true end
            end
            ind.dispelTypes[t] = self:GetChecked() and true or false
            C.Changed()
        end)
        sw:Put(false)
        win.typeChecks[i] = sw
    end
    win.cureNote = Text(col, "GameFontDisableSmall")
    win.cureNote:SetPoint("TOPLEFT", LABEL_X, -110)
    win.cureNote:SetWidth(COL_W - 2 * LABEL_X)
    win.cureNote:SetJustifyH("LEFT")
end

local function BuildLook(col)
    Header(col, L["Look"], -158)
    RowLabel(col, L["Position"], -190)
    win.posDrop = Choice(col, -190, D.POSITION_CHOICES, D.POSITION_LABELS, "position")
    -- Inset: the selected indicator's position's, shared by every indicator there
    RowLabel(col, L["Inset"], -226)
    win.insetSlider = Slider(col, -226, 0, D.INSET_MAX, function(v)
        local ind = Selected()
        if ind then D.SetInset(ind.position, v) C.Changed() end
    end)
    win.insetSlider:SetScript("OnEnter", function(self)
        local ind = Selected()
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(L["Inset"], 1, 0.82, 0)
        GameTooltip:AddLine((L["How far in from the frame's edge indicators sit at %s. Every indicator at that position shares it."]):format(
            ind and D.POSITION_LABELS[ind.position] or L["this position"]), 1, 1, 1, true)
        GameTooltip:Show()
    end)
    win.insetSlider:SetScript("OnLeave", function() GameTooltip:Hide() end)
    RowLabel(col, L["Shape"], -262)
    win.shapeDrop = Choice(col, -262, D.SHAPES, D.SHAPE_LABELS, "shape")
    RowLabel(col, L["Corner Radius"], -298)
    win.radiusSlider = Slider(col, -298, 0, D.RADIUS_MAX, function(v)
        local ind = Selected()
        if ind then ind.radius = v C.Changed() end
    end)
    win.sizeLabel = RowLabel(col, L["Size"], -334)
    win.sizeSlider = Slider(col, -334, D.SIZE_MIN, D.SIZE_MAX, function(v)
        local ind = Selected()
        if ind then ind.size = v C.Changed() end
    end)
    -- (Frame Border: Thickness in Size's place)
    win.thickSlider = Slider(col, -334, D.THICK_MIN, D.THICK_MAX, function(v)
        local ind = Selected()
        if ind then ind.thickness = v C.Changed() end
    end)
    win.thickSlider:Hide()
    RowLabel(col, L["Colour"], -370)
    win.colorBtn = ColorButton(col, -370, function()
        local ind = Selected()
        return ind and D.Look(ind).color
    end, function(c)
        local ind = Selected()
        if ind then ind.color = c C.Changed() end
    end)
    RowLabel(col, L["Fill Texture"], -406)
    local tex = Dropdown(col, CONTROL_W)
    tex:SetPoint("TOPLEFT", CONTROL_X, -406)
    tex:SetupMenu(TextureMenu)
    win.textureDrop = tex
    controls[#controls + 1] = tex
    -- a curable debuff: the colour of its type (Magic blue, Curse purple, ...), set by the game
    win.typeColorCheck = Switch(col, L["Colour by debuff type"])
    win.typeColorCheck:SetPoint("TOPLEFT", LABEL_X - 4, -440)
    win.typeColorCheck:SetScript("OnClick", function(self)
        local ind = Selected()
        if ind then ind.typeColor = self:GetChecked() and true or false C.Changed() end
    end)
    win.typeColorCheck:Put(false)
    controls[#controls + 1] = win.typeColorCheck
end

local function BuildBorderAndBehaviour(col)
    Header(col, L["Border"], -10)
    RowLabel(col, L["Border Style"], -42)
    local style = Dropdown(col, CONTROL_W)
    style:SetPoint("TOPLEFT", CONTROL_X, -42)
    style:SetupMenu(StyleMenu)
    win.styleDrop = style
    controls[#controls + 1] = style
    RowLabel(col, L["Border Size"], -78)
    win.borderSlider = Slider(col, -78, 0, D.BORDER_MAX, function(v)
        local ind = Selected()
        if ind then ind.borderSize = v C.Changed() end
    end)
    RowLabel(col, L["Padding"], -114)
    win.paddingSlider = Slider(col, -114, 0, D.PADDING_MAX, function(v)
        local ind = Selected()
        if ind then ind.padding = v C.Changed() end
    end)
    -- (the inner slider takes the mouse, so the tooltip goes on it)
    local padHover = win.paddingSlider.Slider or win.paddingSlider
    padHover:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(L["Padding"], 1, 0.82, 0)
        GameTooltip:AddLine(L["Moves the fill in from the edge, so a border texture's rounded corners cover it. Border textures only."], 1, 1, 1, true)
        GameTooltip:Show()
    end)
    padHover:HookScript("OnLeave", function() GameTooltip:Hide() end)
    RowLabel(col, L["Border Colour"], -150)
    win.borderColorBtn = ColorButton(col, -150, function()
        local ind = Selected()
        return ind and D.Look(ind).borderColor
    end, function(c)
        local ind = Selected()
        if ind then ind.borderColor = c C.Changed() end
    end)
    local styleHint = Text(col, "GameFontDisableSmall",
        L["Solid draws a line Border Size wide and can round its corners. A border texture (FlareUI, Blizzard) uses Border Size as its edge size. A Frame Border is drawn in its Colour: Solid at Thickness, a texture at Border Size."])
    styleHint:SetPoint("TOPLEFT", LABEL_X, -182)
    styleHint:SetWidth(COL_W - 2 * LABEL_X)
    styleHint:SetJustifyH("LEFT")

    Header(col, L["Behaviour"], -240)
    -- Layer: the selected indicator's position's, shared by every indicator there
    RowLabel(col, L["Layer"], -272)
    local layer = Dropdown(col, CONTROL_W)
    layer:SetPoint("TOPLEFT", CONTROL_X, -272)
    layer:SetupMenu(function(_, root)
        for _, value in ipairs(D.LAYERS) do
            root:CreateRadio(D.LAYER_LABELS[value], function()
                local ind = Selected()
                return ind ~= nil and D.Layer(ind.position) == value
            end, function()
                local ind = Selected()
                if ind then D.SetLayer(ind.position, value) C.Changed() end
            end)
        end
    end)
    layer:HookScript("OnEnter", function(self)
        local ind = Selected()
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(L["Layer"], 1, 0.82, 0)
        GameTooltip:AddLine((L["Where indicators at %s sit among the frame's own pieces. Under Icons keeps the raid marker, role and leader icons on top. Every indicator at that position shares it."]):format(
            ind and D.POSITION_LABELS[ind.position] or L["this position"]), 1, 1, 1, true)
        GameTooltip:Show()
    end)
    layer:HookScript("OnLeave", function() GameTooltip:Hide() end)
    win.layerDrop = layer
    controls[#controls + 1] = layer
    RowLabel(col, L["Time Left"], -308)
    win.timeDrop = Choice(col, -308, D.TIMES, D.TIME_LABELS, "time")
    win.mineCheck = Switch(col, L["Only my casts"])
    win.mineCheck:SetPoint("TOPLEFT", LABEL_X - 4, -344)
    win.mineCheck:SetScript("OnClick", function(self)
        local ind = Selected()
        if ind then ind.mine = self:GetChecked() and true or false C.Changed() end
    end)
    controls[#controls + 1] = win.mineCheck
    win.enabledCheck = Switch(col, L["Enabled"])
    win.enabledCheck:SetPoint("TOPLEFT", LABEL_X - 4, -376)
    win.enabledCheck:SetScript("OnClick", function(self)
        local ind = Selected()
        if ind then ind.enabled = self:GetChecked() and true or false C.Changed() end
    end)
    controls[#controls + 1] = win.enabledCheck
end

local function BuildPreview(box)
    Header(box, L["Preview"], -10)
    local area = CreateFrame("Frame", nil, box)
    area:SetPoint("TOPLEFT", 8, -44)
    area:SetPoint("TOPRIGHT", -8, -44)
    area:SetHeight(200)
    area:SetClipsChildren(true)
    win.previewArea = area

    Header(box, L["Layout"], -256)
    RowLabel(box, L["Spacing"], -290)
    local s = CreateFrame("Frame", nil, box, "MinimalSliderWithSteppersTemplate")
    s:SetPoint("TOPLEFT", 90, -290)
    s:SetPoint("RIGHT", -44, 0)
    local M = MinimalSliderWithSteppersMixin
    s:Init(D.Spacing(), 0, D.SPACING_MAX, D.SPACING_MAX,
        { [M.Label.Right] = CreateMinimalSliderFormatter(M.Label.Right, function(v) return tostring(math.floor(v + 0.5)) end) })
    s:RegisterCallback(M.Event.OnValueChanged, function(_, value)
        if s.fciQuiet then return end
        D.Db().spacing = math.floor(value + 0.5)
        C.Changed()
    end, s)
    function s:Show_(value)
        self.fciQuiet = true
        self:SetValue(value)
        self.fciQuiet = nil
    end
    win.spacingSlider = s
    local hint = Text(box, "GameFontDisableSmall",
        L["Spacing: the gap between indicators that share a position. Each position's Inset is set with its indicators, under Look.\n\nThe outlined indicator is the one you're editing. Indicators show only while their aura is on the unit; Test on Frames paints them on your real frames."])
    hint:SetPoint("TOPLEFT", LABEL_X, -336)
    hint:SetPoint("RIGHT", -LABEL_X, 0)
    hint:SetJustifyH("LEFT")
    hint:SetSpacing(2)
end

--------------------------------------------------
-- 7. THE WINDOW
--------------------------------------------------
local function Build()
    built = true
    win = CreateFrame("Frame", "FlareUI_CornerIndicatorsWindow", UIParent, "BackdropTemplate")
    win:SetSize(WIDTH, HEIGHT)
    win:SetPoint("CENTER")
    win:SetFrameStrata("DIALOG")
    win:SetToplevel(true)
    win:SetClampedToScreen(true)
    win:EnableMouse(true)
    win:SetMovable(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", win.StartMoving)
    win:SetScript("OnDragStop", win.StopMovingOrSizing)
    if Panel and Panel.DressWindow then
        Panel.DressWindow(win)
    else
        Box(win)
        win:SetBackdropColor(0.05, 0.04, 0.03, 0.95)
        local close = CreateFrame("Button", nil, win, "UIPanelCloseButton")
        close:SetPoint("TOPRIGHT", -4, -4)
        close:SetScript("OnClick", function() win:Hide() end)
    end
    tinsert(UISpecialFrames, "FlareUI_CornerIndicatorsWindow")

    local title = Text(win, "GameFontNormalHuge", L["Corner Indicators"])
    title:SetPoint("TOPLEFT", 24, -20)
    local sub = Text(win, "GameFontHighlight")
    sub:SetPoint("LEFT", title, "RIGHT", 14, -2)
    sub:SetTextColor(0.66, 0.61, 0.53)
    local className = UnitClass("player")
    sub:SetText((className or "") .. " " .. EN_DASH .. " " .. L["buffs and curable debuffs on your party and raid frames"])

    -- the list, left
    local listBox = CreateFrame("Frame", nil, win, "BackdropTemplate")
    listBox:SetPoint("TOPLEFT", 20, -TOP_Y)
    listBox:SetPoint("BOTTOMLEFT", 20, FOOT_H)
    listBox:SetWidth(LIST_W)
    Box(listBox)
    local scroll = CreateFrame("ScrollFrame", nil, listBox, "ScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", LIST_INSET, -LIST_INSET)
    scroll:SetPoint("BOTTOMRIGHT", -LIST_INSET - 18, LIST_INSET)
    win.listChild = CreateFrame("Frame", nil, scroll)
    win.listChild:SetSize(LIST_W - 2 * LIST_INSET - 18, 1)
    scroll:SetScrollChild(win.listChild)
    if scroll.ScrollBar and scroll.ScrollBar.SetHideIfUnscrollable then scroll.ScrollBar:SetHideIfUnscrollable(true) end
    win.empty = Text(listBox, "GameFontDisable", L["No indicators yet.\nClick New to add one."])
    win.empty:SetPoint("CENTER")

    -- the selected indicator, middle: Aura and Look | Border and Behaviour
    local editBox = CreateFrame("Frame", nil, win, "BackdropTemplate")
    editBox:SetPoint("TOPLEFT", listBox, "TOPRIGHT", 14, 0)
    editBox:SetPoint("BOTTOMLEFT", listBox, "BOTTOMRIGHT", 14, 0)
    editBox:SetWidth(EDIT_W)
    Box(editBox)
    local left, right = Column(editBox, 0), Column(editBox, COL_W)
    local divider = editBox:CreateTexture(nil, "ARTWORK")
    divider:SetPoint("TOP", editBox, "TOPLEFT", COL_W, -12)
    divider:SetPoint("BOTTOM", editBox, "BOTTOMLEFT", COL_W, 12)
    divider:SetWidth(1)
    divider:SetColorTexture(LINE[1], LINE[2], LINE[3], 0.35)
    BuildAura(left)
    BuildLook(left)
    BuildBorderAndBehaviour(right)

    -- the preview and the layout, right
    local previewBox = CreateFrame("Frame", nil, win, "BackdropTemplate")
    previewBox:SetPoint("TOPLEFT", editBox, "TOPRIGHT", 14, 0)
    previewBox:SetPoint("BOTTOMRIGHT", -20, FOOT_H)
    Box(previewBox)
    BuildPreview(previewBox)

    -- the foot: New and Delete under the list; Test on Frames and Done on the right
    local newBtn = Button(win, L["New"], 100, 28)
    newBtn:SetPoint("BOTTOMLEFT", 20, 20)
    newBtn:SetScript("OnClick", function()
        if ns and ns.ButtonSound then ns.ButtonSound() end
        local ind = D.New()
        C.selected = ind.id
        C.Changed()
        win.spellBox:SetFocus()
    end)
    local deleteBtn = Button(win, L["Delete"], 100, 28)
    deleteBtn:SetPoint("LEFT", newBtn, "RIGHT", 8, 0)
    deleteBtn:SetScript("OnClick", function()
        local ind = Selected()
        if not ind then return end
        if ns and ns.ButtonSound then ns.ButtonSound() end
        D.Remove(ind)
        local first = D.List()[1]
        C.selected = first and first.id or nil
        C.Changed()
    end)
    win.deleteBtn = deleteBtn

    local done = Button(win, L["Done"], 100, 28)
    done:SetPoint("BOTTOMRIGHT", -24, 20)
    done:SetScript("OnClick", function()
        if ns and ns.ButtonSound then ns.ButtonSound() end
        win:Hide()
    end)
    local test = Switch(win, L["Test on Frames"])
    test:SetPoint("RIGHT", done, "LEFT", -130, 0)
    test:SetScript("OnClick", function(self)
        local T = Tiles()
        if T and T.SetTest then T.SetTest(self:GetChecked() and true or false) end
    end)
    test:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(L["Test on Frames"], 1, 0.82, 0)
        GameTooltip:AddLine(L["Paints every indicator on your party and raid frames, aura or not. Out of a raid, the empty party slots fill with FlareUI's sample players, so you see all five frames. Stays on until you untick it."], 1, 1, 1, true)
        GameTooltip:Show()
    end)
    test:SetScript("OnLeave", function() GameTooltip:Hide() end)
    win.testCheck = test

    local note = Text(win, "GameFontNormalSmall", L["Changes reach your frames when combat ends."])
    note:SetPoint("LEFT", deleteBtn, "RIGHT", 16, 0)
    note:SetTextColor(1, 0.3, 0.25)
    note:Hide()
    win.combatNote = note
    local regen = CreateFrame("Frame")
    regen:RegisterEvent("PLAYER_REGEN_ENABLED")
    regen:SetScript("OnEvent", function() note:Hide() end)

    -- (hiding the window keeps Test on Frames on: only its switch turns it off)
    win:Hide()
end

function C.Open()
    if not built then Build() end
    if not Selected() then
        local first = D.List()[1]
        C.selected = first and first.id or nil
    end
    win:Show()
    C.Refresh()
end

function C.Toggle()
    if built and win:IsShown() then
        win:Hide()
    else
        C.Open()
    end
end

SLASH_FLAREUICI1 = "/fci"
SlashCmdList.FLAREUICI = function() C.Toggle() end
