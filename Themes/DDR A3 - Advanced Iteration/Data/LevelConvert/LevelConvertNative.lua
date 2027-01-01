-- Theme-only estimator core, Lua 5.1. Staging: not loaded by the live theme.
-- No file IO, engine note-data calls, original-meter input, or song-name rules.
local N={parser="relative-seconds-sm-ssc-dwi-v2",version="ddr-features-20261011-v1",rounding="threshold054-v1",roundingThreshold=0.54}
function N.RoundLevel(value)
    local base=math.floor(value)
    -- Compare against the full boundary: subtracting base can turn 13.54 into .53999...
    if value>=base+N.roundingThreshold then base=base+1 end
    return math.max(1,math.min(20,base))
end
local function Trim(s) return (s or ""):match("^%s*(.-)%s*$") end
local function Split(s,delimiter)
    local out,start={},1
    while true do
        local i,j=s:find(delimiter,start,true)
        if not i then out[#out+1]=s:sub(start) break end
        out[#out+1]=s:sub(start,i-1) start=j+1
    end
    return out
end
local function Number(s)
    local v=tonumber(s)
    if not v or v~=v or v==math.huge or v==-math.huge then error("non-finite / invalid number") end
    return v
end
local function Round(x,digits)
    local p=10^(digits or 0)
    local y=x*p local f=math.floor(y) local r=y-f
    if r>0.5 or (r==0.5 and f%2~=0) then f=f+1 end
    return f/p
end
local function Sum(xs) local s=0 for _,v in ipairs(xs) do s=s+v end return s end
local function Percentile(xs,q)
    if #xs==0 then return 0 end
    local a={} for i,v in ipairs(xs) do a[i]=v end table.sort(a)
    local at=(#a-1)*q/100 local lo=math.floor(at)
    local u,v=a[lo+1],a[math.min(lo+2,#a)]
    return u+(v-u)*(at-lo)
end
local function Max(xs,default)
    local v=default or -math.huge for _,x in ipairs(xs) do v=math.max(v,x) end return v
end
local function Distance(p,q) return math.sqrt((p[1]-q[1])^2+(p[2]-q[2])^2) end
local function Has(s,part) return s:find(part,1,true)~=nil end
local function Tags(text)
    local out={}
    for k,v in text:gmatch("#([A-Za-z0-9_]+)%s*:(.-);") do out[k:upper()]=Trim(v) end
    return out
end
local function Segments(value)
    local out={}
    for _,part in ipairs(Split(value or "",",")) do
        if Trim(part)~="" then
            local b,v=part:match("^%s*(.-)=(.-)%s*$")
            if not b then error("timing segment syntax") end
            out[#out+1]={Number(b),Number(v)}
        end
    end
    table.sort(out,function(a,b) return a[1]<b[1] or (a[1]==b[1] and a[2]<b[2]) end)
    return out
end
local function NoteRows(notes,cols)
    local out={}
    for measure,block in ipairs(Split(notes,",")) do
        local lines={}
        for line in (block.."\n"):gmatch("(.-)\n") do
            line=Trim(line)
            if line~="" then lines[#lines+1]=line end
        end
        for i,line in ipairs(lines) do
            if #line~=cols or line:find("[^01234MLFmlf]") then error("note syntax / columns") end
            if line:find("[^0]") then out[#out+1]={beat=(measure-1)*4+(i-1)*4/#lines,line=line:upper()} end
        end
    end
    return out
end
local DWI_LANES={ ["0"]={},["5"]={},["1"]={2,1},["2"]={2},["3"]={2,4},
    ["4"]={1},["6"]={4},["7"]={3,1},["8"]={3},["9"]={3,4},["A"]={3,2},["B"]={1,4} }
local DWI_DIFF={beginner="Beginner",easy="Easy",basic="Easy",light="Easy",medium="Medium",
    another="Medium",trick="Medium",standard="Medium",difficult="Medium",hard="Hard",
    ssr="Hard",maniac="Hard",heavy="Hard",smaniac="Challenge",challenge="Challenge",expert="Challenge",oni="Challenge"}
local function DWIEvents(stream,pad,events)
    local text=stream:gsub("%s",""):upper()
    local row,inc,series,jump,i=0,24,false,false,1
    local starts={["("]=12,["["]=8,["{"]=3,["`"]=1}
    local function Put(char,kind)
        local lanes=DWI_LANES[char] if not lanes then error("DWI unsupported note "..char) end
        events[row]=events[row] or {}
        for _,col in ipairs(lanes) do events[row][col+pad*4]=kind end
    end
    while i<=#text do
        local char=text:sub(i,i)
        local close=text:find(">",i,true) or (#text+1)
        if starts[char] or (char=="<" and Has(text:sub(i+1,close-1),"0")) then
            if series then error("DWI nested subdivision") end
            inc=starts[char] or 1 series=true
        elseif char=="<" then
            if jump then error("DWI nested jump") end jump=true
        elseif Has(")]}'",char) or (char==">" and not jump) then
            if not series then error("DWI extra subdivision tail") end
            inc=24 series=false
        else
            if char==">" then jump=false else Put(char,"1") end
            if i+2<=#text and text:sub(i+1,i+1)=="!" then i=i+2 Put(text:sub(i,i),"2") end
            if not jump then row=row+inc end
        end
        i=i+1
    end
    if series or jump then error("DWI missing syntax tail") end
end
local function GCD(a,b) while b~=0 do a,b=b,a%b end return a end
local function DWINotes(streams)
    local events={}
    for pad,stream in ipairs(streams) do DWIEvents(stream,pad-1,events) end
    local cols=#streams*4 local last=-1
    -- Empty event rows are not notes (0 and 5); match the strict Python adapter.
    for row,lanes in pairs(events) do if not next(lanes) then events[row]=nil else last=math.max(last,row) end end
    for col=1,cols do
        local lane={} for row,values in pairs(events) do if values[col] then lane[#lane+1]=row end end table.sort(lane)
        local i=1
        while i<=#lane do
            if events[lane[i]][col]=="2" then
                if i==#lane then error("DWI missing hold tail") end
                events[lane[i+1]][col]="3" i=i+1
            end i=i+1
        end
    end
    if last<0 then error("DWI no hits") end
    local blocks={}
    for measure=0,math.floor(last/192) do
        local cells={} local stride=192 local any=false
        for row,lanes in pairs(events) do
            if math.floor(row/192)==measure then cells[row%192]=lanes stride=GCD(stride,row%192) any=true end
        end
        if not any then stride=48 end
        local lines={}
        for row=0,191,stride do
            local line={} for col=1,cols do line[col]=(cells[row] and cells[row][col]) or "0" end
            lines[#lines+1]=table.concat(line)
        end
        blocks[#blocks+1]=table.concat(lines,"\n")
    end
    return table.concat(blocks,",\n")
end
function N.Parse(text,extension)
    text=text:gsub("^\239\187\191",""):gsub("\r\n","\n"):gsub("//[^\n]*","")
    extension=extension:lower():gsub("^%.","")
    local charts={}
    if extension=="dwi" then
        local tags=Tags(text) local bpm=Number(tags.BPM or "0")
        if bpm<=0 then error("DWI non-positive / missing BPM") end
        local bpms={[0]=bpm} local stops={}
        for _,key in ipairs({"CHANGEBPM","BPMCHANGE"}) do
            for _,v in ipairs(Segments(tags[key])) do bpms[Round(v[1]/4*48)/48]=v[2] end
        end
        for _,v in ipairs(Segments(tags.FREEZE)) do stops[Round(v[1]/4*48)/48]=v[2]/1000 end
        local function Serialize(values)
            local keys={} for k in pairs(values) do keys[#keys+1]=k end table.sort(keys)
            local parts={} for _,k in ipairs(keys) do parts[#parts+1]=string.format("%.17g=%.17g",k,values[k]) end
            return table.concat(parts,",")
        end
        local song={TITLE=tags.TITLE or "",BPMS=Serialize(bpms),STOPS=Serialize(stops),OFFSET=tostring(-Number(tags.GAP or "0")/1000)}
        for mode,value in text:gmatch("#([A-Za-z0-9_]+)%s*:(.-);") do
            mode=mode:upper()
            if mode=="SINGLE" or mode=="DOUBLE" then
                local chart={STEPSTYPE=mode=="SINGLE" and "dance-single" or "dance-double"}
                local ok,err=pcall(function()
                    local p=Split(value,":") for i,v in ipairs(p) do p[i]=Trim(v) end
                    if #p~=(mode=="SINGLE" and 3 or 4) then error("DWI chart header") end
                    chart.DIFFICULTY=DWI_DIFF[p[1]:lower()]
                    if not chart.DIFFICULTY then error("DWI nonstandard difficulty") end
                    chart.METER=p[2]~="" and p[2] or "1"
                    local streams={p[3]} if mode=="DOUBLE" then streams[2]=p[4] end
                    chart.NOTES=DWINotes(streams)
                end)
                if not ok then chart._ERROR=tostring(err) end
                charts[#charts+1]=chart
            end
        end
        if #charts==0 then error("DWI no SP/DP charts") end
        return song,charts
    end
    local upper=text:upper()
    local marker=extension=="ssc" and "#NOTEDATA%s*:" or "#NOTES%s*:"
    local start,finish=upper:find(marker)
    if not start then error("no charts") end
    local song=Tags(text:sub(1,start-1))
    if extension=="ssc" then
        while start do
            local nextstart,nextfinish=upper:find(marker,finish+1)
            charts[#charts+1]=Tags(text:sub(finish+1,nextstart and nextstart-1 or #text))
            start,finish=nextstart,nextfinish
        end
    elseif extension=="sm" then
        for name,value in text:gmatch("#([A-Za-z0-9_]+)%s*:(.-);") do
            if name:upper()=="NOTES" then
                local parts=Split(value,":") if #parts<6 then error("SM NOTES header") end
                local notes={} for i=6,#parts do notes[#notes+1]=parts[i] end
                charts[#charts+1]={STEPSTYPE=Trim(parts[1]),DESCRIPTION=Trim(parts[2]),DIFFICULTY=Trim(parts[3]),
                    METER=Trim(parts[4]),RADARVALUES=Trim(parts[5]),NOTES=Trim(table.concat(notes,":"))}
            end
        end
    else error("unsupported file extension") end
    if #charts==0 then error("no charts") end
    return song,charts
end

local function Timing(song,chart,native)
    local data=(chart.BPMS and chart.BPMS~="") and chart or song
    for _,key in ipairs({"WARPS","FAKES"}) do
        for _,v in ipairs(Segments(data[key])) do if v[2]~=0 then error(key.." unsupported") end end
    end
    for _,key in ipairs({"SPEEDS","SCROLLS"}) do
        for _,v in ipairs(Split(data[key] or "",",")) do
            if Trim(v)~="" and Number(Split(v,"=")[2])~=1 then error(key.." unsupported") end
        end
    end
    local bpms=Segments(data.BPMS) if #bpms==0 then error("missing BPM") end
    local legacy=false
    for _,v in ipairs(bpms) do
        if v[2]==0 then error("zero BPM") end
        if v[2]<0 then legacy=true end
    end
    local stops,delays=Segments(data.STOPS),Segments(data.DELAYS)
    for _,list in ipairs({stops,delays}) do for _,v in ipairs(list) do if v[2]<0 then error("negative stop") end end end
    if legacy or native then
        if not (native and native.IsJudgableAtBeat and native.GetBPMAtBeat and native.GetElapsedTimeFromBeat) then error("legacy timing unavailable") end
        local function positive(beat)
            local bpm=native:GetBPMAtBeat(beat)
            if not (bpm>0 and bpm<math.huge) then error("invalid native BPM") end
            return bpm
        end
        local function seconds(beat)
            local sec=native:GetElapsedTimeFromBeat(beat)
            if not (math.abs(sec)<math.huge) then error("invalid native time") end
            return sec
        end
        return {bpms=bpms,stops=stops,delays=delays,bpm=positive,seconds=seconds,
            judge=function(beat) return native:IsJudgableAtBeat(beat) end}
    end
    local cumulative={bpms[1][1]*60/bpms[1][2]}
    for i=2,#bpms do cumulative[i]=cumulative[i-1]+(bpms[i][1]-bpms[i-1][1])*60/bpms[i-1][2] end
    local function Index(beat)
        local lo,hi=1,#bpms
        while lo<=hi do local mid=math.floor((lo+hi)/2) if bpms[mid][1]<=beat then lo=mid+1 else hi=mid-1 end end
        return math.max(1,hi)
    end
    local tm={bpms=bpms,stops=stops,delays=delays}
    function tm.bpm(beat) return bpms[Index(beat)][2] end
    function tm.seconds(beat)
        local i=Index(beat) local sec=cumulative[i]+(beat-bpms[i][1])*60/bpms[i][2]
        for _,v in ipairs(stops) do if v[1]<beat-1e-8 then sec=sec+v[2] end end
        for _,v in ipairs(delays) do if v[1]<=beat+1e-8 then sec=sec+v[2] end end
        return sec
    end
    return tm
end

local function Positions(cols,shift)
    local p={{-1,0},{0,-1},{0,1},{1,0}}
    if cols==8 then for i=1,4 do p[i+4]={p[i][1]+shift,p[i][2]} end end
    return p
end
local function Hits(line,allowed)
    local hit={} for i=1,#line do if Has(allowed,line:sub(i,i)) then hit[#hit+1]=i end end return hit
end
local function Peak(active,window,weighted,inclusive)
    if inclusive then
        local best,start,total=0,1,0
        for i,r in ipairs(active) do
            total=total+(weighted and #r.hit or 1)
            while r.sec-active[start].sec>window do
                total=total-(weighted and #active[start].hit or 1)
                start=start+1
            end
            best=math.max(best,total)
        end
        return best/window
    end
    local best,finish=0,1 local total=0
    for i,r in ipairs(active) do
        while finish<=#active and (inclusive and active[finish].sec<=r.sec+window or
            not inclusive and active[finish].sec<r.sec+window) do
            total=total+(weighted and #active[finish].hit or 1) finish=finish+1
        end
        best=math.max(best,total) total=total-(weighted and #r.hit or 1)
    end
    return best/window
end
function N.Extract(song,chart,checkpoint,native)
    if chart._ERROR and not native then error(chart._ERROR) end
    local cols=chart.STEPSTYPE=="dance-single" and 4 or (chart.STEPSTYPE=="dance-double" and 8)
    if not cols then error("SP/DP only") end
    local tm=Timing(song,chart,native and native:GetTimingData())
    local rows
    if tm.judge then
        -- Read normalized notes for legacy SM only, including old paired 2 markers.
        local codes={TapNoteType_Tap="1",TapNoteSubType_Hold="2",TapNoteSubType_Roll="4",
            TapNoteType_Mine="M",TapNoteType_Lift="L"}
        local map={}
        rows={}
        local function put(beat,lane,ch)
            if not lane or lane<1 or lane>cols then error("invalid native lane") end
            local key=math.floor(beat*768+0.5)
            local row=map[key]
            if not row then
                row={beat=beat,line=string.rep("0",cols)}
                map[key]=row
                rows[#rows+1]=row
            end
            if row.line:sub(lane,lane)~="0" then error("native note collision") end
            row.line=row.line:sub(1,lane-1)..ch..row.line:sub(lane+1)
        end
        for i,n in ipairs(native:GetNoteData()) do
            if checkpoint and i%128==0 then checkpoint() end
            local beat,lane,kind=n[1],n[2],n[3]
            local ch=codes[kind]
            local judge=tm.judge(beat)
            if type(judge)~="boolean" then error("invalid native flag") end
            if judge and ch then
                put(beat,lane,ch)
                if ch=="2" or ch=="4" then
                    local length=n.length or n[5]
                    if not length or length<=0 then error("invalid native hold") end
                    put(beat+length,lane,"3")
                end
            elseif judge and kind~="TapNoteType_Fake" and kind~="TapNoteType_HoldTail"
                and kind~="TapNoteType_AutoKeysound" then error("unsupported native note") end
        end
        table.sort(rows,function(a,b) return a.beat<b.beat end)
    else
        rows=NoteRows(chart.NOTES or "",cols)
    end
    local anchor
    for _,r in ipairs(rows) do if #Hits(r.line,"124L")>0 then anchor=tm.seconds(r.beat) break end end
    if not anchor then error("no hits") end
    for i,r in ipairs(rows) do
        if checkpoint and i%128==0 then checkpoint() end
        r.sec=Round(tm.seconds(r.beat)-anchor,9) r.hit=Hits(r.line,"124L")
    end
    local pos=Positions(cols,4) local active,singles={},{ }
    local notes,jumps,holds,mines,rolls,lifts,holdseconds=0,0,0,0,0,0,0 local held={}
    for _,r in ipairs(rows) do
        for lane=1,cols do
            local char=r.line:sub(lane,lane)
            if char=="M" then mines=mines+1 end
            if char=="4" then rolls=rolls+1 end
            if char=="L" then lifts=lifts+1 end
            if char=="2" or char=="4" then
                if held[lane]~=nil then error("duplicate hold") end held[lane]=r.sec holds=holds+1
            elseif char=="3" then
                if held[lane]==nil then error("orphan hold tail") end
                holdseconds=holdseconds+r.sec-held[lane] held[lane]=nil
            end
        end
        if #r.hit>0 then
            active[#active+1]=r notes=notes+#r.hit
            if #r.hit>=2 then jumps=jumps+1 end
            if #r.hit==1 then singles[#singles+1]=r end
        end
    end
    if next(held) then error("missing hold tail") end
    if native then
        local rv=native:GetRadarValues(PLAYER_1)
        if #active~=rv:GetValue("RadarCategory_TapsAndHolds")
            or holds~=rv:GetValue("RadarCategory_Holds")+rv:GetValue("RadarCategory_Rolls")
            or mines~=rv:GetValue("RadarCategory_Mines") then error("native radar mismatch") end
    end
    local duration=math.max(active[#active].sec-active[1].sec,1)
    local gaps,bpms,beatgaps,bins,rhythms={},{},{},{},{}
    local off=0 local maxbin=0
    for i,r in ipairs(active) do
        bpms[i]=tm.bpm(r.beat)
        local bin=math.floor(r.sec-active[1].sec+1e-9) maxbin=math.max(maxbin,bin)
        bins[bin]=(bins[bin] or 0)+#r.hit
        if math.abs(r.beat*2-Round(r.beat*2))>1e-6 then off=off+1 end
        if i>1 then
            gaps[#gaps+1]=r.sec-active[i-1].sec
            beatgaps[#beatgaps+1]=r.beat-active[i-1].beat
            local rhythm=Round(r.beat-active[i-1].beat,4) rhythms[rhythm]=(rhythms[rhythm] or 0)+1
        end
    end
    local dense,longest,run=0,0,0
    for b=0,maxbin do if (bins[b] or 0)>=4 then dense=dense+1 run=run+1 else run=0 end longest=math.max(longest,run) end
    local entropy=0 for _,count in pairs(rhythms) do local p=count/math.max(#beatgaps,1) entropy=entropy-p*math.log(p)/math.log(2) end
    local travel,speed={},{ } local repeats,crosspad,wide,cross=0,0,0,0
    for i=2,#singles do
        local a,b=singles[i-1],singles[i] local x,y=a.hit[1],b.hit[1]
        local d=Distance(pos[x],pos[y]) travel[#travel+1]=d speed[#speed+1]=d/math.max(b.sec-a.sec,.025)
        if x==y then repeats=repeats+1 end
        if math.floor((x-1)/4)~=math.floor((y-1)/4) then crosspad=crosspad+1 end
    end
    for _,r in ipairs(active) do
        local far=false for _,x in ipairs(r.hit) do for _,y in ipairs(r.hit) do if Distance(pos[x],pos[y])>=4 then far=true end end end
        if #r.hit>1 and far then wide=wide+1 end
    end
    local function Crossover(a,b,c)
        local i,j,k=(a.hit[1]-1)%4,(b.hit[1]-1)%4,(c.hit[1]-1)%4
        return (i==0 or i==3) and (j==1 or j==2) and (k==0 or k==3) and a.hit[1]~=c.hit[1]
    end
    for i=3,#singles do if Crossover(singles[i-2],singles[i-1],singles[i]) then cross=cross+1 end end
    local changes,stopseconds=0,0
    for i=2,#tm.bpms do if active[1].beat<tm.bpms[i][1] and tm.bpms[i][1]<=active[#active].beat then changes=changes+1 end end
    for _,list in ipairs({tm.stops,tm.delays}) do for _,v in ipairs(list) do
        if active[1].beat<=v[1] and v[1]<=active[#active].beat then stopseconds=stopseconds+v[2] end end end
    local f={duration=duration,notes=notes,nps=notes/duration,
        peak_1s=Peak(active,1,true),peak_4s=Peak(active,4,true),peak_8s=Peak(active,8,true),
        dense_fraction=dense/(maxbin+1),longest_dense=longest,gap_p90=Percentile(gaps,90),gap_max=Max(gaps,0),
        jump_rate=jumps/duration,hold_rate=holds/duration,hold_fraction=holdseconds/duration,
        mine_rate=mines/duration,roll_rate=rolls/duration,lift_rate=lifts/duration,
        offbeat_fraction=off/#active,rhythm_entropy=entropy,interval_p10=Percentile(gaps,10),interval_p50=Percentile(gaps,50),
        bpm_note_median=Percentile(bpms,50),bpm_note_p10=Percentile(bpms,10),bpm_note_p90=Percentile(bpms,90),
        bpm_change_rate=changes/duration,stop_seconds=stopseconds,repeat_rate=repeats/duration,
        cross_pattern_rate=cross/duration,travel_rate=Sum(travel)/duration,travel_speed_p90=Percentile(speed,90),
        cross_pad_rate=crosspad/duration,wide_jump_rate=wide/duration}

    -- Additional features: adjacent transitions and hold-constraint proxies.
    pos=Positions(cols,3) held={}
    local one,two,locked,hj,mineonly=0,0,0,0,0 local distances={}
    local lastsec
    for _,r in ipairs(rows) do
        local nheld=0 for _ in pairs(held) do nheld=nheld+1 end
        if lastsec then if nheld==1 then one=one+r.sec-lastsec elseif nheld>=2 then two=two+r.sec-lastsec end end
        for lane=1,cols do if r.line:sub(lane,lane)=="3" then held[lane]=nil end end
        local fresh={} for _,lane in ipairs(r.hit) do if not held[lane] then fresh[#fresh+1]=lane end end
        if next(held) and #fresh>0 then
            locked=locked+#fresh if #fresh>1 then hj=hj+1 end
            for _,x in ipairs(fresh) do local far=0 for y in pairs(held) do far=math.max(far,Distance(pos[x],pos[y])) end distances[#distances+1]=far end
        end
        for lane=1,cols do local char=r.line:sub(lane,lane) if char=="2" or char=="4" then held[lane]=r.sec end end
        if Has(r.line,"M") and #r.hit==0 then mineonly=mineonly+1 end
        lastsec=r.sec
    end
    travel,speed={},{} repeats,crosspad,cross=0,0,0
    for i=2,#active do
        local a,b=active[i-1],active[i] local dt=b.sec-a.sec
        if #a.hit==1 and #b.hit==1 and dt>0 and dt<=2 then
            local x,y=a.hit[1],b.hit[1] local d=Distance(pos[x],pos[y]) travel[#travel+1]=d speed[#speed+1]=d/dt
            if x==y then repeats=repeats+1 end
            if math.floor((x-1)/4)~=math.floor((y-1)/4) then crosspad=crosspad+1 end
        end
    end
    for i=3,#active do local x,y,z=active[i-2],active[i-1],active[i]
        if #x.hit==1 and #y.hit==1 and #z.hit==1 and z.sec-x.sec<=2 and Crossover(x,y,z) then cross=cross+1 end end
    local rowbins={} for b=0,maxbin do rowbins[b+1]=0 end
    for _,r in ipairs(active) do local b=math.floor(r.sec-active[1].sec+1e-9)+1 rowbins[b]=rowbins[b]+1 end
    local stops,deltas={},{}
    for _,list in ipairs({tm.stops,tm.delays}) do for _,v in ipairs(list) do
        if active[1].beat<=v[1] and v[1]<=active[#active].beat and v[2]>.01 then stops[#stops+1]=v[2] end end end
    for i=2,#bpms do deltas[#deltas+1]=math.abs(math.log(bpms[i])-math.log(bpms[i-1])) end
    local bmin=Percentile(bpms,0) local bmax=Max(bpms)
    local e={row_nps=#active/duration,row_peak1=Peak(active,1,false),row_peak2=Peak(active,2,false),
        row_peak4=Peak(active,4,false),row_peak8=Peak(active,8,false),row_bin75=Percentile(rowbins,75),row_bin90=Percentile(rowbins,90),
        hold_one_fraction=one/duration,hold_two_fraction=two/duration,held_free_hit_rate=locked/duration,held_jump_rate=hj/duration,
        held_distance_mean=#distances>0 and Sum(distances)/#distances or 0,held_distance_p90=Percentile(distances,90),mineonly_rate=mineonly/duration,
        adjacent_travel_rate=Sum(travel)/duration,adjacent_speed_p90=Percentile(speed,90),adjacent_cross_rate=cross/duration,
        adjacent_repeat_rate=repeats/duration,adjacent_side_rate=crosspad/duration,stop_count=#stops,stop_max=Max(stops,0),
        bpm_min=bmin,bpm_max=bmax,bpm_ratio=bmax/bmin,bpm_log_change_sum=Sum(deltas),bpm_log_change_max=Max(deltas,0)}

    -- Claude backup features deliberately count rows, not arrows, and omit L.
    local cr,ca={},{} local cmine=0
    for _,r in ipairs(rows) do
        local hit=Hits(r.line,"124")
        if #hit>0 or Has(r.line,"M") then
            cr[#cr+1]=r
            if #hit>0 then ca[#ca+1]={beat=r.beat,sec=r.sec,hit=hit,line=r.line} end
            if Has(r.line,"M") and #hit==0 then cmine=cmine+1 end
        end
    end
    if #cr<10 or #ca<10 then error("backup fewer than 10 hit rows") end
    local length=math.max(ca[#ca].sec-ca[1].sec,10) local nb=math.floor(length)+1
    local cbins={} for i=1,nb do cbins[i]=0 end
    local cj,ch,cf,bc,bvals=0,0,0,0,{}
    local move,side,xover=0,0,0 local prev,prevside
    local seq={}
    for i,r in ipairs(ca) do
        local bin=math.min(math.floor(r.sec-ca[1].sec),nb-1)+1 cbins[bin]=cbins[bin]+1
        if #r.hit>=2 then cj=cj+1 end ch=ch+#Hits(r.line,"24")
        if math.abs(r.beat*2-Round(r.beat*2))>1e-3 then cf=cf+1 end
        bvals[i]=tm.bpm(r.beat) if i>1 and math.abs(bvals[i]-bvals[i-1])>.5 then bc=bc+1 end
        if #r.hit~=1 then prev=nil else
            local col=r.hit[1] local s=col>4
            if prev then move=move+Distance(pos[prev],pos[col]) end
            if prevside~=nil and s~=prevside then side=side+1 end
            prev,prevside=col,s seq[#seq+1]=r
        end
    end
    for i=3,#seq do if cols==4 and Crossover(seq[i-2],seq[i-1],seq[i]) then xover=xover+1 end end
    local nstops=0
    for _,list in ipairs({tm.stops,tm.delays}) do for _,v in ipairs(list) do
        if ca[1].beat<=v[1] and v[1]<=ca[#ca].beat and v[2]>.01 then nstops=nstops+1 end end end
    table.sort(cbins)
    local cfv={L=length,n=#ca,nps=#ca/length,pk2=Peak(ca,2,false,true),pk4=Peak(ca,4,false,true),pk8=Peak(ca,8,false,true),
        p90=cbins[math.floor(.9*(nb-1))+1],p75=cbins[math.floor(.75*(nb-1))+1],
        jumps=cj/length,holds=ch/length,mines=cmine/length,fine=cf/#ca,
        bmax=Max(bvals),bmin=Percentile(bvals,0),bchg=bc,stops=nstops,move=move/length,side=side/length,xover=xover/length,nodes=#cr}
    for _,values in ipairs({f,e,cfv}) do for _,value in pairs(values) do Number(value) end end
    return {features=f,extra=e,claude=cfv,style=chart.STEPSTYPE}
end

local function ClaudeVector(f,quad)
    local function Log(x) return math.log(math.max(x,1e-3)) end
    local b={Log(f.nps),Log(f.pk2),Log(f.pk4),Log(f.pk8),Log(f.p90+1),Log(f.p75+1)}
    local x={} for i,v in ipairs(b) do x[i]=v end
    for _,v in ipairs({f.jumps,f.holds,f.mines,f.fine,Log(f.bmax),Log(f.bmin),math.min(f.bchg,30)/10,
        math.min(f.stops,30)/10,f.move,f.side,f.xover,Log(f.L)}) do x[#x+1]=v end
    if quad then for _,v in ipairs({b[1]^2,b[2]^2,b[1]*b[2],f.fine*b[1]}) do x[#x+1]=v end end
    return x
end
local function Regression(x,m)
    if #x~=#m.coefficients then error("model dimension mismatch") end
    local value=m.intercept
    for i,v in ipairs(x) do value=value+(v-m.mean[i])/m.scale[i]*m.coefficients[i] end
    return Number(value)
end
function N.Estimate(row,models)
    if models.version~=N.version or models.parser_version~=N.parser then error("model/parser version mismatch") end
    local mm=models.models[row.style] if not mm then error("SP/DP only") end
    local m=mm.bounded_full local raw,bounded={},{} local limit
    for i,name in ipairs(m.names) do
        local v=row.features[name] or row.extra[name]
        if v==nil then error("missing feature "..name) end raw[i]=v
        bounded[i]=math.max(m.lower[i],math.min(m.upper[i],v))
        if name=="duration" then limit=m.upper[i] end
    end
    local function Transform(values)
        local x={} for i,v in ipairs(values) do x[i]=v end
        for _,v in ipairs(values) do x[#x+1]=math.log(1+v) end
        for _,v in ipairs(values) do x[#x+1]=math.sqrt(v) end return x
    end
    local main=Regression(Transform(bounded),m)
    local full=Regression(ClaudeVector(row.claude,false),mm.claude_full)
    local quad=Regression(ClaudeVector(row.claude,true),mm.claude_quad)
    local ood=false
    for i,v in ipairs(Transform(raw)) do if math.abs((v-m.mean[i])/m.scale[i])>6 then ood=true end end
    local long=row.features.duration>limit local sorted={main,full,quad} table.sort(sorted)
    local spread=sorted[3]-sorted[1] local guard=ood and spread>2 and not long
    local value=guard and sorted[2] or main local nearest=math.min(sorted[2]-sorted[1],sorted[3]-sorted[2])
    local reasons={}
    if value>=19.5 then reasons[#reasons+1]="20付近以上は教師不足" end
    if value<.5 then reasons[#reasons+1]="学習下限より低い" end
    if ood and nearest>1.5 then reasons[#reasons+1]="学習範囲外で方式が一致しない" end
    if spread>5 and nearest>.75 then reasons[#reasons+1]="方式差が大きい" end
    if long and math.min(math.abs(main-full),math.abs(main-quad))>3 then reasons[#reasons+1]="長曲の持久負荷は要確認" end
    return {value=value,level=N.RoundLevel(value),automatic=#reasons==0,reasons=reasons,
        guarded=guard,out_of_distribution=ood,predictions={bounded=main,backup=full,quadratic=quad},spread=spread,version=N.version}
end
N.NoteRows=NoteRows
N.Timing=Timing
N.Percentile=Percentile
return N
