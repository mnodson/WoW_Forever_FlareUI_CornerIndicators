-- Corner Indicators: aura containers on FlareUI's party and raid tiles, drawn by the client.
local _, CI = ...
CI.Tiles = {}
local T = CI.Tiles

if not CI.ok then return end
local ns = FlareUI
local L = CI.L

local D = CI.Data
local K = ns.UnitFrames and ns.UnitFrames.Kit
local LSM = LibStub and LibStub("LibSharedMedia-3.0", true)

local H = AnchorUtil.FlowDirection
local canaccessvalue = canaccessvalue or function() return true end
local function readable(v) if v ~= nil and canaccessvalue(v) then return v end end

local MASK_TEXTURE = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
-- FlareUI's rounded box (Settings/Panel.lua Rounded): white, 8 px corners as a nine-slice. Drawn in a
-- child frame scaled to Corner Radius / 8, so its corners read as the radius.
local ROUND_TEXTURE = "Interface\\AddOns\\FlareUI\\Media\\Panel\\RoundRect.tga"
local ROUND_CORNER = 8

-- pos -> { point, x sign, y sign, flowAnchor, growH, growV }, anchored on the tile's Health; the
-- offsets are the position's Inset times the signs (T.Anchor)
T.ANCHOR = {
    TOPLEFT     = { "TOPLEFT",      1, -1, "TOPLEFT",     H.Right, H.Down },
    TOP         = { "TOP",          0, -1, "TOPLEFT",     H.Right, H.Down },
    TOPRIGHT    = { "TOPRIGHT",    -1, -1, "TOPRIGHT",    H.Left,  H.Down },
    LEFT        = { "LEFT",         1,  0, "TOPLEFT",     H.Right, H.Down },
    RIGHT       = { "RIGHT",       -1,  0, "TOPRIGHT",    H.Left,  H.Down },
    BOTTOMLEFT  = { "BOTTOMLEFT",   1,  1, "BOTTOMLEFT",  H.Right, H.Up },
    BOTTOM      = { "BOTTOM",       0,  1, "BOTTOMLEFT",  H.Right, H.Up },
    BOTTOMRIGHT = { "BOTTOMRIGHT", -1,  1, "BOTTOMRIGHT", H.Left,  H.Up },
}

-- point, x, y, flowAnchor, growH, growV for a place, at that place's Inset
function T.Anchor(pos)
    local a = T.ANCHOR[pos]
    if not a then return nil end
    local inset = D.Inset(pos)
    return a[1], a[2] * inset, a[3] * inset, a[4], a[5], a[6]
end

T.tiles = {}   -- the tile frames we own containers on
T.pending = nil
T.testing = false

--------------------------------------------------
-- 1. BORDER STYLES: Solid, then FlareUI's, Blizzard's and other addons' border textures
--------------------------------------------------
-- { { text, value } ... } for the Border Style menu ("divider" entries split the groups)
function T.BorderStyles()
    local list = { { L["Solid"], D.SOLID } }
    if not LSM then return list end
    local flare, blizzard, others = {}, {}, {}
    for _, name in ipairs(LSM:List("border") or {}) do
        if name ~= "None" then
            if name:find("^FlareUI ") then flare[#flare + 1] = name
            elseif name:find("^Blizzard ") then blizzard[#blizzard + 1] = name
            else others[#others + 1] = name end
        end
    end
    for _, group in ipairs({ flare, blizzard, others }) do
        if #group > 0 then
            table.sort(group)
            list[#list + 1] = "divider"
            for _, name in ipairs(group) do list[#list + 1] = { name, name } end
        end
    end
    return list
end

local function BorderFile(style)
    if not style or style == D.SOLID or not LSM then return nil end
    if not LSM:IsValid("border", style) then return nil end
    return LSM:Fetch("border", style)
end

--------------------------------------------------
-- 2. THE SWATCH: one indicator's look, the same everywhere (live buttons, Test on Frames, the /fci
-- preview and list). A frame holding:
--   edge, fill    square or circle (masked): edge in the border colour, fill Border Size inside it
--   round         Corner Radius > 0 (squares, solid style): FlareUI's rounded box, scaled
--   frame         a border texture's backdrop (Border Style other than Solid), over the fill, which
--                 sits Padding px in so the texture's corners cover it
--   top           a text layer over the rest
--------------------------------------------------
local function SetMasked(region, mask, on)
    if on then
        pcall(region.AddMaskTexture, region, mask)
    else
        pcall(region.RemoveMaskTexture, region, mask)
    end
end

local function NewMask(owner, region)
    local m = owner:CreateMaskTexture()
    m:SetTexture(MASK_TEXTURE, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    m:SetAllPoints(region)
    return m
end

local function RoundTexture(t)
    t:SetTexture(ROUND_TEXTURE)
    if t.SetTextureSliceMargins then
        t:SetTextureSliceMargins(ROUND_CORNER, ROUND_CORNER, ROUND_CORNER, ROUND_CORNER)
        if Enum.UITextureSliceMode then t:SetTextureSliceMode(Enum.UITextureSliceMode.Stretched) end
    end
end

function T.NewSwatch(parent)
    local w = CreateFrame("Frame", nil, parent)
    w.edge = w:CreateTexture(nil, "BACKGROUND")
    w.edge:SetAllPoints()
    w.fill = w:CreateTexture(nil, "ARTWORK")
    w.mask = NewMask(w, w.fill)
    w.edgeMask = NewMask(w, w.edge)
    local round = CreateFrame("Frame", nil, w)
    round.edge = round:CreateTexture(nil, "BACKGROUND")
    round.edge:SetAllPoints()
    round.fill = round:CreateTexture(nil, "ARTWORK")
    RoundTexture(round.edge)
    RoundTexture(round.fill)
    w.round = round
    w.frame = CreateFrame("Frame", nil, w, "BackdropTemplate")
    w.frame:SetAllPoints()
    w.frame:SetFrameLevel(w:GetFrameLevel() + 3)
    -- (a text layer over everything: the tests' sample time)
    w.top = CreateFrame("Frame", nil, w)
    w.top:SetAllPoints()
    w.top:SetFrameLevel(w:GetFrameLevel() + 5)
    return w
end

-- Styles w (already sized: size) for ind; color: what to fill with (nil: the indicator's colour).
-- Returns the fill region (a debuff's type tint goes on it) and the Padding used, in px.
function T.StyleSwatch(w, ind, size, color)
    local look = D.Look(ind)
    local c, bc = color or look.color, look.borderColor
    local file = BorderFile(look.borderStyle)
    local half = math.floor(size / 2)
    -- a solid edge's width; a border texture draws its own edge, over the whole fill
    local b = file and 0 or math.max(0, math.min(look.borderSize, half - 1))
    -- (a fill inset under a border texture; at least a pixel of fill is left)
    local pad = file and math.max(0, math.min(look.padding, half - 1)) or 0
    local radius = (not look.circle and not file) and math.min(look.radius, half) or 0
    w.edge:Hide()
    w.fill:Hide()
    w.round:Hide()
    local fill
    if radius > 0 then
        -- the rounded box, in a frame scaled so its 8 px corner is the radius
        local k = radius / ROUND_CORNER
        local round = w.round
        round:SetScale(k)
        round:ClearAllPoints()
        round:SetPoint("CENTER", w, "CENTER", 0, 0)
        round:SetSize(size / k, size / k)
        round.edge:SetVertexColor(bc[1], bc[2], bc[3], bc[4] or 1)
        round.edge:SetShown(b > 0)
        round.fill:ClearAllPoints()
        round.fill:SetPoint("TOPLEFT", b / k, -b / k)
        round.fill:SetPoint("BOTTOMRIGHT", -b / k, b / k)
        round.fill:SetVertexColor(c[1], c[2], c[3], c[4] or 1)
        round.fill:Show()
        round:Show()
        fill = round.fill
    else
        fill = w.fill
        fill:ClearAllPoints()
        fill:SetPoint("TOPLEFT", w.edge, "TOPLEFT", b + pad, -b - pad)
        fill:SetPoint("BOTTOMRIGHT", w.edge, "BOTTOMRIGHT", -b - pad, b + pad)
        if look.texture ~= "" and K and K.GetBarTexture then
            fill:SetTexture(K.GetBarTexture(look.texture))
        else
            fill:SetColorTexture(1, 1, 1, 1)
        end
        fill:SetVertexColor(c[1], c[2], c[3], c[4] or 1)
        fill:Show()
        w.edge:SetColorTexture(bc[1], bc[2], bc[3], bc[4] or 1)
        w.edge:SetShown(b > 0)
        SetMasked(fill, w.mask, look.circle)
        SetMasked(w.edge, w.edgeMask, look.circle)
    end
    if file then
        w.frame:SetBackdrop({ edgeFile = file, edgeSize = math.max(1, look.borderSize) })
        w.frame:SetBackdropBorderColor(bc[1], bc[2], bc[3], bc[4] or 1)
        w.frame:Show()
    else
        w.frame:SetBackdrop(nil)
        w.frame:Hide()
    end
    return fill, pad
end

-- a swipe covers the swatch, less its Padding, so it stays inside a border texture as the fill does
function T.FitSwipe(cd, w, pad)
    cd:ClearAllPoints()
    cd:SetPoint("TOPLEFT", w, "TOPLEFT", pad, -pad)
    cd:SetPoint("BOTTOMRIGHT", w, "BOTTOMRIGHT", -pad, pad)
end

-- Frame Border: four strips around region, Thickness wide, inset px in from its edge
function T.NewBorderParts(frame, layer, sublevel)
    local parts = { strips = {} }
    for _, side in ipairs({ "top", "bottom", "left", "right" }) do
        parts.strips[side] = frame:CreateTexture(nil, layer or "OVERLAY", nil, sublevel or 0)
    end
    -- Border Style other than Solid: the texture as a backdrop edge around the tile
    parts.backdrop = CreateFrame("Frame", nil, frame, "BackdropTemplate")
    parts.backdrop:SetFrameLevel(frame:GetFrameLevel() + 1)
    return parts
end

-- Solid: four strips Thickness wide. A border texture: its edge at Border Size. Both inset px in from
-- region's edge, in color (nil: the indicator's colour). Returns the regions that draw it.
function T.StyleBorder(parts, region, ind, inset, color)
    inset = inset or 0
    local c = color or ind.color or { 1, 1, 1, 1 }
    local file = BorderFile(ind.borderStyle)
    local bd, strips = parts.backdrop, parts.strips
    if file then
        for _, tex in pairs(strips) do tex:Hide() end
        bd:ClearAllPoints()
        bd:SetPoint("TOPLEFT", region, "TOPLEFT", inset, -inset)
        bd:SetPoint("BOTTOMRIGHT", region, "BOTTOMRIGHT", -inset, inset)
        bd:SetBackdrop({ edgeFile = file, edgeSize = math.max(1, ind.borderSize or 8) })
        bd:SetBackdropBorderColor(c[1], c[2], c[3], c[4] or 1)
        bd:Show()
        local regions = {}
        for _, r in ipairs({ bd:GetRegions() }) do
            if r:IsObjectType("Texture") then regions[#regions + 1] = r end
        end
        return regions
    end
    bd:SetBackdrop(nil)
    bd:Hide()
    local t = ind.thickness or D.THICK_DEFAULT
    local top, bottom, left, right = strips.top, strips.bottom, strips.left, strips.right
    top:ClearAllPoints()
    top:SetPoint("TOPLEFT", region, "TOPLEFT", inset, -inset)
    top:SetPoint("TOPRIGHT", region, "TOPRIGHT", -inset, -inset)
    top:SetHeight(t)
    bottom:ClearAllPoints()
    bottom:SetPoint("BOTTOMLEFT", region, "BOTTOMLEFT", inset, inset)
    bottom:SetPoint("BOTTOMRIGHT", region, "BOTTOMRIGHT", -inset, inset)
    bottom:SetHeight(t)
    left:ClearAllPoints()
    left:SetPoint("TOPLEFT", region, "TOPLEFT", inset, -inset - t)
    left:SetPoint("BOTTOMLEFT", region, "BOTTOMLEFT", inset, inset + t)
    left:SetWidth(t)
    right:ClearAllPoints()
    right:SetPoint("TOPRIGHT", region, "TOPRIGHT", -inset, -inset - t)
    right:SetPoint("BOTTOMRIGHT", region, "BOTTOMRIGHT", -inset, inset + t)
    right:SetWidth(t)
    for _, tex in pairs(strips) do
        tex:SetColorTexture(1, 1, 1, 1)
        tex:SetVertexColor(c[1], c[2], c[3], c[4] or 1)
        tex:Show()
    end
    return { top, bottom, left, right }
end

local function HideParts(parts)
    if not parts then return end
    for _, tex in pairs(parts.strips) do tex:Hide() end
    parts.backdrop:Hide()
end

-- A curable debuff coloured by its type: the game shows and tints these regions while one is up (its
-- type can be secret). Off: plain regions in the picked colour.
local function TypeTint(button, ind, regions)
    pcall(button.ClearDispelTypeTextures, button)
    local styles = Enum.CustomAuraButtonDispelTypeTextureStyle
    if not (D.IsDebuff(ind) and ind.typeColor ~= false and styles) then return end
    for _, region in ipairs(regions) do
        region:SetVertexColor(1, 1, 1, 1)
        region:Hide()   -- until the game shows it, tinted
        pcall(button.AddDispelTypeTexture, button, region, {
            style = styles.PreserveAsset, showWhenHarmful = true, showWhenHelpful = false,
        })
    end
end

--------------------------------------------------
-- 3. BUTTONS (the pooled aura button of one indicator)
--------------------------------------------------
-- When an aura's timer runs out, the game takes a moment to remove its button. Without this, the
-- swipe stops drawing first and the full, uncovered indicator flashes up until the button goes.
-- So the indicator hides the moment its timer ends. It shows again when the button is set up or shown
-- for an aura, when its cooldown is shown again, or after EXPIRED_GRACE seconds: a button still up
-- then holds an aura that is still on (one put back as it ran out, or a timer the game cleared rather
-- than one that ran out), so it is never left hidden for longer than that.
local EXPIRED_GRACE = 1

-- Only Swipe indicators do this; the setting is kept on the button by InitButton (FCI_HideOnDone).
local function ShowIndicator(button)
    button.FCI_Expired = nil
    if button.FCI_W then pcall(button.FCI_W.SetAlpha, button.FCI_W, 1) end
end

local function OnTimerDone(cd)
    local button = cd:GetParent()
    if not (button and button.FCI_HideOnDone and button.FCI_W and button:IsShown()) then return end
    -- (a locked button can refuse this; it then stays as it was)
    if not pcall(button.FCI_W.SetAlpha, button.FCI_W, 0) then return end
    local mark = {}
    button.FCI_Expired = mark
    C_Timer.After(EXPIRED_GRACE, function()
        if button.FCI_Expired == mark then ShowIndicator(button) end
    end)
end

-- the hooks go on once per button, after it is fully built; a refused hook only loses the fix
local function HookExpiry(button, cd)
    pcall(cd.HookScript, cd, "OnCooldownDone", OnTimerDone)
    pcall(cd.HookScript, cd, "OnShow", function() ShowIndicator(button) end)
    pcall(button.HookScript, button, "OnShow", ShowIndicator)
end

local function InitButton(button, ind)
    local size = ind.size or D.SIZE_DEFAULT
    if not button.FCI_W then
        local w = T.NewSwatch(button)
        w:SetAllPoints()
        button.FCI_W = w

        local cd = CreateFrame("Cooldown", nil, button, "CooldownFrameTemplate")
        cd:SetAllPoints(w)
        cd:SetFrameLevel(w:GetFrameLevel() + 2)
        cd:SetReverse(true)
        cd:SetDrawEdge(false)
        cd:SetDrawBling(false)
        cd:SetHideCountdownNumbers(true)
        button.FCI_Cooldown = cd
        pcall(button.SetDurationCooldown, button, cd)

        local overlay = CreateFrame("Frame", nil, button)
        overlay:SetAllPoints()
        overlay:SetFrameLevel(w:GetFrameLevel() + 5)
        local text = overlay:CreateFontString(nil, "OVERLAY")
        text:SetPoint("CENTER")
        text:SetFont(STANDARD_TEXT_FONT, 8, "OUTLINE")
        button.FCI_Text = text
        ns.SetAuraDurationText(button, text, nil, "unit")

        pcall(button.SetPropagateMouseClicks, button, true)
        pcall(button.EnableMouse, button, false)
        HookExpiry(button, cd)
    end
    button.FCI_HideOnDone = ind.time == "swipe"
    ShowIndicator(button)
    button:SetSize(size, size)
    local fill, pad = T.StyleSwatch(button.FCI_W, ind, size)
    T.FitSwipe(button.FCI_Cooldown, button.FCI_W, pad)
    TypeTint(button, ind, { fill })
    button.FCI_Text:SetFont(STANDARD_TEXT_FONT, math.max(7, math.floor(size * 0.8)), "OUTLINE")
    -- Blizzard shows and fills these itself, so they are hidden by alpha
    button.FCI_Cooldown:SetAlpha(ind.time == "swipe" and 1 or 0)
    button.FCI_Text:SetAlpha(ind.time == "text" and 1 or 0)
end

-- a Frame Border indicator's button: as large as the tile (less the inset), only the outline drawn
local function InitBorderButton(button, ind, w, h)
    if not button.FCI_BorderParts then
        button.FCI_BorderParts = T.NewBorderParts(button, "ARTWORK", 0)
        pcall(button.SetPropagateMouseClicks, button, true)
        pcall(button.EnableMouse, button, false)
    end
    button:SetSize(w, h)
    TypeTint(button, ind, T.StyleBorder(button.FCI_BorderParts, button, ind, 0))
end

local function Join(...)
    local out = {}
    for i = 1, select("#", ...) do
        local v = select(i, ...)
        if type(v) == "table" then
            for _, x in ipairs(v) do out[#out + 1] = tostring(x) end
        else
            out[#out + 1] = tostring(v)
        end
    end
    return table.concat(out, "|")
end

-- everything that shapes a button's look: a change restyles the pooled buttons (ns.AuraGroups.Add)
local function LookSig(ind)
    local l = D.Look(ind)
    return Join(ind.shape or "square", l.size, ind.time or "none", l.color, l.texture, l.borderSize, l.borderColor,
        l.borderStyle, l.radius, l.padding, ind.kind or "buff", ind.typeColor ~= false)
end

local function BorderSig(ind, w, h)
    return Join("border", ind.thickness or D.THICK_DEFAULT, ind.color or {}, w, h, ind.kind or "buff", ind.typeColor ~= false,
        ind.borderStyle or D.SOLID, ind.borderSize or 1)
end

--------------------------------------------------
-- 4. CONTAINERS ON A TILE
--------------------------------------------------
local function EachShown(f, fn)
    if not f.FCI then return end
    for _, c in pairs(f.FCI.containers) do
        if c:IsShown() then fn(c) end
    end
    for _, slot in ipairs(f.FCI.borders or {}) do
        if slot.container:IsShown() then fn(slot.container) end
    end
end

function T.Configure(f)
    if not f.FCI then return end
    if InCombatLockdown() then T.pending = true return end
    local list = D.List()
    local spacing = D.Spacing()
    for _, pos in ipairs(D.POSITIONS) do
        local c, store = f.FCI.containers[pos], f.FCI.stores[pos]
        if c then
            ns.AuraGroups.Begin(store)
            local n = 0
            for _, ind in ipairs(list) do
                local filter, candidates
                if ind.enabled and ind.position == pos then filter, candidates = D.Query(ind) end
                if filter then
                    n = n + 1
                    local size = ind.size or D.SIZE_DEFAULT
                    local key, err = ns.AuraGroups.Add(c, store, "fci" .. ind.id, LookSig(ind), filter, {
                        maxFrameCount = 1,
                        candidateFilters = candidates,
                        initializeFrame = function(button) InitButton(button, ind) end,
                        layout = { elementWidth = size, elementHeight = size, elementSpacing = spacing,
                                   lineSpacing = spacing, groupSpacing = spacing, groupLineSpacing = spacing,
                                   layoutIndex = n, forceNewLine = false },
                    })
                    if not key then geterrorhandler()(err) end
                end
            end
            ns.AuraGroups.Finish(c, store)
            if n > 0 then
                local point, x, y, flowAnchor, growH, growV = T.Anchor(pos)
                c:ClearAllPoints()
                c:SetPoint(point, f.Health, point, x, y)
                pcall(c.SetFlowLayoutAxis, c, AnchorUtil.FlowLayoutAxis.Horizontal)
                pcall(c.SetFlowLayoutAnchorPoint, c, flowAnchor)
                pcall(c.SetFlowLayoutGrowthDirection, c, growH, growV)
                pcall(c.SetFlowLayoutMaximumLineSize, c, 200)
                pcall(c.SetFlowLayoutPadding, c, 0, 0, 0, 0)
                c:SetFrameLevel(f:GetFrameLevel() + D.LAYER_LEVEL[D.Layer(pos)])
                pcall(c.SetEnabled, c, true)
                pcall(c.SetUnit, c, f.fuiUnit or "none")
                c:Show()
                pcall(c.UpdateAllAuras, c)
            else
                c:Hide()
            end
        end
    end
    T.ConfigureBorders(f, list)
end

-- Frame Border indicators, one per slot in list order: the first on top
function T.ConfigureBorders(f, list)
    local slots = f.FCI.borders
    if not slots then return end
    local wanted = {}
    for _, ind in ipairs(list) do
        if ind.enabled and ind.position == D.BORDER then
            local filter, candidates = D.Query(ind)
            if filter then wanted[#wanted + 1] = { ind = ind, filter = filter, candidates = candidates } end
        end
    end
    local inset = D.Inset(D.BORDER)
    local w = (readable(f:GetWidth()) or 0) - 2 * inset
    local h = (readable(f:GetHeight()) or 0) - 2 * inset
    for i, slot in ipairs(slots) do
        local c, store, want = slot.container, slot.store, wanted[i]
        local fits = want and w > 2 and h > 2
        ns.AuraGroups.Begin(store)
        if fits then
            local ind = want.ind
            local key, err = ns.AuraGroups.Add(c, store, "fci" .. ind.id, BorderSig(ind, w, h), want.filter, {
                maxFrameCount = 1,
                candidateFilters = want.candidates,
                initializeFrame = function(button) InitBorderButton(button, ind, w, h) end,
                layout = { elementWidth = w, elementHeight = h, elementSpacing = 0, lineSpacing = 0,
                           groupSpacing = 0, groupLineSpacing = 0, layoutIndex = 1, forceNewLine = false },
            })
            if not key then geterrorhandler()(err) end
        end
        ns.AuraGroups.Finish(c, store)
        if fits then
            c:ClearAllPoints()
            c:SetPoint("TOPLEFT", f, "TOPLEFT", inset, -inset)
            pcall(c.SetFlowLayoutAxis, c, AnchorUtil.FlowLayoutAxis.Horizontal)
            pcall(c.SetFlowLayoutAnchorPoint, c, "TOPLEFT")
            pcall(c.SetFlowLayoutGrowthDirection, c, H.Right, H.Down)
            pcall(c.SetFlowLayoutMaximumLineSize, c, w + 1)
            pcall(c.SetFlowLayoutPadding, c, 0, 0, 0, 0)
            -- at the Layer's level, the first slot highest: over the icons from +8 up (under the corner
            -- indicators), else from the layer's level down
            local layer = D.Layer(D.BORDER)
            local level = layer == "overIcons" and (8 + #slots - i) or (D.LAYER_LEVEL[layer] - (i - 1))
            c:SetFrameLevel(f:GetFrameLevel() + level)
            pcall(c.SetEnabled, c, true)
            pcall(c.SetUnit, c, f.fuiUnit or "none")
            c:Show()
            pcall(c.UpdateAllAuras, c)
        else
            c:Hide()
        end
    end
end

-- a tile laid out at a new size: the Frame Border indicators take it (out of combat, once per frame)
local function OnTileSized(f)
    if f.FCI.sizeQueued then return end
    f.FCI.sizeQueued = true
    C_Timer.After(0, function()
        f.FCI.sizeQueued = nil
        if InCombatLockdown() then T.pending = true return end
        T.ConfigureBorders(f, D.List())
        if T.testing then T.PaintTile(f) end
    end)
end

local function NewContainer(f)
    local ok, c = pcall(CreateFrame, "AuraContainer", nil, f, "CustomAuraContainerTemplate")
    if not (ok and type(c) == "table" and c.AddAuraGroup) then return nil end
    pcall(c.SetEditModePreviewEnabled, c, false)
    pcall(c.SetUnit, c, f.fuiUnit or "none")
    c:SetSize(1, 1)
    c:Hide()
    return c
end

function T.Attach(f)
    if C_AddOns.DoesAddOnExist("Blizzard_AuraContainer") and not C_AddOns.IsAddOnLoaded("Blizzard_AuraContainer") then
        pcall(C_AddOns.LoadAddOn, "Blizzard_AuraContainer")
    end
    f.FCI = { containers = {}, stores = {}, borders = {} }
    for _, pos in ipairs(D.POSITIONS) do
        local c = NewContainer(f)
        if c then
            f.FCI.containers[pos] = c
            f.FCI.stores[pos] = {}
        end
    end
    for _ = 1, D.BORDER_SLOTS do
        local c = NewContainer(f)
        if c then f.FCI.borders[#f.FCI.borders + 1] = { container = c, store = {} } end
    end
    f:HookScript("OnSizeChanged", OnTileSized)
    T.tiles[f] = true
    T.Configure(f)
    if T.testing then T.PaintTile(f) end
end

function T.RebuildAll()
    for f in pairs(T.tiles) do T.Configure(f) end
    if T.testing then T.SetTest(true) end
end

--------------------------------------------------
-- 5. STATIC SWATCHES (Test on Frames, and the /fci preview)
--------------------------------------------------
-- A sample timer for the tests and the preview: DEMO_SECONDS, run again and again from one shared start,
-- so every Seconds Left indicator counts down and every Swipe drains together, as one buff would
local DEMO_SECONDS = 15
local demoStart = GetTime()
local demoEntries = setmetatable({}, { __mode = "k" })   -- entry -> true while it shows a timer
local demoTicker

local function DemoCycle()
    local now = GetTime()
    local cycle = demoStart + math.floor((now - demoStart) / DEMO_SECONDS) * DEMO_SECONDS
    return cycle, DEMO_SECONDS - (now - cycle)
end

local function DemoTick()
    local cycle, left = DemoCycle()
    local any = false
    for e in pairs(demoEntries) do
        if e.sw:IsVisible() then
            any = true
            if e.timer == "text" then
                e.label:SetText(tostring(math.ceil(left)))
            elseif e.timer == "swipe" and e.cdCycle ~= cycle then
                e.cdCycle = cycle
                e.cd:SetCooldown(cycle, DEMO_SECONDS)
            end
        end
    end
    -- (nothing on screen shows a timer: the ticker stops until one is painted again)
    if not any and demoTicker then
        demoTicker:Cancel()
        demoTicker = nil
    end
end

local function DemoStart(e, timer)
    e.timer = timer
    e.cdCycle = nil
    demoEntries[e] = true
    if not demoTicker then demoTicker = C_Timer.NewTicker(0.2, DemoTick) end
    DemoTick()
end

local function NewEntry(frame)
    local e = {}
    e.sw = T.NewSwatch(frame)
    e.sel = frame:CreateTexture(nil, "BACKGROUND", nil, -1)
    e.sel:SetColorTexture(1, 1, 1, 1)
    e.selMask = NewMask(frame, e.sel)
    -- the sample swipe, as the live buttons' (InitButton)
    e.cd = CreateFrame("Cooldown", nil, e.sw, "CooldownFrameTemplate")
    e.cd:SetAllPoints(e.sw)
    e.cd:SetFrameLevel(e.sw:GetFrameLevel() + 2)
    e.cd:SetReverse(true)
    e.cd:SetDrawEdge(false)
    e.cd:SetDrawBling(false)
    e.cd:SetHideCountdownNumbers(true)
    e.cd:Hide()
    e.label = e.sw.top:CreateFontString(nil, "OVERLAY")
    e.label:SetPoint("CENTER", e.sw, "CENTER")
    return e
end

-- Draws every enabled indicator inside anchorRegion, lined up as the containers do. frame: where the
-- swatches are made. pool: a table kept between calls. selectedId: gets a white outline. tileRegion:
-- the whole tile, for a Frame Border indicator (the one being edited, else the first: it is on top).
-- layer: only the positions at that Layer (nil: all)
function T.PaintSwatches(frame, anchorRegion, pool, selectedId, tileRegion, layer)
    for _, e in ipairs(pool) do
        e.sw:Hide(); e.sel:Hide(); e.label:Hide(); e.cd:Hide()
        demoEntries[e] = nil
    end
    HideParts(pool.border)
    local border
    for _, ind in ipairs(D.List()) do
        if ind.enabled and ind.position == D.BORDER then
            if ind.id == selectedId then border = ind break end
            border = border or ind
        end
    end
    if border and (not layer or D.Layer(D.BORDER) == layer) then
        pool.border = pool.border or T.NewBorderParts(frame, "OVERLAY", 2)
        T.StyleBorder(pool.border, tileRegion or anchorRegion:GetParent(), border, D.Inset(D.BORDER), D.ShownColor(border))
    end
    local spacing = D.Spacing()
    -- per position: the indicators in order, and the row's size
    local rows = {}
    for _, ind in ipairs(D.List()) do
        if ind.enabled and T.ANCHOR[ind.position] and (not layer or D.Layer(ind.position) == layer) then
            local row = rows[ind.position]
            if not row then
                row = { w = 0, h = 0 }
                rows[ind.position] = row
            end
            local size = ind.size or D.SIZE_DEFAULT
            if #row > 0 then row.w = row.w + spacing end
            row.w = row.w + size
            row.h = math.max(row.h, size)
            row[#row + 1] = ind
        end
    end
    local used = 0
    for pos, row in pairs(rows) do
        local point, ax, ay, _, growH, growV = T.Anchor(pos)
        local left, top
        if point:find("LEFT") then left = ax
        elseif point:find("RIGHT") then left = ax - row.w
        else left = ax - row.w / 2 end
        if point:find("TOP") then top = ay
        elseif point:find("BOTTOM") then top = ay + row.h
        else top = ay + row.h / 2 end
        local growLeft, growUp = growH == H.Left, growV == H.Up
        local cum = 0
        for _, ind in ipairs(row) do
            used = used + 1
            local e = pool[used]
            if not e then
                e = NewEntry(frame)
                pool[used] = e
            end
            local size = ind.size or D.SIZE_DEFAULT
            local x = growLeft and (left + row.w - cum - size) or (left + cum)
            local y = growUp and (top - (row.h - size)) or top
            e.sw:ClearAllPoints()
            e.sw:SetPoint("TOPLEFT", anchorRegion, point, x, y)
            e.sw:SetSize(size, size)
            local _, pad = T.StyleSwatch(e.sw, ind, size, D.ShownColor(ind))
            T.FitSwipe(e.cd, e.sw, pad)
            e.sw:Show()
            e.sel:ClearAllPoints()
            e.sel:SetPoint("TOPLEFT", e.sw, "TOPLEFT", -2, 2)
            e.sel:SetPoint("BOTTOMRIGHT", e.sw, "BOTTOMRIGHT", 2, -2)
            SetMasked(e.sel, e.selMask, ind.shape == "circle")
            e.sel:SetShown(selectedId ~= nil and ind.id == selectedId)
            -- Time Left: a live sample countdown or swipe
            if ind.time == "text" then
                e.label:SetFont(STANDARD_TEXT_FONT, math.max(7, math.floor(size * 0.8)), "OUTLINE")
                e.label:Show()
                DemoStart(e, "text")
            elseif ind.time == "swipe" then
                e.cd:Show()
                DemoStart(e, "swipe")
            end
            cum = cum + size + spacing
        end
    end
end

-- Paints on owner a frame per Layer, each at the layer's level over owner (as the live containers), so
-- the tests and the preview stack with the tile's icons as play does. store: a table kept per owner.
function T.PaintLayered(owner, anchorRegion, store, selectedId, tileRegion)
    for _, layer in ipairs(D.LAYERS) do
        local entry = store[layer]
        if not entry then
            entry = { frame = CreateFrame("Frame", nil, owner), pool = {} }
            entry.frame:SetAllPoints(owner)
            store[layer] = entry
        end
        entry.frame:SetFrameLevel(owner:GetFrameLevel() + D.LAYER_LEVEL[layer])
        entry.frame:Show()
        T.PaintSwatches(entry.frame, anchorRegion, entry.pool, selectedId, tileRegion, layer)
    end
end

function T.PaintTile(f)
    local fci = f.FCI
    if not fci then return end
    fci.test = fci.test or {}
    T.PaintLayered(f, f.Health, fci.test, nil, f)
end

local function HideTest(f)
    for _, entry in pairs(f.FCI.test or {}) do entry.frame:Hide() end
end

-- Test on Frames fills the party: FlareUI's party frames show its Edit Mode sample players in the empty
-- slots (FlareUI's own preview, borrowed for one Refresh: ns.EditPreviewing answers true just then), so
-- every indicator can be seen on five tiles without a group. You and real members are drawn again as
-- themselves. Secure frames change only out of combat: a change asked in a fight waits for its end.
local LEM = LibStub and LibStub("FlareEditMode", true)
local partyFilled
T.fillWanted = nil

local function PartyMembers()
    local list = {}
    for i = 0, 4 do
        local f = _G["FlareUI_Party" .. i]
        if f then list[#list + 1] = f end
    end
    return list
end

-- range fading would dim a sample (its slot has no unit): a filled slot stays in full
local function KeepFull(f)
    if f.FCI_AlphaHooked then return end
    f.FCI_AlphaHooked = true
    hooksecurefunc(f, "SetAlpha", function(self, alpha)
        if partyFilled and not self.FCI_Setting and alpha < 1 and not UnitExists(self.fuiUnit or "none") then
            self.FCI_Setting = true
            self:SetAlpha(1)
            self.FCI_Setting = nil
        end
    end)
end

function T.FillParty(on)
    local PF = ns.PartyFrames
    if not (PF and PF.Refresh) then return end
    if InCombatLockdown() then T.fillWanted = on and true or false return end
    T.fillWanted = nil
    if on then
        -- (a raid has its own frames; in Edit Mode FlareUI already shows the samples)
        if IsInRaid() or (LEM and LEM.IsInEditMode and LEM:IsInEditMode()) then return end
        partyFilled = true
        local preview = ns.EditPreviewing
        -- (swapped for the one call, so FlareUI draws its sample tiles; put back at once)
        ns.EditPreviewing = function() return true end -- luacheck: ignore 122
        local ok, err = pcall(PF.Refresh, PF)
        ns.EditPreviewing = preview -- luacheck: ignore 122
        if not ok then geterrorhandler()(err) end
        for _, f in ipairs(PartyMembers()) do
            KeepFull(f)
            if UnitExists(f.fuiUnit or "none") then
                if PF.Tile and PF.Tile.UpdateAll then pcall(PF.Tile.UpdateAll, f) end
            else
                f:SetAlpha(1)
            end
        end
    elseif partyFilled then
        partyFilled = nil
        local ok, err = pcall(PF.Refresh, PF)
        if not ok then geterrorhandler()(err) end
    end
end

function T.SetTest(on)
    local was = T.testing
    T.testing = on and true or false
    if T.testing ~= was then T.FillParty(T.testing) end
    for f in pairs(T.tiles) do
        if T.testing then
            T.PaintTile(f)
        else
            HideTest(f)
        end
    end
end

--------------------------------------------------
-- 6. HOOKS AND EVENTS
--------------------------------------------------
if C_AddOns.DoesAddOnExist("Blizzard_AuraContainer") and not C_AddOns.IsAddOnLoaded("Blizzard_AuraContainer") then
    pcall(C_AddOns.LoadAddOn, "Blizzard_AuraContainer")
end

-- every party and raid tile, as FlareUI makes its own containers (PartyFrames.lua PrecreateAuraContainers)
hooksecurefunc(ns.PartyFrames, "NewDispelHighlight", function(f)
    if not f.AuraPos or f.FCI or f.fuiSample or (f.ctx and f.ctx.hostile) then return end
    T.Attach(f)
end)

-- a raid header hands a tile a new unit (also in combat: SetUnit and UpdateAllAuras are not protected)
hooksecurefunc(ns.PartyFrames.Tile, "SetUnit", function(f, unit)
    EachShown(f, function(c)
        pcall(c.SetUnit, c, unit or "none")
        pcall(c.UpdateAllAuras, c)
    end)
end)

hooksecurefunc(ns.AuraPolicy, "UnitChanged", function(f)
    EachShown(f, function(c) pcall(c.UpdateAllAuras, c) end)
end)

local regen = CreateFrame("Frame")
regen:RegisterEvent("PLAYER_REGEN_ENABLED")
regen:RegisterEvent("GROUP_ROSTER_UPDATE")
regen:SetScript("OnEvent", function(_, event)
    if event == "GROUP_ROSTER_UPDATE" then
        -- FlareUI hides the empty slots again as the group changes: filled again after it
        if T.testing then
            C_Timer.After(0.5, function() if T.testing then T.FillParty(true) end end)
        end
        return
    end
    if T.fillWanted ~= nil then T.FillParty(T.fillWanted) end
    if T.pending then
        T.pending = nil
        T.RebuildAll()
    end
end)
