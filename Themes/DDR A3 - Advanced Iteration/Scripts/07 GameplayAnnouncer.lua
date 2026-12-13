-- Gameplay-only announcer scheduler. Native cues are muted while it owns playback.
DDRGameplayAnnouncer = { active=false, gap=5, repeatGap=10 }
local A=DDRGameplayAnnouncer
local function log(s) Trace('[AnnouncerControl] '..s) end
local function now() return GetTimeSinceStart() end
local function call(obj,name,...)
 local args={...};local unpackArgs=unpack or table.unpack
 local ok,value=pcall(function()return obj[name](obj,unpackArgs(args))end)
 if ok then return value end
end
-- The gameplay cheer has its own sound handle; speech stays independent.
local function withCrowdSound(action)
 local sound=A.crowdSound
 if not sound then return false end
 local ok,err=pcall(action,sound)
 if not ok then
  -- Native screens may be destroyed without an Off command (reload/back).
  -- Never let an expired sound abort the next gameplay decorations load.
  if A.crowdSound==sound then A.crowdSound=nil;A.crowdLoaded=nil;A.crowdFade=nil end
  log('released unavailable crowd sound: '..tostring(err))
 end
 return ok
end
function A.CrowdBusy()return now()<(A.crowdUntil or -100)end
function A.PlayCrowd(file,kind)
 if A.CrowdBusy()then log('suppressed '..kind..' crowd reason=playing');return false end
 if kind=='gameplay'and now()<(A.crowdNext or -100)then
  log('suppressed gameplay crowd reason=end-gap');return false
 end
 A.crowdLengths=A.crowdLengths or {}
 local length=A.crowdLengths[file]
 if not length then
  local ok,value=pcall(get_music_file_length,file)
  length=ok and type(value)=='number'and value>0 and value or 8
  A.crowdLengths[file]=length
 end
 if kind=='gameplay'then
  if not A.crowdSound then log('missing crowd sound handle');return false end
  if not withCrowdSound(function(sound)
   if A.crowdLoaded~=file then sound:load(file);A.crowdLoaded=file end
   sound:get():volume(1);sound:play()
  end)then return false end
 else SOUND:PlayOnce(file)end
 A.crowdKind=kind;A.crowdUntil=now()+length;A.crowdNext=A.crowdUntil+5;A.crowdFade=nil
 log('played '..kind..' crowd file='..file..' duration='..length)
 return true
end
function A.FadeCrowd()
 if A.crowdKind=='gameplay'and A.CrowdBusy()and A.crowdSound then
  A.crowdFade=now();log('fade crowd for BreakTime')
 end
end
function A.UpdateCrowdSound()
 if not A.crowdFade or not A.crowdSound then return end
 local gain=math.max(0,1-(now()-A.crowdFade)/.5)
 if not withCrowdSound(function(sound)sound:get():volume(gain)end)then return end
 if gain<=0 then
  withCrowdSound(function(sound)sound:stop()end);A.crowdFade=nil;A.crowdUntil=now();A.crowdNext=now()+5
  log('crowd fade complete')
 end
end
local function filesIn(scene,pack)
 local dir='/Announcers/'..(pack or A.pack)..'/'..scene..'/'
 local files={}
 for _,p in ipairs(FILEMAN:GetDirListing(dir,false,true) or {}) do
  if p:lower():match('%.ogg$') or p:lower():match('%.wav$') or p:lower():match('%.mp3$') then
   if not p:find('/',1,true) then p=dir..p end
   files[#files+1]=p
  end
 end
 return files
end
local function crowdName(path)
 local name=path:match('[^/\\]+$'):lower()
 return name=='sound_0204.mp3' or name=='sound_0205.mp3'
end
function A.FindCrowd(pack,cleared)
 pack=pack or A.pack
 if DDRAnnouncerCrowdAssets then
  local file=DDRAnnouncerCrowdAssets.Crowd(pack,cleared)
  if file then return file end
 end
 if A3AnnouncerFamily(pack)~='A' then return nil end
 -- Search existing scene folders and shallow alternative layouts without moving files.
 local fallback
 local visited={}
 local function scan(dir,depth)
  if visited[dir]or depth>4 then return nil end;visited[dir]=true
  for _,file in ipairs(FILEMAN:GetDirListing(dir,false,true)or{})do
   if not file:find('/',1,true)then file=dir..file end
   if crowdName(file)then
    if file:lower():match('sound_0204%.mp3$')then return file end
    fallback=fallback or file
   end
  end
  for _,folder in ipairs(FILEMAN:GetDirListing(dir,true,true)or{})do
   if not folder:match('%.%w+$')then
    if not folder:find('/',1,true)then folder=dir..folder end
    if folder:sub(-1)~='/'then folder=folder..'/'end
    local found=scan(folder,depth+1);if found then return found end
   end
  end
 end
 for _,scene in ipairs({'gameplay crowd','gameplay comment good','gameplay comment hot','gameplay comment oni','gameplay cleared','stage cleared',''})do
  local dir='/Announcers/'..pack..'/'..(scene~=''and scene..'/'or'')
  local file=scan(dir,0);if file then return file end
 end
 return fallback
end
function A.PlayClearCrowd()
 if A.clearPlayed or EveryoneFailed==true or GAMESTATE:IsDemonstration() then return false end
 if DDRAnnouncerCrowdAssets and not DDRAnnouncerCrowdAssets.Enabled()then return false end
 local pack=A.active and A.pack or ANNOUNCER:GetCurrentAnnouncer()
 local file=pack and pack~='' and A.FindCrowd(pack,true)
 if not file then return false end
 -- CLEARED ignores low life and the five-second gap, but never overlaps a cheer.
 A.clearPlayed=true;A.crowdEnded=true;A.crowdDue=nil
 return A.PlayCrowd(file,'cleared')
end
local function isBattery(pn)
 local ps=GAMESTATE:GetPlayerState(pn)
 local ok,options=pcall(function()return ps:GetPlayerOptionsArray('ModsLevel_Song')end)
 if not ok or not options then options=ps:GetPlayerOptionsArray('ModsLevel_Preferred') or {} end
 for _,option in ipairs(options) do if option=='4Lives'or option=='1Lives' then return true end end
 local po=call(ps,'GetPlayerOptions','ModsLevel_Current')
 if call(po,'LifeSetting')=='LifeType_Battery'then return true end
 return false
end
function A.CrowdLowLife(pn)
 if isBattery(pn)then return false end
 local life
 if type(IsFloatingPlayer)=='function'and IsFloatingPlayer(pn)then
  local state=FLOATING_STATE and FLOATING_STATE[pn]
  if state then life=FloatingLife(state)end
 end
 if life==nil then
  local top=SCREENMAN:GetTopScreen()
  life=call(call(top,'GetLifeMeter',pn),'GetLife')
 end
 if type(life)~='number'then life=A.crowdLife and A.crowdLife[pn]end
 -- No percentage available: do not guess from the mode-specific Danger state.
 return type(life)=='number'and life<=.20
end
function A.Start()
 if A.active then A.Stop() end
 if GAMESTATE:IsDemonstration() then return end
 A.pack=ANNOUNCER:GetCurrentAnnouncer();A.active=A.pack~=nil and A.pack~='' and A3AnnouncerFamily(A.pack)~=nil
 if DDRAnnouncerCrowdAssets and not DDRAnnouncerCrowdAssets.Enabled()then A.active=false end
 A.last=-100;A.repeated={};A.combos={};A.milestones={};A.started=false;A.cache={};A.health={};A.failed={}
 A.crowdLife={};A.crowdDue=nil;A.crowdEnded=false;A.crowdSchedule=nil
 A.crowdUntil=nil;A.crowdNext=nil;A.crowdKind=nil;A.crowdFade=nil
 A.clearPlayed=false;A.clearSpeechPlayed=false;A.failurePlayed=false;A.crowdPaused=false;A.courseWaiting=false;A.pendingCourseSong=false;A.courseLoadedSignal=false;A.stageCrowdIndex=nil
 A.song=GAMESTATE:GetCurrentSong()
 local ok,index=pcall(function()return GAMESTATE:GetLoadingCourseSongIndex()end);A.courseIndex=ok and index or nil
 A.crowdFile=A.active and A.FindCrowd() or nil
 if A.active then ANNOUNCER:SetCurrentAnnouncer('');log('start pack='..A.pack) end
end
function A.VoiceFiles(scene,pack)
 local files={}
 local family=A3AnnouncerFamily(pack)
 local clearScene=scene=='gameplay cleared'or scene=='stage cleared'
 for _,p in ipairs(filesIn(scene,pack)) do
  local name=p:match('[^/\\]+$'):lower()
  local known=family=='A' and crowdName(p) or
   clearScene and family=='1st' and (name:match('845aaa02_00003%.')or name:match('845aaa02_00004%.')) or
   clearScene and family=='Extreme' and (name:find('crowd cheer loud',1,true)or name:find('crowd clapping',1,true))
  if not known then files[#files+1]=p end
 end
 return files
end
function A.Files(scene)
 if not A.cache[scene] then A.cache[scene]=A.VoiceFiles(scene,A.pack)end
 return A.cache[scene]
end
function A.PlayClearSpeech()
 if A.clearSpeechPlayed or EveryoneFailed==true or GAMESTATE:IsDemonstration()then return false end
 if not A3AnnouncerEnabled()then return false end
 local pack=A.active and A.pack or ANNOUNCER:GetCurrentAnnouncer()
 local family=A3AnnouncerFamily(pack)
 if not family then return false end
 local file
 if family=='1st' then file=DDRAnnouncerCrowdAssets.File('1st-clear-voice.wav')end
 if not file then
  for _,scene in ipairs({'stage cleared','gameplay cleared'})do
   local voices=A.VoiceFiles(scene,pack)
   if #voices>0 then file=voices[math.random(#voices)];break end
  end
 end
 if not file then return false end
 A.clearSpeechPlayed=true;SOUND:PlayOnce(file)
 log('played cleared speech file='..file);return true
end
function A.Speak(scene,forced)
 if not A.active then SOUND:PlayAnnouncer(scene);return false end
 local stamp=now()
 if not forced and (stamp-A.last<A.gap or stamp-(A.repeated[scene]or -100)<A.repeatGap) then
  log('suppressed scene='..scene);return false
 end
 local files=A.Files(scene)
 if #files==0 then log('missing scene='..scene..' pack='..A.pack);return false end
 local file=files[math.random(#files)]
 if stamp-(A.repeated[file]or -100)<A.repeatGap then log('suppressed file='..file);return false end
 SOUND:PlayOnce(file);A.last=stamp;A.repeated[scene]=stamp;A.repeated[file]=stamp
 log('played scene='..scene..' file='..file);return true
end
-- Follow the same health/visibility rules as the on-screen Danger warning.
-- A combo break alone is not a Danger event (notably the 1st MIX booing cue).
function A.Health(param)
 if not A.active or not param then return end
 if type(FloatingHealthParam)=='function' then param=FloatingHealthParam(param) end
 if param.PlayerNumber then
  A.UpdateCrowdClock()
 end
 local pn=param and param.PlayerNumber;if not pn then return end
 local options=GAMESTATE:GetPlayerState(pn):GetPlayerOptionsArray('ModsLevel_Preferred') or {}
 local risky=false;for _,option in ipairs(options) do if option=='1Lives' then risky=true end end
 A.health[pn]=param.HealthState=='HealthState_Danger' and not risky and not GAMESTATE:IsExtraStage2()
end
-- A thick guideline occurs every four beats: sixteen lines = 64 beats.
-- Absolute beat slots keep BPM changes, stops and skipped cheers from drifting.
function A.BuildCrowdSchedule(endSeconds,rate)
 rate=rate or 1
 if type(endSeconds)~='number' or endSeconds<=0 or rate<=0 then return nil end
 return {ending=endSeconds,rate=rate,spacing=64,index=1}
end
function A.ClearDelay()
 if GAMESTATE:IsCourseMode()then
  local index=call(GAMESTATE,'GetLoadingCourseSongIndex') or 0
  local trail=call(GAMESTATE,'GetCurrentTrail',call(GAMESTATE,'GetMasterPlayerNumber'))
  local entries=call(trail,'GetTrailEntries')
  if type(entries)=='table' and index<#entries-1 then return 0 end
  return 2.185
 end
 local skin=type(DDRSelectionSkin)=='function' and DDRSelectionSkin()
 return ({['1st']=1.35,Extreme=2.40,SuperNOVA2=1.35,X2=2,['2014']=2})[skin] or 1.385
end
function A.PlanCrowd()
 local song=GAMESTATE:GetCurrentSong()
 local ending=call(song,'GetLastSecond')
 if type(ending)~='number' or ending<=0 then ending=call(song,'MusicLengthSeconds')end
 if type(ending)~='number' or ending<=0 then return nil end
 local rate=call(call(GAMESTATE,'GetSongOptionsObject','ModsLevel_Current'),'MusicRate') or 1
 if type(rate)~='number' or rate<=0 then rate=1 end
 local plan=A.BuildCrowdSchedule(ending,rate)
 if plan then plan.timing=call(song,'GetTimingData');log('crowd plan end='..plan.ending..' beat-spacing=64')end
 return plan
end
function A.UpdateCrowdClock()
 if not A.crowdFile or not A.started or A.crowdEnded then A.crowdDue=nil;return end
 if not A.crowdSchedule then A.crowdSchedule=A.PlanCrowd()end
 local plan=A.crowdSchedule
 A.crowdDue=plan and plan.spacing*plan.index or nil
end
function A.IsFailed(pn)
 -- Floating transitions can briefly publish Life=0 before the next level's
 -- life is restored. Only its own terminal state means the player has failed.
 if type(IsFloatingPlayer)=='function' and IsFloatingPlayer(pn) then
  local state=FLOATING_STATE and FLOATING_STATE[pn]
  return state and state.failed==true or false
 end
 return A.failed and A.failed[pn]==true or false
end
function A.CrowdTick(seconds,beat)
 A.UpdateCrowdClock()
 local plan=A.crowdSchedule
 if not plan or not A.crowdDue then return end
 local pos=call(GAMESTATE,'GetSongPosition')
 if seconds==nil then seconds=call(pos,'GetMusicSeconds')end
 if beat==nil then beat=call(pos,'GetSongBeat')end
 if type(seconds)~='number'or type(beat)~='number'or beat<A.crowdDue then return end
 -- Drop stale slots after a seek/frame stall, rather than replaying missed cheers.
 local due=call(plan.timing,'GetElapsedTimeFromBeat',A.crowdDue)
 local late=type(due)=='number'and (seconds-due)/plan.rate or 0
 local skipped=false;local alive=false
 for _,pn in ipairs(GAMESTATE:GetHumanPlayers())do
  if not A.IsFailed(pn)then alive=true;if A.CrowdLowLife(pn)then skipped=true end end
 end
 if alive and not skipped and late>=-.05 and late<=.75 and seconds<plan.ending then
  local played=A.PlayCrowd(A.crowdFile,'gameplay')
  log((played and 'played' or 'skipped')..' crowd slot='..plan.index..' beat='..beat..' music='..seconds)
 else
  log('skipped crowd slot='..plan.index..' music='..seconds..' reason='..
   (not alive and 'no-alive-player' or skipped and 'life<=20%' or seconds>=plan.ending and 'song-end' or 'late')..' late='..late)
 end
 plan.index=math.max(plan.index+1,math.floor(beat/plan.spacing)+1)
 A.UpdateCrowdClock()
end
function A.InDanger()
 local players=GAMESTATE:GetHumanPlayers();local any=false
 local all=type(DDRSelectionDangerStyle)=='function' and DDRSelectionDangerStyle()=='center'
 for _,pn in ipairs(players) do
  local danger=A.health[pn] and not A.IsFailed(pn)
  if all and not danger then return false end
  any=any or danger
 end
 return any and true or false
end
function A.Tick()
 if not A.active then return end
 local stamp=now()
 if A.courseWaiting then
  local pos=call(call(GAMESTATE,'GetSongPosition'),'GetMusicSeconds')
  local song=GAMESTATE:GetCurrentSong()
  local index=call(GAMESTATE,'GetLoadingCourseSongIndex')
  if type(pos)=='number'and (A.pendingCourseSong or song~=A.song or index~=A.courseIndex) and
   (A.courseLoadedSignal or pos<=.25 or (A.musicBeforeBreak and pos<A.musicBeforeBreak-.5))then A.BeginCourseSong()else return end
 end
 if A.crowdPaused or A.crowdEnded then return end
 if not A.started then
  local pos=call(call(GAMESTATE,'GetSongPosition'),'GetMusicSeconds')
  local title=call(GAMESTATE:GetCurrentSong(),'GetDisplayFullTitle')
  if type(pos)=='number' and pos>=0 and title~='Lesson by DJ' and title~="LET'S CHECK YOUR LEVEL!" and title~='Steps to the Star' then A.started=true end
 end
 A.CrowdTick()
 if not A.started then return end
 if A.InDanger() then
  if stamp-A.last>=A.gap and stamp-(A.repeated['gameplay comment danger']or -100)>=A.repeatGap then
   A.Speak('gameplay comment danger')
  end
 elseif stamp-A.last>=30 then A.Speak('gameplay comment good') end
end
function A.Judge()
 if not A.active or A.crowdPaused or A.courseWaiting or A.crowdEnded then return end
 local song=GAMESTATE:GetCurrentSong();if not song then return end
 local title=song:GetDisplayFullTitle()
 if title=='Lesson by DJ' or title=="LET'S CHECK YOUR LEVEL!" or title=='Steps to the Star' then return end
 local best,broken=0,false
 for _,pn in ipairs(GAMESTATE:GetEnabledPlayers()) do
  local stats=STATSMAN:GetCurStageStats():GetPlayerStageStats(pn)
  local combo=stats:GetCurrentCombo();local old=A.combos[pn]or 0
  if combo<old then broken=true end
  A.combos[pn]=combo;best=math.max(best,combo)
 end
 A.started=true
 A.UpdateCrowdClock()
 if broken then A.milestones={};return end
 if A.InDanger() then return end
 if best>=50 and best%50==0 and not A.milestones[best] then
  A.milestones[best]=true
  local scene=best%100==0 and ('gameplay '..best..' combo') or 'gameplay comment hot'
  if #A.Files(scene)==0 then scene='gameplay comment good' end
  A.Speak(scene)
 elseif best>0 then
  local bpm=(song:GetDisplayBpms() or {0,0})[2]or 0
  local stride=bpm>=200 and 20 or bpm>=180 and 25 or bpm>=160 and 30 or bpm>=140 and 35 or bpm>=120 and 40 or 50
  local key='dynamic'..best
  if best%stride==0 and not A.milestones[key] then A.milestones[key]=true;A.Speak('gameplay comment good') end
 end
end
function A.PauseCourseSong()
 if not A.active or not GAMESTATE:IsCourseMode() or A.courseWaiting then return end
 A.musicBeforeBreak=call(call(GAMESTATE,'GetSongPosition'),'GetMusicSeconds')
 if type(IsDanCourse)=='function'and IsDanCourse()then A.FadeCrowd()end
 -- Intermediate endings lead into a break, not CLEARED. Cheer with the
 -- next stage announcement instead; only the final song keeps its clear cue.
 A.courseLoadedSignal=false;A.courseWaiting=true;A.crowdPaused=true;A.crowdEnded=true;A.crowdDue=nil
end
function A.PlayCourseStageCrowd()
 if not A.active or not GAMESTATE:IsCourseMode() or GAMESTATE:IsDemonstration() or not A3AnnouncerEnabled() then return false end
 if A3AnnouncerFamily(A.pack)~='A' then return false end
 local index=call(GAMESTATE,'GetLoadingCourseSongIndex')
 if index==nil or A.stageCrowdIndex==index then return false end
 local files=A.Files('stage sound X')
 local file=#files>0 and files[math.random(#files)] or A.FindCrowd(A.pack,false)
 if not file then return false end
 A.stageCrowdIndex=index
 return A.PlayCrowd(file,'course-stage')
end
function A.BeginCourseSong()
 A.song=GAMESTATE:GetCurrentSong();A.courseIndex=call(GAMESTATE,'GetLoadingCourseSongIndex')
 A.courseWaiting=false;A.pendingCourseSong=false;A.courseLoadedSignal=false;A.crowdPaused=false;A.crowdEnded=false
 A.crowdSchedule=nil;A.crowdDue=nil;A.clearPlayed=false;A.clearSpeechPlayed=false;A.failurePlayed=false;A.started=false
 A.combos={};A.milestones={};A.health={};A.crowdLife={}
 for _,pn in ipairs(GAMESTATE:GetHumanPlayers())do
  local health=call(GAMESTATE:GetPlayerState(pn),'GetHealthState')
  if health then A.failed[pn]=health=='HealthState_Dead';A.Health{PlayerNumber=pn,HealthState=health}end
 end
 log('course song reset index='..tostring(A.courseIndex))
end
function A.Stop()
 local current=ANNOUNCER:GetCurrentAnnouncer()
 if A.active and (current==nil or current=='') and A3AnnouncerEnabled()then ANNOUNCER:SetCurrentAnnouncer(A.pack) end
 if A.active then log('stop pack='..A.pack) end
 A.active=false
 A.crowdDue=nil;A.crowdEnded=true
 withCrowdSound(function(sound)sound:stop()end)
 A.crowdFade=nil
end
function A.Actor()
 local ownedSound
 return Def.ActorFrame{
  Name='GameplayAnnouncerController',
  Def.Sound{InitCommand=function(s)ownedSound=s;A.crowdSound=s;A.crowdLoaded=nil end},
  BeforeLoadingNextCourseSongMessageCommand=function()A.PauseCourseSong()end,
  ChangeCourseSongInMessageCommand=function()A.PauseCourseSong()end,
  ChangeCourseSongOutMessageCommand=function()if A.courseWaiting then A.pendingCourseSong=true;A.courseLoadedSignal=true end end,
  CurrentSongChangedMessageCommand=function()if A.courseWaiting then A.pendingCourseSong=true end end,
  HealthStateChangedMessageCommand=function(s,param) A.Health(param) end,
  LifeChangedMessageCommand=function(s,param)
   if A.active and param and param.Player and param.LifeMeter then
    local life=param.LifeMeter:GetLife();A.crowdLife[param.Player]=life
    if life<=0 then A.failed[param.Player]=true end
   end
  end,
  PlayerFailedMessageCommand=function(s,param)
   if A.active and param and param.Player then
    A.failed[param.Player]=true
    local all=true;for _,pn in ipairs(GAMESTATE:GetHumanPlayers())do if not A.IsFailed(pn)then all=false end end
    if all and not A.failurePlayed then s:queuecommand('AnnouncerFailure')end
   end
  end,
  AnnouncerFailureCommand=function()
   if not A.active or A.failurePlayed then return end
   A.failurePlayed=true
   local scene=GAMESTATE:IsCourseMode()and 'gameplay oni failed'or 'gameplay failed'
   if GAMESTATE:IsCourseMode()then
    local trail=call(GAMESTATE,'GetCurrentTrail',call(GAMESTATE,'GetMasterPlayerNumber'))
    local entries=call(trail,'GetTrailEntries')
    local index=call(GAMESTATE,'GetLoadingCourseSongIndex')or 0
    if type(entries)=='table'and index>=math.floor(#entries/2)and #A.Files('gameplay oni failed halfway')>0 then scene='gameplay oni failed halfway'end
   end
   if #A.Files(scene)==0 then scene='gameplay failed'end
   A.Speak(scene,true)
  end,
  StartTransitioningMessageCommand=function()
   A.crowdEnded=true;A.crowdDue=nil
  end,
  JudgmentMessageCommand=function(s)
   if not s.queued then s.queued=true;s:queuecommand('AnnouncerJudge') end
  end,
  AnnouncerJudgeCommand=function(s) s.queued=false;A.Judge() end,
  OnCommand=function(s)
   local top=SCREENMAN:GetTopScreen()
   if top and top:GetName()=='ScreenGameplay' then s:sleep(BeginReadyDelay()+1.5):queuecommand('AnnouncerGo') end
   if A.active then
    for _,pn in ipairs(GAMESTATE:GetHumanPlayers()) do
     local ok,health=pcall(function()return GAMESTATE:GetPlayerState(pn):GetHealthState()end)
     if ok then A.Health{PlayerNumber=pn,HealthState=health} end
    end
   end
   local elapsed=0
   s:SetUpdateFunction(function(self,dt)
    if A.crowdSound~=ownedSound then self:SetUpdateFunction(nil);return end
    A.UpdateCrowdSound()
    elapsed=elapsed+dt
    if elapsed>=0.25 then elapsed=0;A.Tick() end
   end)
  end,
  AnnouncerGoCommand=function()
   if A.active then
    local song=GAMESTATE:GetCurrentSong();local title=song and song:GetDisplayFullTitle() or ''
    if title=='Lesson by DJ' or title=="LET'S CHECK YOUR LEVEL!" or title=='Steps to the Star' then return end
    local stage=tostring(GAMESTATE:GetCurrentStage())
    local scene=stage:find('Extra') and 'gameplay here we go extra' or stage:find('Final') and 'gameplay here we go final' or 'gameplay here we go normal'
    A.Speak(scene,true)
   end
  end,
  OffCommand=function(s)
   s:SetUpdateFunction(nil)
   -- An old screen's cleanup must not stop a newly loaded screen's channel.
   if A.crowdSound==ownedSound then A.Stop();A.crowdSound=nil;A.crowdLoaded=nil end
  end
 }
end
