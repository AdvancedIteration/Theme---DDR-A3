-- DDR SELECTION [1998-2001] 1st - 5th スキンのドア(開く側)。元は DDR SELECTION/DDR1st/BGAnimations/_dooropen/default.lua
-- (中央で合わさった金属板が左右へ 0.734 秒で開く)。→ docs/ddr-selection.md「段階 3a」。開く音は無い(Sounds/DDRSelection 1st DoorOpen.redir = _silent)
local DOOR_ZOOM  = 0.667
local DOOR_SLIDE = 0.734   -- 1st の原典と同じ

local base = "_doors/DDRSelection/1st/"
return Def.ActorFrame{
	Def.Quad{
		InitCommand=function(s) s:FullScreen():diffuse(Color.Black):diffusealpha(1) end,
		OnCommand=function(s) s:linear(0.05):diffusealpha(0) end,
	};
	LoadActor(THEME:GetPathG("", base .. "left"))..{
		InitCommand=function(s) s:zoom(DOOR_ZOOM):xy(SCREEN_CENTER_X, SCREEN_CENTER_Y) end,
		OnCommand=function(s) s:linear(DOOR_SLIDE):x(SCREEN_CENTER_X - SCREEN_WIDTH) end,
	};
	LoadActor(THEME:GetPathG("", base .. "right"))..{
		InitCommand=function(s) s:zoom(DOOR_ZOOM):xy(SCREEN_CENTER_X, SCREEN_CENTER_Y) end,
		OnCommand=function(s) s:linear(DOOR_SLIDE):x(SCREEN_CENTER_X + SCREEN_WIDTH) end,
	};
};
