return Def.ActorFrame {
	Def.Quad{
		InitCommand=function(s) s:diffuse(Color("White")):FullScreen():diffusealpha(1) end,
		OnCommand=function(s) s:sleep(0.9):linear(0.25):diffusealpha(0) end,
	};
	LoadActor("pane.png")..{ 
		InitCommand=function(s) s:Center():zoom(math.min(635*0.9/s:GetWidth(),453*0.9/s:GetHeight())):diffusealpha(0) end, 
		OnCommand=function(s) s:sleep(1):linear(0.25):diffusealpha(1) end,
		SOUND:StopMusic()
	};
};
