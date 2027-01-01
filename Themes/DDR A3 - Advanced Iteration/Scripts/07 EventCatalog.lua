-- Offline events. Read both INIs as data once. Re-evaluate dates on each visit.
local displayModes = {"All", "Best", "Off"}
local display = ReadPrefFromFile and ReadPrefFromFile("EventDisplay")
if display ~= "Best" and display ~= "Off" then display = "All" end
EVENT_SORT_ENABLE = display ~= "Off"

function OptionRowEventDisplay()
    return {
        Name="EventDisplay", LayoutType="ShowAllInRow", SelectType="SelectOne",
        OneChoiceForAllPlayers=true, ExportOnChange=false,
        Choices={
            THEME:GetString("OptionNames","EventDisplayAll"),
            THEME:GetString("OptionNames","EventDisplayBest"),
            THEME:GetString("OptionNames","EventDisplayOff")
        },
        LoadSelections=function(self,list)
            for i,value in ipairs(displayModes) do list[i] = value == display end
        end,
        SaveSelections=function(self,list)
            for i,value in ipairs(displayModes) do
                if list[i] then
                    if value ~= display and WritePrefToFile("EventDisplay",value) then
                        display = value
                        EVENT_SORT_ENABLE = value ~= "Off"
                        EventResetSession()
                    end
                    return
                end
            end
        end
    }
end
DDREvents = {}
local E = DDREvents
-- Original banner canvas and the rectangular artwork under the common rim.
local FRAME_W, FRAME_H = 1000, 220
local ART_X, ART_Y, ART_W, ART_H = 16, 30, 960, 168
local FRAME_FILE = "MusicWheelItem/FolderBanner/event_frame.png"
local catalog, index
local MONTH_DAYS = {31,29,31,30,31,30,31,31,30,31,30,31}
local FIELDS = { Enabled=true, Type=true, Order=true, Start=true, End=true, Limit=true,
    Scope=true, Name=true, ["Name.en"]=true, ["Name.ja"]=true, ["Name.ko"]=true,
    Banner=true, Player=true, TitleAny=true, RotateAfter=true }

local function UserDir()
    return "/Save/UserPrefs/" .. THEME:GetThemeDisplayName() .. "/Events/"
end

local function ReadFile(path, reader)
    if not FILEMAN:DoesFileExist(path) then return nil end
    local file = RageFileUtil:CreateRageFile()
    local opened
    local ok, result = pcall(function()
        local mode = file:Open(path, 1)
        opened = mode == true or mode == 1
        if opened then return reader(file) end
    end)
    if opened then pcall(function() file:Close() end) end
    file:destroy()
    if ok and opened then return result end
    Trace("[CatEvent] cannot read " .. path)
    return nil
end

local function Number(value, min, fallback)
    if not value then return fallback end
    local n = value:match("^%d+$") and tonumber(value)
    if n and n >= min and n < math.huge then return n end
end

local function MonthDay(value)
    local m, d = (value or ""):match("^(%d%d)%-(%d%d)$")
    m, d = tonumber(m), tonumber(d)
    if MONTH_DAYS[m] and d >= 1 and d <= MONTH_DAYS[m] then return m*100+d end
end

local function SongKey(value)
    local group, song = value:gsub("\\", "/"):match("^([^/:]+)/([^/:]+)$")
    if not group or group == "." or group == ".." or song == "." or song == ".." then return nil end
    return DDRSelectionSongKey(group .. "/" .. song)
end

local function BuildEvent(id, values, warn)
    if values.Enabled == "0" then return {id=id, off=true} end
    if values.Enabled and values.Enabled ~= "1" then return warn("Enabled") end
    local e = {id=id, kind=values.Type or "Songs", player=values.Player, scope=values.Scope or "All",
        limit=Number(values.Limit, 1, 10), order=Number(values.Order, 0, 1000), songs={}, words={}}
    if e.kind ~= "Songs" and e.kind ~= "Best" then return warn("Type") end
    if e.scope ~= "All" and e.scope ~= "DDR" then return warn("Scope") end
    if not e.limit then return warn("Limit") end
    if not e.order then return warn("Order") end
    if values.Start or values.End then
        e.first, e.last = MonthDay(values.Start), MonthDay(values.End)
        if not e.first then return warn("Start") end
        if not e.last then return warn("End") end
    end
    e.names = {}
    for _, lang in ipairs({"en","ja","ko"}) do
        local text = values["Name."..lang]
        if text and text ~= "" then e.names[lang] = text end
    end
    if values.Name and values.Name ~= "" then e.title = values.Name end
    e.banner = values.Banner or (id .. ".png")
    if not e.banner:match("^[a-zA-Z0-9_%-]+%.png$") then
        warn("Banner")
        e.banner = id .. ".png"
    end
    local numbered = {}
    for k, value in pairs(values) do
        local suffix = k:match("^Song(%d+)$")
        if suffix then
            local n = Number(suffix, 1)
            local key = SongKey(value)
            if not n or not key or numbered[n] then return warn(k) end
            numbered[n] = key
        end
    end
    -- Pair by the original number, before removing gaps in SongN. A malformed
    -- alternate must never discard the primary path, other songs or Best.
    local alternates = {}
    for k, value in pairs(values) do
        local suffix = k:match("^AltSong(%d+)$")
        if suffix then
            local n, key = Number(suffix, 1), SongKey(value)
            if e.kind ~= "Songs" or not numbered[n] or not key or key == numbered[n] then
                warn(k)
            elseif alternates[n] ~= nil then
                warn(k)
                alternates[n] = false
            else
                alternates[n] = key
            end
        end
    end
    -- A bad optional setting must not hide the event or change Best rankings.
    if values.RotateAfter and values.RotateAfter ~= "0" then
        if e.kind == "Songs" and values.RotateAfter:match("^[123]$") then
            e.rotateAfter = tonumber(values.RotateAfter)
        else
            warn("RotateAfter")
        end
    end
    if e.kind == "Best" then
        if e.player ~= "P1" and e.player ~= "P2" then return warn("Player") end
        if next(numbered) or values.TitleAny then return warn("unexpected Songs criteria") end
    else
        if values.Player then return warn("Player") end
        local keys = {}
        for n in pairs(numbered) do keys[#keys+1] = n end
        table.sort(keys)
        for i, n in ipairs(keys) do
            e.songs[i] = numbered[n]
            if alternates[n] then
                e.alternates = e.alternates or {}
                e.alternates[i] = alternates[n]
            end
        end
        for word in (values.TitleAny or ""):gmatch("[^|]+") do
            word = word:match("^%s*(.-)%s*$")
            if word ~= "" then e.words[#e.words+1] = word:lower() end
        end
        if #e.songs == 0 and #e.words == 0 then return warn("missing Songs criteria") end
    end
    return e
end

local function ReadEvents(path, merged)
    local raw = ReadFile(path, function(file) return file:Read() end)
    if not raw then return end
    local id, values, lines, invalid
    local accepted = {}
    local function warn(key, line)
        Trace(string.format("[CatEvent] %s:%d [%s] invalid %s", path,
            line or lines[key] or lines.header, id or "?", key))
        return nil
    end
    local function finish()
        if not id or invalid then return end
        if accepted[id] then warn("duplicate ID"); return end
        local e = BuildEvent(id, values, warn)
        if e then
            accepted[id] = true
            -- A user block replaces the entire event, never just some SongN rows.
            if e.off then merged[id] = nil else merged[id] = e end
        end
    end
    local i = 0
    raw = raw:gsub("^\239\187\191", "")
    for line in (raw .. "\n"):gmatch("([^\n]*)\n") do
        i = i + 1
        line = line:match("^%s*(.-)%s*$")
        local first = line:sub(1,1)
        if first == "[" then
            finish()
            id = line:match("^%[Event:([a-z0-9_%-]+)%]$")
            values, lines, invalid = {}, {header=i}, false
            if not id then warn("section", i) end
        elseif id and line ~= "" and first ~= ";" then
            local k, v = line:match("^([^=]-)%s*=%s*(.*)$")
            if not k or k == "" then
                if not line:match("^AltSong%d+") then invalid = true end
                warn("assignment", i)
            elseif lines[k] then
                if not k:match("^AltSong%d+$") then invalid = true end
                warn("duplicate "..k, i)
            elseif FIELDS[k] or k:match("^Song%d+$") or k:match("^AltSong%d+$") then
                values[k], lines[k] = v, i
            else
                warn(k, i)
            end
        end
    end
    finish()
end

local function Load()
    if catalog then return end
    local merged = {}
    ReadEvents(THEME:GetCurrentThemeDirectory() .. "Other/Events/Events.default.ini", merged)
    ReadEvents(UserDir() .. "Events.ini", merged)
    local ordered = {}
    for _, e in pairs(merged) do ordered[#ordered+1] = e end
    table.sort(ordered, function(a,b)
        if a.order ~= b.order then return a.order < b.order end
        return a.id < b.id
    end)
    index, catalog = merged, ordered
end

function E.ShowSongEvents()
    return EVENT_SORT_ENABLE and display == "All"
end

function E.Today()
    local ok, stamp = pcall(function() return Year()*10000 + (MonthOfYear()+1)*100 + DayOfMonth() end)
    if ok then return stamp end
    return nil
end

-- today is YYYYMMDD. The same start year identifies both halves of a
-- December-to-January event, and a different start year opens the next run.
function E.Active(today)
    if not EVENT_SORT_ENABLE then return {} end
    Load()
    local md = today and today%10000
    local events = {}
    for _,e in ipairs(catalog) do
        local inSeason = not e.first or (md and ((e.first <= e.last and md >= e.first and md <= e.last)
            or (e.first > e.last and (md >= e.first or md <= e.last))))
        if inSeason and (display == "All" or e.kind == "Best") then
            events[#events+1] = e
        end
    end
    return events
end

function E.StartYear(e, today)
    local year = math.floor(today/10000)
    if e.first and e.first > e.last and today%10000 <= e.last then year = year-1 end
    return year
end

function E.Occurrence(e, today)
    if not e.first then return e.id end
    return e.id .. "@" .. tostring(E.StartYear(e, today))
end

local function Lookup(label)
    if not EVENT_SORT_ENABLE or type(label) ~= "string" then return nil end
    Load()
    local e = index[(label:gsub("^event/", ""))]
    if e and (display == "All" or e.kind == "Best") then return e end
end

function EventTitle(label)
    local e = Lookup(label)
    if not e then return label end
    if e.title then return e.title end
    return e.names[ThemeLangIni()] or e.names.en or e.names.ja or e.names.ko or e.id
end

-- Cache both successes and misses. A bad user image must not reserve space
-- forever or keep retrying on the wheel. Read tags separately (NUL truncation
-- in some RageFile bindings). The Sprite loader handles full decoding.
local resolved, bad = {}, {}
local function IsPNG(path)
    if not path or path == "" or bad[path] then return false end
    return ReadFile(path, function(f)
        if not f.ReadBytes or not f.Seek then return true end
        if f:ReadBytes(8) ~= "\137PNG\r\n\026\n" then return false end
        f:Seek(12)
        if f:ReadBytes(4) ~= "IHDR" then return false end
        -- OutFox can report -1 via FILEMAN even for an open theme PNG.
        local size = f.GetFileSize and f:GetFileSize()
        if (not size or size < 0) and FILEMAN.GetFileSizeBytes then size = FILEMAN:GetFileSizeBytes(path) end
        if not size or size < 0 then return true end
        if size < 57 then return false end
        f:Seek(size-8)
        return f:ReadBytes(4) == "IEND"
    end)
end

function EventBannerPath(label)
    local e = Lookup(label)
    if not e then return nil end
    local name = e.banner
    if resolved[name] == nil then
        local path = UserDir() .. "Banners/" .. name
        if not IsPNG(path) then
            local ok, p = pcall(function() return THEME:GetPathG("", "MusicWheelItem/FolderBanner/Events/"..name, true) end)
            path = ok and IsPNG(p) and p or nil
        end
        resolved[name] = path or false
    end
    return resolved[name] or nil
end

function EventBannerFailed(label, path)
    local e = Lookup(label)
    if not e then return nil end
    if path and resolved[e.banner] == path then
        Trace("[CatEvent] banner load failed " .. path)
        bad[path], resolved[e.banner] = true, nil
    end
    return EventBannerPath(label)
end

-- Lazy and shared across the wheel and both login panels. Keep legacy full
-- banners and other aspect ratios intact. A missing frame never hides the art.
local framePath
local function LoadFrame(frame)
    if framePath == nil then
        local ok, path = pcall(function() return THEME:GetPathG("", FRAME_FILE, true) end)
        framePath = ok and IsPNG(path) and path or false
    end
    if not framePath then return false end
    if not frame.frameLoaded then
        local ok = pcall(function() frame:Load(framePath) end)
        if not ok or frame:GetWidth() <= 0 or frame:GetHeight() <= 0 then
            framePath = false
            return false
        end
        frame.frameLoaded = true
    end
    return true
end

-- Both sprites have a centered origin. Return the total displayed height
-- so the wheel can anchor the top and animate the pair around its center.
function E.LayoutBanner(art, frame, x, y, maxW, maxH)
    local w, h = art:GetWidth(), art:GetHeight()
    frame:visible(false)
    if w <= 0 or h <= 0 then return nil end
    if w * ART_H == h * ART_W and LoadFrame(frame) then
        local z = math.min(maxW / FRAME_W, maxH / FRAME_H)
        local dx = ART_X + (ART_W - FRAME_W) / 2
        local dy = ART_Y + (ART_H - FRAME_H) / 2
        art:xy(x + dx*z, y + dy*z):zoom(ART_W*z / w):visible(true)
        frame:xy(x, y):zoomto(FRAME_W*z, FRAME_H*z):visible(true)
        return FRAME_H*z
    end
    local z = math.min(maxW / w, maxH / h)
    art:xy(x, y):zoom(z):visible(true)
    return h*z
end
