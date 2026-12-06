-- Pickup uses its own ordered catalog; PreferredSongs remains DDR SELECTION's data.
PICKUP_SORT_ENABLE = true
PICKUP_SORT_LAST = nil
local catalog, bySong = nil, nil
local progress, guestProgress = {}, {}
local initialApplied = false
local DIFF = {Difficulty_Beginner=1,Difficulty_Easy=2,Difficulty_Medium=3,Difficulty_Hard=4,Difficulty_Challenge=5}
local function Log(s) Trace('[Pickup] '..s) end
local function Call(obj, name, ...)
    if not obj or type(obj[name])~='function' then return nil end
    local ok,v=pcall(obj[name],obj,...); if ok then return v end
end
local function Players() return GAMESTATE:GetHumanPlayers() end
local function Guest(pn) return type(IsGuestPlayer)=='function' and IsGuestPlayer(pn) end
local function Data(pn) return not Guest(pn) and LoadDDRProfileData(pn) or nil end
local function Id(pn)
    local p=PROFILEMAN and PROFILEMAN:GetProfile(pn)
    return Call(p,'GetGUID') or tostring(pn)
end
function PickupCatalog()
    if not catalog then
        local chunk=loadfile(THEME:GetCurrentThemeDirectory()..'Other/PickupSongs.lua')
        assert(chunk,'PickupSongs.lua missing')
        catalog=chunk(); bySong={}
        for _,folder in ipairs({'FIRST','NEXT'}) do
            for _,row in ipairs(catalog[folder]) do bySong[row.key]=folder end
        end
    end
    return catalog
end
function PickupSongKey(song)
    return song and DDRSelectionSongKey(song:GetSongDir()) or nil
end
function PickupFolder(song)
    PickupCatalog(); return bySong[PickupSongKey(song)]
end
function PickupStyleAllowed(st)
    if not st then local style=GAMESTATE:GetCurrentStyle();st=style and style:GetStepsType() end
    return st=='StepsType_Dance_Single'
end
function PickupActive()
    return CUSTOM_SONG_CATEGORY=='CatPickup' and not GAMESTATE:IsCourseMode()
end
-- Stored successful chart levels are migrated once; later clears update the same maximum.
function PickupHighestClear(pn)
    if Guest(pn) then return guestProgress[pn] or 0 end
    local id=Id(pn); if progress[id]~=nil then return progress[id] end
    local data=Data(pn) or {}
    local highest=tonumber(data.PickupHighestClear) or 0
    if not data.PickupHistoryScanned then
        local profile=PROFILEMAN:GetProfile(pn)
        for _,song in ipairs(SONGMAN:GetAllSongs()) do
            for _,st in ipairs({'StepsType_Dance_Single','StepsType_Dance_Double'}) do
                for _,steps in ipairs(song:GetStepsByStepsType(st) or {}) do
                    if DIFF[steps:GetDifficulty()] and steps:GetMeter()>highest then
                        local list=Call(profile,'GetHighScoreList',song,steps)
                        for _,score in ipairs(Call(list,'GetHighScores') or {}) do
                            local grade=Call(score,'GetGrade')
                            if grade and grade~='Grade_Failed' and grade~='Grade_None' then
                                highest=math.max(highest,steps:GetMeter()); break
                            end
                        end
                    end
                end
            end
        end
        data.PickupHighestClear,data.PickupHistoryScanned=highest,true
        if SaveDDRProfileData(pn,data)~=true then Log('history-save-failed pn='..tostring(pn)) end
        Log('history pn='..tostring(pn)..' highest='..highest)
    end
    progress[id]=highest;return highest
end
function PickupLimit(pn,folder)
    local highest=PickupHighestClear(pn)
    if highest>=7 then return math.huge end
    if folder=='NEXT' then return 7 end
    return math.min(3,math.max(1,highest+1))
end
function PickupAllows(song,steps,pn,folder)
    if not steps or not DIFF[steps:GetDifficulty()] or not PickupStyleAllowed(steps:GetStepsType()) then return false end
    folder=folder or PickupFolder(song)
    return folder~=nil and steps:GetMeter()>=1 and steps:GetMeter()<=PickupLimit(pn,folder)
end
function PickupSteps(song,pn,st,folder)
    local out={};st=st or GAMESTATE:GetCurrentStyle():GetStepsType()
    for _,steps in ipairs(song:GetStepsByStepsType(st) or {}) do
        if PickupAllows(song,steps,pn,folder) then out[#out+1]=steps end
    end
    table.sort(out,function(a,b) return DIFF[a:GetDifficulty()]<DIFF[b:GetDifficulty()] end)
    return out
end
function PickupChooseSteps(song,pn,st,folder)
    local want=DIFF[GAMESTATE:GetPreferredDifficulty(pn)] or 1
    local best,distance
    for _,steps in ipairs(PickupSteps(song,pn,st,folder)) do
        local d=math.abs(DIFF[steps:GetDifficulty()]-want)
        if not distance or d<distance then best,distance=steps,d end
    end
    return best
end
-- Availability is checked live so a DP -> SP switch can reveal the category immediately.
-- Short-circuit without building/logging the complete catalog for every sort button refresh.
function PickupHasCandidates(folder)
    if not PickupStyleAllowed() then return false end
    local st=GAMESTATE:GetCurrentStyle():GetStepsType()
    for _,song in ipairs(DDRSelectableSongs()) do
        local group=PickupFolder(song)
        if group and (not folder or folder==group) and (type(DDRStageCanSelect)~='function' or DDRStageCanSelect(song)) then
            local allowed=true
            for _,pn in ipairs(Players()) do
                if not PickupChooseSteps(song,pn,st,group) then allowed=false;break end
            end
            if allowed then return true end
        end
    end
    return false
end
function PickupSortBuild()
    local style=GAMESTATE:GetCurrentStyle(); local st=style and style:GetStepsType()
    local data={folders={},levels={},labels={[1]='FIRST STEP',[2]='NEXT STEP'},st=st,count=0}
    if not PickupStyleAllowed(st) then return data end
    local songs={}
    for _,song in ipairs(DDRSelectableSongs()) do songs[PickupSongKey(song)]=song end
    local master=GAMESTATE:GetMasterPlayerNumber()
    for index,folder in ipairs({'FIRST','NEXT'}) do
        local list={}
        for _,row in ipairs(PickupCatalog()[folder]) do
            local song=songs[row.key]
            if not song then Log('missing folder='..folder..' key='..row.key)
            else
                local allowed=true
                for _,pn in ipairs(Players()) do if not PickupChooseSteps(song,pn,st,folder) then allowed=false end end
                local steps=allowed and PickupChooseSteps(song,master,st,folder)
                if steps then list[#list+1]={song=song,steps=steps,diff=steps:GetDifficulty(),key=row.key,ord=#list+1,meter=index,pickup=folder} end
            end
        end
        if #list>0 then
            data.levels[#data.levels+1]=index;data.folders[index]=list;data.count=data.count+#list
        end
        Log('catalog '..folder..' count='..#list..' limit='..PickupLimit(master,folder))
    end
    return data
end
function PickupDescription(label)
    local folder=label=='FIRST STEP' and 'FIRST' or (label=='NEXT STEP' and 'NEXT')
    if not folder then return nil end
    return ThemeLStr('Pickup',folder)
end
function PickupSortGo()
    SOUND:PlayOnce(THEME:GetPathS('MusicWheel','sort'))
    CUSTOM_SONG_CATEGORY='CatPickup'; SetPendingCategory('CatPickup'); SelectQuickMark('pickup')
    SELECT_MUSIC_QUICK_OUT=true
    local top=SCREENMAN:GetTopScreen();top:SetNextScreenName('ScreenSelectLevel');top:StartTransitioningScreen('SM_GoToNextScreen')
    return true
end
function PickupResetSession()
    guestProgress={};initialApplied=false;PICKUP_SORT_LAST=nil;PICKUP_INITIAL_FOLDER=nil
end
function PickupInitialWanted()
    if initialApplied or not PickupStyleAllowed() then return false end
    if (tonumber(ManualExtraStageLevel) or 0)>0 then return false end
    for _,pn in ipairs(Players()) do
        local d=Data(pn)
        if Guest(pn) or (d and d.PickupFirstPlayPending) then return true end
    end
    return false
end
function PickupApplyInitial()
    if not PickupInitialWanted() or not PickupHasCandidates() then return false end
    initialApplied=true;PICKUP_INITIAL_FOLDER=true;GUEST_SORT_APPLIED=true
    PROFILE_SELECT_RESTORE=nil;PROFILE_SELECT_RESTORE_APPLIED=true
    PENDING_CATEGORY,MODEMENU_PENDING=nil,nil;CUSTOM_SONG_CATEGORY='CatPickup'
    for _,pn in ipairs(Players()) do
        local d=Data(pn)
        if Guest(pn) or (d and d.PickupFirstPlayPending) then
            GAMESTATE:SetPreferredDifficulty(pn,'Difficulty_Beginner')
        end
        if d and d.PickupFirstPlayPending then d.PickupFirstPlayPending=nil;SaveDDRProfileData(pn,d) end
    end
    Log('initial FIRST STEP');return true
end
function PickupRecordClears()
    if (type(GuestHowToPlayArmed)=='function' and GuestHowToPlayArmed()) or (type(LCYLIsPlaying)=='function' and LCYLIsPlaying()) then return end
    local stats=STATSMAN:GetCurStageStats()
    for _,pn in ipairs(Players()) do
        local pss=stats and stats:GetPlayerStageStats(pn)
        local auto=type(WasAutoplayUsed)=='function' and WasAutoplayUsed(pn)
        if pss and not auto and Call(pss,'GetFailed')==false then
            local highest=PickupHighestClear(pn)
            local best=highest
            -- A passed course may contain the qualifying chart before its final song.
            local played=Call(pss,'GetPlayedSteps') or {GAMESTATE:GetCurrentSteps(pn)}
            for _,steps in ipairs(played) do
                if steps and DIFF[steps:GetDifficulty()]
                    and (steps:GetStepsType()=='StepsType_Dance_Single' or steps:GetStepsType()=='StepsType_Dance_Double') then
                    best=math.max(best,steps:GetMeter())
                end
            end
            if best>highest then
                if Guest(pn) then guestProgress[pn]=best
                else
                    local d=Data(pn);d.PickupHighestClear=best
                    if SaveDDRProfileData(pn,d)~=true then Log('clear-save-failed pn='..tostring(pn)) end
                    progress[Id(pn)]=best
                end
                Log('clear pn='..tostring(pn)..' highest='..best..' unlocked='..tostring(best>=7))
            end
        end
    end
end
