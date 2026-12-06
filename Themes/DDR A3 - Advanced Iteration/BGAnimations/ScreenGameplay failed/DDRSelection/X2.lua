-- DDR SELECTION 段階 9(2026-09-17): X2(Inori)の FAILED
-- 原典: ScreenGameplay failed/default.lua + failed.lua(1280x720)。エンジンの BeginFailedDelay(1.0 秒)の後に走る
-- 起点は StartTransitioningMessageCommand(out / failed はゲームプレイ開始時に生成されるので OnCommand では走り終わってしまう)。
local skin = "X2"
local msg  = "_shared/message/DDRSelection/" .. skin .. "/"
local base = "_doors/DDRSelection/" .. skin .. "/"
local function G(n) return THEME:GetPathG("", n, true) end
local function Snd(n) return (type(DDRSelectionSoundPath) == "function") and DDRSelectionSoundPath(n) or nil end
local K = SCREEN_WIDTH / 1280
local LETTER_ZOOM = 0.71 * K      -- 原典 failed.lua の zoom
local LETTER_SEC = 0.05
local STAGGER = 0.05
local HOLD = 4.0            -- 最初の文字が出てから保つ時間(原典 sleep,4.0)
local OUT_SEC = 0.2         -- 落ちながら消える(accelerate 0.2、+30px)
local OUT_DY = 30
local TOTAL = LETTER_SEC + HOLD + OUT_SEC + STAGGER * 0   -- 4.25 秒(原典の最長 = 最初の文字)
local DOOR_SEC = 0.25
local DOOR_ZOOM = 0.667
local DOOR_W = 658 * DOOR_ZOOM
local function Doors()
	local f = Def.ActorFrame{}
	local l, r = G(base .. "left"), G(base .. "right")
	if l ~= "" then f[#f+1] = Def.Sprite{ Texture=l, InitCommand=function(s) s:zoom(DOOR_ZOOM):halign(0):xy(SCREEN_LEFT - DOOR_W, SCREEN_CENTER_Y) end,
		StartTransitioningMessageCommand=function(s) s:linear(DOOR_SEC):x(SCREEN_LEFT) end } end
	if r ~= "" then f[#f+1] = Def.Sprite{ Texture=r, InitCommand=function(s) s:zoom(DOOR_ZOOM):halign(1):xy(SCREEN_RIGHT + DOOR_W, SCREEN_CENTER_Y) end,
		StartTransitioningMessageCommand=function(s) s:linear(DOOR_SEC):x(SCREEN_RIGHT) end } end
	return f
end

local FAIL = { {"failF01",-294},{"failF02",-151},{"failF03",-44},{"failF04",44},{"failF05",169},{"failF06",298} }
local function Letters()
	local lf = Def.ActorFrame{ InitCommand=function(s) s:xy(SCREEN_CENTER_X, SCREEN_CENTER_Y + 6 * K) end }
	for i, L in ipairs(FAIL) do
		local p = G(msg .. L[1])
		if p ~= "" then
			local st = STAGGER * (i - 1)
			local x = L[2] * K
			lf[#lf+1] = Def.Sprite{ Texture=p, InitCommand=function(s) s:diffusealpha(0):zoom(LETTER_ZOOM) end,
				StartTransitioningMessageCommand=function(s) s:sleep(st):linear(LETTER_SEC):x(x):diffusealpha(1):sleep(HOLD - st):accelerate(OUT_SEC):diffusealpha(0):addy(OUT_DY * K) end }
			lf[#lf+1] = Def.Sprite{ Texture=p, InitCommand=function(s) s:diffusealpha(0):zoom(LETTER_ZOOM):blend(Blend.Add) end,
				StartTransitioningMessageCommand=function(s) s:sleep(st):linear(LETTER_SEC):x(x):diffusealpha(0):sleep(0.2):linear(0.01):diffusealpha(1):linear(0.1):diffusealpha(0) end }
		end
	end
	return lf
end

local sound = Snd("Failed")
return Def.ActorFrame{
	Def.Quad{ InitCommand=function(s) s:diffusealpha(0) end, StartTransitioningMessageCommand=function(s) s:sleep(TOTAL) end };
	Def.Actor{
		StartTransitioningMessageCommand=function(s) if sound then s:queuecommand("Play") end end,
		PlayCommand=function(s) SOUND:PlayOnce(sound) end,
	};
	Doors();
	Letters();
}
