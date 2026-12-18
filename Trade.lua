local _, NS = ...

local Trade = {}
NS.Trade = Trade

Trade.activePartner = nil
Trade.activeDebt = nil -- { opponent, netGold, count, entryIds }
Trade.lastPartnerGold = 0
Trade.lastPlayerGold = 0

local function FindUnitTokenForPlayer(playerName)
    if NS.SafeUnitIsPlayer("target") then
        local tDisp = NS.GetUnitFullNames("target")
        if NS.SamePlayer(tDisp, playerName) then return "target" end
    end
    if IsInRaid() then
        for i = 1, 40 do
            local u = "raid" .. i
            if UnitExists(u) and not NS.SafeUnitIsUnit(u, "player") then
                local uDisp = NS.GetUnitFullNames(u)
                if NS.SamePlayer(uDisp, playerName) then return u end
            end
        end
    elseif IsInGroup() then
        for i = 1, 4 do
            local u = "party" .. i
            if UnitExists(u) then
                local uDisp = NS.GetUnitFullNames(u)
                if NS.SamePlayer(uDisp, playerName) then return u end
            end
        end
    end
    return nil
end

function Trade:OpenTradeWith(playerName)
    if not playerName or playerName == "" then return end
    if InCombatLockdown() then
        NS.Print("Finish combat before opening trade.")
        return
    end
    local unit = FindUnitTokenForPlayer(playerName)
    if unit then
        if NS.SafeCheckInteractDistance(unit, 2) then
            if type(InitiateTrade) == "function" then
                pcall(InitiateTrade, unit)
            end
            return
        else
            NS.Print("Move closer to " .. playerName .. " to open trade.")
            return
        end
    end
    NS.Print("Move near " .. playerName .. " and click Trade again (or open trade directly — your Net Tab verification appears automatically).")
end

function Trade:CreateHUD()
    if self.hud or not TradeFrame then return end

    local hud = CreateFrame("Frame", "DevilsDenDeathRollerTradeHUD", TradeFrame, BackdropTemplateMixin and "BackdropTemplate")
    hud:SetSize(232, 78)
    hud:SetPoint("TOPLEFT", TradeFrame, "TOPRIGHT", 6, -12)
    hud:SetFrameStrata("HIGH")
    hud:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8",
        edgeSize = 1,
    })
    hud:SetBackdropColor(0.05, 0.06, 0.09, 0.95)
    hud:SetBackdropBorderColor(0.96, 0.77, 0.32, 0.85)
    hud:Hide()

    local title = hud:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    title:SetPoint("TOPLEFT", 10, -8)
    title:SetText("|cFFFFD100Devils Den|r Net Tab")
    hud.title = title

    local status = hud:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    status:SetPoint("TOPLEFT", 10, -24)
    status:SetPoint("TOPRIGHT", -10, -24)
    status:SetJustifyH("LEFT")
    hud.status = status

    local fillBtn = CreateFrame("Button", nil, hud, BackdropTemplateMixin and "BackdropTemplate")
    fillBtn:SetSize(212, 22)
    fillBtn:SetPoint("BOTTOM", 0, 8)
    fillBtn:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8",
        edgeSize = 1,
    })
    fillBtn:SetBackdropColor(0.16, 0.45, 0.75, 0.9)
    fillBtn:SetBackdropBorderColor(0.35, 0.70, 1.0, 1.0)
    fillBtn.text = fillBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    fillBtn.text:SetPoint("CENTER")
    fillBtn:SetScript("OnClick", function()
        if InCombatLockdown and InCombatLockdown() then return end
        if Trade.activeDebt and Trade.activeDebt.netGold < 0 then
            local copper = math.floor(math.abs(Trade.activeDebt.netGold) * 10000)
            if copper > 0 and type(SetTradeMoney) == "function" then
                pcall(SetTradeMoney, copper)
            end
        end
    end)
    hud.fillBtn = fillBtn

    self.hud = hud
end

function Trade:UpdateHUD()
    if not self.hud then self:CreateHUD() end
    if not self.hud then return end

    if not TradeFrame or not TradeFrame:IsShown() then
        self.hud:Hide()
        return
    end

    local okN, npcName = pcall(UnitName, "npc")
    local partner = okN and NS.StripRealm(npcName) or nil
    self.activePartner = partner
    local debt = partner and NS.GetNetDebtWith(partner) or nil
    self.activeDebt = debt

    if not debt or debt.netGold == 0 then
        self.hud:Hide()
        return
    end

    local owed = math.abs(debt.netGold)
    local gamesTag = debt.count > 1 and (" (" .. debt.count .. " games)") or ""
    local okT, rawT = pcall(function() return type(GetTargetTradeMoney) == "function" and GetTargetTradeMoney() or 0 end)
    local okP, rawP = pcall(function() return type(GetPlayerTradeMoney) == "function" and GetPlayerTradeMoney() or 0 end)
    local targetCopper = (okT and not NS.IsSecret(rawT) and tonumber(rawT)) or 0
    local playerCopper = (okP and not NS.IsSecret(rawP) and tonumber(rawP)) or 0
    self.lastPartnerGold = targetCopper / 10000
    self.lastPlayerGold = playerCopper / 10000

    if debt.netGold > 0 then
        -- They owe US
        self.hud.fillBtn:Hide()
        self.hud:SetHeight(56)
        if self.lastPartnerGold >= owed then
            self.hud:SetBackdropBorderColor(0.20, 0.83, 0.60, 1.0)
            self.hud.status:SetText(string.format("|cFF34D399%s Verified!|r Ready to settle%s.", NS.FormatGold(owed), gamesTag))
        elseif self.lastPartnerGold > 0 then
            local diff = owed - self.lastPartnerGold
            self.hud:SetBackdropBorderColor(0.97, 0.44, 0.44, 1.0)
            self.hud.status:SetText(string.format("|cFFF87171Short by %s|r (net %s%s)", NS.FormatGold(diff), NS.FormatGold(owed), gamesTag))
        else
            self.hud:SetBackdropBorderColor(0.96, 0.77, 0.32, 0.9)
            self.hud.status:SetText(string.format("%s owes |cFFFFD100%s|r%s", partner, NS.FormatGold(owed), gamesTag))
        end
    else
        -- WE owe them
        self.hud:SetHeight(78)
        self.hud.fillBtn:Show()
        self.hud.fillBtn.text:SetText("Fill Net Tab (" .. NS.FormatGold(owed) .. ")")
        if self.lastPlayerGold >= owed then
            self.hud:SetBackdropBorderColor(0.20, 0.83, 0.60, 1.0)
            self.hud.status:SetText(string.format("|cFF34D399%s placed!|r Click Trade to settle.", NS.FormatGold(owed)))
        else
            self.hud:SetBackdropBorderColor(0.96, 0.77, 0.32, 0.9)
            self.hud.status:SetText(string.format("You owe %s |cFFFFD100%s|r%s", partner, NS.FormatGold(owed), gamesTag))
        end
    end

    self.hud:Show()
end

function Trade:Init()
    local f = CreateFrame("Frame")
    f:RegisterEvent("TRADE_SHOW")
    f:RegisterEvent("TRADE_CLOSED")
    f:RegisterEvent("TRADE_MONEY_CHANGED")
    f:RegisterEvent("TRADE_PLAYER_ITEM_CHANGED")
    f:RegisterEvent("TRADE_ACCEPT_UPDATE")
    f:RegisterEvent("UI_INFO_MESSAGE")

    f:SetScript("OnEvent", function(_, event, arg1, arg2)
        if event == "TRADE_SHOW" or event == "TRADE_MONEY_CHANGED" or event == "TRADE_PLAYER_ITEM_CHANGED" or event == "TRADE_ACCEPT_UPDATE" then
            Trade:UpdateHUD()
        elseif event == "TRADE_CLOSED" then
            if Trade.hud then Trade.hud:Hide() end
        elseif event == "UI_INFO_MESSAGE" then
            local msg = NS.SafeString(arg2) or NS.SafeString(arg1)
            local tradeCompleteText = _G.ERR_TRADE_COMPLETE or "Trade complete."
            if msg and msg == tradeCompleteText and Trade.activeDebt then
                local owed = math.abs(Trade.activeDebt.netGold)
                local paidEnough = (Trade.activeDebt.netGold > 0 and Trade.lastPartnerGold >= owed)
                    or (Trade.activeDebt.netGold < 0 and Trade.lastPlayerGold >= owed)
                if paidEnough then
                    local count = NS.SettleDebtWith(Trade.activePartner)
                    NS.Print(string.format("Net tab settled with %s (%s across %d match%s)!", Trade.activePartner or "opponent", NS.FormatGold(owed), count, count == 1 and "" or "es"))
                    Trade.activeDebt = nil
                    if NS.UI and NS.UI.RefreshAll then NS.UI:RefreshAll() end
                end
            end
        end
    end)
end
