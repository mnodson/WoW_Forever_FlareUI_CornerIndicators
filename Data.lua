-- FlareUI: Corner Indicators: saved data, per-class list, spell ID sets and rank learning.
local _, CI = ...
if not CI.ok then return end
local L = CI.L
CI.Data = {}
local D = CI.Data

local canaccessvalue = canaccessvalue or function() return true end

D.POSITIONS = { "TOPLEFT", "TOP", "TOPRIGHT", "LEFT", "RIGHT", "BOTTOMLEFT", "BOTTOM", "BOTTOMRIGHT" }
D.POSITION_LABELS = {
    TOPLEFT = L["Top Left"], TOP = L["Top"], TOPRIGHT = L["Top Right"], LEFT = L["Left"], RIGHT = L["Right"],
    BOTTOMLEFT = L["Bottom Left"], BOTTOM = L["Bottom"], BOTTOMRIGHT = L["Bottom Right"],
    BORDER = L["Frame Border"],
}
-- Frame Border: the whole tile's outline in the indicator's colour (Tiles.lua: its own containers,
-- BORDER_SLOTS of them; the first border indicator in the list is drawn on top)
D.BORDER = "BORDER"
D.BORDER_SLOTS = 3
D.POSITION_CHOICES = { "TOPLEFT", "TOP", "TOPRIGHT", "LEFT", "RIGHT", "BOTTOMLEFT", "BOTTOM", "BOTTOMRIGHT", "BORDER" }
D.THICK_MIN, D.THICK_MAX, D.THICK_DEFAULT = 1, 8, 2
D.SHAPES = { "square", "circle" }
D.SHAPE_LABELS = { square = L["Square"], circle = L["Circle"] }
D.TIMES = { "none", "swipe", "text" }
D.TIME_LABELS = { none = L["None"], swipe = L["Swipe"], text = L["Seconds Left"] }
D.SIZE_MIN, D.SIZE_MAX, D.SIZE_DEFAULT = 4, 24, 8
D.BORDER_MAX = 16      -- Border Size: a solid edge's width, or a border texture's edge size
D.RADIUS_MAX = 12      -- Corner Radius (squares, solid border style)
D.PADDING_MAX = 8      -- Padding: the fill inset under a border texture, so its corners cover it
-- Border Style: "solid" (drawn, rounds with Corner Radius), or a border texture's LibSharedMedia name
D.SOLID = "solid"

-- KINDS: a buff by spell, or the debuffs you can cure by type (the client filters them, also in a fight:
-- HARMFUL|RAID_PLAYER_DISPELLABLE, as FlareUI's own Dispel Highlight)
D.KINDS = { "buff", "debuff" }
D.KIND_LABELS = { buff = L["Buff (by spell)"], debuff = L["Curable Debuff"] }
D.DISPEL_TYPES = { "Magic", "Curse", "Poison", "Disease" }
-- what each class can cure (FlareUI/Modules/PartyFrames.lua DISPEL_SLOT_TYPES)
D.CURES = {
    PRIEST = { Magic = true, Disease = true }, PALADIN = { Magic = true, Disease = true, Poison = true },
    SHAMAN = { Disease = true, Poison = true }, DRUID = { Curse = true, Poison = true },
    MAGE = { Curse = true }, WARLOCK = { Magic = true },
}
-- Blizzard's debuff type colours (DebuffTypeColor), for the preview and the tests: in play the game
-- tints the indicator itself
local TYPE_COLORS = {
    Magic = { 0.20, 0.60, 1.00 }, Curse = { 0.60, 0.00, 1.00 }, Poison = { 0.00, 0.60, 0.00 }, Disease = { 0.60, 0.40, 0.00 },
}
function D.TypeColor(dtype)
    local c = _G.DebuffTypeColor and _G.DebuffTypeColor[dtype]
    if c and c.r then return { c.r, c.g, c.b, 1 } end
    local t = TYPE_COLORS[dtype] or { 1, 1, 1 }
    return { t[1], t[2], t[3], 1 }
end
function D.Cures()
    return D.CURES[select(2, UnitClass("player")) or ""] or {}
end
-- the types an indicator looks for: its picks the class can cure (none picked: all of them)
function D.Types(ind)
    local cures, picked, any = D.Cures(), {}, false
    for _, t in ipairs(D.DISPEL_TYPES) do
        if cures[t] and (not ind.dispelTypes or ind.dispelTypes[t]) then picked[t] = true any = true end
    end
    return any and picked or nil
end
function D.IsDebuff(ind) return ind.kind == "debuff" end
-- the colour drawn in the preview and the tests: a debuff by type shows its first type's
function D.ShownColor(ind)
    if D.IsDebuff(ind) and ind.typeColor ~= false then
        local types = D.Types(ind)
        for _, t in ipairs(D.DISPEL_TYPES) do
            if types and types[t] then return D.TypeColor(t) end
        end
    end
    return ind.color or { 1, 1, 1, 1 }
end
-- Inset (from the tile's edge): per position. Spacing (between indicators sharing a place): for all
D.INSET_MAX, D.INSET_DEFAULT = 12, 1
D.SPACING_MAX, D.SPACING_DEFAULT = 8, 1
-- Layer: per position, where its indicators sit among the tile's own layers (FlareUI's tiles: bars +1,
-- border +4, icons and text +5): frame levels over the tile's
D.LAYERS = { "underBorder", "underIcons", "overIcons" }
D.LAYER_LABELS = { underBorder = L["Under Frame Border"], underIcons = L["Under Icons"], overIcons = L["Over Icons"] }
D.LAYER_LEVEL = { underBorder = 3, underIcons = 4, overIcons = 11 }

-- FAMILIES: a single-target buff and its group-wide version, by a rank 1 spell ID each (the names come
-- from the client, so they're in its language). An indicator for either name matches both, unless its
-- "Also match" switch is off (ind.family == false).
D.FAMILIES = {
    { 1126, 21849 },   -- Mark of the Wild, Gift of the Wild
    { 1459, 23028 },   -- Arcane Intellect, Arcane Brilliance
    { 1243, 21562 },   -- Power Word: Fortitude, Prayer of Fortitude
    { 14752, 27681 },  -- Divine Spirit, Prayer of Spirit
    { 976, 27683 },    -- Shadow Protection, Prayer of Shadow Protection
    { 19740, 25782 },  -- Blessing of Might, Greater Blessing of Might
    { 19742, 25894 },  -- Blessing of Wisdom, Greater Blessing of Wisdom
    { 20217, 25898 },  -- Blessing of Kings, Greater Blessing of Kings
    { 1038, 25895 },   -- Blessing of Salvation, Greater Blessing of Salvation
    { 19977, 25890 },  -- Blessing of Light, Greater Blessing of Light
    { 20911, 25899 },  -- Blessing of Sanctuary, Greater Blessing of Sanctuary
}

function D.Db()
    FlareUI_CornerIndicatorsDB = FlareUI_CornerIndicatorsDB or {}
    local db = FlareUI_CornerIndicatorsDB
    db.indicators = db.indicators or {}
    db.spellIDs = db.spellIDs or {}
    db.nextId = db.nextId or 1
    db.inset = db.inset or D.INSET_DEFAULT     -- (the inset of a position not set on its own)
    db.insets = db.insets or {}                -- position -> its own inset
    db.layers = db.layers or {}                -- position -> its own layer
    db.spacing = db.spacing or D.SPACING_DEFAULT
    return db
end

-- Inset: per position, shared by every indicator there (Frame Border: on the tile's edge until set)
function D.Inset(pos)
    local db = D.Db()
    local own = pos and db.insets[pos]
    if own then return own end
    if pos == D.BORDER then return 0 end
    return db.inset
end
function D.SetInset(pos, value)
    if pos then D.Db().insets[pos] = value end
end
function D.Spacing() return D.Db().spacing end

-- Layer: per position, shared by every indicator there (Frame Border: under the icons until set, so
-- the raid marker, role and leader icons stay readable)
function D.Layer(pos)
    local own = pos and D.Db().layers[pos]
    if own and D.LAYER_LEVEL[own] then return own end
    return pos == D.BORDER and "underIcons" or "overIcons"
end
function D.SetLayer(pos, value)
    if pos then D.Db().layers[pos] = value end
end

-- an indicator's look, with the defaults for fields saved before they existed
function D.Look(ind)
    return {
        size = ind.size or D.SIZE_DEFAULT,
        color = ind.color or { 1, 1, 1, 1 },
        texture = ind.texture or "",                       -- "" = a solid colour, else a bar texture's name
        borderSize = ind.borderSize or 1,
        borderColor = ind.borderColor or { 0, 0, 0, 1 },
        borderStyle = ind.borderStyle or D.SOLID,
        radius = ind.radius or 0,
        padding = ind.padding or 0,
        circle = ind.shape == "circle",
    }
end

-- the filter and candidate filters an indicator's aura group gets; nil while it has nothing to look for
function D.Query(ind)
    if D.IsDebuff(ind) then
        local types = D.Types(ind)
        if not types then return nil end
        -- every type the class cures: the filter alone, as FlareUI's Dispel Highlight; fewer: by type
        local all = true
        for t in pairs(D.Cures()) do if not types[t] then all = false end end
        return "HARMFUL|RAID_PLAYER_DISPELLABLE", (not all) and { includeDispelTypes = types } or nil
    end
    local ids = D.IDs(ind)
    if not next(ids) then return nil end
    return ind.mine and "HELPFUL|PLAYER" or "HELPFUL", { includeSpellIDs = ids }
end

-- the name in the list
function D.Name(ind)
    if D.IsDebuff(ind) then
        local names = {}
        local types = D.Types(ind)
        for _, t in ipairs(D.DISPEL_TYPES) do if types and types[t] then names[#names + 1] = t end end
        return #names > 0 and table.concat(names, ", ") or L["Curable Debuff"]
    end
    return ind.spell ~= "" and ind.spell or nil
end

function D.List()
    local db = D.Db()
    local class = select(2, UnitClass("player")) or "UNKNOWN"
    db.indicators[class] = db.indicators[class] or {}
    return db.indicators[class]
end

function D.New()
    local db = D.Db()
    local ind = {
        id = db.nextId, spell = "", ids = {}, position = "TOPLEFT", shape = "square",
        color = { 0.2, 1, 0.2, 1 }, size = D.SIZE_DEFAULT, mine = true, time = "none", enabled = true,
        texture = "", borderSize = 1, borderColor = { 0, 0, 0, 1 }, thickness = D.THICK_DEFAULT,
        borderStyle = D.SOLID, radius = 0, kind = "buff", typeColor = true, family = true,
    }
    db.nextId = db.nextId + 1
    local list = D.List()
    list[#list + 1] = ind
    return ind
end

function D.Remove(ind)
    local list = D.List()
    for i, v in ipairs(list) do
        if v == ind then table.remove(list, i) return end
    end
end

function D.Find(id)
    for _, ind in ipairs(D.List()) do
        if ind.id == id then return ind end
    end
end

-- name -> { names = { ... }, ids = { ... } }, built on first use; rebuilt while a name didn't resolve
local familyOf, familyComplete
local function FamilyMap()
    if familyOf and familyComplete then return familyOf end
    familyOf, familyComplete = {}, true
    for _, fam in ipairs(D.FAMILIES) do
        local entry = { names = {}, ids = fam }
        for _, id in ipairs(fam) do
            local name = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id)
            if name and canaccessvalue(name) then
                entry.names[#entry.names + 1] = name
            else
                familyComplete = false
            end
        end
        if #entry.names > 1 then
            for _, name in ipairs(entry.names) do familyOf[name] = entry end
        end
    end
    return familyOf
end

-- the family of a buff indicator's spell, or nil
function D.Family(ind)
    if D.IsDebuff(ind) or (ind.spell or "") == "" then return nil end
    return FamilyMap()[ind.spell]
end

-- the family's other names (for the switch's label), or nil
function D.Others(ind)
    local fam = D.Family(ind)
    if not fam then return nil end
    local others = {}
    for _, name in ipairs(fam.names) do
        if name ~= ind.spell then others[#others + 1] = name end
    end
    return others
end

-- the spell names an indicator matches: its own, plus its family's while the switch is on
function D.MatchNames(ind)
    local fam = ind.family ~= false and D.Family(ind)
    if fam then return fam.names end
    return { ind.spell }
end

-- text: a spell name or a spell ID
function D.SetSpell(ind, text)
    text = strtrim(text or "")
    local n = tonumber(text)
    if n then
        ind.ids = { [n] = true }
        local name = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(n)
        if not (name and canaccessvalue(name)) then name = nil end
        ind.spell = name or tostring(n)
    else
        ind.spell = text
        ind.ids = {}
        local info = text ~= "" and C_Spell and C_Spell.GetSpellInfo and C_Spell.GetSpellInfo(text)
        if info and canaccessvalue(info.spellID) and info.spellID then
            ind.ids[info.spellID] = true
        end
    end
end

-- A new set: the indicator's own IDs, the ones learned for each name it matches, and (family on) the
-- family's listed IDs plus the highest rank you know of each
function D.IDs(ind)
    local set = {}
    for id in pairs(ind.ids or {}) do set[id] = true end
    local learnedAll = D.Db().spellIDs
    for _, name in ipairs(D.MatchNames(ind)) do
        local learned = learnedAll[name]
        if learned then
            for id in pairs(learned) do set[id] = true end
        end
    end
    local fam = ind.family ~= false and D.Family(ind)
    if fam then
        for _, id in ipairs(fam.ids) do set[id] = true end
        for _, name in ipairs(fam.names) do
            local info = C_Spell and C_Spell.GetSpellInfo and C_Spell.GetSpellInfo(name)
            if info and canaccessvalue(info.spellID) and info.spellID then set[info.spellID] = true end
        end
    end
    return set
end

local function readable(value)
    if value ~= nil and canaccessvalue(value) then return value end
end

-- Out of a fight: a buff with a spell ID not listed yet, by its spell name
function D.Learn(unit)
    if InCombatLockdown() then return end
    if C_Secrets and C_Secrets.ShouldAurasBeSecret then
        local ok, secret = pcall(C_Secrets.ShouldAurasBeSecret)
        if not ok or not canaccessvalue(secret) or secret then return end
    end
    local db = D.Db()
    local byName = {}
    for _, ind in ipairs(D.List()) do
        if ind.enabled and ind.spell ~= "" then
            for _, name in ipairs(D.MatchNames(ind)) do byName[name] = true end
        end
    end
    if not next(byName) then return end
    local learned = false
    for i = 1, 40 do
        local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, unit, i, "HELPFUL")
        if not ok or not aura then break end
        local name, id = readable(aura.name), readable(aura.spellId)
        if name and id and byName[name] then
            local set = db.spellIDs[name]
            if not set then
                set = {}
                db.spellIDs[name] = set
            end
            if not set[id] then
                set[id] = true
                learned = true
            end
        end
    end
    return learned
end

-- units: a set of tokens to scan, or nil for the whole group
function D.LearnGroup(units)
    local learned = false
    if units then
        for unit in pairs(units) do
            if UnitExists(unit) and D.Learn(unit) then learned = true end
        end
    else
        learned = D.Learn("player") or false
        local prefix, count = "party", 4
        if IsInRaid() then prefix, count = "raid", 40 end
        for i = 1, count do
            local unit = prefix .. i
            if UnitExists(unit) and D.Learn(unit) then learned = true end
        end
    end
    if learned and CI.Tiles and CI.Tiles.RebuildAll then CI.Tiles.RebuildAll() end
end

-- UNIT_AURA comes for every unit (nameplates too): only the group's own tokens are kept, and only the
-- units that changed are scanned, once a second at most (walking every aura makes garbage)
local function GroupToken(unit)
    if unit == "player" then return true end
    return type(unit) == "string" and (unit:find("^party%d") or unit:find("^raid%d")) and true or false
end

local learnPending, dirty, dirtyAll = nil, {}, false
local function Queue(unit)
    if unit then dirty[unit] = true else dirtyAll = true end
    if learnPending then return end
    learnPending = true
    C_Timer.After(1, function()
        learnPending = nil
        local units, all = dirty, dirtyAll
        dirty, dirtyAll = {}, false
        D.LearnGroup(not all and units or nil)
    end)
end

local events = CreateFrame("Frame")
events:RegisterEvent("UNIT_AURA")
events:RegisterEvent("GROUP_ROSTER_UPDATE")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:SetScript("OnEvent", function(_, event, unit)
    if event == "UNIT_AURA" then
        -- (nothing is learned in a fight: skip the queue there)
        if InCombatLockdown() or not GroupToken(unit) then return end
        Queue(unit)
    else
        Queue(nil)
    end
end)
