-- Temporary, opt-in frame cadence telemetry. No disk I/O or formatting per frame.
-- Enable with /Save/SEM-performance-log.enabled; remove the file to disable.
DDRGameplayPerformance = {}
local P=DDRGameplayPerformance
function P.Enabled()
 return FILEMAN:DoesFileExist('/Save/SEM-performance-log.enabled')
end
local function safe(fn)
 local ok,value=pcall(fn)
 return ok and tostring(value) or 'unavailable'
end
local function log(text) Trace('[GameplayPerf] '..text) end
function P.Actor()
 if not P.Enabled() then return Def.ActorFrame{} end
 local frames,seconds,maximum,over33,over50,over100=0,0,0,0,0,0
 local totalFrames,totalSeconds,totalMax,total33,total50,total100=0,0,0,0,0,0
 local contextDue=0
 local function context(reason)
  log('context '..reason..' wall='..safe(function()return GetTimeSinceStart()end)
   ..' engine='..safe(function()return ProductVersion()end)
   ..' song='..safe(function()return GAMESTATE:GetCurrentSong():GetSongDir()end)
   ..' courseIndex='..safe(function()return GAMESTATE:GetLoadingCourseSongIndex()end)
   ..' players='..safe(function()return #GAMESTATE:GetHumanPlayers()end)
   ..' music='..safe(function()return GAMESTATE:GetSongPosition():GetMusicSeconds()end)
   ..' background='..safe(function()return GetUserPref('OptionRowGameplayBackground')end)
   ..' stage='..tostring(DANCESTAGE_LOADED_STAGE)
   ..' characters='..safe(function()return table.concat(Listed or {},',')end)
   ..' motion='..tostring(Motion)
   ..' announcer='..tostring(DDRGameplayAnnouncer and DDRGameplayAnnouncer.pack)
   ..' announcerOwned='..tostring(DDRGameplayAnnouncer and DDRGameplayAnnouncer.active)
   ..' vsync='..safe(function()return PREFSMAN:GetPreference('Vsync')end)
   ..' resolution='..safe(function()return PREFSMAN:GetPreference('DisplayWidth')end)
   ..'x'..safe(function()return PREFSMAN:GetPreference('DisplayHeight')end))
 end
 local function flush(reason)
  if frames==0 then return end
  log(string.format('%s wall=%s music=%s span=%.3f frames=%d fps=%.2f mean_ms=%.3f max_ms=%.3f over33=%d over50=%d over100=%d lua_kb=%s',
   reason,safe(function()return GetTimeSinceStart()end),
   safe(function()return GAMESTATE:GetSongPosition():GetMusicSeconds()end),
   seconds,frames,frames/seconds,seconds*1000/frames,maximum*1000,over33,over50,over100,
   safe(function()return math.floor(collectgarbage('count'))end)))
  frames,seconds,maximum,over33,over50,over100=0,0,0,0,0,0
 end
 return Def.ActorFrame{
  Name='GameplayPerformanceTelemetry',
  OnCommand=function(s)
   context('begin');contextDue=1
   s:SetUpdateFunction(function(self,dt)
    if not dt or dt<=0 then return end
    frames=frames+1;seconds=seconds+dt;maximum=math.max(maximum,dt)
    totalFrames=totalFrames+1;totalSeconds=totalSeconds+dt;totalMax=math.max(totalMax,dt)
    if dt>1/30 then over33=over33+1;total33=total33+1 end
    if dt>0.05 then over50=over50+1;total50=total50+1 end
    if dt>0.1 then over100=over100+1;total100=total100+1 end
    if contextDue>0 then
     contextDue=contextDue-dt
     if contextDue<=0 then context('loaded') end
    end
    if seconds>=5 then flush('window') end
   end)
  end,
  ChangeCourseSongOutMessageCommand=function()flush('course-boundary');contextDue=1 end,
  OffCommand=function(s)
   s:SetUpdateFunction(nil);flush('end-window')
   if totalFrames>0 then
    log(string.format('summary span=%.3f frames=%d fps=%.2f max_ms=%.3f over33=%d over50=%d over100=%d',
     totalSeconds,totalFrames,totalFrames/totalSeconds,totalMax*1000,total33,total50,total100))
   end
  end
 }
end
