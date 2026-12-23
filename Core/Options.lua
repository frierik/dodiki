local addonName, dodiki = ...

dodikiDB_Settings = dodikiDB_Settings or {
    minimapAngle = 148.2497927517446,
    transparency = 1,
}

local panel = CreateFrame("Frame", "dodikiOptionsPanel", UIParent)
panel.name = "dodiki"

panel.okay = function(self)
    if self.transparencySlider then
        dodikiDB_Settings.transparency = self.transparencySlider:GetValue() / 10
    end
    if dodiki.frame then
        dodiki:SetFrameTransparency(dodikiDB_Settings.transparency)
    end
end

panel.cancel = function(self)
    if self.transparencySlider then
        self.transparencySlider:SetValue((dodikiDB_Settings.transparency or 1) * 10)
    end
end

panel.refresh = function(self)
    if self.transparencySlider then
        self.transparencySlider:SetValue((dodikiDB_Settings.transparency or 1) * 10)
    end
end

InterfaceOptions_AddCategory(panel)

panel:SetScript("OnShow", function(self)
    if self.initialized then return end

    local title = self:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("Личный склад")

    local sliderLabel = self:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    sliderLabel:SetPoint("TOPLEFT", 16, -60)
    sliderLabel:SetText("Прозрачность фона:")

    local slider = CreateFrame("Slider", nil, self, "OptionsSliderTemplate")
    slider:SetSize(250, 17)
    slider:SetMinMaxValues(0, 10)
    slider:SetValueStep(1)
    slider:SetValue((dodikiDB_Settings.transparency or 1) * 10)
    slider:SetPoint("TOPLEFT", 16, -85)

    local valueText = self:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    valueText:SetPoint("LEFT", slider, "RIGHT", 10, 0)
    valueText:SetWidth(50)
    valueText:SetText(string.format("%.1f", dodikiDB_Settings.transparency or 1))

    slider:SetScript("OnValueChanged", function(self, value)
        local realValue = value / 10
        valueText:SetText(string.format("%.1f", realValue))
        if dodiki.frame then
            dodiki:SetFrameTransparency(realValue)
        end
    end)

    self.transparencySlider = slider

    local resetButton = CreateFrame("Button", nil, self, "UIPanelButtonTemplate")
    resetButton:SetSize(180, 25)
    resetButton:SetText("Центрировать окно")
    resetButton:SetPoint("TOPLEFT", 16, -130)
    resetButton:SetScript("OnClick", function()
        if dodiki.frame then
            dodiki.frame:ClearAllPoints()
            dodiki.frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
            print("Окно аддона отцентрировано.")
        end
    end)

    local description = self:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    description:SetPoint("TOPLEFT", 16, -170)
    description:SetWidth(500)
    description:SetHeight(50)
    description:SetText("Используйте ползунок для изменения прозрачности фона аддона (0 - полностью прозрачно, 1 - полностью непрозрачно).")
    description:SetTextColor(0.7, 0.7, 0.7)

    self.initialized = true
end)