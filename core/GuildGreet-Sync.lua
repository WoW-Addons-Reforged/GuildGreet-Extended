------------------------------------------------------------
-- GuildGreet-Extended: Guild Sync (with Rank Permissions),
-- Player Tags, Join Dates, Birthdays, Promotion History,
-- Synced Ban List, Former Member / GUID Name-Change Archive,
-- Account Inactivity Checker, Unit Tooltip & Group Insight
------------------------------------------------------------

local GLDG = LibStub("AceAddon-3.0"):GetAddon("GuildGreet")
local L = LibStub("AceLocale-3.0"):GetLocale("GuildGreet", true) or {}
local AceComm = LibStub("AceComm-3.0", true)
local AceSerializer = LibStub("AceSerializer-3.0", true)

local SYNC_PREFIX = "GLDGSync1"
local lastFullSync = 0
local digestFrame = nil
local rosterSnapshot = {}
local rosterInitialized = false
local seenGroupAlerts = {}

local function isSecret(val)
    if val == nil then return false end
    if type(_G.issecretvalue) == "function" then
        local ok, res = pcall(_G.issecretvalue, val)
        if ok and res then return true end
    end
    return false
end

local function safeStr(val)
    if val == nil or isSecret(val) or type(val) ~= "string" then return nil end
    return val
end

local function stripRealm(name)
    name = safeStr(name)
    if not name then return "" end
    return (name:gsub("%-.+$", ""))
end

local function trim(s)
    if strtrim then return strtrim(tostring(s or "")) end
    return (tostring(s or ""):match("^%s*(.-)%s*$")) or ""
end

local function getGuildNameSafe()
    if IsInGuild and not IsInGuild() then return nil end
    local g = GetGuildInfo and safeStr(GetGuildInfo("player"))
    if g and g ~= "" then return g end
    return nil
end

local function getGuildMetaDB()
    local gName = getGuildNameSafe()
    if not gName or not GLDG.db or not GLDG.db.realm then return nil, nil end
    GLDG.db.realm.guildMeta = GLDG.db.realm.guildMeta or {}
    GLDG.db.realm.guildMeta[gName] = GLDG.db.realm.guildMeta[gName] or {}
    local meta = GLDG.db.realm.guildMeta[gName]
    meta.bans = meta.bans or {}
    meta.former = meta.former or {}
    return meta, gName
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

local function findDataChar(nameOrShort)
    if not GLDG_DataChar or not nameOrShort or nameOrShort == "" then return nil, nil end
    if GLDG_DataChar[nameOrShort] then return nameOrShort, GLDG_DataChar[nameOrShort] end
    local short = stripRealm(nameOrShort)
    if GLDG_DataChar[short] then return short, GLDG_DataChar[short] end
    local lk = string.lower(short)
    for k, p in pairs(GLDG_DataChar) do
        if type(p) == "table" and string.lower(stripRealm(k)) == lk then
            return k, p
        end
    end
    return nil, nil
end

------------------------------------------------------------
-- 1. Join Dates, Birthdays & Promotion History
------------------------------------------------------------
local function toEuropeanDate(str)
    str = trim(str)
    local y, m, d = str:match("^(%d%d%d%d)%-(%d%d)%-(%d%d)$")
    if y and m and d then
        return string.format("%s.%s.%s", d, m, y)
    end
    return str
end

function GLDG:EnsureJoinDate(p)
    if type(p) ~= "table" then return nil end
    if not p.joinDate or p.joinDate == "" then
        p.joinDate = date("%d.%m.%Y")
    else
        p.joinDate = toEuropeanDate(p.joinDate)
    end
    return p.joinDate
end

function GLDG:GetEffectiveJoinDate(p)
    if type(p) ~= "table" then return "" end
    if p.joinDate and p.joinDate ~= "" then return toEuropeanDate(p.joinDate) end
    if p.alt and GLDG_DataChar and GLDG_DataChar[p.alt] then
        local m = GLDG_DataChar[p.alt]
        if m and m.joinDate and m.joinDate ~= "" then
            return toEuropeanDate(m.joinDate)
        end
    end
    return ""
end

function GLDG:SetFamilyJoinDate(charName, dateStr)
    local clean = toEuropeanDate(dateStr)
    local now = time()
    forEachFamilyMember(charName, function(_, p)
        p.joinDate = clean ~= "" and clean or nil
        p.syncUpdatedAt = now
    end)
end

function GLDG:GetAnniversaryYears(p)
    local jd = self:GetEffectiveJoinDate(p)
    if not jd or jd == "" then return 0 end
    local d, m, y = jd:match("^(%d%d)%.(%d%d)%.(%d%d%d%d)$")
    if not y then
        y, m, d = jd:match("^(%d%d%d%d)%-(%d%d)%-(%d%d)$")
    end
    if not y then return 0 end
    local cy, cm, cd = date("%Y"), date("%m"), date("%d")
    if m == cm and d == cd then
        local diff = (tonumber(cy) or 0) - (tonumber(y) or 0)
        if diff >= 1 then return diff end
    end
    return 0
end

function GLDG:GetEffectiveBirthday(p)
    if type(p) ~= "table" then return "" end
    if p.birthday and p.birthday ~= "" then return p.birthday end
    if p.alt and GLDG_DataChar and GLDG_DataChar[p.alt] then
        local m = GLDG_DataChar[p.alt]
        if m and m.birthday and m.birthday ~= "" then
            return m.birthday
        end
    end
    return ""
end

function GLDG:SetFamilyBirthday(charName, mmdd)
    local clean = trim(mmdd)
    local now = time()
    forEachFamilyMember(charName, function(_, p)
        p.birthday = clean ~= "" and clean or nil
        p.syncUpdatedAt = now
    end)
end

function GLDG:IsBirthdayToday(p)
    local bd = self:GetEffectiveBirthday(p)
    if not bd or bd == "" then return false end
    local todayMD = date("%m-%d")
    local todayDM = date("%d.%m")
    return bd == todayMD or bd == todayDM
end

function GLDG:RecordPromotion(charName, oldRank, newRank)
    local _, p = findDataChar(charName)
    if not p then return end
    p.promotionHistory = p.promotionHistory or {}
    table.insert(p.promotionHistory, 1, {
        date = date("%d.%m.%Y"),
        from = tostring(oldRank or "?"),
        to = tostring(newRank or "?"),
    })
    while #p.promotionHistory > 10 do
        table.remove(p.promotionHistory)
    end
end

function GLDG:GetLastPromotionText(p)
    if type(p) ~= "table" or type(p.promotionHistory) ~= "table" or #p.promotionHistory == 0 then
        return ""
    end
    local last = p.promotionHistory[1]
    return string.format("%s: %s -> %s", last.date or "?", last.from or "?", last.to or "?")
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

function GLDG:GetEffectiveTagList(p)
    local raw = self:GetEffectiveTags(p)
    local out = {}
    for token in tostring(raw or ""):gmatch("[^,;]+") do
        local t = trim(token)
        if t ~= "" then out[#out + 1] = t end
    end
    return out
end

function GLDG:SetFamilyTags(charName, tagStr)
    local norm = normalizeTags(tagStr)
    local now = time()
    forEachFamilyMember(charName, function(_, p)
        p.tags = norm ~= "" and norm or nil
        p.syncUpdatedAt = now
    end)
end

function GLDG:AddFamilyTag(charName, tag)
    local clean = trim(tag):gsub("[,;]", "")
    if clean == "" then return false end
    local _, p = findDataChar(charName)
    if not p then return false end
    local list = self:GetEffectiveTagList(p)
    local lk = string.lower(clean)
    for _, existing in ipairs(list) do
        if string.lower(existing) == lk then
            return false
        end
    end
    list[#list + 1] = clean
    self:SetFamilyTags(charName, table.concat(list, ", "))
    self:BroadcastPlayerSync(charName)
    return true
end

function GLDG:RemoveFamilyTag(charName, tag)
    local lk = string.lower(trim(tag))
    local _, p = findDataChar(charName)
    if not p then return false end
    local list = self:GetEffectiveTagList(p)
    local kept = {}
    for _, existing in ipairs(list) do
        if string.lower(existing) ~= lk then
            kept[#kept + 1] = existing
        end
    end
    self:SetFamilyTags(charName, table.concat(kept, ", "))
    self:BroadcastPlayerSync(charName)
    return true
end

------------------------------------------------------------
-- 3. Guild Sync (AceComm-3.0) with Rank Permissions
------------------------------------------------------------
function GLDG:IsGuildSyncEnabled()
    return not (self.db and self.db.profile and self.db.profile.guildSyncEnabled == false)
end

function GLDG:GetSyncMaxRank()
    if self.db and self.db.profile and self.db.profile.guildSyncMaxRank ~= nil then
        return tonumber(self.db.profile.guildSyncMaxRank) or 9
    end
    return 9 -- all ranks by default
end

local function isSenderRankAllowed(senderShort)
    local maxRank = GLDG:GetSyncMaxRank()
    if maxRank >= 9 then return true end
    if not GetNumGuildMembers or not GetGuildRosterInfo then return true end
    local lk = string.lower(senderShort or "")
    local n = GetNumGuildMembers() or 0
    for i = 1, n do
        local fullName, _, rankIndex = GetGuildRosterInfo(i)
        if fullName and string.lower(stripRealm(fullName)) == lk then
            return (tonumber(rankIndex) or 99) <= maxRank
        end
    end
    return false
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
        bd = (p.birthday and p.birthday ~= "") and p.birthday or nil,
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
            or p.alt or p.main or p.tags or p.joinDate or p.birthday or (p.note and p.note ~= ""))
        if hasData then
            batch[#batch + 1] = buildPlayerSyncPacket(charName, p)
            if #batch >= 80 then break end
        end
    end
    if #batch > 0 then
        local raw = AceSerializer:Serialize({ g = gName, t = "BATCH", d = batch })
        if raw then
            AceComm:SendCommMessage(SYNC_PREFIX, raw, "GUILD", nil, "BULK")
        end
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
    if item.bd and (not p.birthday or p.birthday == "" or remoteTs > localTs) then
        p.birthday = item.bd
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
-- 4. Synced Guild Ban List & Rejoin Alert
------------------------------------------------------------
function GLDG:AddGuildBan(playerName, reason, guid)
    local meta, gName = getGuildMetaDB()
    if not meta then return false end
    local clean = stripRealm(trim(playerName))
    if clean == "" then return false end
    local key = string.lower(clean)
    local entry = {
        key = key,
        name = clean,
        guid = guid or "",
        reason = trim(reason or ""),
        bannedBy = stripRealm(UnitName and UnitName("player") or ""),
        date = date("%d.%m.%Y"),
        ts = time(),
    }
    meta.bans[key] = entry
    if self:IsGuildSyncEnabled() and AceComm and AceSerializer then
        local raw = AceSerializer:Serialize({ g = gName, t = "BAN_SET", d = entry })
        if raw then AceComm:SendCommMessage(SYNC_PREFIX, raw, "GUILD", nil, "BULK") end
    end
    return true
end

function GLDG:RemoveGuildBan(playerName)
    local meta, gName = getGuildMetaDB()
    if not meta then return false end
    local key = string.lower(stripRealm(trim(playerName)))
    if not meta.bans[key] then return false end
    meta.bans[key] = nil
    if self:IsGuildSyncEnabled() and AceComm and AceSerializer then
        local raw = AceSerializer:Serialize({ g = gName, t = "BAN_DEL", d = { key = key } })
        if raw then AceComm:SendCommMessage(SYNC_PREFIX, raw, "GUILD", nil, "BULK") end
    end
    return true
end

function GLDG:GetBanEntry(playerName, guid)
    local meta = getGuildMetaDB()
    if not meta then return nil end
    local short = stripRealm(playerName or "")
    local key = string.lower(short)
    if key ~= "" and meta.bans[key] then
        return meta.bans[key]
    end
    -- Also check linked Main if player is a known Alt
    local fullKey, p = findDataChar(playerName)
    if p and p.alt and p.alt ~= "" then
        local mainKey = string.lower(stripRealm(p.alt))
        if meta.bans[mainKey] then return meta.bans[mainKey] end
    end
    if fullKey and guid and guid ~= "" then
        for _, b in pairs(meta.bans) do
            if b.guid and b.guid ~= "" and b.guid == guid then
                return b
            end
        end
    end
    return nil
end

function GLDG:GetBanList()
    local meta = getGuildMetaDB()
    if not meta then return {} end
    local list = {}
    for _, b in pairs(meta.bans) do
        list[#list + 1] = b
    end
    table.sort(list, function(a, b) return (a.ts or 0) > (b.ts or 0) end)
    return list
end

------------------------------------------------------------
-- 5. Former Members Archive & GUID Name-Change Detection
------------------------------------------------------------
function GLDG:GetFormerMember(playerName, guid)
    local meta = getGuildMetaDB()
    if not meta then return nil end
    if guid and guid ~= "" then
        for _, f in pairs(meta.former) do
            if f.guid and f.guid == guid then
                return f
            end
        end
    end
    local key = string.lower(stripRealm(playerName or ""))
    if key ~= "" and meta.former[key] then
        return meta.former[key]
    end
    return nil
end

function GLDG:GetFormerMembersList()
    local meta = getGuildMetaDB()
    if not meta then return {} end
    local list = {}
    for _, f in pairs(meta.former) do
        list[#list + 1] = f
    end
    table.sort(list, function(a, b) return (a.leftTs or 0) > (b.leftTs or 0) end)
    return list
end

local function alertChat(msg)
    if DEFAULT_CHAT_FRAME then
        DEFAULT_CHAT_FRAME:AddMessage("|cffd9b54a[GuildGreet]|r " .. msg)
    end
end

local function scanRosterHistory()
    if not (IsInGuild and IsInGuild()) or not GetNumGuildMembers or not GetGuildRosterInfo then
        return
    end
    local num = GetNumGuildMembers() or 0
    if num <= 0 then return end
    local meta = getGuildMetaDB()
    if not meta then return end

    local current = {}
    for i = 1, num do
        local fullName, rankName, _, level, _, _, _, _, _, _, _, _, _, _, _, _, guid = GetGuildRosterInfo(i)
        if fullName then
            local short = stripRealm(fullName)
            local cleanGuid = safeStr(guid) or ""
            if short ~= "" then
                current[short] = {
                    name = short,
                    fullName = fullName,
                    rank = rankName or "",
                    level = level or 0,
                    guid = cleanGuid,
                }
                local _, p = findDataChar(fullName)
                if p then
                    GLDG:EnsureJoinDate(p)
                    if cleanGuid ~= "" then p.guid = cleanGuid end
                end

                local prev = rosterSnapshot[short]
                if rosterInitialized then
                    if not prev then
                        -- New or rejoining member: check Ban List & GUID Name-Change
                        local ban = GLDG:GetBanEntry(short, cleanGuid)
                        if ban then
                            alertChat(string.format(
                                "|cffff4444%s|r",
                                string.format(L["BAN ALERT: %s rejoined the guild! Reason: %s"]
                                    or "BAN ALERT: %s rejoined the guild! Reason: %s", short, ban.reason or "-")
                            ))
                            if PlaySound and SOUNDKIT and SOUNDKIT.RAID_WARNING then
                                pcall(PlaySound, SOUNDKIT.RAID_WARNING)
                            end
                        end
                        local former = GLDG:GetFormerMember(short, cleanGuid)
                        if former then
                            if former.name and string.lower(former.name) ~= string.lower(short) then
                                alertChat(string.format(
                                    "|cffffd100%s|r",
                                    string.format(L["NAME CHANGE: %s was previously %s (left %s)."]
                                        or "NAME CHANGE: %s was previously %s (left %s).",
                                        short, former.name, former.leftDate or "?")
                                ))
                            else
                                alertChat(string.format(
                                    "|cff60a5fa%s|r",
                                    string.format(L["REJOIN: %s returned to the guild (previously left %s)."]
                                        or "REJOIN: %s returned to the guild (previously left %s).",
                                        short, former.leftDate or "?")
                                ))
                            end
                        end
                    elseif prev.rank ~= (rankName or "") and rankName then
                        GLDG:RecordPromotion(fullName, prev.rank, rankName)
                    end
                end
            end
        end
    end

    -- Archive members who left since last snapshot
    if rosterInitialized then
        for short, prev in pairs(rosterSnapshot) do
            if not current[short] then
                meta.former[string.lower(short)] = {
                    name = short,
                    guid = prev.guid or "",
                    lastRank = prev.rank or "",
                    level = prev.level or 0,
                    leftDate = date("%d.%m.%Y"),
                    leftTs = time(),
                }
            end
        end
    end

    rosterSnapshot = current
    rosterInitialized = true
end

------------------------------------------------------------
-- 6. Account-Aware Inactivity Checker (Main + all Alts)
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
-- 7. Enhanced Unit Tooltip (GameTooltip / TooltipDataProcessor)
------------------------------------------------------------
local function enhanceTooltipForUnit(tooltip)
    if not tooltip or not (GLDG.db and GLDG.db.profile and GLDG.db.profile.enhanceUnitTooltip ~= false) then
        return
    end
    if not tooltip.GetUnit then return end
    local _, unit = tooltip:GetUnit()
    if not unit or isSecret(unit) then return end
    if not (UnitIsPlayer and UnitIsPlayer(unit)) then return end

    local uName = UnitName and safeStr(UnitName(unit))
    if not uName or uName == "" then return end
    local short = stripRealm(uName)
    local uGuid = UnitGUID and safeStr(UnitGUID(unit)) or ""

    local ban = GLDG:GetBanEntry(short, uGuid)
    if ban then
        tooltip:AddLine(
            string.format("|cffff4444[GuildGreet BAN]|r %s (%s)", ban.reason or "-", ban.date or ""),
            1, 0.3, 0.3
        )
    end

    local _, p = findDataChar(short)
    if p then
        local alias = (p.manualAlias and p.alias and p.alias ~= "") and p.alias or nil
        if not alias and p.alt and GLDG_DataChar[p.alt] and GLDG_DataChar[p.alt].manualAlias then
            alias = GLDG_DataChar[p.alt].alias
        end
        local mainStr = (p.alt and p.alt ~= "") and stripRealm(p.alt) or nil
        local tags = GLDG:GetEffectiveTags(p)
        local jd = GLDG:GetEffectiveJoinDate(p)
        local note = (p.note and trim(p.note) ~= "") and trim(p.note) or nil

        if alias or mainStr then
            local parts = {}
            if alias then parts[#parts + 1] = alias end
            if mainStr then parts[#parts + 1] = "Main: " .. mainStr end
            tooltip:AddDoubleLine(
                "|cffd9b54aGuildGreet:|r", table.concat(parts, " • "),
                1, 0.84, 0.35, 0.92, 0.94, 0.98
            )
        end
        if tags ~= "" then
            tooltip:AddDoubleLine("|cff94a3b8Tags:|r", tags, 0.6, 0.65, 0.75, 0.45, 0.88, 1.0)
        end
        if jd ~= "" then
            tooltip:AddDoubleLine(
                "|cff94a3b8" .. (L["Join Date"] or "Joined") .. ":|r", jd,
                0.6, 0.65, 0.75, 0.8, 0.85, 0.9
            )
        end
        if note then
            tooltip:AddDoubleLine(
                "|cff94a3b8" .. (L["Note"] or "Note") .. ":|r", note,
                0.6, 0.65, 0.75, 0.95, 0.9, 0.75
            )
        end
    else
        local former = GLDG:GetFormerMember(short, uGuid)
        if former then
            tooltip:AddLine(
                string.format("|cff60a5fa[Ex-Guild]|r %s (%s)", former.lastRank or "", former.leftDate or ""),
                0.5, 0.75, 1.0
            )
        end
    end
end

------------------------------------------------------------
-- 8. Party / Raid Group Insight (Former & Banned Members)
------------------------------------------------------------
local function checkGroupMembers()
    if GLDG.db and GLDG.db.profile and GLDG.db.profile.groupInsightAlerts == false then return end
    local inRaid = IsInRaid and IsInRaid()
    local inGroup = IsInGroup and IsInGroup()
    if not inRaid and not inGroup then
        wipe(seenGroupAlerts)
        return
    end
    local num = GetNumGroupMembers and GetNumGroupMembers() or 0
    local me = stripRealm(UnitName and UnitName("player") or "")
    local prefix = inRaid and "raid" or "party"
    local limit = inRaid and num or math.max(0, num - 1)

    for i = 1, limit do
        local unit = prefix .. i
        if UnitExists and UnitExists(unit) then
            local name = stripRealm(UnitName and UnitName(unit) or "")
            local guid = UnitGUID and safeStr(UnitGUID(unit)) or ""
            if name ~= "" and name ~= me and not seenGroupAlerts[name] then
                local ban = GLDG:GetBanEntry(name, guid)
                if ban then
                    seenGroupAlerts[name] = true
                    alertChat(string.format(
                        "|cffff4444%s|r",
                        string.format(L["GROUP BAN ALERT: %s is on your guild ban list (%s)!"]
                            or "GROUP BAN ALERT: %s is on your guild ban list (%s)!", name, ban.reason or "-")
                    ))
                else
                    local former = GLDG:GetFormerMember(name, guid)
                    if former then
                        seenGroupAlerts[name] = true
                        alertChat(string.format(
                            "|cff60a5fa%s|r",
                            string.format(L["GROUP INFO: %s is a former guild member (left %s)."]
                                or "GROUP INFO: %s is a former guild member (left %s).", name, former.leftDate or "?")
                        ))
                    end
                end
            end
        end
    end
end

------------------------------------------------------------
-- 9. Modern Dark-Slate & Gold Login Digest Modal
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
        if GLDG_DataChar then
            for charName, p in pairs(GLDG_DataChar) do
                if type(p) == "table" and not p.alt then
                    local yrs = self:GetAnniversaryYears(p)
                    if yrs >= 1 then
                        displayLines[#displayLines + 1] = string.format(
                            "|cffffd100★ %s|r — %d %s",
                            stripRealm(charName), yrs, (L["Years in Guild"] or "year(s) in guild!")
                        )
                    end
                    if self:IsBirthdayToday(p) then
                        displayLines[#displayLines + 1] = string.format(
                            "|cff4ade80★ %s|r — %s",
                            stripRealm(charName), (L["Happy Birthday!"] or "Happy Birthday!")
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
        if #displayLines == 0 then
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

------------------------------------------------------------
-- Event & Tooltip Bootstrap
------------------------------------------------------------
local syncInit = CreateFrame("Frame")
syncInit:RegisterEvent("PLAYER_LOGIN")
syncInit:RegisterEvent("GUILD_ROSTER_UPDATE")
syncInit:RegisterEvent("GROUP_ROSTER_UPDATE")
syncInit:SetScript("OnEvent", function(_, event)
    if event == "GUILD_ROSTER_UPDATE" then
        scanRosterHistory()
        return
    elseif event == "GROUP_ROSTER_UPDATE" then
        checkGroupMembers()
        return
    end

    -- Hook Unit Tooltip (Retail TooltipDataProcessor + Classic/Forever OnTooltipSetUnit)
    if _G.TooltipDataProcessor and _G.Enum and _G.Enum.TooltipDataType and _G.Enum.TooltipDataType.Unit then
        _G.TooltipDataProcessor.AddTooltipPostCall(_G.Enum.TooltipDataType.Unit, function(tooltip)
            if tooltip == GameTooltip then
                pcall(enhanceTooltipForUnit, tooltip)
            end
        end)
    elseif GameTooltip and GameTooltip.HookScript then
        GameTooltip:HookScript("OnTooltipSetUnit", function(tooltip)
            pcall(enhanceTooltipForUnit, tooltip)
        end)
    end

    if AceComm then
        AceComm:RegisterComm(SYNC_PREFIX, function(prefix, message, distribution, sender)
            if prefix ~= SYNC_PREFIX or distribution ~= "GUILD" then return end
            if not GLDG:IsGuildSyncEnabled() or not AceSerializer then return end
            local senderShort = stripRealm(sender or "")
            local me = stripRealm(UnitName and UnitName("player") or "")
            if senderShort == "" or senderShort == me then return end
            if not isSenderRankAllowed(senderShort) then return end

            local ok, pkt = AceSerializer:Deserialize(message)
            if not ok or type(pkt) ~= "table" then return end
            if pkt.g ~= getGuildNameSafe() then return end

            local updated = false
            if pkt.t == "ONE" then
                updated = applyIncomingPlayerPacket(pkt.d)
            elseif pkt.t == "BATCH" and type(pkt.d) == "table" then
                for _, item in ipairs(pkt.d) do
                    if applyIncomingPlayerPacket(item) then updated = true end
                end
            elseif pkt.t == "BAN_SET" and type(pkt.d) == "table" and pkt.d.key then
                local meta = getGuildMetaDB()
                if meta then meta.bans[pkt.d.key] = pkt.d; updated = true end
            elseif pkt.t == "BAN_DEL" and type(pkt.d) == "table" and pkt.d.key then
                local meta = getGuildMetaDB()
                if meta then meta.bans[pkt.d.key] = nil; updated = true end
            end
            if updated and GLDG.RefreshConfigUI then
                GLDG:RefreshConfigUI()
            end
        end)
    end
end)
