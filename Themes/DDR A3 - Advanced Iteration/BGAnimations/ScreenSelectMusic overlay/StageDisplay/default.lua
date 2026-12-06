local sStage = GAMESTATE:GetCurrentStage();
-- 共通画面へコースから戻った時はNonstopが残る。COURSE MODEの画像を保持しない。
local courseEntry = GAMESTATE:IsCourseMode()
if courseEntry then
	sStage = PREFSMAN:GetPreference("EventMode") and "Stage_Event" or "Stage_1st"
end

local tRemap = {
	Stage_1st		= 1,
	Stage_2nd		= 2,
	Stage_3rd		= 3,
	Stage_4th		= 4,
	Stage_5th		= 5,
	Stage_6th		= 6,
};

if not courseEntry and tRemap[sStage] == PREFSMAN:GetPreference("SongsPerPlay") then
	sStage = "Stage_Final";
else
	sStage = sStage;
end;

-- DIY版Extra/Encore Extraステージ中は、上記の判定を強制的に上書きする
if not courseEntry and ManualExtraStageLevel == 1 then
	sStage = "Stage_Extra1";
elseif not courseEntry and ManualExtraStageLevel == 2 then
	sStage = "Stage_Extra2";
end;

if not courseEntry and type(DDRStageNextRole)=="function" then sStage=DDRStageNextRole(false) end

return Def.ActorFrame {
	Def.Sprite{
		Texture=Model().."bg",
		InitCommand=function(s) s:xy(SCREEN_LEFT+116,SCREEN_TOP+43) end,
	};
	Def.Sprite{
		Texture=THEME:GetPathG("", "_shared/Style"),
		InitCommand=function(s) s:xy(146,66):pause():queuecommand("Set") end,
		SelectionStyleChangedMessageCommand=function(s) s:playcommand("Set") end,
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
		Texture=Model()..ToEnumShortString(sStage),
		InitCommand=function(s) s:xy(96,30.5) end,
	};
};
