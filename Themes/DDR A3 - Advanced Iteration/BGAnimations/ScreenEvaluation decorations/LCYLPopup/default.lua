-- 適正レベル測定(LET'S CHECK YOUR LEVEL!)のリザルト演出。→ Scripts/07 LCYL.lua「リザルトの演出」
-- 本家(DDR A20 PLUS の動画): 画面上部に難易度の選び方の図解、自分の側に「測定結果」→「オススメ楽曲」の窓。
-- 画像は Tools_lcylart.py で生成(win_result_<言語> / win_rec_<言語> / over / guide_<言語>)。
-- 「測定結果」の窓は本家の動画のキャプチャ(検証/LCYL (180) / (181))から作った 784x1000。中の位置はキャプチャの px(CAP_*)で書く。
--
-- 流れ(2026-09-25 ユーザー指定):
--   窓 1 が開く(_swoosh in)→ 足あとが 1 つずつ点く(LCYL foot)→ 点き切ったら ◎ が広がり足が光る(LCYL result。ring.png)
--   → 適正レベルの数字(LCYL level)
--   → **決定(■)で閉じる**(_swoosh out)→ 窓 2 が開く(MusicWheel sort)→ **決定で閉じる**(_swoosh out)→ 下のページに結果
--   メニュータイマーが 0 になったら: 窓 1 の途中なら閉じて窓 2 を出し、残りを 10 秒に(LCYL_POPUP_TIME.timeoutRec)。
--   窓 2 のときに 0 なら閉じて次の画面へ。
-- 数字は段位認定の BreakTime と同じ 2 枚重ね(Fonts/BreakBorder = 光る縁 / Fonts/BreakNumber = 白)。
--
-- IMPORTANT: 窓の間はそのプレイヤーの入力をテーマが握る(set_input_redirected)。握ったまま画面が終わると
--   次の画面が操作できなくなるので、窓の終わり / Off / 保険(Init)で必ず戻す。
-- IMPORTANT: タイマーは止めない。0 になる直前(TIMEOUT_EPS)にこちらで pause して処理する(エンジンの時間切れを出させない)。
--   退場中(IsTransitioning)は見ない(MenuTimer::Stop が残りを 0 に書き換えるため)。
-- IMPORTANT: 図解は上部のグレード・スコア・ジャケットを覆う(本家もこの回はそれらを出さない)。
-- IMPORTANT: playcommand は子孫へ伝わる。窓・数字・矢印のコマンド名を重ねないこと(Open / Show / ShowOver / Light)。

local L = ({ jp_ = "jp", en_ = "en", kor_ = "kor" })[Language()] or "en"
local T = (type(LCYL_POPUP_TIME) == "table") and LCYL_POPUP_TIME or {}
local function TM(k, d) local v = T[k]; if type(v) == "number" then return v end return d end
local function Sound(k) if type(LCYLSound) == "function" then pcall(LCYLSound, k) end end
local function Log(msg) if LCYL_TRACE then Trace("[LCYL] " .. msg) end end

-- ---- 配置(画面 px)----------------------------------------------------------
-- 窓は自分の側の「測定結果」のページ(decorations/default.lua の frame。cx-164 / cx+168)の上に重ねる
local POP_X = { [PLAYER_1] = SCREEN_CENTER_X - 164, [PLAYER_2] = SCREEN_CENTER_X + 168 }
local POP_Y = SCREEN_CENTER_Y + 6
-- 測定結果の窓(キャプチャの px → 画面 px)
local CAP_W, CAP_H = 550, 702             -- キャプチャの大きさ(Tools_lcylart.py の CAP_W / CAP_H)
local CAP_IMG_H = 1000                    -- 画像の高さ(CAP_OUT_H)
local WIN_A_H = 316                       -- 窓の画面上の高さ
local K = WIN_A_H / CAP_H                 -- キャプチャ 1 px = 画面 K px
local function CX(x) return (x - CAP_W / 2) * K end
local function CY(y) return (y - CAP_H / 2) * K end
local FOOT_X0, FOOT_STEP, FOOT_Y, FOOT_H = 100, 70.4, 290, 100   -- 足あとの枠(6 つ)の中心と、足あとの高さ
local FOOT_IMG_H = 128                                           -- foot_on.png の高さ
local DIGIT_X, DIGIT_Y, DIGIT_H = 356, 520, 86                   -- 適正レベルの数字(中心・字の高さ)
local DIGIT_INK_H = 95                                           -- BreakNumber の字の高さ(フォントの px)
local DIGIT_BORDER = color("1,0.95,0.2,1")                       -- 縁の色(段位の BreakTime と同じ黄)
local OVER_X, OVER_Y, OVER_H = 440, 532, 108                     -- 「over」の矢印(中心・高さ)
local OVER_IMG_H = 112
local OVER_IN = 0.8                                              -- 数字が出そろってから矢印がフェードインする時間
local OVER_PULSE, OVER_LOW = 1.2, 0.2                            -- その後ゆっくり薄く ⇔ 濃くを繰り返す(片道の秒 / 薄いときの濃さ)
-- 足あとが点き切ったとき(LCYL result の音と同時): 点いた足の中央から ◎ が広がり、広がりながらすぐふわっと消える。足は一瞬光る
-- (本家の動画のコマ 検証/LCYL/素材/foot_sequence.png。2026-09-25: 薄く・大きく・すぐ消える、にユーザー指定で変更)
-- IMPORTANT: 1 つの表にまとめてある(このファイルは関数の上位値が Lua 5.1 の上限 60 に近い。定数を local で増やすと読み込みに失敗する)
local RING = {
	D = 190,              -- 広がりきった ◎ の外側の直径(キャプチャの px)
	IMG_D = 0.92 * 256,   -- ring.png の外側の円の直径(画像の px)
	FROM = 0.2,           -- 広がり始めの大きさ(倍)
	ALPHA = 0.55,         -- 出た瞬間の濃さ
	MID = 0.22,           -- 広がりきったときの濃さ
	GROW = 0.3,           -- 広がる時間(薄れながら)
	FADE = 0.18,          -- そこから消えきるまで
	DRIFT = 1.08,         -- 消えながらさらに広がる割合
	-- 点いた足のゴースト層(2026-09-26): ◎ と同時に始まり、足の形のまま広がりながら消える → 消えた直後に次が広がる、の繰り返し
	GHOST_SEC = 0.7,      -- 1 回で広がって消えるまで(0.3 は速かった。2026-09-26)
	GHOST_TO = 1.35,      -- 広がりきった大きさ(足の何倍)
	GHOST_ALPHA = 0.45,   -- 出た瞬間の濃さ(加算合成なので「若干」光る程度)
	GHOST_COLOR = color("1,0.45,0.9,1"),   -- 桃(足の縁の色)
}
local FLASH_SEC = 0.35                    -- 足が光ってから戻るまで
local FLASH_COLOR = color("1,1,1,0.95")
-- 図解は decorations/default.lua の LCYL_GUIDE_*(名前プレートなどより下の層に置くため、この窓とは別の層)
-- オススメ楽曲の窓(2026-09-25 作り直し。素材 frame_base.png = 784x1000 を Tools_lcylart.py で合成)。
-- 位置は画像の px(Tools_lcylart.py の REC_*。本家の英語版の画面 frame_base 参考.png から写した)
local REC_IMG_W, REC_IMG_H = 784, 1000
local RZ = WIN_A_H / REC_IMG_H            -- 測定結果の窓と同じ高さで出す
local function RX(x) return (x - REC_IMG_W / 2) * RZ end
local function RY(y) return (y - REC_IMG_H / 2) * RZ end
local REC_PITCH = 137 / 0.704             -- 行の間隔
local JK_CX, JK_CY, JK_SIZE = 121.5, 281.3, 166          -- ジャケット(中心・一辺。1 行目)
local TITLE_X, TITLE_Y, TITLE_CAP, TEXT_W = 333.8, 252.8, 25.6, 379   -- 曲名(左端・中心・字の高さ・幅の上限)
local DIFF_X, DIFF_Y, DIFF_CAP = 335.2, 308.9, 29.8      -- 難易度の名前
if L == "jp" then
	-- 日本語版は本家の日本語の画面(frame_base 日本語参考.png)から写した値。曲名の字が大きく、難易度は左に寄る
	TITLE_X, TITLE_CAP = 336.2, 33.0
	DIFF_X, DIFF_Y, DIFF_CAP = 330.5, 308.4, 32.8
end
local TEXT_FONT = "_helveticaneuelt w1g 75 bd 24px"       -- 曲名(日本語も出る)。字の高さ 17(Baseline 26 - Top 9)
local TEXT_FONT_CAP = 17
local DIFF_FONT = "_helveticaneuelt pro 55 roman 17px"    -- 難易度の名前(本家は細い字)。字の高さ 13
local DIFF_FONT_CAP = 13
local DIFF_BOTTOM = 0.72                                  -- 難易度の色の下端の暗さ(上 = 色そのまま)
local DIFF = {
	Difficulty_Beginner  = { "BEGINNER",  "#1ED6FF" },
	Difficulty_Easy      = { "BASIC",     "#FFAA19" },
	Difficulty_Medium    = { "DIFFICULT", "#FF1E3C" },
	Difficulty_Hard      = { "EXPERT",    "#32EB19" },
	Difficulty_Challenge = { "CHALLENGE", "#EB1EFF" },
	Difficulty_Edit      = { "EDIT",      "#BBBBBB" },
}
local FOOT_ON = THEME:GetPathB("ScreenEvaluation", "decorations/frame/lcyl/foot_on.png")
-- メニュータイマー
local TIMEOUT_EPS = 0.1                   -- 残りがこれ以下になったら(0 になる前に)止めて処理する
local TIMEOUT_JUMP = 0.5                  -- 1 フレームでこれより大きく減ったら(Stop 等)時間切れとみなさない

local players = {}
for _, pn in ipairs(GAMESTATE:GetEnabledPlayers()) do
	if type(LCYLPopupWanted) == "function" and LCYLPopupWanted(pn) then players[#players + 1] = pn end
end

-- 窓ごとの動き(子の InitCommand が作る)。DRV[pn] = { st = { ph, t, ... }, press, toRec, toEnd, running }
local DRV = {}
local ROOT = nil
local cbAdded = false
local leaveWhenDone = false   -- 窓 2 の時間切れで閉じた → 全員終わったら次の画面へ

local function OnInput(event)
	if not event then return false end
	local active = false
	for _, driver in pairs(DRV) do
		if driver.running and driver.st.ph ~= "done" then active = true; break end
	end
	if not active then return false end
	local b = event.GameButton or event.button
	if type(b) ~= "string" or b == "" then return false end
	local d = event.PlayerNumber and DRV[event.PlayerNumber] or nil
	if event.type == "InputEventType_FirstPress" and (b == "Start" or b == "Back") then
		if d and d.st.ph ~= "done" then
			Log("popup input player=" .. tostring(event.PlayerNumber) .. " phase=" .. d.st.ph .. " button=" .. b)
			d.press()
		end
	end
	-- Consume Repeat/Release too. A peer finishing first cannot close the
	-- evaluation while another player's recommendation is still open.
	return true
end

local function JacketPath(song)
	local path = nil
	pcall(function()
		if type(GetJacketPath) == "function" then path = GetJacketPath(song)
		elseif song:HasJacket() then path = song:GetJacketPath()
		elseif song:HasBanner() then path = song:GetBannerPath() end
	end)
	if type(path) ~= "string" or path == "" then path = THEME:GetPathG("", "_blank") end
	return path
end

local function PopupFor(pn)
	local res = LCYL_RESULT[pn]
	local lit = math.max(0, math.min(6, tonumber(res.lit) or tonumber(res.level) or 0))
	local level = math.max(1, math.min(6, tonumber(res.level) or 1))
	local over = (res.over == true)
	local rec = (type(LCYLRecommendFor) == "function") and LCYLRecommendFor(pn) or {}
	local A, B, num, overA = nil, nil, nil, nil
	local feet = {}

	-- ---- 窓 1: 測定結果 ----
	local winA = Def.ActorFrame{
		InitCommand = function(s) A = s; s:zoomy(0):diffusealpha(0) end,
		OpenCommand = function(s) s:stoptweening():diffusealpha(1):linear(TM("open", 0.15)):zoomy(1) end,
		CloseCommand = function(s) s:stoptweening():linear(TM("open", 0.15)):zoomy(0):diffusealpha(0) end,
		OffCommand = function(s) s:stoptweening():linear(0.15):zoomy(0):diffusealpha(0) end,
		Def.Sprite{ Texture = "win_result_" .. L .. ".png", InitCommand = function(s) s:zoom(WIN_A_H / CAP_IMG_H) end },
	}
	local fz = FOOT_H * K / FOOT_IMG_H
	for i = 1, 6 do
		winA[#winA + 1] = Def.Sprite{
			Texture = FOOT_ON,
			InitCommand = function(s) feet[i] = s; s:xy(CX(FOOT_X0 + (i - 1) * FOOT_STEP), CY(FOOT_Y)):zoom(fz):diffusealpha(0) end,
			LightCommand = function(s) s:stoptweening():zoom(fz * 1.4):diffusealpha(0):decelerate(0.12):zoom(fz):diffusealpha(1) end,
			FlashCommand = function(s) s:finishtweening():glow(FLASH_COLOR):linear(FLASH_SEC):glow(color("1,1,1,0")) end,
		}
	end
	for i = 1, 6 do
		winA[#winA + 1] = Def.Sprite{
			Texture = FOOT_ON,
			InitCommand = function(s) feet["g" .. i] = s; s:xy(CX(FOOT_X0 + (i - 1) * FOOT_STEP), CY(FOOT_Y)):zoom(fz):blend("BlendMode_Add"):diffuse(RING.GHOST_COLOR):diffusealpha(0) end,
			RingCommand = function(s) s:stoptweening():queuecommand("Ghost") end,
			GhostCommand = function(s)
				s:zoom(fz):diffusealpha(RING.GHOST_ALPHA)
					:linear(RING.GHOST_SEC):zoom(fz * RING.GHOST_TO):diffusealpha(0):queuecommand("Ghost")
			end,
		}
	end
	local rings = {}
	local rz = RING.D * K / RING.IMG_D
	for i = 1, 6 do
		winA[#winA + 1] = Def.Sprite{
			Texture = "ring.png",
			InitCommand = function(s) rings[i] = s; s:xy(CX(FOOT_X0 + (i - 1) * FOOT_STEP), CY(FOOT_Y)):zoom(rz):diffusealpha(0) end,
			RingCommand = function(s)
				s:stoptweening():zoom(rz * RING.FROM):diffusealpha(RING.ALPHA)
					:decelerate(RING.GROW):zoom(rz):diffusealpha(RING.MID)
					:linear(RING.FADE):zoom(rz * RING.DRIFT):diffusealpha(0)
			end,
		}
	end
	-- 適正レベルの数字(縁 + 白の 2 枚)と over の矢印
	local dz = DIGIT_H * K / DIGIT_INK_H
	winA[#winA + 1] = Def.ActorFrame{
		InitCommand = function(s) num = s; s:xy(CX(DIGIT_X), CY(DIGIT_Y)):diffusealpha(0) end,
		ShowCommand = function(s) s:stoptweening():zoom(1):diffusealpha(0):linear(0.4):diffusealpha(1) end,   -- 0.4 秒でフェードイン(2026-09-26)
		Def.BitmapText{ Font = "BreakBorder", InitCommand = function(s) s:settext(tostring(level)):zoom(dz):diffuse(DIGIT_BORDER) end },
		Def.BitmapText{ Font = "BreakNumber", InitCommand = function(s) s:settext(tostring(level)):zoom(dz):diffuse(color("1,1,1,1")) end },
	}
	winA[#winA + 1] = Def.Sprite{
		Texture = "over.png",
		InitCommand = function(s) overA = s; s:xy(CX(OVER_X), CY(OVER_Y)):zoom(OVER_H * K / OVER_IMG_H):diffusealpha(0) end,
		ShowOverCommand = function(s) s:stoptweening():diffusealpha(0):linear(OVER_IN):diffusealpha(1):queuecommand("OverPulse") end,
		OverPulseCommand = function(s) s:linear(OVER_PULSE):diffusealpha(OVER_LOW):linear(OVER_PULSE):diffusealpha(1):queuecommand("OverPulse") end,
	}

	-- ---- 窓 2: オススメ楽曲 ----
	local winB = Def.ActorFrame{
		InitCommand = function(s) B = s; s:zoomy(0):diffusealpha(0) end,
		OpenCommand = function(s) s:stoptweening():diffusealpha(1):linear(TM("open", 0.15)):zoomy(1) end,
		CloseCommand = function(s) s:stoptweening():linear(TM("open", 0.15)):zoomy(0):diffusealpha(0) end,
		OffCommand = function(s) s:stoptweening():linear(0.15):zoomy(0):diffusealpha(0) end,
		Def.Sprite{ Texture = "win_rec_" .. L .. ".png", InitCommand = function(s) s:zoom(RZ) end },
	}
	for i = 1, 3 do
		local e = rec[i]
		if e and e.song and e.steps then
			local dy = (i - 1) * REC_PITCH
			winB[#winB + 1] = Def.Sprite{
				InitCommand = function(s) s:Load(JacketPath(e.song)):xy(RX(JK_CX), RY(JK_CY + dy)):zoomto(JK_SIZE * RZ, JK_SIZE * RZ) end,
			}
			winB[#winB + 1] = Def.BitmapText{
				Font = TEXT_FONT,
				InitCommand = function(s)
					local title = ""
					pcall(function() title = e.song:GetDisplayFullTitle() end)
					local z = TITLE_CAP * RZ / TEXT_FONT_CAP
					s:halign(0):xy(RX(TITLE_X), RY(TITLE_Y + dy)):zoom(z):maxwidth(TEXT_W * RZ / z):diffuse(color("#FFFFFF")):settext(title)
				end,
			}
			winB[#winB + 1] = Def.BitmapText{
				Font = DIFF_FONT,
				InitCommand = function(s)
					local d = DIFF[e.steps:GetDifficulty()] or { "?", "#FFFFFF" }
					local c = color(d[2])
					local z = DIFF_CAP * RZ / DIFF_FONT_CAP
					s:halign(0):xy(RX(DIFF_X), RY(DIFF_Y + dy)):zoom(z):maxwidth(TEXT_W * RZ / z)
					s:diffuse(c):diffusebottomedge({ c[1] * DIFF_BOTTOM, c[2] * DIFF_BOTTOM, c[3] * DIFF_BOTTOM, 1 })
					s:settext(d[1])   -- 本家は難易度の名前だけ(レベルは出さない)
				end,
			}
		end
	end

	-- ---- 動き(毎フレーム。時刻で管理する)----
	-- ph: wait(開く前)→ A(測定結果。決定待ち)→ gap(窓の間)→ B(オススメ。決定待ち)→ end(閉じている)→ done
	local drv = Def.ActorFrame{
		InitCommand = function(s)
			local st = { ph = "wait", t = 0, lit = 0, result = false, num = false, over = false }
			local d = { st = st, running = false }
			local resultAt = TM("footWait", 0.35) + math.max(lit - 1, 0) * TM("footStep", 0.33) + TM("resultWait", 0.35)
			local numAt = resultAt + TM("levelWait", 0.8)
			local overAt = numAt + TM("overWait", 0.9)
			local function Go(ph)
				Log("popup phase player=" .. tostring(pn) .. " " .. st.ph .. " -> " .. ph)
				st.ph = ph; st.t = 0
			end
			local function Open(w) if w then w:playcommand("Open") end end
			local function Close(w) if w then w:playcommand("Close") end end
			local function Finish()
				Go("done")
				res.shown = true
				pcall(function() SCREENMAN:set_input_redirected(pn, false) end)
				MESSAGEMAN:Broadcast("LCYLReveal", { Player = pn })
				Log("リザルトの窓が終わった pn=" .. tostring(pn))
				if ROOT then ROOT:playcommand("LCYLPopupDone") end
			end
			local function CloseA() Sound("closeA"); Close(A); Go("gap") end
			local function CloseB() Sound("closeB"); Close(B); Go("end") end
			-- 決定(■)
			d.press = function()
				if st.ph == "wait" then
					st.t = TM("delay", 0.8)            -- すぐ開く
				elseif st.ph == "A" then
					CloseA()
				elseif st.ph == "gap" then
					st.t = 1e9                          -- 次のフレームで窓 2 を開く
				elseif st.ph == "B" then
					CloseB()
				end
			end
			-- 時間切れ 1 回目: 窓 1 の途中なら閉じて窓 2 へ
			d.toRec = function()
				if st.ph == "wait" then Go("gap"); st.t = 1e9
				elseif st.ph == "A" then CloseA()
				elseif st.ph == "gap" then st.t = 1e9 end
			end
			-- 時間切れ 2 回目: 窓 2 を閉じる
			d.toEnd = function()
				if st.ph == "B" then CloseB()
				elseif st.ph == "wait" or st.ph == "gap" then Go("end")
				elseif st.ph == "A" then Sound("closeA"); Close(A); Go("end") end
			end
			DRV[pn] = d
			s:SetUpdateFunction(function(self, dt)
				if not d.running then return end
				st.t = st.t + (dt or 0)
				if st.ph == "wait" then
					if st.t >= TM("delay", 0.8) then Sound("open"); Open(A); Go("A") end
				elseif st.ph == "A" then
					while st.lit < lit and st.t >= TM("footWait", 0.35) + st.lit * TM("footStep", 0.33) do
						st.lit = st.lit + 1
						if feet[st.lit] then feet[st.lit]:playcommand("Light") end
						MESSAGEMAN:Broadcast("LCYLFoot", { Player = pn, Index = st.lit })   -- 下のページの足あとも同じ時刻に点く
						Sound("foot")
					end
					if not st.result and st.t >= resultAt then
						st.result = true
						for n = 1, lit do
							if feet[n] then feet[n]:playcommand("Flash") end
							if rings[n] then rings[n]:playcommand("Ring") end
							if feet["g" .. n] then feet["g" .. n]:playcommand("Ring") end   -- ゴースト層(feet の表に同居させて上位値を増やさない)
						end
						Sound("result")
					end
					if not st.num and st.t >= numAt then
						st.num = true
						if num then num:playcommand("Show") end
						MESSAGEMAN:Broadcast("LCYLLevel", { Player = pn })
						Sound("level")
					end
					if over and not st.over and st.t >= overAt then
						st.over = true
						if overA then overA:playcommand("ShowOver") end
						Sound("over")
					end
				elseif st.ph == "gap" then
					if st.t >= TM("open", 0.15) + TM("gap", 0.3) then Sound("openB"); Open(B); Go("B") end
				elseif st.ph == "end" then
					if st.t >= TM("open", 0.15) then Finish() end
				end
			end)
		end,
	}

	return Def.ActorFrame{
		InitCommand = function(s) s:xy(POP_X[pn] or SCREEN_CENTER_X, POP_Y) end,
		winA, winB, drv,
	}
end

local function AllDone()
	for _, d in pairs(DRV) do if d.st.ph ~= "done" then return false end end
	return true
end

local t = Def.ActorFrame{
	InitCommand = function(s) s:draworder(150) end,
	-- 全員の窓が終わった。窓 2 の時間切れで閉じた回はそのまま次の画面へ(エンジンの時間切れの処理に乗せる)
	LCYLPopupDoneCommand = function(s)
		if not AllDone() or not leaveWhenDone then return end
		leaveWhenDone = false
		local top = SCREENMAN:GetTopScreen()
		if not top or top:IsTransitioning() then return end
		Log("オススメ楽曲の窓の時間切れ → 次の画面へ")
		local ok = false
		if type(MenuTimerPostExpired) == "function" then ok = MenuTimerPostExpired(top, "LCYL") end
		if not ok then pcall(function() top:PostScreenMessage("SM_MenuTimer", 0) end) end
	end,
}

-- ① 図解は decorations/default.lua 側で描く(名前プレートなどの下の層にするため。2026-09-25)

-- ② 窓(プレイヤーごと)
for _, pn in ipairs(players) do t[#t + 1] = PopupFor(pn) end

-- ③ メニュータイマーの見張り。0 になる直前に止めて、窓 1 → 窓 2(残り timeoutRec 秒)/ 窓 2 → 次の画面
t[#t + 1] = Def.ActorFrame{
	InitCommand = function(s)
		local prev = nil
		s:SetUpdateFunction(function(self, dt)
			if #players == 0 or AllDone() or leaveWhenDone then prev = nil; return end
			if not PREFSMAN:GetPreference("MenuTimer") then return end
			local top = SCREENMAN:GetTopScreen()
			if not top or top:IsTransitioning() then prev = nil; return end
			local tm = nil
			pcall(function() tm = top:GetChild("Timer") end)
			if not tm then return end
			local sec = nil
			pcall(function() sec = tm:GetSeconds() end)
			if type(sec) ~= "number" then return end
			local p = prev
			prev = sec
			if sec > TIMEOUT_EPS or p == nil or p - sec > TIMEOUT_JUMP then return end
			pcall(function() tm:pause() end)
			prev = nil
			local toRec = false
			for _, d in pairs(DRV) do
				local ph = d.st.ph
				if ph == "wait" or ph == "A" or ph == "gap" then toRec = true end
			end
			if toRec then
				for _, d in pairs(DRV) do d.toRec() end
				local sec2 = TM("timeoutRec", 10)
				Log("時間切れ: 測定結果を閉じてオススメ楽曲へ。残り " .. sec2 .. " 秒")
				local ok = false
				if type(MenuTimerSet) == "function" then ok = MenuTimerSet(sec2, top, "LCYL") end
				if not ok and (type(MenuTimerEnabled) ~= "function" or MenuTimerEnabled()) then pcall(function() tm:SetSeconds(math.ceil(sec2)); tm:start() end) end
			else
				Log("時間切れ: オススメ楽曲を閉じる")
				leaveWhenDone = true
				for _, d in pairs(DRV) do d.toEnd() end
			end
		end)
	end,
}

-- ④ 入力(画面に入ったとき)。レイヤーの根の OnCommand は届かないことがあるので子で受ける
t[#t + 1] = Def.Actor{
	InitCommand = function(s)
		ROOT = s:GetParent()
		cbAdded = false
		leaveWhenDone = false
		for _, pn in ipairs(players) do pcall(function() SCREENMAN:set_input_redirected(pn, false) end) end
	end,
	OnCommand = function(s)
		if #players == 0 then return end
		local top = SCREENMAN:GetTopScreen()
		for _, pn in ipairs(players) do pcall(function() SCREENMAN:set_input_redirected(pn, true) end) end
		if top then
			_G.LCYL_POPUP_INPUT = { screen = top, callback = OnInput }
			cbAdded = true
			Log("popup input owner=" .. top:GetName() .. " system-layer route")
		end
		for _, d in pairs(DRV) do d.running = true end
		Log(string.format("リザルトの窓を始める 人数=%d", #players))
	end,
	OffCommand = function(s)
		for _, pn in ipairs(players) do pcall(function() SCREENMAN:set_input_redirected(pn, false) end) end
		local input = _G.LCYL_POPUP_INPUT
		if input and input.callback == OnInput then _G.LCYL_POPUP_INPUT = nil end
		cbAdded = false
	end,
}

return t
