-- COURSE_MODE : コース終了時だけ、ドア閉じ・CLEARED 表示・アナウンスを後ろにずらす。
-- フルコンボ演出(BGAnimations/ScreenGameplay overlay/FullCombo/default.lua の
-- OffCommand。最長の枝で約 1.3 秒)と従来の 1.35 秒がほぼ同時で、
-- コースをフルコンボしても演出が見えないまま閉じていた(2026-09-05 ユーザー指摘)。
--
-- IMPORTANT: ScreenGameplay out が走るのは**コースの最後に 1 回だけ**。
-- 曲間の「間」は BGAnimations/ScreenGameplay next course song.lua が持っているので、
-- コース内の他のステージには影響しない。非コースの通常プレイは従来どおり 1.35 秒のまま。
-- 数値はここと out/Normal.lua / out/GoldenLeague.lua の 3 か所で同じにすること。
local COURSE_OUT_EXTRA = 0.8
-- Lesson by DJ(背景動画の回)は曲の終わりの余韻を残す(2026-09-30)
local LBDJ_OUT_EXTRA = 1.0
local AnimationSleep = 1.35 + (GAMESTATE:IsCourseMode() and COURSE_OUT_EXTRA or 0)
	+ ((type(LessonByDJMovie) == "function" and LessonByDJMovie()) and LBDJ_OUT_EXTRA or 0)

local loader
if IsGoldenLeague() then
	loader = "GoldenLeague"
else
	loader = "Normal"
end

local screen = Var 'LoadingScreen'
local clearCrowdPlayed = false

-- DDR SELECTION(段階 9。2026-09-17): 版の CLEARED があれば A3 の out(ドア / BLUE / CLEARED / 音 / アナウンス)は出さない。
-- 尺は版のファイルの中の Quad の sleep が決める(OutTransitionSeconds は使わない)。コースは元から inactive
local SKIN_OUT = (type(DDRSelectionEndPath) == "function") and DDRSelectionEndPath("out") or nil
-- 2026-09-24: 版の CLEARED を始めるまでの待ち(秒)。A3 はドアを閉じるまで AnimationSleep(1.35 秒)待つので、
--   その間にフルコンボ演出(最長 約 1.3 秒)が見える。1st / EXTREME / SN2 の原典は曲の終わりと同時に
--   画面を覆う(白 / 黒 / ドア)ので演出が見えなかった(ユーザー指摘)。版のファイルの
--   StartTransitioningMessageCommand を全部この秒数だけ後ろへずらす(音も尺も一緒にずれる)。
--   X2 / 2014 は原典が 2 秒待ってから文字とドアを出すので 0。
local SKIN_OUT_WAIT = { ["1st"] = 1.35, Extreme = 1.35, SuperNOVA2 = 1.35, X2 = 0, ["2014"] = 0 }
local function DelayStartTransitioning(def, wait)
	if type(def) ~= "table" then return end
	local f = rawget(def, "StartTransitioningMessageCommand")
	if type(f) == "function" then
		def.StartTransitioningMessageCommand = function(s, p) s:sleep(wait) return f(s, p) end
	end
	for _, child in ipairs(def) do DelayStartTransitioning(child, wait) end
end
if SKIN_OUT and screen ~= 'ScreenDemonstration' then
	local skin = (type(DDRSelectionSkin) == "function") and DDRSelectionSkin() or nil
	local wait = (skin and SKIN_OUT_WAIT[skin]) or 0
	local def = LoadActor(SKIN_OUT)
	if wait > 0 then DelayStartTransitioning(def, wait) end
	Trace("[DDRSelection] CLEARED は版のもの: " .. SKIN_OUT .. " 待ち=" .. tostring(wait))
	return Def.ActorFrame{ def,
        Def.Actor{
            StartTransitioningMessageCommand=function(s)
                local at=({['1st']=0,Extreme=1.05,SuperNOVA2=0,X2=2,['2014']=2})[skin] or 0
                s:sleep(wait+at):queuecommand('SelectionCrowd')
            end,
            SelectionCrowdCommand=function()
                if not clearCrowdPlayed and DDRGameplayAnnouncer then
                    DDRGameplayAnnouncer.PlayClearSpeech()
                    clearCrowdPlayed=DDRGameplayAnnouncer.PlayClearCrowd()
                end
            end
        }
    }
end

return Def.ActorFrame{ 
	-- COURSE_MODE : 画面終了時の演出時間を確保する。
	-- 現Themeは out フォルダ内に CLEARED 表示やドア閉めの演出本体を持つが、
	-- 待機処理が無いため、コース終了時に演出を再生しきれずインスタント表示になっていた。
	-- (A3another は out/failed を待機専用ファイルにし、演出は decorations 側に置いている)
	-- 曲と曲の間の「間」は next course song.lua が担当するので、ここは終了時専用。
	Def.Actor{
		StartTransitioningMessageCommand=function(s)
			if screen ~= 'ScreenDemonstration' then
				local delay = THEME:GetMetric('ScreenGameplay', 'OutTransitionSeconds')
				s:sleep(delay)
			else
				s:sleep(0)
			end
		end,
	};
	Def.ActorFrame{
		StartTransitioningMessageCommand=function(s) s:sleep(AnimationSleep+0.035):queuecommand("Play") end,
		PlayCommand=function(s) SOUND:PlayOnce(THEME:GetPathS("","DoorClose")) end,
	};
	Def.ActorFrame{
		StartTransitioningMessageCommand=function(s) s:sleep(AnimationSleep+0.035):queuecommand("Play") end,
		-- B-1 : EVENT MODE の閉店では CLEARED のアナウンスを鳴らさない(→ docs/legacy-diff.md)
		PlayCommand=function(s)
			if EveryoneFailed == true then return end
			if DDRGameplayAnnouncer then DDRGameplayAnnouncer.Speak("stage sound X",true) else SOUND:PlayAnnouncer("stage sound X") end
			if DDRGameplayAnnouncer then DDRGameplayAnnouncer.Speak("stage sound SN",true) else SOUND:PlayAnnouncer("stage sound SN") end
			if DDRGameplayAnnouncer and A3AnnouncerFamily(DDRGameplayAnnouncer.active and DDRGameplayAnnouncer.pack or ANNOUNCER:GetCurrentAnnouncer())then
                DDRGameplayAnnouncer.PlayClearSpeech()
            else SOUND:PlayAnnouncer("stage cleared") end
			if not clearCrowdPlayed and DDRGameplayAnnouncer and DDRGameplayAnnouncer.PlayClearCrowd then
				clearCrowdPlayed = DDRGameplayAnnouncer.PlayClearCrowd()
			end
		end,
	};
	LoadActor(loader); 
	Def.Quad{
		InitCommand=function(s) s:diffusealpha(0) end,
		StartTransitioningMessageCommand=function(s) s:sleep(AnimationSleep+2.3) end,
	};
	Def.Sprite{
		Texture=THEME:GetPathG("","_shared/message/BLUE"),
		InitCommand=function(s) s:Center():blend(('BlendMode_Add')) end,
		-- B-1 : 閉店なら赤。**鳴らす瞬間に読み直す**(out はゲームプレイ開始時に生成されるので
		--   Texture= の時点では EveryoneFailed がまだ false)。
		StartTransitioningMessageCommand=function(s)
			if EveryoneFailed == true then s:Load(THEME:GetPathG("","_shared/message/RED")):Center():blend(('BlendMode_Add')) end
			s:diffusealpha(0):zoom(1):sleep(AnimationSleep+0.035):linear(0.264):diffusealpha(1):zoom(0.667)
		end,
	};
	Def.Sprite{
		Texture=THEME:GetPathG("","_shared/message/"..ClearedToLoad()),
		InitCommand=function(s) s:diffusealpha(0):Center() end,
		StartTransitioningMessageCommand=function(s) 
			if EveryoneFailed == true then s:Load(THEME:GetPathG("","_shared/message/FAILED")):Center() end
			s:sleep(AnimationSleep+0.035):diffusealpha(1):zoom(0)
			s:linear(0.1):zoom(0.418)
			s:linear(0.1):diffusealpha(1):zoomx(0.62):zoomy(0.64)
			s:linear(0.1):diffusealpha(1):zoomx(0.69):zoomy(0.71)
			s:linear(0.1):zoom(0.667)
		end,
	};
	Def.Sprite{
		Texture=THEME:GetPathG("","_shared/message/"..ClearedToLoad()),
		InitCommand=function(s) s:diffusealpha(0):Center() end,
		StartTransitioningMessageCommand=function(s) 
			if EveryoneFailed == true then s:Load(THEME:GetPathG("","_shared/message/FAILED")):Center() end
			s:sleep(AnimationSleep+0.035):diffusealpha(0):zoom(0)
			s:linear(0.1):zoom(1.2)
			s:linear(0.1):diffusealpha(0.5):zoomx(0.62):zoomy(0.64)
			s:linear(0.1):diffusealpha(0.5):zoomx(0.72):zoomy(0.74)
			s:linear(0.1):diffusealpha(0):zoom(0.92)
		end,
	};
};
