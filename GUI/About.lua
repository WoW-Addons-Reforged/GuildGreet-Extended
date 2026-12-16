------------------------------------------------------------
-- GuildGreet Modern GUI - About Tab
-- Version, Author, License, Project Links & Support Donations
------------------------------------------------------------

local L = LibStub("AceLocale-3.0"):GetLocale("GuildGreet", true)
local GLDG = LibStub("AceAddon-3.0"):GetAddon("GuildGreet")
GuildGreet = GLDG

local UIStyle = GLDG.UIStyle

local aboutPanel = nil

local RESOURCE_LINKS = {
    {
        labelKey = "GitHub Repository",
        fallback = "GitHub Repository",
        url = "https://github.com/gOOvER/GuildGreet-Extended",
    },
    {
        labelKey = "Report Bug / Issues",
        fallback = "Report Bug / Issues",
        url = "https://github.com/gOOvER/GuildGreet-Extended/issues",
    },
    {
        labelKey = "CurseForge",
        fallback = "CurseForge",
        url = "https://www.curseforge.com/wow/addons/guildgreet-extended",
    },
    {
        labelKey = "Wago.io",
        fallback = "Wago.io",
        url = "https://addons.wago.io/addons/WL6JA9Nv",
    },
}

local DONATION_LINKS = {
    { labelKey = "Donation Page",   fallback = "Donation Page",   url = "https://donate.goover.dev" },
    { labelKey = "Ko-fi",           fallback = "Ko-fi",           url = "https://ko-fi.com/goover" },
    { labelKey = "Buy Me a Coffee", fallback = "Buy Me a Coffee", url = "https://www.buymeacoffee.com/goover" },
}

local function CreateCopyLinkRow(parent, labelText, url)
    local row = CreateFrame("Frame", nil, parent)

    local lbl = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    lbl:SetPoint("LEFT", row, "LEFT", 0, 0)
    lbl:SetJustifyH("LEFT")
    lbl:SetWordWrap(false)
    lbl:SetText(labelText)
    lbl:SetTextColor(unpack(UIStyle.Colors.textLight))
    row.label = lbl

    local box = CreateFrame("EditBox", nil, row, BackdropTemplateMixin and "BackdropTemplate" or nil)
    box:SetAutoFocus(false)
    box:SetMultiLine(false)
    box:SetTextInsets(8, 8, 0, 0)
    box:SetText(url)
    box:SetTextColor(unpack(UIStyle.Colors.gold))
    UIStyle:ApplyBox(box, UIStyle.Colors.bgInput, UIStyle.Colors.border)

    box._url = url
    box:SetScript("OnEditFocusGained", function(selfBox)
        UIStyle:ApplyBox(selfBox, UIStyle.Colors.bgInput, UIStyle.Colors.borderHighlight)
        selfBox:HighlightText()
    end)
    box:SetScript("OnEditFocusLost", function(selfBox)
        UIStyle:ApplyBox(selfBox, UIStyle.Colors.bgInput, UIStyle.Colors.border)
        selfBox:HighlightText(0, 0)
    end)
    box:SetScript("OnMouseUp", function(selfBox)
        selfBox:HighlightText()
    end)
    box:SetScript("OnTextChanged", function(selfBox, userInput)
        if userInput and selfBox:GetText() ~= selfBox._url then
            selfBox:SetText(selfBox._url)
            selfBox:HighlightText()
        end
    end)
    box:SetScript("OnEscapePressed", function(selfBox)
        selfBox:ClearFocus()
    end)
    box:SetScript("OnEnterPressed", function(selfBox)
        selfBox:ClearFocus()
    end)

    row.editBox = box
    return row
end

local RefreshAboutPanel

RefreshAboutPanel = function()
    if not aboutPanel or not aboutPanel:IsShown() then return end

    local fontSize = UIStyle:GetFontSize()
    local panelW = math.max(520, (aboutPanel:GetWidth() or 820) - 4)
    local rowH = math.max(26, fontSize + 13)
    local rowGap = 6
    local labelW = math.max(165, math.floor(170 * (fontSize / 12.5)))

    -- 1. Info Card
    local infoCard = aboutPanel.infoCard
    UIStyle:ApplyFont(infoCard.title, 0)
    UIStyle:ApplyFont(aboutPanel.metaText, 0)
    UIStyle:ApplyFont(aboutPanel.hintText, -1)

    local ver = (GLDG_GetAddOnMetadata and GLDG_GetAddOnMetadata("GuildGreet", "Version")) or "13.3.0"
    aboutPanel.metaText:SetText(string.format(
        "%s%s:|r v%s    |    %s%s:|r gOOvER    |    %s%s:|r GPL-3.0\n%s%s:|r Greya, Mordikaiin, Rozak, Urbin",
        UIStyle.Hex.gold, L["Version"] or "Version", tostring(ver),
        UIStyle.Hex.gold, L["Author"] or "Author",
        UIStyle.Hex.gold, L["License"] or "License",
        UIStyle.Hex.goldDim, L["Original Authors"] or "Original Authors"
    ))
    aboutPanel.hintText:SetText(
        L["Click any link field and press Ctrl+C to copy."] or "Click any link field and press Ctrl+C to copy."
    )

    local infoH = math.max(96, fontSize * 4 + 54)
    infoCard:ClearAllPoints()
    infoCard:SetPoint("TOPLEFT", aboutPanel.scrollChild, "TOPLEFT", 0, 0)
    infoCard:SetPoint("TOPRIGHT", aboutPanel.scrollChild, "TOPRIGHT", 0, 0)
    infoCard:SetHeight(infoH)

    -- 2. Links Card
    local linksCard = aboutPanel.linksCard
    UIStyle:ApplyFont(linksCard.title, 0)
    local linksH = 38 + (#aboutPanel.resourceRows * (rowH + rowGap)) + 8
    linksCard:ClearAllPoints()
    linksCard:SetPoint("TOPLEFT", infoCard, "BOTTOMLEFT", 0, -10)
    linksCard:SetPoint("TOPRIGHT", infoCard, "BOTTOMRIGHT", 0, -10)
    linksCard:SetHeight(linksH)

    for i, row in ipairs(aboutPanel.resourceRows) do
        UIStyle:ApplyFont(row.label, 0)
        UIStyle:ApplyFont(row.editBox, 0)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", linksCard, "TOPLEFT", 12, -36 - (i - 1) * (rowH + rowGap))
        row:SetPoint("TOPRIGHT", linksCard, "TOPRIGHT", -12, -36 - (i - 1) * (rowH + rowGap))
        row:SetHeight(rowH)
        row.label:SetWidth(labelW)
        row.editBox:ClearAllPoints()
        row.editBox:SetPoint("LEFT", row.label, "RIGHT", 10, 0)
        row.editBox:SetPoint("RIGHT", row, "RIGHT", 0, 0)
        row.editBox:SetHeight(rowH)
    end

    -- 3. Donations Card
    local donateCard = aboutPanel.donateCard
    UIStyle:ApplyFont(donateCard.title, 0)
    local donateH = 38 + (#aboutPanel.donationRows * (rowH + rowGap)) + 8
    donateCard:ClearAllPoints()
    donateCard:SetPoint("TOPLEFT", linksCard, "BOTTOMLEFT", 0, -10)
    donateCard:SetPoint("TOPRIGHT", linksCard, "BOTTOMRIGHT", 0, -10)
    donateCard:SetHeight(donateH)

    for i, row in ipairs(aboutPanel.donationRows) do
        UIStyle:ApplyFont(row.label, 0)
        UIStyle:ApplyFont(row.editBox, 0)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", donateCard, "TOPLEFT", 12, -36 - (i - 1) * (rowH + rowGap))
        row:SetPoint("TOPRIGHT", donateCard, "TOPRIGHT", -12, -36 - (i - 1) * (rowH + rowGap))
        row:SetHeight(rowH)
        row.label:SetWidth(labelW)
        row.editBox:ClearAllPoints()
        row.editBox:SetPoint("LEFT", row.label, "RIGHT", 10, 0)
        row.editBox:SetPoint("RIGHT", row, "RIGHT", 0, 0)
        row.editBox:SetHeight(rowH)
    end

    if aboutPanel.scrollChild then
        aboutPanel.scrollChild:SetWidth(math.max(panelW - 22, 480))
        aboutPanel.scrollChild:SetHeight(infoH + 10 + linksH + 10 + donateH + 12)
    end
end

local function EnsureAboutPanel(hostFrame)
    if aboutPanel then
        aboutPanel:SetParent(hostFrame)
        aboutPanel:ClearAllPoints()
        aboutPanel:SetAllPoints(hostFrame)
        return aboutPanel
    end

    local panel = CreateFrame("Frame", nil, hostFrame)
    panel:SetAllPoints(hostFrame)

    local scrollFrame = CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate")
    scrollFrame:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, 0)
    scrollFrame:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -22, 0)

    local scrollChild = CreateFrame("Frame", nil, scrollFrame)
    scrollChild:SetSize(780, 500)
    scrollFrame:SetScrollChild(scrollChild)
    panel.scrollChild = scrollChild

    -- 1. Addon Info Card
    local infoCard = UIStyle:CreateCard(scrollChild, "GuildGreet Extended")
    panel.infoCard = infoCard

    local metaText = infoCard:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    metaText:SetPoint("TOPLEFT", infoCard, "TOPLEFT", 12, -36)
    metaText:SetPoint("TOPRIGHT", infoCard, "TOPRIGHT", -12, -36)
    metaText:SetJustifyH("LEFT")
    metaText:SetSpacing(4)
    metaText:SetTextColor(unpack(UIStyle.Colors.textLight))
    panel.metaText = metaText

    local hintText = infoCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hintText:SetPoint("BOTTOMLEFT", infoCard, "BOTTOMLEFT", 12, 10)
    hintText:SetPoint("BOTTOMRIGHT", infoCard, "BOTTOMRIGHT", -12, 10)
    hintText:SetJustifyH("LEFT")
    hintText:SetTextColor(unpack(UIStyle.Colors.textMuted))
    panel.hintText = hintText

    -- 2. Project Links Card
    local linksCard = UIStyle:CreateCard(scrollChild, L["Links & Resources"] or "Links & Resources")
    panel.linksCard = linksCard
    panel.resourceRows = {}
    for _, item in ipairs(RESOURCE_LINKS) do
        local row = CreateCopyLinkRow(linksCard, L[item.labelKey] or item.fallback, item.url)
        table.insert(panel.resourceRows, row)
    end

    -- 3. Support & Donations Card
    local donateCard = UIStyle:CreateCard(scrollChild, L["Support & Donations"] or "Support & Donations")
    panel.donateCard = donateCard
    panel.donationRows = {}
    for _, item in ipairs(DONATION_LINKS) do
        local row = CreateCopyLinkRow(donateCard, L[item.labelKey] or item.fallback, item.url)
        table.insert(panel.donationRows, row)
    end

    panel:SetScript("OnSizeChanged", function()
        if panel:IsShown() then
            RefreshAboutPanel()
        end
    end)

    aboutPanel = panel
    return panel
end

function GLDG:ShowAboutTabPanel(hostFrame)
    local panel = EnsureAboutPanel(hostFrame)
    panel:Show()
    RefreshAboutPanel()
end

function GLDG:HideAboutTabPanel()
    if aboutPanel then
        aboutPanel:Hide()
    end
end

function GLDG:CreateAboutTab(container)
    if container and container.frame then
        self:ShowAboutTabPanel(container.frame)
    end
end
