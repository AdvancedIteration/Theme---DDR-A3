-- DDR SELECTION [1998-2001] 1st - 5th スキンのドア(閉じる側)。元は DDR SELECTION/DDR1st/BGAnimations/_doorclose/default.lua
-- (金属板 doorbg を左右半分に割り、画面外から中央へ 0.157 秒で滑り込む)。→ docs/ddr-selection.md「段階 3a」
-- 素材: Graphics/_doors/DDRSelection/1st/left.png, right.png(1280x720。原典 640x480 を 16:9 化 = 左右 160px を端の鏡像で延長)
-- タイミングは現テーマの Normal.lua に合わせる(0.6 秒待ってから閉じる)。モデル(GOLD / WHITE)は見ない。
local DOOR_ZOOM  = 0.667
-- DDR SELECTION の導入ムービー(2026-09-20)。動画のぶんだけドアを後ろへずらす。
-- DOOR_WAIT はこのファイルの飾り(ステージ名 / バナー / 雷 / ロゴ / 効果音)全部の起点なので、ここ 1 行で追従する。
local INTRO = 0
if type(DDRSelectionIntroDelay) == "function" then
	local ok, d = pcall(DDRSelectionIntroDelay)
	if ok and type(d) == "number" then INTRO = d end
end
local DOOR_WAIT  = INTRO + 0.6     -- Normal.lua のドアと同じ待ち
local DOOR_SLIDE = 0.157   -- 1st の原典と同じ

local base = "_doors/DDRSelection/1st/"
return Def.ActorFrame{
	Def.ActorFrame{
		AnimOffCommand=cmd(diffusealpha,1;accelerate,0.4;diffusealpha,0);
		LoadActor(THEME:GetPathG("", base .. "left"))..{
			InitCommand=function(s) s:zoom(DOOR_ZOOM):xy(SCREEN_CENTER_X - SCREEN_WIDTH, SCREEN_CENTER_Y) end,
			OnCommand=function(s) s:sleep(DOOR_WAIT):linear(DOOR_SLIDE):x(SCREEN_CENTER_X) end,
		};
		LoadActor(THEME:GetPathG("", base .. "right"))..{
			InitCommand=function(s) s:zoom(DOOR_ZOOM):xy(SCREEN_CENTER_X + SCREEN_WIDTH, SCREEN_CENTER_Y) end,
			OnCommand=function(s) s:sleep(DOOR_WAIT):linear(DOOR_SLIDE):x(SCREEN_CENTER_X) end,
		};
	};
};
