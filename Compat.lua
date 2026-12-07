-- FlareUI: Corner Indicators: checks that the FlareUI functions we hook exist. Sets CI.ok and
-- CI.disabledReason; every other file returns early when CI.ok is false.
local _, CI = ...
local L = CI.L

CI.TESTED_FLAREUI = "7.2.4" -- info only: an older or newer version doesn't block loading

local REQUIRED = {
    "AuraGroups.Begin", "AuraGroups.Add", "AuraGroups.Finish", "AuraPolicy.UnitChanged",
    "SetAuraDurationText", "EditPreviewing", "ButtonSound", "PartyFrames.NewDispelHighlight",
    "PartyFrames.Refresh", "PartyFrames.DrawSampleTile", "PartyFrames.Tile.SetUnit",
    "PartyFrames.Tile.UpdateAll", "SettingsPanel", "UnitFrames.Kit",
}
local TABLES = { SettingsPanel = true, ["UnitFrames.Kit"] = true } -- must be tables; the rest functions

local function Resolve(path)
    local v = FlareUI
    for step in path:gmatch("[^.]+") do
        if type(v) ~= "table" then return nil end
        v = v[step]
    end
    return v
end

function CI.Print(msg)
    print("|cffffd200" .. L["FlareUI: Corner Indicators"] .. ":|r " .. msg)
end

local reason
if type(FlareUI) ~= "table" then
    reason = L["FlareUI is not loaded."]
else
    local missing = {}
    for _, path in ipairs(REQUIRED) do
        local want = TABLES[path] and "table" or "function"
        if type(Resolve(path)) ~= want then missing[#missing + 1] = path end
    end
    if #missing > 0 then
        local version = C_AddOns.GetAddOnMetadata("FlareUI", "Version") or "?"
        reason = L["This FlareUI version (%s) lacks: %s. Corner Indicators is off until it is updated."]:format(version, table.concat(missing, ", "))
    end
end

CI.ok = reason == nil
CI.disabledReason = reason

if not CI.ok then
    local f = CreateFrame("Frame")
    f:RegisterEvent("PLAYER_LOGIN")
    f:SetScript("OnEvent", function(self)
        self:UnregisterEvent("PLAYER_LOGIN")
        CI.Print(CI.disabledReason)
    end)
    SLASH_FLAREUICI1 = "/fci"
    SlashCmdList.FLAREUICI = function() CI.Print(CI.disabledReason) end
end
