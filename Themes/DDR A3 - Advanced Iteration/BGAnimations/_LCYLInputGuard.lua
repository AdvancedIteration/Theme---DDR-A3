-- Native evaluation must not receive the same Start used by an LCYL popup.
-- SystemLayer callbacks run before native screen input in both target engines.
local installed
local KEY = "LCYL_INPUT_GUARD"
return Def.ActorFrame{
    InitCommand=function(self)
        self:SetUpdateFunction(function(actor)
            if not installed then actor:playcommand("Install") end
        end)
    end,
    InstallCommand=function(self)
        local screen = self:GetParent()
        for _ = 1, 8 do
            if not screen or screen:GetName() == "ScreenSystemLayer" then break end
            screen = screen:GetParent()
        end
        assert(screen and screen:GetName() == "ScreenSystemLayer"
            and type(screen.AddInputCallback) == "function", "LCYLInputGuard: SystemLayer input unavailable")
        local previous = _G[KEY]
        if previous then
            -- A display/theme reload may already have destroyed the old SystemLayer.
            local ok = pcall(function() previous.screen:RemoveInputCallback(previous.callback) end)
            if not ok then Trace("[LCYLInputGuard] [InputGuardRebind] previous SystemLayer unavailable; installing current layer") end
        end
        local function Filter(event)
            local input = _G.LCYL_POPUP_INPUT
            local top = SCREENMAN:GetTopScreen()
            if not input or top ~= input.screen or not top
                or not top:GetName():match("^ScreenEvaluation") or top:IsTransitioning() then return false end
            return input.callback(event) == true
        end
        screen:AddInputCallback(Filter)
        installed = { screen = screen, callback = Filter }
        _G[KEY] = installed
        Trace("[LCYLInputGuard] installed before native evaluation input")
    end,
    OffCommand=function()
        if installed then pcall(function() installed.screen:RemoveInputCallback(installed.callback) end) end
        if _G[KEY] == installed then
            _G[KEY] = nil
            _G.LCYL_POPUP_INPUT = nil
        end
    end,
}
