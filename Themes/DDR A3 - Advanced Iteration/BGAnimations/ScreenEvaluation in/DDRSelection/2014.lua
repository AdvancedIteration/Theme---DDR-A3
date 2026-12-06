-- DDR SELECTION 段階 9(2026-09-17): 2014 のリザルト入場(閉じたドアを開く)
-- 原典: X2 = doors open.lua(0.25 秒、音なし + grade.mp3)/ 2014 = ScreenEvaluation in/default.lua(0.25 秒待って 0.25 秒、swoosh + score.mp3)
-- 起点は StartTransitioningMessageCommand(out / failed はゲームプレイ開始時に生成されるので OnCommand では走り終わってしまう)。
local skin = "2014"
local msg  = "_shared/message/DDRSelection/" .. skin .. "/"
local base = "_doors/DDRSelection/" .. skin .. "/"
local function G(n) return THEME:GetPathG("", n, true) end
local function Snd(n) return (type(DDRSelectionSoundPath) == "function") and DDRSelectionSoundPath(n) or nil end
local DOOR_WAIT, DOOR_SEC = 0.25, 0.25
local DOOR_ZOOM = 0.667
local DOOR_TO = 370 * DOOR_ZOOM
local swoosh, score = Snd("EvalSwoosh"), Snd("EvalScore")   -- 原典: _swoosh normal(t=0)と score.mp3(t=0.5)
local t = Def.ActorFrame{
	Def.Quad{ InitCommand=function(s) s:diffusealpha(0) end, OnCommand=function(s) s:sleep(DOOR_WAIT + DOOR_SEC) end };
	Def.Actor{ OnCommand=function(s) if swoosh then s:queuecommand("Play") end end, PlayCommand=function(s) SOUND:PlayOnce(swoosh) end };
	Def.Actor{ OnCommand=function(s) if score then s:sleep(DOOR_WAIT + DOOR_SEC):queuecommand("Play") end end, PlayCommand=function(s) SOUND:PlayOnce(score) end };
}
local l, r = G(base .. "left"), G(base .. "right")
if l ~= "" then t[#t+1] = Def.Sprite{ Texture=l, InitCommand=function(s) s:zoom(DOOR_ZOOM):xy(SCREEN_CENTER_X, SCREEN_CENTER_Y) end,
	OnCommand=function(s) s:sleep(DOOR_WAIT):linear(DOOR_SEC):y(SCREEN_CENTER_Y - DOOR_TO) end } end
if r ~= "" then t[#t+1] = Def.Sprite{ Texture=r, InitCommand=function(s) s:zoom(DOOR_ZOOM):xy(SCREEN_CENTER_X, SCREEN_CENTER_Y) end,
	OnCommand=function(s) s:sleep(DOOR_WAIT):linear(DOOR_SEC):y(SCREEN_CENTER_Y + DOOR_TO) end } end
return t
