-- Native pilot: On uses verified automatic results; Shadow preserves old meters.
LEVEL_CONVERT_NATIVE_MODE=LEVEL_CONVERT_NATIVE_MODE or "On"
local state,finished,lastReport=nil,false,-1
local modalRequested=false
local revision=0
-- 譜面ごとに 1 回だけログを出す印。OutFox は同じ Steps でも呼ぶたび別の Lua オブジェクトを返すので、
-- オブジェクトを鍵にすると毎回初回扱いになる(2026-10-30: 選曲画面を作るたび 1,500 行超)。文字列を鍵にする
local compared={}
local function ComparedKey(song,step)
    local ok,key=pcall(function()
        return (song and song:GetSongDir() or "?").."|"..tostring(step:GetStepsType()).."|"..tostring(step:GetDifficulty()).."|"..tostring(step:GetDescription())
    end)
    return ok and key or nil
end
local base=THEME:GetCurrentThemeDirectory().."Data/LevelConvert/"
local function Log(message) Trace("[LevelConvertNative] "..message) end
-- 譜面ごとの use / compare のログ(2026-10-30): 1 起動で約 2,700 行になっていたので、種類ごとに最初の
-- CHART_LOG_SAMPLES 件だけ書き、残りは数える。呼び出しが CHART_LOG_FLUSH_SEC 途切れたら件数を 1 行にまとめる
local CHART_LOG_SAMPLES=3
local CHART_LOG_FLUSH_SEC=1
local chartLog={counts={},last=0}
local function ChartLog(kind,message)
    local n=(chartLog.counts[kind] or 0)+1
    chartLog.counts[kind]=n
    chartLog.last=GetTimeSinceStart()
    if n<=CHART_LOG_SAMPLES then Log(message) end
end
local function ChartLogFlush(force)
    if next(chartLog.counts)==nil then return end
    if not force and GetTimeSinceStart()-chartLog.last<CHART_LOG_FLUSH_SEC then return end
    local parts={}
    for kind,n in pairs(chartLog.counts) do parts[#parts+1]=kind.."="..n end
    table.sort(parts)
    Log("charts "..table.concat(parts," ").." (各 "..CHART_LOG_SAMPLES.." 件まで個別に表示)")
    chartLog.counts={}
end
-- 準備が終わると Tick は呼ばれないので、_LevelConvertWorker.lua の毎フレームから呼ぶ
function LevelConvertNativeChartLogFlush() ChartLogFlush(false) end
local function Load(name)
    local ok,value=pcall(dofile,base..name..".lua")
    if not ok or type(value)~="table" then error("module load failed: "..name.." / "..tostring(value)) end
    return value
end
function LevelConvertNativeShadowState() return state end
-- Includes initialization failure, so the CAUTION gate cannot trap the player.
function LevelConvertNativePreparationDone()
    return finished or (state and (state.ready or state.failed)) or false
end
function LevelConvertNativeModalRequested() return modalRequested end
function LevelConvertNativeModalFinished() modalRequested=false end
function LevelConvertNativePreparationRevision() return revision end
local function Recheck(reason)
    revision=revision+1
    state=nil finished=false lastReport=-1
    ChartLogFlush(true)
    compared={}
    if type(LevelConvertClearJudgeCache)=="function" then LevelConvertClearJudgeCache() end
    if type(LevelConvertClearMeterCache)=="function" then LevelConvertClearMeterCache() end
    Log("recheck revision="..revision.." reason="..reason)
end
function LevelConvertNativeSettingChanged(enabled, reason)
    if not enabled then modalRequested=false return end
    -- A ready job is not proof that Songs still have the same contents.
    Recheck(reason or "OFF -> ON") modalRequested=true
end
function LevelConvertNativeSongsReloaded()
    Recheck("Songs reload")
    modalRequested=type(LevelConvertEnabled)=="function" and LevelConvertEnabled() or false
end
function LevelConvertNativeShadowStart()
    if state or finished then return end
    local ok,err=pcall(function()
        local core=Load("LevelConvertNative") local model=Load("LevelConvertNativeModel")
        local cache=Load("LevelConvertNativeCache") local io=Load("LevelConvertNativeIO")
        local file=RageFileUtil.CreateRageFile()
        local text
        local readOK,readErr=pcall(function()
            assert(file:Open(base.."LevelConvertNativeModel.lua",1),"model unavailable") text=file:Read()
        end)
        pcall(function() file:Close() end) pcall(function() file:destroy() end)
        assert(readOK and type(text)=="string",tostring(readErr))
        assert(type(LevelConvertJudge)=="function","target predicate unavailable: restart required")
        if type(LevelConvertClearJudgeCache)=="function" then LevelConvertClearJudgeCache() end
        local paths,byDirectory,counts=io.SelectedFiles(SONGMAN:GetAllSongs(),LevelConvertJudge)
        state=cache.New(core,model,cache.Signature(text),io.Storage())
        state.byDirectory=byDirectory
        state:Start(paths,io.ReadSource)
        Log(string.format("prepare start files=%d targetSongs=%d allSongs=%d mode=%s revision=%d",
            #paths,counts.targets,counts.songs,tostring(LEVEL_CONVERT_NATIVE_MODE),revision))
    end)
    if not ok then state=nil finished=true Log("start failed: "..tostring(err)) end
end

local styles={StepsType_Dance_Single="dance-single",StepsType_Dance_Double="dance-double"}
local diffs={Difficulty_Beginner=0,Difficulty_Easy=1,Difficulty_Medium=2,Difficulty_Hard=3,Difficulty_Challenge=4}
local function Path(path)
    return (path or ""):gsub("\\","/"):gsub("^/",""):lower()
end
function LevelConvertNativeLookup(song,step)
    if not state or not state.ready then return nil,"not prepared" end
    if not song or not step then return nil,"no song/step" end
    if type(step.IsAutogen)~="function" or step:IsAutogen() then return nil,"autogen or unknown" end
    local style=styles[step:GetStepsType()] local diff=diffs[step:GetDifficulty()]
    if not style or diff==nil then return nil,"unsupported slot" end
    local dir=Path(song:GetSongDir()) if dir:sub(-1)~="/" then dir=dir.."/" end
    local selected=state.byDirectory[dir]
    if not selected then return nil,"source not selected" end
    local actual=Path(step:GetFilename())
    if actual=="" then return nil,"empty engine filename" end
    local expected=Path(selected)
    if actual:find("/",1,true) then
        if actual~=expected then return nil,"engine filename differs: "..actual end
    elseif actual~=expected:match("([^/]+)$") then return nil,"engine filename differs: "..actual end
    local result=state:Lookup(selected,style,diff)
    if not result then return nil,"excluded or ambiguous chart" end
    return result,selected.." / "..style..":"..diff
end
-- Read-only, one-song preview for UNSAVED targets, including when conversion is OFF.
-- Reuse prepared results first. Otherwise run the same parser/model in an isolated,
-- coroutine-driven cache with memory-only storage; never change the global job/prefs.
function LevelConvertNativePreviewStart(song)
    local job={song=song,rows={sp={},dp={}},ready=false,legacy=false}
    for _,step in ipairs(song:GetAllSteps() or {}) do
        local kind,diff=styles[step:GetStepsType()],diffs[step:GetDifficulty()]
        local style=kind=="dance-single" and "sp" or kind=="dance-double" and "dp" or nil
        local auto=type(step.IsAutogen)=="function" and step:IsAutogen()
        if style and diff~=nil and not auto then
            local slot=job.rows[style][diff+1]
            if slot then slot.ambiguous=true
            else job.rows[style][diff+1]={step=step,before=step:GetMeter(),diff=diff} end
        end
    end
    local needsSource=false
    for _,rows in pairs(job.rows) do
        for _,row in pairs(rows) do
            if not row.ambiguous then
                local ok,result=pcall(LevelConvertNativeLookup,song,row.step)
                if ok and result then row.result=result else needsSource=true end
            end
        end
    end
    if needsSource then
        local ok,err=pcall(function()
            local io=Load("LevelConvertNativeIO")
            local paths=io.SelectedFiles({song},function() return true end)
            if #paths~=1 then error("preview source unavailable or ambiguous") end
            job.path=paths[1]
            local core,model,cache=Load("LevelConvertNative"),Load("LevelConvertNativeModel"),Load("LevelConvertNativeCache")
            job.cache=cache.New(core,model,"read-only-preview",{read=function() return nil end,write=function() return true end})
            job.cache:Start(paths,io.ReadSource)
        end)
        if not ok then job.error=tostring(err) job.cache=nil end
    end
    return job
end
function LevelConvertNativePreviewTick(job,budget)
    if not job or job.ready then return true end
    if job.cache and not job.cache.ready and not job.cache.failed then
        local begun=GetTimeSinceStart()
        repeat job.cache:Tick()
        until job.cache.ready or job.cache.failed or GetTimeSinceStart()-begun>=math.max(.0005,math.min(budget or .002,.004))
        if not job.cache.ready and not job.cache.failed then return false end
    end
    for style,rows in pairs(job.rows) do
        for _,row in pairs(rows) do
            if not row.ambiguous then
                local result=row.result
                if not result and job.cache and job.cache.ready then
                    -- Use the engine filename checks from the production lookup.
                    local actual,expected=Path(row.step:GetFilename()),Path(job.path)
                    if actual==expected or actual==expected:match("([^/]+)$") then
                        result=job.cache:Lookup(job.path,style=="sp" and "dance-single" or "dance-double",row.diff)
                    end
                end
                if result and result.automatic and type(result.level)=="number" and result.level%1==0 and result.level>=1 and result.level<=20 then
                    row.after=result.level
                elseif type(LevelConvertNativeOriginalCalc)=="function" then
                    local ok,value=pcall(LevelConvertNativeOriginalCalc,job.song,row.step)
                    if ok and type(value)=="number" and value==value and value%1==0 and value>=1 and value<=20 then
                        row.after=value job.legacy=true
                    end
                end
            end
        end
    end
    job.ready=true
    return true
end

LevelConvertNativeOriginalCalc=LevelConvertNativeOriginalCalc or LevelConvertCalc
if type(LevelConvertNativeOriginalCalc)=="function" then
    function LevelConvertCalc(song,step)
        -- Guard direct callers and the old-calculator fallback as well as the display path.
        if type(LevelConvertAlreadyModern)=="function" and LevelConvertAlreadyModern(song,step) then return step:GetMeter() end
        -- Preparation may still be running. Do not flood logs or
        -- consume the one-time comparison before the data is ready.
        if not state or not state.ready then return LevelConvertNativeOriginalCalc(song,step) end
        local ok,result,detail=pcall(LevelConvertNativeLookup,song,step)
        local useNew=LEVEL_CONVERT_NATIVE_MODE=="On" and ok and result and result.automatic
            and type(result.level)=="number" and result.level%1==0 and result.level>=1 and result.level<=20
        local key=step and ComparedKey(song,step)
        if useNew then
            if key and not compared[key] then
                compared[key]=true
                ChartLog("use",string.format("use new=%d value=%.4f %s",result.level,result.value,detail))
            end
            return result.level
        end
        local old=LevelConvertNativeOriginalCalc(song,step)
        if key and not compared[key] then
            compared[key]=true
            if ok and result then
                ChartLog("compare",string.format("compare old=%s new=%d value=%.4f automatic=%s %s",
                    tostring(old),result.level,result.value,tostring(result.automatic),detail))
            elseif not (ok and detail=="source not selected") then
                -- 変換の対象外のグループ(source not selected)は正常なので出さない
                ChartLog("unavailable","compare unavailable: "..tostring(ok and detail or result))
            end
        end
        return old
    end
end
function LevelConvertNativeShadowTick(budget)
    if not state or finished then return true end
    budget=math.max(0.0005,math.min(tonumber(budget) or 0.004,0.004))
    local begun=GetTimeSinceStart()
    repeat
        state:Tick()
    until state.ready or state.failed or GetTimeSinceStart()-begun>=budget
    if state.completed~=lastReport and (state.completed%100==0 or state.ready or state.failed) then
        lastReport=state.completed
        Log(string.format("progress=%d/%d calculated=%d reused=%d",state.completed,state.total,state.calculated,state.reused))
    end
    if state.ready or state.failed then
        finished=true
        if state.ready and type(LevelConvertClearMeterCache)=="function" then LevelConvertClearMeterCache() end
        local charts,review,sourceErrors=0,0,0
        for _,file in pairs(state.files) do
            if file.error and file.error~="" then sourceErrors=sourceErrors+1 end
            for _,r in pairs(file.charts) do charts=charts+1 if not r.automatic then review=review+1 end end
        end
        Log(string.format("done ready=%s failed=%s files=%d charts=%d review=%d sourceErrors=%d saveErrors=%d generation=%d calculated=%d reused=%d relocated=%d saves=%d",
            tostring(state.ready),tostring(state.failed),state.completed,
            charts,review,sourceErrors,#state.errors,state.generation,state.calculated,state.reused,state.relocated,state.saves))
        for _,err in ipairs(state.errors) do Log(tostring(err)) end
    end
    return finished
end
