local addonName, dodiki = ...

-- ============================================
-- Настройки
-- ============================================
dodikiDB_Settings = dodikiDB_Settings or {
    minimapAngle = 148.2497927517446,
    transparency = 1,
    trackedCharacters = {},
    trackLocked = true,
}

if dodikiDB_Settings.trackLocked == nil then
    dodikiDB_Settings.trackLocked = true
end

-- ============================================
-- Список отслеживаемых персонажей хранится в отдельном
-- файле dodikiTracked.lua в папке аддона (не в WTF).
-- Если файла нет — используется список из dodikiDB.lua/WTF.
-- ============================================
if type(dodikiTrackedCharacters) == "table" then
    local trackedFromFile = {}
    for name, enabled in pairs(dodikiTrackedCharacters) do
        if enabled and type(name) == "string" and name ~= "" then
            trackedFromFile[name] = true
        end
    end
    dodikiDB_Settings.trackedCharacters = trackedFromFile
end

-- ============================================
-- Источник базы: файл dodikiDB.lua из папки аддона
--
-- Поддерживаются два формата файла:
--   1) dodikiDB = { ... }          — новый формат
--   2) dodikiDB_Export = { ... }   — текущий формат
--      (фиксируется в dodikiDB_Source в конце dodikiDB.lua,
--       потому что Blizzard перезаписывает dodikiDB_Export
--       значением из WTF при загрузке SavedVariables).
--
-- WTF (dodikiDB_Export) — только контейнер для записи,
-- его читает внешний скрипт dodiki_sync.py.
-- ============================================
local function GetSourceDB()
    -- 1) Текущий формат: файл аддона с dodikiDB_Export,
    --    зафиксированный в dodikiDB_Source в конце dodikiDB.lua
    --    (см. комментарий в dodikiDB.lua).
    --    ВАЖНО: это НЕ WTF-копия dodikiDB_Export — это именно
    --    содержимое файла аддона.
    --    Проверяется первым, потому что после LoadDatabase
    --    переменная dodikiDB уже содержит рабочую базу.
    if dodikiDB_Source and type(dodikiDB_Source) == "table" and #dodikiDB_Source > 0 then
        return dodikiDB_Source
    end
    -- 2) Новый формат: файл аддона с переменной dodikiDB
    if dodikiDB and type(dodikiDB) == "table" and #dodikiDB > 0 then
        return dodikiDB
    end
    return nil
end

dodiki.GetSourceDB = GetSourceDB

-- ============================================
-- Копирование и объединение списков персонажей
--
-- Рабочая база (dodikiDB) должна содержать ВСЕХ персонажей:
-- и из файла аддона, и из WTF. Иначе выход складского
-- персонажа затирал dodikiDB_Export до одного персонажа.
-- ============================================
local function CopyCharacterItems(character)
    local items = {}
    for _, item in ipairs(character.items or {}) do
        items[#items + 1] = {
            id = item.id,
            link = item.link,
            name = item.name,
            count = item.count,
        }
    end
    return items
end

local function CopyCharacter(character)
    return {
        name = character.name,
        realm = character.realm,
        timestamp = character.timestamp,
        location = character.location,
        money = character.money,
        free_bag_slots = character.free_bag_slots,
        free_bank_slots = character.free_bank_slots,
        items = CopyCharacterItems(character),
    }
end

function dodiki:MergeCharacterLists(target, addition)
    if type(target) ~= "table" or type(addition) ~= "table" then
        return target
    end

    local byName = {}
    for _, character in ipairs(target) do
        if character and character.name then
            byName[character.name] = character
        end
    end

    for _, character in ipairs(addition) do
        if character and character.name then
            local existing = byName[character.name]
            if not existing then
                local copy = CopyCharacter(character)
                target[#target + 1] = copy
                byName[copy.name] = copy
            elseif (character.timestamp or 0) > (existing.timestamp or 0)
                and character.items and #character.items > 0 then
                -- Более свежая запись заменяет старую
                existing.items = CopyCharacterItems(character)
                existing.realm = character.realm or existing.realm
                existing.timestamp = character.timestamp
                existing.location = character.location or existing.location
                existing.money = character.money or existing.money
                existing.free_bag_slots = character.free_bag_slots or existing.free_bag_slots
                existing.free_bank_slots = character.free_bank_slots or existing.free_bank_slots
            end
        end
    end

    return target
end

-- ============================================
-- Глобальный чёрный список itemID
-- ============================================
local BLOCKED_ITEM_IDS = {
    [4] = true,
    [16] = true,
}

-- ============================================
-- Основной фрейм
-- ============================================
local frame = CreateFrame("Frame", "dodikiFrame", UIParent)
frame:SetSize(600, 400)
frame:SetPoint("CENTER")
frame:SetMovable(true)
frame:EnableMouse(true)
frame:RegisterForDrag("LeftButton")
frame:SetScript("OnDragStart", frame.StartMoving)
frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
frame:Hide()

frame:SetBackdrop({
    bgFile = "Interface/DialogFrame/UI-DialogBox-Background",
    edgeFile = "Interface/DialogFrame/UI-DialogBox-Border",
    tile = true, tileSize = 32,
    edgeSize = 32,
    insets = { left = 8, right = 8, top = 8, bottom = 8 },
})

frame.hasFocus = false

frame.title = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
frame.title:SetPoint("TOP", frame, "TOP", 0, -10)
frame.title:SetText("Личный склад")
frame.title:SetTextColor(1, 1, 1, 1)

local closeButton = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
closeButton:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -2, -2)
closeButton:SetScript("OnClick", function() frame:Hide() end)

frame:SetAlpha(dodikiDB_Settings.transparency or 1)

-- ============================================
-- Фокус
-- ============================================
function frame:SetFocus(hasFocus)
    self.hasFocus = hasFocus
    if self:IsShown() then
        self:EnableKeyboard(hasFocus)
    end
end

frame:SetScript("OnMouseDown", function(self) self:SetFocus(true) end)

frame:SetScript("OnHide", function(self)
    self:SetFocus(false)
    if dodiki.ClearInfoCache then
        dodiki:ClearInfoCache()
    end
    if dodiki.InvalidateNormalizedCache then
        dodiki:InvalidateNormalizedCache()
    end
    collectgarbage("collect")
    collectgarbage("collect")
end)

-- ============================================
-- Клик вне окна — снятие фокуса
-- ============================================
local function OnGlobalMouseUp(button)
    if frame:IsShown() and frame.hasFocus then
        local mouseFocus = GetMouseFocus()
        local isChild = false
        if mouseFocus then
            local parent = mouseFocus:GetParent()
            while parent do
                if parent == frame then
                    isChild = true
                    break
                end
                parent = parent:GetParent()
            end
        end
        if not isChild and mouseFocus ~= frame then
            frame:SetFocus(false)
        end
    end
end

frame:RegisterEvent("GLOBAL_MOUSE_UP")
frame:SetScript("OnEvent", function(self, event, arg1)
    if event == "GLOBAL_MOUSE_UP" then
        OnGlobalMouseUp(arg1)
    end
end)

-- ============================================
-- Утилиты
-- ============================================
local function IsItemBlocked(itemID)
    return itemID and BLOCKED_ITEM_IDS[itemID] == true
end

dodiki.IsItemBlocked = IsItemBlocked
dodiki.BLOCKED_ITEM_IDS = BLOCKED_ITEM_IDS

local function ExtractItemID(link)
    if type(link) ~= "string" then return nil end
    local id = link:match("item:(%d+)")
    return id and tonumber(id) or nil
end

dodiki.ExtractItemID = ExtractItemID

local function IsTrackedCharacter(name)
    if not name then return false end
    local tracked = dodikiDB_Settings.trackedCharacters
    if not tracked then return false end
    return tracked[name] == true
end

dodiki.IsTrackedCharacter = IsTrackedCharacter

local function IsTrackLocked()
    return dodikiDB_Settings.trackLocked == true
end

dodiki.IsTrackLocked = IsTrackLocked

local function PrintLockedWarning()
    print("|cffff0000[dodiki]|r Список заморожен. Разблокируйте: /dodiki track unlock")
end

-- ============================================
-- Нормализация ссылки
-- ============================================
local function NormalizeLink(link)
    if type(link) ~= "string" then return link end

    link = (link:gsub("|c%x%x%x%x%x%x%x%x", ""))
    link = (link:gsub("|H", ""))
    link = (link:gsub("|h%[.-%]|h", ""))
    link = (link:gsub("|h", ""))
    link = (link:gsub("|r", ""))

    local startPos = link:find("item:")
    if startPos then
        link = link:sub(startPos)
    else
        local numPos = link:find("%d")
        if numPos then
            link = "item:" .. link:sub(numPos)
        end
    end

    local parts = {}
    for part in link:gmatch("([^:]+)") do
        parts[#parts + 1] = part
        if #parts == 8 then break end
    end

    while #parts < 8 do
        parts[#parts + 1] = "0"
    end

    return table.concat(parts, ":")
end

dodiki.NormalizeLink = NormalizeLink

-- ============================================
-- Кэш нормализованных ссылок
-- ============================================
local normalizedCache = {}
local normalizedCacheSize = 0
local NORMALIZED_CACHE_MAX = 300

function dodiki:GetNormalizedLink(link)
    if not link then return nil end
    local cached = normalizedCache[link]
    if cached then return cached end

    if normalizedCacheSize >= NORMALIZED_CACHE_MAX then
        normalizedCache = {}
        normalizedCacheSize = 0
    end

    local result = NormalizeLink(link)
    normalizedCache[link] = result
    normalizedCacheSize = normalizedCacheSize + 1
    return result
end

function dodiki:InvalidateNormalizedCache()
    normalizedCache = {}
    normalizedCacheSize = 0
end

dodiki.__getNormalizedCacheSize = function()
    return normalizedCacheSize
end

-- ============================================
-- Объединение ExportData в dodikiDB
-- (рабочая база; запись только для складских персонажей)
-- ============================================
function dodiki:MergeExportIntoDB(exportData)
    if not exportData then return end

    local name = exportData.character
    if not name then return end

    if not IsTrackedCharacter(name) then return end

    if type(dodikiDB) ~= "table" then dodikiDB = {} end

    local entry = nil
    for _, ch in ipairs(dodikiDB) do
        if ch.name == name then
            entry = ch
            break
        end
    end
    if not entry then
        entry = { name = name }
        table.insert(dodikiDB, entry)
    end

    local items_by_link = {}

    local function add(list)
        if not list then return end
        for _, it in ipairs(list) do
            if it and it.item_link then
                local id = it.item_id
                if not IsItemBlocked(id) then
                    local key = it.item_link
                    local e = items_by_link[key]
                    if e then
                        e.count = e.count + (it.item_count or 1)
                    else
                        items_by_link[key] = {
                            id = id,
                            link = it.item_link,
                            name = it.item_name or "",
                            count = it.item_count or 1,
                        }
                    end
                end
            end
        end
    end
    add(exportData.bags and exportData.bags.items)
    add(exportData.bank and exportData.bank.items)

    local list = {}
    for _, it in pairs(items_by_link) do list[#list + 1] = it end
    table.sort(list, function(a, b)
        if a.name ~= b.name then return a.name < b.name end
        return (a.link or "") < (b.link or "")
    end)

    entry.items = list
    entry.realm = exportData.realm or GetRealmName()
    entry.timestamp = exportData.timestamp or time()
    entry.free_bag_slots = exportData.free_bag_slots
    entry.free_bank_slots = exportData.free_bank_slots
    entry.money = exportData.money
    entry.location = exportData.location
end

-- ============================================
-- Загрузка базы для вкладок
-- ============================================
local LAST_LOAD_TIME = 0
local LOAD_COOLDOWN = 5

function dodiki:LoadDatabase(force)
    _G.dbg_loadCount = (_G.dbg_loadCount or 0) + 1

    local now = GetTime()
    -- Кулдаун защищает только от повторных вызовов: первая загрузка
    -- выполняется всегда, иначе при быстром входе dodiki.database
    -- оставалась nil и вкладки были пустыми до /reload.
    if not force and self.database and now - LAST_LOAD_TIME < LOAD_COOLDOWN then
        return
    end
    LAST_LOAD_TIME = now

    -- Рабочая база: файл аддона + данные, уже лежащие в WTF.
    if type(dodikiDB) ~= "table" then
        dodikiDB = {}
    end

    local source = GetSourceDB()
    if source then
        self:MergeCharacterLists(dodikiDB, source)
    end
    if type(dodikiDB_Export) == "table" and dodikiDB_Export ~= dodikiDB then
        self:MergeCharacterLists(dodikiDB, dodikiDB_Export)
    end

    -- Вкладки читают dodiki.database — это та же рабочая база,
    -- поэтому свежие данные текущего персонажа (и новые персонажи,
    -- добавленные MergeExportIntoDB) видны без перезагрузки.
    self.database = dodikiDB
end

-- ============================================
-- Построение items персонажа (по полной ссылке)
-- ============================================
function dodiki:BuildCharacterItems(character)
    local items_by_link = {}

    local function add_items(list)
        if not list then return end
        for _, item in ipairs(list) do
            if item and item.link then
                local id = item.id or ExtractItemID(item.link)
                if not IsItemBlocked(id) then
                    local existing = items_by_link[item.link]
                    if existing then
                        existing.count = existing.count + (item.count or 0)
                    else
                        items_by_link[item.link] = {
                            id = id,
                            link = item.link,
                            name = item.name or "",
                            count = item.count or 0,
                        }
                    end
                end
            end
        end
    end

    if character.items and #character.items > 0 then
        add_items(character.items)
    end

    local result = {}
    for _, item in pairs(items_by_link) do
        result[#result + 1] = item
    end
    table.sort(result, function(a, b)
        if a.name ~= b.name then return a.name < b.name end
        return (a.link or "") < (b.link or "")
    end)
    return result
end

-- ============================================
-- Прозрачность
-- ============================================
function dodiki:SetFrameTransparency(alpha)
    if self.frame then
        alpha = math.max(0, math.min(1, alpha or 1))
        self.frame:SetAlpha(alpha)
    end
end

dodiki.frame = frame

-- ============================================
-- Сохранение в WTF.
--
-- dodikiDB теперь всегда содержит файл аддона + данные из WTF,
-- поэтому сохранять её можно с любого персонажа: это не затирает
-- базу, а наоборот, держит dodikiDB_Export полным для
-- внешнего скрипта dodiki_sync.py.
--
-- Пустая база не пишется никогда, чтобы не потерять данные.
-- ============================================
local saveFrame = CreateFrame("Frame")
saveFrame:RegisterEvent("PLAYER_LOGOUT")
saveFrame:SetScript("OnEvent", function()
    if type(dodikiDB) ~= "table" or #dodikiDB == 0 then
        return
    end
    if type(dodikiDB_Export) == "table" and dodikiDB_Export ~= dodikiDB then
        dodiki:MergeCharacterLists(dodikiDB, dodikiDB_Export)
    end
    dodikiDB_Export = dodikiDB
end)

-- ============================================
-- Инициализация
-- ============================================
local initFrame = CreateFrame("Frame")
initFrame:RegisterEvent("PLAYER_LOGIN")
initFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
initFrame:SetScript("OnEvent", function(self, event)
    if event == "PLAYER_LOGIN" then
        dodiki:LoadDatabase()
    elseif event == "PLAYER_ENTERING_WORLD" then
        dodiki:LoadDatabase()
    end
end)

-- ============================================
-- Управление списком
-- ============================================
local function EnsureTrackedTable()
    if not dodikiDB_Settings.trackedCharacters then
        dodikiDB_Settings.trackedCharacters = {}
    end
    return dodikiDB_Settings.trackedCharacters
end

local function TrimName(name)
    return (name or ""):gsub("^%s+", ""):gsub("%s+$", "")
end

local function AddTracked(name)
    if IsTrackLocked() then
        PrintLockedWarning()
        return false
    end
    name = TrimName(name)
    if name == "" then return false end
    EnsureTrackedTable()[name] = true
    return true
end

local function RemoveTracked(name)
    name = TrimName(name)
    if name == "" then return false end
    local tracked = dodikiDB_Settings.trackedCharacters
    if tracked then tracked[name] = nil end
    return true
end

local function SetTrackedList(list)
    if IsTrackLocked() then
        PrintLockedWarning()
        return nil
    end
    local tracked = {}
    for name in list:gmatch("[^,]+") do
        name = TrimName(name)
        if name ~= "" then
            tracked[name] = true
        end
    end
    dodikiDB_Settings.trackedCharacters = tracked
    return tracked
end

local function TrackAllFromDB()
    if IsTrackLocked() then
        PrintLockedWarning()
        return 0
    end
    local source = GetSourceDB()
    if not source then
        return 0
    end
    local tracked = EnsureTrackedTable()
    local n = 0
    for _, ch in ipairs(source) do
        if ch.name and not tracked[ch.name] then
            tracked[ch.name] = true
            n = n + 1
        end
    end
    return n
end

local function PrintTrackedList()
    local tracked = dodikiDB_Settings.trackedCharacters
    local lockState = IsTrackLocked() and "|cffff0000[ЗАМОРОЖЕН]|r" or "|cff00ff00[ОТКРЫТ]|r"
    print("|cff00ff00[dodiki]|r Статус списка: " .. lockState)
    if not tracked or not next(tracked) then
        print("|cffffff00[dodiki]|r Список пуст. Никто не отслеживается.")
        return
    end
    print("|cff00ff00[dodiki]|r Отслеживаемые персонажи:")
    for name in pairs(tracked) do
        print("  " .. name)
    end
end

-- ============================================
-- Слэш-команды
-- ============================================
SLASH_DODIKI1 = "/dodiki"
SLASH_DODIKI2 = "/dod"
-- Раньше здесь был "/isb", но эта команда принадлежит ItemStorageBrowser.
SLASH_DODIKI3 = "/dodisb"
SlashCmdList["DODIKI"] = function(msg)
    local original = msg or ""
    local lower = original:lower()

    if lower == "" then
        if frame:IsShown() then frame:Hide() else frame:Show() frame:SetFocus(true) end

    elseif lower == "show" then
        frame:Show() frame:SetFocus(true)

    elseif lower == "hide" then
        frame:Hide()

    elseif lower == "reload" then
        LAST_LOAD_TIME = 0
        dodiki:LoadDatabase()
        print("|cff00ff00[dodiki]|r База перезагружена.")

    elseif lower == "gc" then
        local before = collectgarbage("count")
        collectgarbage("collect") collectgarbage("collect")
        local after = collectgarbage("count")
        print(string.format("|cff00ff00[dodiki]|r GC: %.0f КБ -> %.0f КБ (освобождено %.0f КБ)", before, after, before - after))

    elseif lower == "chars" then
        print("|cffff8800[dodiki] Персонажи в БД (источник чтения):|r")
        local source = GetSourceDB()
        if source then
            for _, ch in ipairs(source) do
                local mark = IsTrackedCharacter(ch.name) and "|cff00ff00[+]|r" or "|cffff0000[-]|r"
                print("  " .. mark .. " " .. ch.name .. " (" .. #(ch.items or {}) .. " предметов)")
            end
        else
            print("  (база пуста)")
        end

    elseif lower == "saved" then
        print("|cffff8800[dodiki] Рабочая база (dodikiDB):|r")
        if dodikiDB and type(dodikiDB) == "table" and #dodikiDB > 0 then
            for _, ch in ipairs(dodikiDB) do
                print("  " .. ch.name .. " (" .. #(ch.items or {}) .. " предметов)")
            end
        else
            print("  (пусто)")
        end
        print("  Сохранять в WTF (всего персонажей): " .. tostring(dodikiDB and type(dodikiDB) == "table" and #dodikiDB or 0))

    elseif lower == "track list" then
        PrintTrackedList()

    elseif lower == "track lock" then
        dodikiDB_Settings.trackLocked = true
        print("|cffff0000[dodiki]|r Список заморожен. Добавление запрещено.")

    elseif lower == "track unlock" then
        dodikiDB_Settings.trackLocked = false
        print("|cff00ff00[dodiki]|r Список разблокирован. Добавление разрешено.")

    elseif lower == "track all" then
        local added = TrackAllFromDB()
        LAST_LOAD_TIME = 0
        dodiki:LoadDatabase()
        if added > 0 then
            print("|cff00ff00[dodiki]|r Включено персонажей: " .. added)
        end

    elseif lower == "track clear" then
        if IsTrackLocked() then
            PrintLockedWarning()
        else
            dodikiDB_Settings.trackedCharacters = {}
            LAST_LOAD_TIME = 0
            dodiki:LoadDatabase()
            print("|cff00ff00[dodiki]|r Список очищен.")
        end

    elseif lower == "track me" then
        local name = UnitName("player")
        if AddTracked(name) then
            LAST_LOAD_TIME = 0
            dodiki:LoadDatabase()
            print("|cff00ff00[dodiki]|r Добавлен: " .. name)
        end

    elseif lower:match("^track on ") then
        local name = original:sub(10)
        if AddTracked(name) then
            LAST_LOAD_TIME = 0
            dodiki:LoadDatabase()
            print("|cff00ff00[dodiki]|r Включён: " .. TrimName(name))
        end

    elseif lower:match("^track off ") then
        local name = original:sub(11)
        if RemoveTracked(name) then
            LAST_LOAD_TIME = 0
            dodiki:LoadDatabase()
            print("|cff00ff00[dodiki]|r Выключен: " .. TrimName(name))
        end

    elseif lower:match("^track add ") then
        local name = original:sub(11)
        if AddTracked(name) then
            LAST_LOAD_TIME = 0
            dodiki:LoadDatabase()
            print("|cff00ff00[dodiki]|r Добавлен: " .. TrimName(name))
        end

    elseif lower:match("^track remove ") then
        local name = original:sub(14)
        if RemoveTracked(name) then
            LAST_LOAD_TIME = 0
            dodiki:LoadDatabase()
            print("|cff00ff00[dodiki]|r Удалён: " .. TrimName(name))
        end

    elseif lower:match("^track ") then
        local list = original:sub(7)
        local result = SetTrackedList(list)
        if result then
            LAST_LOAD_TIME = 0
            dodiki:LoadDatabase()
            print("|cff00ff00[dodiki]|r Список задан:")
            for name in pairs(dodikiDB_Settings.trackedCharacters) do print("  " .. name) end
        end

    elseif lower == "dbg" then
        print("|cffff8800[dodiki debug]|r")
        print("  LoadDatabase calls:", _G.dbg_loadCount or 0)
        print("  normalizedCache size:", dodiki.__getNormalizedCacheSize())
        print("  Database items:", (function() if not dodiki.database then return 0 end local n = 0 for _, ch in ipairs(dodiki.database) do n = n + #(ch.items or {}) end return n end)())
        print("  dodikiDB chars (рабочая):", (function() return dodikiDB and type(dodikiDB) == "table" and #dodikiDB or 0 end)())
        print("  dodikiDB_Source chars (файл аддона):", (function() return dodikiDB_Source and type(dodikiDB_Source) == "table" and #dodikiDB_Source or 0 end)())
        print("  Source chars:", (function() local s = GetSourceDB() return s and #s or 0 end)())
        print("  tracked chars:", (function() local c=0; for _ in pairs(dodikiDB_Settings.trackedCharacters or {}) do c=c+1 end; return c end)())
        print("  locked:", tostring(IsTrackLocked()))
        print("  save to WTF (dodikiDB chars):", tostring(dodikiDB and type(dodikiDB) == "table" and #dodikiDB or 0))
        print(string.format("  Memory BEFORE GC: %.0f КБ", collectgarbage("count")))
        collectgarbage("collect") collectgarbage("collect")
        print(string.format("  Memory AFTER GC:  %.0f КБ", collectgarbage("count")))

    else
        print("Команды:")
        print("  /dod — открыть/закрыть")
        print("  /dodiki show | hide | reload | gc | dbg | chars | saved")
        print("  /dodiki track list — показать список")
        print("  /dodiki track lock — заморозить список")
        print("  /dodiki track unlock — разблокировать")
        print("  /dodiki track all — включить всех из БД")
        print("  /dodiki track clear — очистить")
        print("  /dodiki track me — добавить текущего")
        print("  /dodiki track on <имя> — включить")
        print("  /dodiki track off <имя> — выключить")
        print("  /dodiki track add <имя> — добавить")
        print("  /dodiki track remove <имя> — удалить")
        print("  /dodiki track <имя1>, <имя2> — задать список")
    end
end

_G.dodiki = dodiki