-- DDR A3 formula inputs are chart events, not the simfile's RADARVALUES.
DDR_A3_RADAR = { version = 1 }
local R = DDR_A3_RADAR
local function tick(y) if y then y() end end
local function fail(s) error("RadarCalc: " .. s, 0) end
local function trim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
local function pairsOf(s)
 local out = {}
 for beat, value in (s or ""):gmatch("([%+%-%.%d]+)%s*=%s*([%+%-%.%d]+)") do
  beat, value = tonumber(beat), tonumber(value)
  if not beat or not value then fail("invalid timing") end
  out[#out+1] = {beat, value}
 end
 table.sort(out, function(a,b) return a[1] < b[1] end)
 return out
end
local function number(n) return string.format("%.9g", n) end
local function fingerprint(style, diff, rows, timing, y)
 local a, b = 1, 1
 local function add(s)
  for i=1,#s do
   local v = s:byte(i)
   a = (a*131+v)%2147483647; b = (b*137+v)%2147483629
  end
 end
 add(style .. ":" .. diff .. ";")
 for _, name in ipairs({"BPMS","STOPS","DELAYS"}) do
  add(name)
  for _, p in ipairs(timing[name]) do add(number(p[1]) .. "=" .. number(p[2]) .. ",") end
 end
 for i,row in ipairs(rows) do
  add(number(row[1]) .. ":" .. row[2] .. ";")
  if i%64==0 then tick(y) end
 end
 return string.format("%08x%08x", a,b)
end
local diffs = { Beginner="beginner", Easy="basic", Medium="difficult", Hard="expert", Challenge="challenge", Expert="challenge", Edit="edit" }
local function notesOf(notes, lanes, y)
 local out, measure = {}, 0
 for body in (notes .. ","):gmatch("(.-),") do
  local lines = {}
  for line in body:gmatch("[^\r\n]+") do
   line = line:gsub("%s", "")
   if line~="" then
    if #line~=lanes or line:find("[^01234M]") then fail("unsupported note encoding") end
    lines[#lines+1] = line
   end
  end
  if #lines==0 then lines[1]=string.rep("0",lanes) end
  for i,line in ipairs(lines) do
   if line:find("[^0]") then out[#out+1] = {measure*4+(i-1)*4/#lines,line} end
  end
  measure = measure+1
  tick(y)
 end
 if #out==0 then fail("empty chart") end
 return out
end
function R.FromFeatures(raw,style)
 local x200 = style=="dance-double" and {417,1794,145,9246,20628} or {461,1794,146,9484,25605}
 local x100 = {300,600,55,3500,2000}
 local values={}
 for i,x in ipairs(raw) do
  local value=x<=x100[i] and x*100/x100[i] or 100+(x-x100[i])*100/(x200[i]-x100[i])
  values[i]=math.max(0,math.floor(value+1e-8))
 end
 return values
end
local function calculate(meta, base, notes, y)
 local style, diff = meta.STEPSTYPE, diffs[meta.DIFFICULTY]
 if style~="dance-single" and style~="dance-double" then return nil end
 if not diff then return nil end
 local timing = {}
 local own=false
 for _,key in ipairs({"BPMS","STOPS","DELAYS","WARPS","FAKES","OFFSET","TIMESIGNATURES","TICKCOUNTS","COMBOS","SPEEDS","SCROLLS","LABELS"}) do
  if meta[key]~=nil then own=true end
 end
 if own and (tonumber(base.VERSION) or 0)<.70 then fail("unverified split timing version") end
 local source=own and meta or base
 for _,key in ipairs({"BPMS","STOPS","DELAYS","WARPS","FAKES"}) do
  local value = source[key]
  if key=="STOPS" and value==nil then value=source.FREEZES end
  timing[key] = pairsOf(value)
 end
 if #timing.BPMS==0 then fail("missing BPM") end
 if #timing.WARPS>0 or #timing.FAKES>0 then fail("warp/fake timing not yet supported") end
 local lanes = style=="dance-double" and 8 or 4
 local rows = notesOf(notes, lanes, y)
 local last = rows[#rows][1]
 if last<=0 then fail("zero chart duration") end
 local duration, bpmDelta, previous = 0, 0
 for i,p in ipairs(timing.BPMS) do
  if p[1]<0 or p[2]<=0 or (i==1 and p[1]~=0) then fail("unsupported BPM range") end
  local ending = math.min(last, timing.BPMS[i+1] and timing.BPMS[i+1][1] or last)
  if ending>p[1] then duration=duration+(ending-p[1])*60/p[2] end
 end
 local changes = {}
 for _,p in ipairs(timing.BPMS) do if p[1]<=last then changes[p[1]]={bpm=p[2]} end end
 for _,kind in ipairs({"STOPS","DELAYS"}) do
  for _,p in ipairs(timing[kind]) do
   if p[1]<0 or p[2]<0 then fail("negative pause") end
   if p[1]<=last then
    duration=duration+p[2]
    local c=changes[p[1]] or {}; c.pause=true;changes[p[1]]=c
   end
  end
 end
 local beats={};for beat in pairs(changes) do beats[#beats+1]=beat end;table.sort(beats)
 for _,beat in ipairs(beats) do
  local c=changes[beat];local current=c.bpm or previous
  if c.pause then bpmDelta=bpmDelta+current
  elseif previous and c.bpm then bpmDelta=bpmDelta+math.abs(c.bpm-previous) end
  previous=current
 end
 if duration<=0 then fail("zero duration") end
 local heads, shocks, jumps, chaos = 0,0,0,0
 local open, holds, events, prior = {}, {}, {}
 for i,row in ipairs(rows) do
  local beat, text = row[1], row[2]
  local head, mine, arrows = 0,0,0
  for col=1,lanes do
   local ch=text:sub(col,col)
   if ch=="1" or ch=="2" or ch=="4" then head=head+1;arrows=arrows+1 end
   if ch=="M" then mine=mine+1;arrows=arrows+1 end
   if ch=="2" or ch=="4" then
    if open[col] then fail("overlapping hold") end
    open[col]=beat
   elseif ch=="3" then
    local start=open[col];if not start then fail("orphan hold tail") end
    holds[start]=math.max(holds[start] or 0,beat-start);open[col]=nil
   end
  end
  -- A shock row is one event; on DP a simultaneous normal step/jump is separate.
  local weight=(head>0 and 1 or 0)+(mine>0 and 1 or 0)
  if head>0 then heads=heads+1 end
  if mine>0 then shocks=shocks+1 end
  if head>=2 then jumps=jumps+1 end
  if weight>0 then
   events[#events+1]={beat,weight}
   local r=math.floor(beat*48+.5)
   local color = r%48==0 and 0 or (r%24==0 and 2 or (r%12==0 and 4 or 5))
   if prior and beat>prior then chaos=chaos+arrows*color/(beat-prior) end
   prior=beat
  end
  if i%64==0 then tick(y) end
 end
 if next(open) then fail("unterminated hold") end
 local totalHold=0;for _,length in pairs(holds) do totalHold=totalHold+length end
 local left, current, peak = 1,0,0
 for i,event in ipairs(events) do
  current=current+event[2]
  while event[1]-events[left][1]>=4-1e-8 do current=current-events[left][2];left=left+1 end
  peak=math.max(peak,current)
  if i%128==0 then tick(y) end
 end
 local raw = {
  math.floor(60*(heads+shocks)/duration+1e-8),
  math.floor((60*last/duration)*peak/4+1e-8),
  math.floor(60*(jumps+shocks)/duration+1e-8),
  math.floor(10000*totalHold/last+1e-8),
  math.floor(100*chaos*(1+(60*bpmDelta/duration)/1500)/duration+1e-8)
 }
 local values=R.FromFeatures(raw,style)
 return {style=style, difficulty=diff, description=meta.DESCRIPTION or "",meter=tonumber(meta.METER),
  values=values,features=raw,seconds=duration,lastBeat=last,peak=peak,
  signature=fingerprint(style,diff,rows,timing,y)}
end

-- The optional sink releases each parsed chart during offline correction generation.
function R.AnalyzeText(text, wanted, y, sink, onError)
 local base, meta, results = {}, nil, {}
 local ssc = text:find("#[Nn][Oo][Tt][Ee][Dd][Aa][Tt][Aa]:")~=nil
 -- Bound scans across large note blocks; plain delimiter lookup avoids pattern backtracking.
 local cursor = 1
 local function tags()
  local first, last, key = text:find("#([%w_]+)%s*:",cursor)
  if not first then return nil end
  local pos, ending = last+1, nil
  while pos<=#text do
   local block = text:sub(pos,pos+4095)
   local offset = block:find(";",1,true)
   if offset then ending=pos+offset-1;break end
   pos=pos+#block;tick(y)
  end
  if not ending then return nil end
  cursor=ending+1
  return key,text:sub(last+1,ending-1)
 end
 while true do
  local key,value=tags()
  if not key then break end
  key=key:upper()
  if key~="NOTES" and key~="NOTES2" then value=trim(value) end
  if key=="NOTEDATA" then meta={}
  elseif key=="NOTES" or key=="NOTES2" then
   local fields, notes=meta,value
   if not ssc then
    local typ,desc,diff,meter,radar,body=value:match("^(.-):(.-):(.-):(.-):(.-):(.*)$")
    if not body then fail("invalid SM chart header") end
    fields={STEPSTYPE=trim(typ),DESCRIPTION=trim(desc),DIFFICULTY=trim(diff),METER=trim(meter)};notes=body
   end
   if fields and (not wanted or (fields.STEPSTYPE==wanted.style and diffs[fields.DIFFICULTY]==wanted.difficulty)) then
    if onError and not y then
     local ok,result=pcall(calculate,fields,base,notes,nil)
     if not ok then onError(result,fields)
     elseif result then if sink then sink(result) else results[#results+1]=result end end
    else
     local result=calculate(fields,base,notes,y)
     if result then if sink then sink(result) else results[#results+1]=result end end
    end
   end
  else
   (meta or base)[key]=value
  end
  tick(y)
 end
 return results
end

function R.Resolve(chart)
 local values, corrected = {}, 0
 local patch=DDR_A3_RADAR_CORRECTION_VERSION==R.version and DDR_A3_RADAR_CORRECTIONS and DDR_A3_RADAR_CORRECTIONS[chart.signature]
 for i,value in ipairs(chart.values) do
  values[i]=patch and patch[i] or value
  if values[i]~=value then corrected=corrected+1 end
 end
 return values,corrected
end

local cache, order, requests, work = {}, {}, {}, nil
local serial, lastPump = 0, -1
local diffNames={Difficulty_Beginner="beginner",Difficulty_Easy="basic",Difficulty_Medium="difficult",Difficulty_Hard="expert",Difficulty_Challenge="challenge",Difficulty_Edit="edit"}
local function now() return GetTimeSinceStart() end
local function put(key,value)
 if not cache[key] then
  order[#order+1]=key
  if #order>256 then cache[table.remove(order,1)]=nil end
 end
 cache[key]=value
end
local function close(job)
 if job and job.file then job.file:destroy();job.file=nil end
end
function R.Request(song,steps,pn)
 local who=tostring(pn)
 if not song or not steps then requests[who]=nil;return nil end
 local style=tostring(steps:GetStepsType()):lower():gsub("stepstype_", ""):gsub("_", "-")
 if style~="dance-single" and style~="dance-double" then requests[who]=nil;return nil end
 local difficulty=diffNames[tostring(steps:GetDifficulty())]
 if not difficulty then requests[who]=nil;return nil end
 local path=steps:GetFilename()
 if type(path)~="string" or path=="" then requests[who]=nil;return nil end
 path=path:gsub("\\", "/")
 if not path:find("/",1,true) then path=song:GetSongDir() .. path end
 if not path:lower():match("%.ssc$") and not path:lower():match("%.sm$") then requests[who]=nil;return nil end
 local description=steps:GetDescription() or ""
 local key=path .. "\n" .. style .. "\n" .. difficulty .. "\n" .. description
 if not requests[who] or requests[who].key~=key then
  serial=serial+1
  requests[who]={key=key,path=path,style=style,difficulty=difficulty,description=description,at=now(),serial=serial}
 end
 local entry=cache[key]
 if entry then return entry.values,entry.status end
 return nil,"pending"
end
local function selected(key)
 for _,request in pairs(requests) do if request.key==key then return true end end
 return false
end
local function start(request)
 local job={key=request.key,request=request}
 job.thread=coroutine.create(function()
  local file=RageFileUtil.CreateRageFile();job.file=file
  if not file:Open(request.path,1) then fail("cannot open simfile") end
  coroutine.yield()
  local lines, bytes, count = {},0,0
  while not file:AtEOF() do
   local rawLine=file:GetLine()
   local line=rawLine:gsub("//.*$", "")
   lines[#lines+1]=line;bytes=bytes+#rawLine;count=count+1
   if bytes>8*1024*1024 then fail("simfile exceeds analysis limit") end
   if count%32==0 then coroutine.yield() end
  end
  coroutine.yield()
  close(job)
  coroutine.yield()
  local text=table.concat(lines,"\n");lines=nil
  coroutine.yield()
  local charts=R.AnalyzeText(text,request,coroutine.yield)
  text=nil
  local exact={}
  for _,chart in ipairs(charts) do if chart.description==request.description then exact[#exact+1]=chart end end
  if #exact>0 then charts=exact end
  if #charts~=1 then fail("chart missing or ambiguous") end
  coroutine.yield()
  local chart=charts[1]
  local values,corrections=R.Resolve(chart)
  put(request.key,{values=values,status=corrections>0 and "corrected" or "calculated"})
 end)
 return job
end
function R.Pump()
 if GAMESTATE and not GAMESTATE:GetCurrentSong() then R.Stop();return end
 local time=now()
 if time-lastPump<.008 then return end
 lastPump=time
 if work and not selected(work.key) then close(work);work=nil end
 if not work then
  local nextRequest
  for _,request in pairs(requests) do
   if not cache[request.key] and time-request.at>=.30 and (not nextRequest or request.serial>nextRequest.serial) then nextRequest=request end
  end
  if nextRequest then work=start(nextRequest) end
 end
 if not work then return end
 local deadline, resumes=now()+.0015,0
 repeat
  resumes=resumes+1
  local ok,reason=coroutine.resume(work.thread)
  if not ok then
   close(work);put(work.key,{status="unsupported"})
   if type(Trace)=="function" then Trace("[RadarCalc] " .. tostring(reason)) end
   work=nil
  elseif coroutine.status(work.thread)=="dead" then
   close(work);work=nil
   if MESSAGEMAN then
    MESSAGEMAN:Broadcast("DDRCalculatedRadarReady")
   end
  end
 until not work or resumes>=16 or now()>=deadline
end
function R.Stop()
 close(work);work=nil;requests={}
end
