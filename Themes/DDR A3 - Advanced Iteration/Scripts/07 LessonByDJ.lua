-- A3 adapter. The model and caption actors take a clock in seconds.
LESSON_DOOR_AT=102.0
-- Seconds, positive delays presentation only. Never write chart/machine offsets.
local LESSON_MEDIA_DELAY=0.030

function IsLessonByDJ()
	local song=GAMESTATE:GetCurrentSong()
	return song and not GAMESTATE:IsCourseMode() and not GAMESTATE:IsDemonstration()
		and song:GetDisplayFullTitle()=="Lesson by DJ"
end

local function base()
	return "/"..THEME:GetCurrentThemeDirectory():gsub("^/","").."BGAnimations/"
end

function LessonCaptionRoot()
	return base().."ScreenGameplay overlay/Lesson by DJ/"
end

-- Per-screen clock. Some builds freeze the music position on the last
-- judgment while ScreenGameplay is still drawing the closing animation.
local tailTime,previousSecond
local function advanceTail(dt)
	local sec=GAMESTATE:GetSongPosition():GetMusicSeconds()
	if not tailTime and sec<97.5 then return end
	local screen=SCREENMAN:GetTopScreen()
	if screen and screen.IsPaused and screen:IsPaused() then return end
	local rate=GAMESTATE:GetSongOptionsObject("ModsLevel_Song"):MusicRate()
	-- Prefer the song position while the audio is still running. Screenshot
    -- capture or a slow frame must not advance the camera ahead of music.
    if previousSecond and sec<=previousSecond then
        tailTime=tailTime+dt*rate
    else
        tailTime=math.max(sec,tailTime or sec)
    end
    previousSecond=sec
end

function LessonScene(clock)
	local root=base().."ScreenGameplay background/HowToPlay/"
	if clock==LessonClock then clock=LessonMediaClock end
	local scene=LoadActor(root.."Scene.lua",root,Model()=="gold_" and "Gold" or "White",clock)
	if DDRCharacterMotions and DDRCharacterMotions.PrepareModelDraw then
		DDRCharacterMotions.PrepareModelDraw(scene)
	end
	if clock~=LessonMediaClock then return scene end
	return Def.ActorFrame{
		InitCommand=function(s)
			tailTime,previousSecond=nil,nil
			s:SetUpdateFunction(function(_,dt) advanceTail(dt) end)
		end,
		OffCommand=function() tailTime,previousSecond=nil,nil end,
		scene,
	}
end

function LessonClock()
	local sec=GAMESTATE:GetSongPosition():GetMusicSeconds()
	if tailTime then sec=math.max(sec,tailTime) end
	-- Some engines stop the song clock during begin_backing_out().
	if GUEST_HTP and GUEST_HTP.tailStart then
		return math.max(sec,GUEST_HTP.tailSecond+GetTimeSinceStart()-GUEST_HTP.tailStart)
	end
	return sec
end

-- First step at 23 s, 120 BPM. Match SCH's eight-beat receptor lead-in.
function LessonFieldReady(sec)
	return sec >= 23 - 8*60/120
end

function LessonDoorDelay(normal)
	if not IsLessonByDJ() then return normal end
	local sec=LessonClock()
	if sec<95 then return normal end
	return math.max(.05,LESSON_DOOR_AT-sec)
end

-- Use the engine's machine modifiers, independent of a joined profile.
function LessonDefaultSkin()
	local mods=PREFSMAN:GetPreference("DefaultModifiers") or ""
	local skin
	for token in mods:gmatch("[^,]+") do
		local name=token:match("^%s*(.-)%s*$")
		if NOTESKIN:DoesNoteSkinExist(name:lower()) then skin=name:lower() end
	end
	return ValidatedNoteSkinName(skin or "sch-normal-rainbow",PLAYER_1)
end

function LessonFilterAlpha()
	local levels={Off=0,Dark=.35,Darker=.65,Darkest=.95}
	return levels[ReadPrefFromFile("OptionRowDemoFilter")] or .35
end

function LessonMachineOption(guide)
	local key=guide and "OptionRowGuideLines" or "OptionRowDemoFilter"
	local choices=guide and {"Off","Border","Center"} or {"Off","Dark","Darker","Darkest"}
	return {
		Name=guide and "GuideLines" or "ScreenFilter",
		LayoutType="ShowAllInRow",SelectType="SelectOne",OneChoiceForAllPlayers=true,
		Choices=choices,
		LoadSelections=function(_,list)
			local value=guide and GuideLineCommonMode() or ReadPrefFromFile(key)
			for i,name in ipairs(choices) do
				if name==value then list[i]=true return end
			end
			list[guide and 3 or 2]=true
		end,
		SaveSelections=function(_,list)
			for i,name in ipairs(choices) do
				if list[i] then WritePrefToFile(key,name) return end
			end
		end,
	}
end

function LessonVoiceFile(language)
	return language=="jp_" and "Lesson by DJ (Japanese).ogg" or "Lesson by DJ (English).ogg"
end

function LessonAttractNext()
	return FindLessonSong() and "ScreenHowToPlay" or "ScreenDemonstration"
end

-- The original mixed track and the legacy instrumental can share a filename.
local function legacyVoiceTrack(song)
	local dir=song:GetSongDir().."lua/"
	return FILEMAN:DoesFileExist(dir.."default.lua") and
		(FILEMAN:DoesFileExist(dir..LessonVoiceFile("jp_")) or
		 FILEMAN:DoesFileExist(dir..LessonVoiceFile("en_")))
end

function LessonMediaClock()
	return LessonClock()-LESSON_MEDIA_DELAY
end

function LessonNeedsVoice(song, demo)
	local path=song:GetMusicPath() or ""
	local backing=path:lower():match("lesson backing%.ogg$") or
		legacyVoiceTrack(song)
	Trace("[LessonAudio] mode="..(backing and "theme" or "mixed-or-unknown").." demo="..tostring(demo).." music="..path)
	return not not backing
end

-- Legacy foregrounds instantiate their own voice directly, outside LoadActorFunc.
-- Match only the two song-local voice files. Preserve factory source attribution.
local makeSound=Def.Sound
Def.Sound=function(t)
	local file=t.File
	if type(file)=="string" and file:lower():match("/lua/lesson by dj %(.+%).ogg$") and IsLessonByDJ() then
		local dir=GAMESTATE:GetCurrentSong():GetSongDir().."lua/"
		if file==dir..LessonVoiceFile("jp_") or file==dir..LessonVoiceFile("en_") then
			Trace("[LessonAudio] suppressed legacy voice "..file)
			return Def.Actor{}
		end
	end
	local level=t._Level
	t._Level=(level or 1)+1
	local actor=makeSound(t)
	t._Level=level
	return actor
end
