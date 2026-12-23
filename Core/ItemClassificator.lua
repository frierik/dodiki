local addonName, dodiki = ...

ItemClassificatorDB = ItemClassificatorDB or {
    lastUpdate = 0,
    items = {},
    categories = {},
}

local function BuildCharacterItems(character)
    local items_by_link = {}

    local function add_items(list)
        if not list then return end
        for _, item in ipairs(list) do
            if item and item.link then
                local existing = items_by_link[item.link]
                if existing then
                    existing.count = existing.count + (item.count or 0)
                else
                    items_by_link[item.link] = {
                        link = item.link,
                        name = item.name or "",
                        count = item.count or 0,
                    }
                end
            end
        end
    end

    add_items(character.items)
    if character.bags and character.bags.items then
        add_items(character.bags.items)
    end
    if character.bank and character.bank.items then
        add_items(character.bank.items)
    end

    local result = {}
    for _, item in pairs(items_by_link) do
        table.insert(result, item)
    end
    table.sort(result, function(a, b)
        return a.name < b.name
    end)
    return result
end

local function GetCharacterItems(character)
    return BuildCharacterItems(character)
end

local function GetTotalItemCount()
    local total = 0
    for _, itemData in pairs(ItemClassificatorDB.items) do
        total = total + (itemData.totalCount or 0)
    end
    return total
end

local function InitializeClassificator()
    local source = (dodiki.GetSourceDB and dodiki.GetSourceDB()) or dodikiDB_Disk or dodikiDB
    if not source or type(source) ~= "table" or #source == 0 then
        return
    end
end
