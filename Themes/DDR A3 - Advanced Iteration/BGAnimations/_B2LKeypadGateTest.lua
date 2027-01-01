-- Temporary keypad bridge: suppress original KP events while the helper is alive.
local installed
local gateActive=false
local gateElapsed,gateAge,gateSession,gatePulse,gateChanged=0,0,nil,nil,false
local gateEnabled=false
local actionLast=0
-- The engine exposes the button but not the USB keypad's side.
local physical={[10]=".",[11]="enter",[255]="*",[765]="/",[274]="-",[278]="+",[100]="0"}
local blocked={}
local function readBindings(raw)
    blocked={}
    if not raw:find("\nbindings,",1,true) then
        blocked["devicebutton_kp *"]=true -- previous helper
        return
    end
    for number in raw:gmatch("\nbind,(%d+)") do
        local n=tonumber(number)
        local key=physical[n] or (n<10 and number)
        if key then blocked["devicebutton_kp "..key]=true end
        if n==214 then blocked.devicebutton_backspace=true end
    end
end
local function pollGate(dt)
    gateElapsed=gateElapsed+dt;gateAge=gateAge+dt
    if gateElapsed<0.1 then return end
    gateElapsed=0
    local f=RageFileUtil:CreateRageFile()
    local raw
    if f:Open("Save/B2L-keypad-active.txt",1) then raw=f:ReadBytes(4096);f:Close() end
    f:destroy()
    local token=raw and raw:match("^([a-f0-9]+)\n")
    local enabled,pulse
    if raw then enabled,pulse=raw:match("\nstate,([01]),(%d+)\n") end
    if token and enabled and pulse then gateEnabled=enabled=="1";readBindings(raw) end
    if token and enabled and pulse and token~=gateSession then
        gateSession=token;gatePulse=pulse;gateAge=0;gateChanged=false
        actionLast=0
        for seq in raw:gmatch("\naction,(%d+),") do actionLast=math.max(actionLast,tonumber(seq)) end
    elseif token==gateSession and pulse and pulse~=gatePulse then
        gatePulse=pulse;gateAge=0;gateChanged=true
    end
    local active=gateSession~=nil and gateEnabled and gateChanged and gateAge<2
    B2LKeypadAvailable=active and {P1=true,P2=true} or nil
    if active~=gateActive then
        gateActive=active
        Trace("[B2LKeypadGateTest] original-keypad suppression="..tostring(active))
    end
    if raw then
        for seq,side,key in raw:gmatch("\naction,(%d+),(P[12]),(%d+)") do
            seq=tonumber(seq)
            if seq>actionLast then
                actionLast=seq
                local top=SCREENMAN:GetTopScreen()
                local name=top and top:GetName() or ""
                if active and (name=="ScreenSelectMusic" or name=="ScreenSelectLevel" or name=="ScreenSelectCourse"
                    or name=="ScreenSelectDan" or name=="ScreenGameSettingShortcut" or name:lower():match("^screenplayeroptions")) then
                    MESSAGEMAN:Broadcast("B2LKeypadAction",{Side=side,Key=tonumber(key)})
                end
            end
        end
    end
end
return Def.ActorFrame{
    Name="B2LKeypadGateTest",
    InitCommand=function(self)
        self:SetUpdateFunction(function(actor,dt)
            if not installed then actor:playcommand("Install") end
            pollGate(dt)
        end)
    end,
    InstallCommand=function(self)
        local screen=self:GetParent()
        for _=1,8 do
            if not screen or screen:GetName()=="ScreenSystemLayer" then break end
            screen=screen:GetParent()
        end
        if not screen or type(screen.AddInputCallback)~="function" then return end
        local controlHeld={}
        local function filter(event)
            local top=SCREENMAN:GetTopScreen()
            local name=top and top:GetName() or ""
            if not gateActive then controlHeld={}; return false end
            local lower=tostring((event.DeviceInput or {}).button or ""):lower()
            if lower:find("ctrl",1,true) or lower:find("control",1,true) then
                controlHeld[lower]=event.type~="InputEventType_Release" and true or nil
            end
            if lower=="devicebutton_backspace" and next(controlHeld) then return false end
            if blocked[lower] then return true end
            -- Preserve other gameplay input and release timing.
            local screenType
            pcall(function() screenType=top:GetScreenType() end)
            if screenType=="ScreenType_Gameplay" or name:match("^ScreenGameplay") or name=="ScreenDemonstration" or name=="ScreenJukebox" then return false end
            local di=event.DeviceInput or {}
            local button=tostring(di.button or "")
            if lower:find("kp",1,true) or lower=="devicebutton_backspace" then
                Trace("[B2LKeypadGateTest] blocked screen="..name.." button="..button.." type="..tostring(event.type))
                return true
            end
            return false
        end
        screen:AddInputCallback(filter)
        installed={screen=screen,callback=filter}
        Trace("[B2LKeypadGateTest] installed helper-controlled keypad gate")
    end,
    OffCommand=function()
        if installed then pcall(function() installed.screen:RemoveInputCallback(installed.callback) end) end
        installed=nil
    end,
}
