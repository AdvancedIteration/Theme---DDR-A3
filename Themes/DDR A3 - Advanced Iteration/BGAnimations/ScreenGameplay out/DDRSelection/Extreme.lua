-- DDR SELECTION 段階 9(2026-09-17): Extreme(JP)の CLEARED
-- 原典: ScreenGameplay out/default.lua + normal/default.lua(854x480)。音は無い(声はエンジンの gameplay cleared)
-- 起点は StartTransitioningMessageCommand(out / failed はゲームプレイ開始時に生成されるので OnCommand では走り終わってしまう)。
local skin = "Extreme"
local msg  = "_shared/message/DDRSelection/" .. skin .. "/"
local base = "_doors/DDRSelection/" .. skin .. "/"
local function G(n) return THEME:GetPathG("", n, true) end
local function Snd(n) return (type(DDRSelectionSoundPath) == "function") and DDRSelectionSoundPath(n) or nil end
local FADE_SEC = 0.3        -- 黒へ
local STRIPE_SEC = 1.3      -- 緑の帯が走る時間
local TEXT_AT = 1.05        -- CLEARED が出る(原典 sleep,1.05)
local TEXT_HOLD = 1.9       -- 原典 sleep,0.4 + sleep,1.5
local TEXT_OUT = 0.333
local CURTAIN_AT, CURTAIN_SEC, CURTAIN_DY = 1.0, 0.4, 207   -- 黒い板(488x110、上 20% ぼかし)が下がって文字を見せる
local TOTAL = 5.0           -- 原典 out/default.lua の Def.Actor sleep(5)
-- 斜線の帯(原典 out/normal と failed の LeftToRight / RightToLeft: 128x32 の星の帯 + 黒い尾)。走り終えたら消す(Doors/Extreme.lua と同じ)
local function Stripe(tex, lr, x, y, dx)
	local f = Def.ActorFrame{
		InitCommand=function(s) s:xy(x, y) end,
		StartTransitioningMessageCommand=function(s) s:linear(STRIPE_SEC):addx(dx):sleep(0.001):diffusealpha(0) end,
	}
	if lr then
		f[#f+1] = Def.Quad{ InitCommand=function(s) s:halign(1):zoomto(1088, 32):diffuse(Color.Black):addx(-64) end }
	else
		f[#f+1] = Def.Quad{ InitCommand=function(s) s:halign(0):zoomto(SCREEN_WIDTH * 1.9, 32):diffuse(Color.Black):addx(64) end }
	end
	f[#f+1] = Def.Sprite{ Texture=tex }
	return f
end

local t = Def.ActorFrame{
	Def.Quad{ InitCommand=function(s) s:diffusealpha(0) end, StartTransitioningMessageCommand=function(s) s:sleep(TOTAL) end };
	Def.Quad{ InitCommand=function(s) s:FullScreen():diffuse(Color.Black):diffusealpha(0) end,
		StartTransitioningMessageCommand=function(s) s:linear(FADE_SEC):diffusealpha(1) end };
}
local lr, rl = G(base .. "clear stripe lr"), G(base .. "clear stripe rl")
if lr ~= "" and rl ~= "" then
	local pos = { 1, 2, 3, 4, 3, 2, 1 }
	for i = 1, 7 do t[#t+1] = Stripe(lr, true, SCREEN_LEFT - 64 * pos[i], SCREEN_CENTER_Y - 176 + 64 * (i - 1.75), SCREEN_WIDTH * 1.7) end
	local pos2 = { 1, 2, 3, 4, 3, 2, 1, 1 }
	for i = 1, 8 do t[#t+1] = Stripe(rl, false, SCREEN_RIGHT + 64 * pos2[i], SCREEN_CENTER_Y - 144 + 64 * (i - 1.75), -SCREEN_WIDTH * 1.7) end
end
local txt = G(msg .. "CLEARED")
if txt ~= "" then
	t[#t+1] = Def.Sprite{ Texture=txt, InitCommand=function(s) s:xy(SCREEN_CENTER_X, SCREEN_CENTER_Y - 6):diffusealpha(0) end,
		StartTransitioningMessageCommand=function(s) s:sleep(TEXT_AT):diffusealpha(1):sleep(TEXT_HOLD):linear(TEXT_OUT):diffusealpha(0) end }
	t[#t+1] = Def.Quad{ InitCommand=function(s) s:zoomto(488, 110):xy(SCREEN_CENTER_X, SCREEN_CENTER_Y - 4):fadetop(0.2):diffuse(Color.Black):diffusealpha(0) end,
		StartTransitioningMessageCommand=function(s) s:sleep(CURTAIN_AT):diffusealpha(1):linear(CURTAIN_SEC):addy(CURTAIN_DY):diffusealpha(0) end }
end
return t
