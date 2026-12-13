local authorized = false
local paymentSession={}
local footerProfiles,footerBalances,footerMasked={},{},false
local paymentPanelActive=false
function DDRPayStyleActive() return paymentPanelActive end
DDR_PAY_STYLE_INPUT = nil
local visualStyle
function DDRPayVisualStyle()
    local top=SCREENMAN:GetTopScreen()
    if not top or top:GetName()~="ScreenSelectStyle" then return nil end
    if visualStyle then return visualStyle end
    if GAMESTATE:GetNumSidesJoined()==2 then return "Versus" end
    local ok,index=pcall(function() return top:GetSelectionIndex(GAMESTATE:GetMasterPlayerNumber()) end)
    if ok then return DDRAdditionalLogin.StyleName(index) end
end
local pointPrice = 100


local function changeCoins(delta)
    if delta == 0 then return true end
    local before = GAMESTATE:GetCoins()
    local ok = pcall(function() GAMESTATE:InsertCoin(delta) end)
    return ok and GAMESTATE:GetCoins() == before + delta
end

function DDRPayJoin(pn)
    if GAMESTATE:IsSideJoined(pn) then return true end
    local before = GAMESTATE:GetCoins()
    local ok = pcall(function() GAMESTATE:JoinPlayer(pn) end)
    local after = GAMESTATE:GetCoins()
    if after ~= before and not changeCoins(before-after) then
        Trace("[ArcadePay] provisional join could not reconcile coins")
        return false
    end
    return ok and GAMESTATE:IsSideJoined(pn)
end

local function costs(style)
    local sides = GAMESTATE:GetNumSidesJoined()
    if (style == "versus" and sides ~= 2) or (style ~= "versus" and sides ~= 1) then return end
    local premium = GAMESTATE:GetPremium()
    local units = 1
    if style == "versus" and premium ~= "Premium_2PlayersFor1Credit" then units = 2 end
    if style == "double" and premium ~= "Premium_DoubleFor1Credit" and premium ~= "Premium_2PlayersFor1Credit" then units = 2 end
    local perCredit = tonumber(PREFSMAN:GetPreference("CoinsPerCredit"))
    if not perCredit or perCredit < 1 then return end
    return units*perCredit, units*pointPrice
end

local pregame = {
    ScreenTitleMenu=true, ScreenTitleJoin=true, ScreenLogo=true,
    ScreenWarning=true, ScreenCompany=true, ScreenDemonstration=true, ScreenHowToPlay=true,
}

function DDRPayCanEnterGameplay()
    return GAMESTATE:GetCoinMode() ~= "CoinMode_Pay" or authorized
end

function DDRPayEntry()
    local layer, callback
    return Def.Actor {
        InitCommand=function(self) self:queuecommand("BindPay") end,
        BindPayCommand=function(self)
            layer = self:GetParent()
            while layer and layer:GetName() ~= "ScreenSystemLayer" do layer = layer:GetParent() end
            if not layer then return end
            callback = function(event)
                if DDRAdditionalLogin.Input(event) then return true end
                if type(DDRPaseliSettingsInput)=="function" and DDRPaseliSettingsInput(event) then return true end
                if not event or GAMESTATE:GetCoinMode() ~= "CoinMode_Pay" then return false end
                local screen = SCREENMAN:GetTopScreen()
                if not screen then return false end
                local name = screen:GetName()
                if name == "ScreenSelectStyle" then
                    if not DDR_PAY_STYLE_INPUT or DDR_PAY_STYLE_INPUT.screen ~= screen then
                        -- Profile creation can replace/reload screen actors. Ask only
                        -- the current style actor to publish its live input binding.
                        MESSAGEMAN:Broadcast("ArcadePayInputNeeded", {Screen=screen})
                    end
                    if DDR_PAY_STYLE_INPUT and DDR_PAY_STYLE_INPUT.screen == screen then return DDR_PAY_STYLE_INPUT.handle(event) end
                    if event.type == "InputEventType_FirstPress" and (event.GameButton == "Start" or event.GameButton == "Center") then
                        Trace("[ArcadePay] style input unavailable; players="..GAMESTATE:GetNumSidesJoined())
                    end
                    return event.GameButton == "Start" or event.GameButton == "Center"
                end
                if not pregame[name] then return false end
                if event.GameButton ~= "Start" then
                    local handled=type(CardTransitionInput)=="function" and CardTransitionInput(event)==true
                    if handled and CARD_BUSY then
                        local timer=screen:GetChild("Timer")
                        if timer then pcall(function() timer:pause() end) end
                    end
                    return handled
                end
                if event.type ~= "InputEventType_FirstPress" then return true end
                -- This callback runs before the general ingress guard. A covered
                -- PAY title keeps the native screen idle while CARD_BUSY is true.
                if type(CardLanguageJoinInput)=="function" and CardLanguageJoinInput(event) then return true end
                if CARD_BUSY or (screen:IsTransitioning() and name~="ScreenWarning") then return true end
                if not DDRPayJoin(event.PlayerNumber or PLAYER_1) then return true end
                SOUND:PlayOnce(THEME:GetPathS("Common","start"))
                local target = Branch.StartGame()
                if target ~= "ScreenSelectLanguage" then
                    SCREENMAN:SetNewScreen(target)
                    return true
                end
                CARD_BUSY = true
                local timer=screen:GetChild("Timer")
                if timer then pcall(function() timer:pause() end) end
                local closeSeconds = CARD_PASS_CLOSE_SEC or 0.25
                MESSAGEMAN:Broadcast("ScreenCover", {
                    op="close", kind="door", openOn=target, sec=closeSeconds, waitLanguageReady=true
                })
                -- Use the same covered wait as card/HOME entry, including audio tail.
                MESSAGEMAN:Broadcast("CardGoLogin")
                Trace("[ArcadePay] title Start: closing door from "..name)
                return true
            end
            layer:AddInputCallback(callback)
        end,
        ScreenChangedMessageCommand=function()
            local screen = SCREENMAN:GetTopScreen()
            if screen and pregame[screen:GetName()] then authorized = false; visualStyle=nil; paymentSession={}; footerProfiles,footerBalances,footerMasked={},{},false; DDRAdditionalLogin.Reset() end
            if screen and screen:GetName()=="ScreenCaution" then footerMasked=true end
        end,
        OffCommand=function()
            if layer and callback then pcall(function() layer:RemoveInputCallback(callback) end) end
        end
    }
end

-- Reference coordinates are 1920 x 1080; one root transform fits both engines.
-- Reservations stay in memory until every participating side confirms.
function DDRPayStylePanel()
    local screen, timer, binding, selectedStyle, settled, leaving
    local inputClosed=false
    local slots, age = {}, 0
    local singleMoveRemaining=0
    local SELECT_SECONDS, CONFIRM_SECONDS, FADE_SECONDS = 20, 0.80, 0.25
    local RECEIPT_SECONDS=5
    local RIPPLE_COUNT, RIPPLE_DURATION, RIPPLE_GAP, RIPPLE_REST = 3, 0.48, 0.13, 0.20
    local WHITE, YELLOW, GREEN = {1,1,1,1}, {1,1,0.05,1}, {0.38,1,0.08,1}
    local lang = tostring(THEME:GetCurLanguage()):sub(1,2)
    local chosen=type(GetUserPref)=="function" and GetUserPref("OptionRowLanguage") or nil
    lang=({jp="ja",en="en",kor="ko"})[chosen] or lang
    local messages = {
        ja={premium="PASELIでプレミアムプレー", normal="PASELIでノーマルプレー", credit="CREDITでノーマルプレー",creditPremium="CREDITでプレミアムプレー", cancel="キャンセル",
            tax="ポイント", more="あと %dコイン", ready="利用可能", pending="PASELI処理中…", coinPending="CREDIT処理中…", received="PASELIを使用しました。",
            coinReceived="CREDITを使用しました。", used="使用", balance="残高", wait="もう一方の選択を待っています", title="プレミアムプレーで遊ぶと…",
            benefits={"① 安心の全曲プレー保証", "② いろいろなオプションが拡充", "   ハイスピードやゲージオプションの細分化！", "③ 条件を満たすとEXTRA STAGEに進出！", "④ コースプレーが選択可能"},
            coins="コインを追加してください", funds="仮想残高が不足しています", system="確定できませんでした", profile="プロフィールでログインしてください", unit="ポイント"},
        en={premium="Premium Play via PASELI.", normal="Normal Play via PASELI.", credit="Normal Play via CREDITS.",creditPremium="Premium Play via CREDITS.", cancel="CANCEL",
            tax="POINTS", more="%d more time(s)", ready="0 more time(s)", pending="Processing PASELI...", coinPending="Processing CREDITS...", received="PASELI payment complete.",
            coinReceived="CREDIT payment complete.", used="Used", balance="Balance", wait="Waiting for the other player", title="PREMIUM PLAY BENEFITS",
            benefits={"1  Play every stage", "2  Extended player options", "    Detailed speed and gauge options", "3  Qualify for EXTRA STAGE", "4  Course play available"},
            coins="Insert more coins", funds="Insufficient virtual balance", system="Could not confirm payment", profile="Log in with a profile", unit="POINTS"},
        ko={premium="PASELI로 PREMIUM PLAY", normal="PASELI로 NORMAL PLAY", credit="CREDIT로 NORMAL PLAY",creditPremium="CREDIT로 PREMIUM PLAY", cancel="취소",
            tax="포인트", more="%d 코인이 더 필요", ready="0 코인이 더 필요", pending="PASELI 처리 중…", coinPending="CREDIT 처리 중…", received="PASELI를 사용했습니다.",
            coinReceived="CREDIT을 사용했습니다.", used="사용", balance="잔액", wait="다른 플레이어의 선택을 기다립니다", title="프리미엄 플레이 혜택",
            benefits={"① 모든 스테이지 플레이 보장", "② 확장된 플레이 옵션", "   상세한 속도 및 게이지 설정", "③ 조건 달성 시 EXTRA STAGE 진출", "④ 코스 플레이 선택 가능"},
            coins="코인을 추가하세요", funds="가상 잔액이 부족합니다", system="확정할 수 없습니다", profile="프로필로 로그인하세요", unit="포인트"},
    }
    local text = messages[lang] or messages.en
    local path = THEME:GetPathG("", "ArcadePay/paseli-medallion.png")
    local buttonPath="ScreenSelectLanguage decorations/"
    local fontName=lang=="ko" and "ArcadePay Korean text" or "ArcadePay Unified text"
    local fontSize=lang=="ko" and 24 or 28
    -- The inner color layer uses the same focus effect as ScreenSelectLanguage:
    -- alpha 0.75 <-> 0.5, period 0.3 seconds, additive on green faces.
    local function faceCommands(tint)
        tint=tint or WHITE
        return {
            InitCommand=function(a) a:xy(325,0):diffuse(tint):diffusealpha(0.5) end,
            GainFocusCommand=function(a)
                a:finishtweening():diffusealpha(1):diffuseshift()
                    :effectcolor1({tint[1],tint[2],tint[3],0.75})
                    :effectcolor2({tint[1],tint[2],tint[3],0.5}):effectperiod(0.3)
            end,
            LoseFocusCommand=function(a) a:finishtweening():stopeffect():diffuse(tint):diffusealpha(0.5) end,
        }
    end
    local function quad(name,x,y,w,h,color,bottom)
        return Def.Quad {Name=name, InitCommand=function(s)
            s:xy(x,y):setsize(w,h):diffuse(color)
            if bottom then s:diffusebottomedge(bottom) end
        end}
    end
    local choiceOffsets = {
        ja={["PASELIでプレミアムプレー"]=3.25,["PASELIでノーマルプレー"]=3.0,["CREDITでノーマルプレー"]=3.0,["CREDITでプレミアムプレー"]=3.25,["キャンセル"]=1.75},
        en={["Premium Play via PASELI."]=-0.75,["Normal Play via PASELI."]=-0.75,["Normal Play via CREDITS."]=-0.75,["Premium Play via CREDITS."]=-0.75,["CANCEL"]=2.0},
        ko={["PASELI로 PREMIUM PLAY"]=-0.75,["PASELI로 NORMAL PLAY"]=-0.75,["CREDIT로 NORMAL PLAY"]=-0.75,["CREDIT로 PREMIUM PLAY"]=-0.75,["취소"]=-0.75},
    }
    local function label(name,value,x,y,size,width,align,color,plain,latin)
        if name=="Label" then
            -- Native anti-aliased stroke atlas: the approved radius, one fill,
            -- no offset text copies. Korean glyphs share the Latin cap height.
            local scale=size/(lang=="ko" and 24 or 28)
            local function place(t,value)
                t:settext(value):y(((choiceOffsets[lang] or choiceOffsets.en)[value] or 0)*scale)
            end
            return Def.BitmapText {Name=name,Font="ArcadePay Choice "..(choiceOffsets[lang] and lang or "en"),Text=value,
                InitCommand=function(t)
                    t:x(x):valign(0.5):zoom(scale):horizalign(align or "HorizAlign_Left"):maxwidth(width/scale)
                        :diffuse(color or WHITE):strokecolor({0,0,0,1}):shadowlength(0)
                    place(t,value)
                end,
                PayTextCommand=function(t,p) place(t,p.value) end}
        end
        -- Numeric P amounts use one atlas and one scale in every language.
        local face = latin and "ArcadePay Unified text" or fontName
        local base = latin and 28 or fontSize
        local frame=Def.ActorFrame {Name=name,InitCommand=function(t) t:xy(x,y) end,
            PayTextCommand=function(t,p)
                for i=1,9 do t:GetChild("Ink"..i):settext(p.value) end
            end}
        -- Heavier shared outline, independent of the source atlas or script.
        local r=1.0+size/base
        local d=r/math.sqrt(2)
        for i,o in ipairs({{-r,0},{r,0},{0,-r},{0,r},{-d,-d},{d,-d},{-d,d},{d,d},{0,0}}) do
            frame[#frame+1]=Def.BitmapText {Name="Ink"..i,Font=face,Text=value,InitCommand=function(t)
                t:xy(o[1],o[2]):valign(0.5):zoom(size/base):horizalign(align or "HorizAlign_Left"):maxwidth(width/(size/base))
                t:diffuse(i==9 and (color or WHITE) or {0,0,0,1}):strokecolor(plain and {0,0,0,0} or {0,0,0,1})
                if plain then t:visible(i==9):shadowlength(0) end
            end}
        end
        return frame
    end
    local function rounded(name,x,y,w,h,radius,thickness,color)
        local vertices={}
        local outer,inner={},{}
        local centers={{-w/2+radius,-h/2+radius},{w/2-radius,-h/2+radius},
            {w/2-radius,h/2-radius},{-w/2+radius,h/2-radius}}
        for corner=1,4 do
            for step=0,8 do
                local theta=(corner+1)*math.pi/2+step*math.pi/16
                local cx,cy=centers[corner][1],centers[corner][2]
                outer[#outer+1]={{cx+radius*math.cos(theta),cy+radius*math.sin(theta),0},color}
                inner[#inner+1]={{cx+(radius-(thickness or radius))*math.cos(theta),cy+(radius-(thickness or radius))*math.sin(theta),0},color}
            end
        end
        for index=1,#outer do
            local nextIndex=index%#outer+1
            if thickness then
                for _,p in ipairs({outer[index],outer[nextIndex],inner[nextIndex],outer[index],inner[nextIndex],inner[index]}) do vertices[#vertices+1]=p end
            else
                vertices[#vertices+1]={{0,0,0},color}
                vertices[#vertices+1]=outer[index]
                vertices[#vertices+1]=outer[nextIndex]
            end
        end
        return Def.ActorMultiVertex {Name=name,InitCommand=function(s)
            s:xy(x,y); s:SetDrawState{Mode="DrawMode_Triangles"}; s:SetVertices(vertices)
        end}
    end
    local function sound(name,group,pn)
        DDRSideSound.Play(group or "",name,pn)
    end
    local rippleCache={}
    local function rippleVertices(phase)
        local frame=math.floor((phase or 0)*30)
        if rippleCache[frame] then return rippleCache[frame] end
        phase=frame/30
        local vertices={}
        local radius=157+27*phase
        local halfWidth=2.8*(1-phase)+0.45
        local radii={radius-halfWidth,radius-halfWidth*0.3,radius+halfWidth*0.3,radius+halfWidth}
        local opacity={0,0.55,0.55,0}
        local function point(radius,theta,alpha)
            return {{radius*math.cos(theta),radius*math.sin(theta),0},{1,0.9,0.22,alpha}}
        end
        for band=1,3 do
            for segment=0,95 do
                local a,b=segment*math.pi/48,(segment+1)*math.pi/48
                local p={point(radii[band],a,opacity[band]),point(radii[band+1],a,opacity[band+1]),
                    point(radii[band+1],b,opacity[band+1]),point(radii[band],b,opacity[band])}
                for _,index in ipairs({1,2,3,1,3,4}) do vertices[#vertices+1]=p[index] end
            end
        end
        rippleCache[frame]=vertices
        return vertices
    end
    local function requiredCoins()
        return costs(selectedStyle)
    end
    local function hasProfile(pn)
        local ok,persistent=pcall(function() return PROFILEMAN:IsPersistentProfile(pn) end)
        return ok and persistent==true
    end
    local function virtualCost(slot)
        return 100
    end
    local function totals(proposed,choice)
        local coins,points,creditSides = 0,0,0
        for _,s in ipairs(slots) do
            if s.chosen or s==proposed then
                local method=s==proposed and choice or s.cursor
                if method==3 then creditSides=creditSides+1 else points=points+virtualCost(s) end
            end
        end
        if creditSides>0 then
            local total = requiredCoins()
            if not total then return end
            coins = selectedStyle=="versus" and creditSides==1 and tonumber(PREFSMAN:GetPreference("CoinsPerCredit")) or total
        end
        return coins,points
    end
    local function canChoose(slot,choice)
        if choice==4 then return true end
        if not requiredCoins() then return false end
        if choice==3 then
            local coins=totals(slot,3)
            return coins~=nil and GAMESTATE:GetCoins()>=coins
        end
        if choice~=1 or not slot.paseli or not hasProfile(slot.pn) then return false end
        local id=DDRPayProfileID(slot.pn)
        if not id then return false end
        local points=virtualCost(slot)
        for _,other in ipairs(slots) do
            if other~=slot and other.chosen and other.cursor<3 and DDRPayProfileID(other.pn)==id then
                points=points+virtualCost(other)
            end
        end
        return DDRPayBalance(id)>=points
    end
    local function selectable(slot)
        local choices={}
        for _,choice in ipairs({1,3,4}) do
            if canChoose(slot,choice) then choices[#choices+1]=choice end
        end
        return choices
    end
    local function refreshChoices(slot)
        -- Preserve the accepted offer while its frame is closing. Before
        -- confirmation, include reservations made by the other player.
        if slot.chosen then return end
        slot.enabled={[1]=canChoose(slot,1),[3]=canChoose(slot,3),[4]=true}
        if not slot.active or not slot.enabled[slot.cursor] then slot.cursor=selectable(slot)[1] end
    end
    local function allChosen()
        for _,s in ipairs(slots) do if not s.chosen then return false end end
        return #slots>0
    end
    local function settle()
        if not requiredCoins() then return false,"system" end
        for _,s in ipairs(slots) do
            if s.cursor<3 and not hasProfile(s.pn) then return false,"profile" end
        end
        local coinCost,pointCost=totals()
        if not coinCost then return false,"system" end
        local beforeCoins=GAMESTATE:GetCoins()
        if beforeCoins<coinCost then return false,"coins" end
        local spend={}
        for _,s in ipairs(slots) do
            if s.cursor<3 then
                local id=DDRPayProfileID(s.pn)
                if not id then return false,"profile" end
                spend[id]=(spend[id] or 0)+virtualCost(s)
            end
        end
        if not DDRPayCanSpend(spend) then return false,"funds" end
        local ok=pcall(function() GAMESTATE:ApplyGameCommand("style,"..selectedStyle) end)
        local difference=beforeCoins-GAMESTATE:GetCoins()
        if difference~=0 and not changeCoins(difference) then return false,"system" end
        local current=GAMESTATE:GetCurrentStyle()
        if not ok or not current or current:GetName()~=selectedStyle then return false,"system" end
        if not changeCoins(-coinCost) then return false,"system" end
        local receiptBalances={}
        for id,amount in pairs(spend) do receiptBalances[id]=DDRPayBalance(id)-amount end
        if pointCost>0 and not DDRPaySpend(spend) then
            changeCoins(coinCost)
            return false,"system"
        end
        for _,slot in ipairs(slots) do
            paymentSession[slot.pn]=slot.cursor==3 and "credit" or "paseli"
            if slot.cursor<3 then
                slot.receiptBalance=receiptBalances[DDRPayProfileID(slot.pn)]
                footerBalances[slot.pn]=slot.receiptBalance
            end
        end
        local unassigned=coinCost
        for _,s in ipairs(slots) do
            if s.cursor==3 then
                s.creditAmount=selectedStyle=="versus" and math.min(unassigned,tonumber(PREFSMAN:GetPreference("CoinsPerCredit"))) or unassigned
                unassigned=unassigned-s.creditAmount
            end
        end
        settled,authorized=true,true
        Trace("[ArcadePay] settled style="..selectedStyle.." coins="..coinCost.." virtual="..pointCost.." players="..#slots)
        return true
    end
    local function render(root)
        if not selectedStyle or not paymentPanelActive then return end
        local reservedCoins,reservedPoints=totals()
        for i=1,2 do root:GetChild("FooterP"..i):visible(false) end
        for _,s in ipairs(slots) do
            refreshChoices(s)
            local balance=DDRPayBalance(DDRPayProfileID(s.pn))
            local a=root:GetChild(s.name):GetChild("Contents")
            local receipt=s.chosen and s.elapsed>=CONFIRM_SECONDS
            a:GetChild("Selection"):visible(not s.chosen or s.cursor==3 or not s.receiptOpened)
            a:GetChild("Receipt"):visible(s.chosen==true and s.cursor<3 and s.receiptOpened==true)
            a:GetChild("Border"):diffuse((s.chosen==true and s.cursor<3 and s.receiptOpened==true) and GREEN or {0.70,0.70,0.66,1})
            local r=a:GetChild("Receipt")
            r:GetChild("Pending"):visible(not receipt):playcommand("PayText",{value=s.cursor==3 and text.coinPending or text.pending})
            r:GetChild("Result"):visible(receipt==true)
            r:GetChild("Result"):GetChild("Heading"):playcommand("PayText",{value=s.cursor==3 and text.coinReceived or text.received})
            r:GetChild("Result"):GetChild("Medallion"):visible(s.cursor~=3)
            r:GetChild("Result"):GetChild("CreditMark"):visible(s.cursor==3)
            local burst=math.max(0,s.elapsed-CONFIRM_SECONDS)%(RIPPLE_DURATION+(RIPPLE_COUNT-1)*RIPPLE_GAP+RIPPLE_REST)
            for wave=1,RIPPLE_COUNT do
                local t=burst-(wave-1)*RIPPLE_GAP
                local active=t>=0 and t<RIPPLE_DURATION
                local ripple=r:GetChild("Result"):GetChild("Ripple"..wave)
                ripple:visible(receipt==true and s.cursor<3 and active)
                if active then
                    local phase=t/RIPPLE_DURATION
                    ripple:SetVertices(rippleVertices(phase))
                    ripple:diffusealpha((1-phase)^0.7)
                end
            end
            local perCredit=tonumber(PREFSMAN:GetPreference("CoinsPerCredit")) or 1
            local creditAmount=s.creditAmount or (selectedStyle=="double" and requiredCoins() or perCredit)
            r:GetChild("Result"):GetChild("Used"):playcommand("PayText",{value=s.cursor==3 and tostring(creditAmount/perCredit).." CREDIT" or tostring(virtualCost(s))})
            local after=settled and s.receiptBalance or (balance and balance-(s.chosen and s.cursor<3 and virtualCost(s) or 0))
            root:GetChild("Footer"..s.name):visible(false):playcommand("PayText",{value="PASELI: "..tostring(after or "-")})
            r:GetChild("Result"):GetChild("Balance"):playcommand("PayText",{value=s.cursor==3 and tostring(GAMESTATE:GetCoins()-(settled and 0 or reservedCoins or 0)).." COIN" or tostring(after or "-")})
            r:GetChild("Result"):GetChild("UsedUnit"):visible(s.cursor~=3)
            r:GetChild("Result"):GetChild("BalanceUnit"):visible(s.cursor~=3)
            r:GetChild("Wait"):visible(false)
            local selection=a:GetChild("Selection")
            selection:GetChild("Benefits"):visible(s.paseli)
            for i=1,4 do
                local row=selection:GetChild("Row"..i)
                local order=i==1 and 0 or i==3 and 1 or 2
                row:visible(i~=2 and (s.paseli or i>=3)):y(155+(s.paseli and order or i-3)*103)
                local enabled=s.enabled and s.enabled[i]==true
                row:GetChild("PremiumFace"):visible(enabled)
                row:GetChild("Face"):visible(not enabled)
                local focus=row:GetChild("Highlight")
                local focused=enabled and s.active==true and s.cursor==i
                focus:visible(focused)
                if s.focus~=s.cursor or s.focusActive~=s.active then
                    focus:stoptweening():stopeffect():zoomx(0.97):zoomy(0.9)
                    if focused then focus:playcommand("AnimateFocus") end
                    row:GetChild("Face"):playcommand(focused and "GainFocus" or "LoseFocus")
                    row:GetChild("PremiumFace"):playcommand(focused and "GainFocus" or "LoseFocus")
                end
                if i==3 then
                    row:GetChild("Label"):playcommand("PayText",{value=s.paseli and text.creditPremium or text.credit})
                end
                -- Choice labels are native BitmapText, not nine-layer frames.
                row:GetChild("Label"):diffuse(enabled and (i==3 and not s.paseli and WHITE or YELLOW) or WHITE)
                if i<3 then
                    local original=s.cursor
                    s.cursor=i
                    row:GetChild("Value"):playcommand("PayText",{value=tostring(virtualCost(s)).." P"})
                    s.cursor=original
                elseif i==3 then
                    local offered=totals(s,3) or 0
                    local needed=settled and s.chosen and 0 or math.max(0,offered-GAMESTATE:GetCoins())
                    row:GetChild("Value"):playcommand("PayText",{value=string.format(text.more,needed)})
                end
            end
            s.focus=s.cursor
            s.focusActive=s.active
            selection:GetChild("Error"):playcommand("PayText",{value=s.failure and s.failure~="coins" and s.failure~="funds" and text[s.failure] or ""})
            local receiptClock=s.chosen and s.elapsed>=0.15 or false
            local seconds=receiptClock and math.max(0,RECEIPT_SECONDS-math.max(0,s.elapsed-CONFIRM_SECONDS)) or s.remaining
            a:GetChild("Clock"):GetChild("ClockFace"):playcommand("TimerSeconds",{seconds=seconds,reset=receiptClock~=s.receiptClock,warningAt=s.chosen and -1 or 10})
            local tickSecond=math.ceil(seconds)
            if not s.chosen and not s.closing and s.tickSecond~=nil and tickSecond~=s.tickSecond and tickSecond>=1 and tickSecond<=10 then
                DDRSideSound.Play('MenuTimer','tick',s.pn)
            end
            s.tickSecond=tickSecond
            s.receiptClock=receiptClock
        end
    end
    local updateSerial=0
    local function closedPanelReady(root,slot)
        if not slot.closed or not slot.closedFrame or updateSerial<=slot.closedFrame+1 then return false end
        local ok,zoom=pcall(function() return root:GetChild(slot.name):GetZoomY() end)
        return ok and type(zoom)=="number" and math.abs(zoom)<=0.0001
    end
    local function allClosed(root)
        for _,s in ipairs(slots) do if not closedPanelReady(root,s) then return false end end
        return #slots>0
    end
    local function beginClose(root,slot,seconds)
        if slot.closed or slot.closing then return end
        slot.closing=true
        root:GetChild(slot.name):stoptweening():accelerate(seconds):zoomy(0):queuecommand("PayClosed")
    end
    local function returnTitle(root,manual)
        if settled or leaving then return end
        leaving="title"
        selectedStyle=nil
        sound("_Screen Cancel.ogg")
        sound("_swoosh out.ogg")
        Trace("[ArcadePay] cancellation closing all panels")
        for _,s in ipairs(slots) do beginClose(root,s,FADE_SECONDS) end
    end
    local pendingWithdrawal
    local function finishWithdrawal(root)
        local pending=pendingWithdrawal
        if not pending then return end
        pendingWithdrawal=nil
        leaving=false
        local slot,survivor=pending.slot,pending.survivor
        local before=GAMESTATE:GetCoins()
        local ok=pcall(function() GAMESTATE:UnjoinPlayer(slot.pn) end)
        local delta=before-GAMESTATE:GetCoins()
        if delta~=0 then ok=changeCoins(delta) and ok end
        if not ok or GAMESTATE:IsSideJoined(slot.pn) then returnTitle(root,false); return end
        root:GetChild("Footer"..slot.name):visible(false)
        slots={survivor}
        selectedStyle="single"
        visualStyle="Single"
        MESSAGEMAN:Broadcast("ArcadePayVisualStyle",{Style="Single"})
        singleMoveRemaining=0.45
        -- ScreenSelectMaster has no Lua setter for its selection index. Move its
        -- existing scroller, then commit the actual SINGLE style through GameState.
        pcall(function()
            for name,child in pairs(screen:GetChildren()) do
                if tostring(name):lower():find("scroller",1,true) and type(child.SetDestinationItem)=="function" then child:SetDestinationItem(0) end
            end
        end)
        MESSAGEMAN:Broadcast("ArcadePaySingleFallback",{Player=survivor.pn})
        -- Cancellation may precede the other side's payment choice.
        -- Keep that side's selection open; never settle an unconfirmed offer.
        local paid,reason=true,nil
        if survivor.chosen then paid,reason=settle() end
        if not paid then
            survivor.chosen,survivor.closing,survivor.closed=false,false,false
            survivor.failure=reason
            root:GetChild(survivor.name):stoptweening():visible(true):zoomy(1):diffusealpha(1)
            if reason=="coins" or reason=="funds" then sound("CursorError.ogg",nil,survivor.pn) end
        end
        if not survivor.chosen then
            survivor.remaining=SELECT_SECONDS
            refreshChoices(survivor)
            -- Highlight a valid payment without requiring a direction press.
            -- When only Cancel is available, require an explicit selection.
            if survivor.cursor~=4 then survivor.active=true end
        end
        render(root)
        Trace("[ArcadePay] remaining player continues as SINGLE")
    end
    local function withdraw(root,slot,manual)
        if settled or leaving then return end
        local survivor
        for _,s in ipairs(slots) do if s~=slot and (s.chosen or manual) then survivor=s end end
        if not survivor then returnTitle(root,manual); return end
        sound("_Screen Cancel.ogg",nil,slot.pn)
        sound("_swoosh out.ogg",nil,slot.pn)
        beginClose(root,slot,FADE_SECONDS)
        pendingWithdrawal={slot=slot,survivor=survivor}
        leaving="withdraw"
        -- FinishWithdrawal runs only after this side reports PayClosed.
    end
    local function closeReceipt(root,slot,manual)
        if slot.closing or slot.closed or not slot.chosen then return end
        if manual then sound("start","Common",slot.pn) end
        sound("_swoosh out.ogg",nil,slot.pn)
        beginClose(root,slot,0.15)
    end
    local function enter(root,style)
        DDRAdditionalLogin.LockPayment()
        paymentPanelActive=true
        selectedStyle,settled,leaving,age=style,false,false,0
        MESSAGEMAN:Broadcast("ArcadePayOpened")
        local previousVisual=DDRPayVisualStyle()
        visualStyle=style:sub(1,1):upper()..style:sub(2)
        if previousVisual~=visualStyle then MESSAGEMAN:Broadcast("ArcadePayVisualStyle",{Style=visualStyle}) end
        slots={}
        for i,pn in ipairs({PLAYER_1,PLAYER_2}) do
            local a=root:GetChild("P"..i)
            local joined=GAMESTATE:IsSideJoined(pn)
            a:stoptweening():visible(joined):y(570):zoomy(0):diffusealpha(0):decelerate(0.15):y(570):zoomy(1):diffusealpha(1)
            if joined then
                local paseli=hasProfile(pn)
                slots[#slots+1]={pn=pn,name="P"..i,paseli=paseli,active=false,cursor=paseli and 1 or 3,remaining=SELECT_SECONDS,elapsed=0}
            end
        end
        if timer then timer:pause():visible(false) end
        root:stoptweening():diffusealpha(1):visible(true)
        render(root)
        sound("_swoosh in.ogg")
        Trace("[ArcadePay] reference panels opened style="..style.." players="..#slots)
    end
    local function owningStyle(actor)
        local parent=actor
        for _=1,12 do
            if not parent then break end
            if parent:GetName()=="ScreenSelectStyle" then return parent end
            parent=parent:GetParent()
        end
        local top=SCREENMAN:GetTopScreen()
        if top and top:GetName()=="ScreenSelectStyle" then return top end
    end
    local root=Def.ActorFrame {
        Name="ArcadePayPanels",
        InitCommand=function(s) s:xy(0,0):zoomx(SCREEN_WIDTH/1920):zoomy(SCREEN_HEIGHT/1080):draworder(1020):visible(false);s:SortByDrawOrder() end,
        OnCommand=function(self)
            -- Actor definitions may be reused. No completed payment/withdrawal
            -- or queued receipt from the previous visit may consume new Start.
            inputClosed=false
            selectedStyle,settled,leaving=nil,false,false
            slots,age={},0
            pendingWithdrawal,singleMoveRemaining,updateSerial=nil,0,0
            paymentPanelActive=false
            self:stoptweening():visible(false):diffusealpha(0)
            if GAMESTATE:GetCoinMode()~="CoinMode_Pay" then return end
            screen=owningStyle(self)
            if not screen then Trace("[ArcadePay] style owner not ready"); return end
            timer=screen:GetChild("Timer")
            self:SetUpdateFunction(function(actor,dt)
                updateSerial=updateSerial+1
                if SCREENMAN:GetTopScreen()~=screen then return end
                if leaving=="title" then
                    if allClosed(actor) then actor:playcommand("ReturnTitle") end
                    return
                elseif leaving=="withdraw" then
                    if pendingWithdrawal and closedPanelReady(actor,pendingWithdrawal.slot) then finishWithdrawal(actor) end
                    return
                end
                if not selectedStyle or leaving then return end
                age=age+dt
                singleMoveRemaining=math.max(0,singleMoveRemaining-dt)
                local finished=settled and singleMoveRemaining==0
                for _,s in ipairs(slots) do
                    if s.chosen then
                        local previous=s.elapsed
                        s.elapsed=s.elapsed+dt
                        if not s.closing and not s.closed and s.cursor<3 and s.receiptOpened then
                            -- Five seconds of confirmed receipt, independent of MenuTimer.
                            if s.elapsed>=CONFIRM_SECONDS+RECEIPT_SECONDS then closeReceipt(actor,s,false) end
                        end
                        if not s.closed then finished=false end
                    else
                        finished=false
                        s.remaining=math.max(0,s.remaining-dt)
                        if s.remaining<=0 then withdraw(actor,s,false) return end
                    end
                end
                render(actor)
                if finished and not leaving and allClosed(actor) then
                    leaving=true
                    actor:playcommand("Proceed")
                end
            end)
            local function handle(event)
                local key=event.GameButton
                if not key or key=="" or key=="Invalid" then
                    key=({devicebutton_enter="Start",devicebutton_escape="Back",devicebutton_up="MenuUp",devicebutton_down="MenuDown",
                        devicebutton_left="MenuLeft",devicebutton_right="MenuRight"})[tostring(event.DeviceInput and event.DeviceInput.button or ""):lower()]
                end
                if key=="Center" then key="Start" end
                if leaving then return true end
                if key=="Coin" then return false end
                if screen:IsTransitioning() then return selectedStyle~=nil or key=="Start" end
                if event.type~="InputEventType_FirstPress" then return selectedStyle~=nil or key=="Start" end
                if not selectedStyle then
                    if key~="Start" then return false end
                    local style
                    if GAMESTATE:GetNumSidesJoined()==2 then
                        -- VERSUS is the only valid style for two joined sides.
                        -- Do not depend on a cursor retained by the native
                        -- profile-creation owner (which may have been P2).
                        style="versus"
                    else
                        for _,owner in ipairs({PLAYER_1,PLAYER_2}) do
                            if GAMESTATE:IsSideJoined(owner) then
                                local ok,index=pcall(function() return screen:GetSelectionIndex(owner) end)
                                local name=ok and DDRAdditionalLogin.StyleName(index)
                                style=name and name:lower()
                                break
                            end
                        end
                    end
                    if style then
                        local anyProfile=false
                        for _,owner in ipairs({PLAYER_1,PLAYER_2})do
                            if GAMESTATE:IsSideJoined(owner)and hasProfile(owner)then anyProfile=true end
                        end
                        if anyProfile then enter(self,style)
                        else
                            local price=costs(style)
                            if not price or GAMESTATE:GetCoins()<price then
                                sound('CursorError.ogg',nil,event.PlayerNumber or GAMESTATE:GetMasterPlayerNumber())
                                Trace('[ArcadePay] guest credit declined style='..style)
                                return true
                            end
                            selectedStyle=style;slots={}
                            for i,owner in ipairs({PLAYER_1,PLAYER_2})do
                                if GAMESTATE:IsSideJoined(owner)then slots[#slots+1]={pn=owner,name='P'..i,cursor=3,chosen=true}end
                            end
                            local ok,reason=settle()
                            if not ok then
                                selectedStyle=nil;slots={}
                                sound('CursorError.ogg',nil,event.PlayerNumber or GAMESTATE:GetMasterPlayerNumber())
                                Trace('[ArcadePay] guest credit declined '..tostring(reason))
                                return true
                            end
                            DDRAdditionalLogin.LockPayment()
                            leaving=true
                            sound('start','Common',event.PlayerNumber or GAMESTATE:GetMasterPlayerNumber())
                            screen:SetNextScreenName('ScreenCaution')
                            screen:StartTransitioningScreen('SM_GoToNextScreen')
                        end
                    else Trace("[ArcadePay] style cursor unavailable master="..tostring(GAMESTATE:GetMasterPlayerNumber())) end
                    return true
                end
                local pn=event.PlayerNumber or GAMESTATE:GetMasterPlayerNumber()
                local slot
                for _,s in ipairs(slots) do if s.pn==pn then slot=s end end
                if not slot or slot.closing or slot.closed then return true end
                if key=="Start" and slot.chosen and slot.elapsed>=CONFIRM_SECONDS then
                    closeReceipt(self,slot,true)
                    return true
                end
                if settled then return true end
                if key=="Back" then withdraw(self,slot,true) return true end
                if slot.chosen then return true end
                local previousCursor=slot.cursor
                refreshChoices(slot)
                if key=="Start" and slot.active and previousCursor~=slot.cursor then
                    sound("CursorError.ogg",nil,pn);render(self);return true
                end
                local direction=key=="MenuUp" or key=="Up" or key=="MenuLeft" or key=="Left" or key=="MenuDown" or key=="Down" or key=="MenuRight" or key=="Right"
                if not slot.active then
                    if direction then slot.active=true; sound("ScreenTitleMenu change.ogg",nil,pn); render(self) end
                    return true
                end
                if key=="MenuUp" or key=="Up" or key=="MenuLeft" or key=="Left" then
                    local choices=selectable(slot)
                    local index=1; for i,v in ipairs(choices) do if v==slot.cursor then index=i end end
                    slot.cursor=choices[(index-2)%#choices+1]
                elseif key=="MenuDown" or key=="Down" or key=="MenuRight" or key=="Right" then
                    local choices=selectable(slot)
                    local index=1; for i,v in ipairs(choices) do if v==slot.cursor then index=i end end
                    slot.cursor=choices[index%#choices+1]
                elseif key=="Start" then
                    if slot.cursor==4 then withdraw(self,slot,true) return true end
                    if not canChoose(slot,slot.cursor) then sound("CursorError.ogg",nil,pn);render(self);return true end
                    slot.chosen,slot.elapsed,slot.receiptOpened=true,0,false
                    -- Validate and reserve before starting a visual transition.
                    local c,p=totals()
                    local balance=DDRPayBalance(DDRPayProfileID(slot.pn))
                    local failure=not c and "system" or GAMESTATE:GetCoins()<c and "coins" or (slot.cursor<3 and (not balance or balance<virtualCost(slot))) and "funds"
                    if not failure and allChosen() then
                        local ok,reason=settle()
                        if not ok then failure=reason end
                    end
                    if failure then
                        self:GetChild(slot.name):stoptweening():zoomy(1):diffusealpha(1)
                        slot.chosen,slot.failure=false,failure
                        if failure=="coins" or failure=="funds" then sound("CursorError.ogg",nil,pn) end
                        Trace("[ArcadePay] declined "..failure)
                    else
                        sound("start","Common",pn)
                        if slot.cursor==3 then
                            -- CREDIT has no processing/payment receipt screen.
                            closeReceipt(self,slot,false)
                        else
                            local panel=self:GetChild(slot.name)
                            local connecting=self:GetChild("PayConnecting"..slot.name)
                            connecting:playcommand("ConnectPlay"):sleep(0.25):queuecommand("PayReceiptConnectClose")
                            panel:stoptweening():accelerate(0.15):zoomy(0):queuecommand("PayReceiptOpen")
                        end
                        Trace("[ArcadePay] reserved "..slot.name.." choice="..slot.cursor)
                    end
                    render(self)
                    return true
                else return true end
                slot.failure=nil
                sound("ScreenTitleMenu change.ogg",nil,pn)
                render(self)
                return true
            end
            binding={screen=screen,handle=handle}
            DDR_PAY_STYLE_INPUT=binding
            Trace("[ArcadePay] style input bound players="..GAMESTATE:GetNumSidesJoined().." master="..tostring(GAMESTATE:GetMasterPlayerNumber()))
        end,
        ArcadePayInputNeededMessageCommand=function(self,param)
            if inputClosed or not param or owningStyle(self)~=param.Screen then return end
            if not binding then self:playcommand("On"); return end
            screen=param.Screen
            timer=screen:GetChild("Timer")
            binding.screen=screen
            DDR_PAY_STYLE_INPUT=binding
            Trace("[ArcadePay] style input rebound players="..GAMESTATE:GetNumSidesJoined())
        end,
        FinishWithdrawalCommand=finishWithdrawal,
        ReturnTitleCommand=function(self)
            if not allClosed(self) then return end
            for _,slot in ipairs(slots) do
                local ok,zoom=pcall(function() return self:GetChild(slot.name):GetZoomY() end)
                if ok and type(zoom)=="number" and math.abs(zoom)>0.0001 then return end
            end
            Trace("[ArcadePay] all panels closed; returning to title")
            if SCREENMAN:GetTopScreen()==screen and not settled then
                paymentPanelActive=false
                SCREENMAN:SetNewScreen(type(Branch.TitleMenu)=="function" and Branch.TitleMenu() or "ScreenTitleJoin")
            end
        end,
        ProceedCommand=function(self)
            if SCREENMAN:GetTopScreen()~=screen or not settled or not allClosed(self) then return end
            screen:SetNextScreenName("ScreenCaution")
            screen:StartTransitioningScreen("SM_GoToNextScreen")
        end,
        CoinsChangedMessageCommand=render,
        CoinInsertedMessageCommand=render,
        OffCommand=function(self)
            inputClosed=true
            paymentPanelActive=false
            self:SetUpdateFunction(nil)
            if DDR_PAY_STYLE_INPUT==binding then DDR_PAY_STYLE_INPUT=nil end
        end,
    }
    for i=1,2 do
        local selection=Def.ActorFrame {Name="Selection"}
        for index,content in ipairs({text.premium,text.normal,text.credit,text.cancel}) do
            local y=155+(index-1)*103
            selection[#selection+1]=Def.ActorFrame {Name="Row"..index,
                InitCommand=function(s) s:y(y) end,
                DDRPayButtonLayer(nil,"back.png",596,74,270,52,16,false),
                DDRPayButtonLayer("Face","back.png",596,74,270,52,16,false,faceCommands({0.65,0.65,0.65,1})),
                DDRPayButtonLayer("PremiumFace","color.png",596,74,270,52,16,true,faceCommands()),
                DDRPayButtonLayer("Highlight","line.png",640,124,294,82,24,false,{
                    InitCommand=function(a) a:xy(325,0):zoomx(0.97):zoomy(0.9):diffusealpha(1) end,
                    AnimateFocusCommand=function(a)
                        if not a:GetVisible() then return end
                        a:finishtweening():linear(0.15):zoom(1):linear(0.15):zoomx(0.97):zoomy(0.9)
                            :linear(0.15):zoom(1):linear(0.15):zoomx(0.97):zoomy(0.9):sleep(2):queuecommand("AnimateFocus")
                    end,
                }),
                rounded(nil,521,1,198,62,16,nil,{0.25,0.27,0.25,index==4 and 0 or 1}),
                rounded(nil,522,-1,194,58,14,nil,{0,0,0,index==4 and 0 or 1}),
                label("Label",content,40,-3,29,index<4 and 380 or 560,"HorizAlign_Left",index==3 and WHITE or YELLOW),
                label("Value","",index<3 and 531 or 522,0,23,index<3 and 136 or 176,"HorizAlign_Center",WHITE,false,index<3),
            }
            if index<3 then
                local row=selection[#selection]
                row[#row+1]=Def.Sprite {Texture=path,InitCommand=function(s) s:xy(445,0):zoomto(31,31.3) end}
            end
        end
        local benefits=Def.Sprite {Name="Benefits",
            Texture=THEME:GetPathG("", "ArcadePay/instructions-"..(messages[lang] and lang or "en")..".png"),
            InitCommand=function(a) a:xy(325,604):zoomto(596,245) end,
        }
        selection[#selection+1]=benefits
        selection[#selection+1]=label("Error","",325,803,25,560,"HorizAlign_Center",{1,0.43,0.3,1})
        local receipt=Def.ActorFrame {Name="Receipt",
            label("Pending",text.pending,40,193,31,570,"HorizAlign_Left",WHITE),
            label("Wait",text.wait,325,775,23,560,"HorizAlign_Center",{0.75,0.8,0.75,1}),
            Def.ActorFrame {Name="Result",
                label("Heading",text.received,40,193,31,570,"HorizAlign_Left",WHITE),
                Def.ActorMultiVertex {Name="Ripple1",InitCommand=function(s) s:xy(325,475); s:SetDrawState{Mode="DrawMode_Triangles"}; s:SetVertices(rippleVertices()) end},
                Def.ActorMultiVertex {Name="Ripple2",InitCommand=function(s) s:xy(325,475); s:SetDrawState{Mode="DrawMode_Triangles"}; s:SetVertices(rippleVertices()) end},
                Def.ActorMultiVertex {Name="Ripple3",InitCommand=function(s) s:xy(325,475); s:SetDrawState{Mode="DrawMode_Triangles"}; s:SetVertices(rippleVertices()) end},
                Def.Sprite {Name="Medallion",Texture=path,InitCommand=function(s) s:xy(325,475):zoomto(315,319) end},
                label("CreditMark","CREDIT",325,475,65,500,"HorizAlign_Center",YELLOW),
                quad(nil,325,723,550,108,{0.46,0.48,0.44,1}),
                quad(nil,325,723,546,104,{0,0,0,0.85}),
                quad("UsedUnderline",325,717,510,1.5,{0.38,0.4,0.36,1}),
                quad("BalanceUnderline",325,761,510,1.5,{0.38,0.4,0.36,1}),
                label(nil,text.used,95,692.5,29,160,"HorizAlign_Left",WHITE,true),
                label(nil,text.balance,95,736.5,29,160,"HorizAlign_Left",WHITE,true),
                label("Used","",525,692.5,32,300,"HorizAlign_Right",YELLOW,true,true),
                label("Balance","",525,736.5,32,300,"HorizAlign_Right",YELLOW,true,true),
                label("UsedUnit","P",565,692.5,26,30,"HorizAlign_Right",WHITE,true,true),
                label("BalanceUnit","P",565,736.5,26,30,"HorizAlign_Right",WHITE,true,true),
            },
        }
        root[#root+1]=Def.ActorFrame {Name="P"..i,
            InitCommand=function(s) s:xy(i==1 and 160 or 1110,570):visible(false) end,
            PayClosedCommand=function(a)
                for _,slot in ipairs(slots) do
                    if slot.name==a:GetName() and slot.closing then
                        a:zoomy(0):visible(false)
                        slot.closing,slot.closed=false,true
                        slot.closedFrame=updateSerial
                        Trace("[ArcadePay] frame fully closed "..slot.name)
                    end
                end
            end,
            PayReceiptOpenCommand=function(a)
                if leaving then return end
                for _,slot in ipairs(slots) do
                    if slot.name==a:GetName() and slot.chosen and slot.cursor<3 and not slot.receiptOpened then
                        -- Keep the foreground connection overlay alive for its extra 0.2s,
                        -- including the first part of the receipt, without delaying the receipt.
                        slot.receiptOpened=true
                        a:stoptweening():zoomy(0):decelerate(0.15):zoomy(1)
                        sound("_swoosh in.ogg",nil,slot.pn)
                        local panel=a:GetParent()
                        local paymentSound=panel:GetChild("PaseliSound"..slot.name)
                        paymentSound:stop()
                        paymentSound:get():SetProperty("Pan",slot.pn==PLAYER_1 and -1 or 1)
                        paymentSound:play()
                        render(panel)
                    end
                end
            end,
            rounded(nil,325,440,670,900,30,13,{0,0,0,1}),
            rounded("Border",325,440,652,882,20,4,WHITE),
            rounded(nil,325,440,644,874,16,nil,{0,0,0,0.83}),
            Def.ActorMultiVertex {Name="HeaderShade",InitCommand=function(a)
                local v={}
                local function vertex(x,y,u)
                    local f=math.sin(math.pi*u)^1.2
                    return {{x,y,0},{y==6 and .28 or .055,y==6 and .30 or .065,y==6 and .30 or .065,f*(y==6 and .85 or .60)}}
                end
                for n=0,31 do
                    local u,w=n/32,(n+1)/32
                    local x,z=45+560*u,45+560*w
                    for _,q in ipairs({vertex(x,6,u),vertex(z,6,w),vertex(z,66,w),vertex(x,6,u),vertex(z,66,w),vertex(x,66,u)}) do v[#v+1]=q end
                end
                a:SetDrawState{Mode="DrawMode_Triangles"}; a:SetVertices(v)
            end},
            Def.Sprite {Name="PlayerHeading",Texture=THEME:GetPathG("","ScreenSelectProfile/P"..i..".png"),InitCommand=function(s) s:xy(325,36):zoom(1.6) end},
            selection,receipt,
            Def.ActorFrame {Name="Clock",InitCommand=function(s) s:xy(548,-15):zoom(2.1) end, MenuTimerVisual(false,"gold",-1)},
        }
        local side=root[#root]
        local contents=Def.ActorFrame {Name="Contents",InitCommand=function(a) a:y(-440) end}
        for n=1,#side do contents[#contents+1]=side[n] end
        for n=#side,1,-1 do side[n]=nil end
        root[#root+1]=LoadActor(THEME:GetPathB("", "_Connecting"), {
            -- Parent is in 1920x1080 units; the shared dialog uses 1280x720 art.
            x=(i==1 and 160 or 1110)+325,y=570,zoom=1.5,draworder=2000,hold=true,noVerify=true,inSeconds=0.04,outSeconds=0.04,
        })..{Name="PayConnectingP"..i,PayReceiptConnectCloseCommand=function(a) a:playcommand("ConnectClose") end}
        side[1]=contents
        root[#root+1]=Def.Sound {Name="PaseliSoundP"..i,File=THEME:GetPathS("","Paseli.ogg"),Precache=true,SupportPan=true}
        root[#root+1]=label("FooterP"..i,"",i==1 and 16 or 1904,1056,22,300,
            i==1 and "HorizAlign_Left" or "HorizAlign_Right",WHITE)
    end
    return root
end

-- Shared bottom credit strip; method is recorded only after successful settlement.
function DDRPayProfileSeen(pn,id)
    footerProfiles[pn],footerBalances[pn]=id,nil
end
function DDRPayFooterText(pn)
    if GAMESTATE:GetCoinMode()~="CoinMode_Pay" then return "" end
    local top=SCREENMAN:GetTopScreen()
    if top and top:GetName()=="ScreenCaution" then footerMasked=true end
    if not GAMESTATE:IsSideJoined(pn) then
        footerProfiles[pn],footerBalances[pn],paymentSession[pn]=nil,nil,nil
        return "EXTRA PASELI: 0"
    end
    if paymentSession[pn]=="credit" then return "EXTRA PASELI: 0" end
    local id=footerProfiles[pn]
    if paymentSession[pn]=="paseli" or (id and id~="") then
        if footerMasked then return "PASELI: ******" end
        local balance=footerBalances[pn]
        if balance==nil then balance=DDRPayBalance(id) end
        return "PASELI: "..tostring(balance)
    end
    return "EXTRA PASELI: 0"
end
function DDRPayFooter()
    local view=Def.ActorFrame{}
    for i,pn in ipairs({PLAYER_1,PLAYER_2}) do
        local last
        view[#view+1]=Def.BitmapText {Name="PayFooterP"..i,Font="_futura lt medium 24px",
            InitCommand=function(a)
                a:xy(i==1 and SCREEN_LEFT+7 or SCREEN_RIGHT-7,SCREEN_BOTTOM-7.3):zoom(0.43)
                    :horizalign(i==1 and "HorizAlign_Left" or "HorizAlign_Right"):strokecolor({0.3,0.3,0.3,1}):visible(false)
            end,
            RefreshCommand=function(a)
                local value=DDRPayFooterText(pn)
                -- The shared PAY strip persists through doors and intermediate loading screens.
                -- DDRPayFooterText alone controls mode visibility and balance privacy.
                if value~=last then a:settext(value);last=value end
                a:visible(value~="")
            end,
        }
    end
    view.InitCommand=function(a)
        a:SetUpdateFunction(function(root)
            root:GetChild("PayFooterP1"):playcommand("Refresh")
            root:GetChild("PayFooterP2"):playcommand("Refresh")
        end)
    end
    return view
end
