-- ScreenSystemLayer owns this worker, not the current menu screen.
-- Cooperative Lua work only: no separate thread and no gameplay-time parsing.
local started,doneAt,lastScreen=false,nil,nil
local BUSY_SCREEN="ScreenLevelConvertPrepare"
local modalQueued=false
local seenRevision=nil
local seenStartFunction=nil
local reloadPending=false
local function Name()
    local top=SCREENMAN:GetTopScreen()
    return top and top:GetName() or ""
end
local function Log(message) Trace("[LevelConvertNative] "..message) end
local function BusyGameplay(name)
    return name:match("^ScreenGameplay")~=nil or name=="ScreenDemonstration" or name=="ScreenHowToPlay"
end
return Def.ActorFrame{
    Name="LevelConvertWorker",
    -- The system overlay gets Init, but not the menu screen's On command.
    InitCommand=function(self)
        if type(LevelConvertNativeShadowStart)~="function" or type(LevelConvertNativeShadowTick)~="function"
            or type(LevelConvertNativeShadowState)~="function" or type(LevelConvertEnabled)~="function"
            or type(LevelConvertNativeModalRequested)~="function"
            or type(LevelConvertNativePreparationRevision)~="function"
            or type(LevelConvertNativeSongsReloaded)~="function" then
            Log("worker unavailable: restart required") return
        end
        self:SetUpdateFunction(function(actor)
            local name=Name()
            if name=="" then return end -- no initialized top screen yet
            -- 譜面ごとのログを件数の 1 行にまとめる(2026-10-30。Scripts が古ければ何もしない)
            if type(LevelConvertNativeChartLogFlush)=="function" then LevelConvertNativeChartLogFlush() end
            if name=="ScreenReloadSongs" then
                if not reloadPending and ResetCourseWarmup then ResetCourseWarmup() end
                reloadPending=true
                return -- engine is replacing Song/Steps objects; never parse here
            end
            if reloadPending then
                reloadPending=false
                LevelConvertNativeSongsReloaded()
            end
            -- A language/theme-script reload replaces the job functions and their
            -- private state, but can retain this system-layer actor. Revision 0
            -- in the new Lua module is not the completed revision 0 from before.
            if seenStartFunction~=LevelConvertNativeShadowStart then
                seenStartFunction=LevelConvertNativeShadowStart
                seenRevision=nil
                started=false doneAt=nil lastScreen=nil modalQueued=false
                Log("worker module changed; reset completion")
            end
            local revision=LevelConvertNativePreparationRevision()
            if revision~=seenRevision then
                seenRevision=revision
                started=false doneAt=nil lastScreen=nil modalQueued=false
            end
            if not LevelConvertEnabled() then return end -- OFF must not create or update caches
            if LevelConvertNativeModalRequested() and name~=BUSY_SCREEN then
                local top=SCREENMAN:GetTopScreen()
                if not modalQueued and not top:IsTransitioning() then
                    modalQueued=true
                    SCREENMAN:AddNewScreenToTop(BUSY_SCREEN)
                end
                return -- show the modal before doing any potentially slow initialization
            end
            modalQueued=false
            if not started then
                if BusyGameplay(name) then return end
                started=true
                Log("worker start screen="..name)
                LevelConvertNativeShadowStart()
            end
            local state=LevelConvertNativeShadowState()
            if not doneAt and name~=lastScreen then
                lastScreen=name
                Log(string.format("worker screen=%s completed=%d/%d paused=%s",name,
                    state and state.completed or 0,state and state.total or 0,tostring(BusyGameplay(name))))
            end
            if not doneAt then
                local done=false
                if not BusyGameplay(name) then done=LevelConvertNativeShadowTick(name==BUSY_SCREEN and 0.004 or 0.002) end
                if done then doneAt=GetTimeSinceStart() end
                state=LevelConvertNativeShadowState()
            end
            -- Remain idle after completion so OFF -> ON can still be handled in this session.
        end)
    end,
    -- Only the system layer going away stops work; ordinary menu changes do not.
    OffCommand=function(self) self:SetUpdateFunction(nil) end
}
