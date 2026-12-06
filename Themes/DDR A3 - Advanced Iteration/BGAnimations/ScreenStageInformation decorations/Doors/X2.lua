-- DDR SELECTION [2008-2011] DDR X スキンのドア(閉じる側)。原典 DDR-X2-Inori-master/BGAnimations/doors close.lua(1280x720):
-- DoorStage01(658x720。halign 0、SCREEN_LEFT-658 → SCREEN_LEFT を 0.25 秒)/ DoorStage02(halign 1、SCREEN_RIGHT+658 → SCREEN_RIGHT)。
-- 効果音 DONK.ogg は原典どおり「ドアが動き始めてから 0.5 秒」。閉じ始めは Normal.lua の待ち 0.6 に合わせる
local DOOR_ZOOM  = 0.667
-- DDR SELECTION の導入ムービー(2026-09-20)。動画のぶんだけドアを後ろへずらす。
-- DOOR_WAIT はこのファイルの飾り(ステージ名 / バナー / 雷 / ロゴ / 効果音)全部の起点なので、ここ 1 行で追従する。
local INTRO = 0
if type(DDRSelectionIntroDelay) == "function" then
	local ok, d = pcall(DDRSelectionIntroDelay)
	if ok and type(d) == "number" then INTRO = d end
end
local DOOR_WAIT  = INTRO + 0.6
local DOOR_SLIDE = 0.25
local DONK_AT    = 0.5
local DOOR_W     = 658 * DOOR_ZOOM
local base = "_doors/DDRSelection/X2/"
local t = Def.ActorFrame{
	Def.ActorFrame{
		AnimOffCommand=cmd(diffusealpha,1;accelerate,0.4;diffusealpha,0);
		LoadActor(THEME:GetPathG("", base .. "left"))..{
			InitCommand=function(s) s:zoom(DOOR_ZOOM):halign(0):xy(SCREEN_LEFT - DOOR_W, SCREEN_CENTER_Y) end,
			OnCommand=function(s) s:sleep(DOOR_WAIT):linear(DOOR_SLIDE):x(SCREEN_LEFT) end,
		};
		LoadActor(THEME:GetPathG("", base .. "right"))..{
			InitCommand=function(s) s:zoom(DOOR_ZOOM):halign(1):xy(SCREEN_RIGHT + DOOR_W, SCREEN_CENTER_Y) end,
			OnCommand=function(s) s:sleep(DOOR_WAIT):linear(DOOR_SLIDE):x(SCREEN_RIGHT) end,
		};
	};
}
-- 2026-09-22: DONK は decorations/default.lua が「ドアが閉まる瞬間」に 2014 の stage 音声と同時に鳴らす
--   (Scripts の DDRSELECTION_STAGEIN_SOUNDS)。導入ムービーの無い回だけここで鳴らす(二重に鳴らさない)
local snd = (INTRO > 0) and "" or THEME:GetPathS("", "DDRSelection X2 Donk", true)
if snd ~= "" then
	t[#t+1] = Def.Sound{ File=snd, OnCommand=function(s) s:sleep(DOOR_WAIT + DONK_AT):queuecommand("Donk") end, DonkCommand=function(s) s:play() end }
end
return t
