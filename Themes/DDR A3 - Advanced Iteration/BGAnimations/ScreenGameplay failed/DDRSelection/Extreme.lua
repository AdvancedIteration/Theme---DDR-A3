-- DDR SELECTION 段階 9(2026-09-17): Extreme(JP)の FAILED
-- 原典: ScreenGameplay failed/default.lua(854x480)。紫の帯 + 黒 + FAILED(加算 3 枚のスラムイン)+ failed.ogg
-- 起点は StartTransitioningMessageCommand(out / failed はゲームプレイ開始時に生成されるので OnCommand では走り終わってしまう)。
local skin = "Extreme"
local msg  = "_shared/message/DDRSelection/" .. skin .. "/"
local base = "_doors/DDRSelection/" .. skin .. "/"
local function G(n) return THEME:GetPathG("", n, true) end
local function Snd(n) return (type(DDRSelectionSoundPath) == "function") and DDRSelectionSoundPath(n) or nil end
local FADE_AT, FADE_SEC = 1.0, 0.3     -- 黒へ(1 秒はプレイ画面が見える)
local STRIPE_SEC = 1.3
local SOUND_AT = 0.7
local TOTAL = 3.284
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

local sound = Snd("Failed")
local t = Def.ActorFrame{
	Def.Quad{ InitCommand=function(s) s:diffusealpha(0) end, StartTransitioningMessageCommand=function(s) s:sleep(TOTAL) end };
	Def.Actor{ StartTransitioningMessageCommand=function(s) if sound then s:sleep(SOUND_AT):queuecommand("Play") end end, PlayCommand=function(s) SOUND:PlayOnce(sound) end };
	Def.Quad{ InitCommand=function(s) s:FullScreen():diffuse(Color.Black):diffusealpha(0) end,
		StartTransitioningMessageCommand=function(s) s:sleep(FADE_AT):linear(FADE_SEC):diffusealpha(1) end };
}
local lr, rl = G(base .. "fail stripe lr"), G(base .. "fail stripe rl")
if lr ~= "" and rl ~= "" then
	local L = { {-64,-192},{-128,-128},{-192,-64},{-256,0},{-192,64},{-128,128},{-64,192} }
	for _, p in ipairs(L) do t[#t+1] = Stripe(lr, true, SCREEN_LEFT + p[1], SCREEN_CENTER_Y + p[2], SCREEN_WIDTH * 1.5) end
	local R = { {64,-224},{128,-160},{192,-96},{256,-32},{256,32},{192,96},{128,160},{64,224} }
	for _, p in ipairs(R) do t[#t+1] = Stripe(rl, false, SCREEN_RIGHT + p[1], SCREEN_CENTER_Y + p[2], -SCREEN_WIDTH * 1.7) end
end
local txt = G(msg .. "FAILED")
if txt ~= "" then
	-- 原典の 3 枚(A / B / C)。B だけが残って 1.829 秒保ち 0.333 秒で消える
	local copies = {
		{ zoom = 3.2, wait = 0.726, a = 0.4, tail = function(s) s:sleep(0.033):diffusealpha(0) end },
		{ zoom = 3.3, wait = 0.759, a = 0.2, tail = function(s) s:diffusealpha(1):sleep(1.829):linear(0.333):diffusealpha(0) end },
		{ zoom = 3.1, wait = 0.693, a = 0.6, tail = function(s) s:sleep(0.066):diffusealpha(0) end },
	}
	for _, c in ipairs(copies) do
		t[#t+1] = Def.Sprite{ Texture=txt, InitCommand=function(s) s:xy(SCREEN_CENTER_X, SCREEN_CENTER_Y):blend(Blend.Add):diffusealpha(0):zoom(c.zoom) end,
			StartTransitioningMessageCommand=function(s)
				s:sleep(c.wait):diffusealpha(c.a):sleep(0.198):linear(0.132):zoom(0.6):linear(0.033):zoom(1)
				c.tail(s)
			end }
	end
end
return t
