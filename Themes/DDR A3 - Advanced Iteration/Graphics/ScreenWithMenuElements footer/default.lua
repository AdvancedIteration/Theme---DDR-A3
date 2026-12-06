local t = Def.ActorFrame{};
local screenName = Var "LoadingScreen"

local footerTextImage
-- COURSE_MODE / DAN_MODE : コース選択・段位選択も選曲画面と同じフッターを出す。
-- ここに画面名を足さないと footerTextImage が nil になり、base ごと 1 枚も描かれない。
if screenName == "ScreenSelectMusic"
	or screenName == "ScreenSelectLevel"   -- 新レベルソート(2026-10-07)
	or screenName == "ScreenSelectCourse"
	or screenName == "ScreenSelectDan" then
	footerTextImage = Language().."selmus"
elseif screenName == "ScreenEvaluationNormal" then
	footerTextImage = Language().."eval"
elseif screenName == "ScreenEvaluationSummary" then
	footerTextImage = Language().."esum"
elseif screenName == "ScreenLCYLIntro" then
	-- 適正レベル測定の導入画面(「■でスキップ」だけ。Tools_lcylart.py が *_eval.png から切り出す)
	footerTextImage = Language().."lcyl"
end

if footerTextImage then
	t[#t+1] = LoadActor(Model().."base") .. {
		InitCommand=cmd(zoom,0.667;y,11);
	};
	t[#t+1] = LoadActor(Model()..footerTextImage)..{
		InitCommand=cmd(zoom,0.667;xy,0.5,12);
	};
end

return t;