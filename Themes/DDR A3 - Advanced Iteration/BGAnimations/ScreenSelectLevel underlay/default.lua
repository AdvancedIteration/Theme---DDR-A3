-- 新レベルソート(ScreenSelectLevel)の下地。選曲画面と同じ黒い斜めのレール(画像は共用)。
-- 選曲 ⇔ 新レベルソートの切り替え(並び替え扱い)のときは入場アニメーションを出さない(→ Scripts/07 LevelSortAll.lua)
local function QuickEntry() return type(SelectQuickEntry) == "function" and SelectQuickEntry() end
local function HandoffMovie()
    local path = type(GalaxyBackgroundPath) == "function" and GalaxyBackgroundPath("ScreenSelectMusic")
    return path or THEME:GetPathB("ScreenWithMenuElements", "background/" .. Model() .. "background")
end
return Def.ActorFrame{
    LoadActor(THEME:GetPathB("", "_ResultBackgroundHandoff"), HandoffMovie, 0.15, "ScreenSelectLevel"),
	LoadActor(THEME:GetPathB("ScreenSelectMusic", "underlay/background"))..{
		InitCommand=function(s)
			s:FullScreen()
			if QuickEntry() then return end
			s:diffusealpha(0):sleep(0.4):linear(0.05):diffusealpha(0.75):linear(0.1):diffusealpha(0.25):linear(0.1):diffusealpha(1)
		end,
	};
};
