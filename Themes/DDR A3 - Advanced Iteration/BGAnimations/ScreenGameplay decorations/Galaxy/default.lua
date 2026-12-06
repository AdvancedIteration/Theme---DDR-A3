-- GALAXY STAGE : リザルト以降の条件を決めるための下ごしらえ。描画も音も持たない。
--
-- 「いま遊んでいるのが Extra か Encore か」をここで控える。リザルトで
-- ManualExtraStageLevel を読むと、ScreenEvaluation decorations が Encore 進出を
-- 確定させて 1 → 2 に上げた後の値になり、Extra のリザルトでも Encore に見える。
-- → Scripts/07 Galaxy.lua の GalaxyMarkStagePlayed / GalaxyMarkResult
--
-- IMPORTANT: リセットは OnCommand ではなく InitCommand に置く(BGAnimations の定義は
--   画面訪問ごとに読み直されないことがあり、OnCommand は複数回発火する)。
return Def.ActorFrame{
	CurrentSongChangedMessageCommand=function()
		if type(DDRStageTrackCourseSong)=="function" then DDRStageTrackCourseSong() end
	end,
	DoneLoadingNextSongMessageCommand=function()
		if type(DDRStageTrackCourseSong)=="function" then DDRStageTrackCourseSong() end
	end,
	InitCommand=function(s)
		if type(DDRStageBegin)=="function" and not GAMESTATE:IsDemonstration() then DDRStageBegin() end
		if type(GalaxyMarkStagePlayed) == "function" then
			pcall(GalaxyMarkStagePlayed)
		end
	end,
};
