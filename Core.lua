local ADDON_NAME, NS = ...

NS.ADDON_NAME = ADDON_NAME
NS.VERSION = "1.0.6"
NS.PREFIX = "DDDR"
NS.DISCORD_URL = "https://discord.gg/8AV8AXJhzJ"
NS.CURSEFORGE_URL = "https://www.curseforge.com/wow/addons/devils-den-death-roller"

--------------------------------------------------------------------------------
-- Defaults (clean-slate: all optional/custom features OFF by default)
--------------------------------------------------------------------------------
NS.DB_DEFAULTS = {
    point = nil,
    minimapAngle = 215,
    showMinimapButton = true,
    defaultWager = 10,
    defaultCap = 1000,
    groupMode = "LAST_STANDING", -- "LAST_STANDING", "LOSER_PAYS_ALL", or "ELIMINATION"
    groupChannel = "PARTY",      -- "PARTY" or "RAID" (auto-detected live)
    -- Opt-in features (all OFF by default)
    announceChat = false,
    autoDetectChat = false,
    soundEffects = false,
    turnTimerEnabled = false,
    turnTimerSeconds = 45,
    autoHideInCombat = false,
    blockAllInvites = false,
    leaderAssistOnly = false,
    -- Blacklist ([normName] = "First Last")
    blacklist = {},
    -- Ledger
    ledger = {},
    stats = {
        wins = 0,
        losses = 0,
        netGold = 0,
        biggestWin = 0,
        biggestLoss = 0,
    },
}

NS.CHAR_DEFAULTS = {
    lastWager = nil,
    lastCap = nil,
}

-- Session-only leaderboard/stats (resets on reload/relog)
NS.session = {
    wins = 0,
    losses = 0,
    netGold = 0,
    games = 0,
    byPlayer = {}, -- [normName] = { name, wins, losses, netGold }
}

--------------------------------------------------------------------------------
-- WoW: Forever (1.60.1 / 12.0) Secret-Value & Messaging Safety Guards
--------------------------------------------------------------------------------
function NS.IsSecret(val)
    if type(issecretvalue) == "function" then
        local ok, res = pcall(issecretvalue, val)
        if ok and res then return true end
    end
    return false
end

function NS.SafeString(val)
    if val == nil or NS.IsSecret(val) then return nil end
    local ok, s = pcall(tostring, val)
    if not ok or NS.IsSecret(s) then return nil end
    return s
end

function NS.IsChatLocked()
    if C_ChatInfo and type(C_ChatInfo.InChatMessagingLockdown) == "function" then
        local ok, locked = pcall(C_ChatInfo.InChatMessagingLockdown)
        if ok and not NS.IsSecret(locked) and locked then return true end
    end
    return false
end

function NS.SafeUnitIsPlayer(unit)
    if not unit or not UnitExists(unit) then return false end
    local ok, res = pcall(UnitIsPlayer, unit)
    if ok and not NS.IsSecret(res) and res then return true end
    return false
end

function NS.SafeUnitIsUnit(a, b)
    if not a or not b then return false end
    local ok, res = pcall(UnitIsUnit, a, b)
    if ok and not NS.IsSecret(res) and res then return true end
    return false
end

function NS.SafeUnitClass(unit)
    if not unit or not UnitExists(unit) then return nil end
    local ok, _, cls = pcall(UnitClass, unit)
    if ok then return NS.SafeString(cls) end
    return nil
end

function NS.SafeCheckInteractDistance(unit, distIndex)
    if not unit or not UnitExists(unit) or type(CheckInteractDistance) ~= "function" then
        return false
    end
    local ok, res = pcall(CheckInteractDistance, unit, distIndex or 2)
    if ok and not NS.IsSecret(res) and res then
        return true
    end
    return false
end

function NS.IsInInstanceGroup()
    if LE_PARTY_CATEGORY_INSTANCE and type(IsInGroup) == "function" then
        local ok, res = pcall(IsInGroup, LE_PARTY_CATEGORY_INSTANCE)
        if ok and res then return true end
    end
    return false
end

-- Safe chat sender: WHISPER, INSTANCE_CHAT, PARTY, RAID, or GUILD (never automated SAY/YELL)
function NS.SafeSendChat(msg, chatType, target)
    if not msg or msg == "" then return false end
    if NS.IsChatLocked() then
        local now = GetTime()
        if not NS._lastLockWarn or (now - NS._lastLockWarn) > 8 then
            NS._lastLockWarn = now
            NS.Print("Chat messaging is temporarily locked during boss encounters — try again after the fight.")
        end
        return false
    end

    chatType = chatType or NS.GetBestGroupChannel() or "PARTY"
    -- Auto-route PARTY/RAID to INSTANCE_CHAT when inside an LFG/dungeon instance group
    if (chatType == "PARTY" or chatType == "RAID") and NS.IsInInstanceGroup() then
        chatType = "INSTANCE_CHAT"
    end

    if chatType ~= "WHISPER" and chatType ~= "INSTANCE_CHAT" and chatType ~= "PARTY" and chatType ~= "RAID" and chatType ~= "GUILD" then
        return false
    end

    if chatType == "INSTANCE_CHAT" and not NS.IsInInstanceGroup() then
        if IsInRaid() then chatType = "RAID"
        elseif IsInGroup() then chatType = "PARTY"
        else return false end
    end
    if chatType == "PARTY" and not IsInGroup() then return false end
    if chatType == "RAID" and not IsInRaid() then return false end
    if chatType == "GUILD" and not IsInGuild() then return false end
    if chatType == "WHISPER" and (not target or target == "") then return false end

    local sendFn = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
    if type(sendFn) ~= "function" then return false end

    local ok = pcall(sendFn, msg, chatType, nil, target)
    return ok
end

function NS.GetActiveGroupOnlyChannel()
    if NS.IsInInstanceGroup() then return "INSTANCE_CHAT" end
    if IsInRaid() then return "RAID" end
    if IsInGroup() then return "PARTY" end
    return nil
end

function NS.GetBestGroupChannel()
    local grp = NS.GetActiveGroupOnlyChannel()
    if grp then return grp end
    if IsInGuild() then return "GUILD" end
    return nil
end

function NS.Print(msg)
    DEFAULT_CHAT_FRAME:AddMessage("|cFFFFD100[Devils Den Death Roller]|r " .. tostring(msg))
end

--------------------------------------------------------------------------------
-- Combat-Safe Read-Only Debug Log & Discord Bug Report Builder
--------------------------------------------------------------------------------
NS.debugLog = {}

function NS.LogDebug(tag, msg)
    local ts = (type(date) == "function" and date("%H:%M:%S")) or "00:00:00"
    local cFlag = (InCombatLockdown and InCombatLockdown()) and " [COMBAT]" or ""
    local line = string.format("[%s]%s [%s] %s", ts, cFlag, tostring(tag or "INFO"), tostring(msg or ""))
    table.insert(NS.debugLog, line)
    while #NS.debugLog > 150 do
        table.remove(NS.debugLog, 1)
    end
    if NS.UI and NS.UI.debugPopup and NS.UI.debugPopup:IsShown() and NS.UI.RefreshDebugLogPopup then
        NS.UI:RefreshDebugLogPopup()
    end
end

function NS.ClearDebugLog()
    NS.debugLog = {}
    if NS.UI and NS.UI.RefreshDebugLogPopup then
        NS.UI:RefreshDebugLogPopup()
    end
end

function NS.BuildBugReportText()
    local ver, build, _, toc = "?", "?", "?", "?"
    if type(GetBuildInfo) == "function" then
        local ok, v, b, d, t = pcall(GetBuildInfo)
        if ok then
            ver = NS.SafeString(v) or "?"
            build = NS.SafeString(b) or "?"
            toc = NS.SafeString(t) or "?"
        end
    end
    local loc = (type(GetLocale) == "function" and GetLocale()) or "enUS"
    local grp = NS.GetActiveGroupOnlyChannel() or "SOLO"
    local inCombat = (InCombatLockdown and InCombatLockdown()) and "YES" or "NO"
    local s = (NS.Engine and NS.Engine.state) or {}
    local db = NS.db or {}

    local lines = {
        "=== Devils Den Death Roller Bug Report ===",
        string.format("Addon: v%s | Client: %s (build %s, toc %s) | Locale: %s", NS.VERSION, ver, build, toc, loc),
        string.format("Player: %s (%s) | Group: %s | InCombat: %s", NS.GetPlayerName(), NS.GetPlayerClass(), grp, inCombat),
        string.format("State: phase=%s mode=%s sync=%s tab=%s dropIn=%s bo3=%s",
            tostring(s.phase), tostring(s.activeMode or s.tab), tostring(s.syncMode), tostring(s.tab),
            tostring(s.dropInListening and true or false), tostring(s.bestOf3 and true or false)),
        string.format("Match: opp=%s wager=%s item=%s cap=%s/%s turn=%s rolls=%s",
            tostring(s.opponent or "none"), tostring(s.wager), tostring(s.wagerItem or "none"),
            tostring(s.currentCap), tostring(s.startCap), tostring(s.currentTurn or "none"), tostring(s.rollCount or 0)),
        string.format("Settings: announce=%s autoDetect=%s sounds=%s timer=%s autoHideCombat=%s minimap=%s",
            tostring(db.announceChat and true or false), tostring(db.autoDetectChat and true or false),
            tostring(db.soundEffects and true or false), tostring(db.turnTimerEnabled and true or false),
            tostring(db.autoHideInCombat and true or false), tostring(db.showMinimapButton and true or false)),
        "",
        "--- Recent Debug Events (last 20) ---",
    }
    local total = #NS.debugLog
    if total == 0 then
        lines[#lines + 1] = "(No debug events logged yet this session)"
    else
        local startIdx = math.max(1, total - 19)
        for i = startIdx, total do
            lines[#lines + 1] = NS.debugLog[i]
        end
    end
    lines[#lines + 1] = ""
    lines[#lines + 1] = "Describe what happened:"
    lines[#lines + 1] = "(paste this report in Discord: " .. NS.DISCORD_URL .. ")"
    return table.concat(lines, "\n")
end

function NS.PlaySoundSafe(soundKitID)
    if not NS.db or not NS.db.soundEffects then return end
    if type(PlaySound) == "function" and soundKitID then
        pcall(PlaySound, soundKitID, "Master")
    end
end

--------------------------------------------------------------------------------
-- Multi-word WoW: Forever Name Utilities ("First Last", "First Last-Realm")
--------------------------------------------------------------------------------
function NS.StripRealm(name)
    local s = NS.SafeString(name)
    if not s then return nil end
    s = s:match("^%s*(.-)%s*$")
    if s == "" then return nil end
    local base = s:match("^([^%-]+)%-.+$") or s
    return base:match("^%s*(.-)%s*$")
end

function NS.NormalizeName(name)
    local base = NS.StripRealm(name)
    if not base then return "" end
    return base:lower()
end

function NS.SamePlayer(a, b)
    local na = NS.NormalizeName(a)
    local nb = NS.NormalizeName(b)
    return na ~= "" and na == nb
end

function NS.GetUnitFullNames(unit)
    if not unit or not UnitExists(unit) then return nil, nil end
    local bestDisplay, bestWhisper
    local unk = _G.UNKNOWNOBJECT or "Unknown"

    if type(GetUnitName) == "function" then
        local ok, gFull = pcall(GetUnitName, unit, true)
        if ok then
            local s = NS.SafeString(gFull)
            if s then
                s = s:gsub("%s*%(%*%)$", ""):match("^%s*(.-)%s*$")
                if s ~= "" and s ~= unk then
                    bestWhisper = s
                    bestDisplay = NS.StripRealm(s)
                end
            end
        end
    end

    if type(UnitFullName) == "function" then
        local ok, n, r = pcall(UnitFullName, unit)
        if ok then
            local sn = NS.SafeString(n)
            local sr = NS.SafeString(r)
            if sn and sn ~= "" and sn ~= unk then
                if not bestDisplay or #sn > #bestDisplay then
                    bestDisplay = NS.StripRealm(sn)
                    bestWhisper = (sr and sr ~= "") and (bestDisplay .. "-" .. sr) or bestDisplay
                end
            end
        end
    end

    local okU, uName, uRealm = pcall(UnitName, unit)
    if okU then
        local sn = NS.SafeString(uName)
        local sr = NS.SafeString(uRealm)
        if sn and sn ~= "" and sn ~= unk then
            if not bestDisplay or #sn > #bestDisplay then
                bestDisplay = NS.StripRealm(sn)
                bestWhisper = (sr and sr ~= "") and (bestDisplay .. "-" .. sr) or bestDisplay
            end
        end
    end

    local num = GetNumGroupMembers() or 0
    if num > 0 and bestDisplay then
        local norm = bestDisplay:lower()
        for i = 1, num do
            local okR, rName = pcall(GetRaidRosterInfo, i)
            local sr = okR and NS.SafeString(rName) or nil
            if sr and sr ~= "" then
                local rDisp = NS.StripRealm(sr)
                if rDisp and (rDisp:lower() == norm or rDisp:lower():sub(1, #norm + 1) == (norm .. " ")) then
                    bestDisplay = rDisp
                    bestWhisper = sr
                    break
                end
            end
        end
    end

    return bestDisplay, bestWhisper or bestDisplay
end

function NS.ResolvePlayerName(input)
    local clean = NS.StripRealm(input)
    if not clean or clean == "" then return nil, nil end
    local norm = clean:lower()

    if NS.SafeUnitIsPlayer("target") then
        local tDisp, tWhisp = NS.GetUnitFullNames("target")
        if tDisp then
            local tl = tDisp:lower()
            if tl == norm or tl:sub(1, #norm + 1) == (norm .. " ") then
                return tDisp, tWhisp
            end
        end
    end

    local num = GetNumGroupMembers() or 0
    if num > 0 then
        for i = 1, num do
            local okR, rName = pcall(GetRaidRosterInfo, i)
            local sr = okR and NS.SafeString(rName) or nil
            if sr and sr ~= "" then
                local rDisp = NS.StripRealm(sr)
                if rDisp then
                    local rl = rDisp:lower()
                    if rl == norm or rl:sub(1, #norm + 1) == (norm .. " ") then
                        return rDisp, sr
                    end
                end
            end
            local unit = (IsInRaid() and "raid" or "party") .. i
            if UnitExists(unit) then
                local uDisp, uWhisp = NS.GetUnitFullNames(unit)
                if uDisp then
                    local ul = uDisp:lower()
                    if ul == norm or ul:sub(1, #norm + 1) == (norm .. " ") then
                        return uDisp, uWhisp
                    end
                end
            end
        end
    end

    local raw = NS.SafeString(input)
    raw = raw and raw:match("^%s*(.-)%s*$") or clean
    return clean, raw
end

function NS.GetPlayerName()
    local disp = NS.GetUnitFullNames("player")
    if disp then return disp end
    local ok, rawName = pcall(UnitName, "player")
    return (ok and NS.StripRealm(rawName)) or "Player"
end

function NS.GetPlayerClass()
    local classFile = NS.SafeUnitClass("player")
    return classFile or "PRIEST"
end

function NS.GetClassColorHex(classFile)
    classFile = NS.SafeString(classFile)
    if classFile and RAID_CLASS_COLORS and RAID_CLASS_COLORS[classFile] then
        local c = RAID_CLASS_COLORS[classFile]
        return string.format("%02x%02x%02x", math.floor(c.r * 255), math.floor(c.g * 255), math.floor(c.b * 255))
    end
    return "E2E8F0"
end

function NS.ColorizeName(name, classFile)
    local hex = NS.GetClassColorHex(classFile)
    return "|cFF" .. hex .. tostring(name or "?") .. "|r"
end

function NS.FindClassInGroup(playerName)
    if not playerName or playerName == "" then return nil end
    if NS.SamePlayer(playerName, NS.GetPlayerName()) then
        return NS.GetPlayerClass()
    end
    if NS.SafeUnitIsPlayer("target") then
        local tDisp = NS.GetUnitFullNames("target")
        if NS.SamePlayer(tDisp, playerName) then
            local cls = NS.SafeUnitClass("target")
            return cls
        end
    end
    local num = GetNumGroupMembers() or 0
    if num > 0 then
        local prefix = IsInRaid() and "raid" or "party"
        for i = 1, num do
            local unit = prefix .. i
            if UnitExists(unit) then
                local uDisp = NS.GetUnitFullNames(unit)
                if NS.SamePlayer(uDisp, playerName) then
                    local cls = NS.SafeUnitClass(unit)
                    return cls
                end
            end
        end
    end
    return nil
end

function NS.FormatGold(amount)
    local n = tonumber(amount) or 0
    local sign = n < 0 and "-" or ""
    local absN = math.abs(math.floor(n + 0.5))
    local formatted = tostring(absN):reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
    return sign .. formatted .. "g"
end

--------------------------------------------------------------------------------
-- Localized Blizzard Roll Parser (Supports Multi-Word "First Last" Names)
--------------------------------------------------------------------------------
local ROLL_PATTERN
do
    local fmt = _G.RANDOM_ROLL_RESULT or "%s rolls %d (%d-%d)"
    local escaped = fmt:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
    escaped = escaped:gsub("%%%%s", "(.+)")
    escaped = escaped:gsub("%%%%d", "(%%d+)")
    escaped = escaped:gsub("%%%%%d+%$s", "(.+)")
    escaped = escaped:gsub("%%%%%d+%$d", "(%%d+)")
    ROLL_PATTERN = "^" .. escaped .. "$"
end

function NS.ParseSystemRoll(msg)
    local s = NS.SafeString(msg)
    if not s then return nil end
    local ok, roller, roll, minR, maxR = pcall(string.match, s, ROLL_PATTERN)
    if not ok or not roller then return nil end
    local rNum = tonumber(roll)
    local rMin = tonumber(minR)
    local rMax = tonumber(maxR)
    if not rNum or not rMin or not rMax then return nil end
    return NS.StripRealm(roller), rNum, rMin, rMax
end

--------------------------------------------------------------------------------
-- Ledger, Net Debts, Head-to-Head Rivalries & Session Leaderboard
--------------------------------------------------------------------------------
local function CopyDefaults(dst, src)
    for k, v in pairs(src) do
        if type(v) == "table" then
            if type(dst[k]) ~= "table" then dst[k] = {} end
            CopyDefaults(dst[k], v)
        elseif dst[k] == nil then
            dst[k] = v
        end
    end
end

function NS.InitDB()
    if type(DevilsDenDeathRollerDB) ~= "table" then DevilsDenDeathRollerDB = {} end
    if type(DevilsDenDeathRollerCharDB) ~= "table" then DevilsDenDeathRollerCharDB = {} end
    CopyDefaults(DevilsDenDeathRollerDB, NS.DB_DEFAULTS)
    CopyDefaults(DevilsDenDeathRollerCharDB, NS.CHAR_DEFAULTS)
    -- Validate SavedVariables on load (no upper wager cap)
    if type(DevilsDenDeathRollerDB.defaultWager) ~= "number" or DevilsDenDeathRollerDB.defaultWager < 0 then
        DevilsDenDeathRollerDB.defaultWager = 10
    end
    if type(DevilsDenDeathRollerCharDB.lastWager) == "number" and DevilsDenDeathRollerCharDB.lastWager < 0 then
        DevilsDenDeathRollerCharDB.lastWager = 1
    end
    if DevilsDenDeathRollerDB.groupChannel == "GUILD" then
        DevilsDenDeathRollerDB.groupChannel = "PARTY"
    end
    NS.db = DevilsDenDeathRollerDB
    NS.charDb = DevilsDenDeathRollerCharDB
end

function NS.RecordMatch(entry)
    if not NS.db then return end
    entry.id = tostring(time()) .. "_" .. tostring(math.random(1000, 9999))
    entry.timestamp = entry.timestamp or date("%m/%d %H:%M")
    entry.paid = entry.paid == true

    table.insert(NS.db.ledger, 1, entry)
    while #NS.db.ledger > 200 do
        table.remove(NS.db.ledger)
    end

    local stats = NS.db.stats
    local wager = tonumber(entry.wager) or 0
    if entry.won then
        stats.wins = (stats.wins or 0) + 1
        stats.netGold = (stats.netGold or 0) + wager
        if wager > (stats.biggestWin or 0) then stats.biggestWin = wager end
    else
        stats.losses = (stats.losses or 0) + 1
        stats.netGold = (stats.netGold or 0) - wager
        if wager > (stats.biggestLoss or 0) then stats.biggestLoss = wager end
    end

    -- Session stats
    NS.session.games = NS.session.games + 1
    if entry.won then
        NS.session.wins = NS.session.wins + 1
        NS.session.netGold = NS.session.netGold + wager
    else
        NS.session.losses = NS.session.losses + 1
        NS.session.netGold = NS.session.netGold - wager
    end

    local oppKey = NS.NormalizeName(entry.opponent)
    if oppKey ~= "" then
        local sp = NS.session.byPlayer[oppKey]
        if not sp then
            sp = { name = entry.opponent, wins = 0, losses = 0, netGold = 0 }
            NS.session.byPlayer[oppKey] = sp
        end
        if entry.won then
            sp.wins = sp.wins + 1
            sp.netGold = sp.netGold + wager
        else
            sp.losses = sp.losses + 1
            sp.netGold = sp.netGold - wager
        end
    end

    if NS.UI and NS.UI.RefreshLedger then
        NS.UI:RefreshLedger()
    end
    return entry
end

function NS.MarkEntryPaid(entryId)
    if not NS.db or not NS.db.ledger then return false end
    for _, item in ipairs(NS.db.ledger) do
        if item.id == entryId then
            item.paid = true
            if NS.UI and NS.UI.RefreshAll then NS.UI:RefreshAll() end
            return true
        end
    end
    return false
end

-- Net Debt Aggregation across all unpaid matches per opponent
-- netGold > 0 => opponent owes YOU; netGold < 0 => YOU owe opponent
function NS.GetNetDebts()
    local map = {}
    local list = {}
    if not NS.db or not NS.db.ledger then return list end

    for _, item in ipairs(NS.db.ledger) do
        if not item.paid and item.opponent and (tonumber(item.wager) or 0) > 0 then
            local key = NS.NormalizeName(item.opponent)
            if key ~= "" then
                local rec = map[key]
                if not rec then
                    rec = { opponent = item.opponent, netGold = 0, count = 0, entryIds = {} }
                    map[key] = rec
                    list[#list + 1] = rec
                end
                local w = tonumber(item.wager) or 0
                rec.netGold = rec.netGold + (item.won and w or -w)
                rec.count = rec.count + 1
                rec.entryIds[#rec.entryIds + 1] = item.id
            end
        end
    end

    local nonZero = {}
    for _, rec in ipairs(list) do
        if rec.netGold ~= 0 then
            nonZero[#nonZero + 1] = rec
        end
    end
    table.sort(nonZero, function(a, b) return math.abs(a.netGold) > math.abs(b.netGold) end)
    return nonZero
end

function NS.GetNetDebtWith(playerName)
    if not playerName or playerName == "" then return nil end
    local debts = NS.GetNetDebts()
    for _, rec in ipairs(debts) do
        if NS.SamePlayer(rec.opponent, playerName) then
            return rec
        end
    end
    return nil
end

function NS.SettleDebtWith(playerName)
    if not NS.db or not NS.db.ledger or not playerName then return 0 end
    local settled = 0
    for _, item in ipairs(NS.db.ledger) do
        if not item.paid and NS.SamePlayer(item.opponent, playerName) then
            item.paid = true
            settled = settled + 1
        end
    end
    if settled > 0 and NS.UI and NS.UI.RefreshAll then
        NS.UI:RefreshAll()
    end
    return settled
end

function NS.GetHeadToHead(playerName)
    local res = { wins = 0, losses = 0, netGold = 0, total = 0 }
    if not NS.db or not NS.db.ledger or not playerName or playerName == "" then return res end
    for _, item in ipairs(NS.db.ledger) do
        if NS.SamePlayer(item.opponent, playerName) then
            res.total = res.total + 1
            local w = tonumber(item.wager) or 0
            if item.won then
                res.wins = res.wins + 1
                res.netGold = res.netGold + w
            else
                res.losses = res.losses + 1
                res.netGold = res.netGold - w
            end
        end
    end
    return res
end

function NS.GetSessionList()
    local list = {}
    for _, sp in pairs(NS.session.byPlayer) do
        list[#list + 1] = sp
    end
    table.sort(list, function(a, b) return a.netGold > b.netGold end)
    return list
end

function NS.PostDebtsToChat()
    local ch = NS.GetBestGroupChannel()
    if not ch then
        NS.Print("Join a Party, Raid, or Guild to post open tabs.")
        return
    end
    local debts = NS.GetNetDebts()
    if #debts == 0 then
        NS.SafeSendChat("[DeathRoll] All tabs are settled! Zero open debts.", ch)
        return
    end
    local parts = {}
    for i = 1, math.min(5, #debts) do
        local d = debts[i]
        if d.netGold > 0 then
            parts[#parts + 1] = string.format("%s owes %s %s", d.opponent, NS.GetPlayerName(), NS.FormatGold(d.netGold))
        else
            parts[#parts + 1] = string.format("%s owes %s %s", NS.GetPlayerName(), d.opponent, NS.FormatGold(math.abs(d.netGold)))
        end
    end
    NS.SafeSendChat("[DeathRoll Tabs] " .. table.concat(parts, " | "), ch)
end

function NS.PostSessionToChat()
    local ch = NS.GetBestGroupChannel()
    if not ch then
        NS.Print("Join a Party, Raid, or Guild to post the session board.")
        return
    end
    local s = NS.session
    local netStr = (s.netGold >= 0 and "+" or "") .. NS.FormatGold(s.netGold)
    NS.SafeSendChat(string.format(
        "[DeathRoll Session] %s: %dW-%dL (%s net across %d games)",
        NS.GetPlayerName(), s.wins, s.losses, netStr, s.games
    ), ch)
end

--------------------------------------------------------------------------------
-- Player Blacklist (Requires First + Last Name)
--------------------------------------------------------------------------------
function NS.IsBlacklisted(name)
    if not NS.db or type(NS.db.blacklist) ~= "table" then return false end
    local key = NS.NormalizeName(name)
    return key ~= "" and NS.db.blacklist[key] ~= nil
end

function NS.AddToBlacklist(inputName)
    if not NS.db then return false, "Database not ready." end
    if type(NS.db.blacklist) ~= "table" then NS.db.blacklist = {} end
    local clean = NS.StripRealm(inputName)
    if not clean or clean == "" then
        return false, "Enter a player's First and Last name."
    end
    clean = clean:gsub("%s+", " "):match("^%s*(.-)%s*$")
    if not clean:match("^%S+%s+%S+") then
        return false, "Blacklist requires both First and Last name (e.g. Sir Cluckin)."
    end
    if NS.SamePlayer(clean, NS.GetPlayerName()) then
        return false, "You cannot blacklist yourself."
    end
    local key = NS.NormalizeName(clean)
    NS.db.blacklist[key] = clean
    if NS.LogDebug then NS.LogDebug("BLACKLIST", "Added " .. clean) end
    if NS.UI and NS.UI.RefreshSettings then NS.UI:RefreshSettings() end
    return true, clean
end

function NS.RemoveFromBlacklist(name)
    if not NS.db or type(NS.db.blacklist) ~= "table" then return false end
    local key = NS.NormalizeName(name)
    if key ~= "" and NS.db.blacklist[key] then
        local removed = NS.db.blacklist[key]
        NS.db.blacklist[key] = nil
        if NS.LogDebug then NS.LogDebug("BLACKLIST", "Removed " .. tostring(removed)) end
        if NS.UI and NS.UI.RefreshSettings then NS.UI:RefreshSettings() end
        return true
    end
    return false
end

function NS.GetBlacklistList()
    local list = {}
    if not NS.db or type(NS.db.blacklist) ~= "table" then return list end
    for _, disp in pairs(NS.db.blacklist) do
        list[#list + 1] = disp
    end
    table.sort(list, function(a, b) return a:lower() < b:lower() end)
    return list
end

NS.SHAME_MESSAGES = {
    "[DeathRoll] SHAME! You're on my Blacklist — pay your tabs and redeem your honor before rolling with me again!",
    "[DeathRoll] SHAME! My dice refuse to touch your gold. You're officially on the Blacklist!",
    "[DeathRoll] SHAME! Access denied — the Devils Den Blacklist remembers everything.",
    "[DeathRoll] SHAME! Nice try, high roller — you're banned from my table until further notice!",
    "[DeathRoll] SHAME! The RNG gods have spoken, and your name is carved in red on my Blacklist.",
}

NS._lastShameSent = {}

function NS.SendBlacklistShame(playerName, replyTarget)
    local key = NS.NormalizeName(playerName or replyTarget)
    if key == "" then return false end
    local now = GetTime()
    if NS._lastShameSent[key] and (now - NS._lastShameSent[key]) < 15 then
        return false
    end
    local _, resolvedWhisp = NS.ResolvePlayerName(replyTarget or playerName)
    local target = (replyTarget and replyTarget ~= "" and replyTarget) or resolvedWhisp or playerName
    if not target or target == "" then return false end

    local idx = math.random(1, #NS.SHAME_MESSAGES)
    local msg = NS.SHAME_MESSAGES[idx]
    local ok = NS.SafeSendChat(msg, "WHISPER", target)
    if ok then
        NS._lastShameSent[key] = now
        if NS.LogDebug then NS.LogDebug("BLACKLIST", "Sent Shame #" .. idx .. " whisper to " .. tostring(target)) end
    end
    return ok
end

NS.BLOCK_ALL_SHAME_MESSAGES = {
    "[DeathRoll] SHAME! My table is CLOSED — all Death Roll invites are currently blocked. Take your rigged dice elsewhere!",
    "[DeathRoll] SHAME! Nice try, high roller — I've got Block All Invites turned ON. Save your gold for someone who's buying!",
    "[DeathRoll] SHAME! Access denied — I'm not taking Death Roll invites right now. Go tempt fate at somebody else's table!",
    "[DeathRoll] SHAME! My dice are locked in the vault and all invites are blocked. Better luck next raid!",
    "[DeathRoll] SHAME! The Devils Den is closed for business — stop throwing challenges at a locked door!",
}

function NS.IsInAnyGroup()
    if IsInRaid and IsInRaid() then return true end
    if IsInGroup and IsInGroup() then return true end
    return false
end

function NS.IsPlayerGroupLeaderOrAssist()
    if not NS.IsInAnyGroup() then return true end
    local isLead = UnitIsGroupLeader and UnitIsGroupLeader("player")
    local isAssist = UnitIsGroupAssistant and UnitIsGroupAssistant("player")
    if isLead or isAssist then return true end
    if IsInRaid and IsInRaid() and GetRaidRosterInfo then
        local me = NS.GetPlayerName()
        local count = (GetNumGroupMembers and GetNumGroupMembers()) or 0
        for i = 1, count do
            local ok, rName, rank = pcall(GetRaidRosterInfo, i)
            if ok and rName and NS.SamePlayer(NS.StripRealm(rName), me) and (rank == 2 or rank == 1) then
                return true
            end
        end
    end
    return false
end

function NS.SendGroupLockedNotice(playerName, replyTarget, lockedBy)
    local key = "glock_" .. NS.NormalizeName(playerName or replyTarget)
    if key == "glock_" then return false end
    local now = GetTime()
    if NS._lastShameSent[key] and (now - NS._lastShameSent[key]) < 15 then
        return false
    end
    local _, resolvedWhisp = NS.ResolvePlayerName(replyTarget or playerName)
    local target = (replyTarget and replyTarget ~= "" and replyTarget) or resolvedWhisp or playerName
    if not target or target == "" then return false end
    local who = (lockedBy and lockedBy ~= "") and (" by " .. tostring(lockedBy)) or ""
    local ok = NS.SafeSendChat("[DeathRoll] Party/Raid Death Roll is currently LOCKED" .. who .. " (Leader/Assist only).", "WHISPER", target)
    if ok then
        NS._lastShameSent[key] = now
    end
    return ok
end

function NS.IsSenderGroupLeaderOrAssist(senderName)
    if not NS.IsInAnyGroup() or not senderName or senderName == "" then return false end
    if NS.SamePlayer(senderName, NS.GetPlayerName()) then
        return NS.IsPlayerGroupLeaderOrAssist()
    end
    if IsInRaid and IsInRaid() then
        local count = (GetNumGroupMembers and GetNumGroupMembers()) or 0
        for i = 1, count do
            local unit = "raid" .. i
            local uDisp = NS.GetUnitFullNames(unit)
            if uDisp and NS.SamePlayer(uDisp, senderName) then
                local isLead = UnitIsGroupLeader and UnitIsGroupLeader(unit)
                local isAssist = UnitIsGroupAssistant and UnitIsGroupAssistant(unit)
                if isLead or isAssist then return true end
            end
            if GetRaidRosterInfo then
                local ok, rName, rank = pcall(GetRaidRosterInfo, i)
                if ok and rName and NS.SamePlayer(NS.StripRealm(rName), senderName) and (rank == 2 or rank == 1) then
                    return true
                end
            end
        end
    elseif IsInGroup and IsInGroup() then
        for i = 1, 4 do
            local unit = "party" .. i
            if UnitExists and UnitExists(unit) then
                local uDisp = NS.GetUnitFullNames(unit)
                if uDisp and NS.SamePlayer(uDisp, senderName) then
                    local isLead = UnitIsGroupLeader and UnitIsGroupLeader(unit)
                    local isAssist = UnitIsGroupAssistant and UnitIsGroupAssistant(unit)
                    if isLead or isAssist then return true end
                end
            end
        end
    end
    return false
end

function NS.IsBlockingAllInvites()
    return (NS.db and NS.db.blockAllInvites) and true or false
end

function NS.SendBlockAllShame(playerName, replyTarget)
    local key = NS.NormalizeName(playerName or replyTarget)
    if key == "" then return false end
    local now = GetTime()
    if NS._lastShameSent[key] and (now - NS._lastShameSent[key]) < 15 then
        return false
    end
    local _, resolvedWhisp = NS.ResolvePlayerName(replyTarget or playerName)
    local target = (replyTarget and replyTarget ~= "" and replyTarget) or resolvedWhisp or playerName
    if not target or target == "" then return false end

    local idx = math.random(1, #NS.BLOCK_ALL_SHAME_MESSAGES)
    local msg = NS.BLOCK_ALL_SHAME_MESSAGES[idx]
    local ok = NS.SafeSendChat(msg, "WHISPER", target)
    if ok then
        NS._lastShameSent[key] = now
        if NS.LogDebug then NS.LogDebug("BLOCKALL", "Sent Block-All Shame #" .. idx .. " whisper to " .. tostring(target)) end
    end
    return ok
end

function NS.ClearLedger()
    if not NS.db then return end
    NS.db.ledger = {}
    NS.db.stats = {
        wins = 0,
        losses = 0,
        netGold = 0,
        biggestWin = 0,
        biggestLoss = 0,
    }
    NS.session = { wins = 0, losses = 0, netGold = 0, games = 0, byPlayer = {} }
    if NS.UI and NS.UI.RefreshLedger then NS.UI:RefreshLedger() end
end

--------------------------------------------------------------------------------
-- Main Bootstrap Event Frame
--------------------------------------------------------------------------------
local boot = CreateFrame("Frame")
boot:RegisterEvent("ADDON_LOADED")
boot:RegisterEvent("PLAYER_LOGIN")
boot:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" and arg1 == ADDON_NAME then
        NS.InitDB()
        if C_ChatInfo and type(C_ChatInfo.RegisterAddonMessagePrefix) == "function" then
            pcall(C_ChatInfo.RegisterAddonMessagePrefix, NS.PREFIX)
        end
    elseif event == "PLAYER_LOGIN" then
        if NS.Comm and NS.Comm.Init then NS.Comm:Init() end
        if NS.Engine and NS.Engine.Init then NS.Engine:Init() end
        if NS.Trade and NS.Trade.Init then NS.Trade:Init() end
        if NS.UI and NS.UI.Init then NS.UI:Init() end

        SLASH_DDDEATHROLLER1 = "/dr"
        SLASH_DDDEATHROLLER2 = "/deathroll"
        SLASH_DDDEATHROLLER3 = "/dddr"
        SlashCmdList["DDDEATHROLLER"] = function(msg)
            local cmd = (msg or ""):lower():match("^%s*(.-)%s*$")
            if cmd == "reset" then
                if InCombatLockdown and InCombatLockdown() then
                    NS.Print("Cannot reset window position while in combat.")
                    return
                end
                if NS.db then NS.db.point = nil end
                if NS.UI and NS.UI.ResetPosition then NS.UI:ResetPosition() end
                NS.Print("Window position reset.")
            elseif cmd == "report" then
                if NS.UI and NS.UI.ShowBugReportPopup then NS.UI:ShowBugReportPopup() end
            elseif cmd == "debug" then
                if NS.UI and NS.UI.ShowDebugLogPopup then NS.UI:ShowDebugLogPopup() end
            elseif cmd == "about" then
                if NS.Engine and NS.Engine.state then
                    NS.Engine.state.tab = "SETTINGS"
                    NS.Engine.state.settingsSubTab = "ABOUT"
                end
                if NS.UI and NS.UI.ShowMain then NS.UI:ShowMain() end
            elseif cmd == "sidebet" or cmd == "sidebets" or cmd == "bet" then
                if NS.Engine and NS.Engine.state then
                    NS.Engine.state.tab = "SIDEBETS"
                end
                if NS.UI and NS.UI.ShowMain then NS.UI:ShowMain() end
            elseif cmd == "lock" then
                if NS.Engine and NS.Engine.ToggleGroupLock then
                    NS.Engine:ToggleGroupLock()
                end
            elseif cmd == "blockall" then
                if NS.db then
                    NS.db.blockAllInvites = not NS.db.blockAllInvites
                    NS.Print("Block All Invites (with Shame whisper): " .. (NS.db.blockAllInvites and "|cFFF87171ON|r" or "|cFF34D399OFF|r"))
                    if NS.UI and NS.UI.RefreshSettings then NS.UI:RefreshSettings() end
                end
            elseif cmd == "blacklist" then
                if NS.Engine and NS.Engine.state then
                    NS.Engine.state.tab = "SETTINGS"
                    NS.Engine.state.settingsSubTab = "BLACKLIST"
                end
                if NS.UI and NS.UI.ShowMain then NS.UI:ShowMain() end
            else
                if NS.UI and NS.UI.Toggle then NS.UI:Toggle() end
            end
        end
    end
end)
