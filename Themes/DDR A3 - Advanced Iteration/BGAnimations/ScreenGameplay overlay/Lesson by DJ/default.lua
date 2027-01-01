-- The caller supplies the time source. Only the A3 message art is theme-specific.
local mode,language,clock,model=...
local demo=mode=="demo"
local base=LessonCaptionRoot()
local w,h=demo and 1316 or 1280,demo and 720 or 700
local sx,sy=SCREEN_WIDTH/w,SCREEN_HEIGHT/h
local SUBS = {
	{ "IN THIS GAME" },
	{ "STEP ON THE ARROWS" },
	{ "FEEL THE RHYTHM" },
	{ "COM'ON" },
	{ "RIGHT!" },
	{ "LEFT!" },
	{ "UP! UP!" },
	{ "DOWN! DOWN!" },
	{ "UP! UP! UP!" },
	{ "SAY DOWN!", -10 },
	{ "OH YEAH! OH YEAH!" },
	{ "DON'T RETURN" },
	{ "COM'ON" },
	{ "RIGHT!" },
	{ "LEFT!" },
	{ "RIGHT! LEFT!" },
	{ "LEFT! RIGHT!" },
	{ "RIGHT! LEFT! LEFT!" },
	{ "LEFT! RIGHT! RIGHT!" },
	{ "I WANNA" },
	{ "RIGHT! RIGHT! LEFT! LEFT! RIGHT! LEFT! RIGHT!", -10 },
	{ "JUMP!" },
	{ "JUMP!" },
	{ "JUMP!" },
	{ "LET ME" },
	{ "DOWN! DOWN! RIGHT!" },
	{ "D D R !" },
	{ "DOWN! DOWN! RIGHT!" },
	{ "D D R !" },
	{ "LET ME" },
	{ "DOWN! DOWN! RIGHT!" },
	{ "D D R !" },
	{ "DOWN! DOWN! RIGHT!" },
	{ "D D R !" },
}

local english=language=="en_"
local cues=dofile(base.."Timings.lua")(mode,language,model,SUBS)

local t=Def.ActorFrame{}
-- The song supplies the backing track. Attract mode starts both tracks together.
if not demo and LessonNeedsVoice(GAMESTATE:GetCurrentSong(),false) then
	local voice = LessonVoiceFile(language)
	t[#t+1]=Def.ActorFrame{
		Def.Sound{Name="Voice", File=base..voice},
		OnCommand=function(s)
			s:SetUpdateFunction(function(self)
				local sec=clock()
				if sec < 0 then return end
				self:SetUpdateFunction(nil)
				local sound=self:GetChild("Voice")
				sound:get():SetParam("StartSecond",sec)
				sound:play()
				Trace("[LessonAudio] "..voice.." start="..sec)
			end)
		end,
		OffCommand=function(s) s:SetUpdateFunction(nil) s:GetChild("Voice"):stop() end,
	}
end
local names={}
for i,cue in ipairs(cues) do
	if not demo or cue[2]<40 then
		local key=cue[1]
		if not names[key] then
			names[key]="Caption"..i
			t[#t+1]=LoadActor(key..".png")..{
				Name=names[key],
				InitCommand=function(s) s:visible(false) end,
			}
		end
	end
end
local headers=demo and {{"HOW",0,5.65}} or {{"HOW",0,4.1},{"GO",4.24,5.7}}
for _,v in ipairs(headers) do
	t[#t+1]=Def.Sprite{
		Name=v[1],Texture=THEME:GetPathG("","_shared/message/"..v[1]),
		InitCommand=function(s) s:Center():visible(false) end,
	}
end
local last
t.InitCommand=function(s)
	s:SetUpdateFunction(function(self)
		local sec=clock()
		local current
		for _,cue in ipairs(cues) do
			if sec>=cue[2] and sec<cue[3] and names[cue[1]] then current=cue break end
		end
		if last~=current then
			if last then self:GetChild(names[last[1]]):visible(false) end
			if current then
				local img=self:GetChild(names[current[1]]):visible(true)
				if english then
					local z=demo and .59 or .667
					img:zoom(z):xy(SCREEN_CENTER_X,SCREEN_BOTTOM-117+z*(current[4] or 0))
				else
					-- Keep the source alignment until the glow would reach the song frame.
					local height=sy*current[7]
					local bottom=SCREEN_BOTTOM-(demo and 72 or 60)
					img:xy(sx*current[4],math.min(sy*current[5],bottom-height/2)):setsize(sx*current[6],height)
				end
			end
			last=current
		end
		for _,v in ipairs(headers) do
			local a=math.min(1,(sec-v[2])/.14,(v[3]-sec)/.13)
			local title=self:GetChild(v[1]):visible(a>0)
			if a>0 then title:diffusealpha(a):zoom(.667*(1+.3*(1-a))) end
		end
	end)
end
return t
