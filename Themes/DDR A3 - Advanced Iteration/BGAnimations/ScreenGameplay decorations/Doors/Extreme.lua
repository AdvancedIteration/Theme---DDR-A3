-- DDR SELECTION [2001-2002] DDRMAX - EXTREME スキン(開く側)。原典 DDR-EXTREME-JP-SM5-master/BGAnimations/ScreenGameplay in/default.lua(854x480 ネイティブ):
-- 黒が 0.4 秒で抜け、緑の斜線(128x32)+ 黒い尾(travelDist x 32)が 6 段ずつ左右へ 0.4 秒で走り抜ける(travelDist = SCREEN_WIDTH x 1.7)。
-- 上下の黒帯は無い(上の帯は原典 underlay = lifeframe の topBand が担う)
local base = "_doors/DDRSelection/Extreme/"
local function G(n) return THEME:GetPathG("", base .. n, true) end
local lr, rl = G("stripe lr"), G("stripe rl")
local TRAVEL = SCREEN_WIDTH * 1.7
local SEC = 0.4
local t = Def.ActorFrame{
	Def.Quad{ InitCommand=function(s) s:FullScreen():diffuse(Color.Black):diffusealpha(1) end, OnCommand=function(s) s:linear(SEC):diffusealpha(0) end };
}
for i = 1, 6 do
	-- 左 → 右
	local y = SCREEN_CENTER_Y - 176 + 64 * (i - 1)
	t[#t+1] = Def.ActorFrame{
		InitCommand=function(s) s:xy(SCREEN_LEFT - 64 * i, y) end,
		OnCommand=function(s) s:linear(SEC):addx(TRAVEL):sleep(0.001):diffusealpha(0) end,   -- 走り終えたら消す(原典は in 遷移ごと消えるが、ここは曲中ずっと生きる層)
		Def.Quad{ InitCommand=function(s) s:halign(1):x(-64):zoomto(TRAVEL, 32):diffuse(Color.Black) end };
		(lr ~= "" and Def.Sprite{ Texture=lr, InitCommand=function(s) s:x(0) end } or Def.Actor{});
	}
	-- 右 → 左
	local y2 = SCREEN_CENTER_Y - 144 + 64 * (i - 1)
	t[#t+1] = Def.ActorFrame{
		InitCommand=function(s) s:xy(SCREEN_RIGHT + 64 * i, y2) end,
		OnCommand=function(s) s:linear(SEC):addx(-TRAVEL):sleep(0.001):diffusealpha(0) end,
		Def.Quad{ InitCommand=function(s) s:halign(0):x(64):zoomto(TRAVEL, 32):diffuse(Color.Black) end };
		(rl ~= "" and Def.Sprite{ Texture=rl, InitCommand=function(s) s:x(0) end } or Def.Actor{});
	}
end
return t
