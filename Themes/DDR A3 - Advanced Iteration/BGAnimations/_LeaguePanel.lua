-- GOLDEN LEAGUE : ログイン画面の「開催中」パネル(段階 4b)。→ docs/golden-league.md
--
-- プロファイルを決定した **0.5 秒後**に、プロファイルのフレーム内に収まるように
-- **中央から広がるアニメーション**で出す(プロファイルの BG01 / BG02 と同じ作法)。
--
-- 呼び方:
--   LoadActor(THEME:GetPathB("", "_LeaguePanel"), pn, { x=.., y=.., zoom=.., draworder=.. })
-- 出すとき:
--   panel:playcommand("LeagueShow", { id = <プロファイル ID> })
--
-- IMPORTANT: 座標は **frame.png のローカル px(408x455、原点は左上)**。
--   `scratchpad/mock_glpanel.py` が参考画像と並べてモックを描く。**数値を動かすときは
--   まずあちらで確かめること**(当てずっぽうは必ずずれる)。
-- IMPORTANT: 参考画像の中のパネルは **frame.png を x0.98 で置いたもの**(左上 ref(42,118))。
--   テンプレートマッチで確定した。`local = (ref_px - (42,118)) / 0.98` で読み替えられる。
-- IMPORTANT: **素材は 2026-09-13 に縮小された。** board.png は 483x332、Graph.png は 350x635、
--   yourscore は 332x27、Demotionline は 200x43、jp_open は 81x24。
--   **割合はすべて実測し直してある**(縮小前の px を使うと全部ずれる)。
-- IMPORTANT: **出現時の効果音は鳴らさない**(2026-09-13 ユーザー指定。
--   本来は鳴るが音源を持っていないので、余地だけ残して代替・汎用の音は出さない)。

local pn, opts = ...
opts = opts or {}

-- === 調整値(frame.png ローカル px)=========================================
local FRAME_W, FRAME_H = 408, 455
local OPEN_SEC   = opts.opensec or 0.15     -- Central expansion, slightly slower than closing (2026-11-17).
local OFF_SLEEP  = 0.3                     -- 退場: プロファイルのフレーム(BG01/BG02)と同じ待ち
local OFF_SEC    = 0.1                     -- 〃 縮む秒数

-- タブの左上と倍率。素材は jp / en とも **110x24 で幅がそろっている**ので、
-- 位置を言語で分ける必要は無い(2026-09-13 にユーザーが統一)。
-- 2026-09-13: 14 -> 10 -> 0,5 -> 8,6 -> **11, 6**。倍率 **0.8**。
local TAB_X, TAB_Y   = 11, 6
local TAB_ZOOM       = 0.8
local TITLE_Y        = 56
local PERIOD_LABEL_Y = 99
local PERIOD_Y       = 121
local BOARD_W        = 358                 -- board.png の表示幅(中央ぞろえ)
local BOARD_Y        = 163                 -- board.png の上端
local TOTAL_Y        = 425                 -- 累計 LEAGUE SCORE
-- IMPORTANT: 累計の行は**英語(ACCUMULATED LEAGUE SCORE ...)が長い**ので幅の上限が要る。
--   枠いっぱい(FRAME_W - 24)だと下の罫線からはみ出した(2026-09-13 実機)。**board の内側**に収める。
local TOTAL_MAXW     = 340
local RULE_Y         = 74                  -- 見出しの下の黄色い罫線(board と同じ幅・2px)
local RULE_H         = 2
-- 「アドバンスボーダー」の白。縁取り(strokecolor)だけでは弱かったので
-- (2026-09-13 ユーザー)、**真下に白い複製**を 1 枚敷いて強めている。
local ADV_GLOW_DY    = 1.2                 -- 白い複製をどれだけ下へずらすか(px)
local ADV_GLOW_ALPHA = 1.0                 -- 〃 の濃さ

-- board.png(483x332)の中の割合(実測)
local BD_BAND_H    = 39 / 332
local BD_NUMBOX_X0, BD_NUMBOX_X1 = 331 / 483, 477 / 483
local BD_NUMBOX_Y0, BD_NUMBOX_Y1 = 4 / 332, 35 / 332
local BD_PLATE_X0, BD_PLATE_X1   = 30 / 483, 452 / 483
local BD_PLATE_Y0, BD_PLATE_Y1   = 48 / 332, 328 / 332

-- 黒い台の中(台のローカル比率)
local GRAPH_CX, GRAPH_W  = 0.50, 0.255
local GRAPH_Y0, GRAPH_Y1 = 0.260, 0.870     -- 下端に降格ラベルの高さを確保し、累計行との重なりを防ぐ
local ROW1_Y, ROW2_Y     = 0.073, 0.177
local REMAIN_Y           = 0.073
local TEXT_L, TEXT_R     = 0.025, 1.000
-- 「残り」は右端ぞろえ。台の右端ちょうどだと窮屈だったので 3px 内側へ(2026-09-13)
local REMAIN_DX          = -3
local LABEL_DX           = 66              -- 「レート」「クラス」と値の間

-- 素材の中の割合(実測)
local YS_BAND_X0 = 186 / 332               -- yourscore の黒帯(右側)の左端
local YS_BAND_W  = 146 / 332               -- 〃 の幅。**この帯をグラフに重ねる**
local DL_LINE_Y  = 3.5 / 43                -- Demotionline の赤い水平線の y
local DL_LEFT    = 3 / 200                 -- 水平線の左端
local DL_RIGHT   = 196 / 200               -- ラベルの右端(いまは使っていない)
-- IMPORTANT: **水平線が傾斜へ変わる位置**(2026-09-13 ユーザー指定)。
--   ここがグラフの**右端**に来るように画像の幅を決める。
local DL_H_RIGHT = 96 / 200
-- 昇格ライン(Advanceline)。降格ラインの上下を返した形で、
-- **水平線は画像の下のほう**、そこから右上へ傾斜してラベルへ伸びる(実測)。
local AL_LINE_Y  = 32.5 / 37               -- 青い水平線の y(画像の上からの割合)
local AL_LEFT    = 1 / 200                 -- 水平線の左端
-- IMPORTANT: **降格ラインと同じ比率**(画像は上下を返しただけ。実測 96..106 / 97..107)。
--   線には太さがあるので、**傾斜の始まりは「線の細い側の端」で測る**
--   = 降格は一番上の行(96)、昇格は**一番下の行(97)**。
--   107(一番上の行)で測ると画像が 10% 狭くなり、**傾斜がグラフの内側に入る**
--   (2026-09-13 に踏んだ)。
local AL_H_RIGHT = 97 / 200                -- 傾斜が始まる位置 = グラフの右端に合わせる

-- 文字。**NotoSans 系の太いフォント**（2026-09-13 ユーザー指定）。
-- IMPORTANT: **`Japanese/_dfheiseigothic-w9 black 24px` を直接指定してはいけない。**
--   あの ini の `[main]` は **`range basic-japanese=0`（U+3000..30FF）** だけで
--   **ASCII を 1 文字も持たない**ので、数字や英字がかなのグリフへ化ける
--   （2026-09-13 の実機で「第ひ回 よゐろゅゆわ」のように文字化けした）。
--   **それを import しているホスト側のフォントを使うこと**。
--   `_helveticaneuelt w1g 75 bd 24px` = 欧文は Helvetica Bold、日本語は
--   `import=Japanese/_dfheiseigothic-w9 black 24px`（ジャケット下の曲名と同じ組み合わせ。→ docs/fonts.md）。
-- zoom の基準: このフォントの**漢字の高さは 21px**（Baseline 22 - Top 1）、
--   **欧文の高さは 17px**（Baseline 26 - Top 9）。混ざる行は漢字基準、
--   数字だけの行は欧文基準で割る。
-- IMPORTANT: 本家も**値の文字はラベルより小さい**（参考画像の「順位 1316」）ので、
--   行のラベルと値は同じ zoom でよい。
local FONT         = (type(Language) == "function" and Language() == "kor_") and "Korean/_ddrkorean mixed 20px" or "_helveticaneuelt w1g 75 bd 24px"
-- 細いほうのフォント。日付 / 残り / 行の値に使う。
-- IMPORTANT: **テーマが持っていた日本語入りのフォントは Black と Bold だけ**だったので、
--   「もっと細く」に応えるために **Noto Sans JP Medium から新しく生成した**
--   (2026-09-13。`Tools_fontgen.py`。→ docs/fonts.md)。
--     `Japanese/_dfheiseigothic-w9 medium 20px` … 和文ページ(漢字の実測 17.1px)
--     `_notosans medium 20px`   … 欧文 + `import=Japanese/_dfheiseigothic-w9 medium 20px`(欧文 15.5px)
--   **新規ファイルなので、これを入れた回だけ再起動が要る。**
local FONT_THIN    = (type(Language) == "function" and Language() == "kor_") and "Korean/_ddrkorean mixed 20px" or "_notosans medium 20px"
-- 太いほうは **漢字 21px / 欧文 17px**。混ざる行は漢字基準、数字だけの行は欧文基準で割る。
-- IMPORTANT: 2026-09-13 に**アドバンスボーダー / レート / クラス以外を 1 段階(2px)小さく**した。
local TITLE_ZOOM    = 24 / 21   -- 見出し(混ざる)
local TEXT_ZOOM     = 15 / 21   -- 開催期間のラベル(漢字だけ)
local DATE_ZOOM     = 15 / 17   -- 日付(**細**・混ざる。細フォントの漢字は 17px)
local ADV_LBL_ZOOM  = 16 / 21   -- アドバンスボーダー(**据え置き**)
local NUM_ZOOM      = 18 / 17   -- ボーダーの値(数字だけ。2026-09-13 に 20 -> 18)
-- 「突破!」は**漢字が混ざる**ので基準が違う(漢字 21px)。数値より 2 サイズ小さい 14px。
local DONE_ZOOM     = 16 / 21
local TOTAL_ZOOM    = 18 / 21   -- 累計(混ざる。2026-09-13 に 20 -> 18)
local ROW_ZOOM      = 18 / 21   -- レート / クラスのラベル(**据え置き**)
local ROW_VAL_ZOOM  = 15 / 15.5 -- 〃 の値(**細**・欧文だけ。細フォントの欧文は 15.5px)
local REMAIN_ZOOM   = 16 / 17   -- 残り(**細**・混ざる)
-- IMPORTANT: 2026-09-13 に「もっと黄色より(眩しくない程度に)」で #FFDE5A から変更。
local COL_GOLD   = color("#F3D521")        -- 見出しと見出し下の罫線
local COL_WHITE  = color("#FFFFFF")
local COL_BLACK  = color("#141414")        -- 金帯の上のラベル

local LEAGUE_PANEL_SOUND = nil             -- ← 音源が用意できたらここにファイル名を

-- === ここから下は組み立て ===================================================
local G = "GoldenLeague/"

-- 言語まわりは共有モジュール(`_LeagueText.lua`)。**言い回しを 2 か所に書かない**。
local TXT, LP, DateStr, PeriodStr, RemainStr
do
	local chunk = loadfile(THEME:GetPathB("", "_LeagueText"))
	local ok, m = pcall(chunk)
	if not ok or type(m) ~= "table" then
		m = { LP = "jp_", TXT = {}, DateStr = function() return "" end,
		      PeriodStr = function() return "" end, RemainStr = function() return "" end }
	end
	TXT, LP = m.TXT, m.LP
	DateStr, PeriodStr, RemainStr = m.DateStr, m.PeriodStr, m.RemainStr
	DateStr   = DateStr   or function() return "" end
	PeriodStr = PeriodStr or function() return "" end
	RemainStr = RemainStr or function() return "" end
	-- IMPORTANT: **共有モジュールが読めなくても落ちない**ようにする。
	--   TXT のキーが 1 つでも nil だと `string.format` が落ち、パネルが中身ごと出なくなる。
	TXT = TXT or {}
	TXT.title  = TXT.title  or "第%s回 GOLDEN LEAGUE A3"
	TXT.period = TXT.period or "開催期間"
	TXT.adv    = TXT.adv    or "アドバンスボーダー"
	TXT.rate   = TXT.rate   or "レート"
	TXT.class  = TXT.class  or "クラス"
	TXT.total  = TXT.total  or "累計 LEAGUE SCORE %d"
	TXT.done   = TXT.done   or "  突破!"
	TXT.days   = TXT.days   or "残り %d 日"
	TXT.songs  = TXT.songs  or "あと %d 曲"
	TXT.dash   = TXT.dash   or " ～ "
	TXT.week   = TXT.week   or { "日", "月", "火", "水", "木", "金", "土" }
	TXT.ord    = TXT.ord    or function(n) return tostring(n) end
	LP = LP or "jp_"
end

-- 中心原点へ(このアクターは親の中央に置かれる)
local function LX(x) return x - FRAME_W / 2 end
local function LY(y) return y - FRAME_H / 2 end

local function Img(file)
	local p = THEME:GetPathG("", G .. file, true)
	if p and p ~= "" then return p end
	return nil
end

-- board / plate / graph の実寸(**画像の実寸から計算する**。アクターから読むと
-- 画像が無いときに 0 になって全部が重なる)
local BOARD_H = BOARD_W * 332 / 483
local BX0 = LX((FRAME_W - BOARD_W) / 2)
local PX0 = BX0 + BOARD_W * BD_PLATE_X0
local PX1 = BX0 + BOARD_W * BD_PLATE_X1
local PY0 = LY(BOARD_Y + BOARD_H * BD_PLATE_Y0)
local PY1 = LY(BOARD_Y + BOARD_H * BD_PLATE_Y1)
local PW, PH = PX1 - PX0, PY1 - PY0
local GW  = PW * GRAPH_W
local GX  = PX0 + PW * GRAPH_CX - GW / 2
local GY0 = PY0 + PH * GRAPH_Y0
local GY1 = PY0 + PH * GRAPH_Y1
local GH  = GY1 - GY0

local function GraphFraction(value, data)
	if type(LeagueGraphFraction) ~= "function" then return 0 end
	return LeagueGraphFraction(value, data.target, data.keep, data.adv, data.graphMax) or 0
end

local panel = Def.ActorFrame{
	-- IMPORTANT: **呼ぶ側が InitCommand を `..{}` で付けてはいけない**(`..` は上書き)。
	--   位置・大きさ・描画順は引数(x / y / zoom / draworder)で渡すこと。
	InitCommand=function(s)
		s:visible(false)
		s:xy(opts.x or 0, opts.y or 0)
		s:zoom(opts.zoom or 1)
		if opts.draworder then s:draworder(opts.draworder) end
	end,
	-- 値を取って出す。取れなければ何もしない(= 開催していない / ゲスト)。
	LeagueShowCommand=function(s, params)
		local id = params and params.id
		local d = params and params.nextSeason
		if not d then
			if type(LeaguePanelData) ~= "function" then return end
			local ok, data = pcall(LeaguePanelData, id)
			if not ok or type(data) ~= "table" then return end
			d = data
		end
		-- 再表示前に古い退場とLeagueHideの予約を取り消す。
		s:stoptweening():visible(true)
		s.noticeOnClosed=nil
		-- IMPORTANT: 親の zoom を掛けているので、戻す先は 1 ではなく **opts.zoom**。
		local page = s:GetChild("Page"):stoptweening()
		if params and params.nextSeason then
			s:zoomy(opts.zoom or 1)
			page:zoomy(0):linear(OPEN_SEC):zoomy(1)
		else
			page:zoomy(1)
			s:zoomy(0):linear(OPEN_SEC):zoomy(opts.zoom or 1)
		end
		s:playcommand("LeagueFill", { d = d })
		if LEAGUE_PANEL_SOUND then s:playcommand("LeagueSound") end
	end,
	LeagueHideCommand=function(s)
		s:stoptweening():visible(false)
		local done=s.noticeOnClosed s.noticeOnClosed=nil
		if done then done() end
	end,
	-- ② 決定キーでアナウンスを閉じる(本家の流れ。→ ScreenSelectProfile overlay.lua)。
	--   出るときの逆で、縮めてから消す。
	LeagueCloseCommand=function(s,p)
		s.noticeOnClosed=p and p.onClosed
		s:stoptweening():linear(OFF_SEC):zoomy(0):queuecommand("LeagueHide")
	end,
	-- IMPORTANT: 退場は**ログイン画面の既存のフレームと同時・同モーション**
	--   (2026-09-13 ユーザー指定)。`LoadCard` の BG01 / BG02 の OffCommand と同じ
	--   `sleep(0.3) -> linear(0.1) -> zoomy(0)`。**数値を変えるならあちらと一緒に**。
	OffCommand=function(s)
		s:stoptweening():sleep(OFF_SLEEP):linear(OFF_SEC):zoomy(0)
	end,
}

local function Sprite(file, init)
	local p = Img(file)
	if not p then return Def.Actor{} end
	return LoadActor(p)..{ InitCommand = init }
end

-- フレーム(この 1 枚がパネルの外形)
panel[#panel+1] = Sprite("frame.png", function(s) s:zoomto(FRAME_W, FRAME_H) end)

-- 左上のタブ(開催中! / Now Open!)。**原寸**
do
	local p = Img(LP .. "open.png")
	if p then
		panel[#panel+1] = LoadActor(p)..{
			InitCommand=function(s) s:halign(0):valign(0):zoom(TAB_ZOOM):xy(LX(TAB_X), LY(TAB_Y)) end,
		}
	end
end

local t = Def.ActorFrame{ Name="Page" }
-- 見出しと開催期間
t[#t+1] = Def.BitmapText{ Font = FONT, Name = "Title",
	InitCommand=function(s)
		s:xy(0, LY(TITLE_Y)):zoom(TITLE_ZOOM):diffuse(COL_GOLD)
		s:maxwidth((FRAME_W - 24) / TITLE_ZOOM)
	end,
	LeagueFillCommand=function(s, p)
		s:settext(string.format(TXT.title, TXT.ord(math.floor(p.d.seasonNo or 1))))
	end,
}
-- 見出しの下の罫線(board と同じ幅・2px。2026-09-13 ユーザー指定)
t[#t+1] = Def.Quad{
	InitCommand=function(s) s:xy(0, LY(RULE_Y)):zoomto(BOARD_W, RULE_H):diffuse(COL_GOLD) end,
}
t[#t+1] = Def.BitmapText{ Font = FONT,
	InitCommand=function(s) s:xy(0, LY(PERIOD_LABEL_Y)):zoom(TEXT_ZOOM):diffuse(COL_WHITE):settext(TXT.period) end,
}
t[#t+1] = Def.BitmapText{ Font = FONT_THIN, Name = "Period",
	InitCommand=function(s)
		s:xy(0, LY(PERIOD_Y)):zoom(DATE_ZOOM):diffuse(COL_WHITE)
		s:maxwidth((FRAME_W - 24) / DATE_ZOOM)
	end,
	LeagueFillCommand=function(s, p) s:settext(PeriodStr(p.d)) end,
}

-- ボード(金帯 + 黒い台)
t[#t+1] = Sprite("board.png", function(s)
	s:valign(0):xy(0, LY(BOARD_Y)):zoomto(BOARD_W, BOARD_H)
end)

-- ADVANCE BORDER のラベル(金帯のうち数値の箱より左の中央)と数値
-- IMPORTANT: 白は **影(shadow)ではなく ① 真下に置く白い複製 + ② 縁取り(strokecolor)**。
--   `shadowlengthy` を 0 にすると影は文字の真後ろに隠れて見えない(ずらして初めて見えるもの)。
--   縁取りは**このフォントが `-stroke` ページを持っている**から出せる
--   (`_helveticaneuelt w1g 75 bd 24px [main-stroke]` と取り込み先の `Japanese/_dfheiseigothic-w9 black 24px [*-stroke]`)。
--   ただし縁取りは 1px ぶんしか無く弱かった(2026-09-13 ユーザー)ので、
--   **白い複製を ADV_GLOW_DY だけ下にずらして敷いて**強めている。にじませてはいない。
--   **複製は必ずラベルより先に足すこと**(後に足すと黒い本体を覆う)。
local function AdvLabel(dy, col)
	return Def.BitmapText{ Font = FONT,
		InitCommand=function(s)
			s:xy(BX0 + BOARD_W * BD_NUMBOX_X0 / 2,
			     LY(BOARD_Y + BOARD_H * BD_BAND_H * 0.5) + dy)
			s:zoom(ADV_LBL_ZOOM):diffuse(col):strokecolor(COL_WHITE)
			s:maxwidth(BOARD_W * BD_NUMBOX_X0 * 0.92 / ADV_LBL_ZOOM)
			s:settext(TXT.adv)
			if dy ~= 0 then s:diffusealpha(ADV_GLOW_ALPHA) end
		end,
	}
end
t[#t+1] = AdvLabel(ADV_GLOW_DY, COL_WHITE)   -- 真下の白い複製
t[#t+1] = AdvLabel(0, COL_BLACK)             -- 本体
t[#t+1] = Def.BitmapText{ Font = FONT, Name = "Advance",
	InitCommand=function(s)
		s:xy(BX0 + BOARD_W * (BD_NUMBOX_X0 + BD_NUMBOX_X1) / 2,
		     LY(BOARD_Y + BOARD_H * (BD_NUMBOX_Y0 + BD_NUMBOX_Y1) / 2))
		s:zoom(NUM_ZOOM):diffuse(COL_WHITE)
		s:maxwidth(BOARD_W * (BD_NUMBOX_X1 - BD_NUMBOX_X0) * 0.92 / NUM_ZOOM)
	end,
	-- IMPORTANT: 期間 / 指定回数より早く達成したら **「突破！」**(2026-09-13 ユーザー指定)。
	LeagueFillCommand=function(s, p)
		local target = tonumber(p.d.target) or 0
		local score  = tonumber(p.d.score) or 0
		if target > 0 and score >= target then
			s:zoom(DONE_ZOOM):settext(TXT.done)
		else
			s:zoom(NUM_ZOOM):settext(string.format("%d", target))
		end
	end,
}

-- グラフ(飾りのグラデーション。線とポインタはこちらが置く)
t[#t+1] = Sprite("Graph.png", function(s)
	s:valign(0):halign(0):xy(GX, GY0):zoomto(GW, GH)
end)
-- 降格ライン(赤い水平線が画像の上から 8.1%。左端をグラフの左端に合わせ、
-- ラベルの右端が台の右端に来る幅にする)
do
	local p = Img(LP .. "Demotionline.png")
	if p then
		t[#t+1] = LoadActor(p)..{
			InitCommand=function(s)
				local w = GW / (DL_H_RIGHT - DL_LEFT)
				local h = 43 * w / 200
				s:halign(0):valign(0)
				s:xy(GX - w * DL_LEFT, GY1 - h * DL_LINE_Y)
				s:zoomto(w, h)
				s.leagueLineHeight = h
			end,
			LeagueFillCommand=function(s, pp)
				s:visible((tonumber(pp.d.keep) or 0) > 0)
				s:y(GY1 - GH * GraphFraction(pp.d.keep, pp.d) - s.leagueLineHeight * DL_LINE_Y)
			end,
		}
	end
end

-- 昇格ライン(青い水平線。GOLD は昇格先が無いので出さない)
do
	local p = Img(LP .. "Advanceline.png")
	if p then
		t[#t+1] = LoadActor(p)..{
			InitCommand=function(s)
				local w = GW / (AL_H_RIGHT - AL_LEFT)
				local h = s:GetHeight() * w / s:GetWidth()
				s:halign(0):valign(0)
				s:xy(GX - w * AL_LEFT, GY1 - h * AL_LINE_Y)
				s:zoomto(w, h)
				s.leagueLineHeight = h
			end,
			LeagueFillCommand=function(s, pp)
				s:visible((tonumber(pp.d.adv) or 0) > 0)
				s:y(GY1 - GH * GraphFraction(pp.d.adv, pp.d) - s.leagueLineHeight * AL_LINE_Y)
			end,
		}
	end
end

-- 自分の位置(右側 146/332 が黒 50% の帯。**帯の幅をグラフの幅に合わせる**)
do
	local p = Img(LP .. "yourscore.png")
	if p then
		t[#t+1] = LoadActor(p)..{
			InitCommand=function(s)
				local w = GW / YS_BAND_W
				local h = 27 * w / 332
				-- 帯の右端を画像の右端に合わせるので halign は 1 でよい
				s:halign(1):valign(0.5):zoomto(w, h)
			end,
			LeagueFillCommand=function(s, pp)
				local frac = GraphFraction(pp.d.score, pp.d)
				local w = GW / YS_BAND_W
				s:xy(GX + GW + w * (1 - YS_BAND_X0 - YS_BAND_W), GY0 + GH * (1 - frac))
			end,
		}
	end
end

-- レート / クラス / 残り
t[#t+1] = Def.BitmapText{ Font = FONT,
	InitCommand=function(s) s:halign(0):xy(PX0 + PW * TEXT_L, PY0 + PH * ROW1_Y):zoom(ROW_ZOOM):diffuse(COL_WHITE):settext(TXT.rate) end,
}
t[#t+1] = Def.BitmapText{ Font = FONT_THIN, Name = "Rate",
	InitCommand=function(s) s:halign(0):xy(PX0 + PW * TEXT_L + LABEL_DX, PY0 + PH * ROW1_Y):zoom(ROW_VAL_ZOOM):diffuse(COL_WHITE) end,
	LeagueFillCommand=function(s, p) s:settext(string.format("%d %%", p.d.rate or 0)) end,
}
t[#t+1] = Def.BitmapText{ Font = FONT,
	InitCommand=function(s) s:halign(0):xy(PX0 + PW * TEXT_L, PY0 + PH * ROW2_Y):zoom(ROW_ZOOM):diffuse(COL_WHITE):settext(TXT.class) end,
}
t[#t+1] = Def.BitmapText{ Font = FONT_THIN, Name = "Class",
	InitCommand=function(s) s:halign(0):xy(PX0 + PW * TEXT_L + LABEL_DX, PY0 + PH * ROW2_Y):zoom(ROW_VAL_ZOOM):diffuse(COL_WHITE) end,
	LeagueFillCommand=function(s, p) s:settext(p.d.className or "---") end,
}
t[#t+1] = Def.BitmapText{ Font = FONT_THIN, Name = "Remain",
	InitCommand=function(s) s:halign(1):xy(PX0 + PW * TEXT_R + REMAIN_DX, PY0 + PH * REMAIN_Y):zoom(REMAIN_ZOOM):diffuse(COL_WHITE) end,
	LeagueFillCommand=function(s, p) s:settext(RemainStr(p.d)) end,
}

-- 累計
t[#t+1] = Def.BitmapText{ Font = FONT, Name = "Total",
	InitCommand=function(s)
		s:xy(0, LY(TOTAL_Y)):zoom(TOTAL_ZOOM):diffuse(COL_WHITE)
		s:maxwidth(TOTAL_MAXW / TOTAL_ZOOM)
	end,
	LeagueFillCommand=function(s, p) s:settext(string.format(TXT.total, p.d.score or 0)) end,
}

-- 出現の効果音の余地。**いまは鳴らさない**(音源が無い。代替の音も出さない)。
if LEAGUE_PANEL_SOUND then
	t[#t+1] = Def.Sound{
		File = THEME:GetPathS("", LEAGUE_PANEL_SOUND),
		LeagueSoundCommand=function(s) s:play() end,
	}
end

panel[#panel+1] = t
return panel
