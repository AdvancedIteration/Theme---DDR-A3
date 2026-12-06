local active,profile,cursor,auto,digits=false,nil,0,true,{0,0,1}
local board,top,amountText,hint,errorText
local digitActors,buttons={},{}
local handler
local lang=tostring(THEME:GetCurLanguage()):sub(1,2)
local text=({
    ja={title="PASELI チャージ",auto="オートチャージ",amount="チャージするポイント",unit="ポイント",cancel="キャンセル",ok="決定",help="左右：項目・桁　上下：変更　決定：チャージして保存",error="保存できませんでした。もう一度お試しください。",note="残高が0になると、このポイント数を自動チャージします。"},
    en={title="PASELI Charge",auto="Auto charge",amount="Points to add",unit="points",cancel="Cancel",ok="Confirm",help="Left/Right: field or digit   Up/Down: change   Start: charge and save",error="Could not save. Please try again.",note="At zero balance, automatically add this amount."},
    ko={title="PASELI 충전",auto="자동 충전",amount="충전할 포인트",unit="포인트",cancel="취소",ok="확인",help="좌우: 항목·자리 선택  상하: 변경  결정: 충전 및 저장",error="저장하지 못했습니다. 다시 시도하세요.",note="잔액이 0이 되면 설정한 포인트를 자동 충전합니다."},
})[lang]
text=text or {title="PASELI Charge",auto="Auto charge",amount="Points to add",unit="points",cancel="Cancel",ok="Confirm",help="Left/Right: field   Up/Down: change   Start: charge and save",error="Could not save.",note="Automatically add this amount at zero."}
local instructions=({
    ja={autoHelp="左右・決定：ON／OFF　下：チャージ額へ",help="左右：桁・項目　上下：金額　決定：確認へ",actionHelp="左右：項目　決定：選択した操作を実行",note="残高・チャージ額の上限は100,000ポイントです。\n0ポイントではオートチャージ設定のみ保存します。",limit="チャージ後の残高は100,000ポイントまでです。"},
    en={autoHelp="Left/Right or Start: ON/OFF   Down: amount",help="Left/Right: digit or field   Up/Down: amount   Start: confirm",actionHelp="Left/Right: action   Start: select",note="Balance and charge limit: 100,000 points.\nChoose 0 points to save auto charge settings only.",limit="The balance after charging cannot exceed 100,000 points."},
    ko={autoHelp="좌우·결정: ON/OFF   아래: 충전 금액",help="좌우: 자리·항목   상하: 금액   결정: 확인",actionHelp="좌우: 항목   결정: 선택 실행",note="잔액과 충전 금액의 상한은 100,000포인트입니다.\n0포인트는 자동 충전 설정만 저장합니다.",limit="충전 후 잔액은 100,000포인트를 초과할 수 없습니다."},
})[lang]
instructions=instructions or {autoHelp="Left/Right or Start: ON/OFF   Down: amount",help="Left/Right: field   Up/Down: amount   Start: confirm",actionHelp="Left/Right: action   Start: select",note="Limit: 100,000 points. 0 points saves settings only.",limit="Maximum balance: 100,000 points."}
for k,v in pairs(instructions) do text[k]=v end
local font=lang=="ko" and "ArcadePay Korean text" or "ArcadePay Unified text"
local function sound(name) SOUND:PlayOnce(THEME:GetPathS("",name,true)) end
local function value() return (digits[1]*100+digits[2]*10+digits[3])*1000 end
local function paint()
    if not board then return end
    board:visible(active)
    if not active then return end
    if hint then hint:settext(cursor==0 and text.autoHelp or cursor<=3 and text.help or text.actionHelp) end
    top:settext(text.auto.."   ["..(auto and "ON" or "OFF").."]"):diffuse(cursor==0 and {1,1,0,1} or {1,1,1,1})
    for i,a in ipairs(digitActors) do a:settext((cursor==i and "▲\n" or " \n")..digits[i]..(cursor==i and "\n▼" or "\n ")):diffuse(cursor==i and {1,1,0,1} or {1,1,1,1}) end
    for i,a in ipairs(buttons) do a:diffuse(cursor==i+3 and {1,1,0,1} or {1,1,1,1}) end
end
local function close()
    active=false;paint()
end
local function open()
    profile=GetGameSettingProfileID()
    local a=DDRPayAccount(profile)
    if not a then sound("CursorError.ogg");return end
    local n=a.Balance>=100000 and 0 or math.floor(a.AutoAmount/1000)
    digits={math.floor(n/100),math.floor(n/10)%10,n%10}
    auto=a.Auto;cursor=0;active=true;errorText:settext("");paint()
end
handler=function(event)
    local screen=SCREENMAN:GetTopScreen()
    if not screen or screen:GetName()~="ScreenGameSettingDetail" then return false end
    if active and profile~=GetGameSettingProfileID() then close();return true end
    local key=event and event.GameButton
    if not active then
        if not event or event.type~="InputEventType_FirstPress" or key~="Start" then return false end
        local pn=event.PlayerNumber or GAMESTATE:GetMasterPlayerNumber()
        local ok,row,choice=pcall(function()
            local r=screen:GetOptionRow(screen:GetCurrentRowIndex(pn))
            return r:GetName(),r:GetChoiceInRowWithFocus(pn)
        end)
        if ok and row=="Paseli" and choice==0 then open();return true end
        return false
    end
    if event.type~="InputEventType_FirstPress" and event.type~="InputEventType_Repeat" then return true end
    if key=="Back" then sound("_Screen cancel");close();return true end
    if key=="MenuLeft" or key=="Left" then
        if cursor==0 then if event.type=="InputEventType_FirstPress" then auto=not auto end else cursor=(cursor+5)%6 end
    elseif key=="MenuRight" or key=="Right" then
        if cursor==0 then if event.type=="InputEventType_FirstPress" then auto=not auto end else cursor=(cursor+1)%6 end
    elseif key=="MenuUp" or key=="Up" or key=="MenuDown" or key=="Down" then
        local delta=(key=="MenuUp" or key=="Up") and 1 or -1
        if cursor==0 then cursor=delta>0 and 5 or 3
        elseif cursor<=3 then
            local n=math.max(0,math.min(100,value()/1000+delta*10^(3-cursor)))
            digits={math.floor(n/100),math.floor(n/10)%10,n%10}
        else cursor=3 end
    elseif key=="Start" then
        if event.type~="InputEventType_FirstPress" then return true end
        if cursor==0 then auto=not auto
        elseif cursor<3 then cursor=cursor+1
        elseif cursor==3 then cursor=5
        elseif cursor==4 then sound("_Screen cancel");close();return true
        else
            local a=DDRPayAccount(profile)
            if not a or a.Balance+value()>100000 then errorText:settext(text.limit);sound("CursorError.ogg");return true end
            if not DDRPayConfigure(profile,value(),auto) then errorText:settext(text.error);sound("CursorError.ogg");return true end
            sound("Common start");close()
            SCREENMAN:SetNewScreen("ScreenGameSettingDetail")
            return true
        end
    else return true end
    errorText:settext("");sound("Profile Move");paint();return true
end
local function label(name,content,x,y,scale,save)
    return Def.BitmapText {Name=name,Font=font,Text=content,InitCommand=function(a)
        a:xy(x,y):zoom(scale):maxwidth(590/scale):strokecolor({0,0,0,1})
        if save then save(a) end
    end}
end
local view=Def.ActorFrame {Name="PaseliChargeBoard",InitCommand=function(a) board=a;a:Center():visible(false) end,
    Def.Quad {InitCommand=function(a) a:setsize(SCREEN_WIDTH,SCREEN_HEIGHT):diffuse({0,0,0,.65}) end},
    Def.Quad {InitCommand=function(a) a:setsize(644,384):diffuse({.6,.65,.6,1}) end},
    Def.Quad {InitCommand=function(a) a:setsize(640,380):diffuse({.015,.03,.025,.98}) end},
    label(nil,text.title,0,-159,.85),
    label("Auto","",0,-105,.7,function(a) top=a end),
    label(nil,text.amount,0,-62,.65),
    label(nil,"000 "..text.unit,100,0,.95),
    label(nil,text.note,0,65,.46),
    label("Hint",text.help,0,142,.43,function(a) hint=a end),
    label("Error","",0,169,.45,function(a) errorText=a;a:diffuse({1,.3,.3,1}) end),
}
for i=1,3 do
    view[#view+1]=label("Digit"..i,"",-115+(i-1)*36,0,.95,function(a) digitActors[i]=a end)
end
for i,v in ipairs({text.cancel,text.ok}) do
    view[#view+1]=label("Action"..i,"[ "..v.." ]",i==1 and -115 or 115,105,.7,function(a) buttons[i]=a end)
end
return Def.ActorFrame {
    InitCommand=function(a) a:draworder(350);_G.DDRPaseliSettingsInput=handler end,
    OnCommand=function() _G.DDRPaseliSettingsInput=handler end,
    OffCommand=function() active=false;if _G.DDRPaseliSettingsInput==handler then _G.DDRPaseliSettingsInput=nil end end,
    view,
}
