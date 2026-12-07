-- Corner Indicators: UI strings. Keys are the English text; a missing key shows the key itself.
-- A translation is a file like this one, loaded after it in the TOC, starting with
-- `if GetLocale() ~= "deDE" then return end` and setting L["English"] = "Übersetzung".
--
-- Format strings (containing %s) must keep their %s in the translation, in the same count.
-- enUS holds no entries: with the key-returns-itself metatable below it needs none.
local _, CI = ...
CI.L = setmetatable({}, { __index = function(_, key) return key end })
