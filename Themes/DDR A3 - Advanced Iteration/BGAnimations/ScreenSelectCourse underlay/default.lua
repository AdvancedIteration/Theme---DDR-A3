-- 選曲画面と同じ「黒い斜めのレール」をコース/段位にも敷く。
--
-- 画像は選曲画面のものを共用する(複製しない)。
-- IMPORTANT: THEME:GetPathB(A, B) は "BGAnimations/" + A + " " + B の
-- 単純結合なので、A に画面名・B にサブフォルダ以下を渡すこと。
-- A に "" を渡すとスラッシュの後ろに空白が入って解決できない。
--
-- 入場アニメーションは付けない。コース/段位の画面は「別画面に来た」
-- ではなく並び替えの延長として見せているため、入るたびにフェードが
-- 走ると馴染まない(上部 INFORMATION 等と同じ方針。→ docs/course-wheel.md)。
-- 選曲画面側(ScreenSelectMusic underlay/default.lua)は
-- diffusealpha(0):sleep(0.4) から 3 段階でフェードインしている。
return Def.ActorFrame{
	LoadActor(THEME:GetPathB("ScreenSelectMusic", "underlay/background"))..{
		InitCommand=function(s) s:FullScreen() end,
	};
};
