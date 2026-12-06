-- Temporary keypad bridge: suppress original KP events while the helper is alive.
local installed
local gateActive=false
local gateElapsed,gateAge,gateSession,gatePulse,gateChanged=0,0,nil,nil,false
local gateEnabled=false
local actionLast=0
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
    if token and enabled and pulse then gateEnabled=enabled=="1" end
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
local elapsed, session, last = 0, nil, 0
local readStatus
local previousPulse, pulseAge = nil, 0
local digitByScan={ [82]="0",[79]="1",[80]="2",[81]="3",[75]="4",[76]="5",[77]="6",[71]="7",[72]="8",[73]="9" }
local function status(value)
    if readStatus~=value then
        readStatus=value
        Trace("[B2LKeypadBridgeTest] reader="..value)
    end
end
local function poll(dt)
    pulseAge=pulseAge+dt
    elapsed=elapsed+dt
    if elapsed<0.1 then return end
    elapsed=0
    local path="Save/B2L-keypad-probe.txt"
    local f=RageFileUtil:CreateRageFile()
    local raw
    if f:Open(path,1) then raw=f:Read(); f:Close() end
    f:destroy()
    if not raw then status("open-failed"); return end
    raw=raw:gsub("\r", "")
    local current=raw:match("^([a-f0-9]+)\n")
    if not current then status("invalid-header bytes="..tostring(#raw)); return end
    local active,pulse=raw:match("\nstate,([01]),(%d+)\n")
    if not active then status("old-protocol"); return end
    if current~=session then
        session=current;last=0;previousPulse=pulse;pulseAge=0
        for seq in raw:gmatch("\n(%d+),P[12],") do last=math.max(last,tonumber(seq)) end
        status("baseline-established")
        return
    end
    if pulse~=previousPulse then previousPulse=pulse;pulseAge=0 end
    if active~="1" or pulseAge>2 then
        for seq in raw:gmatch("\n(%d+),P[12],") do last=math.max(last,tonumber(seq)) end
        status(active=="0" and "stopped" or "timeout")
        return
    end
    status("ready")
    for seq,side,scan,flags in raw:gmatch("\n(%d+),(P[12]),(%d+),(%d+)") do
        seq=tonumber(seq)
        if seq>last then
            last=seq
            local top=SCREENMAN:GetTopScreen()
            Trace("[B2LKeypadBridgeTest] side="..side.." scan="..scan.." flags="..flags.." seq="..seq.." screen="..tostring(top and top:GetName()))
            local scanNumber,flagNumber=tonumber(scan),tonumber(flags)
            local key=digitByScan[scanNumber]
            if scanNumber==28 and math.floor(flagNumber/2)%2==1 then key="Enter" end
            if key then
                Trace("[B2LKeypadBridgeTest] normalized side="..side.." key="..key.." down="..tostring(flagNumber%2==0))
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
            poll(dt)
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
            -- Gameplay needs the original keyboard state and release timing.
            local screenType
            pcall(function() screenType=top:GetScreenType() end)
            if screenType=="ScreenType_Gameplay" or name:match("^ScreenGameplay") or name=="ScreenDemonstration" or name=="ScreenJukebox" then return false end
            local di=event.DeviceInput or {}
            local button=tostring(di.button or "")
            local lower=button:lower()
            if lower:find("ctrl",1,true) or lower:find("control",1,true) then
                controlHeld[lower]=event.type~="InputEventType_Release" and true or nil
            end
            -- Preserve the engine's native Ctrl+Backspace confirmation path.
            if name=="ScreenSelectMusic" and lower=="devicebutton_backspace" and next(controlHeld) then return false end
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
