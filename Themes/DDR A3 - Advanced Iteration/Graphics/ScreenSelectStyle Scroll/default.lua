local Style = Var("GameCommand"):GetName()

local lastVisual
return Def.ActorFrame{
    InitCommand=function(self) self:SetUpdateFunction(function(a)
        local style=type(DDRPayVisualStyle)=="function" and DDRPayVisualStyle() or nil
        if style and style~=lastVisual then
            lastVisual=style
            a:GetChild("StyleContents"):playcommand(style:lower()==Style:lower() and "GainFocus" or "LoseFocus")
        end
    end) end,
    ArcadePayVisualStyleMessageCommand=function(self,p)
        if lastVisual==p.Style then return end
        lastVisual=p.Style
        self:GetChild("StyleContents"):playcommand(p.Style:lower()==Style:lower() and "GainFocus" or "LoseFocus")
    end,
	LoadActor(Style)..{Name="StyleContents",
		OffCommand=function(self, param)
			self:smooth(0.1):zoom(0):diffusealpha(0)
		end;
	};
};