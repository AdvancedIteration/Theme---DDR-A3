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
local t=Def.ActorFrame {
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
	}
-- One second per licence. The existing system layer owns credits and ONLINE.
for index=1,18 do
 local start=13+index-1
 t[#t+1]=Def.Sprite{
  Texture=string.format("Licence%02d.png",index),
  InitCommand=function(s) s:FullScreen():diffusealpha(0) end,
  OnCommand=function(s)
   if not cancelled then s:sleep(start):linear(.17):diffusealpha(1):sleep(.66):linear(.17):diffusealpha(0) end
  end,
 }
end
return t
