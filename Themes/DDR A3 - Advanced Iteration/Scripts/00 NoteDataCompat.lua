-- Read-only chart access for engines which do not expose GetNoteData to Lua.
-- Native data/timing stay authoritative whenever those APIs exist.
local cache={}
local function trim(s) return (s or ''):match('^%s*(.-)%s*$') end
local function tag(s,k) return trim(s:match('#'..k..'%s*:(.-);')) end
local function short(v) return tostring(v):gsub('StepsType_',''):gsub('Difficulty_',''):gsub('_','-'):lower() end
local kinds={['1']='TapNoteType_Tap',['2']='TapNoteSubType_Hold',['4']='TapNoteSubType_Roll',M='TapNoteType_Mine',L='TapNoteType_Lift',F='TapNoteType_Fake',A='TapNoteType_Attack',K='TapNoteType_AutoKeysound'}
function DDRCompatParseNotes(grid)
 local notes,holds={},{}
 local measure=0
 grid=(grid or ''):gsub('//[^\r\n]*','')
 for chunk in (grid..','):gmatch('(.-),') do
  local rows={}
  for line in chunk:gmatch('[^\r\n]+') do
   line=trim(line):gsub('%b[]',''):gsub('%b{}',''):gsub('%s','')
   if line~='' then rows[#rows+1]=line end
  end
  for i,line in ipairs(rows) do
   local beat=measure*4+(i-1)*4/#rows
   for col=1,#line do
    local c=line:sub(col,col):upper()
    if c=='3' then
     local head=holds[col]
     if head then head[5]=beat-head[1];head.length=head[5];holds[col]=nil end
    elseif kinds[c] then
     local n={beat,col,kinds[c],0,0,length=0};notes[#notes+1]=n
     if c=='2' or c=='4' then holds[col]=n end
    end
   end
  end
  measure=measure+1
 end
 return notes
end
function DDRCompatReadNoteData(steps,song)
 if not steps then return nil end
 if type(steps.GetNoteData)=='function' then
  local ok,n=pcall(function() return steps:GetNoteData() end)
  if ok and type(n)=='table' then return n end
 end
 local filename=type(steps.GetFilename)=='function' and steps:GetFilename() or nil
 if not filename or filename=='' then filename=song and type(song.GetSongFilePath)=='function' and song:GetSongFilePath() end
 if not filename or filename=='' then return nil end
 local st,diff,desc=short(steps:GetStepsType()),short(steps:GetDifficulty()),trim(steps:GetDescription())
 local meter=steps:GetMeter()
 local key=filename..'|'..st..'|'..diff..'|'..desc..'|'..meter..'|'..tostring(steps:GetHash())
 if cache[key] then return cache[key] end
 local file=RageFileUtil:CreateRageFile();local opened=file:Open(filename,1)
 local text=opened and file:Read() or nil;file:destroy()
 if not text then Trace('[EngineCompat] chart read failed '..filename);return nil end
 text=text:gsub('//[^\r\n]*','')
 local candidates={}
 local function candidate(t,d,description,m,grid)
  if short(trim(t))==st and short(trim(d))==diff and trim(description)==desc and tonumber(trim(m))==meter then candidates[#candidates+1]=grid end
 end
 local first=text:find('#NOTEDATA%s*:')
 if first then
  local at=first
  while at do
   local nextAt=text:find('#NOTEDATA%s*:',at+1)
   local block=text:sub(at,nextAt and nextAt-1 or #text)
   candidate(tag(block,'STEPSTYPE'),tag(block,'DIFFICULTY'),tag(block,'DESCRIPTION'),tag(block,'METER'),tag(block,'NOTES'))
   at=nextAt
  end
 else
  for block in text:gmatch('#NOTES2?%s*:(.-);') do
   local t,description,d,m,radar,grid=block:match('^%s*([^:]*):([^:]*):([^:]*):([^:]*):([^:]*):(.*)$')
   if t then candidate(t,d,description,m,grid) end
  end
 end
 if #candidates~=1 then Trace('[EngineCompat] chart ambiguous/missing matches='..#candidates..' '..key);return nil end
 local notes=DDRCompatParseNotes(candidates[1]);cache[key]=notes
 Trace('[EngineCompat] chart source=simfile notes='..#notes..' '..key)
 return notes
end
local function segments(td,method)
 local result={}
 if type(td[method])~='function' then return result end
 local ok,list=pcall(function() return td[method](td) end)
 if not ok or type(list)~='table' then return result end
 for _,entry in ipairs(list) do
  local beat,value
  if type(entry)=='string' then beat,value=entry:match('^%s*([%+%-%.%d]+)%s*=%s*([%+%-%.%d]+)')
  elseif type(entry)=='table' then beat,value=entry[1] or entry.beat,entry[2] or entry.length end
  beat,value=tonumber(beat),tonumber(value)
  if beat and value then result[#result+1]={beat,value} end
 end
 return result
end
function DDRCompatTiming(steps)
 local native=steps and steps:GetTimingData()
 if not native or type(native.IsJudgableAtBeat)=='function' then return native end
 local warps,fakes,stops,delays=segments(native,'GetWarps'),segments(native,'GetFakes'),segments(native,'GetStops'),segments(native,'GetDelays')
 local wrapper={}
 function wrapper:IsJudgableAtBeat(beat)
  beat=math.floor(beat*48+.5)/48
  for _,s in ipairs(fakes) do if s[1]<=beat and beat<s[1]+s[2] then return false end end
  for _,s in ipairs(warps) do
   if s[1]<=beat and beat<s[1]+s[2] then
    for _,list in ipairs({stops,delays}) do
     for _,p in ipairs(list) do if math.abs(p[1]-beat)<1/96 and p[2]~=0 then return true end end
    end
    return false
   end
  end
  return true
 end
 return setmetatable(wrapper,{__index=function(_,method)
  local value=native[method]
  if type(value)=='function' then return function(_,...) return value(native,...) end end
  return value
 end})
end

-- Read-only timing/effect consumers. Never write this untransformed data to Player.
function DDRCompatPlayerNoteData(pn)
 local screen=SCREENMAN:GetTopScreen()
 local player=screen and screen:GetChild("Player"..ToEnumShortString(pn))
 if player and type(player.GetNoteData)=="function" then
  local ok,notes=pcall(function() return player:GetNoteData() end)
  if ok and type(notes)=="table" then return notes end
 end
 return DDRCompatReadNoteData(GAMESTATE:GetCurrentSteps(pn),GAMESTATE:GetCurrentSong())
end
