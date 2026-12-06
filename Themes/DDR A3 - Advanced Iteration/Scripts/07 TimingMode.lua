-- W1..W5 only. Never change machine judge scale, Hold/Roll/Mine or shock policy.
DDRTiming={targets={0.017,0.034,0.084,0.124,0.126},saved=nil,applied=nil}
local T=DDRTiming
local marker="TimingModeOriginal"
local function num(k)
    local ok,v=pcall(function()return tonumber(PREFSMAN:GetPreference(k))end)
    if ok and v and v==v and math.abs(v)<math.huge then return v end
end
function T.Mode()
    if not T.selected then T.selected=ReadPrefFromFile("TimingMode")=="DDR" and "DDR" or "ENGINE" end
    return T.selected
end
function T.SetMode(mode)
    if not WritePrefToFile("TimingMode",mode)then return false end
    T.selected=mode;return true
end

function T.Values()
    local scale,add=num("TimingWindowScale"),num("TimingWindowAdd")
    if not scale or scale<=0 or not add then return nil,"invalid scale/add" end
    local values={}
    for i,target in ipairs(T.targets) do
        if not num("TimingWindowSecondsW"..i) or target<=add then return nil,"invalid W"..i end
        values[i]=(target-add)/scale
    end
    return values
end
local function encode(old,applied)
    local parts={}
    for i=1,5 do parts[i]=string.format("%.17g,%.17g",old[i],applied[i]) end
    return table.concat(parts,"|")
end
function T.Restore(where)
    if not T.saved then return end
    local success=true
    for i=1,5 do
        local key="TimingWindowSecondsW"..i
        local cur=num(key)
        if cur and math.abs(cur-T.applied[i])<0.0000001 then
            local ok=pcall(function()PREFSMAN:SetPreference(key,T.saved[i])end)
            if not ok then success=false end
        end
    end
    if success then T.saved,T.applied=nil,nil;DDRBookkeeping.WriteFile(marker..".cfg","") end
    Trace("[DDRTiming] restore "..tostring(where).." success="..tostring(success))
end
function T.Apply(where)
    if T.saved or T.Mode()~="DDR" then return end
    local values,reason=T.Values()
    if not values then
        Trace("[DDRTiming] unavailable "..tostring(reason))
        T.SetMode("ENGINE");T.selected="ENGINE"
        SCREENMAN:SystemMessage(DDROperator.Text("TimingUnavailable"));return
    end
    local old={}
    for i=1,5 do old[i]=num("TimingWindowSecondsW"..i) end
    local record=encode(old,values)
    if not DDRBookkeeping.WriteFile(marker..".cfg",record) or DDRBookkeeping.ReadFile(marker..".cfg")~=record then
        Trace("[DDRTiming] recovery marker failed; no settings changed")
        T.SetMode("ENGINE");T.selected="ENGINE";SCREENMAN:SystemMessage(DDROperator.Text("TimingUnavailable"));return
    end
    T.saved,T.applied=old,values
    for i=1,5 do
        local ok=pcall(function()PREFSMAN:SetPreference("TimingWindowSecondsW"..i,values[i])end)
        if not ok or not num("TimingWindowSecondsW"..i) or math.abs(num("TimingWindowSecondsW"..i)-values[i])>0.0000001 then
            T.Restore("apply failed");return
        end
    end
    Trace("[DDRTiming] DDR "..tostring(where).." effective(ms)=17,34,84,124,126 scale="..num("TimingWindowScale"))
end
function OptionRowTimingMode()
    return {Name="TimingMode",LayoutType="ShowAllInRow",SelectType="SelectOne",OneChoiceForAllPlayers=true,
        ExportOnChange=true,Choices={"ENGINE","DDR"},
        LoadSelections=function(self,list)list[T.Mode()=="DDR" and 2 or 1]=true end,
        SaveSelections=function(self,list)
            local selected=list[2] and "DDR" or "ENGINE"
            if selected=="DDR" and not T.Values() then SCREENMAN:SystemMessage(DDROperator.Text("TimingUnavailable"));return end
            if selected~=T.Mode() and T.SetMode(selected) then MESSAGEMAN:Broadcast("DDRTimingChanged") end
        end}
end
local scales={1.50,1.33,1.16,1.00,0.84,0.66,0.50,0.33,0.20}
function OptionRowJudgeDifficulty()
    local function refresh(self)
        self.Choices=T.Mode()=="DDR" and {"FIXED"} or {"1","2","3","4","5","6","7","8","9"}
        return "ReloadChanged_All"
    end
    local row={Name="TimingWindowScale",LayoutType="ShowAllInRow",SelectType="SelectOne",OneChoiceForAllPlayers=true,
        ExportOnChange=false,ReloadRowMessages={"DDRTimingChanged"},Reload=refresh,
        EnabledForPlayers=function()return T.Mode()=="DDR"and{}or{PLAYER_1,PLAYER_2}end,
        LoadSelections=function(self,list)
            if T.Mode()=="DDR" then list[1]=true;return end
            local value=num("TimingWindowScale") or 1
            local best=1
            for i=2,#scales do if math.abs(scales[i]-value)<math.abs(scales[best]-value) then best=i end end
            list[best]=true
        end,
        SaveSelections=function(self,list)
            if T.Mode()=="DDR" then return end
            for i,v in ipairs(scales) do if list[i] then PREFSMAN:SetPreference("TimingWindowScale",v);break end end
        end}
    refresh(row);return row
end
-- SN2 recovery is loaded before this module, restoring in reverse application order.
do
    local path="Save/UserPrefs/"..THEME:GetThemeDisplayName().."/"..marker..".cfg"
    if FILEMAN:DoesFileExist(path) then
        local record=ReadPrefFromFile(marker) or ""
        local old,applied={},{}
        for pair in record:gmatch("[^|]+") do
            local a,b=pair:match("^([^,]+),([^,]+)$")
            old[#old+1]=tonumber(a);applied[#applied+1]=tonumber(b)
        end
        if #old==5 and #applied==5 then T.saved,T.applied=old,applied;T.Restore("theme recovery") end
    end
end
