local _, NS = ...

local UI = {}
NS.UI = UI
UI.hiddenForCombat = false

--------------------------------------------------------------------------------
-- Modern Dark-Glass Palette & Widget Helpers
--------------------------------------------------------------------------------
local C = {
    bg         = { 0.05, 0.06, 0.09, 0.94 },
    card       = { 0.08, 0.10, 0.15, 0.92 },
    cardActive = { 0.10, 0.14, 0.22, 0.96 },
    border     = { 0.18, 0.22, 0.30, 1.00 },
    gold       = { 0.96, 0.77, 0.32, 1.00 },
    cyan       = { 0.22, 0.74, 0.97, 1.00 },
    emerald    = { 0.20, 0.83, 0.60, 1.00 },
    amber      = { 0.98, 0.75, 0.14, 1.00 },
    crimson    = { 0.97, 0.44, 0.44, 1.00 },
    muted      = { 0.58, 0.64, 0.72, 1.00 },
    text       = { 0.95, 0.96, 0.98, 1.00 },
}

local FLAT_BACKDROP = {
    bgFile = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\Buttons\\WHITE8X8",
    edgeSize = 1,
}

local function ApplyGlass(frame, bg, border)
    frame:SetBackdrop(FLAT_BACKDROP)
    local b = bg or C.card
    local e = border or C.border
    frame:SetBackdropColor(b[1], b[2], b[3], b[4])
    frame:SetBackdropBorderColor(e[1], e[2], e[3], e[4])
end

local function CreateButton(parent, width, height, label, bg, border)
    local btn = CreateFrame("Button", nil, parent, BackdropTemplateMixin and "BackdropTemplate")
    btn:SetSize(width, height)
    ApplyGlass(btn, bg or { 0.12, 0.15, 0.22, 0.95 }, border or C.border)
    btn.bgNormal = bg or { 0.12, 0.15, 0.22, 0.95 }
    btn.borderNormal = border or C.border

    local fs = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    fs:SetPoint("CENTER")
    fs:SetText(label or "")
    btn.text = fs

    btn:SetScript("OnEnter", function(self)
        if self:IsEnabled() then
            self:SetBackdropBorderColor(C.cyan[1], C.cyan[2], C.cyan[3], 1)
        end
    end)
    btn:SetScript("OnLeave", function(self)
        local br = self.borderNormal
        self:SetBackdropBorderColor(br[1], br[2], br[3], br[4])
    end)
    return btn
end

local function CreateInput(parent, width, height, numeric)
    local eb = CreateFrame("EditBox", nil, parent, BackdropTemplateMixin and "BackdropTemplate")
    eb:SetSize(width, height)
    ApplyGlass(eb, { 0.04, 0.05, 0.08, 0.98 }, C.border)
    eb:SetFontObject("GameFontHighlightSmall")
    eb:SetTextInsets(8, 8, 0, 0)
    eb:SetAutoFocus(false)
    if numeric then eb:SetNumeric(true) end
    eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    eb:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    return eb
end

local function SetToggleStyle(btn, active, activeLabel, inactiveLabel)
    if active then
        btn:SetBackdropColor(0.18, 0.24, 0.36, 0.98)
        btn:SetBackdropBorderColor(C.gold[1], C.gold[2], C.gold[3], 1)
        btn.borderNormal = C.gold
        btn.text:SetText("|cFFFFD100" .. activeLabel .. "|r")
    else
        btn:SetBackdropColor(0.10, 0.12, 0.18, 0.92)
        btn:SetBackdropBorderColor(C.border[1], C.border[2], C.border[3], 1)
        btn.borderNormal = C.border
        btn.text:SetText("|cFF94A3B8" .. (inactiveLabel or activeLabel) .. "|r")
    end
end

--------------------------------------------------------------------------------
-- Main Window Construction
--------------------------------------------------------------------------------
function UI:CreateMainWindow()
    local f = CreateFrame("Frame", "DevilsDenDeathRollerMainFrame", UIParent, BackdropTemplateMixin and "BackdropTemplate")
    f:SetSize(360, 452)
    f:SetPoint("CENTER")
    f:SetMovable(true)
    f:EnableMouse(true)
    f:SetClampedToScreen(true)
    f:RegisterForDrag("LeftButton")
    f:SetFrameStrata("HIGH")
    f:SetToplevel(true)
    ApplyGlass(f, C.bg, C.border)

    f:SetScript("OnDragStart", function(self)
        if InCombatLockdown and InCombatLockdown() then return end
        self:StartMoving()
    end)
    f:SetScript("OnDragStop", function(self)
        if InCombatLockdown and InCombatLockdown() then return end
        self:StopMovingOrSizing()
        local p, _, rp, x, y = self:GetPoint()
        if NS.db then NS.db.point = { p, rp, x, y } end
    end)

    if NS.db and NS.db.point then
        f:ClearAllPoints()
        f:SetPoint(NS.db.point[1], UIParent, NS.db.point[2], NS.db.point[3], NS.db.point[4])
    end

    local accent = f:CreateTexture(nil, "OVERLAY")
    accent:SetPoint("TOPLEFT", 1, -1)
    accent:SetPoint("TOPRIGHT", -1, -1)
    accent:SetHeight(2)
    accent:SetColorTexture(C.gold[1], C.gold[2], C.gold[3], 0.9)

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", 14, -12)
    title:SetText("|cFFFFD100Devils Den|r |cFFF1F5F9Death Roller|r")

    -- Sync Status Pill (crisp Texture dot — no missing-glyph Unicode characters)
    local syncPill = CreateFrame("Frame", nil, f, BackdropTemplateMixin and "BackdropTemplate")
    syncPill:SetSize(92, 18)
    syncPill:SetPoint("RIGHT", f, "TOPRIGHT", -34, -18)
    ApplyGlass(syncPill, C.card, C.border)
    syncPill.dot = syncPill:CreateTexture(nil, "OVERLAY")
    syncPill.dot:SetSize(6, 6)
    syncPill.dot:SetPoint("LEFT", 8, 0)
    syncPill.dot:SetColorTexture(C.muted[1], C.muted[2], C.muted[3], 1)
    syncPill.text = syncPill:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    syncPill.text:SetPoint("LEFT", syncPill.dot, "RIGHT", 6, 0)
    f.syncPill = syncPill

    local closeBtn = CreateButton(f, 20, 20, "×", { 0.15, 0.10, 0.12, 0.9 }, C.border)
    closeBtn:SetPoint("TOPRIGHT", -10, -8)
    closeBtn:SetScript("OnClick", function()
        if InCombatLockdown and InCombatLockdown() then
            NS.Print("Cannot close Devils Den Death Roller while in combat.")
            return
        end
        UI.hiddenForCombat = false
        f:Hide()
    end)

    -- Navigation Tabs
    local tabBar = CreateFrame("Frame", nil, f)
    tabBar:SetPoint("TOPLEFT", 12, -36)
    tabBar:SetPoint("TOPRIGHT", -12, -36)
    tabBar:SetHeight(26)

    f.tabs = {}
    local tabDefs = {
        { id = "DUEL",     label = NS.L.TAB_DUEL },
        { id = "GROUP",    label = NS.L.TAB_GROUP },
        { id = "SIDEBETS", label = NS.L.TAB_SIDEBETS },
        { id = "LEDGER",   label = NS.L.TAB_LEDGER },
        { id = "SETTINGS", label = NS.L.TAB_SETTINGS },
    }
    local tabW = 64
    for i, def in ipairs(tabDefs) do
        local tb = CreateButton(tabBar, tabW, 24, def.label)
        tb:SetPoint("LEFT", (i - 1) * (tabW + 4), 0)
        tb.text:SetFontObject("GameFontHighlightSmall")
        tb:SetScript("OnClick", function()
            local s = NS.Engine.state
            if s.phase == "LIVE" and (def.id == "DUEL" or def.id == "GROUP") then
                local activeMode = s.activeMode or "DUEL"
                if def.id ~= activeMode then
                    -- Never trap the user on Ledger/Settings: jump back to the live match and show a reminder
                    s.tab = activeMode
                    NS.Engine:SetNotice("Finish or cancel the active roll before switching modes.", "WARN")
                    return
                end
            end
            s.tab = def.id
            if def.id == "DUEL" and s.phase == "SETUP" then
                NS.Engine:SyncOpponentFromTarget(false)
            end
            UI:RefreshAll()
        end)
        f.tabs[def.id] = tb
    end

    -- Notice Banner
    local noticeBar = CreateFrame("Frame", nil, f, BackdropTemplateMixin and "BackdropTemplate")
    noticeBar:SetPoint("TOPLEFT", 12, -68)
    noticeBar:SetPoint("TOPRIGHT", -12, -68)
    noticeBar:SetHeight(24)
    ApplyGlass(noticeBar, C.card, C.border)
    noticeBar.text = noticeBar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    noticeBar.text:SetPoint("LEFT", 8, 0)
    noticeBar.text:SetPoint("RIGHT", -8, 0)
    noticeBar.text:SetJustifyH("LEFT")
    noticeBar:Hide()
    f.noticeBar = noticeBar

    -- Content Container
    local content = CreateFrame("Frame", nil, f)
    content:SetPoint("TOPLEFT", 12, -70)
    content:SetPoint("BOTTOMRIGHT", -12, 14)
    f.content = content

    self.main = f
    self:BuildDuelSetupPanel(content)
    self:BuildGroupSetupPanel(content)
    self:BuildSideBetsPanel(content)
    self:BuildLiveRollPanel(content)
    self:BuildPayoutPanel(content)
    self:BuildLedgerPanel(content)
    self:BuildSettingsPanel(content)
    self:CreateSideBetDock(f)

    f:Hide()
end

--------------------------------------------------------------------------------
-- Attached Side-Bet Dock (Stays Open Beside Main Roll Window While Bets Exist)
--------------------------------------------------------------------------------
function UI:CreateSideBetDock(mainFrame)
    local dock = CreateFrame("Frame", "DevilsDenDeathRollerSideBetDock", mainFrame, BackdropTemplateMixin and "BackdropTemplate")
    dock:SetSize(256, 120)
    dock:SetPoint("TOPLEFT", mainFrame, "TOPRIGHT", 6, 0)
    dock:SetFrameStrata("HIGH")
    ApplyGlass(dock, C.bg, C.gold)
    dock:Hide()

    local accent = dock:CreateTexture(nil, "OVERLAY")
    accent:SetPoint("TOPLEFT", 1, -1)
    accent:SetPoint("TOPRIGHT", -1, -1)
    accent:SetHeight(2)
    accent:SetColorTexture(C.gold[1], C.gold[2], C.gold[3], 0.9)

    local hdr = dock:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    hdr:SetPoint("TOPLEFT", 10, -10)
    hdr:SetText("|cFFFFD100SIDE BETS|r")
    dock.hdr = hdr

    local addBtn = CreateButton(dock, 48, 18, "+ Bet", { 0.12, 0.44, 0.32, 0.95 }, C.emerald)
    addBtn:SetPoint("TOPRIGHT", -8, -7)
    addBtn.text:SetFontObject("GameFontHighlightSmall")
    addBtn:SetScript("OnClick", function()
        if NS.Engine and NS.Engine.state then
            NS.Engine.state.tab = "SIDEBETS"
            UI:RefreshAll()
        end
    end)

    local clearBtn = CreateButton(dock, 46, 18, "Clear", C.card, C.border)
    clearBtn:SetPoint("RIGHT", addBtn, "LEFT", -4, 0)
    clearBtn.text:SetFontObject("GameFontHighlightSmall")
    clearBtn:SetScript("OnClick", function()
        if NS.Engine then NS.Engine:ClearSettledSideBets() end
    end)
    clearBtn:Hide()
    dock.clearBtn = clearBtn

    dock.rows = {}
    for i = 1, 6 do
        local row = CreateFrame("Frame", nil, dock, BackdropTemplateMixin and "BackdropTemplate")
        row:SetPoint("TOPLEFT", 8, -32 - (i - 1) * 48)
        row:SetPoint("TOPRIGHT", -8, -32 - (i - 1) * 48)
        row:SetHeight(44)
        ApplyGlass(row, C.card, C.border)

        row.line1 = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.line1:SetPoint("TOPLEFT", 6, -5)
        row.line1:SetPoint("TOPRIGHT", -6, -5)
        row.line1:SetJustifyH("LEFT")

        row.line2 = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.line2:SetPoint("BOTTOMLEFT", 6, 5)
        row.line2:SetPoint("RIGHT", -92, 0)
        row.line2:SetJustifyH("LEFT")

        row.btn1 = CreateButton(row, 40, 17, "Won", { 0.12, 0.48, 0.34, 0.96 }, C.emerald)
        row.btn1:SetPoint("BOTTOMRIGHT", -46, 4)
        row.btn1.text:SetFontObject("GameFontHighlightSmall")
        row.btn1:Hide()

        row.btn2 = CreateButton(row, 40, 17, "Lost", { 0.30, 0.12, 0.14, 0.95 }, C.crimson)
        row.btn2:SetPoint("BOTTOMRIGHT", -4, 4)
        row.btn2.text:SetFontObject("GameFontHighlightSmall")
        row.btn2:Hide()

        row:Hide()
        dock.rows[i] = row
    end

    self.sideBetDock = dock
end

function UI:RefreshSideBetDock()
    if not self.sideBetDock then return end
    if InCombatLockdown and InCombatLockdown() then return end
    local s = NS.Engine and NS.Engine.state
    local bets = (s and s.sideBets) or {}
    if #bets == 0 or (s and s.tab == "SIDEBETS") then
        self.sideBetDock:Hide()
        return
    end

    local hasSettled = false
    for _, b in ipairs(bets) do
        if b.status == "SETTLED" then hasSettled = true; break end
    end
    if self.sideBetDock.clearBtn then
        if hasSettled then self.sideBetDock.clearBtn:Show() else self.sideBetDock.clearBtn:Hide() end
    end

    local visible = math.min(6, #bets)
    self.sideBetDock.hdr:SetText(string.format("|cFFFFD100SIDE BETS (%d)|r", #bets))
    self.sideBetDock:SetHeight(40 + visible * 48)

    local me = NS.GetPlayerName()
    for i = 1, 6 do
        local row = self.sideBetDock.rows[i]
        local b = bets[i]
        row.btn1:Hide()
        row.btn2:Hide()
        if b then
            local wDisp = (b.wagerItem and b.wagerItem ~= "") and b.wagerItem or NS.FormatGold(b.wager)
            local isMine = NS.SamePlayer(b.maker, me)
            local scopeShort = NS.Engine:GetSideBetScopeShort(b.scope, b)
            if b.status == "SETTLED" then
                row:SetBackdropBorderColor(C.gold[1], C.gold[2], C.gold[3], 0.95)
                row.line1:SetText(string.format("|cFFFFD100[PAY]|r |cFF34D399%s|r collects |cFFFFD100%s|r", b.winner or "?", wDisp))
                local lbl = (b.settledLabel and b.settledLabel ~= "") and (" (" .. b.settledLabel .. ")") or ""
                row.line2:SetText(string.format("from |cFFF87171%s|r%s", b.loser or "?", lbl))
                row.btn2.text:SetText("X")
                row.btn2:SetBackdropColor(0.20, 0.22, 0.28, 0.95)
                row.btn2:SetBackdropBorderColor(C.border[1], C.border[2], C.border[3], 1)
                row.btn2.borderNormal = C.border
                row.btn2:SetScript("OnClick", function() NS.Engine:DismissSideBet(b.id) end)
                row.btn2:Show()
            elseif b.status == "OPEN" then
                row:SetBackdropBorderColor(C.amber[1], C.amber[2], C.amber[3], 0.85)
                row.line1:SetText(string.format("|cFFF5C451[OPEN]|r %s backs |cFF38BDF8%s|r", b.maker, b.backing))
                row.line2:SetText(string.format("|cFFFFD100%s|r  |cFF94A3B8%s|r", wDisp, scopeShort))
                if isMine then
                    row.btn2.text:SetText("Cancel")
                    row.btn2:SetBackdropColor(0.30, 0.12, 0.14, 0.95)
                    row.btn2:SetBackdropBorderColor(C.crimson[1], C.crimson[2], C.crimson[3], 1)
                    row.btn2.borderNormal = C.crimson
                    row.btn2:SetScript("OnClick", function() NS.Engine:CancelSideBet(b.id) end)
                    row.btn2:Show()
                else
                    row.btn2.text:SetText("Take")
                    row.btn2:SetBackdropColor(0.12, 0.48, 0.34, 0.96)
                    row.btn2:SetBackdropBorderColor(C.emerald[1], C.emerald[2], C.emerald[3], 1)
                    row.btn2.borderNormal = C.emerald
                    row.btn2:SetScript("OnClick", function() NS.Engine:TakeSideBet(b.id) end)
                    row.btn2:Show()
                end
            else
                row:SetBackdropBorderColor(C.emerald[1], C.emerald[2], C.emerald[3], 0.85)
                row.line1:SetText(string.format("|cFF34D399[LOCK]|r %s vs %s", b.maker, b.taker or "?"))
                row.line2:SetText(string.format("|cFF38BDF8%s|r (%s) |cFFF5C451%s|r", b.backing, wDisp, scopeShort))
                if isMine or NS.SamePlayer(b.taker, me) then
                    row.btn1.text:SetText("Won")
                    row.btn1:SetScript("OnClick", function() NS.Engine:ManualSettleSideBet(b.id, true) end)
                    row.btn1:Show()
                    row.btn2.text:SetText("Lost")
                    row.btn2:SetBackdropColor(0.30, 0.12, 0.14, 0.95)
                    row.btn2:SetBackdropBorderColor(C.crimson[1], C.crimson[2], C.crimson[3], 1)
                    row.btn2.borderNormal = C.crimson
                    row.btn2:SetScript("OnClick", function() NS.Engine:ManualSettleSideBet(b.id, false) end)
                    row.btn2:Show()
                end
            end
            row:Show()
        else
            row:Hide()
        end
    end
    self.sideBetDock:Show()
end

--------------------------------------------------------------------------------
-- STATE 1A: 1v1 SETUP PANEL (with H2H Rivalry Badge + Best of 3 Toggle)
--------------------------------------------------------------------------------
function UI:BuildDuelSetupPanel(parent)
    local p = CreateFrame("Frame", nil, parent)
    p:SetAllPoints()

    local oppCard = CreateFrame("Frame", nil, p, BackdropTemplateMixin and "BackdropTemplate")
    oppCard:SetPoint("TOPLEFT", 0, -4)
    oppCard:SetPoint("TOPRIGHT", 0, -4)
    oppCard:SetHeight(84)
    ApplyGlass(oppCard, C.card, C.border)

    local oppLbl = oppCard:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    oppLbl:SetPoint("TOPLEFT", 10, -8)
    oppLbl:SetText("OPPONENT (auto-fills from target)")
    oppLbl:SetTextColor(C.muted[1], C.muted[2], C.muted[3])

    local oppInput = CreateInput(oppCard, 196, 26, false)
    oppInput:SetPoint("TOPLEFT", 10, -26)
    oppInput:SetScript("OnEditFocusLost", function(self)
        local txt = self:GetText()
        if txt and txt ~= "" then NS.Engine:SetOpponent(txt) else NS.Engine:SetOpponent(nil) end
    end)
    p.oppInput = oppInput

    local targetBtn = CreateButton(oppCard, 56, 26, NS.L.BTN_TARGET)
    targetBtn:SetPoint("LEFT", oppInput, "RIGHT", 6, 0)
    targetBtn:SetScript("OnClick", function() p.oppInput:ClearFocus(); NS.Engine:SyncOpponentFromTarget(true) end)

    local clearBtn = CreateButton(oppCard, 52, 26, NS.L.BTN_ANY)
    clearBtn:SetPoint("LEFT", targetBtn, "RIGHT", 4, 0)
    clearBtn:SetScript("OnClick", function() p.oppInput:ClearFocus(); NS.Engine:SetOpponent(nil) end)

    local oppHint = oppCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    oppHint:SetPoint("BOTTOMLEFT", 10, 8)
    oppHint:SetPoint("BOTTOMRIGHT", -10, 8)
    oppHint:SetJustifyH("LEFT")
    oppHint:SetTextColor(C.muted[1], C.muted[2], C.muted[3])
    p.oppHint = oppHint

    -- Bet, Cap & Format Card
    local betCard = CreateFrame("Frame", nil, p, BackdropTemplateMixin and "BackdropTemplate")
    betCard:SetPoint("TOPLEFT", oppCard, "BOTTOMLEFT", 0, -10)
    betCard:SetPoint("TOPRIGHT", oppCard, "BOTTOMRIGHT", 0, -10)
    betCard:SetHeight(164)
    ApplyGlass(betCard, C.card, C.border)

    local betLbl = betCard:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    betLbl:SetPoint("TOPLEFT", 10, -8)
    betLbl:SetText("WAGER (GOLD / ITEM)")
    betLbl:SetTextColor(C.gold[1], C.gold[2], C.gold[3])

    local wagerInput = CreateInput(betCard, 145, 26, false)
    wagerInput:SetPoint("TOPLEFT", 10, -26)
    wagerInput:SetScript("OnEditFocusLost", function(self) NS.Engine:SetWager(self:GetText()) end)
    p.wagerInput = wagerInput

    local capLbl = betCard:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    capLbl:SetPoint("TOPLEFT", 174, -8)
    capLbl:SetText("STARTING ROLL")
    capLbl:SetTextColor(C.cyan[1], C.cyan[2], C.cyan[3])

    local capInput = CreateInput(betCard, 152, 26, true)
    capInput:SetPoint("TOPLEFT", 174, -26)
    capInput:SetScript("OnEditFocusLost", function(self) NS.Engine:SetStartCap(self:GetText()) end)
    p.capInput = capInput

    -- 5 evenly spaced wager buttons: 1g, 5g, 10g, 25g, Item (5*60 + 4*4 = 316px inside 336px card)
    p.wagerChips = {}
    local presets = {
        { val = 1,      label = "1g" },
        { val = 5,      label = "5g" },
        { val = 10,     label = "10g" },
        { val = 25,     label = "25g" },
        { val = "ITEM", label = "Item" },
    }
    for i, def in ipairs(presets) do
        local chip = CreateButton(betCard, 60, 22, def.label)
        chip:SetPoint("TOPLEFT", 10 + (i - 1) * 64, -60)
        chip.presetDef = def
        chip:SetScript("OnClick", function()
            wagerInput:ClearFocus()
            if def.val == "ITEM" then
                NS.Engine:SetItemWager("Item")
            else
                NS.Engine:SetWager(def.val)
            end
        end)
        p.wagerChips[i] = chip
    end

    local capPresets = { 100, 500, 1000, 10000 }
    local capQuickLbl = betCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    capQuickLbl:SetPoint("TOPLEFT", 10, -94)
    capQuickLbl:SetText("Cap:")
    capQuickLbl:SetTextColor(C.muted[1], C.muted[2], C.muted[3])
    for i, val in ipairs(capPresets) do
        local chip = CreateButton(betCard, 66, 22, "1-" .. val)
        chip:SetPoint("TOPLEFT", 44 + (i - 1) * 70, -90)
        chip:SetScript("OnClick", function() NS.Engine:SetStartCap(val) end)
    end

    -- Best of 1 vs Best of 3 Toggle
    local bo1Btn = CreateButton(betCard, 155, 22, "Single Round")
    bo1Btn:SetPoint("BOTTOMLEFT", 10, 10)
    bo1Btn:SetScript("OnClick", function()
        NS.Engine.state.bestOf3 = false
        NS.Engine.state.sideBetScope = "SINGLE"
        UI:RefreshAll()
    end)
    p.bo1Btn = bo1Btn

    local bo3Btn = CreateButton(betCard, 155, 22, "Best of 3")
    bo3Btn:SetPoint("BOTTOMRIGHT", -10, 10)
    bo3Btn:SetScript("OnClick", function()
        NS.Engine.state.bestOf3 = true
        if NS.Engine.state.sideBetScope == "SINGLE" then
            NS.Engine.state.sideBetScope = "BO3_ALL"
        end
        UI:RefreshAll()
    end)
    p.bo3Btn = bo3Btn

    local startBtn = CreateButton(p, 336, 40, "CHALLENGE (AUTO-SYNC)", { 0.14, 0.45, 0.72, 0.96 }, C.cyan)
    startBtn:SetPoint("BOTTOMLEFT", 0, 34)
    startBtn.text:SetFontObject("GameFontNormal")
    startBtn:SetScript("OnClick", function() NS.Engine:StartDuelChallenge(false) end)
    p.startBtn = startBtn

    local hostBtn = CreateButton(p, 336, 26, "Start Direct Host Mode (No-Addon Opponent)", C.card, C.border)
    hostBtn:SetPoint("BOTTOMLEFT", 0, 2)
    hostBtn:SetScript("OnClick", function() NS.Engine:StartDuelChallenge(true) end)
    p.hostBtn = hostBtn

    local cancelWaitBtn = CreateButton(p, 336, 26, "CANCEL CHALLENGE", { 0.42, 0.10, 0.13, 0.96 }, C.crimson)
    cancelWaitBtn:SetPoint("BOTTOMLEFT", 0, 2)
    cancelWaitBtn.text:SetTextColor(1, 0.9, 0.9)
    cancelWaitBtn:SetScript("OnClick", function() NS.Engine:CancelPendingChallenge() end)
    cancelWaitBtn:Hide()
    p.cancelWaitBtn = cancelWaitBtn

    self.duelSetupPanel = p
end

--------------------------------------------------------------------------------
-- STATE 1B: GROUP / RAID TABLE SETUP PANEL (3 Modes + Rules + 30s Lobby)
--------------------------------------------------------------------------------
function UI:BuildGroupSetupPanel(parent)
    local p = CreateFrame("Frame", nil, parent)
    p:SetAllPoints()

    local topCard = CreateFrame("Frame", nil, p, BackdropTemplateMixin and "BackdropTemplate")
    topCard:SetPoint("TOPLEFT", 0, -4)
    topCard:SetPoint("TOPRIGHT", 0, -4)
    topCard:SetHeight(100)
    ApplyGlass(topCard, C.card, C.border)

    -- 3 Ruleset Buttons with persistent active highlight
    local losBtn = CreateButton(topCard, 102, 24, "Last Standing")
    losBtn:SetPoint("TOPLEFT", 10, -10)
    losBtn:SetScript("OnClick", function()
        NS.Engine.state.groupMode = "LAST_STANDING"
        if NS.db then NS.db.groupMode = "LAST_STANDING" end
        UI:RefreshAll()
    end)
    p.losBtn = losBtn

    local lpaBtn = CreateButton(topCard, 106, 24, "Loser Pays All")
    lpaBtn:SetPoint("LEFT", losBtn, "RIGHT", 4, 0)
    lpaBtn:SetScript("OnClick", function()
        NS.Engine.state.groupMode = "LOSER_PAYS_ALL"
        if NS.db then NS.db.groupMode = "LOSER_PAYS_ALL" end
        UI:RefreshAll()
    end)
    p.lpaBtn = lpaBtn

    local elimBtn = CreateButton(topCard, 100, 24, "Elimination")
    elimBtn:SetPoint("LEFT", lpaBtn, "RIGHT", 4, 0)
    elimBtn:SetScript("OnClick", function()
        NS.Engine.state.groupMode = "ELIMINATION"
        if NS.db then NS.db.groupMode = "ELIMINATION" end
        UI:RefreshAll()
    end)
    p.elimBtn = elimBtn

    local wagerLbl = topCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    wagerLbl:SetPoint("TOPLEFT", 10, -44)
    wagerLbl:SetText("Bet:")
    wagerLbl:SetTextColor(C.gold[1], C.gold[2], C.gold[3])

    local wagerIn = CreateInput(topCard, 64, 22, true)
    wagerIn:SetPoint("LEFT", wagerLbl, "RIGHT", 6, 0)
    wagerIn:SetScript("OnEditFocusLost", function(self) NS.Engine:SetGroupWager(self:GetText()) end)
    p.wagerIn = wagerIn

    local capLbl = topCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    capLbl:SetPoint("LEFT", wagerIn, "RIGHT", 10, 0)
    capLbl:SetText("Cap:")
    capLbl:SetTextColor(C.cyan[1], C.cyan[2], C.cyan[3])

    local capIn = CreateInput(topCard, 68, 22, true)
    capIn:SetPoint("LEFT", capLbl, "RIGHT", 6, 0)
    capIn:SetScript("OnEditFocusLost", function(self) NS.Engine:SetStartCap(self:GetText()) end)
    p.capIn = capIn

    -- Non-changeable auto-detected group channel badge (INSTANCE / RAID / PARTY / SOLO)
    local chBadge = CreateFrame("Frame", nil, topCard, BackdropTemplateMixin and "BackdropTemplate")
    chBadge:SetSize(74, 22)
    chBadge:SetPoint("TOPRIGHT", -10, -40)
    ApplyGlass(chBadge, { 0.08, 0.10, 0.15, 0.92 }, C.border)
    chBadge.text = chBadge:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    chBadge.text:SetPoint("CENTER")
    chBadge.text:SetText("PARTY")
    p.chBadge = chBadge

    local addTargetBtn = CreateButton(topCard, 78, 22, NS.L.BTN_ADD_TARGET)
    addTargetBtn:SetPoint("BOTTOMLEFT", 10, 8)
    addTargetBtn:SetScript("OnClick", function()
        if NS.SafeUnitIsPlayer("target") then
            local disp = NS.GetUnitFullNames("target")
            local cls = NS.SafeUnitClass("target")
            if disp then NS.Engine:AddToRoster(disp, cls) end
        end
    end)

    local rulesBtn = CreateButton(topCard, 66, 22, NS.L.BTN_RULES, { 0.18, 0.16, 0.10, 0.95 }, C.gold)
    rulesBtn:SetPoint("LEFT", addTargetBtn, "RIGHT", 6, 0)
    rulesBtn:SetScript("OnClick", function() NS.Engine:PostGroupRules() end)

    local openBtn = CreateButton(topCard, 160, 22, NS.L.BTN_OPEN_LOBBY, { 0.14, 0.45, 0.72, 0.95 }, C.cyan)
    openBtn:SetPoint("BOTTOMRIGHT", -10, 8)
    openBtn:SetScript("OnClick", function() NS.Engine:OpenGroupLobby() end)
    p.openBtn = openBtn

    -- Roster Card
    local rosterCard = CreateFrame("Frame", nil, p, BackdropTemplateMixin and "BackdropTemplate")
    rosterCard:SetPoint("TOPLEFT", topCard, "BOTTOMLEFT", 0, -8)
    rosterCard:SetPoint("BOTTOMRIGHT", 0, 44)
    ApplyGlass(rosterCard, C.card, C.border)

    local rHeader = rosterCard:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    rHeader:SetPoint("TOPLEFT", 10, -8)
    rHeader:SetText("TABLE PLAYERS")
    rHeader:SetTextColor(C.muted[1], C.muted[2], C.muted[3])
    p.rHeader = rHeader

    p.rosterRows = {}
    for i = 1, 8 do
        local row = CreateFrame("Frame", nil, rosterCard, BackdropTemplateMixin and "BackdropTemplate")
        row:SetSize(152, 22)
        local col = (i - 1) % 2
        local r = math.floor((i - 1) / 2)
        row:SetPoint("TOPLEFT", 10 + col * 160, -28 - r * 26)
        ApplyGlass(row, C.cardActive, C.border)

        row.nameText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.nameText:SetPoint("LEFT", 8, 0)
        row.nameText:SetPoint("RIGHT", -22, 0)
        row.nameText:SetJustifyH("LEFT")

        row.removeBtn = CreateButton(row, 18, 18, "×", { 0.25, 0.10, 0.12, 0.9 }, C.border)
        row.removeBtn:SetPoint("RIGHT", -2, 0)
        row.removeBtn:SetScript("OnClick", function()
            if row.playerName then NS.Engine:RemoveFromRoster(row.playerName) end
        end)

        row:Hide()
        p.rosterRows[i] = row
    end

    local startGrpBtn = CreateButton(p, 336, 36, NS.L.BTN_LOCK_START, { 0.13, 0.52, 0.38, 0.96 }, C.emerald)
    startGrpBtn:SetPoint("BOTTOMLEFT", 0, 2)
    startGrpBtn.text:SetFontObject("GameFontNormal")
    startGrpBtn:SetScript("OnClick", function() NS.Engine:StartGroupMatch() end)
    p.startGrpBtn = startGrpBtn

    self.groupSetupPanel = p
end

--------------------------------------------------------------------------------
-- STATE 2: LIVE ROLL PANEL (with Nudge + Group AFK Skip/Kick)
--------------------------------------------------------------------------------
function UI:BuildLiveRollPanel(parent)
    local p = CreateFrame("Frame", nil, parent)
    p:SetAllPoints()

    local hero = CreateFrame("Frame", nil, p, BackdropTemplateMixin and "BackdropTemplate")
    hero:SetPoint("TOPLEFT", 0, -4)
    hero:SetPoint("TOPRIGHT", 0, -4)
    hero:SetHeight(126)
    ApplyGlass(hero, C.card, C.border)
    p.hero = hero

    local potLbl = hero:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    potLbl:SetPoint("TOPLEFT", 12, -10)
    p.potLbl = potLbl

    local oddsLbl = hero:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    oddsLbl:SetPoint("TOPRIGHT", -12, -10)
    p.oddsLbl = oddsLbl

    local capText = hero:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
    capText:SetPoint("CENTER", 0, 2)
    capText:SetText("1,000")
    p.capText = capText

    local turnSub = hero:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    turnSub:SetPoint("BOTTOM", 0, 24)
    p.turnSub = turnSub

    local barBg = CreateFrame("Frame", nil, hero, BackdropTemplateMixin and "BackdropTemplate")
    barBg:SetPoint("BOTTOMLEFT", 12, 10)
    barBg:SetPoint("BOTTOMRIGHT", -12, 10)
    barBg:SetHeight(8)
    ApplyGlass(barBg, { 0.03, 0.04, 0.06, 1 }, C.border)

    local barFill = barBg:CreateTexture(nil, "OVERLAY")
    barFill:SetPoint("TOPLEFT", 1, -1)
    barFill:SetPoint("BOTTOMLEFT", 1, 1)
    barFill:SetWidth(308)
    barFill:SetColorTexture(C.cyan[1], C.cyan[2], C.cyan[3], 0.95)
    p.barFill = barFill
    p.barBg = barBg

    local histCard = CreateFrame("Frame", nil, p, BackdropTemplateMixin and "BackdropTemplate")
    histCard:SetPoint("TOPLEFT", hero, "BOTTOMLEFT", 0, -8)
    histCard:SetPoint("BOTTOMRIGHT", 0, 84)
    ApplyGlass(histCard, C.card, C.border)

    local hTitle = histCard:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    hTitle:SetPoint("TOPLEFT", 10, -8)
    hTitle:SetText("RECENT ROLLS")
    hTitle:SetTextColor(C.muted[1], C.muted[2], C.muted[3])

    p.histLines = {}
    for i = 1, 5 do
        local fs = histCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        fs:SetPoint("TOPLEFT", 10, -24 - (i - 1) * 18)
        fs:SetPoint("TOPRIGHT", -10, -24 - (i - 1) * 18)
        fs:SetJustifyH("LEFT")
        p.histLines[i] = fs
    end

    local rollBtn = CreateButton(p, 336, 44, "ROLL 1 - 1000", { 0.14, 0.48, 0.78, 0.98 }, C.cyan)
    rollBtn:SetPoint("BOTTOMLEFT", 0, 34)
    rollBtn.text:SetFontObject("GameFontNormalLarge")
    rollBtn:SetScript("OnClick", function() NS.Engine:DoMyRoll() end)
    rollBtn.flashBlue = false
    rollBtn:SetScript("OnUpdate", function(self)
        if not self.flashBlue then return end
        -- 1-second smooth blue-to-blue flash
        local t = 0.5 + 0.5 * math.sin(GetTime() * 2 * math.pi)
        self:SetBackdropColor(0.08 + 0.12 * t, 0.28 + 0.40 * t, 0.56 + 0.44 * t, 0.98)
        self:SetBackdropBorderColor(0.18 + 0.30 * t, 0.55 + 0.37 * t, 0.85 + 0.15 * t, 1)
    end)
    p.rollBtn = rollBtn

    local nudgeBtn = CreateButton(p, 110, 26, "Nudge", { 0.32, 0.24, 0.08, 0.96 }, C.amber)
    nudgeBtn:SetPoint("BOTTOMLEFT", 0, 4)
    nudgeBtn:SetScript("OnClick", function() NS.Engine:NudgeCurrentPlayer() end)
    p.nudgeBtn = nudgeBtn

    local skipBtn = CreateButton(p, 108, 26, "Kick AFK", { 0.30, 0.12, 0.14, 0.95 }, C.crimson)
    skipBtn:SetPoint("LEFT", nudgeBtn, "RIGHT", 4, 0)
    skipBtn:SetScript("OnClick", function() NS.Engine:SkipAFKPlayer() end)
    p.skipBtn = skipBtn

    local cancelBtn = CreateButton(p, 110, 26, NS.L.BTN_CANCEL_MATCH, C.card, C.border)
    cancelBtn:SetPoint("BOTTOMRIGHT", 0, 4)
    cancelBtn:SetScript("OnClick", function()
        local opp = NS.Engine.state.opponentWhisper or NS.Engine.state.opponent
        if NS.Engine.state.syncMode == "SYNCED" and opp then
            NS.Comm:SendDirect(opp, "CANCEL")
        end
        NS.Engine:ResetToSetup(true)
    end)
    p.cancelBtn = cancelBtn

    self.livePanel = p
end

--------------------------------------------------------------------------------
-- STATE 3: PAYOUT PANEL (with Double or Nothing + Open Trade)
--------------------------------------------------------------------------------
function UI:BuildPayoutPanel(parent)
    local p = CreateFrame("Frame", nil, parent)
    p:SetAllPoints()

    local banner = CreateFrame("Frame", nil, p, BackdropTemplateMixin and "BackdropTemplate")
    banner:SetPoint("TOPLEFT", 0, -10)
    banner:SetPoint("TOPRIGHT", 0, -10)
    banner:SetHeight(140)
    ApplyGlass(banner, C.card, C.gold)
    p.banner = banner

    local headline = banner:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    headline:SetPoint("TOP", 0, -22)
    p.headline = headline

    local summary = banner:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    summary:SetPoint("CENTER", 0, -4)
    p.summary = summary

    local sub = banner:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    sub:SetPoint("BOTTOM", 0, 18)
    sub:SetTextColor(C.muted[1], C.muted[2], C.muted[3])
    p.sub = sub

    local tradeTmpl = BackdropTemplateMixin and "SecureActionButtonTemplate,BackdropTemplate" or "SecureActionButtonTemplate"
    local tradeBtn = CreateFrame("Button", "DevilsDenDeathRollerOpenTradeBtn", p, tradeTmpl)
    tradeBtn:SetSize(336, 36)
    tradeBtn:SetPoint("TOP", banner, "BOTTOM", 0, -14)
    tradeBtn:RegisterForClicks("AnyUp", "AnyDown")
    ApplyGlass(tradeBtn, { 0.10, 0.44, 0.30, 0.96 }, C.emerald)
    tradeBtn.text = tradeBtn:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    tradeBtn.text:SetPoint("CENTER")
    tradeBtn.text:SetText(NS.L.BTN_OPEN_TRADE)
    tradeBtn.text:SetTextColor(1, 1, 1)
    tradeBtn:SetScript("PostClick", function()
        if InCombatLockdown and InCombatLockdown() then
            NS.Print("Cannot open trade while in combat.")
            return
        end
        local s = NS.Engine.state
        local target = NS.SamePlayer(s.winner, NS.GetPlayerName()) and s.loser or s.winner
        if target == "Table" or not target or target == "" then target = s.opponent end
        if not target or target == "" then return end
        -- If /targetexact already targeted them and /trade fired, check range or let trade open
        if NS.SafeUnitIsPlayer("target") then
            local tDisp = NS.GetUnitFullNames("target")
            if NS.SamePlayer(tDisp, target) then
                if not NS.SafeCheckInteractDistance("target", 2) then
                    NS.Print("Move closer to " .. target .. " to open trade.")
                end
                return
            end
        end
        -- Otherwise fall back to party/raid unit lookup and InitiateTrade(unit)
        NS.Trade:OpenTradeWith(target)
    end)
    tradeBtn:SetScript("OnUpdate", function(self)
        -- 2-second smooth green-to-green flash
        local t = 0.5 + 0.5 * math.sin(GetTime() * math.pi)
        self:SetBackdropColor(0.06 + 0.10 * t, 0.30 + 0.48 * t, 0.18 + 0.28 * t, 0.98)
        self:SetBackdropBorderColor(0.14 + 0.24 * t, 0.55 + 0.45 * t, 0.34 + 0.32 * t, 1)
    end)
    p.tradeBtn = tradeBtn

    local doubleBtn = CreateButton(p, 336, 32, "Double or Nothing (2x)", { 0.32, 0.24, 0.08, 0.96 }, C.gold)
    doubleBtn:SetPoint("TOP", tradeBtn, "BOTTOM", 0, -8)
    doubleBtn:SetScript("OnClick", function() NS.Engine:DoubleOrNothing() end)
    p.doubleBtn = doubleBtn

    local paidBtn = CreateButton(p, 164, 30, NS.L.BTN_MARK_PAID, C.card, C.border)
    paidBtn:SetPoint("TOPLEFT", doubleBtn, "BOTTOMLEFT", 0, -8)
    paidBtn:SetScript("OnClick", function()
        if NS.Engine.state.activeLedgerId then
            NS.MarkEntryPaid(NS.Engine.state.activeLedgerId)
        end
        NS.Engine:ResetToSetup(true)
    end)
    p.paidBtn = paidBtn

    local rematchBtn = CreateButton(p, 164, 30, NS.L.BTN_REMATCH, { 0.14, 0.45, 0.72, 0.96 }, C.cyan)
    rematchBtn:SetPoint("TOPRIGHT", doubleBtn, "BOTTOMRIGHT", 0, -8)
    rematchBtn:SetScript("OnClick", function() NS.Engine:ResetToSetup(true) end)
    p.rematchBtn = rematchBtn

    self.payoutPanel = p
end

--------------------------------------------------------------------------------
-- SIDE BETS TAB (1-to-1 Matched Spectator & Player Side Bets)
--------------------------------------------------------------------------------
function UI:BuildSideBetsPanel(parent)
    local p = CreateFrame("Frame", nil, parent)
    p:SetAllPoints()

    local formCard = CreateFrame("Frame", nil, p, BackdropTemplateMixin and "BackdropTemplate")
    formCard:SetPoint("TOPLEFT", 0, -4)
    formCard:SetPoint("TOPRIGHT", 0, -4)
    formCard:SetHeight(166)
    ApplyGlass(formCard, C.card, C.border)

    local bLbl = formCard:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    bLbl:SetPoint("TOPLEFT", 10, -8)
    bLbl:SetText("BACKING (WHO WINS)")
    bLbl:SetTextColor(C.cyan[1], C.cyan[2], C.cyan[3])

    local backIn = CreateInput(formCard, 152, 24, false)
    backIn:SetPoint("TOPLEFT", 10, -24)
    backIn:SetScript("OnEditFocusLost", function(self)
        NS.Engine.state.sideBetBacking = NS.StripRealm(self:GetText())
    end)
    p.backIn = backIn

    local tgtBtn = CreateButton(formCard, 56, 24, NS.L.BTN_TARGET)
    tgtBtn:SetPoint("LEFT", backIn, "RIGHT", 4, 0)
    tgtBtn:SetScript("OnClick", function()
        if NS.SafeUnitIsPlayer("target") then
            local tDisp = NS.GetUnitFullNames("target")
            if tDisp then
                NS.Engine.state.sideBetBacking = tDisp
                backIn:SetText(tDisp)
                UI:RefreshSideBets()
            end
        else
            NS.Engine:SetNotice("Target a player to back in a Side Bet.", "WARN")
        end
    end)

    local wLbl = formCard:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    wLbl:SetPoint("TOPLEFT", 232, -8)
    wLbl:SetText("WAGER")
    wLbl:SetTextColor(C.gold[1], C.gold[2], C.gold[3])

    local wagerIn = CreateInput(formCard, 94, 24, false)
    wagerIn:SetPoint("TOPLEFT", 232, -24)
    wagerIn:SetScript("OnEditFocusLost", function(self)
        NS.Engine:SetSideBetWager(self:GetText())
    end)
    p.wagerIn = wagerIn

    p.wagerChips = {}
    local presets = {
        { val = 1,      label = "1g" },
        { val = 5,      label = "5g" },
        { val = 10,     label = "10g" },
        { val = 25,     label = "25g" },
        { val = "ITEM", label = "Item" },
    }
    for i, def in ipairs(presets) do
        local chip = CreateButton(formCard, 60, 20, def.label)
        chip:SetPoint("TOPLEFT", 10 + (i - 1) * 64, -56)
        chip.presetDef = def
        chip:SetScript("OnClick", function()
            wagerIn:ClearFocus()
            if def.val == "ITEM" then
                NS.Engine:SetSideBetWager("Item")
            else
                NS.Engine:SetSideBetWager(def.val)
            end
        end)
        p.wagerChips[i] = chip
    end

    p.scopeChips = {}
    local scopes = {
        { val = "SINGLE",    label = "1 Round",     w = 102, x = 10  },
        { val = "BO3_ALL",   label = "Bo3 Full",    w = 102, x = 116 },
        { val = "BO3_ROUND", label = "Bo3 Each Rd", w = 104, x = 222 },
    }
    for i, sc in ipairs(scopes) do
        local sBtn = CreateButton(formCard, sc.w, 22, sc.label)
        sBtn:SetPoint("TOPLEFT", sc.x, -84)
        sBtn.scopeDef = sc
        sBtn:SetScript("OnClick", function()
            NS.Engine:SetSideBetScope(sc.val)
        end)
        p.scopeChips[i] = sBtn
    end

    local postBtn = CreateButton(formCard, 316, 30, "POST SIDE BET", { 0.12, 0.48, 0.34, 0.96 }, C.emerald)
    postBtn:SetPoint("BOTTOM", 0, 10)
    postBtn.text:SetTextColor(1, 1, 1)
    postBtn:SetScript("OnClick", function()
        backIn:ClearFocus()
        wagerIn:ClearFocus()
        NS.Engine:PostSideBet(backIn:GetText(), wagerIn:GetText(), NS.Engine.state.sideBetScope)
    end)
    p.postBtn = postBtn

    local listCard = CreateFrame("Frame", nil, p, BackdropTemplateMixin and "BackdropTemplate")
    listCard:SetPoint("TOPLEFT", formCard, "BOTTOMLEFT", 0, -8)
    listCard:SetPoint("BOTTOMRIGHT", 0, 4)
    ApplyGlass(listCard, C.card, C.border)

    local lTitle = listCard:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    lTitle:SetPoint("TOPLEFT", 10, -8)
    lTitle:SetText("ACTIVE & SETTLED SIDE BETS")
    lTitle:SetTextColor(C.gold[1], C.gold[2], C.gold[3])
    p.lTitle = lTitle

    local clearPaidBtn = CreateButton(listCard, 66, 18, "Clear Paid", C.card, C.border)
    clearPaidBtn:SetPoint("TOPRIGHT", -8, -5)
    clearPaidBtn.text:SetFontObject("GameFontHighlightSmall")
    clearPaidBtn:SetScript("OnClick", function()
        NS.Engine:ClearSettledSideBets()
    end)
    clearPaidBtn:Hide()
    p.clearPaidBtn = clearPaidBtn

    p.rows = {}
    for i = 1, 5 do
        local row = CreateFrame("Frame", nil, listCard)
        row:SetPoint("TOPLEFT", 8, -26 - (i - 1) * 28)
        row:SetPoint("TOPRIGHT", -8, -26 - (i - 1) * 28)
        row:SetHeight(24)

        row.text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.text:SetPoint("LEFT", 2, 0)
        row.text:SetPoint("RIGHT", -94, 0)
        row.text:SetJustifyH("LEFT")

        row.btn1 = CreateButton(row, 44, 20, "Won", { 0.12, 0.48, 0.34, 0.96 }, C.emerald)
        row.btn1:SetPoint("RIGHT", -46, 0)
        row.btn1.text:SetFontObject("GameFontHighlightSmall")
        row.btn1:Hide()

        row.btn2 = CreateButton(row, 44, 20, "Lost", { 0.30, 0.12, 0.14, 0.95 }, C.crimson)
        row.btn2:SetPoint("RIGHT", 0, 0)
        row.btn2.text:SetFontObject("GameFontHighlightSmall")
        row.btn2:Hide()

        p.rows[i] = row
    end

    self.sideBetsPanel = p
end

function UI:RefreshSideBets()
    if not self.sideBetsPanel then return end
    local p = self.sideBetsPanel
    local s = NS.Engine.state
    local me = NS.GetPlayerName()

    if not p.backIn:HasFocus() then p.backIn:SetText(s.sideBetBacking or "") end
    if not p.wagerIn:HasFocus() then p.wagerIn:SetText(s.sideBetItem or tostring(s.sideBetWager or 5)) end
    for _, chip in ipairs(p.wagerChips) do
        local d = chip.presetDef
        local isAct = (d.val == "ITEM" and s.sideBetItem ~= nil) or (d.val ~= "ITEM" and s.sideBetItem == nil and s.sideBetWager == d.val)
        SetToggleStyle(chip, isAct, d.label)
    end
    for _, sBtn in ipairs(p.scopeChips) do
        local sc = sBtn.scopeDef
        SetToggleStyle(sBtn, (s.sideBetScope or "SINGLE") == sc.val, sc.label)
    end

    local bets = s.sideBets or {}
    local hasSettled = false
    for _, b in ipairs(bets) do
        if b.status == "SETTLED" then hasSettled = true; break end
    end
    if p.clearPaidBtn then
        if hasSettled then p.clearPaidBtn:Show() else p.clearPaidBtn:Hide() end
    end

    for i = 1, 5 do
        local row = p.rows[i]
        local b = bets[i]
        row.btn1:Hide()
        row.btn2:Hide()
        if b then
            local wDisp = (b.wagerItem and b.wagerItem ~= "") and b.wagerItem or NS.FormatGold(b.wager)
            local isMine = NS.SamePlayer(b.maker, me)
            local scopeShort = NS.Engine:GetSideBetScopeShort(b.scope, b)
            if b.status == "SETTLED" then
                local lbl = (b.settledLabel and b.settledLabel ~= "") and (" (" .. b.settledLabel .. ")") or ""
                row.text:SetText(string.format("|cFFFFD100[PAY]|r |cFF34D399%s|r collects |cFFFFD100%s|r from |cFFF87171%s|r%s", b.winner or "?", wDisp, b.loser or "?", lbl))
                row.btn2.text:SetText("X")
                row.btn2:SetBackdropColor(0.20, 0.22, 0.28, 0.95)
                row.btn2:SetBackdropBorderColor(C.border[1], C.border[2], C.border[3], 1)
                row.btn2.borderNormal = C.border
                row.btn2:SetScript("OnClick", function() NS.Engine:DismissSideBet(b.id) end)
                row.btn2:Show()
            elseif b.status == "OPEN" then
                row.text:SetText(string.format("|cFFF5C451[OPEN]|r %s backs |cFF38BDF8%s|r (%s · %s)", b.maker, b.backing, wDisp, scopeShort))
                if isMine then
                    row.btn2.text:SetText("Cancel")
                    row.btn2:SetBackdropColor(0.30, 0.12, 0.14, 0.95)
                    row.btn2:SetBackdropBorderColor(C.crimson[1], C.crimson[2], C.crimson[3], 1)
                    row.btn2.borderNormal = C.crimson
                    row.btn2:SetScript("OnClick", function() NS.Engine:CancelSideBet(b.id) end)
                    row.btn2:Show()
                else
                    row.btn2.text:SetText("Take")
                    row.btn2:SetBackdropColor(0.12, 0.48, 0.34, 0.96)
                    row.btn2:SetBackdropBorderColor(C.emerald[1], C.emerald[2], C.emerald[3], 1)
                    row.btn2.borderNormal = C.emerald
                    row.btn2:SetScript("OnClick", function() NS.Engine:TakeSideBet(b.id) end)
                    row.btn2:Show()
                end
            else
                row.text:SetText(string.format("|cFF34D399[LOCK]|r %s vs %s on |cFF38BDF8%s|r (%s · %s)", b.maker, b.taker or "?", b.backing, wDisp, scopeShort))
                if isMine or NS.SamePlayer(b.taker, me) then
                    row.btn1.text:SetText("Won")
                    row.btn1:SetScript("OnClick", function() NS.Engine:ManualSettleSideBet(b.id, true) end)
                    row.btn1:Show()
                    row.btn2.text:SetText("Lost")
                    row.btn2:SetBackdropColor(0.30, 0.12, 0.14, 0.95)
                    row.btn2:SetBackdropBorderColor(C.crimson[1], C.crimson[2], C.crimson[3], 1)
                    row.btn2.borderNormal = C.crimson
                    row.btn2:SetScript("OnClick", function() NS.Engine:ManualSettleSideBet(b.id, false) end)
                    row.btn2:Show()
                end
            end
            row:Show()
        elseif i == 1 then
            row.text:SetText("|cFF64748BNo active side bets. Back a roller & post one above!|r")
            row:Show()
        else
            row:Hide()
        end
    end
end

--------------------------------------------------------------------------------
-- LEDGER TAB (History | Net Debts | Session Leaderboard)
--------------------------------------------------------------------------------
function UI:BuildLedgerPanel(parent)
    local p = CreateFrame("Frame", nil, parent)
    p:SetAllPoints()

    local kpi = CreateFrame("Frame", nil, p, BackdropTemplateMixin and "BackdropTemplate")
    kpi:SetPoint("TOPLEFT", 0, -4)
    kpi:SetPoint("TOPRIGHT", 0, -4)
    kpi:SetHeight(52)
    ApplyGlass(kpi, C.card, C.border)

    p.kpiRecord = kpi:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    p.kpiRecord:SetPoint("LEFT", 12, 6)

    p.kpiNet = kpi:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    p.kpiNet:SetPoint("RIGHT", -12, 6)

    p.kpiSub = kpi:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    p.kpiSub:SetPoint("BOTTOMLEFT", 12, 7)
    p.kpiSub:SetTextColor(C.muted[1], C.muted[2], C.muted[3])

    -- Sub-tabs: History | Net Debts | Session
    p.subTabs = {}
    local subs = {
        { id = "HISTORY", label = "History" },
        { id = "DEBTS",   label = "Net Debts" },
        { id = "SESSION", label = "Session" },
    }
    for i, def in ipairs(subs) do
        local b = CreateButton(p, 108, 22, def.label)
        b:SetPoint("TOPLEFT", (i - 1) * 114, -62)
        b:SetScript("OnClick", function()
            NS.Engine.state.ledgerSubTab = def.id
            UI:RefreshLedger()
        end)
        p.subTabs[def.id] = b
    end

    local listCard = CreateFrame("Frame", nil, p, BackdropTemplateMixin and "BackdropTemplate")
    listCard:SetPoint("TOPLEFT", 0, -90)
    listCard:SetPoint("BOTTOMRIGHT", 0, 32)
    ApplyGlass(listCard, C.card, C.border)

    p.rows = {}
    for i = 1, 8 do
        local row = CreateFrame("Frame", nil, listCard)
        row:SetPoint("TOPLEFT", 8, -8 - (i - 1) * 26)
        row:SetPoint("TOPRIGHT", -8, -8 - (i - 1) * 26)
        row:SetHeight(22)

        row.left = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.left:SetPoint("LEFT", 0, 0)

        row.right = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.right:SetPoint("RIGHT", 0, 0)

        row.tradeBtn = CreateButton(row, 46, 18, "Trade", { 0.13, 0.45, 0.34, 0.95 }, C.emerald)
        row.tradeBtn:SetPoint("RIGHT", -46, 0)
        row.tradeBtn:Hide()

        row.settleBtn = CreateButton(row, 42, 18, "Paid", C.cardActive, C.gold)
        row.settleBtn:SetPoint("RIGHT", 0, 0)
        row.settleBtn:Hide()

        p.rows[i] = row
    end

    local postBtn = CreateButton(p, 140, 24, "Post to Chat", { 0.14, 0.45, 0.72, 0.95 }, C.cyan)
    postBtn:SetPoint("BOTTOMLEFT", 0, 2)
    postBtn:SetScript("OnClick", function()
        if NS.Engine.state.ledgerSubTab == "DEBTS" then
            NS.PostDebtsToChat()
        else
            NS.PostSessionToChat()
        end
    end)
    p.postBtn = postBtn

    local clearBtn = CreateButton(p, 110, 24, NS.L.BTN_CLEAR_LEDGER, { 0.28, 0.10, 0.12, 0.9 }, C.crimson)
    clearBtn:SetPoint("BOTTOMRIGHT", 0, 2)
    clearBtn:SetScript("OnClick", function() NS.ClearLedger() end)

    self.ledgerPanel = p
end

function UI:RefreshLedger()
    if not self.ledgerPanel or not NS.db then return end
    local p = self.ledgerPanel
    local sub = NS.Engine.state.ledgerSubTab or "HISTORY"

    SetToggleStyle(p.subTabs.HISTORY, sub == "HISTORY", "History")
    SetToggleStyle(p.subTabs.DEBTS, sub == "DEBTS", "Net Debts")
    SetToggleStyle(p.subTabs.SESSION, sub == "SESSION", "Session")

    local st = (sub == "SESSION") and NS.session or (NS.db.stats or {})
    local w = st.wins or 0
    local l = st.losses or 0
    local total = w + l
    local wr = total > 0 and math.floor((w / total) * 100 + 0.5) or 0
    local net = st.netGold or 0
    local netColor = net >= 0 and "|cFF34D399+" or "|cFFF87171"

    p.kpiRecord:SetText(string.format("%s: |cFF34D399%dW|r - |cFFF87171%dL|r (%d%%)", sub == "SESSION" and "Session" or "All-Time", w, l, wr))
    p.kpiNet:SetText("Net: " .. netColor .. NS.FormatGold(net) .. "|r")
    if sub == "SESSION" then
        p.kpiSub:SetText(string.format("Session games played: %d", NS.session.games or 0))
        p.postBtn.text:SetText("Post Session Board")
    elseif sub == "DEBTS" then
        local debts = NS.GetNetDebts()
        p.kpiSub:SetText(string.format("Open tabs: %d player%s (auto-netted across rounds)", #debts, #debts == 1 and "" or "s"))
        p.postBtn.text:SetText("Post Open Tabs")
    else
        p.kpiSub:SetText(string.format("Best Win: %s   |   Worst Loss: %s", NS.FormatGold(st.biggestWin or 0), NS.FormatGold(st.biggestLoss or 0)))
        p.postBtn.text:SetText("Post Session Board")
    end

    local debts = (sub == "DEBTS") and NS.GetNetDebts() or nil
    local slist = (sub == "SESSION") and NS.GetSessionList() or nil

    for i = 1, 8 do
        local row = p.rows[i]
        row.tradeBtn:Hide()
        row.settleBtn:Hide()
        row.right:Show()

        if sub == "HISTORY" then
            local item = NS.db.ledger[i]
            if item then
                local badge = item.won and "|cFF34D399WIN|r" or "|cFFF87171LOSS|r"
                local paidTag = item.paid and "|cFF34D399[Paid]|r" or "|cFFF5C451[Open]|r"
                local wagerDisp = (item.wagerItem and item.wagerItem ~= "") and item.wagerItem or NS.FormatGold(item.wager)
                row.left:SetText(string.format("%s  %s |cFF94A3B8(%s)|r", badge, tostring(item.opponent or "?"), tostring(item.mode or "1v1")))
                row.right:SetText(string.format("%s %s", wagerDisp, paidTag))
                row:Show()
            else
                row:Hide()
            end

        elseif sub == "DEBTS" then
            local d = debts[i]
            if d then
                row.right:Hide()
                if d.netGold > 0 then
                    row.left:SetText(string.format("%s owes |cFF34D399%s|r", d.opponent, NS.FormatGold(d.netGold)))
                else
                    row.left:SetText(string.format("Owe %s |cFFF87171%s|r", d.opponent, NS.FormatGold(math.abs(d.netGold))))
                end
                row.tradeBtn:Show()
                row.tradeBtn:SetScript("OnClick", function() NS.Trade:OpenTradeWith(d.opponent) end)
                row.settleBtn:Show()
                row.settleBtn:SetScript("OnClick", function() NS.SettleDebtWith(d.opponent) end)
                row:Show()
            elseif i == 1 then
                row.left:SetText("|cFF64748BAll tabs are settled!|r")
                row.right:SetText("")
                row:Show()
            else
                row:Hide()
            end

        elseif sub == "SESSION" then
            local sp = slist[i]
            if sp then
                local nc = sp.netGold >= 0 and "|cFF34D399+" or "|cFFF87171"
                row.left:SetText(string.format("%s  |cFF94A3B8(%dW-%dL)|r", sp.name, sp.wins, sp.losses))
                row.right:SetText(nc .. NS.FormatGold(sp.netGold) .. "|r")
                row:Show()
            elseif i == 1 then
                row.left:SetText("|cFF64748BNo games played this session yet.|r")
                row.right:SetText("")
                row:Show()
            else
                row:Hide()
            end
        end
    end
end

--------------------------------------------------------------------------------
-- SETTINGS TAB (Options | About — BiSBuffs-Style Cards + Copyable Links)
--------------------------------------------------------------------------------
local function CreateCopyBox(parent, urlText)
    local eb = CreateFrame("EditBox", nil, parent, BackdropTemplateMixin and "BackdropTemplate")
    eb:SetHeight(24)
    eb:SetAutoFocus(false)
    eb:SetFontObject("GameFontHighlightSmall")
    eb:SetTextInsets(8, 8, 0, 0)
    ApplyGlass(eb, { 0.04, 0.05, 0.08, 0.98 }, { 0.45, 0.38, 0.25, 0.9 })
    eb:SetText(urlText)
    eb:SetCursorPosition(0)
    eb:SetScript("OnEditFocusGained", function(self)
        self:SetText(urlText)
        self:HighlightText()
    end)
    eb:SetScript("OnMouseUp", function(self)
        self:SetFocus()
        self:HighlightText()
    end)
    eb:SetScript("OnTextChanged", function(self, userInput)
        if userInput then
            self:SetText(urlText)
            self:HighlightText()
        end
    end)
    eb:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
    end)
    eb:SetScript("OnEnterPressed", function(self)
        self:ClearFocus()
    end)
    return eb
end

local function CreateAboutCard(parent, titleText, height)
    local c = CreateFrame("Frame", nil, parent, BackdropTemplateMixin and "BackdropTemplate")
    c:SetHeight(height)
    ApplyGlass(c, C.card, C.border)

    local hdr = c:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    hdr:SetPoint("TOPLEFT", 10, -8)
    hdr:SetText("|cFF22D3EE" .. titleText .. "|r")

    local div = c:CreateTexture(nil, "OVERLAY")
    div:SetPoint("TOPLEFT", 8, -24)
    div:SetPoint("TOPRIGHT", -8, -24)
    div:SetHeight(1)
    div:SetColorTexture(0.14, 0.45, 0.55, 0.55)

    return c
end

function UI:BuildSettingsPanel(parent)
    local p = CreateFrame("Frame", nil, parent)
    p:SetAllPoints()

    -- Sub-tabs: Options | Blacklist | About
    p.subTabs = {}
    local subs = {
        { id = "OPTIONS",   label = "Options" },
        { id = "BLACKLIST", label = "Blacklist" },
        { id = "ABOUT",     label = "About" },
    }
    for i, def in ipairs(subs) do
        local b = CreateButton(p, 108, 22, def.label)
        b:SetPoint("TOPLEFT", (i - 1) * 114, -4)
        b:SetScript("OnClick", function()
            NS.Engine.state.settingsSubTab = def.id
            UI:RefreshSettings()
        end)
        p.subTabs[def.id] = b
    end

    -- Sub-panel 1: Options
    local optCard = CreateFrame("Frame", nil, p, BackdropTemplateMixin and "BackdropTemplate")
    optCard:SetPoint("TOPLEFT", 0, -32)
    optCard:SetPoint("BOTTOMRIGHT", 0, 4)
    ApplyGlass(optCard, C.card, C.border)

    local opts = {
        { key = "announceChat",      label = NS.L.OPT_ANNOUNCE },
        { key = "autoDetectChat",    label = NS.L.OPT_AUTODETECT },
        { key = "soundEffects",      label = NS.L.OPT_SOUNDS },
        { key = "turnTimerEnabled",  label = NS.L.OPT_TIMER },
        { key = "autoHideInCombat",  label = "Auto-hide window in combat (reopens after fight)" },
        { key = "blockAllInvites",   label = "|cFFF87171Block all invites (sends random Shame whisper)|r" },
        { key = "leaderAssistOnly",  label = "|cFFF5C451Group: Leader / Assist only (blocks DR otherwise)|r" },
        { key = "showMinimapButton", label = NS.L.OPT_MINIMAP },
    }

    p.checks = {}
    for i, opt in ipairs(opts) do
        local cb = CreateFrame("CheckButton", nil, optCard, "UICheckButtonTemplate")
        cb:SetPoint("TOPLEFT", 12, -10 - (i - 1) * 28)
        cb:SetSize(24, 24)
        local lbl = optCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        lbl:SetPoint("LEFT", cb, "RIGHT", 6, 0)
        lbl:SetText(opt.label)
        cb:SetScript("OnClick", function(self)
            if not NS.db then return end
            NS.db[opt.key] = self:GetChecked() and true or false
            if opt.key == "showMinimapButton" and UI.UpdateMinimapVisibility then
                UI:UpdateMinimapVisibility()
            end
        end)
        p.checks[opt.key] = cb
    end

    local groupLockBtn = CreateButton(optCard, 312, 24, "Lock Group DR (Leader / Assist)", { 0.30, 0.12, 0.14, 0.95 }, C.crimson)
    groupLockBtn:SetPoint("BOTTOMLEFT", 12, 34)
    groupLockBtn.text:SetFontObject("GameFontHighlightSmall")
    groupLockBtn:SetScript("OnClick", function()
        if NS.Engine and NS.Engine.ToggleGroupLock then
            NS.Engine:ToggleGroupLock()
        end
    end)
    p.groupLockBtn = groupLockBtn

    local ver = optCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ver:SetPoint("BOTTOMLEFT", 14, 12)
    ver:SetTextColor(C.muted[1], C.muted[2], C.muted[3])
    ver:SetText("Devils Den Death Roller v" .. NS.VERSION .. " by Angry Jesus  |  /dr")
    p.optCard = optCard

    -- Sub-panel 2: About (BiSBuffs-style 3-card layout)
    local aboutWrap = CreateFrame("Frame", nil, p)
    aboutWrap:SetPoint("TOPLEFT", 0, -32)
    aboutWrap:SetPoint("BOTTOMRIGHT", 0, 4)
    aboutWrap:Hide()
    p.aboutWrap = aboutWrap

    -- Card 1: About Devils Den Death Roller
    local c1 = CreateAboutCard(aboutWrap, "About Devils Den Death Roller", 90)
    c1:SetPoint("TOPLEFT", 0, 0)
    c1:SetPoint("TOPRIGHT", 0, 0)

    local aLine1 = c1:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    aLine1:SetPoint("TOPLEFT", 10, -31)
    aLine1:SetPoint("TOPRIGHT", -10, -31)
    aLine1:SetJustifyH("LEFT")
    aLine1:SetText("|cFF22D3EEDevils Den Death Roller|r (v" .. NS.VERSION .. " — WoW: Forever, 16001)")

    local aLine2 = c1:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    aLine2:SetPoint("TOPLEFT", 10, -49)
    aLine2:SetPoint("TOPRIGHT", -10, -49)
    aLine2:SetJustifyH("LEFT")
    aLine2:SetText("This addon was made with AI under the direction of |cFFFFD100Angry Jesus|r.")

    local aLine3 = c1:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    aLine3:SetPoint("TOPLEFT", 10, -68)
    aLine3:SetPoint("TOPRIGHT", -10, -68)
    aLine3:SetJustifyH("LEFT")
    aLine3:SetTextColor(C.muted[1], C.muted[2], C.muted[3])
    aLine3:SetText("Part of the Angry Jesus Addons collection.")

    -- Card 2: Report Bugs & Community (Discord)
    local c2 = CreateAboutCard(aboutWrap, "Report Bugs & Community (Discord)", 128)
    c2:SetPoint("TOPLEFT", c1, "BOTTOMLEFT", 0, -8)
    c2:SetPoint("TOPRIGHT", c1, "BOTTOMRIGHT", 0, -8)

    local dLbl = c2:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    dLbl:SetPoint("TOPLEFT", 10, -31)
    dLbl:SetPoint("TOPRIGHT", -10, -31)
    dLbl:SetJustifyH("LEFT")
    dLbl:SetText("Join Discord to report bugs or share feedback (click & Ctrl+C):")

    local discordBox = CreateCopyBox(c2, NS.DISCORD_URL)
    discordBox:SetPoint("TOPLEFT", 10, -50)
    discordBox:SetPoint("TOPRIGHT", -10, -50)

    local reportBtn = CreateButton(c2, 154, 28, "Copy Bug Report (/dr report)", { 0.11, 0.14, 0.22, 0.96 }, C.border)
    reportBtn:SetPoint("BOTTOMLEFT", 10, 12)
    reportBtn.text:SetFontObject("GameFontHighlightSmall")
    reportBtn:SetScript("OnClick", function() UI:ShowBugReportPopup() end)

    local debugBtn = CreateButton(c2, 154, 28, "Live Debug Log (/dr debug)", { 0.11, 0.14, 0.22, 0.96 }, C.border)
    debugBtn:SetPoint("BOTTOMRIGHT", -10, 12)
    debugBtn.text:SetFontObject("GameFontHighlightSmall")
    debugBtn:SetScript("OnClick", function() UI:ShowDebugLogPopup() end)

    -- Card 3: Official CurseForge Page
    local c3 = CreateAboutCard(aboutWrap, "Official CurseForge Page", 92)
    c3:SetPoint("TOPLEFT", c2, "BOTTOMLEFT", 0, -8)
    c3:SetPoint("TOPRIGHT", c2, "BOTTOMRIGHT", 0, -8)

    local cfLbl = c3:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    cfLbl:SetPoint("TOPLEFT", 10, -31)
    cfLbl:SetPoint("TOPRIGHT", -10, -31)
    cfLbl:SetJustifyH("LEFT")
    cfLbl:SetText("Download updates & changelogs on CurseForge (click & Ctrl+C):")

    local cfBox = CreateCopyBox(c3, NS.CURSEFORGE_URL)
    cfBox:SetPoint("TOPLEFT", 10, -52)
    cfBox:SetPoint("TOPRIGHT", -10, -52)

    -- Sub-panel 3: Blacklist (Requires First + Last Name)
    local blCard = CreateFrame("Frame", nil, p, BackdropTemplateMixin and "BackdropTemplate")
    blCard:SetPoint("TOPLEFT", 0, -32)
    blCard:SetPoint("BOTTOMRIGHT", 0, 4)
    ApplyGlass(blCard, C.card, C.border)
    blCard:Hide()
    p.blCard = blCard

    local blHdr = blCard:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    blHdr:SetPoint("TOPLEFT", 10, -10)
    blHdr:SetText("PLAYER BLACKLIST (FIRST + LAST NAME REQUIRED)")
    blHdr:SetTextColor(C.crimson[1], C.crimson[2], C.crimson[3])
    p.blHdr = blHdr

    local blSub = blCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    blSub:SetPoint("TOPLEFT", 10, -25)
    blSub:SetPoint("TOPRIGHT", -10, -25)
    blSub:SetJustifyH("LEFT")
    blSub:SetTextColor(C.muted[1], C.muted[2], C.muted[3])
    blSub:SetText("Blocks 1v1/Group invites, Drop-In rolls & Side Bets.")

    local blInput = CreateInput(blCard, 186, 24, false)
    blInput:SetPoint("TOPLEFT", 10, -44)
    p.blInput = blInput

    local blTgt = CreateButton(blCard, 58, 24, NS.L.BTN_TARGET)
    blTgt:SetPoint("LEFT", blInput, "RIGHT", 4, 0)
    blTgt:SetScript("OnClick", function()
        if NS.SafeUnitIsPlayer("target") then
            local tDisp = NS.GetUnitFullNames("target")
            if tDisp then blInput:SetText(tDisp) end
        else
            NS.Engine:SetNotice("Target a player to fill their First and Last name.", "WARN")
        end
    end)

    local blAdd = CreateButton(blCard, 62, 24, "+ Block", { 0.34, 0.12, 0.14, 0.96 }, C.crimson)
    blAdd:SetPoint("LEFT", blTgt, "RIGHT", 4, 0)
    blAdd:SetScript("OnClick", function()
        blInput:ClearFocus()
        local ok, res = NS.AddToBlacklist(blInput:GetText())
        if ok then
            blInput:SetText("")
            NS.Engine:SetNotice("Blacklisted " .. res .. ".", "OK")
        else
            NS.Engine:SetNotice(res, "ERR")
        end
    end)

    p.blRows = {}
    for i = 1, 8 do
        local row = CreateFrame("Frame", nil, blCard)
        row:SetPoint("TOPLEFT", 10, -78 - (i - 1) * 28)
        row:SetPoint("TOPRIGHT", -10, -78 - (i - 1) * 28)
        row:SetHeight(24)

        row.nameText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.nameText:SetPoint("LEFT", 2, 0)
        row.nameText:SetPoint("RIGHT", -68, 0)
        row.nameText:SetJustifyH("LEFT")

        row.remBtn = CreateButton(row, 62, 20, "Remove", C.card, C.border)
        row.remBtn:SetPoint("RIGHT", 0, 0)
        row.remBtn.text:SetFontObject("GameFontHighlightSmall")
        row.remBtn:Hide()

        p.blRows[i] = row
    end

    self.settingsPanel = p
end

function UI:RefreshSettings()
    if not self.settingsPanel then return end
    local p = self.settingsPanel
    local sub = (NS.Engine and NS.Engine.state and NS.Engine.state.settingsSubTab) or "OPTIONS"

    local blList = NS.GetBlacklistList and NS.GetBlacklistList() or {}
    local blLabel = #blList > 0 and ("Blacklist (" .. #blList .. ")") or "Blacklist"

    SetToggleStyle(p.subTabs.OPTIONS, sub == "OPTIONS", "Options")
    SetToggleStyle(p.subTabs.BLACKLIST, sub == "BLACKLIST", blLabel)
    SetToggleStyle(p.subTabs.ABOUT, sub == "ABOUT", "About")

    p.optCard:Hide()
    p.blCard:Hide()
    p.aboutWrap:Hide()

    if sub == "ABOUT" then
        p.aboutWrap:Show()
    elseif sub == "BLACKLIST" then
        for i = 1, 8 do
            local row = p.blRows[i]
            local name = blList[i]
            if name then
                row.nameText:SetText("|cFFF87171" .. name .. "|r")
                row.remBtn:SetScript("OnClick", function()
                    NS.RemoveFromBlacklist(name)
                    NS.Engine:SetNotice("Removed " .. name .. " from Blacklist.", "INFO")
                end)
                row.remBtn:Show()
                row:Show()
            elseif i == 1 then
                row.nameText:SetText("|cFF64748BNo players blacklisted. Enter First + Last name above.|r")
                row.remBtn:Hide()
                row:Show()
            else
                row:Hide()
            end
        end
        p.blCard:Show()
    else
        for k, cb in pairs(p.checks) do
            cb:SetChecked(NS.db and NS.db[k] and true or false)
        end
        if p.groupLockBtn then
            local lockedBy = NS.Engine and NS.Engine.state and NS.Engine.state.groupLockedBy
            if lockedBy then
                p.groupLockBtn.text:SetText("Unlock Group DR (Locked by " .. tostring(lockedBy) .. ")")
                p.groupLockBtn:SetBackdropColor(0.12, 0.44, 0.32, 0.95)
                p.groupLockBtn:SetBackdropBorderColor(C.emerald[1], C.emerald[2], C.emerald[3], 1)
                p.groupLockBtn.borderNormal = C.emerald
            else
                p.groupLockBtn.text:SetText("Lock Group DR for Party/Raid (Leader / Assist)")
                p.groupLockBtn:SetBackdropColor(0.30, 0.12, 0.14, 0.95)
                p.groupLockBtn:SetBackdropBorderColor(C.crimson[1], C.crimson[2], C.crimson[3], 1)
                p.groupLockBtn.borderNormal = C.crimson
            end
        end
        p.optCard:Show()
    end
end

--------------------------------------------------------------------------------
-- Combat-Safe Standalone Diagnostic Popups (/dr report & /dr debug)
--------------------------------------------------------------------------------
local function CreateDiagnosticPopup(frameName, titleText)
    local f = CreateFrame("Frame", frameName, UIParent, BackdropTemplateMixin and "BackdropTemplate")
    f:SetSize(460, 320)
    f:SetPoint("CENTER")
    f:SetFrameStrata("FULLSCREEN_DIALOG")
    f:SetToplevel(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:SetClampedToScreen(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) self:StartMoving() end)
    f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    ApplyGlass(f, C.bg, C.gold)

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", 14, -12)
    title:SetText("|cFFFFD100" .. titleText .. "|r")

    local closeBtn = CreateButton(f, 20, 20, "×", { 0.15, 0.10, 0.12, 0.9 }, C.border)
    closeBtn:SetPoint("TOPRIGHT", -10, -8)
    closeBtn:SetScript("OnClick", function() f:Hide() end)

    local boxBg = CreateFrame("Frame", nil, f, BackdropTemplateMixin and "BackdropTemplate")
    boxBg:SetPoint("TOPLEFT", 12, -36)
    boxBg:SetPoint("BOTTOMRIGHT", -12, 42)
    ApplyGlass(boxBg, { 0.04, 0.05, 0.08, 0.98 }, C.border)

    local sf = CreateFrame("ScrollFrame", nil, boxBg, "UIPanelScrollFrameTemplate")
    sf:SetPoint("TOPLEFT", 6, -6)
    sf:SetPoint("BOTTOMRIGHT", -26, 6)

    local eb = CreateFrame("EditBox", nil, sf)
    eb:SetMultiLine(true)
    eb:SetAutoFocus(false)
    eb:SetFontObject("GameFontHighlightSmall")
    eb:SetWidth(404)
    eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    sf:SetScrollChild(eb)
    f.editBox = eb

    local hint = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hint:SetPoint("BOTTOMLEFT", 14, 14)
    hint:SetTextColor(C.muted[1], C.muted[2], C.muted[3])
    hint:SetText("Press Ctrl+C to copy and paste in Discord.")
    f.hint = hint

    f:Hide()
    return f
end

function UI:ShowBugReportPopup()
    if not self.reportPopup then
        local f = CreateDiagnosticPopup("DevilsDenDeathRollerReportPopup", "Devils Den Death Roller — Copy Bug Report")
        local selBtn = CreateButton(f, 110, 24, "Select All", { 0.14, 0.45, 0.72, 0.95 }, C.cyan)
        selBtn:SetPoint("BOTTOMRIGHT", -12, 10)
        selBtn:SetScript("OnClick", function()
            f.editBox:SetFocus()
            f.editBox:HighlightText()
        end)
        self.reportPopup = f
    end
    local text = NS.BuildBugReportText()
    self.reportPopup.editBox:SetText(text)
    self.reportPopup:Show()
    self.reportPopup.editBox:SetFocus()
    self.reportPopup.editBox:HighlightText()
end

function UI:RefreshDebugLogPopup()
    if not self.debugPopup then return end
    local text = (#NS.debugLog > 0) and table.concat(NS.debugLog, "\n") or "(No debug events logged yet. Roll, invite, or open trade to record live events.)"
    self.debugPopup.editBox:SetText(text)
end

function UI:ShowDebugLogPopup()
    if not self.debugPopup then
        local f = CreateDiagnosticPopup("DevilsDenDeathRollerDebugPopup", "Devils Den Death Roller — Live Debug Log")
        local copyBtn = CreateButton(f, 92, 24, "Select All", { 0.14, 0.45, 0.72, 0.95 }, C.cyan)
        copyBtn:SetPoint("BOTTOMRIGHT", -12, 10)
        copyBtn:SetScript("OnClick", function()
            f.editBox:SetFocus()
            f.editBox:HighlightText()
        end)
        local clearBtn = CreateButton(f, 76, 24, "Clear", { 0.28, 0.10, 0.12, 0.9 }, C.crimson)
        clearBtn:SetPoint("RIGHT", copyBtn, "LEFT", -6, 0)
        clearBtn:SetScript("OnClick", function() NS.ClearDebugLog() end)
        self.debugPopup = f
    end
    self:RefreshDebugLogPopup()
    self.debugPopup:Show()
end

--------------------------------------------------------------------------------
-- Floating Invite & Group Join Toasts
--------------------------------------------------------------------------------
function UI:ShowInviteToast(challenger, wager, cap, isChatInvite, bestOf3, replyTarget, wagerItem)
    if not self.inviteToast then
        local t = CreateFrame("Frame", "DevilsDenDeathRollerInviteToast", UIParent, BackdropTemplateMixin and "BackdropTemplate")
        t:SetSize(316, 98)
        t:SetPoint("TOP", UIParent, "TOP", 0, -130)
        t:SetFrameStrata("FULLSCREEN_DIALOG")
        t:SetToplevel(true)
        ApplyGlass(t, C.bg, C.gold)

        t.title = t:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        t.title:SetPoint("TOP", 0, -10)

        t.desc = t:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        t.desc:SetPoint("TOP", 0, -30)

        t.acceptBtn = CreateButton(t, 134, 26, "Accept", { 0.13, 0.52, 0.38, 0.96 }, C.emerald)
        t.acceptBtn:SetPoint("BOTTOMLEFT", 14, 12)

        t.declineBtn = CreateButton(t, 134, 26, "Decline", { 0.30, 0.12, 0.14, 0.95 }, C.crimson)
        t.declineBtn:SetPoint("BOTTOMRIGHT", -14, 12)

        self.inviteToast = t
    end

    local t = self.inviteToast
    local bo3Tag = bestOf3 and " |cFF38BDF8(Best of 3)|r" or ""
    t.title:SetText("|cFFFFD100Death Roll Challenge!|r" .. bo3Tag)
    local wDisp = (wagerItem and wagerItem ~= "") and wagerItem or NS.FormatGold(wager or 0)
    t.desc:SetText(string.format("%s wants to roll 1-%d for |cFFFFD100%s|r", challenger, cap or 1000, wDisp))
    t.acceptBtn.text:SetText("Accept")
    t.declineBtn.text:SetText("Decline")
    t.acceptBtn:SetScript("OnClick", function()
        t:Hide()
        NS.Engine:AcceptIncomingInvite(challenger, wager, cap, isChatInvite, bestOf3, replyTarget, wagerItem)
    end)
    t.declineBtn:SetScript("OnClick", function()
        t:Hide()
        NS.Engine:DeclineIncomingInvite(challenger, isChatInvite, replyTarget)
    end)
    t:Show()
end

function UI:ShowGroupJoinToast(host, wager, cap, mode, channel)
    if not self.inviteToast then self:ShowInviteToast(host, wager, cap, false) end
    local t = self.inviteToast
    local modeLabel = (mode == "LOSER_PAYS_ALL" and "Loser Pays All") or (mode == "ELIMINATION" and "Elimination") or "Last Standing"
    t.title:SetText("|cFFFFD100Group Death Roll Table!|r")
    t.desc:SetText(string.format("%s (%s): %s | 1-%d", host, modeLabel, NS.FormatGold(wager or 1), cap or 1000))
    t.acceptBtn.text:SetText("Join Table")
    t.acceptBtn:SetScript("OnClick", function()
        t:Hide()
        NS.Comm:SendGroup(channel, "GRP_JOIN")
        NS.SafeSendChat("1", channel)
        NS.Print("Joined " .. host .. "'s Death Roll table!")
    end)
    t.declineBtn.text:SetText("Dismiss")
    t.declineBtn:SetScript("OnClick", function() t:Hide() end)
    t:Show()
end

function UI:ShowSideBetToast(bet)
    if not bet then return end
    if not self.inviteToast then self:ShowInviteToast(bet.maker, bet.wager, 1000, false) end
    local t = self.inviteToast
    local wDisp = (bet.wagerItem and bet.wagerItem ~= "") and bet.wagerItem or NS.FormatGold(bet.wager)
    local scopeTxt = (bet.scope == "BO3_ALL" and " (Bo3 Full)") or (bet.scope == "BO3_ROUND" and " (Bo3 Each Rd)") or ""
    t.title:SetText("|cFFFFD100Open Death Roll Side Bet!|r" .. (scopeTxt ~= "" and (" |cFF38BDF8" .. scopeTxt .. "|r") or ""))
    t.desc:SetText(string.format("%s bets |cFFFFD100%s|r on %s to WIN%s", bet.maker, wDisp, bet.backing, scopeTxt))
    t.acceptBtn.text:SetText("Take Side Bet")
    t.acceptBtn:SetScript("OnClick", function()
        t:Hide()
        NS.Engine:TakeSideBet(bet.id)
    end)
    t.declineBtn.text:SetText("Dismiss")
    t.declineBtn:SetScript("OnClick", function() t:Hide() end)
    t:Show()
end

function UI:ShowMatchSideBetInvite(p1, p2, wager, wagerItem, cap, bestOf3)
    if not p1 or not p2 then return end
    if not self.inviteToast then self:ShowInviteToast(p1, wager or 0, cap or 1000, false) end
    local t = self.inviteToast
    local wDisp = (wagerItem and wagerItem ~= "") and wagerItem or NS.FormatGold(wager or 0)
    local bo3Tag = bestOf3 and " |cFF38BDF8(Bo3)|r" or ""
    t.title:SetText("|cFFFFD100Live Death Roll — Side Bets!|r" .. bo3Tag)
    t.desc:SetText(string.format("|cFF38BDF8%s|r vs |cFF38BDF8%s|r — |cFFFFD100%s|r (1-%d)", p1, p2, wDisp, cap or 1000))
    t.acceptBtn.text:SetText("Place Side Bet")
    t.acceptBtn:SetScript("OnClick", function()
        t:Hide()
        if NS.Engine and NS.Engine.state then
            NS.Engine.state.tab = "SIDEBETS"
            NS.Engine.state.sideBetBacking = p1
            NS.Engine.state.sideBetScope = bestOf3 and "BO3_ALL" or "SINGLE"
        end
        UI:ShowMain()
        UI:RefreshAll()
    end)
    t.declineBtn.text:SetText("Dismiss")
    t.declineBtn:SetScript("OnClick", function() t:Hide() end)
    t:Show()
end

--------------------------------------------------------------------------------
-- Minimap Toggle Button (Original 128x128 TGA Icon)
--------------------------------------------------------------------------------
function UI:CreateMinimapButton()
    if not Minimap then return end
    local btn = CreateFrame("Button", "DevilsDenDeathRollerMinimapBtn", Minimap)
    btn:SetSize(31, 31)
    btn:SetFrameStrata("MEDIUM")
    btn:SetFrameLevel(8)
    btn:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    -- Standard Blizzard circular dark backing
    local bg = btn:CreateTexture(nil, "BACKGROUND")
    bg:SetSize(20, 20)
    bg:SetPoint("CENTER", 0, 1)
    bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")

    -- 6-sided die icon neatly centered inside the circular rim
    local iconTex = btn:CreateTexture(nil, "ARTWORK")
    iconTex:SetSize(20, 20)
    iconTex:SetPoint("CENTER", 0, 1)
    iconTex:SetTexture("Interface\\AddOns\\DevilsDenDeathRoller\\Media\\Icon")
    if type(btn.CreateMaskTexture) == "function" and type(iconTex.AddMaskTexture) == "function" then
        local mask = btn:CreateMaskTexture()
        mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        mask:SetAllPoints(iconTex)
        iconTex:AddMaskTexture(mask)
    end

    -- Standard Blizzard circular minimap ring border
    local border = btn:CreateTexture(nil, "OVERLAY")
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT", 0, 0)
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")

    local function UpdatePos()
        local angle = math.rad((NS.db and NS.db.minimapAngle) or 215)
        local radius = ((Minimap:GetWidth() or 140) / 2) + 5
        btn:ClearAllPoints()
        btn:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
    end
    UpdatePos()

    btn:RegisterForDrag("LeftButton")
    btn:SetScript("OnDragStart", function(self)
        self:LockHighlight()
        self:SetScript("OnUpdate", function()
            local mx, my = Minimap:GetCenter()
            local cx, cy = GetCursorPosition()
            local scale = Minimap:GetEffectiveScale()
            local angle = math.deg(math.atan2((cy / scale) - my, (cx / scale) - mx))
            if NS.db then NS.db.minimapAngle = angle end
            UpdatePos()
        end)
    end)
    btn:SetScript("OnDragStop", function(self)
        self:UnlockHighlight()
        self:SetScript("OnUpdate", nil)
    end)
    btn:SetScript("OnMouseDown", function() iconTex:SetPoint("CENTER", 1, 0) end)
    btn:SetScript("OnMouseUp", function() iconTex:SetPoint("CENTER", 0, 1) end)
    btn:SetScript("OnClick", function() UI:Toggle() end)
    btn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine("|cFFFFD100Devils Den Death Roller|r")
        GameTooltip:AddLine("by Angry Jesus", 0.96, 0.77, 0.32)
        GameTooltip:AddLine("Left-click to toggle. Drag along minimap rim to move.", 0.8, 0.85, 0.9)
        GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", function() GameTooltip:Hide() end)

    self.minimapBtn = btn
    self:UpdateMinimapVisibility()
end

function UI:UpdateMinimapVisibility()
    if not self.minimapBtn then return end
    if NS.db and NS.db.showMinimapButton then
        self.minimapBtn:Show()
    else
        self.minimapBtn:Hide()
    end
end

--------------------------------------------------------------------------------
-- Master Refresh & Public API
--------------------------------------------------------------------------------
function UI:UpdateTurnTimer()
    if not self.livePanel or not self.livePanel:IsShown() then return end
    local s = NS.Engine.state
    if s.phase ~= "LIVE" or not NS.db or not NS.db.turnTimerEnabled then return end
    local limit = NS.db.turnTimerSeconds or 45
    local rem = math.max(0, math.floor(limit - (GetTime() - (s.turnStartTime or GetTime()))))
    local who = s.currentTurn or "Anyone"
    local color = rem <= 10 and "|cFFF87171" or "|cFF94A3B8"
    self.livePanel.turnSub:SetText(string.format("Turn: %s  %s(%ds)|r", who, color, rem))
end

function UI:RefreshAll()
    if not self.main then return end
    if InCombatLockdown and InCombatLockdown() then
        if not self.pendingCombatRefresh and NS.LogDebug then
            NS.LogDebug("COMBAT", "Deferred UI:RefreshAll() until combat ends")
        end
        self.pendingCombatRefresh = true
        return
    end
    self.pendingCombatRefresh = false
    local s = NS.Engine.state

    local pill = self.main.syncPill
    if s.syncMode == "SYNCED" then
        pill.dot:SetColorTexture(C.emerald[1], C.emerald[2], C.emerald[3], 1)
        pill.text:SetText("|cFF34D399" .. NS.L.STATUS_SYNCED .. "|r")
        pill:SetBackdropBorderColor(C.emerald[1], C.emerald[2], C.emerald[3], 0.9)
    elseif s.syncMode == "HOST" then
        pill.dot:SetColorTexture(C.amber[1], C.amber[2], C.amber[3], 1)
        pill.text:SetText("|cFFF5C451" .. NS.L.STATUS_HOST .. "|r")
        pill:SetBackdropBorderColor(C.amber[1], C.amber[2], C.amber[3], 0.9)
    else
        pill.dot:SetColorTexture(C.muted[1], C.muted[2], C.muted[3], 1)
        pill.text:SetText("|cFF94A3B8" .. NS.L.STATUS_READY .. "|r")
        pill:SetBackdropBorderColor(C.border[1], C.border[2], C.border[3], 1)
    end

    local openDebts = NS.GetNetDebts and #NS.GetNetDebts() or 0
    if self.main.tabs.LEDGER then
        self.main.tabs.LEDGER.text:SetText(openDebts > 0 and (NS.L.TAB_LEDGER .. " |cFFF5C451(" .. openDebts .. ")|r") or NS.L.TAB_LEDGER)
    end
    local sbCount = s.sideBets and #s.sideBets or 0
    if self.main.tabs.SIDEBETS then
        self.main.tabs.SIDEBETS.text:SetText(sbCount > 0 and ("Side |cFFF5C451(" .. sbCount .. ")|r") or NS.L.TAB_SIDEBETS)
    end

    for id, tb in pairs(self.main.tabs) do
        if id == s.tab then
            tb:SetBackdropColor(0.16, 0.24, 0.36, 0.98)
            tb:SetBackdropBorderColor(C.gold[1], C.gold[2], C.gold[3], 0.95)
            tb.borderNormal = C.gold
        else
            tb:SetBackdropColor(0.10, 0.12, 0.18, 0.92)
            tb:SetBackdropBorderColor(C.border[1], C.border[2], C.border[3], 1)
            tb.borderNormal = C.border
        end
    end

    local nb = self.main.noticeBar
    if s.notice and s.notice ~= "" then
        nb.text:SetText(s.notice)
        local nc = (s.noticeColor == "ERR" and C.crimson) or (s.noticeColor == "WARN" and C.amber) or (s.noticeColor == "OK" and C.emerald) or C.cyan
        nb:SetBackdropBorderColor(nc[1], nc[2], nc[3], 0.9)
        nb:Show()
        self.main.content:SetPoint("TOPLEFT", 12, -96)
    else
        nb:Hide()
        self.main.content:SetPoint("TOPLEFT", 12, -70)
    end

    self:RefreshSideBetDock()

    self.duelSetupPanel:Hide()
    self.groupSetupPanel:Hide()
    if self.sideBetsPanel then self.sideBetsPanel:Hide() end
    self.livePanel:Hide()
    self.payoutPanel:Hide()
    self.ledgerPanel:Hide()
    self.settingsPanel:Hide()

    if s.tab == "SIDEBETS" then
        self:RefreshSideBets()
        if self.sideBetsPanel then self.sideBetsPanel:Show() end
        return
    elseif s.tab == "LEDGER" then
        self:RefreshLedger()
        self.ledgerPanel:Show()
        return
    elseif s.tab == "SETTINGS" then
        self:RefreshSettings()
        self.settingsPanel:Show()
        return
    end

    if s.phase == "SETUP" or s.phase == "WAITING_ACCEPT" then
        if s.tab == "DUEL" then
            local p = self.duelSetupPanel
            if not p.oppInput:HasFocus() then p.oppInput:SetText(s.opponent or "") end
            if not p.wagerInput:HasFocus() then p.wagerInput:SetText(s.wagerItem or tostring(s.wager or 10)) end
            if p.wagerChips then
                for _, chip in ipairs(p.wagerChips) do
                    local d = chip.presetDef
                    local isAct = (d.val == "ITEM" and s.wagerItem ~= nil) or (d.val ~= "ITEM" and s.wagerItem == nil and s.wager == d.val)
                    SetToggleStyle(chip, isAct, d.label)
                end
            end
            if not p.capInput:HasFocus() then p.capInput:SetText(tostring(s.startCap or 1000)) end

            SetToggleStyle(p.bo1Btn, not s.bestOf3, "Single Round")
            SetToggleStyle(p.bo3Btn, s.bestOf3, "Best of 3")

            if s.opponent and s.opponent ~= "" then
                local h2h = NS.GetHeadToHead(s.opponent)
                if h2h.total > 0 then
                    local nc = h2h.netGold >= 0 and "|cFF34D399+" or "|cFFF87171"
                    p.oppHint:SetText(string.format("%s  |  H2H: %dW-%dL (%s%s|r)", NS.ColorizeName(s.opponent, s.opponentClass), h2h.wins, h2h.losses, nc, NS.FormatGold(h2h.netGold)))
                else
                    p.oppHint:SetText("Locked: " .. NS.ColorizeName(s.opponent, s.opponentClass) .. "  |cFF64748B(New rival)|r")
                end
                p.startBtn.text:SetText(s.phase == "WAITING_ACCEPT" and "WAITING FOR ACCEPT..." or "CHALLENGE " .. s.opponent:upper())
            else
                p.oppHint:SetText("Leave blank for Drop-In Mode (first /roll locks in)")
                p.startBtn.text:SetText("START DROP-IN LISTENING")
            end
            if s.phase == "WAITING_ACCEPT" then
                p.startBtn:Disable()
                p.hostBtn:Hide()
                if p.cancelWaitBtn then p.cancelWaitBtn:Show() end
            else
                p.startBtn:Enable()
                p.hostBtn:Show()
                if p.cancelWaitBtn then p.cancelWaitBtn:Hide() end
            end
            p:Show()
        else
            local p = self.groupSetupPanel
            if not p.wagerIn:HasFocus() then p.wagerIn:SetText(tostring(s.groupWager or 1)) end
            if not p.capIn:HasFocus() then p.capIn:SetText(tostring(s.startCap or 1000)) end
            local activeCh = NS.GetActiveGroupOnlyChannel()
            if activeCh == "INSTANCE_CHAT" then
                p.chBadge.text:SetText("|cFF38BDF8INSTANCE|r")
                p.chBadge:SetBackdropBorderColor(C.cyan[1], C.cyan[2], C.cyan[3], 0.85)
            elseif activeCh == "RAID" then
                p.chBadge.text:SetText("|cFFF5C451RAID|r")
                p.chBadge:SetBackdropBorderColor(C.amber[1], C.amber[2], C.amber[3], 0.85)
            elseif activeCh == "PARTY" then
                p.chBadge.text:SetText("|cFF34D399PARTY|r")
                p.chBadge:SetBackdropBorderColor(C.emerald[1], C.emerald[2], C.emerald[3], 0.85)
            else
                p.chBadge.text:SetText("|cFF64748BSOLO|r")
                p.chBadge:SetBackdropBorderColor(C.border[1], C.border[2], C.border[3], 0.85)
            end

            SetToggleStyle(p.losBtn, s.groupMode == "LAST_STANDING", "Last Standing")
            SetToggleStyle(p.lpaBtn, s.groupMode == "LOSER_PAYS_ALL", "Loser Pays All")
            SetToggleStyle(p.elimBtn, s.groupMode == "ELIMINATION", "Elimination")

            if s.groupOpen and (s.lobbyRemaining or 0) > 0 then
                p.rHeader:SetText(string.format("TABLE PLAYERS (%d)  —  Starting in |cFFFFD100%ds|r", #s.roster, s.lobbyRemaining))
                p.startGrpBtn.text:SetText(string.format("START NOW (%ds)", s.lobbyRemaining))
                p.openBtn.text:SetText(NS.L.BTN_RESTART_LOBBY)
            else
                p.rHeader:SetText(string.format("TABLE PLAYERS (%d)", #s.roster))
                p.startGrpBtn.text:SetText(NS.L.BTN_LOCK_START)
                p.openBtn.text:SetText(NS.L.BTN_OPEN_LOBBY)
            end

            for i = 1, 8 do
                local row = p.rosterRows[i]
                local entry = s.roster[i]
                if entry then
                    row.playerName = entry.name
                    row.nameText:SetText(NS.ColorizeName(entry.name, entry.classFile))
                    row:Show()
                else
                    row.playerName = nil
                    row:Hide()
                end
            end
            p:Show()
        end

    elseif s.phase == "LIVE" then
        local p = self.livePanel
        local modeTab = s.activeMode or s.tab
        local cap = tonumber(s.currentCap) or 1000
        local startCap = math.max(2, tonumber(s.startCap) or 1000)
        local odds = NS.Engine:GetDeathOddsPercent()

        local liveWagerText = NS.Engine:GetWagerLabel(modeTab == "GROUP")
        if modeTab == "DUEL" and s.bestOf3 then
            p.potLbl:SetText(string.format("Wager: |cFFFFD100%s|r  (Bo3: %d-%d)", liveWagerText, s.bo3MyWins or 0, s.bo3OppWins or 0))
        else
            p.potLbl:SetText("Wager: |cFFFFD100" .. liveWagerText .. "|r")
        end

        if modeTab == "GROUP" and s.groupMode == "ELIMINATION" and s.elimStage == "ELIM_ROUND" then
            local pending = NS.Engine:GetPendingElimPlayers()
            p.oddsLbl:SetText(string.format("Round %d (%d left)", s.elimRound or 1, #pending))
            p.capText:SetText("1-" .. startCap)
            p.barFill:SetWidth(math.max(10, (p.barBg:GetWidth() or 310) - 2))
            p.barFill:SetColorTexture(C.gold[1], C.gold[2], C.gold[3], 0.95)
            p.hero:SetBackdropBorderColor(C.gold[1], C.gold[2], C.gold[3], 0.85)
        else
            local oddsColor = (odds >= 10 and "|cFFF87171") or (odds >= 2 and "|cFFF5C451") or "|cFF38BDF8"
            p.oddsLbl:SetText(string.format("Death: %s%.1f%%|r", oddsColor, odds))
            p.capText:SetText(tostring(cap))

            local ratio = math.log(math.max(1, cap)) / math.log(startCap)
            ratio = math.max(0.03, math.min(1, ratio))
            local maxW = math.max(10, (p.barBg:GetWidth() or 310) - 2)
            p.barFill:SetWidth(maxW * ratio)
            if cap <= 25 then
                p.barFill:SetColorTexture(C.crimson[1], C.crimson[2], C.crimson[3], 0.98)
                p.hero:SetBackdropBorderColor(C.crimson[1], C.crimson[2], C.crimson[3], 0.9)
            elseif cap <= 150 then
                p.barFill:SetColorTexture(C.amber[1], C.amber[2], C.amber[3], 0.95)
                p.hero:SetBackdropBorderColor(C.amber[1], C.amber[2], C.amber[3], 0.85)
            else
                p.barFill:SetColorTexture(C.cyan[1], C.cyan[2], C.cyan[3], 0.95)
                p.hero:SetBackdropBorderColor(C.border[1], C.border[2], C.border[3], 1)
            end
        end

        if NS.Engine:IsMyTurn() then
            if modeTab == "DUEL" and s.syncMode == "HOST" and (s.rollCount or 0) == 0 and s.opponent then
                p.turnSub:SetText("|cFF34D399Roll first|r or wait for |cFFFFD100" .. tostring(s.opponent) .. "|r")
            elseif modeTab == "GROUP" and s.groupMode == "ELIMINATION" and s.elimStage == "ELIM_ROUND" then
                p.turnSub:SetText("|cFF34D399ELIMINATION ROUND — ROLL NOW!|r")
            else
                p.turnSub:SetText("|cFF34D399YOUR TURN TO ROLL!|r")
            end
            p.rollBtn:Enable()
            p.rollBtn.flashBlue = true
            p.rollBtn.borderNormal = C.cyan
            p.rollBtn:SetBackdropColor(0.14, 0.50, 0.82, 0.98)
            p.rollBtn:SetBackdropBorderColor(C.cyan[1], C.cyan[2], C.cyan[3], 1)
            p.rollBtn.text:SetText("|cFFFFFFFFROLL  1 - " .. cap .. "|r")
        else
            local waitName = s.currentTurn or "players"
            if modeTab == "GROUP" and s.groupMode == "ELIMINATION" and s.elimStage == "ELIM_ROUND" then
                local pending = NS.Engine:GetPendingElimPlayers()
                waitName = (pending[1] and pending[1].name) or "others"
            end
            p.turnSub:SetText("|cFFF87171Waiting on|r |cFFFFD100" .. tostring(waitName) .. "|r...")
            p.rollBtn:Disable()
            p.rollBtn.flashBlue = false
            p.rollBtn.borderNormal = C.crimson
            p.rollBtn:SetBackdropColor(0.45, 0.09, 0.11, 0.96)
            p.rollBtn:SetBackdropBorderColor(0.95, 0.28, 0.30, 1)
            p.rollBtn.text:SetText("|cFFFFCCCCWAITING ON " .. tostring(waitName):upper() .. "|r")
        end

        -- Bottom controls: Nudge + Kick AFK (Group) + Cancel
        local showNudge = false
        if modeTab == "GROUP" and s.groupMode == "ELIMINATION" and s.elimStage == "ELIM_ROUND" then
            showNudge = #NS.Engine:GetPendingElimPlayers() > 0
        else
            local nt = s.currentTurn or s.opponent
            showNudge = nt and nt ~= "" and not NS.SamePlayer(nt, NS.GetPlayerName())
        end

        if showNudge and modeTab == "GROUP" then
            p.nudgeBtn:Show()
            p.nudgeBtn:SetWidth(110)
            p.nudgeBtn.text:SetText("Nudge")
            p.skipBtn:Show()
            p.cancelBtn:SetWidth(110)
        elseif showNudge then
            p.nudgeBtn:Show()
            p.nudgeBtn:SetWidth(164)
            p.nudgeBtn.text:SetText("Nudge " .. tostring(s.currentTurn or s.opponent):sub(1, 14))
            p.skipBtn:Hide()
            p.cancelBtn:SetWidth(164)
        else
            p.nudgeBtn:Hide()
            p.skipBtn:Hide()
            p.cancelBtn:SetWidth(336)
        end

        for i = 1, 5 do
            local h = s.rollHistory[i]
            if h then
                p.histLines[i]:SetText(string.format("%s rolled |cFFFFD100%d|r |cFF94A3B8(1-%d)|r", NS.ColorizeName(h.player, h.classFile), h.roll, h.cap))
            else
                p.histLines[i]:SetText(i == 1 and "|cFF64748BNo rolls yet...|r" or "")
            end
        end

        p:Show()

    elseif s.phase == "PAYOUT" then
        local p = self.payoutPanel
        local iWon = NS.SamePlayer(s.winner, NS.GetPlayerName())
        if iWon then
            p.headline:SetText("|cFF34D399YOU WON!|r")
            p.banner:SetBackdropBorderColor(C.emerald[1], C.emerald[2], C.emerald[3], 1)
        else
            p.headline:SetText("|cFFF87171DEATH ROLL — YOU HIT 1!|r")
            p.banner:SetBackdropBorderColor(C.crimson[1], C.crimson[2], C.crimson[3], 1)
        end
        p.summary:SetText(s.payoutSummary or "")
        p.sub:SetText(string.format("Finished in %d rolls  |  Starting cap: 1-%d", s.rollCount or 0, s.startCap or 1000))
        local tradeTarget = iWon and s.loser or s.winner
        if tradeTarget == "Table" or not tradeTarget or tradeTarget == "" then
            tradeTarget = s.opponent
        end
        if tradeTarget and tradeTarget ~= "" then
            p.tradeBtn.text:SetText(NS.L.BTN_OPEN_TRADE .. " (" .. tradeTarget .. ")")
            if not (InCombatLockdown and InCombatLockdown()) then
                p.tradeBtn:SetAttribute("type", "macro")
                p.tradeBtn:SetAttribute("macrotext", "/targetexact " .. tradeTarget .. "\n/trade")
            end
        else
            p.tradeBtn.text:SetText(NS.L.BTN_OPEN_TRADE)
            if not (InCombatLockdown and InCombatLockdown()) then
                p.tradeBtn:SetAttribute("type", "macro")
                p.tradeBtn:SetAttribute("macrotext", "/trade")
            end
        end
        local isGrpPayout = ((s.activeMode or s.tab) == "GROUP")
        if not isGrpPayout and s.wagerItem and s.wagerItem ~= "" then
            p.doubleBtn.text:SetText("Rematch (" .. s.wagerItem .. ")")
        else
            local baseW = isGrpPayout and (tonumber(s.groupWager) or 1) or (tonumber(s.wager) or 5)
            p.doubleBtn.text:SetText("Double or Nothing (" .. NS.FormatGold(math.max(1, baseW * 2)) .. ")")
        end
        p:Show()
    end
end

function UI:ShowMain()
    if not self.main then return end
    if InCombatLockdown and InCombatLockdown() then
        self.pendingCombatRefresh = true
        NS.Print("Cannot open Devils Den Death Roller while in combat.")
        return
    end
    self.hiddenForCombat = false
    if NS.Engine and NS.Engine.state.phase == "SETUP" and NS.Engine.state.tab == "DUEL" then
        NS.Engine:SyncOpponentFromTarget(false)
    end
    self.main:Show()
    self:RefreshAll()
end

function UI:Toggle()
    if not self.main then return end
    if InCombatLockdown and InCombatLockdown() then
        NS.Print("Cannot toggle Devils Den Death Roller while in combat.")
        return
    end
    if self.main:IsShown() then
        self.hiddenForCombat = false
        self.main:Hide()
    else
        self:ShowMain()
    end
end

function UI:ResetPosition()
    if not self.main then return end
    if InCombatLockdown and InCombatLockdown() then
        NS.Print("Cannot reset window position while in combat.")
        return
    end
    self.main:ClearAllPoints()
    self.main:SetPoint("CENTER")
end

function UI:Init()
    self:CreateMainWindow()
    self:CreateMinimapButton()
    self:RefreshAll()

    -- Combat lockdown deferred refresh + Opt-in Auto-Hide in Combat
    local cf = CreateFrame("Frame")
    cf:RegisterEvent("PLAYER_REGEN_DISABLED")
    cf:RegisterEvent("PLAYER_REGEN_ENABLED")
    cf:SetScript("OnEvent", function(_, event)
        if not UI.main then return end
        if event == "PLAYER_REGEN_DISABLED" then
            if NS.db and NS.db.autoHideInCombat and UI.main:IsShown() and not (InCombatLockdown and InCombatLockdown()) then
                UI.hiddenForCombat = true
                UI.main:Hide()
            end
        elseif event == "PLAYER_REGEN_ENABLED" then
            if NS.db and NS.db.autoHideInCombat and UI.hiddenForCombat then
                UI.hiddenForCombat = false
                UI.main:Show()
                UI:RefreshAll()
            elseif UI.pendingCombatRefresh then
                UI.pendingCombatRefresh = false
                UI:RefreshAll()
            end
        end
    end)
end
