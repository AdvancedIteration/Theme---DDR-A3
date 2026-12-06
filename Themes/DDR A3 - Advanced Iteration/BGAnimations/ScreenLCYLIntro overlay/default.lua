-- 適正レベル測定のゲスト救済(B 案)の導入画面。→ Scripts/07 LCYL.lua「ゲストの救済」/ metrics [ScreenLCYLIntro]
-- 本家(DDR A20 PLUS の動画): 画面中央の黒い帯に「キミの」「実力を」「測定しよう！」が 1 区切りずつ、たたきつけるように出る
-- (大きい状態から加速して縮み、少しめり込んで戻る。文字は横だけ少し潰す)。■で飛ばせる。
-- 流れ: 潰れた光る帯が左から入る → 縦に広がって黒い帯 + 文字(ゴースト付き)→ タイマー(ON のとき 15 秒)か ■で帯が閉じる → 次の画面。
-- 文字の画像は Tools_lcylart.py(text_<言語>_1〜3.png。高さ 150 px。日本語は極太明朝)。3 枚とも同じ大きさで、
-- 区切りの位置は画像の中にある。区切りの中心は同じツールが書く intro_layout.lua から読む(中心で拡大して出すため)。
--
-- IMPORTANT: 時間切れはエンジンに任せない(ScreenWithMenuElements の SM_MenuTimer は何もしない)。タイマー(metrics TimerSeconds=15)を
--   見張って 0 の直前にここで閉じる。進むのはここの StartTransitioningScreen だけ(2026-10-04)。
-- IMPORTANT: 画面に入った直後の ■ は受けない(SKIP_FROM)。リザルトで押していた決定がそのまま届くことがあるため。

local L = ({ jp_ = "jp", en_ = "en", kor_ = "kor" })[Language()] or "en"
local function Sound(k) if type(LCYLSound) == "function" then pcall(LCYLSound, k) end end
local function Log(msg) if LCYL_TRACE then Trace("[LCYL] " .. msg) end end

-- ---- 調整値 ------------------------------------------------------------------
local IN_AT      = 0.10   -- 画面に入ってから帯が入り始めるまで(2026-09-26: in トランジションの黒は外した = ScreenLCYLIntro in.redir)
local SLIDE      = 0.20   -- 潰れた帯が左から右へ入ってくる時間(本家: 高さが潰れた帯が速めにスライドイン)
local OPEN       = 0.15   -- 端まで入った帯が縦に広がる時間 / 閉じる時間
local TEXT_AT    = 0.00   -- 帯が広がり始めてから文字が出始めるまで(本家: 帯と同時)
local BAND_THIN  = 40     -- スライドイン中の帯の高さ(画面 px)
local FLASH_COLOR, FLASH_EDGE = "#FFE040", "#FF7A10"   -- スライドイン中の帯の光(中央 / 上下)。広がりながら消えて黒い帯になる
local CHUNKS     = 3      -- 文字の区切りの数(text_<言語>_1〜3.png)
local CHUNK_STEP = 0.32   -- 区切りと区切りの間隔
local CHUNK_IN   = 0.11   -- 1 区切りが落ちてくる時間(加速しながら縮む = たたきつける)
local CHUNK_FROM = 3.0    -- 出始めの大きさ(倍)
local CHUNK_HIT, CHUNK_HIT_SEC = 0.93, 0.05   -- 当たった瞬間に少しめり込む大きさ(倍)/ 戻る時間
local SQUASH_X   = 1.22   -- 文字の横の倍率。本家は横に引き伸ばされている(2026-09-26 ユーザー指摘。旧 0.88 = 潰し)
local GHOST_FROM, GHOST_TO, GHOST_ALPHA = 1.45, 1.06, 0.55   -- 文字のゴースト層: 本体より大きく出て、本体に寄りながら消える
local GHOST_SEC  = 0.30
local TEXT_IN    = (CHUNKS - 1) * CHUNK_STEP + CHUNK_IN + CHUNK_HIT_SEC * 2   -- 文字が出そろうまで
-- 着地(2026-10-04 ユーザー指定): 区切りごとに、その着地点の正面で「上下に引き延ばされた」状態から縦に縮んで着地する。
-- 横は動かさない(旧: 縦横とも 3 倍から縮めていたので、どれも同じ方向から来たように見えた)
local CHUNK_FROM_Y = 3.2  -- 出始めの縦の倍率
local GHOST_FROM_Y, GHOST_TO_Y = 5.0, 1.15   -- ゴースト層の縦の倍率(出始め / 消えるとき)
-- 文字が出そろった瞬間に、帯の上下の線を赤い薄い光の玉が走る(上 = 右から左 / 下 = 左から右)。
-- 端から端までは走らず、フェードインして走ってフェードアウトする。全体で ORB_SEC 秒以内
local ORB_SEC    = 0.45
local ORB_FADE   = 0.12   -- 出る / 消える時間(ORB_SEC の内側)
local ORB_FROM, ORB_TO = 300, -300   -- 上の玉の走る範囲(帯の中心からの x。下はこの逆)
local ORB_W, ORB_H = 220, 40         -- 玉の大きさ(ぼかしは縁のフェード)
local ORB_COLOR  = "#FF2030"
local ORB_CORE   = "#FF8080"   -- 芯(白寄りの赤)
local ORB_ALPHA  = 1.0
local ORB_SOFT   = 0.3       -- 縁のぼかし(片側の割合。0.5 だと左右・上下のぼかしが重なって見えなくなる)
-- 時間: メニュータイマーが ON なら画面のタイマー(metrics TimerSeconds = 15)で進む。OFF なら自動では進まず ■ で飛ばす
local TIMEOUT_EPS = 0.1
local SKIP_FROM  = 0.5    -- 画面に入ってからこの秒数までは ■ を受けない
local BAND_Y     = SCREEN_CENTER_Y
local BAND_H     = 132    -- 黒い帯の高さ(画面 px)
local BAND_ALPHA = 0.78
local LINE_H     = 3      -- 帯の上下の赤い線
local LINE_COLOR = "#FFFFFF"   -- 線は白(本家。2026-10-04。旧 赤の実線)
local GLOW_COLOR = "#FF2A1A"   -- 線の周りの赤い光彩
local GLOW_H     = 14     -- 赤い光彩の幅(線の外側と内側へ)
local TEXT_H     = 96     -- 文字の画像の画面上の高さ(画像は IMG_H px)
local IMG_H      = 150
local TEXT_MAXW  = SCREEN_WIDTH - 40

local leaving = false
local enteredAt = nil
local DRIVER = nil
local cbAdded = false

local function Leave(why)
	if leaving then return end
	leaving = true
	Log("導入画面を閉じる(" .. tostring(why) .. ")")
	MESSAGEMAN:Broadcast("LCYLIntroClose")
	if DRIVER then DRIVER:stoptweening():sleep(OPEN + 0.05):queuecommand("Go") end
end

local function OnInput(event)
	if not event or event.type ~= "InputEventType_FirstPress" then return false end
	if event.GameButton ~= "Start" and event.button ~= "Start" then return false end
	if leaving or not enteredAt then return false end
	if GetTimeSinceStart() - enteredAt < SKIP_FROM then return false end
	Sound("introSkip")
	Leave("■で飛ばす")
	return false
end

-- 帯: 高さの潰れた光る帯が左から右へ速めに入り、端まで入ったら縦に広がって黒い帯になる(2026-09-26 本家の動画)。
-- 横の動きは帯の枠(x)で、縦の広がりは中身ごとに(zoomto / y)。枠の zoomy で広げると上下の線まで太る。
local band = Def.ActorFrame{
	InitCommand = function(s) s:xy(SCREEN_CENTER_X - SCREEN_WIDTH - 40, BAND_Y) end,
	OnCommand = function(s)
		s:sleep(IN_AT):decelerate(SLIDE):x(SCREEN_CENTER_X):queuecommand("Expand")
	end,
	ExpandCommand = function(s) MESSAGEMAN:Broadcast("LCYLIntroExpand") end,
	LCYLIntroCloseMessageCommand = function(s) s:stoptweening():linear(OPEN):zoomy(0) end,
	-- 黒い帯
	Def.Quad{
		InitCommand = function(s) s:zoomto(SCREEN_WIDTH + 2, BAND_THIN):diffuse(color("#000000")):diffusealpha(BAND_ALPHA) end,
		LCYLIntroExpandMessageCommand = function(s) s:stoptweening():decelerate(OPEN):zoomto(SCREEN_WIDTH + 2, BAND_H) end,
	},
}
-- 上下の赤い線と、そのにじみ(帯の外側へ薄く)
for _, sgn in ipairs({ -1, 1 }) do
	band[#band + 1] = Def.Quad{
		InitCommand = function(s)
			local c = color(GLOW_COLOR)
			local soft, clear = { c[1], c[2], c[3], 0.8 }, { c[1], c[2], c[3], 0 }
			s:y(sgn * (BAND_THIN / 2 + GLOW_H / 2)):zoomto(SCREEN_WIDTH + 2, GLOW_H):blend("BlendMode_Add")
			if sgn < 0 then s:diffusetopedge(clear):diffusebottomedge(soft)
			else s:diffusetopedge(soft):diffusebottomedge(clear) end
		end,
		LCYLIntroExpandMessageCommand = function(s) s:stoptweening():decelerate(OPEN):y(sgn * (BAND_H / 2 + GLOW_H / 2)) end,
	}
	-- 内側(帯の中)へも光彩を少し
	band[#band + 1] = Def.Quad{
		InitCommand = function(s)
			local c = color(GLOW_COLOR)
			local soft, clear = { c[1], c[2], c[3], 0.6 }, { c[1], c[2], c[3], 0 }
			s:y(sgn * (BAND_THIN / 2 - GLOW_H / 4)):zoomto(SCREEN_WIDTH + 2, GLOW_H / 2):blend("BlendMode_Add")
			if sgn < 0 then s:diffusetopedge(soft):diffusebottomedge(clear)
			else s:diffusetopedge(clear):diffusebottomedge(soft) end
		end,
		LCYLIntroExpandMessageCommand = function(s) s:stoptweening():decelerate(OPEN):y(sgn * (BAND_H / 2 - GLOW_H / 4)) end,
	}
	band[#band + 1] = Def.Quad{
		InitCommand = function(s) s:y(sgn * BAND_THIN / 2):zoomto(SCREEN_WIDTH + 2, LINE_H):diffuse(color(LINE_COLOR)) end,
		LCYLIntroExpandMessageCommand = function(s) s:stoptweening():decelerate(OPEN):y(sgn * BAND_H / 2) end,
	}
end
-- スライドイン中の光(加算)。上下は橙、中央は黄。広がりながら消える
band[#band + 1] = Def.ActorFrame{
	InitCommand = function(s) s:blend("BlendMode_Add") end,
	Def.Quad{
		InitCommand = function(s) s:valign(1):zoomto(SCREEN_WIDTH + 2, BAND_THIN / 2):diffusetopedge(color(FLASH_EDGE)):diffusebottomedge(color(FLASH_COLOR)):blend("BlendMode_Add") end,
		LCYLIntroExpandMessageCommand = function(s) s:stoptweening():decelerate(OPEN):zoomto(SCREEN_WIDTH + 2, BAND_H / 2):diffusealpha(0) end,
	},
	Def.Quad{
		InitCommand = function(s) s:valign(0):zoomto(SCREEN_WIDTH + 2, BAND_THIN / 2):diffusetopedge(color(FLASH_COLOR)):diffusebottomedge(color(FLASH_EDGE)):blend("BlendMode_Add") end,
		LCYLIntroExpandMessageCommand = function(s) s:stoptweening():decelerate(OPEN):zoomto(SCREEN_WIDTH + 2, BAND_H / 2):diffusealpha(0) end,
	},
}

-- 文字の区切りの位置(Tools_lcylart.py が生成する intro_layout.lua。画像の px)。読めなければ全体の中央で出す
local LAYOUT = nil
pcall(function()
	local f = loadfile(THEME:GetPathB("ScreenLCYLIntro", "overlay/intro_layout.lua"))
	if f then LAYOUT = f() end
end)
local LY = (type(LAYOUT) == "table" and type(LAYOUT[L]) == "table") and LAYOUT[L] or nil
local IMG_W = (LY and tonumber(LY.w)) or 1020
if LY and tonumber(LY.h) then IMG_H = tonumber(LY.h) end
-- ユーザー自作の画像(handmade)は横の伸ばしを焼き込み済みなので引き伸ばさない
if LY and LY.handmade then SQUASH_X = 1.0 end
local TEXT_Z = TEXT_H / IMG_H
if IMG_W * TEXT_Z * SQUASH_X > TEXT_MAXW then TEXT_Z = TEXT_MAXW / (IMG_W * SQUASH_X) end

local t = Def.ActorFrame{ band }
-- 文字: 「キミの」「実力を」「測定しよう！」を 1 区切りずつ、その区切りの中心で大きい状態から縮めて出す
for i = 1, CHUNKS do
	local cx = (LY and LY.cx and tonumber(LY.cx[i])) or (IMG_W / 2)
	local dx = (cx - IMG_W / 2) * TEXT_Z * SQUASH_X   -- 区切りの中心の、画像の中心からのずれ(画面 px。横の潰しも含む)
	-- ゴースト層(加算): 本体と同時に、本体より大きく出て本体に寄りながら消える
	t[#t + 1] = Def.ActorFrame{
		InitCommand = function(s) s:xy(SCREEN_CENTER_X + dx, BAND_Y):diffusealpha(0) end,
		OnCommand = function(s)
			s:sleep(IN_AT + SLIDE + TEXT_AT + (i - 1) * CHUNK_STEP)
			 :zoomx(1):zoomy(GHOST_FROM_Y):diffusealpha(GHOST_ALPHA)
			 :decelerate(GHOST_SEC):zoomy(GHOST_TO_Y):diffusealpha(0)
		end,
		LCYLIntroCloseMessageCommand = function(s) s:stoptweening():diffusealpha(0) end,
		Def.Sprite{
			Texture = "text_" .. L .. "_" .. i .. ".png",
			InitCommand = function(s) s:x(-dx):zoomx(TEXT_Z * SQUASH_X):zoomy(TEXT_Z):blend("BlendMode_Add") end,
		},
	}
	t[#t + 1] = Def.ActorFrame{
		InitCommand = function(s) s:xy(SCREEN_CENTER_X + dx, BAND_Y):diffusealpha(0) end,
		OnCommand = function(s)
			s:sleep(IN_AT + SLIDE + TEXT_AT + (i - 1) * CHUNK_STEP)
			 :zoomx(1):zoomy(CHUNK_FROM_Y):diffusealpha(0):accelerate(CHUNK_IN):zoomy(1):diffusealpha(1)
			 :linear(CHUNK_HIT_SEC):zoomy(CHUNK_HIT):linear(CHUNK_HIT_SEC):zoomy(1)
		end,
		LCYLIntroCloseMessageCommand = function(s) s:stoptweening():linear(OPEN * 0.8):diffusealpha(0) end,
		Def.Sprite{
			Texture = "text_" .. L .. "_" .. i .. ".png",
			InitCommand = function(s) s:x(-dx):zoomx(TEXT_Z * SQUASH_X):zoomy(TEXT_Z) end,
		},
	}
end
-- 赤い光の玉(上下の線の上)
local ORB_AT = IN_AT + SLIDE + TEXT_AT + (CHUNKS - 1) * CHUNK_STEP   -- 3 つ目の区切り(とゴースト)が出る瞬間
for _, sgn in ipairs({ -1, 1 }) do
	local x0, x1 = ORB_FROM * -sgn, ORB_TO * -sgn   -- 上(sgn=-1)は右から左 / 下は左から右
	if sgn < 0 then x0, x1 = ORB_FROM, ORB_TO end
	t[#t + 1] = Def.ActorFrame{
		InitCommand = function(s) s:xy(SCREEN_CENTER_X + x0, BAND_Y + sgn * BAND_H / 2):diffusealpha(0):blend("BlendMode_Add") end,
		OnCommand = function(s)
			s:sleep(ORB_AT):linear(ORB_FADE):x(SCREEN_CENTER_X + x0 + (x1 - x0) * ORB_FADE / ORB_SEC):diffusealpha(1)
			 :linear(ORB_SEC - ORB_FADE * 2):x(SCREEN_CENTER_X + x1 - (x1 - x0) * ORB_FADE / ORB_SEC)
			 :linear(ORB_FADE):x(SCREEN_CENTER_X + x1):diffusealpha(0)
		end,
		LCYLIntroCloseMessageCommand = function(s) s:stoptweening():diffusealpha(0) end,
		-- 楕円の光(orb.png: 縁へ向かって滑らかに消える赤 + 白寄りの芯。2026-10-04 新規)
		Def.Sprite{ Texture = "orb.png", InitCommand = function(s)
			s:zoomto(ORB_W, ORB_H):diffusealpha(ORB_ALPHA):blend("BlendMode_Add") end },
	}
end

t[#t + 1] = Def.ActorFrame{   -- (進行役を包むだけ)
	-- 進行(時間で進む / 決定で飛ばす)。レイヤーの根の OnCommand は届かないことがあるので子で受ける
	Def.Actor{
		InitCommand = function(s)
			DRIVER = s
			leaving = false
			enteredAt = nil
			cbAdded = false
		end,
		OnCommand = function(s)
			enteredAt = GetTimeSinceStart()
			local top = SCREENMAN:GetTopScreen()
			if top and not cbAdded then
				pcall(function() top:AddInputCallback(OnInput) end)
				cbAdded = true
			end
			local timer = top and top:GetChild("Timer")
			local seconds = timer and timer:GetSeconds()
			Log("intro timer enabled=" .. tostring(PREFSMAN:GetPreference("MenuTimer"))
				.. " exists=" .. tostring(timer ~= nil) .. " seconds=" .. tostring(seconds)
				.. " x=" .. tostring(timer and timer:GetX()) .. " y=" .. tostring(timer and timer:GetY()))
			Log("導入画面 言語=" .. L)
			Sound("opening")
			s:sleep(IN_AT):queuecommand("OpenSound")
		end,
		OpenSoundCommand = function(s)
			Sound("intro")
			s:queuecommand("TimerPoll")
		end,
		-- メニュータイマーが ON のときだけ、0 になる直前に止めて閉じる(OFF ならタイマーは動かないので何もしない)
		TimerPollCommand = function(s)
			if leaving then return end
			local on = PREFSMAN:GetPreference("MenuTimer")
			local top = SCREENMAN:GetTopScreen()
			local timer = top and top:GetChild("Timer")
			if on and timer then
				local ok, sec = pcall(function() return timer:GetSeconds() end)
				if ok and type(sec) == "number" and sec <= TIMEOUT_EPS then
					pcall(function() timer:pause() end)
					Leave("時間")
					return
				end
			end
			s:sleep(0.05):queuecommand("TimerPoll")
		end,
		GoCommand = function(s)
			local top = SCREENMAN:GetTopScreen()
			if top and not top:IsTransitioning() then
				top:StartTransitioningScreen("SM_GoToNextScreen")
			end
		end,
		OffCommand = function(s)
			local top = SCREENMAN:GetTopScreen()
			if top and cbAdded then pcall(function() top:RemoveInputCallback(OnInput) end) end
			cbAdded = false
		end,
	},
}

return t
