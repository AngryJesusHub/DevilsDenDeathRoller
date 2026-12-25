local _, NS = ...

local Engine = {}
NS.Engine = Engine

Engine.state = {
    tab = "DUEL",                -- "DUEL", "GROUP", "LEDGER", "SETTINGS"
    activeMode = nil,            -- "DUEL" or "GROUP" while a match is active
    ledgerSubTab = "HISTORY",    -- "HISTORY", "DEBTS", "SESSION"
    phase = "SETUP",             -- "SETUP", "WAITING_ACCEPT", "LIVE", "PAYOUT"
    syncMode = "IDLE",           -- "IDLE", "SYNCED", "HOST"
    isHost = true,               -- true for challenger/host (prevents duplicate chat announcements)
    wager = 10,
    wagerItem = nil,
    groupWager = 1,
    startCap = 1000,
    currentCap = 1000,
    -- 1v1 fields
    opponent = nil,
    opponentWhisper = nil,
    opponentClass = nil,
    bestOf3 = false,
    bo3MyWins = 0,
    bo3OppWins = 0,
    dropInListening = false,
    currentTurn = nil,
    lastRoller = nil,
    lastRoll = nil,
    rollCount = 0,
    rollHistory = {},
    -- Group table fields
    groupOpen = false,
    groupHost = nil,
    lobbyRemaining = 0,
    lastNudgeTime = 0,
    groupMode = "LAST_STANDING", -- "LAST_STANDING", "LOSER_PAYS_ALL", "ELIMINATION"
    groupChannel = "PARTY",
    roster = {},                 -- { { name, classFile, alive=true, lastRoll=nil, roundRoll=nil }, ... }
    turnIndex = 1,
    elimStage = "NONE",          -- "NONE", "ELIM_ROUND", "FINAL_DEATHROLL"
    elimRound = 1,
    -- Payout fields
    winner = nil,
    loser = nil,
    payoutSummary = nil,
    activeLedgerId = nil,
    turnStartTime = 0,
    notice = nil,
    noticeColor = nil,
    -- Side Bets (1-to-1 matched spectator/player bets)
    sideBets = {},               -- { { id, maker, backing, wager, wagerItem, scope, roundNum, backedWins, oppWins, status="OPEN"|"LOCKED"|"SETTLED", taker, winner, loser, settledLabel, channel, createdAt } }
    sideBetBacking = nil,
    sideBetWager = 5,
    sideBetItem = nil,
    sideBetScope = "SINGLE",     -- "SINGLE" | "BO3_ALL" | "BO3_ROUND"
    groupLockedBy = nil,         -- set when Party/Raid Leader or Assist broadcasts GRP_LOCK
    observedRolls = {},          -- recent system rolls for spectator auto-settlement
}

--------------------------------------------------------------------------------
-- Helpers
--------------------------------------------------------------------------------
function Engine:SetNotice(text, colorType)
    self.state.notice = text
    self.state.noticeColor = colorType or "INFO"
    if NS.UI and NS.UI.RefreshAll then NS.UI:RefreshAll() end
end

function Engine:ClearNotice()
    self.state.notice = nil
    self.state.noticeColor = nil
end

function Engine:IsMyTurn()
    local s = self.state
    if s.phase ~= "LIVE" then return false end
    if s.rollPendingUntil and GetTime() < s.rollPendingUntil then return false end
    if s.dropInListening then return (s.rollCount or 0) == 0 end
    local mode = s.activeMode or s.tab
    if mode == "DUEL" and s.syncMode == "HOST" and (s.rollCount or 0) == 0 then
        return true
    end
    -- In Elimination round stage, you can roll if you are alive and haven't rolled this round yet
    if mode == "GROUP" and s.groupMode == "ELIMINATION" and s.elimStage == "ELIM_ROUND" then
        local me = NS.GetPlayerName()
        for _, p in ipairs(s.roster) do
            if p.alive and NS.SamePlayer(p.name, me) then
                return p.roundRoll == nil
            end
        end
        return false
    end
    return NS.SamePlayer(s.currentTurn, NS.GetPlayerName())
end

function Engine:GetDeathOddsPercent()
    local cap = tonumber(self.state.currentCap) or 1000
    if cap <= 1 then return 100 end
    return (1 / cap) * 100
end

function Engine:CancelLobbyTimer()
    if self.lobbyTicker then
        self.lobbyTicker:Cancel()
        self.lobbyTicker = nil
    end
end

function Engine:ResetToSetup(keepOpponent)
    if NS.Comm then NS.Comm:CancelPendingChallenge() end
    self:CancelLobbyTimer()
    local s = self.state
    s.phase = "SETUP"
    s.activeMode = nil
    s.syncMode = "IDLE"
    s.isHost = true
    s.currentCap = s.startCap
    s.bo3MyWins = 0
    s.bo3OppWins = 0
    s.dropInListening = false
    s.rollPendingUntil = nil
    s.currentTurn = nil
    s.lastRoller = nil
    s.lastRoll = nil
    s.rollCount = 0
    s.rollHistory = {}
    s.winner = nil
    s.loser = nil
    s.payoutSummary = nil
    s.activeLedgerId = nil
    s.groupOpen = false
    s.groupHost = nil
    s.lobbyRemaining = 0
    s.lastNudgeTime = 0
    s.roster = {}
    s.turnIndex = 1
    s.elimStage = "NONE"
    s.elimRound = 1
    s.turnStartTime = 0
    if not keepOpponent then
        s.opponent = nil
        s.opponentWhisper = nil
        s.opponentClass = nil
    end
    self:ClearNotice()
    if NS.UI and NS.UI.RefreshAll then NS.UI:RefreshAll() end
    if NS.Trade and NS.Trade.UpdateHUD then NS.Trade:UpdateHUD() end
end

function Engine:DoubleOrNothing()
    local s = self.state
    local isGroup = ((s.activeMode or s.tab) == "GROUP")
    if not isGroup and s.wagerItem and s.wagerItem ~= "" then
        local itemName = s.wagerItem
        self:ResetToSetup(true)
        self:SetNotice("Rematch ready for " .. itemName .. "!", "OK")
        return
    end
    local cur = isGroup and (tonumber(s.groupWager) or 1) or (tonumber(s.wager) or 5)
    local nextWager = math.max(1, cur * 2)
    if isGroup then
        self:SetGroupWager(nextWager)
    else
        self:SetWager(nextWager)
    end
    self:ResetToSetup(true)
    self:SetNotice("Double or Nothing! Wager set to " .. NS.FormatGold(nextWager) .. ".", "OK")
end

function Engine:GetWagerLabel(isGroup)
    local s = self.state
    if isGroup then
        return NS.FormatGold(s.groupWager or 1)
    end
    if s.wagerItem and s.wagerItem ~= "" then
        return s.wagerItem
    end
    return NS.FormatGold(s.wager or 0)
end

function Engine:SetItemWager(label)
    local text = tostring(label or "Item"):match("^%s*(.-)%s*$")
    if text == "" then text = "Item" end
    self.state.wager = 0
    self.state.wagerItem = text
    if NS.UI and NS.UI.RefreshAll then NS.UI:RefreshAll() end
end

function Engine:SetWager(amount)
    local raw = tostring(amount or ""):match("^%s*(.-)%s*$")
    local numStr = raw:match("^(%d+)[gG]?$")
    if raw ~= "" and not numStr then
        -- Treat non-numeric input as an Item wager name
        self:SetItemWager(raw)
        return
    end
    local n = math.floor(tonumber(numStr) or 0)
    if n < 0 then n = 0 end
    self.state.wagerItem = nil
    self.state.wager = n
    if NS.db then NS.db.defaultWager = n end
    if NS.UI and NS.UI.RefreshAll then NS.UI:RefreshAll() end
end

function Engine:SetGroupWager(amount)
    local n = math.floor(tonumber(amount) or 1)
    if n < 0 then n = 0 end
    self.state.groupWager = n
    if NS.UI and NS.UI.RefreshAll then NS.UI:RefreshAll() end
end

function Engine:GetGroupChannel()
    local ch = NS.GetActiveGroupOnlyChannel()
    self.state.groupChannel = ch
    return ch
end

function Engine:SetStartCap(cap)
    local n = math.floor(tonumber(cap) or 1000)
    if n < 2 then n = 2 end
    if n > 1000000 then n = 1000000 end
    self.state.startCap = n
    if self.state.phase == "SETUP" then
        self.state.currentCap = n
    end
    if NS.db then NS.db.defaultCap = n end
    if NS.UI and NS.UI.RefreshAll then NS.UI:RefreshAll() end
end

function Engine:SetOpponent(name, classFile, whisperTarget)
    if not name or name == "" then
        self.state.opponent = nil
        self.state.opponentWhisper = nil
        self.state.opponentClass = nil
        if NS.UI and NS.UI.RefreshAll then NS.UI:RefreshAll() end
        return
    end
    local disp, whisp = NS.ResolvePlayerName(name)
    if disp and NS.SamePlayer(disp, NS.GetPlayerName()) then
        return
    end
    self.state.opponent = disp
    self.state.opponentWhisper = whisperTarget or whisp or disp
    self.state.opponentClass = classFile or (disp and NS.FindClassInGroup(disp)) or nil
    if NS.UI and NS.UI.RefreshAll then NS.UI:RefreshAll() end
end

function Engine:SyncOpponentFromTarget(explicitClick)
    if not explicitClick and InCombatLockdown and InCombatLockdown() then return end
    if self.state.phase ~= "SETUP" then return end
    if not explicitClick and self.state.tab ~= "DUEL" then return end

    if not UnitExists("target") then
        if explicitClick then self:SetNotice("Target a player first.", "WARN") end
        return
    end
    if not NS.SafeUnitIsPlayer("target") then
        if explicitClick then self:SetNotice("Target must be a player.", "WARN") end
        return
    end
    if NS.SafeUnitIsUnit("target", "player") then
        if explicitClick then self:SetNotice("You can't challenge yourself!", "WARN") end
        return
    end

    local disp, whisp = NS.GetUnitFullNames("target")
    local cls = NS.SafeUnitClass("target")
    if disp and disp ~= "" then
        self:ClearNotice()
        self:SetOpponent(disp, cls, whisp)
    elseif explicitClick then
        self:SetNotice("Could not read target name.", "WARN")
    end
end

--------------------------------------------------------------------------------
-- 1v1 Duel Flow (Auto-Detecting Synced vs. Solo Host Mode + Best of 3)
--------------------------------------------------------------------------------
function Engine:IsGroupLockActive()
    local s = self.state
    if not NS.IsInAnyGroup() then
        s.groupLockedBy = nil
        return false
    end
    if s.groupLockedBy then return true end
    if NS.db and NS.db.leaderAssistOnly then return true end
    return false
end

function Engine:IsSenderAllowedInGroup(senderName)
    if not self:IsGroupLockActive() then return true end
    return NS.IsSenderGroupLeaderOrAssist(senderName)
end

function Engine:CanUseDRInGroup()
    local s = self.state
    if not NS.IsInAnyGroup() then
        s.groupLockedBy = nil
        return true, nil
    end
    if s.groupLockedBy and not NS.IsPlayerGroupLeaderOrAssist() then
        return false, "Death Roll is locked by " .. tostring(s.groupLockedBy) .. " (Leader/Assist only)."
    end
    if NS.db and NS.db.leaderAssistOnly and not NS.IsPlayerGroupLeaderOrAssist() then
        return false, "Group DR is restricted to Party/Raid Leader or Assist."
    end
    return true, nil
end

function Engine:ToggleGroupLock()
    local s = self.state
    if not NS.IsInAnyGroup() then
        self:SetNotice("Join a Party or Raid to lock/unlock group Death Roll.", "WARN")
        return
    end
    if not NS.IsPlayerGroupLeaderOrAssist() then
        self:SetNotice("Only the Party Leader, Raid Leader, or Raid Assist can lock group DR.", "ERR")
        return
    end
    local ch = NS.GetBestGroupChannel()
    local me = NS.GetPlayerName()
    if s.groupLockedBy then
        s.groupLockedBy = nil
        if ch then
            NS.Comm:SendGroup(ch, "GRP_UNLOCK")
            NS.SafeSendChat("[DeathRoll] Group Death Roll is now UNLOCKED by " .. me .. ".", ch)
        end
        self:SetNotice("Group Death Roll UNLOCKED.", "OK")
    else
        s.groupLockedBy = me
        if ch then
            NS.Comm:SendGroup(ch, "GRP_LOCK")
            NS.SafeSendChat("[DeathRoll] Group Death Roll is now LOCKED by " .. me .. " (Leader/Assist only).", ch)
        end
        self:SetNotice("Group Death Roll LOCKED (Leader/Assist only).", "WARN")
    end
    if NS.UI and NS.UI.RefreshAll then NS.UI:RefreshAll() end
end

function Engine:OnRemoteGroupLock(sender, isLocked)
    if not NS.IsSenderGroupLeaderOrAssist(sender) then return end
    local wasLocked = self.state.groupLockedBy
    self.state.groupLockedBy = isLocked and sender or nil
    if isLocked then
        if not wasLocked then
            NS.Print("Group Death Roll LOCKED by " .. tostring(sender) .. " (Leader/Assist only).")
            self:SetNotice("Death Roll locked by " .. tostring(sender) .. " (Leader/Assist only).", "WARN")
        end
    else
        if wasLocked then
            NS.Print("Group Death Roll UNLOCKED by " .. tostring(sender) .. ".")
            self:SetNotice("Death Roll unlocked by " .. tostring(sender) .. ".", "OK")
        end
    end
    if NS.UI and NS.UI.RefreshAll then NS.UI:RefreshAll() end
end

function Engine:OnRemoteGroupLockQuery(sender)
    local s = self.state
    if not NS.IsInAnyGroup() then return end
    if s.groupLockedBy and NS.SamePlayer(s.groupLockedBy, NS.GetPlayerName()) and NS.IsPlayerGroupLeaderOrAssist() then
        local ch = NS.GetBestGroupChannel()
        if ch and ch ~= "GUILD" then
            NS.Comm:SendGroup(ch, "GRP_LOCK")
        end
    end
end

function Engine:StartDuelChallenge(forceHostMode)
    local okGrp, grpErr = self:CanUseDRInGroup()
    if not okGrp then
        self:SetNotice(grpErr, "ERR")
        return
    end
    local s = self.state
    if s.opponent and s.opponent ~= "" and NS.IsBlacklisted(s.opponent) then
        self:SetNotice("Cannot challenge " .. s.opponent .. " — they are on your Blacklist.", "ERR")
        return
    end
    local me = NS.GetPlayerName()
    s.tab = "DUEL"
    s.currentCap = s.startCap
    s.bo3MyWins = 0
    s.bo3OppWins = 0
    s.rollHistory = {}
    s.rollCount = 0
    s.lastRoller = nil
    s.lastRoll = nil
    self:ClearNotice()

    if not s.opponent or s.opponent == "" then
        s.activeMode = "DUEL"
        s.phase = "LIVE"
        s.syncMode = "HOST"
        s.dropInListening = true
        s.currentTurn = nil
        s.turnStartTime = GetTime()
        self:SetNotice("Listening: first /roll " .. s.startCap .. " locks in your opponent!", "INFO")
        local ch = NS.GetBestGroupChannel()
        if ch and NS.db and NS.db.announceChat then
            NS.SafeSendChat(string.format("[DeathRoll] Open 1v1 for %s (1-%d)! First to /roll %d plays!", self:GetWagerLabel(false), s.startCap, s.startCap), ch)
        end
        if NS.UI and NS.UI.RefreshAll then NS.UI:RefreshAll() end
        return
    end

    local firstPlayer = (math.random(1, 2) == 1) and me or s.opponent

    if forceHostMode then
        self:BeginHostDuel(s.opponent, firstPlayer)
        return
    end

    s.phase = "WAITING_ACCEPT"
    s.syncMode = "IDLE"
    self:SetNotice("Pinging " .. s.opponent .. " for Devils Den Death Roller...", "INFO")

    NS.Comm:ChallengePlayer(s.opponentWhisper or s.opponent, s.wager, s.startCap, firstPlayer, s.bestOf3, s.wagerItem, function()
        self:BeginHostDuel(s.opponent, s.opponent)
    end)

    if NS.UI and NS.UI.RefreshAll then NS.UI:RefreshAll() end
end

function Engine:BeginHostDuel(opponent, firstPlayer)
    local s = self.state
    s.activeMode = "DUEL"
    s.phase = "LIVE"
    s.syncMode = "HOST"
    s.dropInListening = false
    s.currentCap = s.startCap
    s.currentTurn = firstPlayer or opponent
    s.turnStartTime = GetTime()
    self:SetNotice("Host Mode active (opponent doesn't need the addon).", "WARN")

    s.isHost = true
    local bo3Tag = s.bestOf3 and " (Best of 3)" or ""
    local rulesText = s.bestOf3
        and "Rules: alternate /roll <last roll> — rolling 1 loses the round, first to 2 wins takes the pot."
        or "Rules: alternate /roll <last roll> — first to roll 1 loses."
    local inGrp = NS.IsInInstanceGroup() or IsInRaid() or IsInGroup()
    if inGrp then
        local ch = NS.GetBestGroupChannel()
        local prompt = string.format(
            "[DeathRoll] Challenging %s for %s%s (1-%d)! %s /roll %d to start!",
            opponent, self:GetWagerLabel(false), bo3Tag, s.startCap, rulesText, s.startCap
        )
        if ch then NS.SafeSendChat(prompt, ch) end
    else
        local prompt = string.format(
            "[DeathRoll] Challenging you for %s%s (1-%d)! %s /roll %d to start!",
            self:GetWagerLabel(false), bo3Tag, s.startCap, rulesText, s.startCap
        )
        NS.SafeSendChat(prompt, "WHISPER", s.opponentWhisper or opponent)
    end

    if NS.UI and NS.UI.RefreshAll then NS.UI:RefreshAll() end
end

function Engine:OnChallengeAcked(opponent, replyTarget)
    local s = self.state
    if s.phase ~= "WAITING_ACCEPT" then return end
    if replyTarget and replyTarget ~= "" then s.opponentWhisper = replyTarget end
    s.syncMode = "SYNCED"
    self:SetNotice("Synced! Waiting for " .. opponent .. " to accept...", "OK")
    if NS.UI and NS.UI.RefreshAll then NS.UI:RefreshAll() end
end

function Engine:OnChallengeAccepted(opponent, wager, cap, bestOf3, replyTarget, wagerItem)
    local s = self.state
    if s.phase ~= "WAITING_ACCEPT" then return end
    if not NS.SamePlayer(opponent, s.opponent) then return end
    if replyTarget and replyTarget ~= "" then s.opponentWhisper = replyTarget end
    if wager then s.wager = wager end
    if cap then s.startCap = cap end
    if bestOf3 ~= nil then s.bestOf3 = bestOf3 end
    if wagerItem ~= nil then s.wagerItem = wagerItem end
    local me = NS.GetPlayerName()
    local first = (math.random(1, 2) == 1) and me or opponent

    s.activeMode = "DUEL"
    s.phase = "LIVE"
    s.syncMode = "SYNCED"
    s.dropInListening = false
    s.currentCap = s.startCap
    s.currentTurn = first
    s.turnStartTime = GetTime()
    s.rollHistory = {}
    s.rollCount = 0
    self:ClearNotice()

    s.isHost = true
    NS.Comm:SendDirect(s.opponentWhisper or opponent, "SYNC_START", tostring(s.wager), tostring(s.startCap), first, s.bestOf3 and "1" or "0", tostring(s.wagerItem or ""))

    local bo3Tag = s.bestOf3 and " (Best of 3)" or ""
    local rulesText = s.bestOf3
        and "Rules: alternate /roll <last roll> — rolling 1 loses the round, first to 2 wins takes the pot."
        or "Rules: alternate /roll <last roll> — first to roll 1 loses."
    local startMsg = string.format(
        "[DeathRoll] 1v1 started: %s vs %s for %s%s (1-%d)! %s %s rolls first: /roll %d",
        me, opponent, self:GetWagerLabel(false), bo3Tag, s.startCap, rulesText, first, s.startCap
    )
    if NS.IsInInstanceGroup() or IsInRaid() or IsInGroup() then
        local ch = NS.GetBestGroupChannel()
        if ch then NS.SafeSendChat(startMsg, ch) end
    else
        NS.SafeSendChat(startMsg, "WHISPER", s.opponentWhisper or opponent)
    end

    NS.PlaySoundSafe(SOUNDKIT and SOUNDKIT.READY_CHECK)
    if NS.UI and NS.UI.RefreshAll then NS.UI:RefreshAll() end
end

function Engine:OnChallengeDeclined(opponent)
    if self.state.phase == "WAITING_ACCEPT" and NS.SamePlayer(opponent, self.state.opponent) then
        self:ResetToSetup(true)
        self:SetNotice(opponent .. " declined the challenge.", "ERR")
    end
end

function Engine:CancelPendingChallenge()
    local s = self.state
    local target = s.opponentWhisper or s.opponent
    if NS.Comm then
        NS.Comm:CancelPendingChallenge()
        if target and target ~= "" then
            NS.Comm:SendDirect(target, "CANCEL")
        end
    end
    self:ResetToSetup(true)
    self:SetNotice("Challenge cancelled.", "WARN")
end

function Engine:OnRemoteCancel(sender)
    if NS.UI and NS.UI.inviteToast and NS.UI.inviteToast:IsShown() then
        NS.UI.inviteToast:Hide()
    end
    if self.state.phase ~= "SETUP" and NS.SamePlayer(sender, self.state.opponent) then
        self:ResetToSetup(true)
        self:SetNotice(sender .. " cancelled the match.", "WARN")
    end
end

function Engine:OnIncomingInvite(challenger, wager, cap, first, bestOf3, replyTarget, wagerItem)
    if NS.IsBlacklisted(challenger) then
        if NS.LogDebug then NS.LogDebug("BLACKLIST", "Blocked 1v1 invite from " .. tostring(challenger)) end
        NS.SendBlacklistShame(challenger, replyTarget)
        return
    end
    if NS.IsBlockingAllInvites() then
        if NS.LogDebug then NS.LogDebug("BLOCKALL", "Blocked 1v1 invite from " .. tostring(challenger)) end
        NS.SendBlockAllShame(challenger, replyTarget)
        return
    end
    if not self:CanUseDRInGroup() or not self:IsSenderAllowedInGroup(challenger) then
        if NS.LogDebug then NS.LogDebug("GROUPLOCK", "Blocked 1v1 invite from non-leader/assist " .. tostring(challenger)) end
        if self.state.groupLockedBy and NS.Comm then
            NS.Comm:SendDirect(replyTarget or challenger, "GRP_LOCK")
        end
        NS.SendGroupLockedNotice(challenger, replyTarget, self.state.groupLockedBy)
        return
    end
    self.lastAddonInviteSender = challenger
    self.lastAddonInviteTime = GetTime()
    if NS.UI and NS.UI.ShowInviteToast then
        NS.UI:ShowInviteToast(challenger, wager, cap, false, bestOf3, replyTarget, wagerItem)
    end
    NS.PlaySoundSafe(SOUNDKIT and SOUNDKIT.TELL_MESSAGE)
end

function Engine:AcceptIncomingInvite(challenger, wager, cap, isChatInvite, bestOf3, replyTarget, wagerItem)
    local s = self.state
    s.tab = "DUEL"
    self:SetOpponent(challenger)
    if replyTarget and replyTarget ~= "" then s.opponentWhisper = replyTarget end
    s.wager = wager or 0
    s.wagerItem = (wagerItem and wagerItem ~= "") and wagerItem or nil
    s.startCap = cap or 1000
    s.currentCap = s.startCap
    s.bestOf3 = bestOf3 and true or false
    s.bo3MyWins = 0
    s.bo3OppWins = 0
    s.rollHistory = {}
    s.rollCount = 0
    self:ClearNotice()

    if isChatInvite then
        s.activeMode = "DUEL"
        s.phase = "LIVE"
        s.syncMode = "HOST"
        s.isHost = false
        s.currentTurn = NS.GetPlayerName()
        s.turnStartTime = GetTime()
        self:SetNotice("Host Mode: your turn to /roll " .. s.startCap, "INFO")
    else
        s.phase = "WAITING_ACCEPT"
        s.syncMode = "SYNCED"
        self:SetNotice("Accepted! Starting match...", "OK")
        NS.Comm:SendDirect(s.opponentWhisper or challenger, "ACCEPT", tostring(s.wager), tostring(s.startCap), s.bestOf3 and "1" or "0", tostring(s.wagerItem or ""))
    end

    if NS.UI and NS.UI.ShowMain then NS.UI:ShowMain() end
    if NS.UI and NS.UI.RefreshAll then NS.UI:RefreshAll() end
end

function Engine:DeclineIncomingInvite(challenger, isChatInvite, replyTarget)
    if not isChatInvite and challenger then
        NS.Comm:SendDirect(replyTarget or challenger, "DECLINE")
    end
end

function Engine:OnRemoteMatchStart(opponent, wager, cap, firstPlayer, bestOf3, replyTarget, wagerItem)
    local s = self.state
    s.tab = "DUEL"
    s.activeMode = "DUEL"
    s.phase = "LIVE"
    s.syncMode = "SYNCED"
    s.isHost = false
    self:SetOpponent(opponent)
    if replyTarget and replyTarget ~= "" then s.opponentWhisper = replyTarget end
    s.wager = wager
    s.wagerItem = (wagerItem and wagerItem ~= "") and wagerItem or nil
    s.startCap = cap
    s.currentCap = cap
    if bestOf3 ~= nil then s.bestOf3 = bestOf3 end
    s.bo3MyWins = 0
    s.bo3OppWins = 0
    s.currentTurn = firstPlayer
    s.turnStartTime = GetTime()
    s.rollHistory = {}
    s.rollCount = 0
    self:ClearNotice()
    NS.PlaySoundSafe(SOUNDKIT and SOUNDKIT.READY_CHECK)
    if NS.UI and NS.UI.ShowMain then NS.UI:ShowMain() end
    if NS.UI and NS.UI.RefreshAll then NS.UI:RefreshAll() end
end

--------------------------------------------------------------------------------
-- Group / Raid Table Flow (Last Standing, Loser Pays All, Elimination)
--------------------------------------------------------------------------------
function Engine:GetGroupModeLabel()
    local m = self.state.groupMode
    if m == "LOSER_PAYS_ALL" then return "One Loser Pays All" end
    if m == "ELIMINATION" then return "Elimination" end
    return "Last One Standing"
end

function Engine:GetGroupRulesLine()
    local s = self.state
    local bet = NS.FormatGold(s.groupWager or 1)
    if s.groupMode == "LOSER_PAYS_ALL" then
        return string.format(
            "[DeathRoll Rules] Take turns doing /roll <last roll> (start 1-%d). First to roll 1 loses immediately and pays %s to every other player!",
            s.startCap, bet
        )
    elseif s.groupMode == "ELIMINATION" then
        return string.format(
            "[DeathRoll Rules] Everyone rolls 1-%d each round; lowest roll is OUT! Final 2 settle the pot with classic Death Roll — last survivor wins %s from everyone!",
            s.startCap, bet
        )
    else
        return string.format(
            "[DeathRoll Rules] Take turns doing /roll <last roll> (start 1-%d). Roll a 1 and you're OUT (cap resets to 1-%d). Last survivor wins %s from everyone!",
            s.startCap, s.startCap, bet
        )
    end
end

function Engine:PostGroupRules()
    local ch = self:GetGroupChannel()
    if not ch then
        self:SetNotice("Join a Party or Raid to post Group Table rules.", "WARN")
        return
    end
    if NS.SafeSendChat(self:GetGroupRulesLine(), ch) then
        local disp = (ch == "INSTANCE_CHAT") and "Instance" or ch
        self:SetNotice("Posted Death Roll rules to " .. disp .. " chat.", "OK")
    end
end

function Engine:AddToRoster(name, classFile)
    local clean = NS.StripRealm(name)
    if not clean then return false end
    if NS.IsBlacklisted(clean) then
        if NS.LogDebug then NS.LogDebug("BLACKLIST", "Blocked group roster join from " .. clean) end
        NS.SendBlacklistShame(clean, NS.SafeString(name))
        return false
    end
    for _, p in ipairs(self.state.roster) do
        if NS.SamePlayer(p.name, clean) then return false end
    end
    table.insert(self.state.roster, {
        name = clean,
        classFile = classFile or NS.FindClassInGroup(clean),
        alive = true,
        lastRoll = nil,
        roundRoll = nil,
    })
    if NS.UI and NS.UI.RefreshAll then NS.UI:RefreshAll() end
    return true
end

function Engine:RemoveFromRoster(name)
    for i, p in ipairs(self.state.roster) do
        if NS.SamePlayer(p.name, name) then
            table.remove(self.state.roster, i)
            if NS.UI and NS.UI.RefreshAll then NS.UI:RefreshAll() end
            return true
        end
    end
    return false
end

function Engine:OpenGroupLobby()
    local okGrp, grpErr = self:CanUseDRInGroup()
    if not okGrp then
        self:SetNotice(grpErr, "ERR")
        return
    end
    self:CancelLobbyTimer()
    local s = self.state
    s.tab = "GROUP"
    s.phase = "SETUP"
    s.groupOpen = true
    s.groupHost = NS.GetPlayerName()
    s.syncMode = "HOST"
    s.lobbyRemaining = 30
    s.roster = {}
    self:AddToRoster(NS.GetPlayerName(), NS.GetPlayerClass())

    local ch = self:GetGroupChannel()
    if not ch then
        s.groupOpen = false
        s.lobbyRemaining = 0
        self:SetNotice("Join a Party or Raid to host a Group Table.", "WARN")
        if NS.UI and NS.UI.RefreshAll then NS.UI:RefreshAll() end
        return
    end
    local gw = s.groupWager or 1

    local shortRules
    if s.groupMode == "LOSER_PAYS_ALL" then
        shortRules = "Rules: /roll <last roll>, first to hit 1 pays everyone!"
    elseif s.groupMode == "ELIMINATION" then
        shortRules = "Rules: everyone rolls each round, lowest is OUT, final 2 Death Roll!"
    else
        shortRules = "Rules: /roll <last roll>, hit 1 and you're OUT, last standing wins!"
    end
    NS.SafeSendChat(string.format(
        "[DeathRoll] %s Table (%s | 1-%d) — TYPE 1 IN CHAT TO JOIN! (30s) %s",
        self:GetGroupModeLabel(), NS.FormatGold(gw), s.startCap, shortRules
    ), ch)

    NS.Comm:SendGroup(ch, "GRP_OPEN", tostring(gw), tostring(s.startCap), s.groupMode)
    self:SetNotice("Lobby & rules posted in " .. ch .. " (30s) — type \"1\" to join.", "OK")

    self.lobbyTicker = C_Timer.NewTicker(1, function()
        if not s.groupOpen or s.phase ~= "SETUP" then
            Engine:CancelLobbyTimer()
            return
        end
        s.lobbyRemaining = math.max(0, (s.lobbyRemaining or 0) - 1)
        if s.lobbyRemaining == 10 then
            NS.SafeSendChat(string.format(
                "[DeathRoll] 10 seconds left to join! Type \"1\" in chat (%d players in).",
                #s.roster
            ), NS.GetActiveGroupOnlyChannel())
        elseif s.lobbyRemaining <= 0 then
            Engine:CancelLobbyTimer()
            if #s.roster >= 2 then
                Engine:StartGroupMatch()
            else
                s.groupOpen = false
                local tch = NS.GetActiveGroupOnlyChannel(); if tch then NS.SafeSendChat("[DeathRoll] Lobby closed — not enough players joined within 30s.", tch) end
                Engine:SetNotice("Lobby timed out (need at least 2 players).", "WARN")
            end
            return
        end
        if NS.UI and NS.UI.RefreshAll then NS.UI:RefreshAll() end
    end)

    if NS.UI and NS.UI.RefreshAll then NS.UI:RefreshAll() end
end

function Engine:StartGroupMatch()
    local okGrp, grpErr = self:CanUseDRInGroup()
    if not okGrp then
        self:SetNotice(grpErr, "ERR")
        return
    end
    self:CancelLobbyTimer()
    local s = self.state
    if #s.roster < 2 then
        self:SetNotice("Need at least 2 players to start!", "ERR")
        return
    end
    for i = #s.roster, 2, -1 do
        local j = math.random(1, i)
        s.roster[i], s.roster[j] = s.roster[j], s.roster[i]
    end
    for _, p in ipairs(s.roster) do
        p.alive = true
        p.lastRoll = nil
        p.roundRoll = nil
    end

    if NS.LogDebug then NS.LogDebug("GROUP", string.format("StartGroupMatch mode=%s players=%d wager=%sg cap=%d", tostring(s.groupMode), #s.roster, tostring(s.groupWager), tonumber(s.startCap) or 1000)) end
    s.groupOpen = false
    s.lobbyRemaining = 0
    s.activeMode = "GROUP"
    s.phase = "LIVE"
    s.currentCap = s.startCap
    s.turnIndex = 1
    s.currentTurn = s.roster[1].name
    s.turnStartTime = GetTime()
    s.rollHistory = {}
    s.rollCount = 0
    self:ClearNotice()

    if s.groupMode == "ELIMINATION" and #s.roster > 2 then
        s.elimStage = "ELIM_ROUND"
        s.elimRound = 1
        NS.SafeSendChat(string.format(
            "[DeathRoll] Elimination locked (%d players, %s)! Round 1: Everyone /roll %d — lowest roll is OUT!",
            #s.roster, NS.FormatGold(s.groupWager or 1), s.startCap
        ), self:GetGroupChannel())
    else
        s.elimStage = (s.groupMode == "ELIMINATION") and "FINAL_DEATHROLL" or "NONE"
        local grpRules = (s.groupMode == "LOSER_PAYS_ALL")
            and "Rules: alternate /roll <last roll> — first to roll 1 pays EVERY player."
            or "Rules: alternate /roll <last roll> — hit 1 and you're out, last standing wins the pot."
        NS.SafeSendChat(string.format(
            "[DeathRoll] Table locked (%d players, %s)! %s %s rolls first: /roll %d",
            #s.roster, NS.FormatGold(s.groupWager or 1), grpRules, s.currentTurn, s.startCap
        ), self:GetGroupChannel())
    end

    if NS.UI and NS.UI.RefreshAll then NS.UI:RefreshAll() end
end

function Engine:GetPendingElimPlayers()
    local pending = {}
    for _, p in ipairs(self.state.roster) do
        if p.alive and p.roundRoll == nil then
            pending[#pending + 1] = p
        end
    end
    return pending
end

function Engine:EvaluateEliminationRound()
    local s = self.state
    local alive = {}
    for _, p in ipairs(s.roster) do
        if p.alive then alive[#alive + 1] = p end
    end
    if #alive <= 1 then
        self:FinishGroupLastStanding(alive[1] and alive[1].name or NS.GetPlayerName())
        return
    end

    local lowest = nil
    local lowestPlayer = nil
    for _, p in ipairs(alive) do
        local r = p.roundRoll or 9999999
        if not lowest or r < lowest then
            lowest = r
            lowestPlayer = p
        end
    end

    if lowestPlayer then
        lowestPlayer.alive = false
    end

    local remaining = {}
    for _, p in ipairs(s.roster) do
        p.roundRoll = nil
        if p.alive then remaining[#remaining + 1] = p end
    end

    if #remaining <= 1 then
        self:FinishGroupLastStanding(remaining[1] and remaining[1].name or NS.GetPlayerName())
    elseif #remaining == 2 then
        s.elimStage = "FINAL_DEATHROLL"
        s.currentCap = s.startCap
        s.currentTurn = remaining[1].name
        for idx, p in ipairs(s.roster) do
            if p.name == remaining[1].name then s.turnIndex = idx break end
        end
        s.turnStartTime = GetTime()
        NS.SafeSendChat(string.format(
            "[DeathRoll] %s rolled lowest (%d) and is OUT! FINAL 2: %s vs %s — Death Roll! %s starts: /roll %d",
            lowestPlayer.name, lowest, remaining[1].name, remaining[2].name, remaining[1].name, s.startCap
        ), NS.GetActiveGroupOnlyChannel())
        self:SetNotice("Final 2 Death Roll: " .. remaining[1].name .. " vs " .. remaining[2].name, "OK")
    else
        s.elimRound = (s.elimRound or 1) + 1
        s.turnStartTime = GetTime()
        NS.SafeSendChat(string.format(
            "[DeathRoll] %s rolled lowest (%d) and is OUT! Round %d (%d left): Everyone /roll %d!",
            lowestPlayer.name, lowest, s.elimRound, #remaining, s.startCap
        ), NS.GetActiveGroupOnlyChannel())
        self:SetNotice(lowestPlayer.name .. " eliminated (" .. lowest .. ")! Round " .. s.elimRound .. " active.", "WARN")
    end

    if NS.UI and NS.UI.RefreshAll then NS.UI:RefreshAll() end
end

function Engine:NudgeCurrentPlayer()
    local s = self.state
    if s.phase ~= "LIVE" then return end

    local target = s.currentTurn or s.opponent
    local mode = s.activeMode or s.tab
    if mode == "GROUP" and s.groupMode == "ELIMINATION" and s.elimStage == "ELIM_ROUND" then
        local pending = self:GetPendingElimPlayers()
        if #pending == 0 then return end
        local names = {}
        for _, p in ipairs(pending) do names[#names + 1] = p.name end
        target = table.concat(names, ", ")
    end

    if not target or target == "" or NS.SamePlayer(target, NS.GetPlayerName()) then
        self:SetNotice("It's your turn to roll!", "INFO")
        return
    end

    local now = GetTime()
    if (now - (s.lastNudgeTime or 0)) < 5 then
        local wait = math.ceil(5 - (now - s.lastNudgeTime))
        self:SetNotice("Nudge cooldown (" .. wait .. "s).", "WARN")
        return
    end
    s.lastNudgeTime = now

    local cap = tonumber(s.currentCap) or 1000
    local msg = string.format("[DeathRoll] Hey %s, you're up! Please /roll %d", target, cap)

    if (s.activeMode or s.tab) == "GROUP" then
        local gch = self:GetGroupChannel(); if gch then NS.SafeSendChat(msg, gch) end
    else
        if NS.IsInInstanceGroup() or IsInRaid() or IsInGroup() then
            local ch = NS.GetBestGroupChannel()
            if ch then NS.SafeSendChat(msg, ch) end
        else
            NS.SafeSendChat(msg, "WHISPER", s.opponentWhisper or target)
        end
    end

    NS.PlaySoundSafe(SOUNDKIT and SOUNDKIT.TELL_MESSAGE)
    self:SetNotice("Nudged " .. target .. " to /roll " .. cap .. "!", "OK")
    if NS.UI and NS.UI.RefreshAll then NS.UI:RefreshAll() end
end

function Engine:SkipAFKPlayer()
    local s = self.state
    if s.phase ~= "LIVE" or (s.activeMode or s.tab) ~= "GROUP" then return end

    local kickedName = nil
    if s.groupMode == "ELIMINATION" and s.elimStage == "ELIM_ROUND" then
        local pending = self:GetPendingElimPlayers()
        if #pending == 0 then return end
        local p = pending[1]
        p.alive = false
        kickedName = p.name
        NS.SafeSendChat("[DeathRoll] " .. kickedName .. " was skipped/removed for AFK.", s.groupChannel)
        if #self:GetPendingElimPlayers() == 0 then
            self:EvaluateEliminationRound()
            return
        end
    else
        local active = s.roster[s.turnIndex]
        if not active then return end
        active.alive = false
        kickedName = active.name
        NS.SafeSendChat("[DeathRoll] " .. kickedName .. " was skipped/removed for AFK.", s.groupChannel)

        local alive = {}
        for _, p in ipairs(s.roster) do
            if p.alive then alive[#alive + 1] = p end
        end
        if #alive <= 1 then
            self:FinishGroupLastStanding(alive[1] and alive[1].name or NS.GetPlayerName())
            return
        end
        self:AdvanceGroupTurn()
        s.turnStartTime = GetTime()
        NS.SafeSendChat(string.format("[DeathRoll] Continuing! %s is up: /roll %d", s.currentTurn, s.currentCap), NS.GetActiveGroupOnlyChannel())
    end

    self:SetNotice("Skipped AFK player: " .. tostring(kickedName), "WARN")
    if NS.UI and NS.UI.RefreshAll then NS.UI:RefreshAll() end
end

function Engine:OnRemoteGroupOpen(host, wager, cap, mode, channel)
    if NS.IsBlacklisted(host) then
        if NS.LogDebug then NS.LogDebug("BLACKLIST", "Blocked group invite from " .. tostring(host)) end
        return
    end
    if NS.IsBlockingAllInvites() then
        if NS.LogDebug then NS.LogDebug("BLOCKALL", "Blocked group invite from " .. tostring(host)) end
        return
    end
    if not self:CanUseDRInGroup() or not self:IsSenderAllowedInGroup(host) then
        if NS.LogDebug then NS.LogDebug("GROUPLOCK", "Blocked group table from non-leader/assist " .. tostring(host)) end
        if self.state.groupLockedBy and NS.Comm then
            NS.Comm:SendDirect(host, "GRP_LOCK")
        end
        return
    end
    if self.state.phase == "LIVE" then return end
    if NS.UI and NS.UI.ShowGroupJoinToast then
        NS.UI:ShowGroupJoinToast(host, wager, cap, mode, channel)
    end
end

function Engine:OnRemoteGroupJoin(sender)
    if self.state.groupOpen then
        self:AddToRoster(sender, NS.FindClassInGroup(sender))
    end
end

function Engine:OnRemoteGroupLeave(sender)
    if self.state.groupOpen then
        self:RemoveFromRoster(sender)
    end
end

--------------------------------------------------------------------------------
-- Rolling & System Chat Parsing (Single Source of Truth)
--------------------------------------------------------------------------------
function Engine:DoMyRoll()
    local okGrp, grpErr = self:CanUseDRInGroup()
    if not okGrp then
        self:SetNotice(grpErr, "ERR")
        return
    end
    local s = self.state
    if s.phase ~= "LIVE" then return end
    if s.rollPendingUntil and GetTime() < s.rollPendingUntil then return end
    if not self:IsMyTurn() then
        self:SetNotice("Waiting on " .. tostring(s.currentTurn or "opponent") .. " to roll.", "WARN")
        return
    end
    -- Lock immediately to prevent double-clicks / latency double-rolls before CHAT_MSG_SYSTEM returns
    s.rollPendingUntil = GetTime() + 2.5
    if NS.LogDebug then NS.LogDebug("ROLL", "DoMyRoll 1-" .. tostring(s.currentCap) .. " (turn=" .. tostring(s.currentTurn) .. ")") end
    if NS.UI and NS.UI.livePanel and NS.UI.livePanel.rollBtn then
        local rb = NS.UI.livePanel.rollBtn
        rb:Disable()
        rb.flashBlue = false
        rb.text:SetText("|cFFCBD5E1ROLLING...|r")
    end
    local cap = math.max(2, tonumber(s.currentCap) or 1000)
    if type(RandomRoll) == "function" then
        local ok = pcall(RandomRoll, 1, cap)
        if not ok then
            s.rollPendingUntil = nil
            if NS.UI and NS.UI.RefreshAll then NS.UI:RefreshAll() end
        end
    else
        s.rollPendingUntil = nil
    end
    -- Safety fallback: if server drops the roll packet, unlock after 2.6s
    C_Timer.After(2.6, function()
        if Engine.state.rollPendingUntil and GetTime() >= Engine.state.rollPendingUntil then
            Engine.state.rollPendingUntil = nil
            if NS.UI and NS.UI.RefreshAll then NS.UI:RefreshAll() end
        end
    end)
end

function Engine:ObserveSystemRoll(roller, roll, minR, maxR)
    if minR ~= 1 or maxR < 2 then return end
    local s = self.state
    local now = GetTime()
    s.observedRolls = s.observedRolls or {}
    for i = #s.observedRolls, 1, -1 do
        if (now - (s.observedRolls[i].time or 0)) > 120 then
            table.remove(s.observedRolls, i)
        end
    end

    if roll == 1 then
        local winner = nil
        for i = #s.observedRolls, 1, -1 do
            local prev = s.observedRolls[i]
            if prev.roll == maxR and not NS.SamePlayer(prev.player, roller) then
                winner = prev.player
                break
            end
        end
        -- Skip auto-resolving in ObserveSystemRoll when this roll belongs to our own active LIVE duel or group table
        -- (HandleSystemRoll / FinishDuel / FinishGroup* handle those accurately, including Best of 3 rounds)
        local isOurLiveRoll = false
        if s.phase == "LIVE" then
            local activeMode = s.activeMode or s.tab
            if activeMode == "DUEL" then
                local me = NS.GetPlayerName()
                if NS.SamePlayer(roller, me) or (s.opponent and NS.SamePlayer(roller, s.opponent)) then
                    isOurLiveRoll = true
                end
            elseif activeMode == "GROUP" then
                isOurLiveRoll = true
            end
        end
        if not isOurLiveRoll and (winner or #s.sideBets > 0) then
            self:ResolveSideBetsForOutcome(winner, roller, false, nil)
        end
    else
        table.insert(s.observedRolls, { player = roller, roll = roll, cap = maxR, time = now })
    end
end

function Engine:HandleSystemRoll(roller, roll, minR, maxR)
    local s = self.state
    self:ObserveSystemRoll(roller, roll, minR, maxR)
    if s.phase ~= "LIVE" then return end
    if minR ~= 1 then return end

    if NS.SamePlayer(roller, NS.GetPlayerName()) then
        s.rollPendingUntil = nil
    end
    if NS.LogDebug then NS.LogDebug("SYSROLL", string.format("%s rolled %d (1-%d) | expected 1-%s turn=%s", tostring(roller), roll, maxR, tostring(s.currentCap), tostring(s.currentTurn))) end

    local activeMode = s.activeMode or s.tab
    if activeMode == "DUEL" and s.dropInListening then
        if maxR ~= s.currentCap then return end
        local me = NS.GetPlayerName()
        if NS.SamePlayer(roller, me) then
            if (s.rollCount or 0) > 0 then
                self:SetNotice("You already rolled " .. tostring(s.currentCap) .. "! Waiting for an opponent to /roll " .. tostring(s.currentCap) .. "...", "WARN")
                return
            end
            s.currentCap = roll
            s.lastRoller = me
            s.lastRoll = roll
            s.rollCount = 1
            table.insert(s.rollHistory, 1, { player = me, roll = roll, cap = maxR, classFile = NS.GetPlayerClass() })
            if roll == 1 then
                self:SetNotice("Ouch! You rolled 1 before anyone joined. Resetting...", "ERR")
                self:ResetToSetup(false)
            else
                self:SetNotice("You rolled " .. roll .. "! Waiting for an opponent to /roll " .. roll .. "...", "INFO")
                if NS.UI and NS.UI.RefreshAll then NS.UI:RefreshAll() end
            end
            return
        else
            if NS.IsBlacklisted(roller) then
                if NS.LogDebug then NS.LogDebug("BLACKLIST", "Ignored Drop-In roll from " .. tostring(roller)) end
                NS.SendBlacklistShame(roller)
                return
            end
            if not self:IsSenderAllowedInGroup(roller) then
                if NS.LogDebug then NS.LogDebug("GROUPLOCK", "Ignored Drop-In roll from non-leader/assist " .. tostring(roller)) end
                NS.SendGroupLockedNotice(roller, nil, self.state.groupLockedBy)
                return
            end
            self:SetOpponent(roller)
            s.dropInListening = false
            s.currentTurn = roller
        end
    end

    if activeMode == "DUEL" then
        local me = NS.GetPlayerName()
        local isMe = NS.SamePlayer(roller, me)
        local isOpp = s.opponent and NS.SamePlayer(roller, s.opponent)
        if not isMe and not isOpp then return end

        if s.rollCount == 0 and s.syncMode == "HOST" then
            s.currentTurn = roller
        end

        if not NS.SamePlayer(roller, s.currentTurn) then
            self:SetNotice("Ignored out-of-turn roll from " .. roller .. ".", "WARN")
            return
        end

        if maxR ~= s.currentCap then
            self:SetNotice(roller .. " rolled 1-" .. maxR .. " (expected 1-" .. s.currentCap .. ").", "WARN")
            if s.syncMode == "HOST" and NS.db and NS.db.announceChat and not isMe then
                NS.SafeSendChat(string.format("[DeathRoll] Wrong cap! Please /roll %d", s.currentCap), "WHISPER", s.opponentWhisper or roller)
            end
            return
        end

        self:ClearNotice()
        local cls = isMe and NS.GetPlayerClass() or s.opponentClass
        s.lastRoller = roller
        s.lastRoll = roll
        s.rollCount = s.rollCount + 1
        s.turnStartTime = GetTime()
        table.insert(s.rollHistory, 1, { player = roller, roll = roll, cap = maxR, classFile = cls })

        if roll == 1 then
            local roundWinner = isMe and s.opponent or me
            if s.bestOf3 then
                if NS.SamePlayer(roundWinner, me) then
                    s.bo3MyWins = s.bo3MyWins + 1
                else
                    s.bo3OppWins = s.bo3OppWins + 1
                end
                if s.bo3MyWins < 2 and s.bo3OppWins < 2 then
                    -- Next round in Best of 3!
                    s.currentCap = s.startCap
                    s.currentTurn = roller -- loser of previous round starts next round
                    s.turnStartTime = GetTime()
                    self:SetNotice(string.format("%s takes the round! Series: %d - %d (Bo3). Next: /roll %d", roundWinner, s.bo3MyWins, s.bo3OppWins, s.startCap), "OK")
                    if s.isHost ~= false then
                        local scoreMsg = string.format("[DeathRoll Bo3] %s rolled 1! Score: %s %d - %d %s. Next round: /roll %d", roller, me, s.bo3MyWins, s.bo3OppWins, s.opponent, s.startCap)
                        if NS.IsInInstanceGroup() or IsInRaid() or IsInGroup() then
                            local ch = NS.GetBestGroupChannel()
                            if ch then NS.SafeSendChat(scoreMsg, ch) end
                        elseif s.opponentWhisper or s.opponent then
                            NS.SafeSendChat(scoreMsg, "WHISPER", s.opponentWhisper or s.opponent)
                        end
                    end
                    self:ResolveSideBetsForOutcome(roundWinner, roller, false, string.format("%d-%d", s.bo3MyWins, s.bo3OppWins))
                    if NS.UI and NS.UI.RefreshAll then NS.UI:RefreshAll() end
                    return
                end
            end
            self:FinishDuel(roundWinner, roller)
        else
            s.currentCap = roll
            s.currentTurn = isMe and s.opponent or me
            if roll <= 25 then
                NS.PlaySoundSafe(SOUNDKIT and SOUNDKIT.RAID_WARNING)
            else
                NS.PlaySoundSafe(SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
            end
            if s.syncMode == "HOST" and NS.db and NS.db.announceChat and not NS.SamePlayer(s.currentTurn, me) then
                NS.SafeSendChat(string.format("[DeathRoll] Your turn! /roll %d", s.currentCap), "WHISPER", s.opponentWhisper or s.currentTurn)
            end
            if NS.UI and NS.UI.RefreshAll then NS.UI:RefreshAll() end
        end

    elseif activeMode == "GROUP" then
        -- Elimination Round stage: every alive player rolls 1-startCap once
        if s.groupMode == "ELIMINATION" and s.elimStage == "ELIM_ROUND" then
            if maxR ~= s.startCap then return end
            for _, p in ipairs(s.roster) do
                if p.alive and NS.SamePlayer(p.name, roller) and p.roundRoll == nil then
                    p.roundRoll = roll
                    p.lastRoll = roll
                    s.lastRoller = roller
                    s.lastRoll = roll
                    s.rollCount = s.rollCount + 1
                    table.insert(s.rollHistory, 1, { player = roller, roll = roll, cap = maxR, classFile = p.classFile })
                    if #self:GetPendingElimPlayers() == 0 then
                        self:EvaluateEliminationRound()
                    else
                        if NS.UI and NS.UI.RefreshAll then NS.UI:RefreshAll() end
                    end
                    return
                end
            end
            return
        end

        -- Standard turn-based Death Roll (Last One Standing, Loser Pays All, or Elimination Final 2)
        if not NS.SamePlayer(roller, s.currentTurn) then return end
        if maxR ~= s.currentCap then
            self:SetNotice(roller .. " rolled 1-" .. maxR .. " (expected 1-" .. s.currentCap .. ").", "WARN")
            return
        end

        self:ClearNotice()
        local activePlayer = s.roster[s.turnIndex]
        if activePlayer then activePlayer.lastRoll = roll end
        s.lastRoller = roller
        s.lastRoll = roll
        s.rollCount = s.rollCount + 1
        s.turnStartTime = GetTime()
        table.insert(s.rollHistory, 1, {
            player = roller,
            roll = roll,
            cap = maxR,
            classFile = activePlayer and activePlayer.classFile,
        })

        if roll == 1 then
            if s.groupMode == "LOSER_PAYS_ALL" then
                self:FinishGroupLoserPaysAll(roller)
            else
                if activePlayer then activePlayer.alive = false end
                local aliveList = {}
                for _, p in ipairs(s.roster) do
                    if p.alive then aliveList[#aliveList + 1] = p end
                end
                if #aliveList <= 1 then
                    self:FinishGroupLastStanding(aliveList[1] and aliveList[1].name or NS.GetPlayerName())
                else
                    s.currentCap = s.startCap
                    self:AdvanceGroupTurn()
                    self:SetNotice(roller .. " rolled 1 and is OUT! Reset to 1-" .. s.startCap .. ".", "ERR")
                    if NS.db and NS.db.announceChat then
                        NS.SafeSendChat(string.format(
                            "[DeathRoll] %s rolled 1 and is ELIMINATED! %s starts fresh: /roll %d",
                            roller, s.currentTurn, s.startCap
                        ), NS.GetActiveGroupOnlyChannel())
                    end
                    if NS.UI and NS.UI.RefreshAll then NS.UI:RefreshAll() end
                end
            end
        else
            s.currentCap = roll
            self:AdvanceGroupTurn()
            if NS.db and NS.db.announceChat then
                NS.SafeSendChat(string.format("[DeathRoll] %s's turn: /roll %d", s.currentTurn, s.currentCap), NS.GetActiveGroupOnlyChannel())
            end
            if NS.UI and NS.UI.RefreshAll then NS.UI:RefreshAll() end
        end
    end
end

function Engine:AdvanceGroupTurn()
    local s = self.state
    local count = #s.roster
    if count == 0 then return end
    for step = 1, count do
        local idx = ((s.turnIndex - 1 + step) % count) + 1
        if s.roster[idx] and s.roster[idx].alive then
            s.turnIndex = idx
            s.currentTurn = s.roster[idx].name
            return
        end
    end
end

function Engine:FinishDuel(winner, loser)
    local s = self.state
    local me = NS.GetPlayerName()
    local iWon = NS.SamePlayer(winner, me)

    s.phase = "PAYOUT"
    s.currentCap = 1
    s.winner = winner
    s.loser = loser
    local wDisp = self:GetWagerLabel(false)
    s.payoutSummary = string.format("%s owes %s %s", loser, winner, wDisp)

    local entry = NS.RecordMatch({
        opponent = s.opponent,
        wager = s.wager,
        wagerItem = s.wagerItem,
        cap = s.startCap,
        won = iWon,
        mode = (s.wagerItem and ("1v1 (" .. s.wagerItem .. ")")) or (s.bestOf3 and "1v1 (Bo3)" or "1v1"),
        paid = (s.wager == 0),
        rolls = s.rollCount,
    })
    s.activeLedgerId = entry and entry.id or nil

    NS.PlaySoundSafe(SOUNDKIT and (iWon and SOUNDKIT.UI_EPICLOOT_TOAST or SOUNDKIT.IG_QUEST_ABANDON))

    if s.isHost ~= false then
        local winMsg
        if s.bestOf3 then
            local wScore = iWon and (s.bo3MyWins or 2) or (s.bo3OppWins or 2)
            local lScore = iWon and (s.bo3OppWins or 0) or (s.bo3MyWins or 0)
            winMsg = string.format("[DeathRoll] WINNER (Best of 3): %s wins %s from %s (%d-%d)!", winner, wDisp, loser, wScore, lScore)
        else
            winMsg = string.format("[DeathRoll] WINNER: %s wins %s from %s (%s rolled 1)!", winner, wDisp, loser, loser)
        end
        if NS.IsInInstanceGroup() or IsInRaid() or IsInGroup() then
            local ch = NS.GetBestGroupChannel()
            if ch then NS.SafeSendChat(winMsg, ch) end
        elseif s.opponentWhisper or s.opponent then
            NS.SafeSendChat(winMsg, "WHISPER", s.opponentWhisper or s.opponent)
        end
    end

    local bo3ScoreStr = nil
    if s.bestOf3 then
        local wScore = iWon and (s.bo3MyWins or 2) or (s.bo3OppWins or 2)
        local lScore = iWon and (s.bo3OppWins or 0) or (s.bo3MyWins or 0)
        bo3ScoreStr = string.format("%d-%d", wScore, lScore)
    end
    self:ResolveSideBetsForOutcome(winner, loser, true, bo3ScoreStr)
    if NS.UI and NS.UI.RefreshAll then NS.UI:RefreshAll() end
    if NS.Trade and NS.Trade.UpdateHUD then NS.Trade:UpdateHUD() end
end

function Engine:FinishGroupLastStanding(winner)
    local s = self.state
    local me = NS.GetPlayerName()
    local iWon = NS.SamePlayer(winner, me)
    local gw = s.groupWager or 1
    local pot = gw * math.max(1, (#s.roster - 1))

    s.phase = "PAYOUT"
    s.currentCap = 1
    s.winner = winner
    s.loser = "Table"
    s.payoutSummary = string.format("%s wins %s (%s each)", winner, NS.FormatGold(pot), NS.FormatGold(gw))

    local modeShort = (s.groupMode == "ELIMINATION") and "Group (Elim)" or "Group (LOS)"
    if iWon then
        -- Record individual unpaid entries per loser so Net Debts & Trade Verification work per player!
        for _, p in ipairs(s.roster) do
            if not NS.SamePlayer(p.name, me) then
                local e = NS.RecordMatch({
                    opponent = p.name,
                    wager = gw,
                    cap = s.startCap,
                    won = true,
                    mode = modeShort,
                    paid = (gw == 0),
                    rolls = s.rollCount,
                })
                s.activeLedgerId = e and e.id or s.activeLedgerId
            end
        end
    else
        local e = NS.RecordMatch({
            opponent = winner,
            wager = gw,
            cap = s.startCap,
            won = false,
            mode = modeShort,
            paid = (gw == 0),
            rolls = s.rollCount,
        })
        s.activeLedgerId = e and e.id or nil
    end

    NS.PlaySoundSafe(SOUNDKIT and (iWon and SOUNDKIT.UI_EPICLOOT_TOAST or SOUNDKIT.IG_QUEST_ABANDON))
    local ch = self:GetGroupChannel()
    if ch then
        NS.SafeSendChat(string.format(
            "[DeathRoll] %s is the WINNER! Everyone pays %s (%s total pot)!",
            winner, NS.FormatGold(gw), NS.FormatGold(pot)
        ), ch)
    end
    self:ResolveSideBetsForOutcome(winner, nil, true, nil)
    if NS.UI and NS.UI.RefreshAll then NS.UI:RefreshAll() end
end

function Engine:FinishGroupLoserPaysAll(loser)
    local s = self.state
    local me = NS.GetPlayerName()
    local iLost = NS.SamePlayer(loser, me)
    local gw = s.groupWager or 1
    local total = gw * math.max(1, (#s.roster - 1))

    s.phase = "PAYOUT"
    s.currentCap = 1
    s.winner = "Table"
    s.loser = loser
    s.payoutSummary = string.format("%s pays %s to everyone (%s total)", loser, NS.FormatGold(gw), NS.FormatGold(total))

    if iLost then
        for _, p in ipairs(s.roster) do
            if not NS.SamePlayer(p.name, me) then
                local e = NS.RecordMatch({
                    opponent = p.name,
                    wager = gw,
                    cap = s.startCap,
                    won = false,
                    mode = "Group (LPA)",
                    paid = (gw == 0),
                    rolls = s.rollCount,
                })
                s.activeLedgerId = e and e.id or s.activeLedgerId
            end
        end
    else
        local e = NS.RecordMatch({
            opponent = loser,
            wager = gw,
            cap = s.startCap,
            won = true,
            mode = "Group (LPA)",
            paid = (gw == 0),
            rolls = s.rollCount,
        })
        s.activeLedgerId = e and e.id or nil
    end

    local ch = self:GetGroupChannel()
    if ch then
        NS.SafeSendChat(string.format(
            "[DeathRoll] %s rolled 1 and pays %s to every player (%s total)!",
            loser, NS.FormatGold(gw), NS.FormatGold(total)
        ), ch)
    end
    self:ResolveSideBetsForOutcome(nil, loser, true, nil)
    if NS.UI and NS.UI.RefreshAll then NS.UI:RefreshAll() end
end

--------------------------------------------------------------------------------
-- Side Bets (1-to-1 Matched Spectator & Player Bets)
--------------------------------------------------------------------------------
function Engine:SetSideBetWager(amount)
    local raw = tostring(amount or ""):match("^%s*(.-)%s*$")
    local numStr = raw:match("^(%d+)[gG]?$")
    if raw ~= "" and not numStr then
        self.state.sideBetWager = 0
        self.state.sideBetItem = raw
    else
        local n = math.floor(tonumber(numStr) or 0)
        if n < 0 then n = 0 end
        self.state.sideBetItem = nil
        self.state.sideBetWager = n
    end
    if NS.UI and NS.UI.RefreshAll then NS.UI:RefreshAll() end
end

function Engine:SetSideBetScope(scope)
    if scope ~= "BO3_ALL" and scope ~= "BO3_ROUND" then
        scope = "SINGLE"
    end
    self.state.sideBetScope = scope
    if NS.UI and NS.UI.RefreshAll then NS.UI:RefreshAll() end
end

function Engine:GetSideBetScopeShort(scope, bet)
    if scope == "BO3_ALL" then
        if bet and ((bet.backedWins or 0) > 0 or (bet.oppWins or 0) > 0) then
            return string.format("Bo3 %d-%d", bet.backedWins or 0, bet.oppWins or 0)
        end
        return "Bo3 Full"
    elseif scope == "BO3_ROUND" then
        local rd = (bet and bet.roundNum) or 1
        if bet and bet.status == "LOCKED" then
            return string.format("Bo3 Rd %d", rd)
        end
        return "Bo3/Rd"
    end
    return "1 Rd"
end

function Engine:FindSideBet(betId)
    for idx, b in ipairs(self.state.sideBets) do
        if b.id == betId then return b, idx end
    end
    return nil, nil
end

function Engine:PostSideBet(backingInput, wagerInput, scopeInput)
    local okGrp, grpErr = self:CanUseDRInGroup()
    if not okGrp then
        self:SetNotice(grpErr, "ERR")
        return
    end
    local s = self.state
    local backing = NS.ResolvePlayerName(backingInput or s.sideBetBacking)
    if not backing or backing == "" then
        self:SetNotice("Enter or target a player to back for your Side Bet.", "WARN")
        return
    end
    if wagerInput ~= nil then
        self:SetSideBetWager(wagerInput)
    end
    local wager = tonumber(s.sideBetWager) or 0
    local wagerItem = s.sideBetItem
    if wager == 0 and (not wagerItem or wagerItem == "") then
        self:SetNotice("Enter a gold amount or Item for your Side Bet.", "WARN")
        return
    end

    local scope = scopeInput or s.sideBetScope or "SINGLE"
    if scope ~= "BO3_ALL" and scope ~= "BO3_ROUND" then scope = "SINGLE" end

    local ch = NS.GetBestGroupChannel()
    local me = NS.GetPlayerName()
    local betId = tostring(time()) .. "_" .. tostring(math.random(1000, 9999))
    local bet = {
        id = betId,
        maker = me,
        backing = backing,
        wager = wager,
        wagerItem = wagerItem,
        scope = scope,
        roundNum = 1,
        backedWins = 0,
        oppWins = 0,
        status = "OPEN",
        taker = nil,
        winner = nil,
        loser = nil,
        settledLabel = nil,
        channel = ch,
        createdAt = GetTime(),
    }
    table.insert(s.sideBets, 1, bet)
    while #s.sideBets > 12 do
        table.remove(s.sideBets)
    end

    local wDisp = (wagerItem and wagerItem ~= "") and wagerItem or NS.FormatGold(wager)
    if ch then
        NS.Comm:SendGroup(ch, "SB_POST", betId, backing, tostring(wager), tostring(wagerItem or ""), scope)
        local chatMsg
        if scope == "BO3_ALL" then
            chatMsg = string.format('[DeathRoll Side Bet (Bo3 Full)] %s bets %s on %s to WIN the Best of 3 — type "take" in chat to match!', me, wDisp, backing)
        elseif scope == "BO3_ROUND" then
            chatMsg = string.format('[DeathRoll Side Bet (Bo3 Each Round)] %s bets %s/rd on %s EVERY ROUND — type "take" in chat to match!', me, wDisp, backing)
        else
            chatMsg = string.format('[DeathRoll Side Bet] %s bets %s on %s to WIN — type "take" in chat to match!', me, wDisp, backing)
        end
        NS.SafeSendChat(chatMsg, ch)
        self:SetNotice("Side Bet posted (" .. wDisp .. " on " .. backing .. " — " .. self:GetSideBetScopeShort(scope) .. ")!", "OK")
    else
        self:SetNotice("Local Side Bet added (join Party/Raid/Guild to broadcast).", "INFO")
    end
    if NS.LogDebug then NS.LogDebug("SIDEBET", "Posted " .. wDisp .. " on " .. backing .. " scope=" .. scope) end
    if NS.UI and NS.UI.RefreshAll then NS.UI:RefreshAll() end
end

function Engine:OnRemoteSideBetPost(betId, maker, backing, wager, wagerItem, channel, scope)
    if NS.IsBlacklisted(maker) then
        if NS.LogDebug then NS.LogDebug("BLACKLIST", "Blocked Side Bet from " .. tostring(maker)) end
        return
    end
    if not self:IsSenderAllowedInGroup(maker) then
        if NS.LogDebug then NS.LogDebug("GROUPLOCK", "Blocked Side Bet from non-leader/assist " .. tostring(maker)) end
        return
    end
    if self:FindSideBet(betId) then return end
    if scope ~= "BO3_ALL" and scope ~= "BO3_ROUND" then scope = "SINGLE" end
    local bet = {
        id = betId,
        maker = maker,
        backing = backing,
        wager = wager or 0,
        wagerItem = wagerItem,
        scope = scope,
        roundNum = 1,
        backedWins = 0,
        oppWins = 0,
        status = "OPEN",
        taker = nil,
        winner = nil,
        loser = nil,
        settledLabel = nil,
        channel = channel or NS.GetBestGroupChannel(),
        createdAt = GetTime(),
    }
    table.insert(self.state.sideBets, 1, bet)
    while #self.state.sideBets > 12 do
        table.remove(self.state.sideBets)
    end
    if NS.LogDebug then NS.LogDebug("SIDEBET", "Received open bet from " .. tostring(maker) .. " on " .. tostring(backing) .. " scope=" .. scope) end
    if self.state.phase ~= "LIVE" and not NS.IsBlockingAllInvites() and NS.UI and NS.UI.ShowSideBetToast then
        NS.UI:ShowSideBetToast(bet)
    end
    if NS.UI and NS.UI.RefreshAll then NS.UI:RefreshAll() end
end

function Engine:TakeSideBet(betId)
    local okGrp, grpErr = self:CanUseDRInGroup()
    if not okGrp then
        self:SetNotice(grpErr, "ERR")
        return
    end
    local bet = self:FindSideBet(betId)
    if not bet or bet.status ~= "OPEN" then return end
    if NS.IsBlacklisted(bet.maker) then
        self:SetNotice("Cannot match Side Bet — " .. bet.maker .. " is on your Blacklist.", "ERR")
        return
    end
    local me = NS.GetPlayerName()
    if NS.SamePlayer(bet.maker, me) then
        self:SetNotice("You cannot take your own Side Bet.", "WARN")
        return
    end
    bet.status = "LOCKED"
    bet.taker = me
    local ch = bet.channel or NS.GetBestGroupChannel()
    local wDisp = (bet.wagerItem and bet.wagerItem ~= "") and bet.wagerItem or NS.FormatGold(bet.wager)
    local scopeTag = (bet.scope == "BO3_ALL" and " (Bo3 Full)") or (bet.scope == "BO3_ROUND" and " (Bo3 Each Rd)") or ""
    if ch then
        NS.Comm:SendGroup(ch, "SB_TAKE", bet.id, me)
        NS.SafeSendChat(string.format(
            "[DeathRoll Side Bet] LOCKED%s! %s (backing %s) vs %s for %s!",
            scopeTag, bet.maker, bet.backing, me, wDisp
        ), ch)
    end
    self:SetNotice("Matched " .. bet.maker .. "'s " .. wDisp .. " Side Bet" .. scopeTag .. " (against " .. bet.backing .. ")!", "OK")
    if NS.LogDebug then NS.LogDebug("SIDEBET", "Took bet " .. tostring(bet.id) .. " vs " .. tostring(bet.maker)) end
    if NS.UI and NS.UI.RefreshAll then NS.UI:RefreshAll() end
end

function Engine:OnRemoteSideBetTake(betId, taker)
    if NS.IsBlacklisted(taker) then return end
    local bet = self:FindSideBet(betId)
    if not bet or bet.status ~= "OPEN" then return end
    if NS.SamePlayer(bet.maker, taker) then return end
    bet.status = "LOCKED"
    bet.taker = taker
    if NS.SamePlayer(bet.maker, NS.GetPlayerName()) then
        local wDisp = (bet.wagerItem and bet.wagerItem ~= "") and bet.wagerItem or NS.FormatGold(bet.wager)
        NS.Print(string.format("%s matched your %s Side Bet on %s!", taker, wDisp, bet.backing))
        NS.PlaySoundSafe(SOUNDKIT and SOUNDKIT.TELL_MESSAGE)
    end
    if NS.UI and NS.UI.RefreshAll then NS.UI:RefreshAll() end
end

function Engine:CancelSideBet(betId)
    local bet, idx = self:FindSideBet(betId)
    if not bet then return end
    local ch = bet.channel or NS.GetBestGroupChannel()
    table.remove(self.state.sideBets, idx)
    if ch and bet.status == "OPEN" then
        NS.Comm:SendGroup(ch, "SB_CANCEL", betId)
    end
    if NS.UI and NS.UI.RefreshAll then NS.UI:RefreshAll() end
end

function Engine:DismissSideBet(betId)
    local bet, idx = self:FindSideBet(betId)
    if not bet then return end
    table.remove(self.state.sideBets, idx)
    if NS.UI and NS.UI.RefreshAll then NS.UI:RefreshAll() end
end

function Engine:ClearSettledSideBets()
    local s = self.state
    for i = #s.sideBets, 1, -1 do
        if s.sideBets[i].status == "SETTLED" then
            table.remove(s.sideBets, i)
        end
    end
    if NS.UI and NS.UI.RefreshAll then NS.UI:RefreshAll() end
end

function Engine:OnRemoteSideBetCancel(betId, sender)
    local bet, idx = self:FindSideBet(betId)
    if not bet or bet.status ~= "OPEN" then return end
    if NS.SamePlayer(bet.maker, sender) then
        table.remove(self.state.sideBets, idx)
        if NS.UI and NS.UI.RefreshAll then NS.UI:RefreshAll() end
    end
end

function Engine:SettleSideBet(betId, backingWon, opts)
    local bet, idx = self:FindSideBet(betId)
    if not bet or bet.status ~= "LOCKED" or not bet.taker then return end
    opts = opts or {}

    local me = NS.GetPlayerName()
    local sbWinner = backingWon and bet.maker or bet.taker
    local sbLoser = backingWon and bet.taker or bet.maker
    local wDisp = (bet.wagerItem and bet.wagerItem ~= "") and bet.wagerItem or NS.FormatGold(bet.wager)
    local roundLabel = opts.roundLabel
    local tagStr = (roundLabel and roundLabel ~= "") and (" (" .. roundLabel .. ")") or ""

    if opts.keepRecurring then
        -- Keep the locked bet active for the next round of Best of 3, and insert a visible SETTLED payout card for this round
        bet.roundNum = (bet.roundNum or 1) + 1
        local paidCard = {
            id = bet.id .. "_r" .. tostring(bet.roundNum - 1) .. "_" .. tostring(math.random(10, 99)),
            maker = bet.maker,
            taker = bet.taker,
            backing = bet.backing,
            wager = bet.wager,
            wagerItem = bet.wagerItem,
            scope = bet.scope,
            roundNum = bet.roundNum - 1,
            status = "SETTLED",
            winner = sbWinner,
            loser = sbLoser,
            settledLabel = roundLabel,
            channel = bet.channel,
            createdAt = GetTime(),
        }
        table.insert(self.state.sideBets, idx + 1, paidCard)
        while #self.state.sideBets > 12 do
            table.remove(self.state.sideBets)
        end
    else
        -- Keep the settled bet visible so players clearly see who collects from who until dismissed
        bet.status = "SETTLED"
        bet.winner = sbWinner
        bet.loser = sbLoser
        bet.settledLabel = roundLabel
        bet.settledAt = GetTime()
    end

    local iAmMaker = NS.SamePlayer(bet.maker, me)
    local iAmTaker = NS.SamePlayer(bet.taker, me)
    if iAmMaker or iAmTaker then
        local iWon = NS.SamePlayer(sbWinner, me)
        local other = iAmMaker and bet.taker or bet.maker
        local modeLabel = (bet.wagerItem and ("Side Bet (" .. bet.wagerItem .. ")")) or ("Side Bet" .. tagStr)
        NS.RecordMatch({
            opponent = other,
            wager = bet.wager,
            wagerItem = bet.wagerItem,
            cap = 1000,
            won = iWon,
            mode = modeLabel,
            paid = (bet.wager == 0),
            rolls = 0,
        })
        if iWon then
            NS.Print(string.format("Side Bet WON%s! YOU collect %s from %s (backed %s). Added to Net Debts.", tagStr, wDisp, other, bet.backing))
            NS.PlaySoundSafe(SOUNDKIT and SOUNDKIT.LEVELUP)
        else
            NS.Print(string.format("Side Bet LOST%s! %s collects %s from YOU (backed %s). Added to Net Debts.", tagStr, other, wDisp, bet.backing))
            NS.PlaySoundSafe(SOUNDKIT and SOUNDKIT.IG_QUEST_FAILED)
        end
    else
        NS.Print(string.format("Side Bet%s: %s collects %s from %s (backed %s).", tagStr, sbWinner, wDisp, sbLoser, bet.backing))
    end

    self:SetNotice(string.format("Side Bet%s: %s collects %s from %s!", tagStr, sbWinner, wDisp, sbLoser), "OK")

    if iAmMaker then
        local ch = bet.channel or NS.GetBestGroupChannel()
        if ch then
            NS.SafeSendChat(string.format(
                "[DeathRoll Side Bet%s] %s collects %s from %s! (backed %s)",
                tagStr, sbWinner, wDisp, sbLoser, bet.backing
            ), ch)
        end
    end

    if NS.LogDebug then NS.LogDebug("SIDEBET", string.format("Settled%s: %s collects %s from %s", tagStr, tostring(sbWinner), wDisp, tostring(sbLoser))) end
    if NS.Trade and NS.Trade.UpdateHUD then NS.Trade:UpdateHUD() end
    if NS.UI and NS.UI.RefreshAll then NS.UI:RefreshAll() end
end

function Engine:ManualSettleSideBet(betId, backingWon)
    local bet = self:FindSideBet(betId)
    if not bet or bet.status ~= "LOCKED" or not bet.taker then return end
    local scope = bet.scope or "SINGLE"
    if scope == "BO3_ROUND" then
        if backingWon then
            bet.backedWins = (bet.backedWins or 0) + 1
        else
            bet.oppWins = (bet.oppWins or 0) + 1
        end
        local rdLabel = "Rd " .. tostring(bet.roundNum or 1)
        local finished = (bet.backedWins >= 2) or (bet.oppWins >= 2) or ((bet.roundNum or 1) >= 3)
        self:SettleSideBet(bet.id, backingWon, { roundLabel = rdLabel, keepRecurring = not finished })
    elseif scope == "BO3_ALL" then
        self:SettleSideBet(bet.id, backingWon, { roundLabel = "Bo3 Full", keepRecurring = false })
    else
        self:SettleSideBet(bet.id, backingWon, { keepRecurring = false })
    end
end

function Engine:ResolveSideBetsForOutcome(winner, loser, isSeriesFinal, explicitScoreStr)
    local toProcess = {}
    for _, bet in ipairs(self.state.sideBets) do
        if bet.status == "LOCKED" and bet.taker then
            if winner and NS.SamePlayer(bet.backing, winner) then
                toProcess[#toProcess + 1] = { id = bet.id, won = true }
            elseif loser and NS.SamePlayer(bet.backing, loser) then
                toProcess[#toProcess + 1] = { id = bet.id, won = false }
            end
        end
    end
    for _, item in ipairs(toProcess) do
        local bet = self:FindSideBet(item.id)
        if bet and bet.status == "LOCKED" then
            local scope = bet.scope or "SINGLE"
            if scope == "SINGLE" then
                self:SettleSideBet(bet.id, item.won, { keepRecurring = false })
            elseif scope == "BO3_ALL" then
                if item.won then
                    bet.backedWins = (bet.backedWins or 0) + 1
                else
                    bet.oppWins = (bet.oppWins or 0) + 1
                end
                local finished = isSeriesFinal or (bet.backedWins >= 2) or (bet.oppWins >= 2)
                if finished then
                    local scoreStr = explicitScoreStr or string.format("%d-%d", bet.backedWins, bet.oppWins)
                    self:SettleSideBet(bet.id, item.won, { roundLabel = "Bo3 " .. scoreStr, keepRecurring = false })
                else
                    bet.roundNum = (bet.roundNum or 1) + 1
                    NS.Print(string.format("Side Bet (Bo3 Full) stays LIVE: %s %d-%d.", bet.backing, bet.backedWins, bet.oppWins))
                end
            elseif scope == "BO3_ROUND" then
                if item.won then
                    bet.backedWins = (bet.backedWins or 0) + 1
                else
                    bet.oppWins = (bet.oppWins or 0) + 1
                end
                local rdLabel = "Rd " .. tostring(bet.roundNum or 1)
                local finished = isSeriesFinal or (bet.backedWins >= 2) or (bet.oppWins >= 2) or ((bet.roundNum or 1) >= 3)
                self:SettleSideBet(bet.id, item.won, { roundLabel = rdLabel, keepRecurring = not finished })
            end
        end
    end
    if NS.UI and NS.UI.RefreshAll then NS.UI:RefreshAll() end
end

function Engine:ResolveSideBetsForMatch(winner, loser)
    self:ResolveSideBetsForOutcome(winner, loser, true, nil)
end

--------------------------------------------------------------------------------
-- Chat Listener (Group "1" to Join + Optional "deathroll 50g" Detector)
--------------------------------------------------------------------------------
function Engine:HandleChatMessage(msg, sender, event)
    local safeMsg = NS.SafeString(msg)
    local safeSender = NS.StripRealm(sender)
    if not safeMsg or not safeSender then return end

    if NS.IsBlacklisted(safeSender) then
        local t = safeMsg:match("^%s*(.-)%s*$")
        local lt = t:lower()
        local isDirectChallenge = t:match("^%[DeathRoll%]%s+Challenging%s+(.-)%s+for%s+")
        local isTargetedMe = isDirectChallenge and ((event == "CHAT_MSG_WHISPER" and isDirectChallenge:lower() == "you") or NS.SamePlayer(isDirectChallenge, NS.GetPlayerName()))
        local isJoinMyGroup = self.state.groupOpen and (lt == "1" or lt == "+" or lt == "!join")
        local isWhisperDR = (event == "CHAT_MSG_WHISPER") and (lt:find("deathroll") or lt:find("death roll") or lt:match("^dr%s+"))
        if isTargetedMe or isJoinMyGroup or isWhisperDR then
            NS.SendBlacklistShame(safeSender, NS.SafeString(sender))
        end
        return
    end

    -- Chat-fallback sync for Raid/Party Leader/Assist Lock messages
    if not NS.SamePlayer(safeSender, NS.GetPlayerName()) and NS.IsInAnyGroup() then
        if safeMsg:find("^%[DeathRoll%] Group Death Roll is now LOCKED by ") then
            self:OnRemoteGroupLock(safeSender, true)
            return
        elseif safeMsg:find("^%[DeathRoll%] Group Death Roll is now UNLOCKED by ") then
            self:OnRemoteGroupLock(safeSender, false)
            return
        end
    end

    if NS.IsBlockingAllInvites() and not NS.SamePlayer(safeSender, NS.GetPlayerName()) then
        local t = safeMsg:match("^%s*(.-)%s*$")
        local lt = t:lower()
        local isDirectChallenge = t:match("^%[DeathRoll%]%s+Challenging%s+(.-)%s+for%s+")
        local isTargetedMe = isDirectChallenge and ((event == "CHAT_MSG_WHISPER" and isDirectChallenge:lower() == "you") or NS.SamePlayer(isDirectChallenge, NS.GetPlayerName()))
        local isWhisperDR = (event == "CHAT_MSG_WHISPER") and (lt:find("deathroll") or lt:find("death roll") or lt:match("^dr%s+"))
        if isTargetedMe or isWhisperDR then
            if NS.LogDebug then NS.LogDebug("BLOCKALL", "Blocked chat/whisper DR invite from " .. tostring(safeSender)) end
            NS.SendBlockAllShame(safeSender, NS.SafeString(sender))
            return
        end
    end

    if self:IsGroupLockActive() and not NS.SamePlayer(safeSender, NS.GetPlayerName()) and not NS.IsSenderGroupLeaderOrAssist(safeSender) then
        local t = safeMsg:match("^%s*(.-)%s*$")
        local lt = t:lower()
        local isDirectChallenge = t:match("^%[DeathRoll%]%s+Challenging%s+(.-)%s+for%s+")
        local isTargetedMe = isDirectChallenge and ((event == "CHAT_MSG_WHISPER" and isDirectChallenge:lower() == "you") or NS.SamePlayer(isDirectChallenge, NS.GetPlayerName()))
        local isWhisperDR = (event == "CHAT_MSG_WHISPER") and (lt:find("deathroll") or lt:find("death roll") or lt:match("^dr%s+"))
        if isTargetedMe or isWhisperDR then
            if NS.LogDebug then NS.LogDebug("GROUPLOCK", "Blocked chat/whisper DR from non-leader/assist " .. tostring(safeSender)) end
            if self.state.groupLockedBy and NS.Comm then
                NS.Comm:SendDirect(NS.SafeString(sender) or safeSender, "GRP_LOCK")
            end
            NS.SendGroupLockedNotice(safeSender, NS.SafeString(sender), self.state.groupLockedBy)
            return
        end
    end
    local trimmed = safeMsg:match("^%s*(.-)%s*$")
    local lowerTrim = trimmed:lower()

    -- Non-addon Side Bet matching: typing "take" in chat locks the most recent open side bet
    if (lowerTrim == "take" or lowerTrim == "!take" or lowerTrim == "bet") and #self.state.sideBets > 0 then
        local me = NS.GetPlayerName()
        for _, bet in ipairs(self.state.sideBets) do
            if bet.status == "OPEN" and not NS.SamePlayer(bet.maker, safeSender) then
                bet.status = "LOCKED"
                bet.taker = safeSender
                if NS.SamePlayer(bet.maker, me) then
                    local ch = bet.channel or NS.GetBestGroupChannel()
                    local wDisp = (bet.wagerItem and bet.wagerItem ~= "") and bet.wagerItem or NS.FormatGold(bet.wager)
                    if ch then
                        local scopeTag = (bet.scope == "BO3_ALL" and " (Bo3 Full)") or (bet.scope == "BO3_ROUND" and " (Bo3 Each Rd)") or ""
                        NS.Comm:SendGroup(ch, "SB_TAKE", bet.id, safeSender)
                        NS.SafeSendChat(string.format(
                            "[DeathRoll Side Bet] LOCKED%s! %s (backing %s) vs %s for %s!",
                            scopeTag, bet.maker, bet.backing, safeSender, wDisp
                        ), ch)
                    end
                    NS.Print(string.format("%s matched your %s Side Bet on %s!", safeSender, wDisp, bet.backing))
                    NS.PlaySoundSafe(SOUNDKIT and SOUNDKIT.TELL_MESSAGE)
                end
                if NS.UI and NS.UI.RefreshAll then NS.UI:RefreshAll() end
                return
            end
        end
    end

    if self.state.groupOpen then
        if lowerTrim == "1" or lowerTrim == "+" or lowerTrim == "!join" then
            self:AddToRoster(safeSender, NS.FindClassInGroup(safeSender))
            return
        elseif lowerTrim == "-1" or lowerTrim == "!leave" then
            self:RemoveFromRoster(safeSender)
            return
        end
    end

    if self.state.phase ~= "SETUP" or NS.SamePlayer(safeSender, NS.GetPlayerName()) then
        return
    end

    local lower = trimmed:lower()
    -- Skip if we already received a direct addon INVITE from this player moments ago
    if self.lastAddonInviteSender and NS.SamePlayer(self.lastAddonInviteSender, safeSender) and (GetTime() - (self.lastAddonInviteTime or 0)) < 4.0 then
        return
    end

    -- Always recognize explicit "[DeathRoll] Challenging <You/YourName/Other> for ..." addon challenges
    local targetInMsg = trimmed:match("^%[DeathRoll%]%s+Challenging%s+(.-)%s+for%s+")
    if targetInMsg then
        local gold = tonumber(lower:match("for%s+(%d+)%s*g")) or tonumber(lower:match("(%d+)%s*g")) or 0
        local rawWager = trimmed:match("for%s+(.-)%s+%(")
        local wagerItem = (gold == 0 and rawWager and rawWager ~= "" and not rawWager:match("^%d+[gG]?$")) and rawWager or nil
        local cap = tonumber(lower:match("%(1%-(%d+)%)")) or self.state.startCap or 1000
        local bo3 = (lower:find("best of 3", 1, true) ~= nil) or (lower:find("(bo3)", 1, true) ~= nil)
        local isForMe = (event == "CHAT_MSG_WHISPER" and targetInMsg:lower() == "you") or NS.SamePlayer(targetInMsg, NS.GetPlayerName())
        if isForMe then
            if NS.UI and NS.UI.ShowInviteToast then
                NS.UI:ShowInviteToast(safeSender, gold, cap, true, bo3, NS.SafeString(sender), wagerItem)
                NS.PlaySoundSafe(SOUNDKIT and SOUNDKIT.TELL_MESSAGE)
            end
        elseif targetInMsg:lower() ~= "you" and not NS.IsBlockingAllInvites() and self:CanUseDRInGroup() and self:IsSenderAllowedInGroup(safeSender) then
            local now = GetTime()
            local matchKey = NS.NormalizeName(safeSender) .. "|" .. NS.NormalizeName(targetInMsg)
            if self._lastSpecMatchKey ~= matchKey or (now - (self._lastSpecMatchTime or 0)) > 15 then
                self._lastSpecMatchKey = matchKey
                self._lastSpecMatchTime = now
                if NS.UI and NS.UI.ShowMatchSideBetInvite then
                    NS.UI:ShowMatchSideBetInvite(safeSender, targetInMsg, gold, wagerItem, cap, bo3)
                    NS.PlaySoundSafe(SOUNDKIT and SOUNDKIT.TELL_MESSAGE)
                end
            end
        end
        return
    end

    -- Also invite spectators to place Side Bets when a synced match starts between two other players
    local mP1, mP2 = trimmed:match("^%[DeathRoll%]%s+1v1 started:%s+(.-)%s+vs%s+(.-)%s+for%s+")
    if not mP1 then
        mP1, mP2 = trimmed:match("^%[DeathRoll%]%s+MATCH STARTED:%s+(.-)%s+vs%s+(.-)%s+for%s+")
    end
    if mP1 and mP2 then
        local me = NS.GetPlayerName()
        if not NS.SamePlayer(mP1, me) and not NS.SamePlayer(mP2, me) and not NS.IsBlockingAllInvites() and self:CanUseDRInGroup() and self:IsSenderAllowedInGroup(safeSender) then
            local gold = tonumber(lower:match("for%s+(%d+)%s*g")) or tonumber(lower:match("(%d+)%s*g")) or 0
            local rawWager = trimmed:match("for%s+(.-)%s+%(")
            local wagerItem = (gold == 0 and rawWager and rawWager ~= "" and not rawWager:match("^%d+[gG]?$")) and rawWager or nil
            local cap = tonumber(lower:match("%(1%-(%d+)%)")) or self.state.startCap or 1000
            local bo3 = (lower:find("best of 3", 1, true) ~= nil) or (lower:find("(bo3)", 1, true) ~= nil)
            local now = GetTime()
            local matchKey = NS.NormalizeName(mP1) .. "|" .. NS.NormalizeName(mP2)
            if self._lastSpecMatchKey ~= matchKey or (now - (self._lastSpecMatchTime or 0)) > 15 then
                self._lastSpecMatchKey = matchKey
                self._lastSpecMatchTime = now
                if NS.UI and NS.UI.ShowMatchSideBetInvite then
                    NS.UI:ShowMatchSideBetInvite(mP1, mP2, gold, wagerItem, cap, bo3)
                    NS.PlaySoundSafe(SOUNDKIT and SOUNDKIT.TELL_MESSAGE)
                end
            end
        end
        return
    end

    -- Never let any [DeathRoll...] addon announcement fall through to generic auto-detect
    if trimmed:find("^%[DeathRoll") then
        return
    end

    if NS.db and NS.db.autoDetectChat then
        if lower:find("deathroll") or lower:find("death roll") or lower:match("^dr%s+") then
            local gold = tonumber(lower:match("(%d+)%s*g")) or tonumber(lower:match("death%s*roll%s+(%d+)")) or tonumber(lower:match("^dr%s+(%d+)"))
            local cap = tonumber(lower:match("%(1%-(%d+)%)")) or self.state.startCap or 1000
            local bo3 = (lower:find("best of 3", 1, true) ~= nil) or (lower:find("bo3", 1, true) ~= nil)
            if gold and gold > 0 and NS.UI and NS.UI.ShowInviteToast then
                NS.UI:ShowInviteToast(safeSender, gold, cap, true, bo3, NS.SafeString(sender))
            end
        end
    end
end

--------------------------------------------------------------------------------
-- Init Event Registration
--------------------------------------------------------------------------------
function Engine:Init()
    if NS.db then
        self.state.wager = NS.db.defaultWager or 10
        self.state.startCap = NS.db.defaultCap or 1000
        self.state.currentCap = self.state.startCap
        self.state.groupMode = NS.db.groupMode or "LAST_STANDING"
        self.state.groupWager = 1
        self.state.groupChannel = NS.GetActiveGroupOnlyChannel()
    end

    local f = CreateFrame("Frame")
    f:RegisterEvent("CHAT_MSG_SYSTEM")
    f:RegisterEvent("PLAYER_TARGET_CHANGED")
    f:RegisterEvent("GROUP_ROSTER_UPDATE")
    f:RegisterEvent("CHAT_MSG_INSTANCE_CHAT")
    f:RegisterEvent("CHAT_MSG_INSTANCE_CHAT_LEADER")
    f:RegisterEvent("CHAT_MSG_PARTY")
    f:RegisterEvent("CHAT_MSG_PARTY_LEADER")
    f:RegisterEvent("CHAT_MSG_RAID")
    f:RegisterEvent("CHAT_MSG_RAID_LEADER")
    f:RegisterEvent("CHAT_MSG_GUILD")
    f:RegisterEvent("CHAT_MSG_WHISPER")

    f:SetScript("OnEvent", function(_, event, arg1, arg2)
        if event == "CHAT_MSG_SYSTEM" then
            local roller, roll, minR, maxR = NS.ParseSystemRoll(arg1)
            if roller then
                Engine:HandleSystemRoll(roller, roll, minR, maxR)
            end
        elseif event == "PLAYER_TARGET_CHANGED" then
            Engine:SyncOpponentFromTarget()
        elseif event == "GROUP_ROSTER_UPDATE" then
            if not NS.IsInAnyGroup() then
                Engine.state.groupLockedBy = nil
                Engine._queriedGroupLock = false
            else
                if Engine.state.groupLockedBy and NS.SamePlayer(Engine.state.groupLockedBy, NS.GetPlayerName()) and NS.IsPlayerGroupLeaderOrAssist() then
                    local now = GetTime()
                    if not Engine._lastLockBroadcast or (now - Engine._lastLockBroadcast) >= 5 then
                        Engine._lastLockBroadcast = now
                        local ch = NS.GetBestGroupChannel()
                        if ch and ch ~= "GUILD" and NS.Comm then
                            NS.Comm:SendGroup(ch, "GRP_LOCK")
                        end
                    end
                elseif not Engine._queriedGroupLock then
                    Engine._queriedGroupLock = true
                    local ch = NS.GetBestGroupChannel()
                    if ch and ch ~= "GUILD" and NS.Comm then
                        NS.Comm:SendGroup(ch, "GRP_LOCK_REQ")
                    end
                end
            end
            if NS.UI and NS.UI.RefreshAll then NS.UI:RefreshAll() end
        else
            Engine:HandleChatMessage(arg1, arg2, event)
        end
    end)

    C_Timer.After(2, function()
        if NS.IsInAnyGroup() and not Engine.state.groupLockedBy then
            Engine._queriedGroupLock = true
            local ch = NS.GetBestGroupChannel()
            if ch and ch ~= "GUILD" and NS.Comm then
                NS.Comm:SendGroup(ch, "GRP_LOCK_REQ")
            end
        end
    end)

    C_Timer.NewTicker(1, function()
        if Engine.state.phase == "LIVE" and NS.db and NS.db.turnTimerEnabled and Engine.state.turnStartTime > 0 then
            if NS.UI and NS.UI.UpdateTurnTimer then
                NS.UI:UpdateTurnTimer()
            end
        end
    end)
end
