-- PASELI usage is separate from the engine's native coin insertion history.
DDRBookkeeping={}
local B=DDRBookkeeping
B.known={}
B.cache={}
B.nativeColumns={}
function B.BindNativeColumn(actor)
    for _,a in ipairs(B.nativeColumns)do if a==actor then return end end
    B.nativeColumns[#B.nativeColumns+1]=actor
end
local function path(file)return "Save/UserPrefs/"..THEME:GetThemeDisplayName().."/"..file end
function B.ReadFile(file)
    if B.cache[file]~=nil then return B.cache[file]end
    local p=path(file)
    if not B.known[file] and not FILEMAN:DoesFileExist(p) then return nil end
    local f=RageFileUtil:CreateRageFile();local text
    if f:Open(p,1) then text=f:Read();f:Close() end
    f:destroy();return text
end
function B.WriteFile(file,text)
    local f=RageFileUtil:CreateRageFile();local ok=false
    if f:Open(path(file),2) then
        local count=f:Write(text)
        f:Flush()
        local error=f:GetError()
        ok=count==#text and (error==nil or error=="")
        f:Close()
    end
    f:destroy()
    if not ok then return false end
    B.known[file]=true;B.cache[file]=nil
    local read=B.ReadFile(file)
    if read~=nil and read~=text then
        Trace("[Bookkeeping] write verification failed "..file);return false
    end
    -- Some OutFox builds retain a negative directory entry until the next frame.
    -- The native safe write and Flush above verify every byte without relying on
    -- that lookup. Keep the committed value in memory for the current session.
    B.cache[file]=text
    return true
end

function B.Stamp()
    return string.format("%04d-%02d-%02d %02d:%02d:%02d",Year(),MonthOfYear()+1,DayOfMonth(),Hour(),Minute(),Second())
end
function B.Day(stamp)
    local y,m,d=tostring(stamp):match("^(%d%d%d%d)%-(%d%d)%-(%d%d)")
    if not y then return nil end
    return LeagueDayNumber(tonumber(y),tonumber(m),tonumber(d))
end
function B.Load()
    local raw=B.ReadFile("PaseliUsage.tsv")
    if not raw then
        raw="DDRA3_USAGE_V1\t"..B.Stamp().."\n"
        if not B.WriteFile("PaseliUsage.tsv",raw) then return nil,"cannot initialize usage history" end
    end
    local started=raw:match("^DDRA3_USAGE_V1\t([^\n]+)\n")
    if not started then return nil,"invalid usage history header" end
    local data={raw=raw,started=started,entries={},ids={}}
    for line in raw:gmatch("[^\n]+") do
        if not line:match("^DDRA3_USAGE_V1") then
            local id,stamp,amount=line:match("^([^\t]+)\t([^\t]+)\t(%d+)$")
            if not id or not B.Day(stamp) or data.ids[id] then return nil,"invalid usage history record" end
            data.ids[id]=true;data.entries[#data.entries+1]={id=id,stamp=stamp,amount=tonumber(amount)}
        end
    end
    return data
end
function B.Record(transaction)
    local data,why=B.Load();if not data then Trace("[Bookkeeping] "..tostring(why));return false end
    if data.ids[transaction.id] then return true end
    return B.WriteFile("PaseliUsage.tsv",data.raw..transaction.id.."\t"..transaction.stamp.."\t"..transaction.amount.."\n")
end
-- Journal persistence must not depend on engine globals or another module's local helpers.
local function encodeJournalValue(value,seen)
    local kind=type(value)
    if kind=="nil"then return "nil"end
    if kind=="string"then return string.format("%q",value)end
    if kind=="boolean"then return value and "true"or"false"end
    if kind=="number"then
        assert(value==value and math.abs(value)<math.huge,"non-finite journal value")
        return string.format("%.17g",value)
    end
    assert(kind=="table"and not seen[value],"unsupported journal value")
    seen[value]=true
    local parts={"{"}
    for key,item in pairs(value)do
        local keyType=type(key)
        assert(keyType=="string"or keyType=="number"or keyType=="boolean","unsupported journal key")
        parts[#parts+1]="["..encodeJournalValue(key,seen).."]="..encodeJournalValue(item,seen)..","
    end
    parts[#parts+1]="}";seen[value]=nil
    return table.concat(parts)
end
function B.Prepare(prepared,spend)
    if B.ReadFile("PaseliUsagePending.lua") and B.ReadFile("PaseliUsagePending.lua")~="" then return nil end
    local data=B.Load();if not data then return nil end
    local amount=0;for _,value in pairs(spend)do amount=amount+value end
    if amount<=0 then return nil end
    local stamp=B.Stamp()
    local id=stamp:gsub("[^%d]","").."-"..tostring(#data.entries+1)
    local transaction={id=id,stamp=stamp,amount=amount,wallets={}}
    for _,v in ipairs(prepared)do transaction.wallets[#transaction.wallets+1]={id=v.id,old=v.old,next=v.next} end
    local encoded,raw=pcall(encodeJournalValue,transaction,{})
    if not encoded then Trace("[Bookkeeping] cannot encode journal: "..tostring(raw));return nil end
    raw="return "..raw
    if not B.WriteFile("PaseliUsagePending.lua",raw) then return nil end
    return transaction
end
function B.Abort()return B.WriteFile("PaseliUsagePending.lua","")end
function B.Commit(transaction)
    if not transaction or not B.Record(transaction)then return false end
    -- A committed journal is safe to replay: transaction IDs suppress duplicates.
    if not B.Abort()then Trace("[Bookkeeping] committed journal will be recovered at next load")end
    Trace("[Bookkeeping] committed "..transaction.id.." points="..transaction.amount)
    return true
end
function B.Recover()
    local raw=B.ReadFile("PaseliUsagePending.lua")
    if not raw or raw=="" then return true end
    local fn=(loadstring or load)(raw)
    if not fn then Trace("[Bookkeeping] invalid journal; keeping it for recovery");return false end
    if setfenv then setfenv(fn,{}) end
    local ok,transaction=pcall(fn)
    if not ok or type(transaction)~="table" or type(transaction.wallets)~="table" or type(transaction.id)~="string" or type(transaction.stamp)~="string" or type(transaction.amount)~="number" then return false end
    for _,v in ipairs(transaction.wallets)do if type(v.id)~="string"or type(v.next)~="table"then return false end end
    local data=B.Load();if not data then return false end
    local allNew=true
    for _,v in ipairs(transaction.wallets)do
        local d=LoadDDRProfileDataByProfileID(v.id)
        local a=d and d.Paseli
        if not a or a.Balance~=v.next.Balance or a.Auto~=v.next.Auto or a.AutoAmount~=v.next.AutoAmount then allNew=false end
    end
    if data.ids[transaction.id]or allNew then return B.Commit(transaction)end
    for _,v in ipairs(transaction.wallets)do
        local d=LoadDDRProfileDataByProfileID(v.id)
        if not d then return false end
        d.Paseli=v.old
        if not SaveDDRProfileDataByProfileID(v.id,d)then return false end
    end
    Trace("[Bookkeeping] rolled back incomplete payment "..transaction.id)
    return B.Abort()
end
function B.Amount(entries,first,last,hour,weekday)
    local amount=0
    for _,e in ipairs(entries)do
        local day=B.Day(e.stamp)
        local h=tonumber(e.stamp:sub(12,13))
        if day and day>=first and day<last and (hour==nil or h==hour)and(weekday==nil or (day+4)%7==weekday)then amount=amount+e.amount end
    end
    return amount
end
function B.WeekBounds(today,hour,offset)
    -- Native Bookkeeper: GetNextSunday(now), GetYesterday, then [end-7d,end).
    -- Date keys retain the current hour; match that behavior rather than ISO weeks.
    local ending=(today+6-(today+4)%7-offset*7)*24+hour
    return ending-7*24,ending
end
function B.HourAmount(entries,first,last)
    local amount=0
    for _,e in ipairs(entries)do
        local day=B.Day(e.stamp);local hour=tonumber(e.stamp:sub(12,13))
        if day and hour then local key=day*24+hour;if key>=first and key<last then amount=amount+e.amount end end
    end
    return amount
end
function B.Rows(data,view,count)
    local today=LeagueDayNumber(Year(),MonthOfYear()+1,DayOfMonth())
    local rows={}
    if view=="weekday" then
        for i,label in ipairs({"SUN","MON","TUE","WED","THU","FRI","SAT"})do rows[#rows+1]={label,B.Amount(data.entries,-math.huge,math.huge,nil,i-1)}end
    elseif view=="hour" then
        for h=0,23 do rows[#rows+1]={string.format("%02d:00",h),B.Amount(data.entries,-math.huge,math.huge,h)}end
    elseif view=="weeks" then
        for i=0,(count or 52)-1 do
            local first,last=B.WeekBounds(today,Hour(),i)
            rows[#rows+1]={DDROperator.Text("Week").." -"..i,B.HourAmount(data.entries,first,last)}
        end
    else
        for i=0,(count or 7)-1 do rows[#rows+1]={DDROperator.Text("Day").." -"..i,B.Amount(data.entries,today-i,today-i+1)}end
    end
    return rows
end
-- Shared engine/local date boundaries; never modify Coins.xml.
-- Recovery runs after all Theme scripts have loaded, in SystemLayer.
