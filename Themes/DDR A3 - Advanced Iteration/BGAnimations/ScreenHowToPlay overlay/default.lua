-- Do not mutate the current song or player state during attract mode.
local song=FindLessonSong()
if not song then
	return Def.ActorFrame{OnCommand=function() SCREENMAN:SetNewScreen("ScreenDemonstration") end}
end
local elapsed=0
local function now() return elapsed end
local language=SystemLanguage()
local FADE_OUT_AT,FADE_OUT_SEC=39.8,1.2
-- Both tracks share the same start command and native audio fade.
local jp=language=="jp_"
local delay=jp and 1/60 or 0
local separate=LessonNeedsVoice(song,true)
local tracks=separate and {"Backing","Voice"} or {"Backing"}
local audio=Def.ActorFrame{
	Def.Sound{Name="Backing",File=song:GetMusicPath()},
	OnCommand=function(s)
		for _,name in ipairs(tracks) do
			local sound=s:GetChild(name):get()
			sound:SetParam("LengthSeconds",40.748-delay)
			sound:SetParam("FadeSeconds",jp and 2.4 or 1.65)
		end
		s:sleep(delay):queuecommand("StartLessonAudio")
	end,
	StartLessonAudioCommand=function(s)
		s:GetChild("Backing"):play()
		if separate then s:GetChild("Voice"):play() end
	end,
	OffCommand=function(s)
		s:stoptweening()
		s:GetChild("Backing"):stop()
		if separate then s:GetChild("Voice"):stop() end
	end,
}
if separate then audio[#audio+1]=Def.Sound{Name="Voice",File=LessonCaptionRoot()..LessonVoiceFile(language)} end
local t=Def.ActorFrame{
	OnCommand=function(s)
		s:SetUpdateFunction(function(self,dt) elapsed=elapsed+dt end)
	end,
	audio,
	LessonScene(now),
	LoadActor("Guide.lua",now),
	LoadActor(LessonCaptionRoot().."default.lua","demo",language,now,Model()),

}

-- 入場の白フェード / 終わりの白フェード
t[#t+1] = Def.Quad{
	InitCommand=function(s) s:diffuse(color("#ffffff")):FullScreen():diffusealpha(1) end,
	OnCommand=function(s) s:sleep(0.01):linear(0.25):diffusealpha(0) end,
}
t[#t+1] = Def.Quad{
	InitCommand=function(s) s:diffuse(color("#ffffff")):FullScreen():diffusealpha(0) end,
	OnCommand=function(s) s:sleep(FADE_OUT_AT):linear(FADE_OUT_SEC):diffusealpha(1) end,
}

-- PASELI / START などの飾りは他の画面と共通のものを使う
t[#t+1] = LoadActor(THEME:GetPathG("", "ArcadeDecorations"),"lesson")

return t
