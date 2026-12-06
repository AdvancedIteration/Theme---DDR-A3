local session,last,pulse,age,elapsed=nil,0,nil,0,0
local previous
local confirmSequence=0
local suspended=false
-- Keep the USB helper connected; only poll the bridge on screens accepting cards.
local function acceptsCards(name)
    return (type(CARD_PRE_GAME_SCREENS)=="table" and CARD_PRE_GAME_SCREENS[name])
        or name=="ScreenSelectLanguage" or name=="ScreenSelectProfile"
        or name=="ScreenDDRRegister" or name=="ScreenDDRRegisterEntry"
        or name=="ScreenGameSettingDetail"
end
local bridgeEpoch
_G.B2LCanNativeConfirm=function()
    return previous=="ready" and session~=nil and age<=2 and bridgeEpoch~=nil
end
_G.B2LRequestNativeConfirm=function()
    if not _G.B2LCanNativeConfirm() then return false end
    confirmSequence=confirmSequence+1
    local f=RageFileUtil:CreateRageFile()
    local ok=f:Open("Save/B2L-confirm-request.txt",2)
    if ok then
        ok=f:Write(session..","..tostring(confirmSequence)..",confirm,"..tostring(bridgeEpoch+2).."\n")>0
        f:Close()
    end
    f:destroy()
    return ok
end
local function status(value)
    if previous~=value then previous=value;Trace("[B2LCardBridgeTest] reader="..value) end
end
return Def.ActorFrame{
    OffCommand=function() _G.B2LRequestNativeConfirm=nil;_G.B2LCanNativeConfirm=nil end,
    InitCommand=function(self)
        self:SetUpdateFunction(function(_,dt)
            age=age+dt;elapsed=elapsed+dt
            if elapsed<0.1 then return end
            elapsed=0
            local top=SCREENMAN:GetTopScreen()
            if not acceptsCards(top and top:GetName()) then
                suspended=true
                bridgeEpoch=nil
                status("paused")
                return
            end
            local f=RageFileUtil:CreateRageFile()
            local raw
            if f:Open("Save/B2L-card-probe.txt",1) then raw=f:ReadBytes(65536);f:Close() end
            f:destroy()
            if not raw then status("waiting");return end
            raw=raw:gsub("\r","")
            local current=raw:match("^([a-f0-9]+)\n")
            local active,newPulse=raw:match("\nstate,([01]),(%d+)\n")
            bridgeEpoch=tonumber(raw:match("\nclock,(%d+)\n"))
            if not current or not active then return end
            local maximum=last
            for seq in raw:gmatch("\n(%d+),P[12],") do maximum=math.max(maximum,tonumber(seq)) end
            if current~=session then
                suspended=false
                session=current;last=0;pulse=newPulse;age=0
                for seq in raw:gmatch("\n(%d+),P[12],") do last=math.max(last,tonumber(seq)) end
                status("baseline-established");return
            end
            if suspended then
                -- Consume the backlog without replaying cards touched during play.
                suspended=false
                last=maximum;pulse=newPulse;age=0
                status("baseline-established");return
            end
            if pulse~=newPulse then pulse=newPulse;age=0 end
            if active~="1" or age>2 then
                last=maximum;status(active=="0" and "stopped" or "timeout");return
            end
            status("ready")
            for seq,side,kind,technology,id in raw:gmatch("\n(%d+),(P[12]),(%a+),([%w]+),([A-F0-9]+)") do
                seq=tonumber(seq)
                if seq>last then
                    last=seq
                    local top=SCREENMAN:GetTopScreen()
                    Trace("[B2LCardBridgeTest] side="..side.." kind="..kind.." technology="..technology.." id="..id.." seq="..seq.." screen="..tostring(top and top:GetName()))
                    if kind=="tap" and top then
                        local event={type="InputEventType_FirstPress",B2LCardID="NFC:"..technology..":"..id,B2LReaderSide=side,B2LReaderCount=tonumber(raw:match("\nreaders,([12])\n"))}
                        local handled=false
                        if top:GetName()=="ScreenGameSettingDetail" and type(_G.DDR_PROFILE_BINDING_CARD_INPUT)=="function" then handled=_G.DDR_PROFILE_BINDING_CARD_INPUT(event)==true end
                        if not handled and type(CardTransitionInput)=="function" then handled=CardTransitionInput(event)==true end
                        if not handled and type(_G.DDR_LOGIN_COVERED_CARD_INPUT)=="function" then
                            handled=_G.DDR_LOGIN_COVERED_CARD_INPUT(event)==true
                        end
                        Trace("[B2LCardBridgeTest] routed side="..side.." handled="..tostring(handled))
                    end
                end
            end
        end)
    end,
}
