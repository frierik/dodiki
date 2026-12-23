local addonName, dodiki = ...

local bankWasOpened = false
local lastBagItems = {}
local lastBankItems = {}

-- ============================================
-- Сканер тултипа для получения ПОЛНОГО имени (с суффиксом)
-- ============================================
local scanner = CreateFrame("GameTooltip", "dodikiExportScanner", nil, "GameTooltipTemplate")
scanner:SetOwner(WorldFrame, "ANCHOR_NONE")

local fullNameCache = {}

local function GetFullItemName(link, fallbackName)
    if not link then return fallbackName or "Unknown" end

    local cached = fullNameCache[link]
    if cached then return cached end

    scanner:ClearLines()
    scanner:SetHyperlink(link)

    local text = _G["dodikiExportScannerTextLeft1"]
    local fullName = text and text:GetText()

    if not fullName or fullName == "" then
        fullName = fallbackName or "Unknown"
    end

    fullNameCache[link] = fullName
    return fullName
end

-- ============================================
-- Проверка: отслеживается ли текущий персонаж
-- ============================================
local function IsCurrentTracked()
    if not dodikiDB_Settings then return true end
    local tracked = dodikiDB_Settings.trackedCharacters
    if not tracked or not next(tracked) then return false end
    return tracked[UnitName("player")] == true
end

local function InsertToChat(msg)
    local editBox = ChatEdit_GetActiveWindow()
    if not editBox then
        ChatFrame_OpenChat(msg)
    else
        editBox:Insert(msg)
    end
end

-- ============================================
-- Сканирование сумок и банка
-- ============================================
local function ScanBags()
    local bagItems = {}
    local bankItems = {}

    local bagItemCount = 0
    local bankItemCount = 0

    local freeBagSlots = 0
    local freeBankSlots = 0

    local inventoryBags = {0, 1, 2, 3, 4}
    local bankBags = {-1, -2, -4, 5, 6, 7, 8, 9, 10, 11}

    local function ScanBagList(bagList, targetTable, isBank)
        for _, bagID in ipairs(bagList) do
            local slots = GetContainerNumSlots(bagID) or 0
            for slot = 1, slots do
                local texture, count, locked, quality, readable, lootable = GetContainerItemInfo(bagID, slot)
                local link = GetContainerItemLink(bagID, slot)

                if link then
                    local id = tonumber(link:match("item:(%d+)")) or 0
                    local itemName, _, itemQuality, _, _, itemType, itemSubType = GetItemInfo(link)
                    local fullName = GetFullItemName(link, itemName)

                    table.insert(targetTable, {
                        item_id = id,
                        item_count = count or 1,
                        item_name = fullName,
                        item_link = link,
                        item_quality = itemQuality or quality or 0,
                        item_type = itemType or "Unknown",
                        item_subtype = itemSubType or "Unknown"
                    })

                    if isBank then
                        bankItemCount = bankItemCount + 1
                    else
                        bagItemCount = bagItemCount + 1
                    end
                else
                    if isBank then
                        freeBankSlots = freeBankSlots + 1
                    else
                        freeBagSlots = freeBagSlots + 1
                    end
                end
            end
        end
    end

    ScanBagList(inventoryBags, bagItems, false)
    ScanBagList(bankBags, bankItems, true)

    return bagItems, bankItems, bagItemCount, bankItemCount, freeBagSlots, freeBankSlots
end

-- ============================================
-- Консолидация по ПОЛНОЙ ссылке (сохраняет суффиксы)
-- ============================================
local function consolidate_items_by_link(items)
    local consolidated = {}

    for _, item in ipairs(items) do
        if item and item.item_link then
            local key = item.item_link

            local existing = consolidated[key]
            if existing then
                existing.item_count = existing.item_count + item.item_count
            else
                consolidated[key] = {
                    item_id = item.item_id,
                    item_count = item.item_count,
                    item_name = item.item_name,
                    item_link = item.item_link,
                    item_quality = item.item_quality,
                    item_type = item.item_type,
                    item_subtype = item.item_subtype
                }
            end
        end
    end

    local result = {}
    for _, item in pairs(consolidated) do
        table.insert(result, item)
    end
    return result
end

-- ============================================
-- Обновление экспортных данных
-- ============================================
local function UpdateExportData()
    if not IsCurrentTracked() then
        return
    end

    local name = UnitName("player")
    if not name then return end

    local bagItems, bankItems, bagItemCount, bankItemCount, freeBagSlots, freeBankSlots = ScanBags()

    if bagItemCount == 0 and bankItemCount == 0
       and not bankWasOpened
       and #lastBagItems > 0 then
        return
    end

    if not dodiki_ExportData then
        dodiki_ExportData = {}
    end

    if not dodiki_Basics then
        dodiki_Basics = {}
    end

    local previousFreeBankSlots = dodiki_ExportData.free_bank_slots

    dodiki_ExportData.character = name
    dodiki_ExportData.realm = GetRealmName()
    dodiki_ExportData.timestamp = time()
    dodiki_ExportData.location = GetRealZoneText() or "Unknown"
    dodiki_ExportData.money = GetMoney() or 0
    dodiki_ExportData.free_bag_slots = freeBagSlots
    lastBagItems = bagItems or {}

    if bankWasOpened then
        lastBankItems = bankItems or {}
        dodiki_ExportData.free_bank_slots = freeBankSlots
    else
        if #lastBankItems > 0 then
            dodiki_ExportData.free_bank_slots = previousFreeBankSlots or 0
        else
            lastBankItems = {}
            dodiki_ExportData.free_bank_slots = freeBankSlots
        end
    end

    dodiki_ExportData.bags = dodiki_ExportData.bags or {}
    dodiki_ExportData.bank = dodiki_ExportData.bank or {}

    dodiki_ExportData.bags.last_update = time()
    dodiki_ExportData.bags.items = consolidate_items_by_link(lastBagItems)

    if bankWasOpened then
        dodiki_ExportData.bank.last_update = time()
        dodiki_ExportData.bank.items = consolidate_items_by_link(lastBankItems)
    else
        if dodiki_ExportData.bank and dodiki_ExportData.bank.items and #dodiki_ExportData.bank.items > 0 then
            -- сохраняем ранее записанные данные банка
        else
            dodiki_ExportData.bank.last_update = time()
            dodiki_ExportData.bank.items = consolidate_items_by_link(lastBankItems)
        end
    end

    dodiki_ExportData.free_total_slots = (dodiki_ExportData.free_bag_slots or 0)
                                      + (dodiki_ExportData.free_bank_slots or 0)

    dodiki_Basics.character = name
    dodiki_Basics.realm = GetRealmName()
    dodiki_Basics.timestamp = time()

    if dodiki.MergeExportIntoDB then
        dodiki:MergeExportIntoDB(dodiki_ExportData)
    end
end

-- ============================================
-- Event handler
-- ============================================
local frame = CreateFrame("Frame")

frame:RegisterEvent("PLAYER_ENTERING_WORLD")
frame:RegisterEvent("BAG_UPDATE")
frame:RegisterEvent("BANKFRAME_OPENED")
frame:RegisterEvent("BANKFRAME_CLOSED")
frame:RegisterEvent("PLAYER_LOGOUT")

frame:SetScript("OnEvent", function(self, event)
    if event == "PLAYER_ENTERING_WORLD" then
        bankWasOpened = false
        if dodiki_ExportData then
            if dodiki_ExportData.bags and dodiki_ExportData.bags.items then
                lastBagItems = dodiki_ExportData.bags.items
            end
            if dodiki_ExportData.bank and dodiki_ExportData.bank.items then
                lastBankItems = dodiki_ExportData.bank.items
            end
        else
            dodiki_ExportData = {}
        end
        UpdateExportData()

    elseif event == "BAG_UPDATE" then
        UpdateExportData()

    elseif event == "BANKFRAME_OPENED" then
        bankWasOpened = true
        UpdateExportData()

    elseif event == "BANKFRAME_CLOSED" then
        bankWasOpened = false
        UpdateExportData()

    elseif event == "PLAYER_LOGOUT" then
        bankWasOpened = false
        UpdateExportData()
    end
end)

-- ============================================
-- Слэш-команды
-- ============================================
SLASH_DODEXPORT1 = "/dodexport"
SLASH_DODEXPORT2 = "/dodex"
SlashCmdList["DODEXPORT"] = function()
    fullNameCache = {}
    UpdateExportData()
    print("|cff00ff00[dodiki]|r данные экспортированы.")
end

SLASH_DODBAGFREE1 = "/dodbagfree"
SlashCmdList["DODBAGFREE"] = function()
    local _, _, _, _, bagFree, _ = ScanBags()
    InsertToChat("В сумках " .. bagFree .. " свободных мест")
end

SLASH_DODBANKFREE1 = "/dodbankfree"
SlashCmdList["DODBANKFREE"] = function()
    local _, _, _, _, _, bankFree = ScanBags()
    InsertToChat("В банке " .. bankFree .. " свободных мест")
end

SLASH_DODTOTALFREE1 = "/dodfree"
SlashCmdList["DODTOTALFREE"] = function()
    local _, _, _, _, bagFree, bankFree = ScanBags()
    InsertToChat("Свободных мест всего: " .. (bagFree + bankFree))
end