-- Blocking modal for the first ON activation. The system layer drives the job.
local TOP_NAME="ScreenLevelConvertPrepare"
local FAIL_DISPLAY_SECONDS=3
local function Japanese() return THEME:GetCurLanguage()=="jp_" or THEME:GetCurLanguage()=="ja" end
local function Text(key, fallback)
    if type(LevelConvertGroups)=="table" and type(LevelConvertGroups.Text)=="function" then return LevelConvertGroups.Text(key,fallback) end
    return fallback
end
local panel=Def.ActorFrame{
    Name="LevelConvertPreparePanel",
    OnCommand=function(self)
        local top=SCREENMAN:GetTopScreen()
        if not top or top:GetName()~=TOP_NAME then return end
        local previous={}
        for _,pn in ipairs({PLAYER_1,PLAYER_2}) do
            previous[pn]=SCREENMAN:get_input_redirected(pn)
            SCREENMAN:set_input_redirected(pn,true)
        end
        local callback=function() return true end
        top:AddInputCallback(callback)
        local cleaned,failedAt=false,nil
        local function Cleanup()
            if cleaned then return end
            cleaned=true
            top:RemoveInputCallback(callback)
            for _,pn in ipairs({PLAYER_1,PLAYER_2}) do SCREENMAN:set_input_redirected(pn,previous[pn]) end
            self:SetUpdateFunction(nil)
        end
        self._levelConvertCleanup=Cleanup
        self:SetUpdateFunction(function()
            if SCREENMAN:GetTopScreen()~=top then return end
            local state=type(LevelConvertNativeShadowState)=="function" and LevelConvertNativeShadowState() or nil
            local done=type(LevelConvertNativePreparationDone)~="function" or LevelConvertNativePreparationDone()
            local ready=state and state.ready
            local saveFailed=ready and state.errors and #state.errors>0
            local warning=done and (not ready or saveFailed)
            local progress=self:GetChild("Progress")
            if progress then
                if saveFailed then
                    progress:settext(Text("CacheSaveFailed",Japanese() and "保存できませんでした。今回の計算結果で続行します。" or "Cache save failed. Using this session's results."))
                elseif done and not ready then
                    progress:settext(Text("PrepareFailed",Japanese() and "準備に失敗しました。従来の算出方法で続行します。" or "Preparation failed. Using the previous calculation."))
                else
                    progress:settext(string.format("%d / %d",state and state.completed or 0,state and state.total or 0))
                end
            end
            if warning then failedAt=failedAt or GetTimeSinceStart() end
            if done and (not warning or GetTimeSinceStart()-failedAt>=FAIL_DISPLAY_SECONDS) and not top:IsTransitioning() then
                Cleanup()
                if type(LevelConvertNativeModalFinished)=="function" then LevelConvertNativeModalFinished() end
                Trace("[LevelConvertNative] modal complete ready="..tostring(ready))
                top:StartTransitioningScreen("SM_GoToNextScreen")
            end
        end)
    end,
    OffCommand=function(self) if self._levelConvertCleanup then self._levelConvertCleanup() end end,
    CancelCommand=function(self) if self._levelConvertCleanup then self._levelConvertCleanup() end end,
    Def.Quad{
        InitCommand=function(self) self:FullScreen():diffuse(color("0,0,0,0.95")) end
    },
    LoadFont("Common Normal")..{
        InitCommand=function(self)
            self:xy(SCREEN_CENTER_X,SCREEN_CENTER_Y-36):zoom(0.65):strokecolor(Color.Black)
            self:settext(Text("PrepareTitle",Japanese() and "LEVEL CONVERT キャッシュを作成しています" or "Preparing LEVEL CONVERT cache"))
        end
    },
    LoadFont("Common Normal")..{
        Name="Progress",
        InitCommand=function(self) self:xy(SCREEN_CENTER_X,SCREEN_CENTER_Y+16):zoom(0.65):maxwidth((SCREEN_WIDTH-40)/0.65):strokecolor(Color.Black):settext("0 / 0") end
    }
}
-- ScreenWithMenuElements flattens the decorations root; keep the controller in a child.
return Def.ActorFrame{panel}
