local entryToPrefixMap = {
	['filter'] = "ScreenFilter",
	['character'] = "SNCharacter"
}

function LoadFromProfilePrefs()
	--note: unless you don't use the _fallback version of getenv/setenv this
	--code does not work
	local env = GAMESTATE:Env()
	for _, pn in pairs(GAMESTATE:GetEnabledPlayers()) do
		local prefs = ProfilePrefs.Read(GetProfileIDForPlayer(pn))
		local shortPn = ToEnumShortString(pn)
		for sourceName, destName in pairs(entryToPrefixMap) do
			destName = destName..shortPn
			if not env[destName] then
				env[destName] = prefs[sourceName]
			end
		end
	end
end 

-- Player-side login and profile sound routing.
do
-- Persistent, independent left/right SFX players. Only explicit callers opt in.
-- ReloadScripts does not recreate ScreenSystemLayer or its Sound actors.
-- Keep the registry shared with those actors instead of orphaning their voices.
DDRSideSound=DDRSideSound or {}
local A=DDRSideSound
A.voices=A.voices or {};A.pending=A.pending or {};A.last=A.last or {}
local function key(group,name)
 return ((group or '')..' '..(name or '')):gsub('%.%w+$',''):gsub('^%s+',''):gsub('%s+$',''):lower()
end
function A.Player(value)
 if type(value)=='table' then return A.Player(value.PlayerNumber or value.Player or value.pn) end
 if value==PLAYER_1 or value==1 or value=='P1' then return PLAYER_1 end
 if value==PLAYER_2 or value==2 or value=='P2' then return PLAYER_2 end
end
function A.Sides(value)
 local pn=A.Player(value)
 if pn then return {pn} end
 if type(value)=='table' and value.Players then return value.Players end
 local players=GAMESTATE:GetHumanPlayers()
 return #players>0 and players or {PLAYER_1,PLAYER_2}
end
function A.Play(group,name,value)
 local id=key(group,name);local voices=A.voices[id]
 if not voices then
  if not A.ready and #A.pending<32 then A.pending[#A.pending+1]={group,name,value} end
  return false
 end
 local seen={}
 for _,side in ipairs(A.Sides(value))do
  local pn=A.Player(side)
  if pn and not seen[pn] then
   seen[pn]=true
   local sound=voices[pn]
   local stamp=GetTimeSinceStart and GetTimeSinceStart() or 0
   local stampKey=id..tostring(pn)
   local duplicate=id=='profile start' and A.last[stampKey] and stamp-A.last[stampKey]<0.03
   if sound and not duplicate then
    A.last[stampKey]=stamp
    local pan=pn==PLAYER_1 and -1 or 1
    -- OutFox 0.5.0 loses pan on overlapping playback copies. Restart
    -- only this sound on this side; the other player's voice stays intact.
    local ok,err=pcall(function()
     -- An advance notice can open while the save confirmation is still sounding.
     if id=='login notice' then
      local frames=A.voices['profile start']
      if frames and frames[pn] then frames[pn]:stop() end
     end
     sound:stop()
     assert(sound:get():SetProperty('Pan',pan),'Pan property unsupported')
     sound:play()
    end)
    if not ok then Trace('[PlayerSideSound] failed '..id..' '..tostring(err)) end
   end
  end
 end
 return true
end
function A.Actor()
 local t=Def.ActorFrame{
  Name='PlayerSideSounds',
  InitCommand=function(s)s:queuecommand('SideReady')end,
  OnCommand=function(s)s:playcommand('SideReady')end,
  SideReadyCommand=function()
   A.ready=true;local pending=A.pending;A.pending={}
   for _,p in ipairs(pending)do A.Play(p[1],p[2],p[3])end
  end,
  OffCommand=function()A.ready=false;A.voices={};A.last={}end
 }
 local names={{'Login','epass'},{'Common','start'},{'Common','cancel'},{'Profile','Start'},{'Profile','Move'},{'','Profile Load'},{'Login','notice'},{'Profile','In'},{'MenuTimer','tick'},{'DDRRegister','name_enter'},{'DDRRegister','name_back'},{'ScreenTitleMenu','change'},{'_Screen','Cancel'},{'','_swoosh in'},{'','_swoosh out'},{'','CursorError'}}
 for _,entry in ipairs(names)do
  local name=entry[1]..' '..entry[2]
  local id=key(entry[1],entry[2])
  for _,pn in ipairs({PLAYER_1,PLAYER_2})do
   local player=pn;local soundId=id
   t[#t+1]=Def.Sound{
    Name=name..tostring(pn),File=THEME:GetPathS(entry[1],entry[2]),
    SupportPan=true,IsAction=false,Precache=true,
    InitCommand=function(s)A.voices[soundId]=A.voices[soundId]or{};A.voices[soundId][player]=s end
   }
  end
 end
 return t
end

function A.CaptureEntryInput(event,screen)
 if not screen or not event or event.type~='InputEventType_FirstPress' then return end
 if event.GameButton~='Start'and event.GameButton~='Back'then return end
 local name=screen:GetName()
 local allowed={ScreenTitleMenu=true,ScreenTitleJoin=true,ScreenWarning=true,ScreenCompany=true,ScreenLogo=true,ScreenHowToPlay=true,ScreenDemonstration=true,ScreenGameOver=true,ScreenSelectProfile=true,ScreenSelectLanguage=true}
 if not allowed[name]then return end
 if screen:IsTransitioning()then return end
 local pn=A.Player(event.PlayerNumber);if not pn then return end
 A.entry={player=pn,screen=name,stamp=GetTimeSinceStart()}
end
function A.EntryPlayer(screen)
 local request=A.entry;A.entry=nil
 if request and request.screen==screen and GetTimeSinceStart()-request.stamp<=1 then return request.player end
end
function A.PlayEntryConfirm(screen)
 local stamp=GetTimeSinceStart()
 local previous=A.entryConfirmed
 if previous and previous.screen==screen and stamp-previous.stamp<.25 then return false end
 A.entryConfirmed={screen=screen,stamp=stamp}
 return A.Play('Common','start',A.EntryPlayer(screen))
end

-- Observe the native title decision; do not consume input or replace its
-- credit/join/transition logic. The native title cue is silent to avoid doubling.
function A.TitleActor()
 local screen,callback,pending,wasTransitioning
 local function unbind()
  if screen and callback then pcall(function()screen:RemoveInputCallback(callback)end)end
  screen,callback=nil,nil
 end
 local function accepted()
  local request=pending;pending=nil
  if not request then return end
  if request.index==0 then A.Play('Common','start',request.player)
  else SOUND:PlayOnce(THEME:GetPathS('Common','start'))end
 end
 return Def.ActorFrame{
  Name='TitleDecisionSound',
  InitCommand=function(s)s:queuecommand('Watch')end,
  OnCommand=function(s)s:playcommand('Watch')end,
  WatchCommand=function(s)
   unbind();pending=nil;wasTransitioning=true
   s:SetUpdateFunction(function()
    local top=SCREENMAN:GetTopScreen()
    if not top or (top:GetName()~='ScreenTitleMenu'and top:GetName()~='ScreenTitleJoin')then return end
    if top~=screen then
     unbind();screen=top;wasTransitioning=top:IsTransitioning()
     callback=function(event)
      if event.type~='InputEventType_FirstPress'or event.GameButton~='Start'or wasTransitioning or CARD_BUSY or pending then return false end
      local pn=A.Player(event.PlayerNumber);if not pn then return false end
      local index=0;pcall(function()index=screen:GetSelectionIndex(pn)end)
      pending={player=pn,index=index}
      return false
     end
     screen:AddInputCallback(callback)
    end
    if pending then
     if top:IsTransitioning()then accepted()else pending=nil end
    end
    wasTransitioning=top:IsTransitioning()
   end)
  end,
  OffCommand=function(s)
   if pending and screen and screen:IsTransitioning()then accepted()end
   s:SetUpdateFunction(nil);unbind()
  end
 }
end

end
