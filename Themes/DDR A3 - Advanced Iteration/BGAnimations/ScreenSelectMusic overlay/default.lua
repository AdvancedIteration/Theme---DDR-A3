-- 選曲 ⇔ 新レベルソートの切り替え(並び替え扱い)のときは入場アニメーションを出さない(2026-10-07。→ Scripts/07 LevelSortAll.lua)
local function QuickEntry() return type(SelectQuickEntry) == "function" and SelectQuickEntry() end
-- STYLE_CHANGE : InputHandler.lua が "reload" モードのときに使う受け取り処理。
-- 画面を作り直した直後に、保存しておいたスタイルを適用する。
-- "live" モードでは ForceStyle がセットされないため、ここは素通りする。
local storedStyle = getenv("ForceStyle")
if storedStyle then
	GAMESTATE:SetCurrentStyle(storedStyle)
	setenv("ForceStyle", nil)
end

local diff = Def.ActorFrame{};
local Radar = Def.ActorFrame{};
local Target = Def.ActorFrame{};
local Shock = Def.ActorFrame{};

for _,pn in pairs(GAMESTATE:GetEnabledPlayers()) do
	diff[#diff+1] = loadfile(THEME:GetPathB("ScreenSelectMusic","overlay/Difficulty"))(pn)..{
		InitCommand=function(s) s:xy(pn==PLAYER_1 and SCREEN_LEFT+94 or SCREEN_RIGHT-94,_screen.cy-97):zoom(0.667) end,
	};
	Radar[#Radar+1] = loadfile(THEME:GetPathB("ScreenSelectMusic","overlay/RadarHandler"))(pn)..{
		InitCommand=function(s) s:xy(pn==PLAYER_1 and SCREEN_LEFT+86 or SCREEN_RIGHT-86,_screen.cy+24):zoom(0.667) end,
	}
	Target[#Target+1] = loadfile(THEME:GetPathB("ScreenSelectMusic","overlay/TargetScore/default.lua"))(pn);
	Shock[#Shock+1] = loadfile(THEME:GetPathB("ScreenSelectMusic","overlay/ShockArrows/default.lua"))(pn)..{
		InitCommand=function(s) s:xy(pn==PLAYER_1 and SCREEN_LEFT+86 or SCREEN_RIGHT-86,_screen.cy+36):zoom(0.667) end,
	};
end

local TwoPart = Def.ActorFrame{
	StartSelectingStepsMessageCommand=function(s)
        Trace("[SelectPanelOp] begin")
        s:stoptweening()
        if s:GetChild("TwoPartDiff") then
            Trace("[SelectPanelOp] remove-begin")
            s:RemoveChild("TwoPartDiff")
            Trace("[SelectPanelOp] remove-end")
        end
        if type(DDRStageValidateSelection)=="function" and DDRStageValidateSelection(GAMESTATE:GetCurrentSong(),"native-panel-open") then
            Trace("[SelectPanelOp] add-begin")
            s:AddChildFromPath(THEME:GetPathB("ScreenSelectMusic","overlay/TwoPartDiff"))
            Trace("[SelectPanelOp] add-end")
        else s:queuecommand("RejectSelection") end
    end,
    RejectSelectionCommand=function() MESSAGEMAN:Broadcast("SongUnchosen") end,
	SongUnchosenMessageCommand=function(s) 
		s:sleep(0.2):queuecommand("Remove")
	end,
	RemoveCommand=function(s) s:RemoveChild("TwoPartDiff") end,
};

return Def.ActorFrame{
	OffCommand=function(s) s:finishtweening() end,
	TwoPart;
	loadfile(THEME:GetPathB("ScreenSelectMusic","overlay/Info"))()..{
		OnCommand=function(s) s:zoom(0.667):y(57) if QuickEntry() then s:diffusealpha(1) return end s:diffusealpha(0):sleep(0.4):linear(0.05):diffusealpha(0.75):linear(0.1):diffusealpha(0.25):linear(0.1):diffusealpha(1) end,
	};
	loadfile(THEME:GetPathB("ScreenSelectMusic","overlay/StageDisplay"))()..{
		OnCommand=function(s) s:zoom(0.667) if QuickEntry() then s:diffusealpha(1) return end s:diffusealpha(0):sleep(0.4):linear(0.05):diffusealpha(0.75):linear(0.1):diffusealpha(0.25):linear(0.1):diffusealpha(1) end,
	};
	diff;
	Target;
	Radar;
	Shock;
	-- 操作案内のフッター(旧: decorations)。overlay の最後に置いて難易度パネルより手前に描く(2026-10-01)
	StandardDecorationFromFileOptional("Footer","Footer");
}
