local addonName, dodiki = ...

-- ============================================================
-- Регистронезависимый поиск для WoW 3.3.5a (UTF-8)
--
-- string.lower в Lua 5.1 не понимает UTF-8/кириллицу,
-- поэтому понижаем регистр вручную:
--   * ASCII A-Z  -> a-z
--   * Кириллица А-Я, Ё, Ѐ -> а-я, ё, ѐ (двухбайтовые UTF-8 пары)
-- ============================================================

-- Таблица соответствия "заглавная UTF-8 пара" -> "строчная UTF-8 пара"
local CYR_MAP = {}

do
    -- А(0xD0 0x90) .. П(0xD0 0x9F) -> а(0xD0 0xB0) .. п(0xD0 0xBF)
    for i = 0x90, 0x9F do
        CYR_MAP[string.char(0xD0, i)] = string.char(0xD0, i + 0x20)
    end
    -- Р(0xD0 0xA0) .. Я(0xD0 0xAF) -> р(0xD1 0x80) .. я(0xD1 0x8F)
    for i = 0xA0, 0xAF do
        CYR_MAP[string.char(0xD0, i)] = string.char(0xD1, i - 0x20)
    end
    -- Ё (0xD0 0x81) -> ё (0xD1 0x91)
    CYR_MAP[string.char(0xD0, 0x81)] = string.char(0xD1, 0x91)
    -- Ѐ (0xD0 0x80) -> ѐ (0xD1 0x90)
    CYR_MAP[string.char(0xD0, 0x80)] = string.char(0xD1, 0x90)
end

-- Понижение регистра: ASCII + кириллица.
-- Кириллица обрабатывается шаблоном "(\208[\128-\175])" — это ровно
-- двухбайтовые UTF-8 последовательности 0xD0 0x80..0xAF, поэтому
-- ASCII-символы не затрагиваются.
local function SafeLower(str)
    if not str then return "" end

    -- ASCII A-Z -> a-z
    local s = str:gsub("%u", function(c)
        local b = string.byte(c)
        if b and b >= 65 and b <= 90 then
            return string.char(b + 32)
        end
        return c
    end)

    -- Кириллица (заглавные)
    s = s:gsub("(\208[\128-\175])", function(pair)
        local lower = CYR_MAP[pair]
        if lower then return lower end
        return pair
    end)

    return s
end

-- Проверка: содержит ли haystack подстроку needle (в нижнем регистре).
-- Сравниваем и оригинал (на случай если needle уже в нижнем, а haystack
-- содержит заглавные латинские/кириллические), и SafeLower(haystack).
local function NameMatches(haystack, needleLower)
    if not haystack or haystack == "" then return false end
    if not needleLower or needleLower == "" then return false end

    -- Прямое совпадение (на случай если needle уже в нижнем)
    if string.find(haystack, needleLower, 1, true) then
        return true
    end

    -- Совпадение после понижения регистра haystack
    local hayLower = SafeLower(haystack)
    if string.find(hayLower, needleLower, 1, true) then
        return true
    end

    return false
end

local function RegisterSearchTab()
    dodiki:RegisterTab({
        name = "Поиск по названию",
        icon = "Interface\\Icons\\INV_Misc_Spyglass_03",

        OnActivate = function(tab, container)
            if not tab.initialized then
                tab.searchBox = CreateFrame("EditBox", nil, container, "InputBoxTemplate")
                tab.searchBox:SetSize(420, 20)
                tab.searchBox:SetPoint("TOPLEFT", container, "TOPLEFT", 10, -10)
                tab.searchBox:SetAutoFocus(false)
                tab.searchBox:SetScript("OnEnterPressed", function()
                    tab:SearchItems(tab.searchBox:GetText())
                end)

                tab.searchButton = CreateFrame("Button", nil, container, "UIPanelButtonTemplate")
                tab.searchButton:SetSize(80, 22)
                tab.searchButton:SetPoint("LEFT", tab.searchBox, "RIGHT", 10, -1)
                tab.searchButton:SetText("Найти")
                tab.searchButton:SetScript("OnClick", function()
                    tab:SearchItems(tab.searchBox:GetText())
                end)

                tab.itemList = CreateFrame("ScrollFrame", nil, container, "UIPanelScrollFrameTemplate")
                tab.itemList:SetSize(500, 300)
                tab.itemList:SetPoint("TOPLEFT", container, "TOPLEFT", 10, -40)
                tab.itemList:SetPoint("BOTTOMRIGHT", container, "BOTTOMRIGHT", -30, 10)

                tab.itemListContent = CreateFrame("Frame", nil, tab.itemList)
                tab.itemListContent:SetSize(500, 1)
                tab.itemList:SetScrollChild(tab.itemListContent)

                tab.initialText = tab.itemListContent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
                tab.initialText:SetWidth(480)
                tab.initialText:SetSpacing(4)
                tab.initialText:SetPoint("TOP", tab.itemListContent, "TOP", 0, -10)
                tab.initialText:SetPoint("LEFT", tab.itemListContent, "LEFT", 10, 0)
                tab.initialText:SetPoint("RIGHT", tab.itemListContent, "RIGHT", -10, 0)
                tab.initialText:SetText(
                    "Введите часть названия предмета (например: Клык Сколла) или его ID (например: 49227).\n\n" ..
                    "Поиск не зависит от регистра букв (заглавные/строчные) и различает предметы с суффиксами.")
                tab.initialText:SetJustifyH("CENTER")
                tab.initialText:SetJustifyV("CENTER")
                tab.initialText:SetWordWrap(true)
                tab.initialText:SetNonSpaceWrap(true)

                tab.initialized = true
            end

            tab.UpdateScrollBar = function()
                local contentHeight = tab.itemListContent:GetHeight()
                local visibleHeight = tab.itemList:GetHeight()
                if contentHeight > visibleHeight then
                    tab.itemList.ScrollBar:Show()
                else
                    tab.itemList.ScrollBar:Hide()
                end
            end

            if tab.UpdateScrollBar then
                tab.UpdateScrollBar()
            end

            if tab.initialText then
                tab.initialText:Show()
            end
        end,

        SearchItems = function(tab, query)
            if not dodiki.database then return end
            if not query or query == "" then return end
            if not tab.itemListContent then return end

            if tab.initialText then tab.initialText:Hide() end

            tab.itemListContent:Hide()
            tab.itemListContent:SetParent(nil)
            tab.itemListContent = CreateFrame("Frame", nil, tab.itemList)
            tab.itemListContent:SetSize(500, 1)
            tab.itemList:SetScrollChild(tab.itemListContent)

            local yOffset = 0
            local hasResults = false
            local queryID = tonumber(query)
            local queryLower = SafeLower(query)

            local groupedResults = {}
            for _, character in ipairs(dodiki.database) do
                local characterItems = {}
                for _, item in ipairs(character.items) do
                    local matches = false
                    local itemID = item.id or (item.link and tonumber(item.link:match("item:(%d+)")))

                    if queryID then
                        -- Поиск по ID: находим все метки этого предмета.
                        matches = (itemID == queryID)
                    else
                        -- Поиск по имени: проверяем все известные варианты имени —
                        -- из базы, из GetItemInfo, а также полное имя из ссылки.
                        local baseName = item.name
                        local infoName = select(1, GetItemInfo(item.link))
                        local linkName
                        if item.link then
                            linkName = item.link:match("%[(.-)%]")
                        end

                        if NameMatches(baseName, queryLower)
                            or NameMatches(infoName, queryLower)
                            or NameMatches(linkName, queryLower) then
                            matches = true
                        end
                    end

                    if matches then
                        local _, _, _, itemLevel = GetItemInfo(item.link)
                        -- Для отображения используем наиболее полное доступное имя.
                        local displayName =
                            select(1, GetItemInfo(item.link))
                            or (item.link and item.link:match("%[(.-)%]"))
                            or item.name

                        table.insert(characterItems, {
                            id = item.id or itemID,
                            link = item.link,
                            name = displayName,
                            count = item.count,
                            itemLevel = itemLevel or 0,
                            _itemID = itemID,
                        })
                    end
                end

                if #characterItems > 0 then
                    table.sort(characterItems, function(a, b)
                        if a.name ~= b.name then return a.name < b.name end
                        return (a.link or "") < (b.link or "")
                    end)
                    groupedResults[character.name] = characterItems
                    hasResults = true
                end
            end

            if not hasResults then
                local noResultsText = tab.itemListContent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
                noResultsText:SetPoint("CENTER", tab.itemListContent, "CENTER", 0, 0)
                noResultsText:SetText("Поиск: \"" .. query .. "\" не дал результатов")
                noResultsText:SetJustifyH("CENTER")
                noResultsText:SetJustifyV("CENTER")
                yOffset = yOffset - 30
            else
                for characterName, items in pairs(groupedResults) do
                    local characterHeader = tab.itemListContent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
                    characterHeader:SetPoint("TOPLEFT", 0, yOffset)
                    characterHeader:SetText("Персонаж: " .. characterName)
                    yOffset = yOffset - 20

                    for _, item in ipairs(items) do
                        local itemFrame = CreateFrame("Frame", nil, tab.itemListContent)
                        itemFrame:SetSize(500, 30)
                        itemFrame:SetPoint("TOPLEFT", 0, yOffset)

                        local itemIcon = CreateFrame("Button", nil, itemFrame)
                        itemIcon:SetSize(24, 24)
                        itemIcon:SetPoint("LEFT", itemFrame, "LEFT", 5, 0)
                        itemIcon:SetNormalTexture(GetItemIcon(item.link))
                        itemIcon:SetScript("OnEnter", function()
                            GameTooltip:SetOwner(itemIcon, "ANCHOR_RIGHT")
                            GameTooltip:SetHyperlink(item.link)
                            if IsShiftKeyDown() then
                                GameTooltip_ShowCompareItem(GameTooltip)
                            end
                            GameTooltip:Show()
                        end)
                        itemIcon:SetScript("OnLeave", function()
                            GameTooltip:Hide()
                            dodiki.HideShoppingTooltips()
                        end)

                        local quality = select(3, GetItemInfo(item.link)) or 1
                        local itemColor = ITEM_QUALITY_COLORS[quality] and ITEM_QUALITY_COLORS[quality].hex or "|cffffffff"

                        local itemButton = CreateFrame("Button", nil, itemFrame)
                        itemButton:SetPoint("LEFT", itemIcon, "RIGHT", 10, 0)
                        itemButton:SetPoint("RIGHT", itemFrame, "RIGHT", -55, 0)
                        itemButton:SetHeight(24)

                        local displayName = item.name or ""

                        itemButton.text = itemButton:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
                        itemButton.text:SetPoint("LEFT", itemButton, "LEFT", 0, 0)
                        itemButton.text:SetPoint("RIGHT", itemButton, "RIGHT", 0, 0)
                        itemButton.text:SetJustifyH("LEFT")
                        itemButton.text:SetWordWrap(false)
                        itemButton.text:SetNonSpaceWrap(false)

                        local idText = item._itemID and (" |cff808080(" .. item._itemID .. ")|r") or ""
                        itemButton.text:SetText(itemColor .. displayName .. "|r" .. idText)

                        itemButton:SetScript("OnEnter", function()
                            GameTooltip:SetOwner(itemButton, "ANCHOR_RIGHT")
                            GameTooltip:SetHyperlink(item.link)
                            if IsShiftKeyDown() then
                                GameTooltip_ShowCompareItem(GameTooltip)
                            end
                            GameTooltip:Show()
                        end)
                        itemButton:SetScript("OnLeave", function()
                            GameTooltip:Hide()
                            dodiki.HideShoppingTooltips()
                        end)

                        itemIcon:SetScript("OnClick", function(self, button)
                            if IsShiftKeyDown() then
                                ChatEdit_InsertLink(item.link)
                            end
                        end)
                        itemButton:SetScript("OnClick", function(self, button)
                            if IsShiftKeyDown() then
                                ChatEdit_InsertLink(item.link)
                            end
                        end)

                        local itemCountText = itemFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
                        itemCountText:SetPoint("RIGHT", itemFrame, "RIGHT", -5, 0)
                        itemCountText:SetWidth(50)
                        itemCountText:SetJustifyH("RIGHT")
                        itemCountText:SetText("x" .. (item.count or 1))

                        yOffset = yOffset - 30
                    end
                end
            end

            tab.itemListContent:SetSize(500, math.abs(yOffset))
            if tab.UpdateScrollBar then
                tab.UpdateScrollBar()
            end
        end,

        OnDeactivate = function(tab, container)
            if tab.searchBox then tab.searchBox:Hide() end
            if tab.searchButton then tab.searchButton:Hide() end
            if tab.itemList then tab.itemList:Hide() end
            if tab.initialText then tab.initialText:Hide() end
            if tab.itemListContent then tab.itemListContent:Hide() end
        end
    })
end

local initFrame = CreateFrame("Frame")
initFrame:RegisterEvent("PLAYER_LOGIN")
initFrame:SetScript("OnEvent", function(self, event)
    RegisterSearchTab()
    self:UnregisterEvent(event)
end)