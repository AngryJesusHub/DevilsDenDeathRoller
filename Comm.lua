local _, NS = ...

local Comm = {}
NS.Comm = Comm

-- Wire format: TYPE|arg1|arg2|arg3|arg4 (pipe-delimited, lightweight)
local function Serialize(...)
    local parts = {}
    for i = 1, select("#", ...) do
        local v = tostring(select(i, ...) or "")
        v = v:gsub("|", "/")
        parts[#parts + 1] = v
    end
    return table.concat(parts, "|")
end

local function Deserialize(payload)
    local out = {}
    if not payload or payload == "" then return out end
    for part in (payload .. "|"):gmatch("([^|]*)|") do
        out[#out + 1] = part
    end
    return out
end

function Comm:Send(channel, target, msgType, ...)
    if not C_ChatInfo or type(C_ChatInfo.SendAddonMessage) ~= "function" then return false end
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

    local payload = Serialize(msgType, ...)
    local ok = pcall(C_ChatInfo.SendAddonMessage, NS.PREFIX, payload, channel, target)
    return ok
end

function Comm:SendWhisper(target, msgType, ...)
    return self:Send("WHISPER", target, msgType, ...)
end

function Comm:SendGroup(channel, msgType, ...)
    local ch = channel or NS.GetBestGroupChannel()
    if not ch then return false end
    return self:Send(ch, nil, msgType, ...)
end

-- Auto-detecting 1v1 handshake:
-- Sends INVITE over addon whisper; if ACK arrives within timeout, switches to Synced Mode.
-- Otherwise falls back seamlessly to Solo Host Mode.
function Comm:ChallengePlayer(target, wager, cap, firstPlayer, onFallback)
    self:CancelPendingChallenge()
    self.pendingTarget = target
    self.pendingWager = wager
    self.pendingCap = cap
    self.pendingAcked = false

    self:SendWhisper(target, "INVITE", tostring(wager), tostring(cap), tostring(firstPlayer or ""), NS.VERSION)

    self.pendingTimer = C_Timer.NewTimer(1.6, function()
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

function Comm:OnAddonMessage(prefix, payload, channel, sender)
    if NS.IsSecret(prefix) or prefix ~= NS.PREFIX then return end
    local safePayload = NS.SafeString(payload)
    local safeSender = NS.StripRealm(sender)
    if not safePayload or not safeSender then return end
    if NS.SamePlayer(safeSender, NS.GetPlayerName()) then return end

    local fields = Deserialize(safePayload)
    local msgType = fields[1]
    if not msgType then return end

    local Engine = NS.Engine
    if not Engine then return end

    if msgType == "INVITE" then
        local wager = tonumber(fields[2]) or 100
        local cap = tonumber(fields[3]) or 1000
        local first = fields[4] or ""
        -- Immediately ACK so challenger knows we have the addon!
        self:SendWhisper(safeSender, "ACK", NS.VERSION)
        Engine:OnIncomingInvite(safeSender, wager, cap, first)

    elseif msgType == "ACK" then
        if self.pendingTarget and NS.SamePlayer(self.pendingTarget, safeSender) then
            self.pendingAcked = true
            self:CancelPendingChallenge()
            Engine:OnChallengeAcked(safeSender)
        end

    elseif msgType == "ACCEPT" then
        local wager = tonumber(fields[2])
        local cap = tonumber(fields[3])
        Engine:OnChallengeAccepted(safeSender, wager, cap)

    elseif msgType == "DECLINE" then
        Engine:OnChallengeDeclined(safeSender)

    elseif msgType == "CANCEL" then
        Engine:OnRemoteCancel(safeSender)

    elseif msgType == "SYNC_START" then
        local wager = tonumber(fields[2]) or 100
        local cap = tonumber(fields[3]) or 1000
        local first = fields[4] or safeSender
        Engine:OnRemoteMatchStart(safeSender, wager, cap, first)

    elseif msgType == "GRP_OPEN" then
        local wager = tonumber(fields[2]) or 100
        local cap = tonumber(fields[3]) or 1000
        local mode = fields[4] or "LAST_STANDING"
        Engine:OnRemoteGroupOpen(safeSender, wager, cap, mode, channel)

    elseif msgType == "GRP_JOIN" then
        Engine:OnRemoteGroupJoin(safeSender)

    elseif msgType == "GRP_LEAVE" then
        Engine:OnRemoteGroupLeave(safeSender)
    end
end

function Comm:Init()
    local f = CreateFrame("Frame")
    f:RegisterEvent("CHAT_MSG_ADDON")
    f:SetScript("OnEvent", function(_, _, prefix, payload, channel, sender)
        Comm:OnAddonMessage(prefix, payload, channel, sender)
    end)
end
