local loader
if IsGoldenLeague() then
	loader = "GoldenLeague"
else
	loader = "Normal"
end
local AnimationSleep = 0

-- DDR SELECTION(段階 9。2026-09-17): 版の FAILED があれば A3 の failed(ドア / RED / FAILED / 音)は出さない
local SKIN_FAILED = (type(DDRSelectionEndPath) == "function") and DDRSelectionEndPath("failed") or nil
if SKIN_FAILED then
	Trace("[DDRSelection] FAILED は版のもの: " .. SKIN_FAILED)
	return Def.ActorFrame{ LoadActor(SKIN_FAILED) }
end

return Def.ActorFrame{
	Def.ActorFrame{
		StartTransitioningCommand=function(s) s:sleep(AnimationSleep+0.035):queuecommand("Play") end,
		PlayCommand=function(s) SOUND:PlayOnce(THEME:GetPathS("","DoorClose")) end,
	};
	Def.ActorFrame{
		StartTransitioningCommand=function(s) s:sleep(AnimationSleep+0.035):queuecommand("Play") end,
		PlayCommand=function(s) SOUND:PlayOnce(THEME:GetPathS("","DoorFailed")) end,
	};
	LoadActor(loader); 
	
	Def.Sprite{
		Texture=THEME:GetPathG("","_shared/message/RED"),
		InitCommand=cmd(x,_screen.cx;y,_screen.cy;blend,Blend.Add);
		OnCommand=function(s) s:diffusealpha(0):zoom(1):sleep(AnimationSleep+0.035):linear(0.264):diffusealpha(1):zoom(0.667) end,
	};
	Def.Sprite{
		Texture=THEME:GetPathG("","_shared/message/FAILED"),
		InitCommand=function(s) s:diffusealpha(0):Center() end,
		OnCommand=function(s) 
			s:sleep(AnimationSleep+0.035):diffusealpha(1):zoom(0)
			s:linear(0.1):zoom(0.418)
			s:linear(0.1):diffusealpha(1):zoomx(0.62):zoomy(0.64)
			s:linear(0.1):diffusealpha(1):zoomx(0.69):zoomy(0.71)
			s:linear(0.1):zoom(0.667)
		end,
	};
	Def.Sprite{
		Texture=THEME:GetPathG("","_shared/message/FAILED"),
		InitCommand=function(s) s:diffusealpha(0):Center() end,
		OnCommand=function(s) 
			s:sleep(AnimationSleep+0.035):diffusealpha(0):zoom(0)
			s:linear(0.1):zoom(1.2)
			s:linear(0.1):diffusealpha(0.5):zoomx(0.62):zoomy(0.64)
			s:linear(0.1):diffusealpha(0.5):zoomx(0.72):zoomy(0.74)
			s:linear(0.1):diffusealpha(0):zoom(0.92)
		end,
	};
};