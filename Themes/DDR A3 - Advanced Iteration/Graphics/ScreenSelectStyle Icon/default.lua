local t = Def.ActorFrame {};
local Style = Var("GameCommand"):GetName();

local lastVisual
local function ApplyVisual(self,style)
    if not style then return end
    local selected=style:lower()==Style:lower()
    self:stoptweening():diffusealpha(selected and 1 or 0):zoomy(selected and 1 or 0)
    local parent=self:GetParent()
    if parent and parent:GetName():lower():find("icon",1,true) then parent:stoptweening():diffusealpha(selected and 1 or 0):zoomy(selected and 1 or 0) end
    if lastVisual~=style then self:playcommand(selected and "GainFocus" or "LoseFocus"); lastVisual=style end
end
t.InitCommand=function(self) self:SetUpdateFunction(function(a)
    if type(DDRPayVisualStyle)=="function" then ApplyVisual(a,DDRPayVisualStyle()) end
end) end
t.ArcadePayVisualStyleMessageCommand=function(self,p) ApplyVisual(self,p.Style) end

--------------------------------------
t[#t+1] = Def.ActorFrame {
    LoadActor(Style) .. {
		InitCommand=cmd(zoom,0.667;xy,142,80);
		OnCommand=cmd();
		GainFocusCommand=cmd(diffusealpha,0;sleep,0.1;linear,0.1;diffusealpha,1);
		LoseFocusCommand=cmd(linear,0.1;diffusealpha,0);
	};
};

return t;
