-- Event folders share the ordinary song wheel. No Preferred sort, pickup
-- restrictions or event-mode credits are granted by choosing this category.
EVENT_SORT_LAST = nil
local MIN_SONGS = 3
local ROTATION_YEAR = 2027
-- Match the five difficulties selectable by GenreSortSteps. Do not let an
-- EDIT or unrecognised chart consume a slot before testing the minimum.
local DIFFICULTIES = {Difficulty_Beginner=true, Difficulty_Easy=true, Difficulty_Medium=true,
    Difficulty_Hard=true, Difficulty_Challenge=true}
local session, notices

local function Log(s) Trace("[CatEvent] " .. s) end

-- Refresh when returning to song selection. Never move folders at midnight
-- while someone is on the wheel. A style change can reuse the song index.
function EventRefresh()
    session = nil
end

function EventResetSession()
    session, notices, EVENT_SORT_LAST = nil, nil, nil
end

local function Snapshot(today)
    local s = {today=today, events=DDREvents.Active(today), songs={}, keys={}, plays={}}
    if #s.events == 0 then return s end
    for _,song in ipairs(DDRSelectableSongs()) do
        local dir = song:GetSongDir()
        local key = DDRSelectionSongKey(dir)
        if key then
            local previous = s.songs[key]
            if previous and previous:GetSongDir() ~= dir then Log("duplicate song " .. key) end
            if not previous or dir < previous:GetSongDir() then s.songs[key] = song end
            if not previous then s.keys[#s.keys+1] = key end
        end
    end
    return s
end

local function Allowed(song, scope)
    return scope == "All" or DDRGroupParts(song:GetGroupName()) ~= nil
end

local function HasAudio(song)
    if song.HasMusic and not song:HasMusic() then return false end
    local path = song:GetMusicPath()
    return type(path) == "string" and path ~= "" and FILEMAN:DoesFileExist(path)
end

local function HasChart(song, st)
    for _,steps in ipairs(song:GetStepsByStepsType(st) or {}) do
        if DIFFICULTIES[steps:GetDifficulty()] then return true end
    end
    return false
end

local function Matches(song, words)
    local title = (song:GetMainTitle() or ""):lower()
    local sub = (song:GetDisplaySubTitle() or ""):lower()
    for _,word in ipairs(words) do
        if title:find(word,1,true) or sub:find(word,1,true) then return true end
    end
    return false
end

-- Reuse per-song answers for overlapping specials and both players' Best.
-- At login there is no master player, current style or stage balance yet.
local function Candidate(view, song)
    local reason = view.checked[song]
    if not reason then
        if not view.login and not DDRStageCanSelect(song) then reason = "stage"
        elseif not HasChart(song, view.st) then reason = "style"
        elseif not HasAudio(song) then reason = "audio"
        else reason = "ok" end
        view.checked[song] = reason
    end
    return reason
end

-- The first RotateAfter entries are anchors, even if one is unavailable.
-- Advance through playable alternatives one group at a time. If all fit,
-- keep them all and change only their order. Never reorder the catalog.
local function AddRotation(e, today, list, pool)
    local slots, count = e.limit - #list, #pool
    if slots <= 0 or count == 0 then return end
    local year = today and DDREvents.StartYear(e, today) or ROTATION_YEAR
    local step = count > slots and slots or 1
    local offset = ((year - ROTATION_YEAR) * step) % count
    for i = 0, math.min(slots, count)-1 do
        list[#list+1] = pool[(offset+i)%count+1]
    end
end

local function SongFolder(s, view, e)
    local list, seen, skipped = {}, {}, {}
    local function add(key, dest)
        if seen[key] then return end
        seen[key] = true
        local song = s.songs[key]
        local reason = not song and "missing" or not Allowed(song,e.scope) and "scope" or Candidate(view,song)
        if reason == "ok" then dest[#dest+1] = key
        else skipped[#skipped+1] = reason .. "=" .. key end
    end
    local pool = e.rotateAfter and {}
    if e.alternates then
        -- Reserve each present primary before checking other SongN rows or
        -- TitleAny, even when the alternate is listed earlier in the file.
        local preferred = {}
        for i,key in ipairs(e.songs) do
            local alt = e.alternates[i]
            if alt and s.songs[key] and not preferred[alt] then
                seen[alt], preferred[key] = true, true
            end
        end
    end
    for i,key in ipairs(e.songs) do
        if #list >= e.limit then break end
        local alt = e.alternates and e.alternates[i]
        local path = (not s.songs[key] and alt) or key
        add(path, pool and i > e.rotateAfter and pool or list)
    end
    if pool then AddRotation(e, s.today, list, pool) end
    local fixed = #list
    if #list < e.limit and #e.words > 0 then
        if not s.sorted then table.sort(s.keys); s.sorted = true end
        for _,key in ipairs(s.keys) do
            if not seen[key] and Matches(s.songs[key], e.words) then add(key, list) end
            if #list >= e.limit then break end
        end
    end
    if not view.login then
        Log(string.format("%s %s %s fixed=%d search=%d%s %s", tostring(s.today), view.st, e.id,
            fixed, #list-fixed, #list < MIN_SONGS and " hidden" or "", table.concat(skipped, ", ")))
    end
    if #list >= MIN_SONGS then return list end
end

-- Use the engine's song-level play count exactly once per player/song for
-- this visit. No chart summing, machine scores or other player's records.
local function Plays(s, profile, pn)
    if s.plays[pn] then return s.plays[pn] end
    local ranked = {}
    s.plays[pn] = ranked
    if not profile.GetSongNumTimesPlayed then
        Log("GetSongNumTimesPlayed unavailable " .. tostring(pn))
        return ranked
    end
    for _,key in ipairs(s.keys) do
        local ok, count = pcall(profile.GetSongNumTimesPlayed, profile, s.songs[key])
        if not ok then
            Log("GetSongNumTimesPlayed failed " .. tostring(pn))
            s.plays[pn] = {}
            return s.plays[pn]
        end
        if type(count) == "number" and count > 0 then ranked[#ranked+1] = {key=key, count=count} end
    end
    table.sort(ranked, function(a,b)
        if a.count ~= b.count then return a.count > b.count end
        return a.key < b.key
    end)
    return ranked
end

local function BestFolder(s, view, e)
    local pn = e.player == "P1" and PLAYER_1 or PLAYER_2
    local profile = view.profiles[pn]
    if not profile then return end
    local list = {}
    for _,result in ipairs(Plays(s,profile,pn)) do
        local song = s.songs[result.key]
        if Allowed(song,e.scope) and Candidate(view,song) == "ok" then
            list[#list+1] = result.key
            if #list >= e.limit then break end
        end
    end
    if #list > 0 then return list end
end

local function View()
    if not EVENT_SORT_ENABLE or not GAMESTATE then return nil end
    local style = GAMESTATE:GetCurrentStyle()
    local st = style and style:GetStepsType()
    if not st then return nil end
    local pn = GAMESTATE:GetMasterPlayerNumber()
    if not pn then return nil end
    local players, profiles = {}, {}
    for _,player in ipairs(GAMESTATE:GetHumanPlayers()) do
        local id = "guest"
        if not IsGuestPlayer(player) and PROFILEMAN:IsPersistentProfile(player) then
            local profile = PROFILEMAN:GetProfile(player)
            if profile then
                profiles[player] = profile
                id = profile.GetGUID and profile:GetGUID() or tostring(profile)
            end
        end
        players[#players+1] = tostring(player) .. ":" .. id
    end
    local party = table.concat(players, "|")
    local count = SONGMAN.GetNumSongs and SONGMAN:GetNumSongs() or 0
    if not session or count ~= session.total or party ~= session.party then
        session = Snapshot(session and session.today or DDREvents.Today())
        session.party, session.total = party, count
    end
    local stage = GAMESTATE:IsEventMode() and "event" or tostring(DDRStageRemaining())
    local key = table.concat({st, tostring(pn), stage, tostring(ManualExtraStageLevel)}, "|")
    if not session.view or session.view.key ~= key then
        session.view = {key=key, st=st, pn=pn, profiles=profiles, checked={}, folders={}}
    end
    return session.view
end

local function Folder(view, e)
    if view.folders[e.id] == nil then
        local keys
        if e.kind == "Best" then keys = BestFolder(session,view,e)
        else keys = SongFolder(session,view,e) end
        view.folders[e.id] = keys or false
    end
    return view.folders[e.id]
end

function EventHasCandidates()
    local view = View()
    if not view then return false end
    -- Usually the current special is enough. Do not rank thousands of songs
    -- just to show a category button on an unrelated sort.
    for _,e in ipairs(session.events) do
        if e.kind == "Songs" and Folder(view,e) then return true end
    end
    for _,e in ipairs(session.events) do
        if e.kind == "Best" and Folder(view,e) then return true end
    end
    return false
end

function EventSortBuild()
    local data = {levels={}, folders={}, labels={}, count=0}
    local view = View()
    if not view then return data end
    data.st = view.st
    for _,e in ipairs(session.events) do
        local keys = Folder(view, e)
        if keys then
            local list, index = {}, #data.levels+1
            for _,key in ipairs(keys) do
                local song = session.songs[key]
                local steps = GenreSortSteps(song, view.pn, view.st)
                if steps then
                    list[#list+1] = {song=song, steps=steps, diff=steps:GetDifficulty(),
                        key=key, meter=index, ord=#list+1, eventId=e.id}
                end
            end
            if #list >= (e.kind == "Best" and 1 or MIN_SONGS) then
                data.levels[index], data.labels[index], data.folders[index] = index, "event/"..e.id, list
                data.count = data.count+#list
            end
        end
    end
    return data
end

function EventSortGo()
    if not EventHasCandidates() then return false end
    SOUND:PlayOnce(THEME:GetPathS("MusicWheel", "sort"))
    CUSTOM_SONG_CATEGORY = "CatEvent"
    SetPendingCategory("CatEvent")
    SelectQuickMark("event")
    SELECT_MUSIC_QUICK_OUT = true
    local top = SCREENMAN:GetTopScreen()
    top:SetNextScreenName("ScreenSelectLevel")
    top:StartTransitioningScreen("SM_GoToNextScreen")
    return true
end

-- The recurring calendar permits Feb 29 as the end of February.
local function NoticeEnd(e,today)
    if e.last ~= 229 then return e.last end
    local year = DDREvents.StartYear(e,today) + (e.first > e.last and 1 or 0)
    if year%4 == 0 and (year%100 ~= 0 or year%400 == 0) then return 229 end
    return 228
end

-- Notice history belongs to the login UI. Only current dated specials that
-- qualify in at least one style are advertised. Never combine SP + DP counts.
function EventNoticeList(pn)
    if not DDREvents.ShowSongEvents() then return {} end
    local today = DDREvents.Today()
    if not today then return {} end
    local total = SONGMAN.GetNumSongs and SONGMAN:GetNumSongs() or 0
    local availability = DDRRefreshSongAvailability()
    if not notices or notices.today ~= today or notices.total ~= total or notices.available ~= availability then
        local s = Snapshot(today)
        local sp = {login=true, st="StepsType_Dance_Single", checked={}}
        local dp = {login=true, st="StepsType_Dance_Double", checked={}}
        local events = {}
        for _,e in ipairs(s.events) do
            if e.kind == "Songs" and e.first and (SongFolder(s,sp,e) or SongFolder(s,dp,e)) then
                events[#events+1] = e
            end
        end
        notices = {today=today, total=total, available=availability, events=events}
    end
    local result = {}
    for _,e in ipairs(notices.events) do
        result[#result+1] = {id=e.id, key=DDREvents.Occurrence(e,today),
            first=e.first, last=NoticeEnd(e,today),
            title=EventTitle(e.id), path=EventBannerPath(e.id)}
    end
    return result
end
