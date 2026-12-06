-- DDR SELECTION 段階 9(2026-09-17): X2(Inori)の CLEARED
-- 原典: ScreenGameplay out/default.lua + cleared.lua + Tohoku.lua(1280x720)
-- 起点は StartTransitioningMessageCommand(out / failed はゲームプレイ開始時に生成されるので OnCommand では走り終わってしまう)。
local skin = "X2"
local msg  = "_shared/message/DDRSelection/" .. skin .. "/"
local base = "_doors/DDRSelection/" .. skin .. "/"
local function G(n) return THEME:GetPathG("", n, true) end
local function Snd(n) return (type(DDRSelectionSoundPath) == "function") and DDRSelectionSoundPath(n) or nil end
local K = SCREEN_WIDTH / 1280
local T0 = 2.0              -- 曲が終わってから文字が出るまで(原典 sleep,2)
local LETTER_SEC = 0.05     -- 1 文字が中央から滑り出す時間
local STAGGER = 0.05        -- 文字ごとの遅れ
local HOLD = 4.0            -- 最初の文字が出てから保つ時間(原典 sleep,4.0。以後の文字は stagger ぶん短い)
local SOUND_AT = 0.2        -- ClearedSong.mp3(6.45 秒)を鳴らす時刻
local TOTAL = T0 + LETTER_SEC + HOLD + STAGGER * 6   -- 6.05 秒 = 原典の最長 tween
local DOOR_AT, DOOR_SEC = 2.0, 1.0
local DOOR_ZOOM = 0.667
local DOOR_W = 658 * DOOR_ZOOM
local function Doors()
	local f = Def.ActorFrame{}
	local l, r = G(base .. "left"), G(base .. "right")
	if l ~= "" then f[#f+1] = Def.Sprite{ Texture=l, InitCommand=function(s) s:zoom(DOOR_ZOOM):halign(0):xy(SCREEN_LEFT - DOOR_W, SCREEN_CENTER_Y) end,
		StartTransitioningMessageCommand=function(s) s:sleep(DOOR_AT):linear(DOOR_SEC):x(SCREEN_LEFT) end } end
	if r ~= "" then f[#f+1] = Def.Sprite{ Texture=r, InitCommand=function(s) s:zoom(DOOR_ZOOM):halign(1):xy(SCREEN_RIGHT + DOOR_W, SCREEN_CENTER_Y) end,
		StartTransitioningMessageCommand=function(s) s:sleep(DOOR_AT):linear(DOOR_SEC):x(SCREEN_RIGHT) end } end
	return f
end

-- 文字(中央 x=0 から原典の x へ 0.05 秒で滑り出し、加算合成の複製が 0.2 秒後に一瞬光る)
local CLEAR = { {"clearC01",-379},{"clearC02",-259},{"clearC03",-142},{"clearC04",-12},{"clearC05",125},{"clearC06",250},{"clearC07",378} }
-- Tohoku EVOLVED は PRAY FOR ALL(原典 Tohoku.lua。P07 は原典に無く P02 を 2 回使う)
local PRAY  = { {"prayP01",-420},{"prayP02",-325},{"prayP03",-245},{"prayP04",-145},{"prayP05",-5},{"prayP06",75},{"prayP02",160},{"prayP08",320},{"prayP09",420},{"prayP10",465} }
local tohoku = false
pcall(function() local so = GAMESTATE:GetCurrentSong(); tohoku = (so ~= nil and so:GetDisplayFullTitle() == "Tohoku EVOLVED") end)
local letters = tohoku and PRAY or CLEAR
local PRAY_STAGGER_CAP = 0.30   -- 原典 Tohoku.lua は 7 文字目以降の遅れが 0.30 で頭打ち

local function Letters()
	local lf = Def.ActorFrame{ InitCommand=function(s) s:xy(SCREEN_CENTER_X, SCREEN_CENTER_Y) end }
	-- 文字の下の鏡像(原典 reflect.png。2.3 秒に 0.2 秒でフェードイン)
	local rf = G(msg .. "clear reflect")
	if rf ~= "" and not tohoku then
		lf[#lf+1] = Def.Sprite{ Texture=rf, InitCommand=function(s) s:diffusealpha(0):zoom(K):y(152 * K) end,
			StartTransitioningMessageCommand=function(s) s:sleep(T0 + 0.10):linear(0.2):diffusealpha(1) end }
	end
	for i, L in ipairs(letters) do
		local p = G(msg .. L[1])
		if p ~= "" then
			local st = STAGGER * (i - 1)
			if tohoku and st > PRAY_STAGGER_CAP then st = PRAY_STAGGER_CAP end
			local x = L[2] * K
			lf[#lf+1] = Def.Sprite{ Texture=p, InitCommand=function(s) s:diffusealpha(0):zoom(K) end,
				StartTransitioningMessageCommand=function(s) s:sleep(T0 + st):linear(LETTER_SEC):x(x):diffusealpha(1) end }
			lf[#lf+1] = Def.Sprite{ Texture=p, InitCommand=function(s) s:diffusealpha(0):zoom(K):blend(Blend.Add) end,
				StartTransitioningMessageCommand=function(s) s:sleep(T0 + st):linear(LETTER_SEC):x(x):diffusealpha(0):sleep(0.2):linear(0.01):diffusealpha(1):linear(0.1):diffusealpha(0) end }
		end
	end
	return lf
end

local sound = Snd("Cleared")
return Def.ActorFrame{
	-- 尺
	Def.Quad{ InitCommand=function(s) s:diffusealpha(0) end, StartTransitioningMessageCommand=function(s) s:sleep(TOTAL) end };
	Def.Actor{
		StartTransitioningMessageCommand=function(s) if sound then s:sleep(SOUND_AT):queuecommand("Play") end end,
		PlayCommand=function(s) SOUND:PlayOnce(sound) end,
	};
	Doors();
	Letters();
}
