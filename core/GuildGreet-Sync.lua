------------------------------------------------------------
-- GuildGreet-Extended: Guild Sync, Player Tags, Join Dates,
-- Account-Aware Inactivity Checker & Login Digest Modal
------------------------------------------------------------

local GLDG = LibStub("AceAddon-3.0"):GetAddon("GuildGreet")
local L = LibStub("AceLocale-3.0"):GetLocale("GuildGreet", true) or {}
local AceComm = LibStub("AceComm-3.0", true)
local AceSerializer = LibStub("AceSerializer-3.0", true)

local SYNC_PREFIX = "GLDGSync1"
local lastFullSync = 0
local digestFrame = nil

local function stripRealm(name)
    if type(name) ~= "string" then return "" end
    return (name:gsub("%-.+$", ""))
end

local function trim(s)
    if strtrim then return strtrim(tostring(s or "")) end
    return (tostring(s or ""):match("^%s*(.-)%s*$")) or ""
end

local function getGuildNameSafe()
    if IsInGuild and not IsInGuild() then return nil end
    local g = GetGuildInfo and GetGuildInfo("player")
    if g and g ~= "" then return g end
    return nil
end

local function getFamilyRoot(charName)
    if not charName or not GLDG_DataChar or not GLDG_DataChar[charName] then
        return charName
    end
    local p = GLDG_DataChar[charName]
    if p.alt and p.alt ~= "" and GLDG_DataChar[p.alt] then
        return p.alt
    end
    return charName
end

local function forEachFamilyMember(charName, fn)
    if not charName or not GLDG_DataChar then return end
    local root = getFamilyRoot(charName)
    if root and GLDG_DataChar[root] then
        fn(root, GLDG_DataChar[root])
    end
    for name, p in pairs(GLDG_DataChar) do
        if type(p) == "table" and (p.alt == root or name == charName) and name ~= root then
            fn(name, p)
        end
    end
end

------------------------------------------------------------
-- 1. Join Dates & Anniversaries
------------------------------------------------------------
function GLDG:EnsureJoinDate(p)
    if type(p) ~= "table" then return nil end
    if not p.joinDate or p.joinDate == "" then
        p.joinDate = date("%Y-%m-%d")
    end
    return p.joinDate
end

function GLDG:GetEffectiveJoinDate(p)
    if type(p) ~= "table" then return "" end
    if p.joinDate and p.joinDate ~= "" then return p.joinDate end
    if p.alt and GLDG_DataChar and GLDG_DataChar[p.alt] then
        local m = GLDG_DataChar[p.alt]
        if m and m.joinDate and m.joinDate ~= "" then
            return m.joinDate
        end
    end
    return ""
end

function GLDG:SetFamilyJoinDate(charName, dateStr)
    local clean = trim(dateStr)
    local now = time()
    forEachFamilyMember(charName, function(_, p)
        p.joinDate = clean ~= "" and clean or nil
        p.syncUpdatedAt = now
    end)
end

function GLDG:GetAnniversaryYears(p)
    local jd = self:GetEffectiveJoinDate(p)
    if not jd or jd == "" then return 0 end
    local y, m, d = jd:match("^(%d%d%d%d)%-(%d%d)%-(%d%d)$")
    if not y then return 0 end
    local cy, cm, cd = date("%Y"), date("%m"), date("%d")
    if m == cm and d == cd then
        local diff = (tonumber(cy) or 0) - (tonumber(y) or 0)
        if diff >= 1 then return diff end
    end
    return 0
end

------------------------------------------------------------
-- 2. Player Tags (synced across Main & Alts)
------------------------------------------------------------
GLDG.TAG_PRESETS = { "Tank", "Healer", "DPS", "Raidlead", "Crafter", "Officer", "AFK" }

local function normalizeTags(tagStr)
    local seen = {}
    local out = {}
    for token in tostring(tagStr or ""):gmatch("[^,;]+") do
        local t = trim(token)
        if t ~= "" then
            local lk = string.lower(t)
            if not seen[lk] then
                seen[lk] = true
                out[#out + 1] = t
            end
        end
    end
    return table.concat(out, ", ")
end

function GLDG:GetEffectiveTags(p)
    if type(p) ~= "table" then return "" end
    if p.tags and p.tags ~= "" then return p.tags end
    if p.alt and GLDG_DataChar and GLDG_DataChar[p.alt] then
        local m = GLDG_DataChar[p.alt]
        if m and m.tags and m.tags ~= "" then
            return m.tags
        end
    end
    return ""
end

function GLDG:SetFamilyTags(charName, tagStr)
    local norm = normalizeTags(tagStr)
    local now = time()
    forEachFamilyMember(charName, function(_, p)
        p.tags = norm ~= "" and norm or nil
        p.syncUpdatedAt = now
    end)
end

------------------------------------------------------------
-- 3. Guild Sync (AceComm-3.0) for Main/Alt, Alias, Tags, Notes
------------------------------------------------------------
function GLDG:IsGuildSyncEnabled()
    return not (self.db and self.db.profile and self.db.profile.guildSyncEnabled == false)
end

local function buildPlayerSyncPacket(charName, p)
    return {
        n = charName,
        a = (p.manualAlias and p.alias and p.alias ~= "") and p.alias or nil,
        m = p.main and true or nil,
        alt = (p.alt and p.alt ~= "") and p.alt or nil,
        note = (p.note and trim(p.note) ~= "") and trim(p.note) or nil,
        tags = (p.tags and p.tags ~= "") and p.tags or nil,
        jd = (p.joinDate and p.joinDate ~= "") and p.joinDate or nil,
        ts = tonumber(p.syncUpdatedAt) or time(),
    }
end

function GLDG:BroadcastPlayerSync(charName)
    if not self:IsGuildSyncEnabled() or not AceComm or not AceSerializer then return false end
    local gName = getGuildNameSafe()
    if not gName or not charName or not GLDG_DataChar or not GLDG_DataChar[charName] then
        return false
    end
    local pkt = {
        g = gName,
        t = "ONE",
        d = buildPlayerSyncPacket(charName, GLDG_DataChar[charName]),
    }
    local raw = AceSerializer:Serialize(pkt)
    if raw then
        AceComm:SendCommMessage(SYNC_PREFIX, raw, "GUILD", nil, "BULK")
        return true
    end
    return false
end

function GLDG:BroadcastFullSync()
    if not self:IsGuildSyncEnabled() or not AceComm or not AceSerializer then return 0 end
    local gName = getGuildNameSafe()
    if not gName or not GLDG_DataChar then return 0 end

    local now = GetTime and GetTime() or 0
    if (now - lastFullSync) < 10 then return 0 end
    lastFullSync = now

    local batch = {}
    for charName, p in pairs(GLDG_DataChar) do
        local hasData = type(p) == "table" and ((p.manualAlias and p.alias)
            or p.alt or p.main or p.tags or p.joinDate or (p.note and p.note ~= ""))
        if hasData then
            batch[#batch + 1] = buildPlayerSyncPacket(charName, p)
            if #batch >= 80 then break end
        end
    end
    if #batch == 0 then return 0 end

    local raw = AceSerializer:Serialize({ g = gName, t = "BATCH", d = batch })
    if raw then
        AceComm:SendCommMessage(SYNC_PREFIX, raw, "GUILD", nil, "BULK")
    end
    return #batch
end

local function applyIncomingPlayerPacket(item)
    if type(item) ~= "table" or type(item.n) ~= "string" or item.n == "" then return false end
    if not GLDG_DataChar then return false end
    local p = GLDG_DataChar[item.n]
    if type(p) ~= "table" then return false end

    local localTs = tonumber(p.syncUpdatedAt) or 0
    local remoteTs = tonumber(item.ts) or 0
    local changed = false

    -- Never overwrite newer local manual edits
    if item.a and (not p.manualAlias or not p.alias or p.alias == "" or remoteTs > localTs) then
        p.alias = item.a
        p.manualAlias = true
        changed = true
    end
    if item.tags and (not p.tags or p.tags == "" or remoteTs > localTs) then
        p.tags = normalizeTags(item.tags)
        changed = true
    end
    if item.jd and (not p.joinDate or p.joinDate == "" or remoteTs > localTs) then
        p.joinDate = item.jd
        changed = true
    end
    if item.note and (not p.note or p.note == "" or remoteTs > localTs) then
        p.note = item.note
        changed = true
    end
    if item.alt and (not p.alt or p.alt == "") and GLDG_DataChar[item.alt] then
        p.alt = item.alt
        p.main = nil
        changed = true
    elseif item.m and not p.alt and not p.main then
        p.main = true
        changed = true
    end

    if changed and remoteTs > localTs then
        p.syncUpdatedAt = remoteTs
    end
    return changed
end

------------------------------------------------------------
-- 4. Account-Aware Inactivity Checker (Main + all Alts)
------------------------------------------------------------
function GLDG:GetInactiveAccounts(minDays)
    local threshold = tonumber(minDays) or 30
    if not (IsInGuild and IsInGuild()) or not GetNumGuildMembers or not GetGuildRosterInfo then
        return {}
    end

    local num = GetNumGuildMembers() or 0
    local byAccount = {}

    for i = 1, num do
        local fullName, rankName, _, level, _, _, _, _, online = GetGuildRosterInfo(i)
        if fullName then
            local short = stripRealm(fullName)
            local lookupKey = (GLDG_DataChar and GLDG_DataChar[fullName] and fullName)
                or (GLDG_DataChar and GLDG_DataChar[short] and short)
                or fullName
            local rootKey = getFamilyRoot(lookupKey) or short
            local rootShort = stripRealm(rootKey)

            local days = 0
            if not online and GetGuildRosterLastOnline then
                local y, m, d = GetGuildRosterLastOnline(i)
                days = ((y or 0) * 365) + ((m or 0) * 30) + (d or 0)
            end

            local acc = byAccount[rootShort]
            if not acc then
                acc = {
                    mainName = rootShort,
                    minOfflineDays = online and 0 or days,
                    anyOnline = online and true or false,
                    charCount = 1,
                    rank = rankName or "",
                    level = level or 0,
                }
                byAccount[rootShort] = acc
            else
                acc.charCount = acc.charCount + 1
                if online then
                    acc.anyOnline = true
                    acc.minOfflineDays = 0
                elseif days < acc.minOfflineDays then
                    acc.minOfflineDays = days
                end
                if (level or 0) > (acc.level or 0) then
                    acc.level = level or 0
                end
            end
        end
    end

    local inactive = {}
    for _, acc in pairs(byAccount) do
        if not acc.anyOnline and acc.minOfflineDays >= threshold then
            inactive[#inactive + 1] = acc
        end
    end
    table.sort(inactive, function(a, b)
        if a.minOfflineDays ~= b.minOfflineDays then
            return a.minOfflineDays > b.minOfflineDays
        end
        return a.mainName < b.mainName
    end)
    return inactive
end

------------------------------------------------------------
-- 5. Modern Dark-Slate & Gold Login Digest Modal
------------------------------------------------------------
function GLDG:ShowLoginDigest(title, lines)
    local UIStyle = self.UIStyle
    if not digestFrame then
        local f = CreateFrame("Frame", "GuildGreetLoginDigestFrame", UIParent, "BackdropTemplate")
        f:SetSize(560, 400)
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
        tinsert(UISpecialFrames, "GuildGreetLoginDigestFrame")

        local titleFS = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        titleFS:SetPoint("TOPLEFT", 16, -14)
        titleFS:SetTextColor(1, 0.84, 0.35)
        f.titleFS = titleFS

        local closeX = CreateFrame("Button", nil, f, "UIPanelCloseButton")
        closeX:SetPoint("TOPRIGHT", -4, -4)
        closeX:SetScript("OnClick", function() f:Hide() end)

        local box = CreateFrame("Frame", nil, f, "BackdropTemplate")
        box:SetPoint("TOPLEFT", 14, -44)
        box:SetPoint("BOTTOMRIGHT", -14, 46)
        if UIStyle and UIStyle.ApplyBox then
            UIStyle:ApplyBox(box, UIStyle.Colors.bgPanel, UIStyle.Colors.borderSubtle)
        end

        local sf = CreateFrame("ScrollFrame", "GuildGreetDigestScroll", box, "UIPanelScrollFrameTemplate")
        sf:SetPoint("TOPLEFT", 8, -8)
        sf:SetPoint("BOTTOMRIGHT", -28, 8)
        f.scrollFrame = sf

        local sc = CreateFrame("Frame", nil, sf)
        sc:SetSize(490, 280)
        sf:SetScrollChild(sc)
        f.scrollChild = sc

        local bodyFS = sc:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        bodyFS:SetPoint("TOPLEFT", 4, -4)
        bodyFS:SetWidth(480)
        bodyFS:SetJustifyH("LEFT")
        bodyFS:SetJustifyV("TOP")
        bodyFS:SetSpacing(3)
        f.bodyFS = bodyFS

        local closeLabel = L["Close"] or CLOSE or "Close"
        local closeBtn
        if UIStyle and UIStyle.CreateButton then
            closeBtn = UIStyle:CreateButton(f, closeLabel, 100, 26, function() f:Hide() end, true)
        else
            closeBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
            closeBtn:SetSize(100, 26)
            closeBtn:SetText(closeLabel)
            closeBtn:SetScript("OnClick", function() f:Hide() end)
        end
        closeBtn:SetPoint("BOTTOMRIGHT", -14, 10)
        digestFrame = f
    end

    local displayLines = {}
    if type(lines) == "table" and #lines > 0 then
        for _, line in ipairs(lines) do
            displayLines[#displayLines + 1] = tostring(line)
        end
    else
        -- Gather guild anniversaries & offline summary automatically
        local annivCount = 0
        if GLDG_DataChar then
            for charName, p in pairs(GLDG_DataChar) do
                if type(p) == "table" and not p.alt then
                    local yrs = self:GetAnniversaryYears(p)
                    if yrs >= 1 then
                        annivCount = annivCount + 1
                        displayLines[#displayLines + 1] = string.format(
                            "|cffffd100★ %s|r — %d %s",
                            stripRealm(charName), yrs, (L["Years in Guild"] or "year(s) in guild!")
                        )
                    end
                end
            end
        end
        if GLDG.ChangesText and type(GLDG.ChangesText) == "table" and #GLDG.ChangesText > 0 then
            for _, ch in ipairs(GLDG.ChangesText) do
                displayLines[#displayLines + 1] = tostring(ch)
            end
        end
        if #displayLines == 0 and annivCount == 0 then
            displayLines[1] = L["No offline guild changes recorded since your last session."]
                or "No offline guild changes recorded since your last session."
        end
    end

    digestFrame.titleFS:SetText(title or (L["Guild Login Digest"] or "Guild Login Digest"))
    digestFrame.bodyFS:SetText(table.concat(displayLines, "\n"))
    local h = math.max(260, (digestFrame.bodyFS:GetStringHeight() or 260) + 20)
    digestFrame.scrollChild:SetHeight(h)
    digestFrame:Show()
end

-- Register AceComm listener on load
local syncInit = CreateFrame("Frame")
syncInit:RegisterEvent("PLAYER_LOGIN")
syncInit:SetScript("OnEvent", function()
    if AceComm then
        AceComm:RegisterComm(SYNC_PREFIX, function(prefix, message, distribution, sender)
            if prefix ~= SYNC_PREFIX or distribution ~= "GUILD" then return end
            if not GLDG:IsGuildSyncEnabled() or not AceSerializer then return end
            local me = stripRealm(UnitName and UnitName("player") or "")
            if stripRealm(sender or "") == me then return end

            local ok, pkt = AceSerializer:Deserialize(message)
            if not ok or type(pkt) ~= "table" then return end
            if pkt.g ~= getGuildNameSafe() then return end

            local updated = false
            if pkt.t == "ONE" then
                updated = applyIncomingPlayerPacket(pkt.d)
            elseif pkt.t == "BATCH" and type(pkt.d) == "table" then
                for _, item in ipairs(pkt.d) do
                    if applyIncomingPlayerPacket(item) then
                        updated = true
                    end
                end
            end
            if updated and GLDG.RefreshConfigUI then
                GLDG:RefreshConfigUI()
            end
        end)
    end
end)
