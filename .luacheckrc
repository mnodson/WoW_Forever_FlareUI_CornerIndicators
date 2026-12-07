std = "lua51"
max_line_length = false
codes = true
exclude_files = { ".release/", "dist/" }
-- unused _-prefixed locals, unused arguments (WoW callback signatures)
ignore = { "211/_.*", "212" }
globals = { "FlareUI_CornerIndicatorsDB", "SLASH_FLAREUICI1", "SlashCmdList", "UISpecialFrames" }
read_globals = {
    "FlareUI", "LibStub", "CreateFrame", "UIParent", "GameTooltip", "C_AddOns", "C_Timer", "C_Spell",
    "C_UnitAuras", "C_Secrets", "Enum", "AnchorUtil", "UnitClass", "UnitExists", "IsInRaid",
    "InCombatLockdown", "GetLocale", "GetTime", "hooksecurefunc", "geterrorhandler", "canaccessvalue",
    "strtrim", "tinsert", "print", "DebuffTypeColor", "MenuUtil", "ColorPickerFrame",
    "BackdropTemplateMixin", "CreateMinimalSliderFormatter", "MinimalSliderWithSteppersMixin",
    "STANDARD_TEXT_FONT", "_G",
}
