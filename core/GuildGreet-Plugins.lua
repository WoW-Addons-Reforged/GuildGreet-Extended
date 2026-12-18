------------------------------------------------------------
-- GuildGreet-Extended Plugin System API
-- Allows external sub-addons (e.g. GuildGreet_GuildBank,
-- GuildGreet_LootManager) to register sidebar tabs, slash
-- commands, JSON exporters, and a shared Dark-Gold copy modal.
------------------------------------------------------------

local GLDG = LibStub("AceAddon-3.0"):GetAddon("GuildGreet")
local L = LibStub("AceLocale-3.0"):GetLocale("GuildGreet", true) or {}

GLDG.Plugins = GLDG.Plugins or {}
GLDG.PluginOrder = GLDG.PluginOrder or {}

local exportFrame = nil

-- Escape string for valid RFC 8259 JSON (Lua 5.1 compatible)
local function escapeJsonString(str)
    str = tostring(str or "")
    str = str:gsub("\\", "\\\\")
    str = str:gsub("\"", "\\\"")
    str = str:gsub("\b", "\\b")
    str = str:gsub("\f", "\\f")
    str = str:gsub("\n", "\\n")
    str = str:gsub("\r", "\\r")
    str = str:gsub("\t", "\\t")
    str = str:gsub("[%z\1-\31]", function(c)
        return string.format("\\u%04x", string.byte(c))
    end)
    return "\"" .. str .. "\""
end

local function isArrayTable(tbl)
    local maxIdx = 0
    local count = 0
    for k, _ in pairs(tbl) do
        if type(k) ~= "number" or k < 1 or math.floor(k) ~= k then
            return false
        end
        if k > maxIdx then maxIdx = k end
        count = count + 1
    end
    return maxIdx == count
end

local function serializeJSON(val, visited)
    local tv = type(val)
    if val == nil then
        return "null"
    elseif tv == "boolean" then
        return val and "true" or "false"
    elseif tv == "number" then
        if val ~= val or val == math.huge or val == -math.huge then
            return "0"
        end
        return tostring(val)
    elseif tv == "string" then
        return escapeJsonString(val)
    elseif tv == "table" then
        if visited[val] then
            return "null"
        end
        visited[val] = true
        local out
        if isArrayTable(val) then
            local parts = {}
            for i = 1, #val do
                parts[i] = serializeJSON(val[i], visited)
            end
            out = "[" .. table.concat(parts, ",") .. "]"
        else
            local parts = {}
            for k, v in pairs(val) do
                if v ~= nil then
                    parts[#parts + 1] = escapeJsonString(tostring(k)) .. ":" .. serializeJSON(v, visited)
                end
            end
            out = "{" .. table.concat(parts, ",") .. "}"
        end
        visited[val] = nil
        return out
    end
    return "null"
end

function GLDG:ToJSON(val)
    return serializeJSON(val, {})
end

function GLDG:RegisterPlugin(id, def)
    if type(id) ~= "string" or id == "" or type(def) ~= "table" then
        return false
    end
    local key = string.lower(id)
    local isNew = (self.Plugins[key] == nil)
    def.id = key
    def.label = def.label or id
    def.desc = def.desc or ""
    def.icon = def.icon or "Interface\\Icons\\INV_Misc_Gear_01"
    def.slash = def.slash and string.lower(def.slash) or key
    self.Plugins[key] = def
    if isNew then
        table.insert(self.PluginOrder, key)
    end
    if self.RegisterSidebarCategory then
        self:RegisterSidebarCategory({
            id    = key,
            label = def.label,
            desc  = def.desc,
            icon  = def.icon,
            isPlugin = true,
        })
    end
    return true
end

function GLDG:GetPlugin(id)
    if not id then return nil end
    return self.Plugins[string.lower(tostring(id))]
end

function GLDG:GetPlugins()
    return self.Plugins
end

function GLDG:FindPluginBySlash(cmd)
    if not cmd or cmd == "" then return nil end
    local lower = string.lower(cmd)
    for _, key in ipairs(self.PluginOrder) do
        local plug = self.Plugins[key]
        if plug and (plug.id == lower or plug.slash == lower) then
            return plug
        end
    end
    return nil
end

function GLDG:ShowExportDialog(title, text, hint)
    local UIStyle = self.UIStyle
    if not exportFrame then
        local f = CreateFrame("Frame", "GuildGreetExportDialog", UIParent, "BackdropTemplate")
        f:SetSize(640, 440)
        f:SetPoint("CENTER")
        f:SetFrameStrata("DIALOG")
        f:SetMovable(true)
        f:EnableMouse(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving)
        f:SetScript("OnDragStop", f.StopMovingOrSizing)
        if UIStyle and UIStyle.ApplyElvUIWindowSkin then
            UIStyle:ApplyElvUIWindowSkin(f)
        else
            f:SetBackdrop({
                bgFile = "Interface\\Buttons\\WHITE8x8",
                edgeFile = "Interface\\Buttons\\WHITE8x8",
                edgeSize = 1,
            })
            f:SetBackdropColor(0.07, 0.09, 0.13, 0.97)
            f:SetBackdropBorderColor(0.85, 0.68, 0.25, 0.9)
        end
        tinsert(UISpecialFrames, "GuildGreetExportDialog")

        local titleText = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        titleText:SetPoint("TOPLEFT", 16, -14)
        titleText:SetTextColor(1, 0.84, 0.35)
        f.titleText = titleText

        local hintText = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        hintText:SetPoint("TOPLEFT", 16, -38)
        hintText:SetPoint("TOPRIGHT", -36, -38)
        hintText:SetJustifyH("LEFT")
        hintText:SetTextColor(0.7, 0.75, 0.85)
        f.hintText = hintText

        local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
        closeBtn:SetPoint("TOPRIGHT", -4, -4)
        closeBtn:SetScript("OnClick", function() f:Hide() end)

        local scrollBg = CreateFrame("Frame", nil, f, "BackdropTemplate")
        scrollBg:SetPoint("TOPLEFT", 16, -62)
        scrollBg:SetPoint("BOTTOMRIGHT", -16, 48)
        if UIStyle and UIStyle.ApplyBox then
            UIStyle:ApplyBox(scrollBg, UIStyle.Colors.bgPanel, UIStyle.Colors.borderSubtle)
        else
            scrollBg:SetBackdrop({
                bgFile = "Interface\\Buttons\\WHITE8x8",
                edgeFile = "Interface\\Buttons\\WHITE8x8",
                edgeSize = 1,
            })
            scrollBg:SetBackdropColor(0.04, 0.05, 0.08, 1)
            scrollBg:SetBackdropBorderColor(0.22, 0.26, 0.35, 1)
        end

        local sf = CreateFrame("ScrollFrame", "GuildGreetExportScroll", scrollBg, "UIPanelScrollFrameTemplate")
        sf:SetPoint("TOPLEFT", 8, -8)
        sf:SetPoint("BOTTOMRIGHT", -28, 8)
        f.scrollFrame = sf

        local eb = CreateFrame("EditBox", nil, sf)
        eb:SetMultiLine(true)
        eb:SetFontObject(ChatFontNormal)
        eb:SetWidth(560)
        eb:SetHeight(300)
        eb:SetAutoFocus(true)
        eb:SetScript("OnEscapePressed", function() f:Hide() end)
        eb:SetScript("OnTextChanged", function(selfEb)
            local h = math.max(300, (selfEb:GetHeight() or 300))
            selfEb:SetHeight(h)
            if sf.UpdateScrollChildRect then sf:UpdateScrollChildRect() end
        end)
        sf:SetScrollChild(eb)
        f.editBox = eb

        local selectLabel = L["Select All"] or "Select All"
        local closeLabel = L["Close"] or CLOSE or "Close"
        if UIStyle and UIStyle.CreateButton then
            local selectBtn = UIStyle:CreateButton(f, selectLabel, 140, 26, function()
                eb:SetFocus()
                eb:HighlightText()
            end, true)
            selectBtn:SetPoint("BOTTOMLEFT", 16, 12)

            local okBtn = UIStyle:CreateButton(f, closeLabel, 100, 26, function()
                f:Hide()
            end, false)
            okBtn:SetPoint("BOTTOMRIGHT", -16, 12)
        else
            local selectBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
            selectBtn:SetSize(150, 26)
            selectBtn:SetPoint("BOTTOMLEFT", 16, 12)
            selectBtn:SetText(selectLabel)
            selectBtn:SetScript("OnClick", function()
                eb:SetFocus()
                eb:HighlightText()
            end)

            local okBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
            okBtn:SetSize(110, 26)
            okBtn:SetPoint("BOTTOMRIGHT", -16, 12)
            okBtn:SetText(closeLabel)
            okBtn:SetScript("OnClick", function() f:Hide() end)
        end

        if UIStyle and UIStyle.ApplyFont then
            UIStyle:ApplyFont(titleText, 2)
            UIStyle:ApplyFont(hintText, -1)
        end
        exportFrame = f
    end

    exportFrame.titleText:SetText(title or "GuildGreet Export")
    local defaultHint = L["Export Hint"] or "Press Ctrl+C to copy the exported data."
    exportFrame.hintText:SetText(hint or defaultHint)
    exportFrame.editBox:SetText(tostring(text or ""))
    if exportFrame.scrollFrame and exportFrame.scrollFrame.UpdateScrollChildRect then
        exportFrame.scrollFrame:UpdateScrollChildRect()
    end
    exportFrame:Show()
    exportFrame.editBox:SetFocus()
    exportFrame.editBox:HighlightText()
end
