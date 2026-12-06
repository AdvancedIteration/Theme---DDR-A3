-- A second login is a continuation of the current session, in every coin mode.
-- State is memory-only and is cleared on return to the attract/title sequence.
DDRAdditionalLogin={}
local A=DDRAdditionalLogin
local state={}
local function trace(s) Trace("[AdditionalLogin] "..s) end
local function other(pn) return pn==PLAYER_1 and PLAYER_2 or PLAYER_1 end
local function joined(pn) return GAMESTATE:IsSideJoined(pn) end
local function singlePlayer()
    if joined(PLAYER_1)==joined(PLAYER_2) then return nil end
    return joined(PLAYER_1) and PLAYER_1 or PLAYER_2
end
local function idFor(pn)
    if not PROFILEMAN:IsPersistentProfile(pn) then return "" end
    local profile=PROFILEMAN:GetProfile(pn)
    for i=0,PROFILEMAN:GetNumLocalProfiles()-1 do
        local p=PROFILEMAN:GetLocalProfileFromIndex(i)
        if p and profile and p:GetGUID()==profile:GetGUID() then return PROFILEMAN:GetLocalProfileIDFromIndex(i) end
    end
    return nil
end
local function indexFor(id)
    if id=="" then return 0 end
    for i=0,PROFILEMAN:GetNumLocalProfiles()-1 do
        if PROFILEMAN:GetLocalProfileIDFromIndex(i)==id then return i+1 end
    end
end
local function reload() THEME:ReloadMetrics() end
function A.Reset() state={} end
function A.Active() return state.active==true end
function A.Retained() return state.active and state.lead or nil end
function A.Target() return state.active and state.target or nil end
function A.LockPayment()
    state.payment=true
    MESSAGEMAN:Broadcast("AdditionalLoginAvailability")
end
function A.CanInvite(pn)
    return not state.blocked and not state.payment and not state.active and singlePlayer()~=nil and not joined(pn)
end
function A.StyleChoices()
    return state.blocked and singlePlayer() and "Single,Double" or "Single,Versus,Double"
end
function A.StyleName(index)
    if A.StyleChoices()=="Single,Double" then return ({[0]="Single",[1]="Double"})[index] end
    return ({[0]="Single",[1]="Versus",[2]="Double"})[index]
end
function A.VersusCommand()
    if GAMESTATE:GetNumSidesJoined()==2 then return "name,Versus;style,versus;text,Versus;screen,ScreenCaution" end
    -- Without a style command the engine can focus VERSUS before the other
    -- player joins, even in PAY with zero coins. Start is intercepted below.
    return "name,Versus;text,Versus;screen,ScreenSelectProfile"
end
function A.BeforeStyle() reload() end
function A.Begin(screen,lead)
    local target=other(lead)
    if not A.CanInvite(target) then return false end
    local id=idFor(lead)
    if id==nil then trace("could not identify retained profile");return false end
    state.active,state.lead,state.target,state.id=true,lead,target,id
    state.seedNeeded,state.awaitRelease=true,true
    state.ignoreUntil=GetTimeSinceStart()+0.3
    if not DDRPayJoin(target) then state.active=false;trace("join failed");return false end
    local timer=screen:GetChild("Timer");if timer then timer:pause() end
    SOUND:PlayOnce(THEME:GetPathS("Common","start"))
    trace("begin keep="..tostring(lead).." target="..tostring(target).." id="..id)
    SCREENMAN:SetNewScreen("ScreenSelectProfile")
    return true
end
function A.Seed(decided,hidden,info,animated)
    if not state.active then return end
    decided[state.lead]={done=true,shown=true,open=false,additionalRetained=true,id=state.id,guest=state.id==""}
    hidden[state.lead],info[state.lead],animated[state.lead]=true,true,true
end
function A.HideRetained(root)
    if not state.active then return end
    local n=state.lead==PLAYER_1 and 1 or 2
    for _,name in ipairs({"P"..n.."Frame","ConnectingP"..n,"PTP"..n}) do
        local a=root:GetChild(name)
        if a then a:visible(false) end
    end
end
function A.Attach(screen,root)
    if not state.active then return end
    if state.seedNeeded then
        screen:SetProfileIndex(state.target,0)
        state.seedNeeded=false
    end
    local index=indexFor(state.id)
    if index==nil then error("Retained profile is no longer available") end
    if screen:GetProfileIndex(state.lead)~=index then
        assert(screen:SetProfileIndex(state.lead,index),"Could not retain the first login")
    end
    A.HideRetained(root)
end
function A.IgnoreCode(pn)
    return state.active and (pn==state.lead or (pn==state.target and state.awaitRelease and GetTimeSinceStart()<state.ignoreUntil))
end
local function returnStyle(screen,timedOut)
    local lead,target=state.lead,state.target
    state.active=false -- Unjoin messages must not finish/reopen the login screen.
    if joined(target) then GAMESTATE:UnjoinPlayer(target) end
    state.blocked=timedOut==true
    state.awaitRelease=false
    assert(joined(lead),"Retained player left during additional login")
    assert(idFor(lead)==state.id,"Retained profile changed during additional login")
    GAMESTATE:SetCurrentStyle("single")
    reload()
    trace((timedOut and "timeout" or "cancel").." -> style; keep="..tostring(lead).." blocked="..tostring(state.blocked))
    SCREENMAN:SetNewScreen("ScreenSelectStyle")
end
function A.Timeout(screen,pn)
    if not state.active or (pn and pn~=state.target) then return false end
    returnStyle(screen,true);return true
end
function A.Cancel(screen,pn)
    if not state.active or pn~=state.target then return false end
    returnStyle(screen,false);return true
end
function A.Finish(screen)
    if not state.active then return false end
    local target=state.target
    local index=screen:GetProfileIndex(target)
    local id=index>0 and PROFILEMAN:GetLocalProfileIDFromIndex(index-1) or ""
    PREFSMAN:SetPreference("DefaultLocalProfileID"..ToEnumShortString(target),id)
    -- The engine skips already-persistent profiles here, preserving the first
    -- player's loaded profile, options and login while loading the new side.
    GAMESTATE:LoadProfiles(true)
    if id~="" and idFor(target)~=id then error("Additional profile did not load") end
    assert(idFor(state.lead)==state.id,"Retained profile changed during profile loading")
    state.active,state.blocked,state.awaitRelease=false,false,false
    reload()
    trace("complete target="..tostring(target).." id="..id)
    screen:SetNextScreenName("ScreenSelectStyle")
    screen:StartTransitioningScreen("SM_GoToNextScreen")
    return true
end
function A.Input(event)
    if not event then return false end
    local screen=SCREENMAN:GetTopScreen()
    if not screen then return false end
    local name,pn,key=screen:GetName(),event.PlayerNumber,event.GameButton
    if pn~=PLAYER_1 and pn~=PLAYER_2 then return false end
    if name=="ScreenSelectProfile" and state.active then
        if key=="Start" or key=="Center" then
            if pn==state.lead then return true end
            if state.awaitRelease then
                if event.type=="InputEventType_Release" then state.awaitRelease=false;return true end
                if GetTimeSinceStart()<state.ignoreUntil then return true end
                state.awaitRelease=false
            end
        end
        return false
    end
    if name~="ScreenSelectStyle" or (key~="Start" and key~="Center") then return false end
    local lead=singlePlayer()
    if not lead then return false end
    -- Once payment owns this screen, its input handler selects the active side.
    -- A visual VERSUS-to-SINGLE fallback can leave the engine cursor on VERSUS.
    if state.payment then return false end
    if pn~=lead and state.blocked then return true end
    if state.active then return true end
    if screen:IsTransitioning() then return pn~=lead end
    local selected=A.StyleName(screen:GetSelectionIndex(lead))
    if pn~=lead or selected=="Versus" then
        if event.type=="InputEventType_FirstPress" then A.Begin(screen,lead) end
        return true
    end
    return false
end
