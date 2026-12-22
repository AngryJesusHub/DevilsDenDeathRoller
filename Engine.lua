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
function Engine:StartDuelChallenge(forceHostMode)
    local s = self.state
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

function Engine:OnRemoteCancel(sender)
    if self.state.phase ~= "SETUP" and NS.SamePlayer(sender, self.state.opponent) then
        self:ResetToSetup(true)
        self:SetNotice(sender .. " cancelled the match.", "WARN")
    end
end

function Engine:OnIncomingInvite(challenger, wager, cap, first, bestOf3, replyTarget, wagerItem)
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

function Engine:HandleSystemRoll(roller, roll, minR, maxR)
    local s = self.state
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
    if NS.UI and NS.UI.RefreshAll then NS.UI:RefreshAll() end
end

--------------------------------------------------------------------------------
-- Chat Listener (Group "1" to Join + Optional "deathroll 50g" Detector)
--------------------------------------------------------------------------------
function Engine:HandleChatMessage(msg, sender, event)
    local safeMsg = NS.SafeString(msg)
    local safeSender = NS.StripRealm(sender)
    if not safeMsg or not safeSender then return end

    local trimmed = safeMsg:match("^%s*(.-)%s*$")

    if self.state.groupOpen then
        local lower = trimmed:lower()
        if lower == "1" or lower == "+" or lower == "!join" then
            self:AddToRoster(safeSender, NS.FindClassInGroup(safeSender))
            return
        elseif lower == "-1" or lower == "!leave" then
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

    -- Always recognize explicit "[DeathRoll] Challenging <You/YourName> for ..." addon challenges
    local targetInMsg = trimmed:match("^%[DeathRoll%]%s+Challenging%s+(.-)%s+for%s+")
    if targetInMsg then
        local isForMe = (event == "CHAT_MSG_WHISPER" and targetInMsg:lower() == "you") or NS.SamePlayer(targetInMsg, NS.GetPlayerName())
        if isForMe then
            local gold = tonumber(lower:match("for%s+(%d+)%s*g")) or tonumber(lower:match("(%d+)%s*g")) or 0
            local rawWager = trimmed:match("for%s+(.-)%s+%(")
            local wagerItem = (gold == 0 and rawWager and rawWager ~= "" and not rawWager:match("^%d+[gG]?$")) and rawWager or nil
            local cap = tonumber(lower:match("%(1%-(%d+)%)")) or self.state.startCap or 1000
            local bo3 = (lower:find("best of 3", 1, true) ~= nil) or (lower:find("(bo3)", 1, true) ~= nil)
            if NS.UI and NS.UI.ShowInviteToast then
                NS.UI:ShowInviteToast(safeSender, gold, cap, true, bo3, NS.SafeString(sender), wagerItem)
                NS.PlaySoundSafe(SOUNDKIT and SOUNDKIT.TELL_MESSAGE)
            end
            return
        end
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
            if NS.UI and NS.UI.RefreshAll then NS.UI:RefreshAll() end
        else
            Engine:HandleChatMessage(arg1, arg2, event)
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
