local addonName, dodiki = ...

-- Ждем инициализации основного фрейма
local function InitializeMinimapButton()
    -- Создаем кнопку у мини-карты
    local miniMapButton = CreateFrame("Button", "dodikiMiniMapButton", Minimap)
    miniMapButton:SetSize(32, 32)
    miniMapButton:SetFrameStrata("MEDIUM")

    -- Текстура кнопки
    miniMapButton.icon = miniMapButton:CreateTexture(nil, "BACKGROUND")
    local customLogoPath = "Interface\\AddOns\\dodiki\\media\\logo"
    local defaultIcon = "Interface\\Icons\\HordePandaren_64"
    miniMapButton.icon:SetSize(22, 22)
    miniMapButton.icon:SetPoint("CENTER")
    miniMapButton.icon:SetTexture(customLogoPath)
    if not miniMapButton.icon:GetTexture() or miniMapButton.icon:GetTexture() == "" then
        miniMapButton.icon:SetTexture(defaultIcon)
    end

    -- Круглая рамка
    miniMapButton.overlay = miniMapButton:CreateTexture(nil, "OVERLAY")
    miniMapButton.overlay:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    miniMapButton.overlay:SetSize(56, 56)
    miniMapButton.overlay:SetPoint("TOPLEFT", 0, 0)

    -- Функция для обновления позиции кнопки
    local function UpdateMinimapButtonPosition()
        local angle = dodikiDB_Settings.minimapAngle or 0
        local radius = 80
        local scale = Minimap:GetWidth() / 150

        local x = cos(angle) * radius * scale
        local y = sin(angle) * radius * scale

        miniMapButton:ClearAllPoints()
        miniMapButton:SetPoint("CENTER", Minimap, "CENTER", x, y)
    end

    -- Обработчик перетаскивания
    miniMapButton:SetScript("OnDragStart", function(self)
        self:LockHighlight()
        self:SetScript("OnUpdate", function()
            local mx, my = Minimap:GetCenter()
            local px, py = GetCursorPosition()
            local scale = UIParent:GetEffectiveScale()
            px, py = px / scale, py / scale

            dodikiDB_Settings.minimapAngle = atan2(py - my, px - mx)
            UpdateMinimapButtonPosition()
        end)
    end)

    miniMapButton:SetScript("OnDragStop", function(self)
        self:SetScript("OnUpdate", nil)
        self:UnlockHighlight()
    end)

    miniMapButton:RegisterForDrag("LeftButton")
    miniMapButton:RegisterForClicks("LeftButtonUp", "RightButtonUp")

    miniMapButton:SetScript("OnClick", function(self, button)
        if button == "LeftButton" then
            if dodiki.frame:IsShown() then
                dodiki.frame:Hide()
            else
                dodiki.frame:Show()
                dodiki.frame:SetFocus(true)
            end
        elseif button == "RightButton" then
            if not IsAddOnLoaded("Blizzard_OptionsPanels") then
                LoadAddOn("Blizzard_OptionsPanels")
            end
            if InterfaceOptionsFrame then
                InterfaceOptionsFrame:Show()
            end
            if InterfaceOptionsFrame_OpenToCategory then
                InterfaceOptionsFrame_OpenToCategory(dodikiOptionsPanel)
            elseif InterfaceOptionsFrame_OpenToCategory then
                InterfaceOptionsFrame_OpenToCategory(dodikiOptionsPanel)
            end
        end
    end)

    -- Глобальный обработчик Esc
    local function OnEscapePressed()
        if dodiki.frame:IsShown() then
            dodiki.frame:Hide()
            return true -- Блокируем дальнейшую обработку Esc
        end
        return false
    end

    -- Регистрируем обработчик Esc
    tinsert(UISpecialFrames, "dodikiFrame") -- Добавляем в стандартные фреймы для закрытия по Esc

    -- Альтернативный вариант обработки Esc через хук
    hooksecurefunc("CloseSpecialWindows", function()
        if dodiki.frame:IsShown() then
            dodiki.frame:Hide()
        end
    end)

    miniMapButton:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText("Личный склад", 1, 1, 1)
        GameTooltip:AddLine("Левый клик — открыть/закрыть аддон", 0.5, 0.5, 0.5)
        GameTooltip:AddLine("Правый клик — открыть настройки", 0.5, 0.5, 0.5)
        GameTooltip:AddLine("Перетаскивание — переместить по кругу", 0.5, 0.5, 0.5)
        GameTooltip:Show()
    end)

    miniMapButton:SetScript("OnLeave", function(self)
        GameTooltip:Hide()
    end)

    -- Инициализация позиции кнопки
    UpdateMinimapButtonPosition()

    -- Обновляем позицию при изменении размера мини-карты
    Minimap:HookScript("OnSizeChanged", UpdateMinimapButtonPosition)
end

-- Регистрируем событие для отложенной инициализации
local initFrame = CreateFrame("Frame")
initFrame:RegisterEvent("PLAYER_LOGIN")
initFrame:SetScript("OnEvent", function(self, event)
    InitializeMinimapButton()
    self:UnregisterEvent(event)
end)
