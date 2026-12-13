-- Shared category navigation; native leaf screens retain their settings/export code.
DDROperator=DDROperator or {}
DDROperator.selection=DDROperator.selection or {}
local O=DDROperator
function O.Text(key)
    local ok,value=pcall(function()return THEME:GetString("DDROperator",key)end)
    return ok and value or key
end
function O.HasPref(name)
    local ok,value=pcall(function()return PREFSMAN:PreferenceExists(name)end)
    return ok and value==true
end
function O.Family() return type(ProductFamily)=="function" and ProductFamily() or "" end
function O.Is05() return O.Family()~="ITGmania" and type(ProductVersion)=="function" and tostring(ProductVersion()):match("^0%.5")~=nil end
function O.IsSM() return type(DDRCompatSMFamily)=="function" and DDRCompatSMFamily() end
function O.Rows(name)
    if name=="ScreenOptionsService" then return {
        {"Arcade","ScreenOptionsArcade"},{"Settings","ScreenGameSettingMenu"},{"InputSync","ScreenOperatorInput"},
        {"DisplaySound","ScreenOperatorDisplay"},{"ProfilesSongs","ScreenOperatorData"},{"Advanced","ScreenOptionsAdvanced"},{"Exit","ScreenClear"}}
    elseif name=="ScreenOperatorInput" then return {{"KeyConfig","ScreenMapControllers"},{"Input","ScreenOptionsInput"},{"Sync","ScreenGameplaySyncMachine"},{"Back","ScreenOptionsService"}}
    elseif name=="ScreenOperatorDisplay" then return {{"GraphicsAudio","ScreenOptionsGraphicsSound"},{"ThemeBackground","ScreenAppearanceOptions"},{"Interface","ScreenOptionsUI"},{"Back","ScreenOptionsService"}}
    elseif name=="ScreenOperatorData" then
        local rows={{"Profiles","ScreenOptionsManageProfiles"},{"Reload","ScreenReloadSongs"}}
        if O.Is05() then rows[#rows+1]={"ReloadCache","ScreenReloadSongsCache"};rows[#rows+1]={"Toggle","ScreenOptionsToggleSongs"} end
        rows[#rows+1]={"Back","ScreenOptionsService"};return rows
    end
    return {}
end
function O.InputLines()
    return "1,2,3,4,7"..((O.IsSM() and O.HasPref("AxisFix")) and ",AxisFix" or "")
end
function O.GraphicsLines()
    local rows="VideoRenderer,1,2,3,RefreshRate,FSType,4,5,6,7,8,9,10,11,13,FNR,14,17"
    if O.HasPref("EffectVolume") then rows=rows..",EffV" end
    rows=rows..",18,19,VisualDelay"
    if O.Family()=="ITGmania" and O.HasPref("DefaultSyncOffset") then rows=rows..",DefaultSyncOffset" end
    return rows
end
function O.AdvancedLines()
    local rows="2,8,10"
    if O.HasPref("FastLoadAdditionalSongs") then rows=rows..",11" end
    rows=rows..",12,13"
    if O.Is05() and O.HasPref("ImageCacheOnDemand") then rows=rows..",ICOD" end
    return rows
end
-- BACK stays within settings; EXIT returns from a settings root to title.
local settingsScreens={ScreenOptionsArcade=true,ScreenOptionsInput=true,ScreenOptionsGraphicsSound=true,
 ScreenOptionsUI=true,ScreenOptionsAdvanced=true,ScreenOptionsManageProfiles=true,ScreenOptionsCustomizeProfile=true,
 ScreenAppearanceOptions=true,ScreenCustomOptions=true,ScreenBookkeeping=true,ScreenMapControllers=true,
 ScreenGameplaySyncMachine=true}
function O.IsSettingsScreen(name)
 return type(name)=='string' and (settingsScreens[name] or name=='ScreenOptionsService'
  or name:match('^ScreenOperator')~=nil or name:match('^ScreenGameSetting')~=nil) or false
end
function O.ApplyExitLabel(actor)
 local screen=SCREENMAN:GetTopScreen();local name=screen and screen:GetName()
 if not O.IsSettingsScreen(name) then return end
 local label=O.Text((name=='ScreenOptionsService' or name=='ScreenGameSettingMenu')and'Exit'or'Back')
 local ok,current=pcall(function()return actor:GetText()end)
 if not ok or current~=label then actor:settext(label)end
end
-- Update only the label after native layout. queuecommand on the item
-- during On/GainFocus snapshots x=0 before C++ positions the exit row.
function O.ExitLabelActor()
 local clock=0
 local function updateLabels(actor,depth)
  if depth>6 then return end
  local ok,name=pcall(function()return actor:GetName()end)
  if ok and name=='Item' then
   O.ApplyExitLabel(actor)
   return
  end
  local childrenOK,children=pcall(function()return actor:GetChildren()end)
  if childrenOK and type(children)=='table'then
   for _,child in pairs(children)do updateLabels(child,depth+1)end
  elseif not ok and type(actor)=='table'then
   for _,child in pairs(actor)do updateLabels(child,depth+1)end
  end
 end
 return Def.ActorFrame{
  Name='OperatorExitLabels',
  InitCommand=function(s)
   s:SetUpdateFunction(function(_,dt)
    clock=clock+dt;if clock<0.05 then return end;clock=0
    local top=SCREENMAN:GetTopScreen()
    if not top or not O.IsSettingsScreen(top:GetName())then return end
    local ok,row=pcall(function()return top:GetOptionRow(top:GetNumRows()-1)end)
    if ok and row and row:GetName()=='Exit'then updateLabels(row,0)end
   end)
  end,
  OffCommand=function(s)s:SetUpdateFunction(nil)end,
 }
end
function O.IsCancelInput(event)
 local d=event and event.DeviceInput
 return event and (event.GameButton=='Back' or (d and tostring(d.device)=='InputDevice_Key'
  and tostring(d.button):lower()=='devicebutton_escape')) or false
end
function O.MenuActor(name)
    local rows=O.Rows(name)
    local cur=math.max(1,math.min(#rows,O.selection[name] or 1))
    local text,help,screen,callback,leaving={},nil,nil,nil,false
    local function draw()
        for i,a in ipairs(text) do a:diffuse(i==cur and color("#FFFFFF") or color("#777777")) end
        if help then help:settext(O.Text(rows[cur][1].."Help")):maxwidth(730) end
    end
    local function go(destination,cancel)
        if leaving then return end
        leaving=true;O.selection[name]=cur
        if destination=="ScreenClear"then O.selection={}end
        SOUND:PlayOnce(cancel and THEME:GetPathS("_Screen","cancel") or THEME:GetPathS("Common","start"))
        screen:SetNextScreenName(destination);screen:StartTransitioningScreen("SM_GoToNextScreen")
    end
    local t=Def.ActorFrame{
        OnCommand=function(s)
            -- Native profile management requires a valid master player. The old
            -- ScreenOptionsMaster established it; our category screen must do so too.
            if GAMESTATE:GetNumSidesJoined()==0 then DDRPayJoin(PLAYER_1)end
            screen=SCREENMAN:GetTopScreen();draw()
            Trace("[OperatorMenu] open "..name.." selection="..cur)
            callback=function(e)
                if leaving or SCREENMAN:GetTopScreen()~=screen or screen:IsTransitioning() then return false end
                if e.type~="InputEventType_FirstPress" and e.type~="InputEventType_Repeat" then return false end
                local b=e.GameButton
                if b=="MenuUp" or b=="Up" or b=="MenuDown" or b=="Down" then
                    cur=((cur-1+((b=="MenuUp" or b=="Up") and -1 or 1))%#rows)+1
                    O.selection[name]=cur;draw();SOUND:PlayOnce(THEME:GetPathS("ScreenOptionsService","change"));return true
                elseif e.type=="InputEventType_FirstPress" and O.IsCancelInput(e) then go(name=="ScreenOptionsService" and "ScreenClear" or "ScreenOptionsService",true);return true
                elseif e.type=="InputEventType_FirstPress" and b=="Start" then go(rows[cur][2],false);return true end
                return false
            end
            screen:AddInputCallback(callback)
        end,
        OffCommand=function(s) if screen and callback then pcall(function()screen:RemoveInputCallback(callback)end)end;s:linear(0.2):diffusealpha(0) end,
    }
    for i,row in ipairs(rows) do
        t[#t+1]=LoadFont("Common Normal")..{
            Name="OperatorRow"..i,Text=O.Text(row[1]),InitCommand=function(s)text[i]=s;s:xy(SCREEN_CENTER_X,SCREEN_CENTER_Y-154+(i-1)*28):zoom(0.68):maxwidth(680)end,
        }
    end
    t[#t+1]=LoadFont("Common Normal")..{Name="OperatorHelp",InitCommand=function(s)help=s;s:xy(SCREEN_CENTER_X,SCREEN_CENTER_Y+154):zoom(0.46):wrapwidthpixels(730)end}
    return t
end

-- An action row in a normal value-editing screen needs an explicit Start handler.
function OptionRowBookkeeping()
    return {Name="Bookkeeping",LayoutType="ShowAllInRow",SelectType="SelectOne",OneChoiceForAllPlayers=true,
        Choices={DDROperator.Text("Open")},LoadSelections=function(self,list)list[1]=true end,SaveSelections=function()end}
end
function O.BookkeepingInput(screen,event)
    if not event or event.type~="InputEventType_FirstPress" or event.GameButton~="Start" or screen:IsTransitioning()then return false end
    local pn=event.PlayerNumber or GAMESTATE:GetMasterPlayerNumber()
    local row=screen:GetOptionRow(screen:GetCurrentRowIndex(pn))
    if not row or row:GetName()~="Bookkeeping"then return false end
    SOUND:PlayOnce(THEME:GetPathS("Common","start"))
    screen:SetNextScreenName("ScreenBookkeeping")
    -- Export native option edits and save preferences before entering the report.
    screen:StartTransitioningScreen("SM_ExportOptions")
    return true
end

