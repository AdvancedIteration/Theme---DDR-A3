-- ゲームプレイの背景。DanceStages / SNCharacters / Background のどれかを読む。
--
-- DDR SELECTION(2026-09-21 ユーザー指定): 専用の背景動画がある曲は **DanceStage も曲の背景動画も出さず**、
-- 黒 + その動画だけを全画面で出す(「DanceStage が一瞬表示されることがあるので、動画開始までは黒背景に」)。
-- 曲自身の背景動画(エンジンの BGA)は ScreenGameplay underlay.lua が SongBackgrounds=false で切るので
-- **動画が二重に再生されることはない**。
-- 調整値はここの定数だけを触ること。
-- 背景動画の定数は BGAnimations/_GameplayMovie.lua に移した(2026-09-30)
local movie = (type(DDRSelectionBackgroundMovie) == "function") and DDRSelectionBackgroundMovie() or nil
-- 2026-09-30: プレイ中の Lesson by DJ も同じ経路で背景動画を出す(Scripts/07 DanceStages.lua の LessonByDJMovie)
if not movie and type(LessonByDJMovie) == "function" then movie = LessonByDJMovie() end
if movie then
	-- 動画そのものは ScreenGameplay underlay.lua(_GameplayMovie.lua)が本体の明るさの暗幕より上に描く。ここは黒だけ
	Trace("[BGMovie] 背景は専用の動画(DanceStage は出しません): " .. movie)
	return Def.ActorFrame{ Def.Quad{ InitCommand=function(s) s:FullScreen():diffuse(Color.Black) end } }
end
local loader
if GetUserPref("OptionRowGameplayBackground")=='DanceStages' and not DanceStageDisabled() then
	loader = "DanceStages"
elseif GetUserPref("OptionRowGameplayBackground")=='SNCharacters' then
	loader = "SNCharacters"
else
	loader = "Background"
	DANCESTAGE_LOADED_STAGE="";DANCESTAGE_LOADED_SONG="";Listed={};Motion=nil
end;

-- コース / 段位で DanceStage を曲ごとに読み直す(2026-09-26 ユーザー指定。本家は曲ごとに背景が変わる)。
-- IMPORTANT: 背景レイヤーとアンダーレイは ScreenGameplay を作るときに 1 回だけ読まれる = 以前はコースの
--   1 曲目のステージのまま最後まで進み、動画ステージの曲(例: 段位六段の MAX 300 = (X2) MOVIE BLACK)も
--   1 曲目のステージの上にエンジンの全画面動画が出ていた(→ docs/course-mode.md 末尾)。
-- 仕組み:
--   ① CurrentSongChanged(ScreenGameplay::LoadNextSong の中。エンジンが曲の背景 Background::LoadFromSong を
--      読み直すより前 = exe で確定)で、その曲の計画(DanceStagePlanFor)から 'SongBackgrounds' を書く。
--      動画ステージなら false(動画はステージの中に貼る)、それ以外は true(単曲と同じ)。
--   ② ステージが今と違うとき、または同じステージでも曲が替わったとき(2026-10-30)に、次のフレームで子を捨てて DanceStages を読み直す。
--      IMPORTANT: メッセージの配達中に子を消さない(配達先の一覧を壊す恐れ)。必ず queuecommand で次へ回す。
local COURSE_STAGE_PER_SONG = true    -- false で従来どおり(1 曲目のステージのまま)
local COURSE_STAGE_TRACE    = true
if loader == "DanceStages" and COURSE_STAGE_PER_SONG and GAMESTATE:IsCourseMode()
	and type(DanceStagePlanFor) == "function" then
	local pendingSong, pendingDecision
	local function Log(msg) if COURSE_STAGE_TRACE then Trace("[DanceStageCourse] " .. msg) end end
	return Def.ActorFrame{
		InitCommand=function(s) pendingSong, pendingDecision = nil, nil end,
		CurrentSongChangedMessageCommand=function(s)
			local song = GAMESTATE:GetCurrentSong()
			if not song then return end
			-- 2026-10-11: 決定は CourseSongDecide に一本化(_GameplayMovie と同じ答えを使う)。
			--   曲の全画面動画をテーマが再生する曲(takeover)は、エンジンの曲の背景を切り、ステージも組まない。
			local plan, sbg, take = nil, nil, nil
			if type(CourseSongDecide) == "function" then
				local d = CourseSongDecide(song)
				if d then plan, sbg, take = d.plan, d.songBackgrounds, d.takeover end
			end
			if not plan then plan = DanceStagePlanFor(song) end
			if sbg == nil then sbg = not plan.video end
			PREFSMAN:SetPreference('SongBackgrounds', sbg)
			local want = (plan.build and not take) and plan.stage or ""
			local have = DANCESTAGE_LOADED_STAGE or ""
			Log(string.format("曲=%s ステージ=%s 動画ステージ=%s 組む=%s 今=%s SongBackgrounds=%s テーマの動画=%s",
				tostring(song:GetDisplayFullTitle()), plan.stage, tostring(plan.video), tostring(plan.build),
				have, tostring(sbg), tostring(take and take.path)))
			-- 2026-10-30: 同じステージでも曲が替われば読み直す。ステージの中の動画は読み込んだときの曲に固定され、
			--   持ち越すと 2 曲目以降は動画が止まったまま・スピーカー等やカメラの段取りも前の曲のままになっていた
			--   (実機: REPLICANT LIGHT BLUE / LIGHT PURPLE が 3 曲ずつ続いたコース)。同じ曲(既に組んだ曲)なら読み直さない
			local haveSong = DANCESTAGE_LOADED_SONG or ""
			if want == have and (want == "" or haveSong == song:GetSongDir()) then
				pendingSong, pendingDecision = nil, nil
				return
			end
			pendingSong, pendingDecision = song, { plan = plan, takeover = take }
			s:stoptweening():queuecommand("SwapStage")
		end,
		SwapStageCommand=function(s)
			local song, decision = pendingSong, pendingDecision
			pendingSong, pendingDecision = nil, nil
			if not song then return end
			local previousSong, previousDecision = DANCESTAGE_SONG_OVERRIDE, DANCESTAGE_COURSE_LOAD_DECISION
			DANCESTAGE_SONG_OVERRIDE, DANCESTAGE_COURSE_LOAD_DECISION = song, decision
			local ok, err = pcall(function()
				s:RemoveAllChildren()
				s:AddChildFromPath(THEME:GetPathB("ScreenGameplay", "background/DanceStages"))
				local c = s:GetChild("DanceStageRoot")
				if c then c:playcommand("On") end
			end)
			DANCESTAGE_SONG_OVERRIDE, DANCESTAGE_COURSE_LOAD_DECISION = previousSong, previousDecision
			Log("ステージを読み直しました ok=" .. tostring(ok) .. " 今=" .. tostring(DANCESTAGE_LOADED_STAGE) .. " " .. tostring(err or ""))
		end,
		LoadActor(loader),
	}
end

return Def.ActorFrame{ LoadActor(loader) };
