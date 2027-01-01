-- Staging only. Engine-independent incremental preparation and two-slot storage.
-- Dependencies: core/model, selected file list, read/write callbacks. No Python.
local C={}
local FIRST_CHECKPOINT=250
local diffs={beginner=0,easy=1,basic=1,medium=2,difficult=2,hard=3,expert=3,challenge=4}
local function Finite(v) return type(v)=="number" and v==v and math.abs(v)<math.huge end
local function Escape(s)
    return (s:gsub("([^%w%-%._/ ])",function(ch) return string.format("%%%02X",ch:byte()) end))
end
local function Unescape(s)
    if s:gsub("%%[%x][%x]",""):find("%%") then error("invalid escape") end
    return (s:gsub("%%(%x%x)",function(h) return string.char(tonumber(h,16)) end))
end
local function Split(s)
    local out={} for v in (s.."\t"):gmatch("(.-)\t") do out[#out+1]=v end return out
end
function C.Signature(raw,checkpoint)
    -- Non-cryptographic content fingerprint, not filesystem date/size alone.
    raw=raw:gsub("\r\n","\n")
    local a,b,h=1,0,0
    for i=1,#raw do
        if checkpoint and i%4096==0 then checkpoint() end
        local x=raw:byte(i) a=(a+x)%65521 b=(b+a)%65521 h=(h*65599+x)%4294967296
    end
    return tostring(#raw)..":"..string.format("%.0f:%.0f",b*65536+a,h)
end
local function Encode(files,checkpoint)
    local paths={} for p in pairs(files) do paths[#paths+1]=p end table.sort(paths)
    local lines={}
    for index,path in ipairs(paths) do
        if checkpoint and index%16==0 then checkpoint() end
        local f=files[path]
        lines[#lines+1]=table.concat({"F",Escape(path),Escape(f.signature),Escape(f.error or "")},"\t")
        local keys={} for key in pairs(f.charts) do keys[#keys+1]=key end table.sort(keys)
        for _,key in ipairs(keys) do
            local r=f.charts[key]
            lines[#lines+1]=table.concat({"C",Escape(key),string.format("%.17g",r.value),tostring(r.level),
                r.automatic and "1" or "0",Escape(table.concat(r.reasons or {}," / "))},"\t")
        end
    end
    return table.concat(lines,"\n").."\n"
end
local function Decode(body)
    local files,current={},nil
    for line in body:gmatch("([^\n]+)\n") do
        local t=Split(line)
        if t[1]=="F" and #t==4 then
            local path=Unescape(t[2]) if files[path] then error("duplicate file") end
            current={signature=Unescape(t[3]),error=Unescape(t[4]),charts={}} files[path]=current
        elseif t[1]=="C" and #t==6 and current then
            local key=Unescape(t[2]) local value,level=tonumber(t[3]),tonumber(t[4])
            if current.charts[key] or not Finite(value) or not Finite(level) or level%1~=0 or level<1 or level>20
                or (t[5]~="0" and t[5]~="1") then error("invalid chart record") end
            current.charts[key]={value=value,level=level,automatic=t[5]=="1",reasons={Unescape(t[6])}}
        else error("invalid record") end
    end
    return files
end
function C.New(core,model,modelStamp,storage)
    assert(type(modelStamp)=="string" and modelStamp~="")
    -- Final integer rounding is policy, not a learned-model/parser change.
    -- Never reuse integer results produced under a different rounding rule.
    local tag=Escape(core.version.."|native-review-v2").."\t"..Escape(core.parser).."\t"..Escape(modelStamp.."|rounding="..(core.rounding or "nearest-v1"))
    local self={files={},previous={},generation=0,slot=0,completed=0,reused=0,relocated=0,
        calculated=0,saves=0,errors={},ready=false}
    local candidates={}
    for slot=1,2 do
        local readOK,text=pcall(storage.read,slot)
        if not readOK then text=nil end
        if type(text)=="string" then
            local header,body=text:match("^([^\n]+)\n(.*)$")
            local gen,sig,found=(header or ""):match("^LCN1\t(%d+)\t([^\t]+)\t(.*)$")
            if gen and Finite(tonumber(gen)) and tonumber(gen)>0 and found==tag then
                candidates[#candidates+1]={body=body,signature=sig,generation=tonumber(gen),slot=slot}
            end
        end
    end
    table.sort(candidates,function(a,b)
        if a.generation==b.generation then return a.slot<b.slot end
        return a.generation>b.generation
    end)
    -- Verify newest first. The old full-library slot remains a recovery copy,
    -- but does not need decoding on every target-only warm preparation.
    for _,candidate in ipairs(candidates) do
        if candidate.signature==C.Signature(candidate.body) then
            local ok,files=pcall(Decode,candidate.body)
            if ok then
                self.previous=files self.generation=candidate.generation self.slot=candidate.slot
                break
            end
        end
    end
    function self:Save(checkpoint,partial)
        local files=self.files
        if partial then
            -- Retain unverified old candidates across interruptions. They are
            -- never usable until this run reads and verifies the current source.
            files={}
            for path,record in pairs(self.previous) do files[path]=record end
            for path,record in pairs(self.files) do files[path]=record end
        end
        local body=Encode(files,checkpoint) local slot=self.slot%2+1 local gen=self.generation+1
        local text="LCN1\t"..gen.."\t"..C.Signature(body,checkpoint).."\t"..tag.."\n"..body
        local ok,result=pcall(storage.write,slot,text)
        local readOK,written=pcall(storage.read,slot)
        if not ok or result~=true or not readOK or written~=text then
            self.errors[#self.errors+1]="cache save failed" return false
        end
        self.slot=slot self.generation=gen self.saves=self.saves+1 self.dirty=false return true
    end
    function self:Start(paths,read)
        assert(not self.worker,"already started") self.total=#paths
        self.worker=coroutine.create(function()
            local function Pause() coroutine.yield() end
            local function Identity(path,signature)
                return (path:match("%.([^%.]+)$") or ""):lower().."\t"..signature
            end
            local byContent={}
            for path,record in pairs(self.previous) do
                byContent[Identity(path,record.signature)]=record
                Pause()
            end
            local timingByPath
            local function timingFor(path,style,diff)
                if not timingByPath then
                    timingByPath={}
                    for _,song in ipairs(SONGMAN:GetAllSongs()) do
                        local dir=song:GetSongDir():gsub("^/+",""):lower()
                        timingByPath[dir]=song
                    end
                end
                local key=path:gsub("^/+",""):lower()
                local song=timingByPath[key:match("^.*/")]
                if not song then error("legacy directory missing") end
                local found
                for _,st in ipairs(song:GetAllSteps()) do
                    local typ=tostring(st:GetStepsType()):gsub("^StepsType_",""):lower():gsub("_","-")
                    local difficulty=tostring(st:GetDifficulty()):gsub("^Difficulty_",""):lower()
                    if typ==style and diffs[difficulty]==diff and not st:IsAutogen()
                        and st:GetFilename():gsub("^/+",""):lower()==key then
                        if found then error("ambiguous legacy steps") end
                        found=st
                    end
                end
                if found then return found end
                error("legacy source mismatch")
            end
            local nextCheckpoint=FIRST_CHECKPOINT
            local partialSaved=false
            for _,path in ipairs(paths) do
                local readOK,raw=pcall(read,path) local record
                if not readOK then raw=nil end
                if type(raw)~="string" then
                    record={signature="unreadable",error="source unreadable",charts={}} self.dirty=true
                else
                    local signature=C.Signature(raw,Pause)
                    local supported=type(ProductVersion)=="function" and tostring(ProductVersion()):match("^0%.5") and SONGMAN~=nil
                    local legacy=supported and path:lower():match("%.sm$") and raw:match("#[Bb][Pp][Mm][Ss]%s*:[^;]-=%s*%-")
                    if legacy then signature=signature..":warp-review-v1:"..tostring(ProductVersion()) end
                    local old=self.previous[path]
                    local samePath=old and old.signature==signature
                    if not samePath then old=byContent[Identity(path,signature)] end
                    if legacy and old and old.error and old.error~="" then old=nil end
                    if old then
                        record=old self.reused=self.reused+1
                        if not samePath then self.relocated=self.relocated+1 self.dirty=true end
                    else
                        record={signature=signature,charts={}} self.calculated=self.calculated+1
                        self.dirty=true
                        local ok,song,charts=pcall(core.Parse,raw,path:match("%.([^%.]+)$") or "")
                        if not ok then record.error=tostring(song)
                        else
                            local duplicates={}
                            for _,chart in ipairs(charts) do
                                local style=chart.STEPSTYPE local diff=diffs[(chart.DIFFICULTY or ""):lower()]
                                if (style=="dance-single" or style=="dance-double") and diff and not(style=="dance-double" and diff==0) then
                                    local key=style..":"..diff
                                    if duplicates[key] then record.charts[key]=nil
                                    else
                                        duplicates[key]=true
                                        -- Resume catches errors; no pcall across coroutine yields in Lua 5.1.
                                        local job=coroutine.create(function()
                                            local timing=legacy and timingFor(path,style,diff) or nil
                                            local result=core.Estimate(core.Extract(song,chart,function() coroutine.yield() end,timing),model)
                                            if legacy then
                                                result.automatic=false
                                                table.insert(result.reasons,"legacy warp: review")
                                            end
                                            return result
                                        end)
                                        local success,result
                                        repeat
                                            success,result=coroutine.resume(job)
                                            if success and coroutine.status(job)~="dead" then coroutine.yield() end
                                        until not success or coroutine.status(job)=="dead"
                                        -- Keep strict parsing first. Never synthesize missing notes.
                                        if not success and supported and not legacy then
                                            local reason=tostring(result):match("([^:]+)$") or ""
                                            reason=reason:gsub("^%s+","")
                                            if reason=="duplicate hold" or reason=="orphan hold tail"
                                                or reason=="missing hold tail" or reason=="DWI missing syntax tail" then
                                                local retry=coroutine.create(function()
                                                    local st=timingFor(path,style,diff)
                                                    local row=core.Extract(song,chart,Pause,st)
                                                    local value=core.Estimate(row,model)
                                                    value.automatic=false
                                                    table.insert(value.reasons,"native review: "..reason)
                                                    return value
                                                end)
                                                repeat
                                                    success,result=coroutine.resume(retry)
                                                    if success and coroutine.status(retry)~="dead" then Pause() end
                                                until not success or coroutine.status(retry)=="dead"
                                                if not success then result=reason.." / "..tostring(result) end
                                            end
                                        end
                                        if success then record.charts[key]=result
                                        else record.error=(record.error or "").." "..tostring(result) end
                                    end
                                end
                                coroutine.yield()
                            end
                        end
                    end
                end
                self.files[path]=record self.completed=self.completed+1
                -- Geometric checkpoints keep total serialization small even
                -- for thousands of new sources; always finalize with pruning.
                if self.calculated>=nextCheckpoint then
                    if self.dirty then self:Save(Pause,true) partialSaved=true end
                    nextCheckpoint=nextCheckpoint*2
                end
                coroutine.yield()
            end
            local previousCount=0 for _ in pairs(self.previous) do previousCount=previousCount+1 end
            if self.dirty or partialSaved or previousCount~=#paths or self.generation==0 then self:Save(Pause) end
            self.ready=true
        end)
    end
    function self:Tick()
        if not self.worker or coroutine.status(self.worker)=="dead" then return self.ready end
        local ok,err=coroutine.resume(self.worker)
        if not ok then self.errors[#self.errors+1]=tostring(err) self.failed=true end
        return self.ready
    end
    function self:Lookup(path,style,diff)
        local record=self.files[path]
        return record and record.charts[style..":"..diff] or nil
    end
    return self
end
return C
