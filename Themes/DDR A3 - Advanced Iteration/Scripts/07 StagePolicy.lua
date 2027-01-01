-- Shared 0.4.19/0.5 policy. Native stage tokens, played results and league units
-- are different quantities. No score, chart, preference or profile is rewritten here.
local LONG_SECONDS_DEFAULT = 150
local MARATHON_SECONDS_DEFAULT = 300
local TRACE_STAGE_POLICY = false
local DIFF_ORDER = { Difficulty_Beginner=1, Difficulty_Easy=2, Difficulty_Medium=3,
    Difficulty_Hard=4, Difficulty_Challenge=5, Difficulty_Edit=6 }
local songInfoCache = {}
local session = { history={}, consumed=0, regularPlays=0 }

local function Log(msg)
    if TRACE_STAGE_POLICY and Trace then Trace("[DDRStagePolicy] " .. msg) end
end
local function Call(obj, method, ...)
    if not obj or type(obj[method]) ~= "function" then return nil end
    local ok, value = pcall(obj[method], obj, ...)
    if ok then return value end
    return nil
end
local function Finite(n) return type(n)=="number" and n==n and n>=0 and n<math.huge end
local function Preference(name, fallback)
    local n = tonumber(Call(PREFSMAN, "GetPreference", name))
    return Finite(n) and n>0 and n or fallback
end
local function Humans() return Call(GAMESTATE, "GetHumanPlayers") or {} end
local function Event() return Call(GAMESTATE, "IsEventMode") == true end
local function Level() return tonumber(ManualExtraStageLevel) or 0 end
local function SongName(song) return tostring(Call(song, "GetSongDir") or "nil") end
local function Numbered(n)
    return ({"Stage_1st","Stage_2nd","Stage_3rd","Stage_4th","Stage_5th","Stage_6th"})[n] or "Stage_Next"
end

function DDRStageSongInfo(song)
    if not song then return nil end
    local l = Preference("LongVerSongSeconds", LONG_SECONDS_DEFAULT)
    local m = Preference("MarathonVerSongSeconds", MARATHON_SECONDS_DEFAULT)
    local cached = songInfoCache[song]
    if cached and cached.longSeconds==l and cached.marathonSeconds==m then return cached end
    local marathon, long = Call(song, "IsMarathon"), Call(song, "IsLong")
    if type(marathon)~="boolean" or type(long)~="boolean" then return nil end
    local seconds = tonumber(Call(song, "MusicLengthSeconds"))
    local kind, cost, units = "NORMAL", 1, 1
    if marathon then
        kind, cost = "MARATHON", 3
        units = Finite(seconds) and (3 + math.floor(math.max(0, seconds-m)/l)) or nil
    elseif long then kind, cost, units = "LONG", 2, 2 end
    local result = { kind=kind, cost=cost, units=units, seconds=seconds,
        longSeconds=l, marathonSeconds=m }
    songInfoCache[song] = result
    return result
end

function DDRStageRemaining()
    local left = tonumber(Call(GAMESTATE, "GetSmallestNumStagesLeftForAnyHumanPlayer"))
    if left then return left end
    for _, pn in ipairs(Humans()) do
        local n = tonumber(Call(GAMESTATE, "GetNumStagesLeft", pn))
        if n then left = left and math.min(left,n) or n end
    end
    return left
end

-- futureLevel is used before an EXTRA credit is granted. It deliberately ignores
-- the just-finished stage's zero balance, while still excluding long songs.
function DDRStageCanSelect(song, futureLevel)
    if song and not DDRIsSongAvailable(song) then return false, "disabled-song" end
    local info = DDRStageSongInfo(song)
    if not info then return false, "missing-song-info" end
    local level = futureLevel or Level()
    if Event() then return true, "event" end
    if level>=1 then return info.cost==1, info.cost==1 and "extra-normal" or "extra-long" end
    local left = DDRStageRemaining()
    return left~=nil and info.cost<=left, "cost="..info.cost.." left="..tostring(left)
end

-- SongUtil.GetPlayableSteps also applies native token rules. Use exact current
-- StepsType here after our own token check, rather than leaving an invisible
-- panel when the native function filters its entire list.
function DDRStagePlayableSteps(song, futureLevel, ignorePickup)
    if not DDRStageCanSelect(song, futureLevel) then return {} end
    local style = Call(GAMESTATE, "GetCurrentStyle")
    local st = Call(style, "GetStepsType")
    if not st then return {} end
    local result = {}
    for _, steps in ipairs(Call(song, "GetStepsByStepsType", st) or {}) do
        if DIFF_ORDER[Call(steps,"GetDifficulty")] then
            local allowed=true
            if not ignorePickup and futureLevel==nil and type(PickupActive)=="function" and PickupActive() then
                allowed=false
                for _,pn in ipairs(Humans()) do if PickupAllows(song,steps,pn) then allowed=true;break end end
            end
            if allowed then result[#result+1] = steps end
        end
    end
    table.sort(result, function(a,b)
        local da, db = DIFF_ORDER[a:GetDifficulty()], DIFF_ORDER[b:GetDifficulty()]
        if da~=db then return da<db end
        return tostring(Call(a,"GetDescription") or "") < tostring(Call(b,"GetDescription") or "")
    end)
    return result
end

function DDRStageValidateSelection(song, where)
    local allowed, why = DDRStageCanSelect(song)
    local steps = allowed and DDRStagePlayableSteps(song) or {}
    if #steps==0 then allowed, why = false, allowed and "no-current-style-steps" or why end
    local info = DDRStageSongInfo(song)
    Log(string.format("select where=%s allowed=%s kind=%s cost=%s left=%s level=%d reason=%s song=%s",
        tostring(where),tostring(allowed),tostring(info and info.kind),tostring(info and info.cost),
        tostring(DDRStageRemaining()),Level(),tostring(why),SongName(song)))
    return allowed, steps
end

-- Copy the view, not cached builders or entries: style/difficulty memory keeps
-- its entry identity, and a later credit must be able to see long songs again.
function DDRStageFilterCatalog(data, where)
    if type(data)~="table" then return data end
    local result = {}
    for k,v in pairs(data) do result[k]=v end
    result.folders, result.levels, result.count = {}, {}, 0
    local removed, eligibility = 0, {}
    for _, level in ipairs(data.levels or {}) do
        local list = {}
        for _, entry in ipairs(data.folders[level] or {}) do
            local allowed=eligibility[entry.song]
            if allowed==nil then allowed=DDRStageCanSelect(entry.song); eligibility[entry.song]=allowed end
            if allowed then list[#list+1]=entry else removed=removed+1 end
        end
        if #list>0 then
            result.levels[#result.levels+1]=level
            result.folders[level]=list
            result.count=result.count+#list
        end
    end
    Log(string.format("catalog where=%s left=%s level=%d kept=%d removed=%d",
        tostring(where),tostring(DDRStageRemaining()),Level(),result.count,removed))
    return result
end

function DDRStageHasCandidates(futureLevel)
    for _, song in ipairs(Call(SONGMAN,"GetAllSongs") or {}) do
        for _, steps in ipairs(DDRStagePlayableSteps(song,futureLevel,true)) do
            -- All song views omit EDIT; do not grant a credit for an invisible candidate.
            if steps:GetDifficulty()~="Difficulty_Edit" then return true end
        end
    end
    Log("no-candidates futureLevel="..tostring(futureLevel))
    return false
end

function DDRStageResetSession()
    session = { history={}, consumed=0, regularPlays=0,
        limit=Preference("SongsPerPlay",3) }
    Log("session-reset limit="..tostring(session.limit))
end

function DDRStageCancelPending(where)
    if session.active and not session.active.completed then Log("cancel-active where="..tostring(where)) end
    session.active, session.prepared = nil, nil
end

local function NewRecord(song, beforeBegin)
    local info = DDRStageSongInfo(song)
    if not info then return nil end
    local course = Call(GAMESTATE,"IsCourseMode")==true
    local measure = type(IsLCYLMeasureSong)=="function" and IsLCYLMeasureSong(song)
    local role, ordinal = nil, session.regularPlays+1
    if course then role="Stage_Nonstop"
    elseif Event() then role="Stage_Event"
    elseif Level()>=2 then role="Stage_Extra2"
    elseif Level()==1 then role="Stage_Extra1"
    else
        local remaining = beforeBegin and DDRStageRemaining()
            or math.max(0,(session.limit or Preference("SongsPerPlay",3))-session.consumed)
        role = not measure and remaining~=nil and info.cost>=remaining and "Stage_Final" or Numbered(ordinal)
    end
    return { song=song, cost=info.cost, kind=info.kind, role=role, ordinal=ordinal,
        regular=not course and not Event() and Level()==0, measure=measure, courseSongs={} }
end

function DDRStagePrepare(song)
    session.prepared=NewRecord(song,true)
    Log("prepare role="..tostring(session.prepared and session.prepared.role).." song="..SongName(song))
end

function DDRStageTrackCourseSong()
    local record=session.active
    if not record or record.completed or not Call(GAMESTATE,"IsCourseMode") then return end
    local song=Call(GAMESTATE,"GetCurrentSong")
    local index=tonumber(Call(GAMESTATE,"GetCourseSongIndex"))
    if song and index then
        if record.courseSongs[index+1]~=song then
            local info=DDRStageSongInfo(song)
            Log(string.format("course-start index=%d kind=%s cost=%s units=%s song=%s",
                index,tostring(info and info.kind),tostring(info and info.cost),tostring(info and info.units),SongName(song)))
        end
        record.courseSongs[index+1]=song
    end
end

function DDRStageBegin()
    local song=Call(GAMESTATE,"GetCurrentSong")
    if session.active and not session.active.completed and
        (session.active.song==song or Call(GAMESTATE,"IsCourseMode")) then
        DDRStageTrackCourseSong()
        return
    end
    session.active=session.prepared and session.prepared.song==song and session.prepared or NewRecord(song,false)
    session.prepared=nil
    DDRStageTrackCourseSong()
    local r=session.active
    if r then Log(string.format("begin role=%s ordinal=%d cost=%d left=%s song=%s",
        r.role,r.ordinal,r.cost,tostring(DDRStageRemaining()),SongName(song))) end
end

function DDRStageCommitResult()
    local r=session.active
    if not r or r.completed then return end
    r.completed=true
    r.nativeIndex=tonumber(Call(Call(STATSMAN,"GetCurStageStats"),"GetStageIndex"))
    session.history[#session.history+1]=r
    if r.regular then
        session.regularPlays=session.regularPlays+1
        session.consumed=session.consumed+r.cost
    end
    Log(string.format("result role=%s nativeIndex=%s results=%d consumed=%d cost=%d song=%s",
        r.role,tostring(r.nativeIndex),#session.history,session.consumed,r.cost,SongName(r.song)))
end

function DDRStageResultRole()
    local r=session.active
    return r and r.role or nil
end
function DDRStagePlayingRole()
    local r=session.active
    return r and not r.completed and r.role or nil
end
function DDRStageHistoryRole(reverseIndex)
    local r=session.history[#session.history-reverseIndex+1]
    Log("history reverseIndex="..tostring(reverseIndex).." role="..tostring(r and r.role).." song="..SongName(r and r.song))
    return r and r.role or nil
end
function DDRStageNormalRemaining()
    return math.max(0,(session.limit or Preference("SongsPerPlay",3))-session.consumed)
end
function DDRStageHasResults()
    return #session.history>0
end
function DDRStageReachedFinal()
    for _,r in ipairs(session.history) do if r.role=="Stage_Final" then return true end end
    return false
end

-- Selection header is independent of the song under the cursor; stage-info is
-- allowed to describe the selected long song that uses the remaining credits.
function DDRStageNextRole(selectedSong)
    if Event() then return "Stage_Event" end
    if Level()>=2 then return "Stage_Extra2" end
    if Level()==1 then return "Stage_Extra1" end
    local remaining=DDRStageRemaining()
    local cost=1
    if selectedSong then local info=DDRStageSongInfo(Call(GAMESTATE,"GetCurrentSong")); cost=info and info.cost or 1 end
    if remaining and remaining<=cost then return "Stage_Final" end
    return Numbered(session.regularPlays+1)
end

function DDRStageText(role, ordinal)
    if role=="Stage_Extra1" then return "EXTRA STAGE" end
    if role=="Stage_Extra2" then return "ENCORE EXTRA STAGE" end
    if role=="Stage_Final" then return "FINAL STAGE" end
    if role=="Stage_Event" then return "EVENT MODE" end
    local names={"1st","2nd","3rd","4th","5th","6th"}
    for i,name in ipairs(names) do if role=="Stage_"..name then return name.." STAGE" end end
    return tostring(ordinal or 1).."th STAGE"
end

function DDRStageLeagueUnits()
    if Call(GAMESTATE,"IsCourseMode") then
        local songs=Call(Call(STATSMAN,"GetCurStageStats"),"GetPlayedSongs")
        if type(songs)~="table" or #songs==0 then songs=session.active and session.active.courseSongs or {} end
        local units, count=0,0
        for _,song in pairs(songs) do
            local info=DDRStageSongInfo(song)
            if not info or not info.units then return nil,"missing-course-song-length" end
            units,count=units+info.units,count+1
        end
        if count==0 then return nil,"no-started-course-songs" end
        return units,"started-course-songs="..count
    end
    local info=DDRStageSongInfo(Call(GAMESTATE,"GetCurrentSong"))
    return info and info.units, info and info.kind or "missing-song-info"
end
