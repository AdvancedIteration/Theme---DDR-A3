-- DDR SELECTION 段階 9(2026-09-17): 1st(IR)の FAILED
-- 原典: ScreenGameplay failed/default.lua(640x480): 黒 50% + ドアが 0.157 秒で閉じる(close.ogg)+ 青い FAILED
-- 起点は StartTransitioningMessageCommand(out / failed はゲームプレイ開始時に生成されるので OnCommand では走り終わってしまう)。
local skin = "1st"
local msg  = "_shared/message/DDRSelection/" .. skin .. "/"
local base = "_doors/DDRSelection/" .. skin .. "/"
local function G(n) return THEME:GetPathG("", n, true) end
local function Snd(n) return (type(DDRSelectionSoundPath) == "function") and DDRSelectionSoundPath(n) or nil end
local DIM = 0.5
local DOOR_SEC = 0.157
local TOTAL = 1.959
local DOOR_ZOOM = 0.667
local function Doors(wait, sec)
	local f = Def.ActorFrame{}
	local l, r = G(base .. "left"), G(base .. "right")
	if l ~= "" then f[#f+1] = Def.Sprite{ Texture=l, InitCommand=function(s) s:zoom(DOOR_ZOOM):xy(SCREEN_CENTER_X - SCREEN_WIDTH, SCREEN_CENTER_Y) end,
		StartTransitioningMessageCommand=function(s) s:sleep(wait):linear(sec):x(SCREEN_CENTER_X) end } end
	if r ~= "" then f[#f+1] = Def.Sprite{ Texture=r, InitCommand=function(s) s:zoom(DOOR_ZOOM):xy(SCREEN_CENTER_X + SCREEN_WIDTH, SCREEN_CENTER_Y) end,
		StartTransitioningMessageCommand=function(s) s:sleep(wait):linear(sec):x(SCREEN_CENTER_X) end } end
	return f
end

local doorSnd = Snd("DoorClose")
local t = Def.ActorFrame{
	Def.Quad{ InitCommand=function(s) s:diffusealpha(0) end, StartTransitioningMessageCommand=function(s) s:sleep(TOTAL) end };
	Def.Quad{ InitCommand=function(s) s:FullScreen():diffuse(Color.Black):diffusealpha(0) end, StartTransitioningMessageCommand=function(s) s:diffusealpha(DIM) end };
	Def.Actor{ StartTransitioningMessageCommand=function(s) if doorSnd then s:sleep(DOOR_SEC):queuecommand("Play") end end, PlayCommand=function(s) SOUND:PlayOnce(doorSnd) end };
	Doors(0, DOOR_SEC);
}
local txt = G(msg .. "FAILED")
if txt ~= "" then t[#t+1] = Def.Sprite{ Texture=txt, InitCommand=function(s) s:xy(SCREEN_CENTER_X, SCREEN_CENTER_Y + 2) end } end
return t
