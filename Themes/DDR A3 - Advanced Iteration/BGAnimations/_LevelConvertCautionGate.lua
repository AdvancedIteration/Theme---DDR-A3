-- ScreenSystemLayer drives LEVEL CONVERT. Optional course work lives only here.
local DISPLAY_SECONDS=9
local CLOSE_LEAD_SECONDS=1.3
local SKIP_CLOSE_SECONDS=0.15
local function Log(message) Trace("[LevelConvertNative] caution "..message) end
local function Prepared()
    if type(LevelConvertEnabled)=="function" and not LevelConvertEnabled() then return true end
    if type(LevelConvertNativePreparationDone)~="function" then return true end
    return LevelConvertNativePreparationDone()
end
return Def.ActorFrame{
    Name="LevelConvertCautionGate",
    OnCommand=function(self)
        local top=SCREENMAN:GetTopScreen()
        if not top or top:GetName()~="ScreenCaution" then return end
        if not DDRPayCanEnterGameplay() then
            SCREENMAN:SetNewScreen("ScreenSelectStyle")
            return
        end
        -- Use animation time: engine-zeroed loading stalls must not consume display time.
        local elapsed=0
        local skip,leaving,releaseAt,reported=false,false,nil,false
        local callback, warm
        local function Cleanup()
            warm=nil
            if callback then top:RemoveInputCallback(callback) callback=nil end
            self:SetUpdateFunction(nil)
        end
        self._levelConvertCleanup=Cleanup
        callback=function(event)
            if not top:IsTransitioning() and event.type=="InputEventType_FirstPress" and event.GameButton=="Start" then
                skip=true
            end
            return false -- native Start is disabled by AllowStartToSkip=false
        end
        top:AddInputCallback(callback)
        self:SetUpdateFunction(function(_,delta)
            if SCREENMAN:GetTopScreen()~=top then return end
            elapsed=elapsed+math.max(0,tonumber(delta) or 0)
            if top:IsTransitioning() then return end
            local now=elapsed
            local ready=Prepared()
            if not ready then
                if not reported and (skip or now>=DISPLAY_SECONDS-CLOSE_LEAD_SECONDS) then
                    reported=true Log("waiting")
                end
                return
            end
            if not leaving and (skip or now>=DISPLAY_SECONDS-CLOSE_LEAD_SECONDS) then
                leaving=true
                warm=nil
                MESSAGEMAN:Broadcast("LevelConvertCautionLeave")
                releaseAt=skip and now+SKIP_CLOSE_SECONDS or math.max(DISPLAY_SECONDS,now+CLOSE_LEAD_SECONDS)
                if reported then Log("preparation finished; leaving") end
            end
            if not leaving and delta>0 and delta<0.05 and warm~=false and NewCautionCourseWarmup then
                if not warm then warm=NewCautionCourseWarmup() end
                local ok, done=pcall(warm)
                if not ok then Trace("[CourseWarm] stopped: "..tostring(done)) end
                if not ok or done then warm=false end
            end
            if leaving and now>=releaseAt then
                Cleanup()
                Log(string.format("advance displayed=%.3f",elapsed))
                top:StartTransitioningScreen("SM_GoToNextScreen")
            end
        end)
    end,
    OffCommand=function(self) if self._levelConvertCleanup then self._levelConvertCleanup() end end,
    CancelCommand=function(self) if self._levelConvertCleanup then self._levelConvertCleanup() end end
}
