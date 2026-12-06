-- スコアが 0(誰も点を取っていない)のリザルトでは、カウントアップの音の代わりに
-- 適正レベル測定のリザルトと同じ「画面が出たときの音」を入場と同時に鳴らす(2026-09-25 ユーザー指定)。
local ZERO_SCORE_SOUND = ""   -- "" で鳴らさない(従来どおり)。鳴らすなら "ScreenEvaluation NewRecord"
-- IMPORTANT(2026-09-26): Legacy(本家に最も近い)もスコア 0 では何も鳴らさない(Condition = スコア > 0)ので、ユーザー判断で "" に戻した
local function AnyScore()
	local sst = STATSMAN:GetCurStageStats()
	for _, pn in ipairs(GAMESTATE:GetHumanPlayers()) do
		local ok, sc = pcall(function() return sst:GetPlayerStageStats(pn):GetScore() end)
		if ok and type(sc) == "number" and sc > 0 then return true end
	end
	return false
end
local function PlayZeroScoreSound()
	if ZERO_SCORE_SOUND == "" then return end
	local ok, path = pcall(function() return THEME:GetPathS("", ZERO_SCORE_SOUND, true) end)
	if ok and type(path) == "string" and path ~= "" then SOUND:PlayOnce(path) end
end

-- DDR SELECTION(段階 9。2026-09-17): 版スキンなら、閉じた版のドアを開く / 黒から明ける版の入場に差し替える(A3 のドア・音は出さない)
local SKIN_IN = (type(DDRSelectionEndPath) == "function") and DDRSelectionEndPath("evalin") or nil
if SKIN_IN then
	Trace("[DDRSelection] リザルトの入場は版のもの: " .. SKIN_IN)
	-- 版にスコアの音(Sounds/DDRSelection <skin> EvalScore)が無い版(1st / Extreme)は A3 のスコアの音を鳴らす
	-- (2026-09-25 本番で「リザルトでカウントアップの音が鳴らないことがある」の正体。スコア 0 のときは A3 と同じく鳴らさない)
	-- スコア 0 のときはカウントアップの代わりに ZERO_SCORE_SOUND。版に自分のスコアの音がある版(X2 / 2014 / SN2)は
	-- その版のファイルに任せる(原典どおりスコアに関係なく鳴る)
	local skinScore = (type(DDRSelectionSoundPath) == "function") and DDRSelectionSoundPath("EvalScore") or nil
	local anyScore = AnyScore()
	return Def.ActorFrame{
		LoadActor(SKIN_IN),
		Def.Actor{
			Condition = (skinScore == nil) and anyScore,
			OnCommand=function(s) s:queuecommand("Play") end,
			PlayCommand=function(s) SOUND:PlayOnce(StreamingSound(THEME:GetPathS("ScreenEvaluation","Score"))) end,
		},
		Def.Actor{
			Condition = (skinScore == nil) and (not anyScore),
			OnCommand=function(s) s:queuecommand("Play") end,
			PlayCommand=function(s) PlayZeroScoreSound() end,
		},
	}
end

local Door
-- B-1 : EVENT MODE の閉店は `pss:GetFailed()` が false のままなので、
--   `EveryoneFailed`(ScreenGameplay decorations/default.lua が立てる)も見る。
if STATSMAN:GetCurStageStats():AllFailed() or EveryoneFailed == true then
	Door = THEME:GetPathB("ScreenEvaluation","in/Failed")
else
	Door = THEME:GetPathB("ScreenEvaluation","in/Cleared")
end
local st = STATSMAN:GetCurStageStats()
local pss_p1 = st:GetPlayerStageStats(PLAYER_1)
local pss_p2 = st:GetPlayerStageStats(PLAYER_2)
-- 適正レベル測定のリザルト(2026-09-25 ユーザー指定): スコアの音の代わりに LCYL_SOUNDS.screen(NewRecord)を鳴らす
local ANY_SCORE = AnyScore()
local LCYL_RESULT_SCREEN = (type(LCYLResultActive) == "function" and LCYLResultActive()) and true or false

return Def.ActorFrame {
	Def.ActorFrame{
		OnCommand=function(s) s:queuecommand("Play") end,
		PlayCommand=function(s) SOUND:PlayOnce(THEME:GetPathS("","DoorOpen")) end,
	};
	Def.ActorFrame{
		OnCommand=function(s) s:queuecommand("Play") end,
		PlayCommand=function(s) SOUND:PlayOnce(THEME:GetPathS("ScreenEvaluation","Swoosh")) end,
	};
	Def.ActorFrame{
		Condition=(not LCYL_RESULT_SCREEN) and ANY_SCORE;
		OnCommand=function(s) s:queuecommand("Play") end,
		PlayCommand=function(s)
			local sound = THEME:GetPathS("ScreenEvaluation","Score")
			SOUND:PlayOnce(StreamingSound(sound))
		end,
	};
	Def.ActorFrame{
		Condition=LCYL_RESULT_SCREEN;
		OnCommand=function(s) s:queuecommand("Play") end,
		PlayCommand=function(s) if type(LCYLSound) == "function" then pcall(LCYLSound, "screen") end end,
	};
	Def.ActorFrame{
		Condition=(not LCYL_RESULT_SCREEN) and (not ANY_SCORE);
		OnCommand=function(s) s:queuecommand("Play") end,
		PlayCommand=function(s) PlayZeroScoreSound() end,
	};
	LoadActor(Door);
};