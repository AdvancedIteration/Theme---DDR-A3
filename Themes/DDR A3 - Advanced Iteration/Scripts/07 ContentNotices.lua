-- Offline content announcements. No filesystem watcher or external helper is needed.
-- The engine's loaded library is compared with a persistent, append-only inventory.
ContentNotices = {}
local N = ContentNotices
local FILE = 'Save/DDRContentNotices.lua'
-- Preserve the three most recent library topics. Seasonal notices share the
-- four-page login limit but never enter the append-only library inventory.
local MAX_LOGIN_PAGES = 4
local db, songs, courses
local function call(object, method, fallback, ...)
    if not object or type(object[method]) ~= 'function' then return fallback end
    local ok, value = pcall(object[method], object, ...)
    if ok and value ~= nil then return value end
    return fallback
end
local function log(s) if Trace then Trace('[ContentNotice] '..s) end end
local function key(s) return tostring(s or ''):gsub('\\','/'):gsub('/+','/'):lower() end
function N.SongKey(song)
    local dir = key(call(song,'GetSongDir',''))
    return dir:match('([^/]+/[^/]+)/?$') or dir
end
function N.CourseKey(course)
    local path = key(call(course,'GetCourseDir',''))
    local tail = path:match('courses/(.+)')
    if tail and tail:match('%.crs$') then return tail end
    return key(call(course,'GetGroupName','')..'/'..call(course,'GetDisplayFullTitle',''))
end
local function realStep(s)
    local kind = call(s,'GetStepsType','')
    return not call(s,'IsAutogen',false) and call(s,'GetDifficulty','') ~= 'Difficulty_Edit'
        and (kind == 'StepsType_Dance_Single' or kind == 'StepsType_Dance_Double')
end
local function slot(s) return call(s,'GetStepsType','')..'|'..call(s,'GetDifficulty','') end
function N.Meter(step, song)
    if type(LevelConvertMeter)=='function' then
        local ok, meter = pcall(LevelConvertMeter, step, song)
        if ok and tonumber(meter) then return tonumber(meter) end
    end
    return tonumber(call(step,'GetMeter',0)) or 0
end
-- Always prefer SP, including when the current play style is DP.
function N.SongLevel(song)
    local sp, dp = 0, 0
    for _, s in ipairs(call(song,'GetAllSteps',{})) do
        if realStep(s) then
            local value = N.Meter(s,song)
            if call(s,'GetStepsType','')=='StepsType_Dance_Single' then sp=math.max(sp,value)
            else dp=math.max(dp,value) end
        end
    end
    return sp>0 and sp or dp
end
local function serial(v)
    if type(v)=='table' then
        local out={'{'}
        for k,x in pairs(v) do out[#out+1]='['..serial(k)..']='..serial(x)..',' end
        out[#out+1]='}' return table.concat(out)
    end
    if type(v)=='string' then return string.format('%q',v) end
    if type(v)=='number' or type(v)=='boolean' then return tostring(v) end
    return 'nil'
end
local function fresh()
    return {schema=1,seq=0,groups={},songs={},courseGroups={},courses={},topics={},read={}}
end
local function loadInventory()
    if db then return end
    db=fresh()
    local f=RageFileUtil:CreateRageFile()
    if f:Open(FILE,1) then
        local raw=f:Read() or '' f:Close()
        local fn
        if type(loadstring)=='function' then fn=loadstring(raw) if fn and type(setfenv)=='function' then setfenv(fn,{}) end
        else fn=load(raw,'ContentNotices','t',{}) end
        if fn then local ok,value=pcall(fn)
            if ok and type(value)=='table' and value.schema==1 then db=value end
        end
    end
    f:destroy()
end
local function save()
    local f=RageFileUtil:CreateRageFile()
    local ok=f:Open(FILE,2)
    if ok then f:Write('return '..serial(db)..'\n') f:Close() end
    f:destroy()
    if not ok then log('inventory save failed; changes will be retried') end
    return ok
end
local function ordered(model)
    local list={}
    for kind,t in pairs(db.topics) do
        if kind~='dan' or model=='Gold' then list[#list+1]=t end
    end
    table.sort(list,function(a,b) if a.rev~=b.rev then return a.rev>b.rev end return a.kind<b.kind end)
    return list
end
-- A topic merges only while it is among the latest three visible topics.
function N.Add(kind, items)
    if #items==0 then return end
    local current=ordered(type(GetCurrentModel)=='function' and GetCurrentModel() or 'Gold')
    local merge=false
    for i=1,math.min(3,#current) do if current[i].kind==kind then merge=true end end
    local topic=merge and db.topics[kind] or nil
    topic=topic or {kind=kind,items={}}
    local total=topic.total or #topic.items
    local existing={}
    for _,item in ipairs(topic.items) do existing[item.id]=item end
    for _,item in ipairs(items) do
        local old=existing[item.id]
        if not old then total=total+1 end
        if old and item.slots then
            local slots={} for _,s in ipairs(old.slots or {}) do slots[s]=true end
            for _,s in ipairs(item.slots) do slots[s]=true end
            item.slots={} for s in pairs(slots) do item.slots[#item.slots+1]=s end table.sort(item.slots)
        end
        existing[item.id]=item
    end
    topic.items={}
    for _,item in pairs(existing) do topic.items[#topic.items+1]=item end
    table.sort(topic.items,function(a,b) return a.id<b.id end)
    -- Bounded display history, independent from the complete detection inventory.
    while #topic.items>200 do table.remove(topic.items,1) end
    topic.total=total
    db.seq=db.seq+1 topic.rev=db.seq db.topics[kind]=topic
end
local function inventory()
    local snap={groups={},songs={},courseGroups={},courses={}}
    songs,courses={},{}
    for _,song in ipairs(SONGMAN:GetAllSongs() or {}) do
        local id=N.SongKey(song)
        local group=call(song,'GetGroupName','')
        local slots={}
        for _,s in ipairs(call(song,'GetAllSteps',{})) do if realStep(s) then slots[slot(s)]=true end end
        if next(slots) then
            songs[id]=song snap.groups[key(group)]=true
            snap.songs[id]={group=group,slots=slots}
        end
    end
    for _,course in ipairs(SONGMAN:GetAllCourses(false) or {}) do
        if not call(course,'IsAutogen',false) then
            local id=N.CourseKey(course)
            local group=call(course,'GetGroupName','')
            courses[id]=course snap.courseGroups[key(group)]=true
            snap.courses[id]={group=group,dan=type(IsDanCourseObject)=='function' and IsDanCourseObject(course) or false}
        end
    end
    return snap
end
function N.Scan()
    loadInventory()
    local snap=inventory()
    if not next(snap.songs) then log('empty song library; inventory preserved') return end
    if not db.initialized then
        db.groups,db.songs,db.courseGroups,db.courses=snap.groups,snap.songs,snap.courseGroups,snap.courses
        db.initialized=true
        -- Optional one-time test baseline. Only the dedicated fixture paths are changed.
        local ok,seed=pcall(dofile,THEME:GetCurrentThemeDirectory()..'Data/ContentNoticeTests.lua')
        if ok and type(seed)=='table' then
            for _,id in ipairs(seed.newSongs or {}) do db.songs[key(id)]=nil end
            for id,slots in pairs(seed.newSteps or {}) do
                local old=db.songs[key(id)]
                if old then for _,s in ipairs(slots) do old.slots[s]=nil end end
            end
            for _,id in ipairs(seed.newCourses or {}) do db.courses[key(id)]=nil end
            db.testSeed=seed.id log('one-time fixture baseline '..tostring(seed.id))
            snap=inventory()
        else save() log('initial baseline established without announcements') return end
    end
    local additions={music={},charts={},folder={},course={},dan={}}
    local newGroups={}
    for group in pairs(snap.groups) do
        if not db.groups[group] then newGroups[group]=true
            additions.folder[#additions.folder+1]={id='songs/'..group,group=group,source='songs'}
        end
    end
    local newCourseGroups={}
    for group in pairs(snap.courseGroups) do
        if not db.courseGroups[group] then newCourseGroups[group]=true end
    end
    local courseFolders={}
    for id,entry in pairs(snap.courses) do
        if not db.courses[id] then
            local kind=entry.dan and 'dan' or 'course'
            if newCourseGroups[key(entry.group)] and not entry.dan then
                courseFolders[key(entry.group)]=true
            else additions[kind][#additions[kind]+1]={id=id,source='course'} end
        end
    end
    for group in pairs(courseFolders) do additions.folder[#additions.folder+1]={id='courses/'..group,group=group,source='courses'} end
    for id,entry in pairs(snap.songs) do
        local old=db.songs[id]
        if not newGroups[key(entry.group)] then
            if not old then additions.music[#additions.music+1]={id=id,source='song'}
            else
                local added={}
                for s in pairs(entry.slots) do if not old.slots[s] then added[#added+1]=s end end
                if #added>0 then table.sort(added) additions.charts[#additions.charts+1]={id=id,source='song',slots=added} end
            end
        end
    end
    local changed=false
    -- Explicit order makes simultaneous changes deterministic; timestamps use detection batches.
    for _,kind in ipairs({'dan','folder','course','charts','music'}) do
        if #additions[kind]>0 then N.Add(kind,additions[kind]) changed=true end
    end
    for group in pairs(snap.groups) do db.groups[group]=true end
    for id,entry in pairs(snap.songs) do
        local old=db.songs[id]
        if not old then db.songs[id]=entry changed=true
        else for s in pairs(entry.slots) do if not old.slots[s] then old.slots[s]=true changed=true end end end
    end
    for group in pairs(snap.courseGroups) do db.courseGroups[group]=true end
    for id,entry in pairs(snap.courses) do if not db.courses[id] then db.courses[id]=entry changed=true end end
    if changed or db.testSeed and not db.seedSaved then db.seedSaved=true save() end
    log('scan complete seq='..db.seq)
end
function N.DisplayGroup(group, course)
    if course and type(CourseGroupDisplayName)=='function' then return CourseGroupDisplayName(group) end
    local name=type(SongAttributes)=='table' and SongAttributes.GetGroupName(group) or group
    return DDRGroupLabel(name)
end
local function resolved(item)
    if item.source=='song' then
        local song=songs[item.id] if not song then return nil end
        local out={id=item.id,title=call(song,'GetDisplayMainTitle',call(song,'GetMainTitle','')),artist=call(song,'GetDisplayArtist',''),
            group=N.DisplayGroup(call(song,'GetGroupName','')),image=type(GetJacketPath)=='function' and GetJacketPath(song) or '',level=N.SongLevel(song),steps={}}
        local wanted={} for _,s in ipairs(item.slots or {}) do wanted[s]=true end
        for _,s in ipairs(call(song,'GetAllSteps',{})) do
            if realStep(s) and wanted[slot(s)] then
                out.steps[#out.steps+1]={style=call(s,'GetStepsType',''),difficulty=call(s,'GetDifficulty',''),level=N.Meter(s,song)}
            end
        end
        table.sort(out.steps,function(a,b) if a.style~=b.style then return a.style<b.style end return a.difficulty<b.difficulty end)
        return out
    elseif item.source=='course' then
        local c=courses[item.id] if not c then return nil end
        return {id=item.id,title=call(c,'GetDisplayFullTitle',''),image=call(c,'GetBannerPath','')}
    else
        local count,group=0,item.group
        if item.source=='songs' then
            for _,song in pairs(songs) do if key(call(song,'GetGroupName',''))==item.group then count=count+1 group=call(song,'GetGroupName','') end end
        else
            for _,c in pairs(courses) do if key(call(c,'GetGroupName',''))==item.group then count=count+1 group=call(c,'GetGroupName','') end end
        end
        if count==0 then return nil end
        local image=item.source=='songs' and call(SONGMAN,'GetSongGroupBannerPath','',group) or call(SONGMAN,'GetCourseGroupBannerPath','',group)
        return {id=item.id,title=N.DisplayGroup(group,item.source=='courses'),image=image,count=count,courseFolder=item.source=='courses'}
    end
end
-- Local folder IDs can be reused after deletion. Only the profile GUID identifies
-- the owner of a read receipt; legacy folder-ID receipts cannot be safely migrated.
local function readKey(profileId)
    if not PROFILEMAN then return tostring(profileId) end -- isolated Lua tests
    for i=0,call(PROFILEMAN,'GetNumLocalProfiles',0)-1 do
        if tostring(call(PROFILEMAN,'GetLocalProfileIDFromIndex','',i))==tostring(profileId) then
            local profile=call(PROFILEMAN,'GetLocalProfileFromIndex',nil,i)
            local guid=tostring(call(profile,'GetGUID',''))
            if guid~='' then return 'guid:'..guid end
            break
        end
    end
    -- An unavailable profile must never inherit receipts from a recycled folder.
    return nil
end
local function appendEvents(unseen,read,pn)
    if not EVENT_SORT_ENABLE or type(EventNoticeList)~='function' then return end
    -- The catalog is evaluated at login, so expired, disabled and empty
    -- events never become a backlog. Leave overflow unread for the next login.
    local ok,events=pcall(EventNoticeList,pn)
    if not ok then log('event lookup failed: '..tostring(events)) return end
    if type(events)~='table' then return end
    for _,event in ipairs(events) do
        if #unseen>=MAX_LOGIN_PAGES then break end
        local receipt='event:'..event.id
        if read[receipt]~=event.key then
            unseen[#unseen+1]={kind='event',receipt=receipt,rev=event.key,items={event}}
        end
    end
end
function N.Pages(profileId,pn)
    if not db or not songs then N.Scan() end
    local pages={}
    local owner=readKey(profileId)
    local read=owner and db.read[owner] or {}
    local model=type(GetCurrentModel)=='function' and GetCurrentModel() or 'Gold'
    for _,topic in ipairs(ordered(model)) do
        -- Latest three eligible topics, regardless of whether an older one remains unread.
        if #pages==3 then break end
        local page={kind=topic.kind,rev=topic.rev,items={},level=0,total=topic.total or #topic.items}
        for _,item in ipairs(topic.items) do local r=resolved(item)
            if r then page.items[#page.items+1]=r page.level=math.max(page.level,r.level or 0) end
        end
        if #page.items>0 then pages[#pages+1]=page end
    end
    local unseen={}
    for _,page in ipairs(pages) do if read[page.kind]~=page.rev then unseen[#unseen+1]=page end end
    if owner then appendEvents(unseen,read,pn) end
    return unseen
end
function N.Consume(profileId,page)
    local owner=readKey(profileId)
    if not owner then return end
    db.read[owner]=db.read[owner] or {}
    -- One receipt per event ID and owner, with the occurrence as its value.
    db.read[owner][page.receipt or page.kind]=page.rev save()
end
-- Exposed only for deterministic Lua tests; production calls Scan/Pages/Consume.
function N.TestState(value,liveSongs,liveCourses) db=value songs=liveSongs or {} courses=liveCourses or {} end
N.EmptyState=fresh
