local addonName, dodiki = ...

local dodikiInfo = CreateFrame("Frame")

local EXCLUDED_ITEM_TYPES = {
    ["Bags"] = true,
}

local nameScanner = CreateFrame("GameTooltip", "dodikiNameScanner", nil, "GameTooltipTemplate")
nameScanner:SetOwner(WorldFrame, "ANCHOR_NONE")

local function GetItemIDFromLink(link)
    if not link then return nil end
    local id = link:match("item:(%d+)")
    return id and tonumber(id) or nil
end

local fullNameByLink = {}

local function GetFullNameFromLink(link)
    if not link then return nil end
    local cached = fullNameByLink[link]
    if cached then return cached end

    local name = select(1, GetItemInfo(link))

    if not name or name == "" then
        nameScanner:ClearLines()
        nameScanner:SetHyperlink(link)
        local text = _G["dodikiNameScannerTextLeft1"]
        name = text and text:GetText()
    end

    if not name or name == "" then
        name = link:match("%[(.-)%]")
    end

    fullNameByLink[link] = name
    return name
end

local function SortByCharacter(a, b)
    return a.character < b.character
end

local PREFIX = "Склад: "

local infoCache = {}
local infoCacheSize = 0
local INFO_CACHE_MAX = 200

local function ClearInfoCache()
    infoCache = {}
    infoCacheSize = 0
    fullNameByLink = {}
end

-- Источник чтения для тултипов: только рабочая dodikiDB_Saved,
-- которая загружена из dodikiDB.lua в папке аддона.
-- WTF (dodikiDB) игнорируется — это контейнер для записи,
-- а не источник чтения.
local function GetSourceDB()
    if dodiki.GetSourceDB then
        return dodiki.GetSourceDB()
    end
    if dodikiDB_Saved and #dodikiDB_Saved > 0 then
        return dodikiDB_Saved
    end
    return nil
end

local function GetItemStorageInfo(itemLink)
    if not itemLink then return nil end

    local itemID = GetItemIDFromLink(itemLink)
    if not itemID then return nil end

    if dodiki.IsItemBlocked and dodiki.IsItemBlocked(itemID) then
        return nil
    end

    local _, _, _, _, _, itemType = GetItemInfo(itemLink)
    if itemType and EXCLUDED_ITEM_TYPES[itemType] then
        return nil
    end

    local cached = infoCache[itemLink]
    if cached then return cached end

    local source = GetSourceDB()
    if not source or #source == 0 then return nil end

    local fullName = GetFullNameFromLink(itemLink)

    -- ШАГ 1: точное совпадение по полной ссылке
    local byCharExact = {}
    for _, ch in ipairs(source) do
        for _, it in ipairs(ch.items or {}) do
            if it.link == itemLink then
                byCharExact[ch.name] = (byCharExact[ch.name] or 0) + (it.count or 0)
            end
        end
    end

    if next(byCharExact) then
        local result = {}
        for char, count in pairs(byCharExact) do
            result[#result + 1] = { character = char, count = count }
        end
        table.sort(result, SortByCharacter)
        if infoCacheSize >= INFO_CACHE_MAX then ClearInfoCache() end
        infoCache[itemLink] = result
        infoCacheSize = infoCacheSize + 1
        return result
    end

    -- ШАГ 2: по itemID + полному имени (с суффиксом)
    if fullName and fullName ~= "" then
        local byChar = {}
        for _, ch in ipairs(source) do
            for _, it in ipairs(ch.items or {}) do
                local itID = it.id
                if not itID and it.link then
                    itID = GetItemIDFromLink(it.link)
                end
                if itID and itID == itemID and it.name == fullName then
                    byChar[ch.name] = (byChar[ch.name] or 0) + (it.count or 0)
                end
            end
        end

        if next(byChar) then
            local result = {}
            for char, count in pairs(byChar) do
                result[#result + 1] = { character = char, count = count }
            end
            table.sort(result, SortByCharacter)
            if infoCacheSize >= INFO_CACHE_MAX then ClearInfoCache() end
            infoCache[itemLink] = result
            infoCacheSize = infoCacheSize + 1
            return result
        end
    end

    return nil
end

local function AddStorageInfoToTooltip(tooltip, itemLink)
    local storageInfo = GetItemStorageInfo(itemLink)
    if not storageInfo or #storageInfo == 0 then return end

    tooltip:AddLine(" ")
    for _, info in ipairs(storageInfo) do
        tooltip:AddDoubleLine(PREFIX .. info.character, info.count,
            1, 1, 1, 1, 0.5, 0)
    end
    tooltip:AddLine(" ")
end

local function ModifyItemTooltip(tooltip)
    local itemLink = select(2, tooltip:GetItem())
    if not itemLink then return end
    AddStorageInfoToTooltip(tooltip, itemLink)
end

dodikiInfo:SetScript("OnEvent", function(self, event)
    if event == "PLAYER_ENTERING_WORLD" then
        ClearInfoCache()

    elseif event == "BANKFRAME_CLOSED" then
        ClearInfoCache()
        collectgarbage("collect")

    elseif event == "BANKFRAME_OPENED" then

    elseif event == "BAG_UPDATE" then
        ClearInfoCache()
    end
end)

dodikiInfo:RegisterEvent("PLAYER_ENTERING_WORLD")
dodikiInfo:RegisterEvent("BANKFRAME_OPENED")
dodikiInfo:RegisterEvent("BANKFRAME_CLOSED")
dodikiInfo:RegisterEvent("BAG_UPDATE")

GameTooltip:HookScript("OnTooltipSetItem", ModifyItemTooltip)
ItemRefTooltip:HookScript("OnTooltipSetItem", ModifyItemTooltip)

for i = 1, 5 do
    local f = _G["ContainerFrame" .. i]
    if f then
        f:HookScript("OnHide", function()
            ClearInfoCache()
            collectgarbage("collect")
        end)
    end
end

function dodiki:ClearInfoCache()
    ClearInfoCache()
end

dodiki.__getInfoCacheSize = function() return infoCacheSize end