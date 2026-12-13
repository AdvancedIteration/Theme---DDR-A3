-- The title may be prepared/persisted while ScreenInit is still on top.
-- Bind to the actual visible title on update, never to the preparation screen.
local screen,callback,elapsed,leaving
local function unbind()
    if screen and callback then pcall(function() screen:RemoveInputCallback(callback) end) end
    screen,callback=nil,nil
end
local title=Def.ActorFrame {
    OnCommand=function(self)
        unbind();elapsed=0;leaving=false
        self:SetUpdateFunction(function(_,dt)
            local top=SCREENMAN:GetTopScreen()
            if not top or top:GetName()~="ScreenTitleJoin" or leaving then return end
            if top~=screen then
                unbind();screen=top;elapsed=0
                callback=function(event)
                    if event and event.type=="InputEventType_FirstPress" then elapsed=0 end
                    return false
                end
                screen:AddInputCallback(callback)
            end
            if CARD_BUSY then elapsed=0;return end
            elapsed=elapsed+dt
            if elapsed>=20 then
                leaving=true
                Trace("[ArcadePay] idle title -> ScreenLogo")
                SCREENMAN:SetNewScreen("ScreenLogo")
            end
        end)
    end,
    OffCommand=function(self) self:SetUpdateFunction(nil);unbind() end,
}

return Def.ActorFrame{title,DDRSideSound.TitleActor()}
