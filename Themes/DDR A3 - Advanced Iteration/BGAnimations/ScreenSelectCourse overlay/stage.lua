-- =============================================================
-- コース/段位 選択画面の左上ステージ表示
-- 置き場所: BGAnimations\ScreenSelectCourse overlay\stage.lua
--
-- コース・段位は 1st Stage(または EVENT MODE)でしか開始できないため、
-- 従来の "Nonstop" 固定表示をやめ、ScreenSelectMusic 側と同じ表記に揃える。
--   EVENT MODE   → Event
--   通常プレイ   → 1st
-- 使用する画像は ScreenSelectMusic\Overlay\StageDisplay\ の gold_/blue_ 一式。
-- =============================================================

local function StageTextureName()
	-- 念のため現在のステージから判定し、取れない場合は 1st にフォールバックする。
	local ok, st = pcall(function() return GAMESTATE:GetCurrentStage() end)
	if ok and st == "Stage_Event" then return "Event" end
	if PREFSMAN:GetPreference("EventMode") then return "Event" end
	return "1st"
end

return Def.ActorFrame {
	Def.Sprite{
		Texture=THEME:GetPathB("ScreenSelectMusic","Overlay/StageDisplay/"..Model().."bg"),
		InitCommand=function(s) s:xy(SCREEN_LEFT+116,SCREEN_TOP+43) end,
	};
	Def.Sprite{
		Texture=THEME:GetPathG("", "_shared/Style"),
		InitCommand=function(s) s:xy(146,66):pause():queuecommand("Set") end,
		SetCommand=function(s)
			local style = GAMESTATE:GetCurrentStyle()
			if style:GetStyleType() == "StyleType_OnePlayerOneSide" then
				s:setstate(0);
			elseif style:GetStyleType() == "StyleType_TwoPlayersTwoSides" then
				s:setstate(1);
			elseif style:GetStyleType() == "StyleType_OnePlayerTwoSides" then
				s:setstate(2);
			end;
		end,
	};
	Def.Sprite{
		Texture=THEME:GetPathB("ScreenSelectMusic","Overlay/StageDisplay/"..Model()..StageTextureName()),
		InitCommand=function(s) s:xy(96,30.5) end,
	};
};