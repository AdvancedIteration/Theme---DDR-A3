-- DDR SELECTION 段階 9(2026-09-17): Extreme のリザルト入場(黒から明ける)
-- 原典: ScreenEvaluation in.lua: 黒 → 0.266 秒でフェード + _moreswoosh.ogg
-- 起点は StartTransitioningMessageCommand(out / failed はゲームプレイ開始時に生成されるので OnCommand では走り終わってしまう)。
local skin = "Extreme"
local msg  = "_shared/message/DDRSelection/" .. skin .. "/"
local base = "_doors/DDRSelection/" .. skin .. "/"
local function G(n) return THEME:GetPathG("", n, true) end
local function Snd(n) return (type(DDRSelectionSoundPath) == "function") and DDRSelectionSoundPath(n) or nil end
local FADE_SEC = 0.266
local swoosh = Snd("EvalSwoosh")
return Def.ActorFrame{
	Def.Actor{ OnCommand=function(s) if swoosh then s:queuecommand("Play") end end, PlayCommand=function(s) SOUND:PlayOnce(swoosh) end };
	Def.Quad{ InitCommand=function(s) s:FullScreen():diffuse(Color.Black):diffusealpha(1) end, OnCommand=function(s) s:linear(FADE_SEC):diffusealpha(0) end };
}
