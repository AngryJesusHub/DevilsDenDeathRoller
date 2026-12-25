local _, NS = ...

local Comm = {}
NS.Comm = Comm

local SEP = "|"
local ESC_SEP = "%%7C"

local function Serialize(...)
    local parts = {}
    for i = 1, select("#", ...) do
        local v = tostring(select(i, ...) or "")
        v = v:gsub("|", ESC_SEP)
        parts[i] = v
    end
    return table.concat(parts, SEP)
end

local function Deserialize(payload)
    local out = {}
    if type(payload) ~= "string" then return out end
    for token in (payload .. SEP):gmatch("(.-)" .. SEP) do
        out[#out + 1] = token:gsub(ESC_SEP, "|")
    end
    return out
end

function Comm:Send(channel, target, msgType, ...)
    if NS.IsChatLocked() then return false end
    if (channel == "PARTY" or channel == "RAID") and NS.IsInInstanceGroup() then
        channel = "INSTANCE_CHAT"
    end
    -- Strictly WHISPER, INSTANCE_CHAT, PARTY, RAID, or GUILD (never custom CHANNEL)
    if channel ~= "WHISPER" and channel ~= "INSTANCE_CHAT" and channel ~= "PARTY" and channel ~= "RAID" and channel ~= "GUILD" then
        return false
    end
    if channel == "INSTANCE_CHAT" and not NS.IsInInstanceGroup() then return false end
    if channel == "PARTY" and not IsInGroup() then return false end
    if channel == "RAID" and not IsInRaid() then return false end
    if channel == "GUILD" and not IsInGuild() then return false end
    if channel == "WHISPER" and (not target or target == "") then return false end

    if not (C_ChatInfo and type(C_ChatInfo.SendAddonMessage) == "function") then
        return false
    end
    local payload = Serialize(msgType, ...)
    local ok = pcall(C_ChatInfo.SendAddonMessage, NS.PREFIX, payload, channel, target)
    return ok
end

function Comm:SendWhisper(target, msgType, ...)
    return self:Send("WHISPER", target, msgType, ...)
end

-- Sends a 1v1 control message reliably: uses active group channel (routed via DIRECT|<target>)
-- when grouped (bypassing cross-realm/First-Last WHISPER drops), plus WHISPER fallback.
function Comm:SendDirect(target, msgType, ...)
    local sent = false
    if NS.IsInInstanceGroup() or IsInRaid() or IsInGroup() then
        local ch = NS.GetBestGroupChannel()
        if ch and ch ~= "GUILD" then
            if self:Send(ch, nil, "DIRECT", NS.StripRealm(target) or target, msgType, ...) then
                sent = true
            end
        end
    end
    if self:Send("WHISPER", target, msgType, ...) then
        sent = true
    end
    return sent
end

function Comm:SendGroup(channel, msgType, ...)
    local ch = channel or NS.GetBestGroupChannel()
    if not ch then return false end
    return self:Send(ch, nil, msgType, ...)
end

-- Auto-detecting 1v1 handshake:
-- Sends INVITE via group+whisper; if ACK arrives within timeout, switches to Synced Mode.
-- Otherwise falls back seamlessly to Solo Host Mode.
function Comm:ChallengePlayer(target, wager, cap, firstPlayer, bestOf3, wagerItem, onFallback)
    self:CancelPendingChallenge()
    self.pendingTarget = target
    self.pendingWager = wager
    self.pendingCap = cap
    self.pendingBo3 = bestOf3 and true or false
    self.pendingAcked = false

    local bo3Flag = self.pendingBo3 and "1" or "0"
    self:SendDirect(target, "INVITE", tostring(wager), tostring(cap), tostring(firstPlayer or ""), NS.VERSION, bo3Flag, tostring(wagerItem or ""))

    self.pendingTimer = C_Timer.NewTimer(1.8, function()
        if not self.pendingAcked and self.pendingTarget and NS.SamePlayer(self.pendingTarget, target) then
            self.pendingTimer = nil
            if type(onFallback) == "function" then
                onFallback()
            end
        end
    end)
end

function Comm:CancelPendingChallenge()
    if self.pendingTimer then
        self.pendingTimer:Cancel()
        self.pendingTimer = nil
    end
    self.pendingTarget = nil
    self.pendingAcked = false
end

function Comm:DispatchMessage(msgType, fields, offset, channel, safeSender, replyTarget)
    local Engine = NS.Engine
    if not Engine then return end

    local function f(idx)
        return fields[idx + offset]
    end

    if msgType == "INVITE" then
        local wager = math.max(0, tonumber(f(2)) or 10)
        local cap = tonumber(f(3)) or 1000
        local first = f(4) or ""
        local bo3 = (f(6) == "1")
        local wagerItem = f(7)
        if wagerItem == "" then wagerItem = nil end
        -- Deduplicate if both DIRECT(group) and WHISPER arrive back-to-back
        local now = GetTime()
        if self.lastInviteSender and NS.SamePlayer(self.lastInviteSender, safeSender) and (now - (self.lastInviteTime or 0)) < 2.0 then
            return
        end
        self.lastInviteSender = safeSender
        self.lastInviteTime = now
        -- Immediately ACK so challenger knows we have the addon!
        self:SendDirect(replyTarget, "ACK", NS.VERSION)
        Engine:OnIncomingInvite(safeSender, wager, cap, first, bo3, replyTarget, wagerItem)

    elseif msgType == "ACK" then
        if self.pendingTarget and NS.SamePlayer(self.pendingTarget, safeSender) then
            if self.pendingAcked then return end
            self.pendingAcked = true
            self:CancelPendingChallenge()
            Engine:OnChallengeAcked(safeSender, replyTarget)
        end

    elseif msgType == "ACCEPT" then
        local wager = tonumber(f(2))
        local cap = tonumber(f(3))
        local bo3 = (f(4) ~= nil) and (f(4) == "1") or nil
        local wagerItem = f(5)
        if wagerItem == "" then wagerItem = nil end
        Engine:OnChallengeAccepted(safeSender, wager, cap, bo3, replyTarget, wagerItem)

    elseif msgType == "DECLINE" then
        Engine:OnChallengeDeclined(safeSender)

    elseif msgType == "CANCEL" then
        Engine:OnRemoteCancel(safeSender)

    elseif msgType == "SYNC_START" then
        local wager = math.max(0, tonumber(f(2)) or 10)
        local cap = tonumber(f(3)) or 1000
        local first = f(4) or safeSender
        local bo3 = (f(5) == "1")
        local wagerItem = f(6)
        if wagerItem == "" then wagerItem = nil end
        Engine:OnRemoteMatchStart(safeSender, wager, cap, first, bo3, replyTarget, wagerItem)

    elseif msgType == "GRP_OPEN" then
        local wager = math.max(1, tonumber(f(2)) or 1)
        local cap = tonumber(f(3)) or 1000
        local mode = f(4) or "LAST_STANDING"
        Engine:OnRemoteGroupOpen(safeSender, wager, cap, mode, channel)

    elseif msgType == "GRP_JOIN" then
        Engine:OnRemoteGroupJoin(safeSender)

    elseif msgType == "GRP_LEAVE" then
        Engine:OnRemoteGroupLeave(safeSender)

    elseif msgType == "GRP_LOCK" then
        Engine:OnRemoteGroupLock(safeSender, true)

    elseif msgType == "GRP_UNLOCK" then
        Engine:OnRemoteGroupLock(safeSender, false)

    elseif msgType == "GRP_LOCK_REQ" then
        Engine:OnRemoteGroupLockQuery(safeSender)

    elseif msgType == "SB_POST" then
        local betId = f(2)
        local backing = f(3)
        local wager = math.max(0, tonumber(f(4)) or 0)
        local wagerItem = f(5)
        if wagerItem == "" then wagerItem = nil end
        local scope = f(6)
        if scope ~= "BO3_ALL" and scope ~= "BO3_ROUND" then scope = "SINGLE" end
        if betId and backing and backing ~= "" then
            Engine:OnRemoteSideBetPost(betId, safeSender, backing, wager, wagerItem, channel, scope)
        end

    elseif msgType == "SB_TAKE" then
        local betId = f(2)
        local taker = f(3) or safeSender
        if betId then
            Engine:OnRemoteSideBetTake(betId, taker)
        end

    elseif msgType == "SB_CANCEL" then
        local betId = f(2)
        if betId then
            Engine:OnRemoteSideBetCancel(betId, safeSender)
        end
    end
end

function Comm:OnAddonMessage(prefix, payload, channel, sender)
    if NS.IsSecret(prefix) or prefix ~= NS.PREFIX then return end
    local safePayload = NS.SafeString(payload)
    local replyTarget = NS.SafeString(sender)
    local safeSender = NS.StripRealm(replyTarget)
    if not safePayload or not safeSender then return end
    if NS.SamePlayer(safeSender, NS.GetPlayerName()) then return end

    local fields = Deserialize(safePayload)
    local msgType = fields[1]
    if not msgType then return end

    if msgType == "DIRECT" then
        local dest = fields[2]
        local innerType = fields[3]
        if not dest or not innerType then return end
        if not NS.SamePlayer(dest, NS.GetPlayerName()) then return end
        self:DispatchMessage(innerType, fields, 2, channel, safeSender, replyTarget or safeSender)
        return
    end

    self:DispatchMessage(msgType, fields, 0, channel, safeSender, replyTarget or safeSender)
end

function Comm:Init()
    local f = CreateFrame("Frame")
    f:RegisterEvent("CHAT_MSG_ADDON")
    f:SetScript("OnEvent", function(_, _, prefix, payload, channel, sender)
        Comm:OnAddonMessage(prefix, payload, channel, sender)
    end)
end
