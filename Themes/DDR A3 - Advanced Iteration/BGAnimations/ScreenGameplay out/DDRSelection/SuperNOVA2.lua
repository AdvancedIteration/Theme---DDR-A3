-- DDR SELECTION 段階 9(2026-09-17): SuperNOVA2 の CLEARED
-- 原典: ScreenGameplay cleared/BGAnimation.ini + Eval_In_cleared(640x480)
-- 起点は StartTransitioningMessageCommand(out / failed はゲームプレイ開始時に生成されるので OnCommand では走り終わってしまう)。
local skin = "SuperNOVA2"
local msg  = "_shared/message/DDRSelection/" .. skin .. "/"
local base = "_doors/DDRSelection/" .. skin .. "/"
local function G(n) return THEME:GetPathG("", n, true) end
local function Snd(n) return (type(DDRSelectionSoundPath) == "function") and DDRSelectionSoundPath(n) or nil end
local DOOR_SEC = 0.792        -- ドアが閉じる(CLEARED 0.792 / FAILED 0.198)
local TEXT_WAIT = 0       -- 文字が出るまで(FAILED は 0.066)
local TEXT_IN = 0.198         -- 横 4 倍・縦 0 から等倍へ
local TEXT_HOLD = 2.604
local TEXT_OUT = 0.132
local TOTAL = TEXT_WAIT + TEXT_IN + TEXT_HOLD + TEXT_OUT   -- 2.934 秒。原典はこの間にドアが開き始める(2.802)が、こちらはリザルト in で開く
local DOOR_ZOOM = 0.667
local function Doors(sec)
	local f = Def.ActorFrame{}
	local l, r = G(base .. "left"), G(base .. "right")
	if l ~= "" then f[#f+1] = Def.Sprite{ Texture=l, InitCommand=function(s) s:zoom(DOOR_ZOOM):xy(SCREEN_CENTER_X - SCREEN_WIDTH, SCREEN_CENTER_Y) end,
		StartTransitioningMessageCommand=function(s) s:linear(sec):x(SCREEN_CENTER_X) end } end
	if r ~= "" then f[#f+1] = Def.Sprite{ Texture=r, InitCommand=function(s) s:zoom(DOOR_ZOOM):xy(SCREEN_CENTER_X + SCREEN_WIDTH, SCREEN_CENTER_Y) end,
		StartTransitioningMessageCommand=function(s) s:linear(sec):x(SCREEN_CENTER_X) end } end
	return f
end

local sound, doorSnd = Snd("Cleared"), Snd("DoorClose")   -- 原典 cleared.mp3 と eval_in.mp3(どちらも t=0)
local t = Def.ActorFrame{
	Def.Quad{ InitCommand=function(s) s:diffusealpha(0) end, StartTransitioningMessageCommand=function(s) s:sleep(TOTAL) end };
	Def.Actor{ StartTransitioningMessageCommand=function(s) if sound then s:queuecommand("Play") end end, PlayCommand=function(s) SOUND:PlayOnce(sound) end };
	Def.Actor{ StartTransitioningMessageCommand=function(s) if doorSnd then s:queuecommand("Play") end end, PlayCommand=function(s) SOUND:PlayOnce(doorSnd) end };
	Doors(DOOR_SEC);
}
local txt = G(msg .. "CLEARED")
if txt ~= "" then
	t[#t+1] = Def.Sprite{ Texture=txt, InitCommand=function(s) s:xy(SCREEN_CENTER_X, SCREEN_CENTER_Y):diffusealpha(0):zoomx(4):zoomy(0) end,
		StartTransitioningMessageCommand=function(s) s:sleep(TEXT_WAIT):linear(TEXT_IN):diffusealpha(1):zoom(1):sleep(TEXT_HOLD):linear(TEXT_OUT):zoomx(4):zoomy(0):diffusealpha(0) end }
end
return t
