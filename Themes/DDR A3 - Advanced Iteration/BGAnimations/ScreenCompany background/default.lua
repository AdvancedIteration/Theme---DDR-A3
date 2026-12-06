local cancelled=false
local function cancel(s)
	if cancelled then return end
	cancelled=true
	s:stoptweening()
	s:RunCommandsOnChildren(function(child) child:stoptweening() end)
	local sound=s:GetChild("CompanySound")
	if sound then sound:stop() end
end
local function companyActive()
	local top=SCREENMAN:GetTopScreen()
	return top and top:GetName()=="ScreenCompany" and not CARD_BUSY
end
return Def.ActorFrame {
	InitCommand=function(s)
		cancelled=false
		s:SetUpdateFunction(function(self) if not companyActive() then cancel(self) end end)
	end,
	CardGoLoginMessageCommand=cancel,
	ScreenChangedMessageCommand=function(s) if not companyActive() then cancel(s) end end,
	OffCommand=cancel,
	Def.Sound{
		Name="CompanySound",
		File=THEME:GetPathS("ScreenCompany","Sound"),
		OnCommand=function(s) s:queuecommand("Play") end,
		PlayCommand=function(s) if not cancelled and companyActive() then s:play() end end,
	};
	Def.Quad{
		InitCommand=function(s) s:diffuse(color("#b60014")):FullScreen() end,
		OnCommand=function(s) s:sleep(4.5):linear(0.5):diffusealpha(0) end,
	};
	Def.Sprite{
		InitCommand=function(s) s:Center():diffusealpha(0) end,
		OnCommand=function(s) s:Load(THEME:GetPathB("ScreenCompany","background/KONAMI_1")):FullScreen()
			s:diffusealpha(0):linear(0.5):diffusealpha(1):sleep(4):linear(0.5):diffusealpha(0)
		end,
	};
	Def.Quad{
		InitCommand=function(s) s:diffuse(color("#ffffff")):FullScreen() end,
		OnCommand=function(s) s:diffusealpha(0):sleep(4):linear(0.5):diffusealpha(1) end,
	};
	Def.Sprite{
		InitCommand=function(s) s:Center():diffusealpha(0) end,
		OnCommand=function(s) s:Load(THEME:GetPathB("ScreenCompany","background/"..SystemLanguage().."BEMANI")):zoom(0.766)
			s:sleep(4):linear(0.5):diffusealpha(1):sleep(2):linear(0.5):diffusealpha(0)
		end,
	};
	Def.Sprite{
		InitCommand=function(s) s:Center():diffusealpha(0) end,
		OnCommand=function(s) s:Load(THEME:GetPathB("ScreenCompany","background/EAMUSEMENT")):zoom(0.6)
			s:sleep(7):linear(0.5):diffusealpha(1):sleep(2):linear(0.5):diffusealpha(0)
		end,
	};
	Def.Sprite{
		InitCommand=function(s) s:Center():diffusealpha(0) end,
		OnCommand=function(s) s:Load(THEME:GetPathB("ScreenCompany","background/"..SystemLanguage().."RSA")):zoom(0.667)
			s:sleep(10):linear(0.5):diffusealpha(1):sleep(2):linear(0.5):diffusealpha(0)
		end,
	};
	Def.Sprite{
		InitCommand=function(s) s:Center():diffusealpha(0) end,
		OnCommand=function(s) s:Load(THEME:GetPathB("ScreenCompany","background/THANK YOU")):FullScreen()
			s:sleep(12):linear(0.5):diffusealpha(1):sleep(3):linear(0.5):diffusealpha(0)
		end,
	};
};
