local addonName, dodiki = ...

-- ============================================
-- Скрытие тултипов сравнения (ShoppingTooltip)
-- ============================================
-- Используется при отпускании Shift, чтобы убрать
-- всплывающие тултипы сравнения предметов.
function dodiki.HideShoppingTooltips()
    for i = 1, 2 do
        local st = _G["ShoppingTooltip" .. i]
        if st and st:IsShown() then
            st:Hide()
        end
    end
end

-- ============================================
-- Автопоказ сравнения при зажатом Shift
-- ============================================
-- Когда игрок зажимает Shift над тултипом — показываем
-- тултип сравнения (экипированный предмет vs. наведённый).
-- Когда отпускает — скрываем.
local tooltipCompareFrame = CreateFrame("Frame")
tooltipCompareFrame:RegisterEvent("MODIFIER_STATE_CHANGED")
tooltipCompareFrame:SetScript("OnEvent", function(self, event, key, state)
    if key == "LSHIFT" or key == "RSHIFT" then
        if state == 1 then
            if GameTooltip and GameTooltip:IsShown() then
                GameTooltip_ShowCompareItem(GameTooltip)
            end
        else
            dodiki.HideShoppingTooltips()
        end
    end
end)

-- ============================================
-- Сканер тултипов (для парсинга tooltip-строк)
-- ============================================
-- Используется в некоторых вкладках (например, RecipesTab,
-- TradeGoodsTab) для разбора tooltip предметов
-- (получение требуемого уровня профессии и т.п.).
--
-- Сканер не отображается на экране — SetOwner(WorldFrame, "ANCHOR_NONE").
dodiki.Scanner = CreateFrame("GameTooltip", "dodikiScanner", nil, "GameTooltipTemplate")
dodiki.Scanner:SetOwner(WorldFrame, "ANCHOR_NONE")