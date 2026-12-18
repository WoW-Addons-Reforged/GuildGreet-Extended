------------------------------------------------------------
-- GuildGreet Modern GUI - Guild Ban List & Former Members Tab
------------------------------------------------------------

local L = LibStub("AceLocale-3.0"):GetLocale("GuildGreet", true) or {}
local GLDG = LibStub("AceAddon-3.0"):GetAddon("GuildGreet")
local UIStyle = GLDG.UIStyle

local bansPanel = nil
local activeView = "bans" -- bans | former
local searchQuery = ""
local rowPool = {}

local function makeEditBox(parent, width, placeholder)
    local eb = CreateFrame("EditBox", nil, parent, "BackdropTemplate")
    eb:SetSize(width or 160, 26)
    eb:SetAutoFocus(false)
    eb:SetFontObject(GameFontHighlightSmall)
    eb:SetTextInsets(8, 8, 0, 0)
    UIStyle:ApplyBox(eb, UIStyle.Colors.bgInput, UIStyle.Colors.border)
    eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)

    local ph = eb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ph:SetPoint("LEFT", 8, 0)
    ph:SetTextColor(0.50, 0.54, 0.62)
    ph:SetText(placeholder or "")
    eb.placeholder = ph
    eb:SetScript("OnTextChanged", function(self)
        ph:SetShown((self:GetText() or "") == "")
    end)
    return eb
end

local function setTabActive(btn, active)
    if not btn then return end
    btn._isAccent = active and true or false
    UIStyle:ApplyBox(
        btn,
        active and UIStyle.Colors.bgRowActive or UIStyle.Colors.bgRow,
        active and UIStyle.Colors.borderHighlight or UIStyle.Colors.border
    )
    if btn.label then
        if active then
            btn.label:SetTextColor(unpack(UIStyle.Colors.gold))
        else
            btn.label:SetTextColor(unpack(UIStyle.Colors.textLight))
        end
    end
end

local function refreshRows()
    if not bansPanel or not bansPanel:IsShown() then return end
    local sc = bansPanel.scrollChild
    for _, r in ipairs(rowPool) do
        r:Hide()
    end
    bansPanel.emptyFS:Hide()

    local banList = GLDG.GetBanList and GLDG:GetBanList() or {}
    local formerList = GLDG.GetFormerMembersList and GLDG:GetFormerMembersList() or {}

    bansPanel.statsFS:SetText(string.format(
        "|cffff6666%s:|r %d   •   |cff60a5fa%s:|r %d",
        L["Banned"] or "Banned", #banList,
        L["Former Members"] or "Former Members", #formerList
    ))

    setTabActive(bansPanel.tabBansBtn, activeView == "bans")
    setTabActive(bansPanel.tabFormerBtn, activeView == "former")

    local isBans = (activeView == "bans")
    bansPanel.addBar:SetShown(isBans)
    bansPanel.searchBar:SetShown(not isBans)

    local q = string.lower(searchQuery or "")
    local count = 0

    if isBans then
        if #banList == 0 then
            bansPanel.emptyFS:SetText(L["Ban list is empty."] or "Ban list is empty.")
            bansPanel.emptyFS:Show()
            sc:SetHeight(60)
            return
        end
        for _, b in ipairs(banList) do
            count = count + 1
            local row = rowPool[count]
            if not row then
                row = CreateFrame("Frame", nil, sc)
                row:SetHeight(30)
                row.bg = row:CreateTexture(nil, "BACKGROUND")
                row.bg:SetAllPoints()
                row.left = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                row.left:SetPoint("LEFT", 10, 0)
                row.left:SetJustifyH("LEFT")
                row.right = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                row.right:SetJustifyH("RIGHT")
                row.btn = UIStyle:CreateButton(row, "", 96, 22, nil, false)
                rowPool[count] = row
            end
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", 2, -2 - (count - 1) * 32)
            row:SetPoint("TOPRIGHT", -2, -2 - (count - 1) * 32)
            if count % 2 == 0 then
                row.bg:SetColorTexture(0.10, 0.13, 0.19, 0.45)
            else
                row.bg:SetColorTexture(0.06, 0.08, 0.12, 0.25)
            end
            row.left:SetText(string.format(
                "|cffff5555%s|r  |cffcbd5e1— %s|r",
                tostring(b.name or "?"), tostring(b.reason or "-")
            ))
            row.btn:ClearAllPoints()
            row.btn:SetPoint("RIGHT", row, "RIGHT", -6, 0)
            row.btn:SetText(L["Remove"] or "Remove")
            row.btn:SetScript("OnClick", function()
                if GLDG.RemoveGuildBan and GLDG:RemoveGuildBan(b.name) then
                    refreshRows()
                end
            end)
            row.right:ClearAllPoints()
            row.right:SetPoint("RIGHT", row.btn, "LEFT", -12, 0)
            row.right:SetText(string.format(
                "|cff94a3b8%s (%s)|r",
                tostring(b.date or ""), tostring(b.bannedBy or "?")
            ))
            row:Show()
        end
    else
        for _, f in ipairs(formerList) do
            local hay = string.lower(tostring(f.name or "") .. " " .. tostring(f.lastRank or ""))
            if q == "" or string.find(hay, q, 1, true) then
                count = count + 1
                local row = rowPool[count]
                if not row then
                    row = CreateFrame("Frame", nil, sc)
                    row:SetHeight(30)
                    row.bg = row:CreateTexture(nil, "BACKGROUND")
                    row.bg:SetAllPoints()
                    row.left = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                    row.left:SetPoint("LEFT", 10, 0)
                    row.left:SetJustifyH("LEFT")
                    row.right = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                    row.right:SetJustifyH("RIGHT")
                    row.btn = UIStyle:CreateButton(row, "", 96, 22, nil, false)
                    rowPool[count] = row
                end
                row:ClearAllPoints()
                row:SetPoint("TOPLEFT", 2, -2 - (count - 1) * 32)
                row:SetPoint("TOPRIGHT", -2, -2 - (count - 1) * 32)
                if count % 2 == 0 then
                    row.bg:SetColorTexture(0.10, 0.13, 0.19, 0.45)
                else
                    row.bg:SetColorTexture(0.06, 0.08, 0.12, 0.25)
                end
                row.left:SetText(string.format(
                    "|cff60a5fa%s|r  |cff94a3b8(Lvl %d • %s)|r",
                    tostring(f.name or "?"), tonumber(f.level) or 0, tostring(f.lastRank or "")
                ))
                row.btn:ClearAllPoints()
                row.btn:SetPoint("RIGHT", row, "RIGHT", -6, 0)
                row.btn:SetText(L["Add Ban"] or "Add Ban")
                row.btn:SetScript("OnClick", function()
                    if GLDG.AddGuildBan then
                        GLDG:AddGuildBan(f.name, f.lastRank or "Former Member", f.guid)
                        activeView = "bans"
                        refreshRows()
                    end
                end)
                row.right:ClearAllPoints()
                row.right:SetPoint("RIGHT", row.btn, "LEFT", -12, 0)
                row.right:SetText("|cff94a3b8" .. tostring(f.leftDate or "") .. "|r")
                row:Show()
            end
        end
        if count == 0 then
            bansPanel.emptyFS:SetText(L["No former members archived yet."] or "No former members archived yet.")
            bansPanel.emptyFS:Show()
        end
    end

    sc:SetHeight(math.max(200, count * 32 + 12))
end

local function createBansPanel(parent)
    local p = CreateFrame("Frame", nil, parent)
    p:SetAllPoints(parent)

    -- Top sub-tab & stats bar
    local topBar = CreateFrame("Frame", nil, p, "BackdropTemplate")
    topBar:SetPoint("TOPLEFT", 4, -4)
    topBar:SetPoint("TOPRIGHT", -4, -4)
    topBar:SetHeight(38)
    UIStyle:ApplyBox(topBar, UIStyle.Colors.bgHeader, UIStyle.Colors.borderSubtle)

    local tabBansBtn = UIStyle:CreateButton(topBar, L["View Ban List"] or "Ban List", 130, 26, function()
        activeView = "bans"
        refreshRows()
    end, true)
    tabBansBtn:SetPoint("LEFT", topBar, "LEFT", 8, 0)
    p.tabBansBtn = tabBansBtn

    local tabFormerBtn = UIStyle:CreateButton(topBar, L["Former Members"] or "Former Members", 150, 26, function()
        activeView = "former"
        refreshRows()
    end, false)
    tabFormerBtn:SetPoint("LEFT", tabBansBtn, "RIGHT", 6, 0)
    p.tabFormerBtn = tabFormerBtn

    local statsFS = topBar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    statsFS:SetPoint("RIGHT", topBar, "RIGHT", -12, 0)
    p.statsFS = statsFS

    -- Action bar for adding a ban
    local addBar = CreateFrame("Frame", nil, p, "BackdropTemplate")
    addBar:SetPoint("TOPLEFT", topBar, "BOTTOMLEFT", 0, -6)
    addBar:SetPoint("TOPRIGHT", topBar, "BOTTOMRIGHT", 0, -6)
    addBar:SetHeight(42)
    UIStyle:ApplyBox(addBar, UIStyle.Colors.bgPanel, UIStyle.Colors.borderSubtle)
    p.addBar = addBar

    local nameBox = makeEditBox(addBar, 170, L["Player Name"] or "Player Name")
    nameBox:SetPoint("LEFT", addBar, "LEFT", 10, 0)

    local reasonBox = makeEditBox(addBar, 250, L["Ban Reason"] or "Ban Reason")
    reasonBox:SetPoint("LEFT", nameBox, "RIGHT", 8, 0)

    local addBtn = UIStyle:CreateButton(addBar, L["Add Ban"] or "Add Ban", 120, 26, function()
        local who = nameBox:GetText() or ""
        local why = reasonBox:GetText() or ""
        if GLDG.AddGuildBan and GLDG:AddGuildBan(who, why) then
            nameBox:SetText("")
            reasonBox:SetText("")
            refreshRows()
        end
    end, true)
    addBtn:SetPoint("LEFT", reasonBox, "RIGHT", 8, 0)

    -- Search bar for former members
    local searchBar = CreateFrame("Frame", nil, p, "BackdropTemplate")
    searchBar:SetPoint("TOPLEFT", topBar, "BOTTOMLEFT", 0, -6)
    searchBar:SetPoint("TOPRIGHT", topBar, "BOTTOMRIGHT", 0, -6)
    searchBar:SetHeight(42)
    UIStyle:ApplyBox(searchBar, UIStyle.Colors.bgPanel, UIStyle.Colors.borderSubtle)
    searchBar:Hide()
    p.searchBar = searchBar

    local searchBox = makeEditBox(searchBar, 260, L["Search"] or "Search...")
    searchBox:SetPoint("LEFT", searchBar, "LEFT", 10, 0)
    searchBox:SetScript("OnTextChanged", function(self)
        if self.placeholder then self.placeholder:SetShown((self:GetText() or "") == "") end
        searchQuery = self:GetText() or ""
        refreshRows()
    end)

    -- Scrollable list container
    local listBg = CreateFrame("Frame", nil, p, "BackdropTemplate")
    listBg:SetPoint("TOPLEFT", addBar, "BOTTOMLEFT", 0, -6)
    listBg:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -4, 4)
    UIStyle:ApplyBox(listBg, { 0.04, 0.06, 0.09, 0.95 }, UIStyle.Colors.borderSubtle)

    local sf = CreateFrame("ScrollFrame", "GuildGreetBansScroll", listBg, "UIPanelScrollFrameTemplate")
    sf:SetPoint("TOPLEFT", 6, -6)
    sf:SetPoint("BOTTOMRIGHT", -26, 6)

    local sc = CreateFrame("Frame", nil, sf)
    sc:SetSize(560, 240)
    sf:SetScrollChild(sc)
    p.scrollChild = sc

    sf:SetScript("OnSizeChanged", function(_, w)
        if w and w > 40 then sc:SetWidth(w) end
    end)

    local emptyFS = sc:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    emptyFS:SetPoint("TOPLEFT", 12, -12)
    emptyFS:SetTextColor(0.65, 0.70, 0.80)
    p.emptyFS = emptyFS

    return p
end

function GLDG:ShowBansTabPanel(contentHost)
    if not bansPanel then
        bansPanel = createBansPanel(contentHost)
    else
        bansPanel:SetParent(contentHost)
        bansPanel:SetAllPoints(contentHost)
    end
    bansPanel:Show()
    refreshRows()
end

function GLDG:HideBansTabPanel()
    if bansPanel then
        bansPanel:Hide()
    end
end
