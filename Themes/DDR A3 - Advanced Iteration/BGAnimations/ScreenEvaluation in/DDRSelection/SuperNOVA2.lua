-- DDR SELECTION 段階 9(2026-09-17): SuperNOVA2 のリザルト入場(閉じたドアを開く)
-- 原典: Eval_In_* の末尾(0.2 秒で開く)+ ScreenEvaluationStage in の grade.mp3
-- 起点は StartTransitioningMessageCommand(out / failed はゲームプレイ開始時に生成されるので OnCommand では走り終わってしまう)。
local skin = "SuperNOVA2"
local msg  = "_shared/message/DDRSelection/" .. skin .. "/"
local base = "_doors/DDRSelection/" .. skin .. "/"
local function G(n) return THEME:GetPathG("", n, true) end
local function Snd(n) return (type(DDRSelectionSoundPath) == "function") and DDRSelectionSoundPath(n) or nil end
local DOOR_SEC = 0.2
local DOOR_ZOOM = 0.667
local score = Snd("EvalScore")
local t = Def.ActorFrame{
	Def.Quad{ InitCommand=function(s) s:diffusealpha(0) end, OnCommand=function(s) s:sleep(DOOR_SEC) end };
	Def.Actor{ OnCommand=function(s) if score then s:queuecommand("Play") end end, PlayCommand=function(s) SOUND:PlayOnce(score) end };
}
local l, r = G(base .. "left"), G(base .. "right")
if l ~= "" then t[#t+1] = Def.Sprite{ Texture=l, InitCommand=function(s) s:zoom(DOOR_ZOOM):xy(SCREEN_CENTER_X, SCREEN_CENTER_Y) end,
	OnCommand=function(s) s:linear(DOOR_SEC):x(SCREEN_CENTER_X - SCREEN_WIDTH) end } end
if r ~= "" then t[#t+1] = Def.Sprite{ Texture=r, InitCommand=function(s) s:zoom(DOOR_ZOOM):xy(SCREEN_CENTER_X, SCREEN_CENTER_Y) end,
	OnCommand=function(s) s:linear(DOOR_SEC):x(SCREEN_CENTER_X + SCREEN_WIDTH) end } end
return t
