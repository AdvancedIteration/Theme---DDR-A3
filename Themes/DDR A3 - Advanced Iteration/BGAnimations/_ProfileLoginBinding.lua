-- Direct key/card capture; only the final Start saves the pending credential.
local PANEL_W,PANEL_H,POLL=740,340,0.05
local SCREEN="ScreenGameSettingDetail"
local active,profile,pending,kind,message,added,rebuild,action,elapsed
local panel,title,value,help
local actions={}
local function Text(k,f)return GSText(k,f)end
local function Sound(name)
    local path=THEME:GetPathS("",name,true)
    if path and path~="" then SOUND:PlayOnce(path) end
end
local function Redirect(on)
    for _,pn in ipairs(GAMESTATE:GetHumanPlayers()) do pcall(function()SCREENMAN:set_input_redirected(pn,on)end) end
end
local function Paint()
    if not panel then return end
    panel:visible(active==true)
    if not active then return end
    title:settext(Text("LoginEditTitle","ログイン方法の設定"))
    value:settext(message or (pending and (ProfileLoginLabel(kind,pending).."\n"..Text("LoginPending","決定すると保存します。")) or Text("LoginCapturePrompt","ログインに使うキーを押すか、カードをかざしてください。")))
    help:settext(Text("LoginCaptureHelp","左右で操作を選択　決定で実行　戻るでキャンセル"))
    for i,actor in ipairs(actions) do
        local ready=i==2 or pending~=nil
        actor:diffuse(ready and (action==i and color("1,1,0,1") or color("1,1,1,1")) or color("0.4,0.4,0.4,1"))
    end
end
local function Close()
    active=false;Redirect(false);Paint();rebuild=true
end
local function Capture(id,newKind)
    if not active or not id then return false end
    if profile~=GetGameSettingProfileID() then Close();return true end
    pending,kind=nil,nil
    for i=0,PROFILEMAN:GetNumLocalProfiles()-1 do
        local other=PROFILEMAN:GetLocalProfileIDFromIndex(i)
        local _,binding=ProfileLoginBinding(other)
        if other~=profile and binding==id then message=ProfileLoginLabel(newKind,id).."\n"..Text("LoginInUse","ほかのプロフィールで使用中です。");Paint();return true end
    end
    if newKind=="Key" then
        local available=false
        for _,key in ipairs(ProfileLoginKeyChoices(profile)) do if id=="KEY:"..key then available=true end end
        if not available then message=Text("LoginErrorUnavailable","このキーは使用できません。");Paint();return true end
    end
    pending,kind,message,action=id,newKind,nil,1
    Sound("Profile Move");Paint();return true
end
local function CardInput(event)
    if not active then return false end
    local top=SCREENMAN:GetTopScreen()
    if not top or top:GetName()~=SCREEN then return false end
    local id,newKind=ProfileLoginNormalizeID(event and event.B2LCardID)
    if newKind~="Card" then return false end
    return Capture(id,newKind)
end
local function Input(event)
    if not active then return false end
    if event.type~="InputEventType_FirstPress" then return true end
    local b=event.GameButton
    if b=="Back" then Sound("DDRRegister name_back");Close();return true end
    local di=event.DeviceInput
    local letter=di and tostring(di.device)=="InputDevice_Key" and tostring(di.button):match("^DeviceButton_([a-zA-Z])$")
    if letter and (b==nil or b=="") then Capture("KEY:"..letter:upper(),"Key");return true end
    if b=="MenuLeft" or b=="Left" or b=="MenuRight" or b=="Right" then
        action=3-action;message=nil;Sound("Profile Move");Paint();return true
    end
    if b=="Start" or b=="Center" then
        if action==1 and not pending then return true end
        if profile~=GetGameSettingProfileID() then Close();return true end
        local method=action==2 and "Select" or kind
        local credential=action==2 and nil or pending
        local ok,reason=ProfileLoginSave(profile,method,credential)
        if ok then Sound("Common start");Close()
        else message=Text("LoginError"..tostring(reason),Text("LoginSaveFailed","保存できませんでした。現在の割当を維持します。"));Paint() end
    end
    return true
end
return Def.ActorFrame{
    InitCommand=function(self)
        active=false;added=false;rebuild=false;elapsed=0;action=1;self:draworder(230)
        self:SetUpdateFunction(function(_,dt)
            elapsed=elapsed+(dt or POLL)
            if elapsed<POLL then return end
            elapsed=0
            local top=SCREENMAN:GetTopScreen()
            if not top or top:GetName()~=SCREEN then return end
            if rebuild then rebuild=false;SCREENMAN:SetNewScreen(SCREEN);return end
            if active then return end
            if not added then top:AddInputCallback(Input);added=true end
            local pn=GAMESTATE:GetMasterPlayerNumber()
            local ok,index=pcall(function()return top:GetCurrentRowIndex(pn)end)
            if not ok or index==nil then return end
            local row=top:GetOptionRow(index)
            if not row or row:GetName()~="ProfileLoginMethod" or row:GetChoiceInRowWithFocus(pn)~=1 then return end
            profile=GetGameSettingProfileID()
            if not profile then return end
            active=true;pending=nil;kind=nil;message=nil;action=1;Redirect(true);Paint()
        end)
        _G.DDR_PROFILE_BINDING_CARD_INPUT=CardInput
    end,
    OffCommand=function(self)
        active=false;Redirect(false);self:SetUpdateFunction(nil)
        if _G.DDR_PROFILE_BINDING_CARD_INPUT==CardInput then _G.DDR_PROFILE_BINDING_CARD_INPUT=nil end
    end,
    Def.ActorFrame{
        InitCommand=function(self)panel=self;self:Center():visible(false)end,
        Def.Quad{InitCommand=function(self)self:zoomto(PANEL_W+8,PANEL_H+8):diffuse(color("0,0.8,0.8,1"))end},
        Def.Quad{InitCommand=function(self)self:zoomto(PANEL_W,PANEL_H):diffuse(color("0,0,0,0.97"))end},
        LoadFont("Common Normal")..{InitCommand=function(self)title=self;self:y(-120):zoom(0.8):diffuse(color("1,1,0,1"))end},
        LoadFont("Common Normal")..{InitCommand=function(self)value=self;self:y(-30):zoom(0.65):wrapwidthpixels(1000)end},
        LoadFont("Common Normal")..{InitCommand=function(self)actions[1]=self;self:xy(-120,65):zoom(0.65):settext(Text("LoginSave","保存"))end},
        LoadFont("Common Normal")..{InitCommand=function(self)actions[2]=self;self:xy(120,65):zoom(0.65):settext(Text("LoginUnassign","割当解除"))end},
        LoadFont("Common Normal")..{InitCommand=function(self)help=self;self:y(125):zoom(0.5)end},
    },
}
