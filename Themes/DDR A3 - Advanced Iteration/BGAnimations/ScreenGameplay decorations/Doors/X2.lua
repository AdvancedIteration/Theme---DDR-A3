-- DDR SELECTION [2008-2011] DDR X スキンのドア(開く側)。原典 doors open.lua: 0.25 秒で左右へ。
-- ステージ名(ステージ情報画面で出したままのもの)は原典 ScreenGameplay in.lua どおり 0.2 秒待って 0.05 秒で zoomx 1.5 / zoomy 0 に潰れる
local DOOR_ZOOM  = 0.667
local DOOR_SLIDE = 0.25
local DOOR_W     = 658 * DOOR_ZOOM
local base = "_doors/DDRSelection/X2/"
local t = Def.ActorFrame{
	LoadActor(THEME:GetPathG("", base .. "left"))..{
		InitCommand=function(s) s:zoom(DOOR_ZOOM):halign(0):xy(SCREEN_LEFT, SCREEN_CENTER_Y) end,
		OnCommand=function(s) s:linear(DOOR_SLIDE):x(SCREEN_LEFT - DOOR_W) end,
	};
	LoadActor(THEME:GetPathG("", base .. "right"))..{
		InitCommand=function(s) s:zoom(DOOR_ZOOM):halign(1):xy(SCREEN_RIGHT, SCREEN_CENTER_Y) end,
		OnCommand=function(s) s:linear(DOOR_SLIDE):x(SCREEN_RIGHT + DOOR_W) end,
	};
}
if type(DDRSelectionStageImage) == "function" and type(DDRSelectionStageShort) == "function" then
	local ok, p = pcall(function() return DDRSelectionStageImage(DDRSelectionStageShort()) end)
	if ok and type(p) == "string" and p ~= "" then
		t[#t+1] = Def.Sprite{ Texture=p,
			InitCommand=function(s) s:xy(SCREEN_CENTER_X, SCREEN_CENTER_Y + 3):zoom(0.97 * DOOR_ZOOM) end,
			OnCommand=function(s) s:sleep(0.2):linear(0.05):zoomx(1.5 * DOOR_ZOOM):zoomy(0) end,
		}
	end
end
return t
