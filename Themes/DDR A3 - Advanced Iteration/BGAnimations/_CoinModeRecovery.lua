local waiting = {
    ScreenTitleMenu=true, ScreenTitleJoin=true, ScreenCompany=true,
    ScreenLogo=true, ScreenDemonstration=true, ScreenHowToPlay=true,
    ScreenWarning=true,
}
local layer, callback, requested

local function CanOpen()
    local mode = GAMESTATE:GetCoinMode()
    if mode ~= "CoinMode_Free" and mode ~= "CoinMode_Pay" then return nil end
    if GAMESTATE:IsDemonstration() then return SCREENMAN:GetTopScreen() end
    local screen = SCREENMAN:GetTopScreen()
    if screen and waiting[screen:GetName()] then return screen end
end

return Def.Actor {
    InitCommand=function(self) self:queuecommand("Bind") end,
    BindCommand=function(self)
        layer = self:GetParent()
        while layer and layer:GetName() ~= "ScreenSystemLayer" do layer = layer:GetParent() end
        if not layer then return end
        callback = function(event)
            local button = event and event.DeviceInput and event.DeviceInput.button
            local key = tostring(button or (event and event.button) or ""):lower()
            if not event or event.type ~= "InputEventType_FirstPress"
                or (key ~= "devicebutton_f10" and key ~= "f10") then return false end
            requested = CanOpen()
            if not requested then return false end
            self:queuecommand("OpenService")
            return true
        end
        layer:AddInputCallback(callback)
        Trace("[CoinModeRecovery] F10 handler installed")
    end,
    OpenServiceCommand=function()
        local screen = CanOpen()
        if screen and screen == requested then
            Trace("[CoinModeRecovery] F10 from " .. screen:GetName())
            SCREENMAN:SetNewScreen("ScreenOptionsService")
        end
        requested = nil
    end,
    OffCommand=function()
        if layer and callback then pcall(function() layer:RemoveInputCallback(callback) end) end
    end
}
