local screen, callback
local labels = {
    ja = {"スティックやアナログ入力を動かしてください", "戻る / Esc：サービスメニュー"},
    ko = {"스틱 또는 아날로그 입력을 움직이세요", "뒤로 / Esc: 서비스 메뉴"},
    en = {"Move an analog stick or MIDI control", "Back / Esc: Service Menu"}
}
local words = labels[tostring(THEME:GetCurLanguage()):sub(1, 2)] or labels.en

return Def.ActorFrame {
    OnCommand = function(self)
        screen = SCREENMAN:GetTopScreen()
        callback = function(event)
            if event.type ~= "InputEventType_FirstPress" or screen:IsTransitioning() then
                return false
            end
            local button = event.DeviceInput and event.DeviceInput.button
            if event.GameButton ~= "Back" and button ~= "DeviceButton_escape" then
                return false
            end
            screen:SetNextScreenName("ScreenOptionsService")
            screen:StartTransitioningScreen("SM_GoToNextScreen")
            return true
        end
        screen:AddInputCallback(callback)
    end,
    OffCommand = function()
        if screen and callback then screen:RemoveInputCallback(callback) end
    end,
    Def.BitmapText {
        Font = "Common Normal",
        Text = words[1],
        InitCommand = function(self) self:xy(SCREEN_CENTER_X, SCREEN_CENTER_Y):shadowlength(2) end,
        AnalogInputMessageCommand = function(self, params)
            local value = tonumber(params.Value)
            if value and math.abs(value) > 0.01 then
                self:settext(string.format("%s  /  %s  /  %.3f",
                    tostring(params.Device), tostring(params.Button), value))
            end
        end
    },
    Def.BitmapText {
        Font = "Common Normal",
        Text = words[2],
        InitCommand = function(self) self:xy(SCREEN_CENTER_X, SCREEN_CENTER_Y + 80):shadowlength(2) end
    }
}
