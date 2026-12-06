local yval = SCREEN_BOTTOM-38
-- 曲名 / アーティストの文字だけを上下に動かす量(枠はそのまま)。2026-09-27 ユーザー指定
--   A3: 画面で 2px 上へ(3px → 実機で 1px 戻した)。TextBanner は zoom 0.67 の内側なので内側の単位で 2 / 0.67 = 3.0
local A3_TITLE_DY = -3.0
--   DDR SELECTION X2 / 2014(INORI 分岐): 画面で 3px 上へ(5px → 実機で 2px 戻した。画面 px。共通のコード)
local INORI_TITLE_DY = -3
-- SINGLE で CENTER(Center1Player)のとき(2026-09-27 ユーザー指定):
--   A3 = 曲名の枠を**プレイしていない側の半分**へ移す(CyberiaStyle と同じ考え方)
--   DDR SELECTION の版スキン = 曲名の枠ごと出さない(X2 / 2014 の中央の枠 / SuperNOVA2 の曲名箱)
--   2 人プレイ / DOUBLE は対象外(_fallback の Center1Player() は DOUBLE でも true を返すので使わない)
local CENTER_SINGLE_ENABLE = true
--   A3 の枠の中心を画面中央から何 px 離すか。受け皿(4 列)は中央 ±128、枠の半幅は 380 x 0.67 / 2 = 127.3、
--   余白 8 → 128 + 8 + 127.3 = 263.3。右端は cx + 390.6(画面の端は cx + 426.5)
local A3_CENTER_TITLE_DX = 264
local function CenterSingle()
	if not CENTER_SINGLE_ENABLE then return false end
	if not PREFSMAN:GetPreference("Center1Player") then return false end
	local st = GAMESTATE:GetCurrentStyle()
	return (st ~= nil) and st:GetStyleType() == "StyleType_OnePlayerOneSide"
end
-- 曲名を移す向き: プレイしている側の反対(P1 なら +1 = 右 / P2 なら -1 = 左)
local function CenterSingleSide()
	return (GAMESTATE:GetMasterPlayerNumber() == PLAYER_2) and -1 or 1
end

-- DDR SELECTION の版スキン(→ docs/ddr-selection.md「段階 2b-3」)。X2 はスコア枠 / 曲名枠を X2 の画像に差し替え、
-- 名前 / 難易度のプレートと BPM は出さない(X2 のゲームプレイに無い)。EX SCORE のバッジは A3 のまま。
-- 素材: ScoreFrame/DDRSelection/<skin>/score_p1.png, score_p2.png, song.png は
-- **Tools_x2hud.py が本家 X2 のスクリーンショット(検証/X2.jpg)の実測から生成する**(元テーマの画像は本家と形が違った)。
-- 座標は 853x480 の画面 px(本家 640x360 の実測 x1.333)。画像は 2 倍で描いてあるので zoom 0.5。数値の追い込みはこの表だけ触る。
local SKIN_DIM = {
	-- 2026-09-17: 旧 X2(Tools_x2hud.py で生成した箱)は DDR-X2-Inori-master への差し替えで廃止。X2 / 2014 は下の INORI 表
	_unused = {
		imgZoom = 0.5,
		scoreCX = 123.5, scoreCY = 440,        -- スコア箱の中心(P1。P2 は SCREEN_WIDTH - scoreCX)。箱は x 0..247 / y 421..459
		numX = -76.5, numY = 7,                -- 数字の左端(箱の中心からの px。P2 は鏡像で右端)/ 中心 y
		-- 数字は A3 の SONG INFORMATION のスコアと同じフォント(_helveticaneuelt pro 65 md 24px。あちらは zoomx 1.85 / zoomy 0.92)。
		-- 本家 X2 は斜体ではなく太い直立の数字で、白→桃の縦グラデ(2026-09-16 ユーザー指摘で生成フォントを撤回)
		numZoomX = 1.30, numZoomY = 0.65, numColorTop = "#FFF0FF", numColorBottom = "#FF46E6", numStroke = "#300030",
		diffX = -28.5, diffY = -12, diffZoom = 0.32, diffMaxW = 90,   -- 上段の難易度名(本家: 赤い DIFFICULT)
		songCX = 433, songCY = 442,            -- 曲名枠(長い 8 角形 240x36)の中心。本家 x 313..553
		titleX = -108, titleY = -8,  titleZoom = 0.50, titleMaxW = 220,  -- 曲名(左ぞろえ。枠の中心からの px)
		artistX = -108, artistY = 8, artistZoom = 0.36, artistMaxW = 220, -- アーティスト
	},
}
-- 1st(IR。2026-09-17 段階 3b): 画像は無く、"SCORE" の文字(原典 ScreenSystemLayer credits normal)と金の数字(ScoreDisplayNormal Text)だけ。
-- 原典 640x480: SCORE = (CENTER_X-312, BOTTOM-70) 左ぞろえ / 数字 = (CENTER_X-204, BOTTOM-47) 中央ぞろえ。P2 は +96 / +204。x は 1.333 倍
local TEXT_SKIN = {
	-- 1st(IR)。2026-09-21 ユーザー指定:
	--   ⑦ SCORE の文字を右へ動かして**ライフゲージの端とそろえる**
	--      1P のゲージ(under.png 250px)は x = -175 x sx を中心に zoomx sx なので左端 = (-175 - 125) x sx = -300 x sx
	--   ⑧ スコアは 7 桁 0000000 から。**左端の 0 を ⑦ と同じ位置**にそろえる(halign 0)。色は青
	--      (bemaniwiki:「スコア表記が IR 準拠の赤色ではなく**初代準拠の青色**」)。フォントは原典の字形のまま
	--      マゼンタの字面だけ青へ色相を移した DDRSelection 1st bluescore(金の縁取りは残す)
	--   ⑨ 2P は 1P の鏡像(ゲージの**右端**に右ぞろえ)。labelAlign / numAlign が P2 で 1 になる
	["1st"] = { sx = 853 / 640, labelX = -300, labelY = SCREEN_BOTTOM - 70, numX = -300, numY = SCREEN_BOTTOM - 47,
	            labelX2 = 300, numX2 = 300, labelAlign = 0, numAlign = 0,
	            labelFont = "DDRSelection 1st label", numFont = "DDRSelection 1st bluescore",
	            rn = "RollingNumbersDDRSelection1st", zoom = 1.0 },
	-- SuperNOVA2(2026-09-17 段階 4b): 全幅のスコア枠(frame.png 640x60。横 1.333 倍。y 444)+ 黄の数字(原典 Numbers/time。P1 x 113 / P2 x 527、y 444)。ラベル無し
	-- 数字は幅22を横1.333倍。枠素材の固定カンマは、左右で異なる数字の揃え方に合わせて描き直す。
	-- 2026-09-22(ユーザー指摘): 難易度名が枠の外に出ていた → 原典の ScreenGameplay difficulty icons 2x6.png(diff 2x6。152x84 のコマ、
	--   列 = P1 / P2、行 = Beginner..Edit)の**上の段(y 0..15)= スコアの箱の上に載るタブ**だけを出す(cropbottom)。
	--   P1 は画面の左端、P2 は右端にそろえる(横 1.333 倍)。箱の上端は y 433(frame.png の箱 y 19..39 を y 444 中心に置いたもの)。
	--   数字は 7 桁・黄で、まだ届いていない桁(先頭の 0)は暗く(metrics RollingNumbersDDRSelectionSN2)
	-- 2026-09-22(ユーザー指摘): 曲名枠が半分しか出ず、曲名も出ていなかった。cropSingle 0.5 が中央の曲名箱(frame.png x 210..438 / y 3..41)
	--   ごと切っていた → 相手側のスコア箱(x 0..205 / 440..640)だけ切る 0.315。曲名は原典 [TextBanner](左ぞろえ x -95、
	--   2 段 = 曲名 y -7 zoom 0.9 / アーティスト y +9 zoom 0.5、幅 240)を箱の中心(画面 x cx / y 436)に置く(song。x / maxW は 640 基準)
	SuperNOVA2 = { sx = 853 / 640, numX = -124, numY = 444, numX2 = 124, numAlign = 1, numZoomX = 853 / 640, numFont = "DDRSelection SuperNOVA2 score", zoom = 1.0,
	               numColor = "#FFE62E", rn = "RollingNumbersDDRSelectionSN2",
--   2026-09-24(F-4B): cropSingle 0.315 -> 0.3185。0.315 だと相手側のスコア箱の左端(frame.png x 438 の白い縁)が 1 列残り、
--   曲名箱の右に白い縦線が見えていた(frame.png の不透明な列は 0..201 / 206..434 / 438..639)
	               frame = "frame", frameY = 444, cropSingle = 0.3185,
--   F-4B(2026-09-24): Reverse(受け皿が下)では曲名箱(frame.png x 206..434)の端が受け皿に被る → 受け皿のある側から
--   **横に縮めて**(角の面取りは残る)受け皿の外へ。受け皿の外端 = ScreenGameplay_P1X/P2X ∓ halfSpan(4 列 = ±96 ±32)、gap は余白。
--   DOUBLE(受け皿が中央いっぱい)は縮めても避けられないので従来のまま。u0 / u1 は曲名箱の列(u1 は右端の次)、uL / uR は左右のスコア箱の終わり / 始まり
	               songRev = { texW = 640, u0 = 206, u1 = 435, uL = 202, uR = 438, halfSpan = 128, gap = 8, textPad = 18, minW = 120 },
	--   2026-09-22(3 回目): ユーザー指定で中央ぞろえ(x は曲名箱の中心 = 640 基準 +4)
	               song = { x = 4, y = 436, titleDY = -7, artistDY = 9, titleZoom = 0.5, artistZoom = 0.34, maxW = 215, align = 0.5 },
	--   2026-09-23: 難易度タブを 2px 下(ユーザー指定。+ 2)
	--   2026-09-23: 難易度タブを 2px 下へ(ユーザー指定。末尾の + 2)
--   F-4A(2026-09-24): Reverse ではライフゲージの直下(本家 F-4参考.png)。diff 2x6 の各コマの**下の段(y 68..83)が上下反転したタブ**
--   (面取りが上向き・文字は正立)なので、それを出す(cropRev = { croptop, cropbottom })。見える上端 = y - 42 + 68 = y + 26 を
--   ゲージ枠の下端(over.png の不透明な行 8..52 -> 画面 26 + (53 - 31.5) x 0.667 = TOP+40.34)に隙間なく(2026-09-24 に詰めた)。オプションアイコンは decorations の OPTICON_DY_REV で下へ逃がす
	               diffSheet = { file = "diff 2x6", x = SCREEN_LEFT + 152 * (853 / 640) / 2, y = 433 - 16 + 42 + 2, zoomX = 853 / 640, cropbottom = 1 - 16 / 84,
	                             yReverse = SCREEN_TOP + 40.34 - 26, cropRev = { 68 / 84, 0 } } },
	-- Extreme(2026-09-17 段階 5): 原典 854 幅の ScoreFrame(854x156。y BOTTOM-78 = 402)+ 白い数字(ScoreDisplayNormal Text 5x3)。
	--   難易度は StepsDisplayGameplay frame 2x6(P1 = 列 0 / P2 = 列 1、行 = 難易度。原典 x LEFT+85 / y BOTTOM-99、上半分を切る)
	-- Extreme(DDR-EXTREME-JP-SM5-master 原典。854x480): ScoreFrame normal(854x156。y BOTTOM-78)+ 白い 9 桁の数字(ScoreDisplayNormal Text 5x3。
	--   x cx∓217 / y BOTTOM-52。先頭の 0 は #777777)。難易度は StepsDisplayGameplay frame 2x12(168x62)を x LEFT+80 / y BOTTOM-67 に draworder 101
	--   (= 枠の上に乗る。原典どおり)。state = 難易度 x 4 + P2 + リバース 2
	-- 2026-09-22: 枠を本家 DDR SELECTION と同じ幅のもの(検証/SELECTION/normal.png 854x78。旧 frame.png の下半分と同じ縦構成)に差し替え。
	--   数字は本家(検証/SELECTION/extlife.png)どおり 7 桁・緑・先頭の 0 も同色、黒い枠の外寄りに右ぞろえ(P2)/ 左ぞろえ(P1。鏡像)。
	--   位置は本家の実測(1920 基準: 右端 x 1854 = 画面端から 29px / 1 桁 45px / 高さ 42px)を黒い枠(y 416..439)に合わせたもの。
	--   難易度バッジは 3px 上へ(2026-09-22 ユーザー指定)
	-- F-2(2026-09-24): リバース時は受け皿が下(screen y≈396、下端 ~428)にくるので枠/スコア/アイコンを 32px 下げて枠の上端を受け皿の下へ。
	--   枠の最下部の黒帯はそのぶん画面外へ抜けて見えなくなる(画像編集は不要)。難易度タブは既に yReverse で上へ行く。
-- 2026-09-24(ユーザー指定): Reverse の難易度バッジを 5px 下へ(yReverse の + 5)
-- IMPORTANT: Reverse は Reverse 用のコマ(reverseAdd 2)で正しい(2026-09-24 ユーザー確認。一度 Normal 用に変えて撤回した)
-- 2026-09-24(ユーザー指定): **Normal も Reverse と同じ下げたレイアウト**(alwaysRev = 枠 / スコア / EX を常に *Rev の値で置く)。
--   Normal の難易度タブは枠の上端に載っているので、枠と一緒に yNormalDrop(32)だけ下げる(Reverse は従来どおり yReverse で上)。
--   frame.png は触らない。decorations の OPTICON_SKIN.Extreme.alwaysRev と対
	Extreme = { sx = 853 / 854, alwaysRev = true, numX = -397.5, numY = SCREEN_BOTTOM - 52, numYRev = SCREEN_BOTTOM - 20, numX2 = 397.5, numAlign = 0, numFont = "DDRSelection Extreme score", zoom = 1.0,
	            numZoomX = 1.13, numZoomY = 0.87, numColor = "#1ED8A9",
	            rn = "RollingNumbersDDRSelectionExtreme", frame = "frame", frameY = SCREEN_BOTTOM - 39, frameYRev = SCREEN_BOTTOM - 7,
	            diffSheet = { file = "diff 2x12", x = SCREEN_LEFT + 80, y = SCREEN_BOTTOM - 70, yReverse = SCREEN_TOP + 38 + 5, yNormalDrop = 32, mult = 4, reverseAdd = 2, draworder = 101 } },
--   diffSheet.x は画面座標(親フレームが SCREEN_CENTER_X にあるので描画時に引く)
}
-- X2 / 2014(Inori 版原典。1280x720 を 0.667 倍): 中央の mid.png(460x120。y BOTTOM-42)+ 左右のプレート(Quad 388x32 #666666 / 382x28 黒。y -14)
--   + 数字(x cx∓450 / X2 y cy+304 zoom 1、2014 y cy+297 zoomx 1.5 zoomy 0.9)+ 曲名 / アーティスト(TextBanner。x cx-170 / y -14。左ぞろえ)
--   + 画面下端の bottom.png(decorations/frame.png。LEFT / RIGHT に halign、y cy+275、draworder 100)。難易度の枠は原典が _blank なので出さない
-- 2026-09-24(ユーザー指定): Reverse のライフ枠 / 難易度枠 / オプションアイコンを**隙間なく**詰める(画像の不透明な縁で計算)。
--   ライフ枠の下端: X2 = 23 + 0.67 + (40 - 20) x 0.667 = 37.0 / 2014 = 23 + 2.33 + (42 - 27) x 0.667 = 35.34
--   (lifeframe の FrameY = TOP+23 + frameDY、over.png の alpha 行 X2 0..39 / 2014 7..41)。
--   反転した bottom.png(X2 26 行・alpha 2..25 / 2014 22 行・alpha 0..21)の上端がそこに来る revY = 下端 + (画像の下端 - 中心) x 0.667。
--   枠の下端(X2 53.0 / 2014 50.0)にアイコンの上端を付けるのは decorations の OPTICON_SKIN.*.y1Rev
local INORI = {
	-- diff = 数字の上の帯(bottom.png。画面 y 415..432、左端から幅 189)に難易度名を出す(2026-09-22 ユーザー指摘「空欄」。本家 X2 は赤い DIFFICULT。原典テーマは _blank)。
	--   初版はプレート(数字の帯)に置いて数字と重なった → 帯の暗い部分の中央へ。x は画面の端から、y は画面 px。draworder は帯(100)より上
	X2 = { numY = SCREEN_CENTER_Y + 304 * 0.667, numZoomX = 0.667, numZoomY = 0.667, numFont = "DDRSelection X2 score", rn = "RollingNumbersDDRSelectionX2",
	--   2026-09-22(3 回目): 1P はスコアの一番左の 0 の左端から左ぞろえ、2P は一番右の 0 の右端から右ぞろえ。
	--   edge = 数字の中心(cx∓450 x 0.667)から端の字の外側までの px。フォントのセル 40 / 送り 39 / 字面 x 3..37 を 7 桁 x zoomx 0.667 で計算(89)
	       diff = { edge = 89, y = SCREEN_CENTER_Y + 275 * 0.667 + 1.7, zoom = 0.4, maxW = 150, draworder = 101,
	--   F-6(2026-09-24): リバース時は受け皿が下なので、難易度をライフゲージ直下(上)へ移す。テキストなので反転不要。P1=左 / P2=右
	--   本家(スクリーンショット163)は帯/枠なしの大きめ赤テキスト。revZoom で normal より大きく(revMaxW = 画面 px)
	                revY = SCREEN_TOP + 37.0 + 13 * 0.667, revEdge = 45, revZoom = 0.6, revMaxW = 200, revFrame = true } },
	-- 2014: diff は数字の上の帯(bottom.png)の**黄色い枠の区画**(画像 x 2..152 / y 2..20)の中央に中央ぞろえ(2026-09-23 ユーザー指摘「空欄」)。
	--   fromEdge = 画面の端から区画の中心までの px(77 x 0.667)。本家 2014 も区画の中央に CHALLENGE
	["2014"] = { numY = SCREEN_CENTER_Y + 297 * 0.667, numZoomX = 1.5 * 0.667, numZoomY = 0.9 * 0.667, numFont = "DDRSelection 2014 score", rn = "RollingNumbersDDRSelection2014",
	             exMetrics = "RollingNumbersDDRSelection2014EX", exBadgeY = 4,
	             diff = { fromEdge = 77 * 0.667, align = 0.5, y = SCREEN_CENTER_Y + 275 * 0.667 + 0.5, zoom = 0.42, maxW = 96, draworder = 101,
	--   F-5(2026-09-24): リバース時はライフゲージ直下(上)へ。P1=左 / P2=右。本家(2013_1.png)は帯/枠なしの大きめ赤テキスト
	                revY = SCREEN_TOP + 35.34 + 11 * 0.667, revEdge = 45, revZoom = 0.6, revMaxW = 200, revFrame = true } },
}
local K = 0.667

-- EX uses the same score row and font as the skin, with the badge directly before the digits.
local function SelectionEXRow(number, x, y, align, width, badgeZoom, badgeY)
	local badgeWidth = 72 * badgeZoom -- Graphics/_shared/EX.png
	local gap = 5
	local scoreWidth = width - badgeWidth - gap
	local initScore = number.InitCommand
	number.InitCommand = function(s)
		initScore(s)
		s:xy(0, 0):halign(0):maxwidth(scoreWidth / s:GetZoomX())
	end

	return Def.ActorFrame{
		InitCommand=function(s) s:xy(x, y):visible(false) end,
		OnCommand=function(s)
			local score = s:GetChild(number.Name)
			local badge = s:GetChild("EXLabel")
			local lastWidth
			s:SetUpdateFunction(function()
				local w = math.min(scoreWidth, score:GetZoomedWidth())
				if w <= 0 or w == lastWidth then return end
				lastWidth = w
				local left = -align * (badgeWidth + gap + w)
				badge:x(left)
				score:x(left + badgeWidth + gap)
				s:visible(true)
			end)
		end,
		Def.Sprite{
			Name="EXLabel",
			Texture=THEME:GetPathG("", "_shared/EX"),
			InitCommand=function(s) s:zoom(badgeZoom):halign(0):y(badgeY or -1) end,
		},
		number,
	}
end
do
	local skin = (type(DDRSelectionSkin) == "function") and DDRSelectionSkin() or nil
	local I = skin and INORI[skin]
	if I then
		local fr, bt, fn = "", "", ""
		pcall(function() fr = THEME:GetPathB("ScreenGameplay", "decorations/ScoreFrame/DDRSelection/" .. skin .. "/frame", true) end)
		pcall(function() bt = THEME:GetPathB("ScreenGameplay", "decorations/ScoreFrame/DDRSelection/" .. skin .. "/bottom", true) end)
		pcall(function() fn = THEME:GetPathF("", I.numFont, true) end)
		if fr ~= "" and bt ~= "" and fn ~= "" then
			Trace("[DDRSelection] スコア枠(Inori 版) skin=" .. skin)
			local frameY = SCREEN_BOTTOM - 42 * K
			local t = Def.ActorFrame{}
			-- 中央の枠と曲名
			t[#t+1] = Def.ActorFrame{
				InitCommand=function(s)
					s:xy(SCREEN_CENTER_X, frameY):draworder(99)
					-- SINGLE の CENTER では中央の枠と曲名を出さない(受け皿と重なるため)
					if CenterSingle() then s:visible(false) end
				end,
				Def.Sprite{ Texture=fr, InitCommand=function(s) s:zoom(K) end };
				Def.BitmapText{
					Font="_arial black 28px",
					-- 2026-09-22 ユーザー指定: 中央ぞろえ(旧: 左ぞろえ x -170)。枠の中は x 44..415(画像 px)= 幅 247
					InitCommand=function(s) s:halign(0.5):zoom(0.45):maxwidth(230 / 0.45):xy(0, -14 * K - 7 + INORI_TITLE_DY) end,
					CurrentSongChangedMessageCommand=function(s)
						local song = GAMESTATE:GetCurrentSong()
						if song then s:settext(GetSongName(song)) end
					end,
				};
				Def.BitmapText{
					Font="_arial black 28px",
					InitCommand=function(s) s:halign(0.5):zoom(0.36):maxwidth(230 / 0.36):xy(0, -14 * K + 7 + INORI_TITLE_DY) end,
					CurrentSongChangedMessageCommand=function(s)
						local song = GAMESTATE:GetCurrentSong()
						if song then s:settext(GetArtistName(song)) end
					end,
				};
			}
			for _, pn in pairs(GAMESTATE:GetEnabledPlayers()) do
				local p1 = (pn == PLAYER_1)
				local rn_type, data_source = I.rn, "AScoring"
				if IsEXScore() then rn_type, data_source = I.exMetrics or "RollingNumbersDDRSelectionEX", "EXScore" end
				local last_value = 0
				local number = Def.RollingNumbers{
					Name="ScoreCounter" .. ToEnumShortString(pn),
					File=fn,
					InitCommand=function(s)
						s:Load(rn_type):x(SCREEN_CENTER_X + (p1 and -450 or 450) * K):y(I.numY):zoomx(I.numZoomX):zoomy(I.numZoomY):shadowlength(0)
					end,
					AfterStatsEngineMessageCommand=function(s, p)
						if p.Player == pn then
							local value = p.Data[data_source].Score
							if value ~= last_value then s:targetnumber(value) last_value = value end
						end
					end,
				}
				local scoreX = p1 and SCREEN_LEFT + 194 * K or SCREEN_RIGHT - 194 * K
				local score = data_source == "EXScore"
					and SelectionEXRow(number, scoreX, I.numY, .5, 238, .58, I.exBadgeY) or number
				t[#t+1] = Def.ActorFrame{
					InitCommand=function(s) s:draworder(99) end,
					-- プレート(#666666 の上に黒)。P1 は左端に左ぞろえ、P2 は右端に右ぞろえ
					Def.Quad{ InitCommand=function(s) s:halign(p1 and 0 or 1):x(p1 and SCREEN_LEFT or SCREEN_RIGHT):y(frameY - 14 * K):zoomto(388 * K, 32 * K):diffuse(color("#666666")) end };
					Def.Quad{ InitCommand=function(s) s:halign(p1 and 0 or 1):x(p1 and SCREEN_LEFT or SCREEN_RIGHT):y(frameY - 14 * K):zoomto(382 * K, 28 * K):diffuse(Color.Black) end };
					-- 画面下端の枠(P2 は鏡像)
					-- F-5 / F-6(2026-09-24 ユーザー指定): Reverse ではこの帯(難易度の枠)を**上下反転して**ライフゲージの直下(diff.revY)へ。
					--   難易度名はその中に Normal と同じ大きさ・横位置で出す(diff.revFrame。下の BitmapText)
					Def.Sprite{ Texture=bt, InitCommand=function(s)
						-- IMPORTANT(2026-09-24): P2 も halign(0)。揃えのずらしは zoom の**内側**で効くので、halign(1) + zoomx 負 だと
						--   絵が右端から**画面の外(右)**へ伸びて見えなくなる(2P 側で枠が無かった原因)。halign(0) + zoomx 負 = 右端から左へ
						s:halign(0):x(p1 and SCREEN_LEFT or SCREEN_RIGHT):y(SCREEN_CENTER_Y + 275 * K):zoomx(p1 and K or -K):zoomy(K):draworder(100)
						local rv = IsReverse(pn)
						if type(DDRSelectionEffectiveReverse) == "function" then rv = DDRSelectionEffectiveReverse(pn) end
						if rv and I.diff and I.diff.revFrame then s:y(I.diff.revY):zoomy(-K) end
					end };
					-- 難易度名(数字の上の帯。1P は数字の左端から左ぞろえ / 2P は右端から右ぞろえ。I.diff があるときだけ)
					Def.BitmapText{
						Font="_arial black 28px",
						Condition=(I.diff ~= nil),
						InitCommand=function(s)
							local D = I.diff
							-- F-5/F-6(2026-09-24): reverse -> 本家どおりライフゲージ直下に大きめの赤テキスト(帯/枠は無い)。1st は EffectiveReverse=false
							local rev = IsReverse(pn)
							if type(DDRSelectionEffectiveReverse) == "function" then rev = DDRSelectionEffectiveReverse(pn) end
							local useRev = rev and D.revY and not D.revFrame
							local z  = (useRev and (D.revZoom or D.zoom)) or D.zoom
							local mw = (useRev and (D.revMaxW or D.maxW)) or D.maxW
							s:zoom(z):maxwidth(mw / z):strokecolor(Color.Black):draworder(D.draworder or 101)
							-- revFrame: 反転した枠の中へ。横と大きさは Normal のまま、縦は枠の中心からのずれを上下反対に
							local dy = D.y
							if rev and D.revY and D.revFrame then dy = D.revY - (D.y - (SCREEN_CENTER_Y + 275 * K)) end
							if useRev then
								s:halign(p1 and 0 or 1):x(p1 and (SCREEN_LEFT + D.revEdge) or (SCREEN_RIGHT - D.revEdge)):y(D.revY)
							else
								s:halign(D.align or (p1 and 0 or 1))
								if D.fromEdge then
									s:x(p1 and (SCREEN_LEFT + D.fromEdge) or (SCREEN_RIGHT - D.fromEdge)):y(dy)
								else
									s:x(SCREEN_CENTER_X + (p1 and -1 or 1) * (450 * K + D.edge)):y(dy)
								end
							end
						end,
						OnCommand=function(s) s:playcommand("Set") end,
						CurrentSongChangedMessageCommand=function(s) s:playcommand("Set") end,
						["CurrentSteps" .. ToEnumShortString(pn) .. "ChangedMessageCommand"]=function(s) s:playcommand("Set") end,
						SetCommand=function(s)
							local steps = GAMESTATE:GetCurrentSteps(pn)
							if not steps then s:settext("") return end
							local diff = steps:GetDifficulty()
							s:settext(THEME:GetString("CustomDifficulty", ToEnumShortString(diff))):diffuse(CustomDifficultyToColor(diff))
						end,
					};
					score,
				}
			end
			return t
		else
			Trace("[DDRSelection] スコア枠(Inori 版)の素材が揃っていないので従来のまま skin=" .. skin)
		end
	end
end
do
	local skin = (type(DDRSelectionSkin) == "function") and DDRSelectionSkin() or nil
	local T = skin and TEXT_SKIN[skin]
	if T then
		-- 枠 / スコア / EX を Rev の位置に置くか(T.alwaysRev なら常に)
		local function LayoutRev(pn)
			if T.alwaysRev then return true end
			if type(IsReverse) ~= "function" then return false end
			return IsReverse(pn) and true or false
		end
		-- F-4B: Reverse で曲名箱を縮めるときの画面上の左右端(縮めないときは nil)
		local function SongBoxRev()
			local R = T.songRev
			if not R or type(IsReverse) ~= "function" then return nil end
			if CenterSingle() then return nil end   -- CENTER では曲名箱ごと出さない(下の cropSingle)
			local st = GAMESTATE:GetCurrentStyle()
			if st and st:GetStyleType() == "StyleType_OnePlayerTwoSides" then return nil end
			local L0 = SCREEN_CENTER_X + (R.u0 - R.texW / 2) * T.sx
			local R0 = SCREEN_CENTER_X + (R.u1 - R.texW / 2) * T.sx
			local L, Rr, any = L0, R0, false
			for _, pn in ipairs(GAMESTATE:GetEnabledPlayers()) do
				if IsReverse(pn) then
					any = true
					if pn == PLAYER_1 and type(ScreenGameplay_P1X) == "function" then
						L = math.max(L, ScreenGameplay_P1X() + R.halfSpan + R.gap)
					elseif pn == PLAYER_2 and type(ScreenGameplay_P2X) == "function" then
						Rr = math.min(Rr, ScreenGameplay_P2X() - R.halfSpan - R.gap)
					end
				end
			end
			if not any or (Rr - L) < R.minW then return nil end
			return L, Rr, L0, R0
		end
		local f1, f2 = "", ""
		if T.labelFont then pcall(function() f1 = THEME:GetPathF("", T.labelFont, true) end) end
		pcall(function() f2 = THEME:GetPathF("", T.numFont, true) end)
		local fr = ""
		if T.frame then pcall(function() fr = THEME:GetPathB("ScreenGameplay", "decorations/ScoreFrame/DDRSelection/" .. skin .. "/" .. T.frame, true) end) end
		if (T.labelFont == nil or f1 ~= "") and f2 ~= "" and (T.frame == nil or fr ~= "") then
			Trace("[DDRSelection] スコア枠(文字だけ) skin=" .. skin)
			local t = Def.ActorFrame{}
			if fr ~= "" then
				t[#t+1] = Def.Sprite{ Texture=fr, InitCommand=function(s)
					-- F-2: リバース時は枠を下げる(frameYRev)。枠は共有なのでマスタープレイヤーの向きで判定
					local mrev = LayoutRev(GAMESTATE:GetMasterPlayerNumber())
					s:zoomx(T.sx):xy(SCREEN_CENTER_X, (mrev and T.frameYRev) or T.frameY):draworder(99)
					if T.cropSingle and GAMESTATE:GetNumPlayersEnabled() == 1 then
						local cr = T.cropSingle
						-- SINGLE の CENTER では曲名箱も切り、自分のスコア箱だけ残す(songRev.uL / uR = スコア箱の終わり / 始まり)
						local R = T.songRev
						if R and CenterSingle() then
							if GAMESTATE:GetMasterPlayerNumber() == PLAYER_1 then cr = 1 - R.uL / R.texW else cr = R.uR / R.texW end
						end
						if GAMESTATE:GetMasterPlayerNumber() == PLAYER_1 then s:cropright(cr) else s:cropleft(cr) end
					end
					if SongBoxRev() then s:visible(false) end
				end }
				-- F-4B: Reverse で曲名箱を縮めるときだけ、枠を 左のスコア箱 / 曲名箱 / 右のスコア箱 の 3 枚に分けて描く
				if T.songRev then
					local R = T.songRev
					for _, part in ipairs({ "left", "song", "right" }) do
						t[#t+1] = Def.Sprite{ Texture=fr, InitCommand=function(s)
							local L, Rr = SongBoxRev()
							if not L then s:visible(false) return end
							local single = (GAMESTATE:GetNumPlayersEnabled() == 1)
							local master = GAMESTATE:GetMasterPlayerNumber()
							local mrev = LayoutRev(master)
							s:xy(SCREEN_CENTER_X, (mrev and T.frameYRev) or T.frameY):zoomx(T.sx):draworder(99)
							if part == "left" then
								s:cropright(1 - R.uL / R.texW)
								if single and master ~= PLAYER_1 then s:visible(false) end
							elseif part == "right" then
								s:cropleft(R.uR / R.texW)
								if single and master ~= PLAYER_2 then s:visible(false) end
							else
								local zs = (Rr - L) / (R.u1 - R.u0)
								s:cropleft(R.u0 / R.texW):cropright(1 - R.u1 / R.texW):zoomx(zs):x(L - (R.u0 - R.texW / 2) * zs)
							end
						end }
					end
				end
			end
			-- 曲名 / アーティスト(T.song があるときだけ。SuperNOVA2)
			if T.song then
				local S = T.song
				-- 曲名の幅(画面 px)。F-4B で縮めたときは箱の幅 - textPad
				local function SongTextW(S, sx)
					local L, Rr = SongBoxRev()
					if L then return math.min(S.maxW * sx, (Rr - L) - T.songRev.textPad) end
					return S.maxW * sx
				end
				local sx = T.sx or 1
				t[#t+1] = Def.ActorFrame{
					InitCommand=function(s)
						s:xy(SCREEN_CENTER_X + S.x * sx, S.y):draworder(99)
						if CenterSingle() then s:visible(false) end
						-- F-4B: 縮めた曲名箱の中心へ(元の箱の中心からのずれ S.x はそのまま)
						local L, Rr, L0, R0 = SongBoxRev()
						if L then s:x((L + Rr) / 2 + (SCREEN_CENTER_X + S.x * sx - (L0 + R0) / 2)) end
					end,
					Def.BitmapText{
						Font="_arial black 28px",
						InitCommand=function(s) s:halign(S.align or 0):zoom(S.titleZoom):maxwidth(SongTextW(S, sx) / S.titleZoom):y(S.titleDY) end,
						OnCommand=function(s) s:playcommand("Set") end,
						CurrentSongChangedMessageCommand=function(s) s:playcommand("Set") end,
						SetCommand=function(s) local song = GAMESTATE:GetCurrentSong(); s:settext(song and GetSongName(song) or "") end,
					};
					Def.BitmapText{
						Font="_arial black 28px",
						InitCommand=function(s) s:halign(S.align or 0):zoom(S.artistZoom):maxwidth(SongTextW(S, sx) / S.artistZoom):y(S.artistDY) end,
						OnCommand=function(s) s:playcommand("Set") end,
						CurrentSongChangedMessageCommand=function(s) s:playcommand("Set") end,
						SetCommand=function(s) local song = GAMESTATE:GetCurrentSong(); s:settext(song and GetArtistName(song) or "") end,
					};
				}
			end
			for _, pn in pairs(GAMESTATE:GetEnabledPlayers()) do
				local p1 = (pn == PLAYER_1)
				-- 原典は 3 桁区切り無し(metrics [RollingNumbersDDRSelectionPlain] Commify=false)。EX SCORE のときは従来の型
				local rn_type, data_source = T.rn or "RollingNumbersDDRSelectionPlain", "AScoring"
				if IsEXScore() then rn_type, data_source = "RollingNumbersDDRSelectionEX", "EXScore" end
				local last_value = 0
				local separators
				if skin == "SuperNOVA2" then
					separators = Def.ActorFrame{}
					-- 枠素材に焼き込まれている点を、箱の内側だけ黒で覆う。
					for _, left in ipairs(p1 and { 65, 131 } or { 505, 571 }) do
						separators[#separators + 1] = Def.Quad{
							InitCommand=function(s)
								s:xy((left + 2 - 320) * T.sx, T.frameY + 5)
								 :zoomto(6 * T.sx, 6):diffuse(Color.Black)
							end,
						}
					end
					if data_source == "AScoring" then
						-- 7桁の左から1桁目、4桁目の直後。P1は右端、P2は左端が基準。
						local advance, digits = 22, 7
						local anchor = (p1 and T.numX or T.numX2) * T.sx
						local left = anchor - (p1 and digits * advance * T.numZoomX or 0)
						for _, boundary in ipairs({ 1, 4 }) do
							local x = left + boundary * advance * T.numZoomX
							separators[#separators + 1] = Def.Sprite{
								Texture=fr,
								InitCommand=function(s)
									-- 左のカンマ1個(枠画像 x65..68, y33..37)を切り出す。
									s:zoomx(T.sx):xy(x + (320 - 67) * T.sx, T.numY)
									 :cropleft(65 / 640):cropright(1 - 69 / 640)
									 :croptop(33 / 60):cropbottom(1 - 38 / 60)
								end,
							}
						end
					end
				end
				local number = Def.RollingNumbers{
					Name="ScoreCounter" .. ToEnumShortString(pn),
					File=f2,
					InitCommand=function(s)
						-- F-2: リバース時はスコアを下げる(numYRev)
						local nrev = LayoutRev(pn)
						s:Load(rn_type):zoom(T.zoom):xy((p1 and T.numX or T.numX2) * T.sx, (nrev and T.numYRev) or T.numY)
						if T.numAlign then s:halign(p1 and T.numAlign or (1 - T.numAlign)) end
						if T.numZoomX then s:zoomx(T.numZoomX * T.zoom) end
						if T.numZoomY then s:zoomy(T.numZoomY * T.zoom) end
						if T.numColor then s:diffuse(color(T.numColor)) end
					end,
					AfterStatsEngineMessageCommand=function(s, p)
						if p.Player == pn then
							local value = p.Data[data_source].Score
							if value ~= last_value then s:targetnumber(value) last_value = value end
						end
					end,
				}
				local score = number
				if data_source == "EXScore" then
					local scoreY = (LayoutRev(pn) and T.numYRev) or T.numY
					if skin == "1st" then
						score = SelectionEXRow(number, (p1 and T.numX or T.numX2) * T.sx, scoreY, p1 and 0 or 1, 180, .72)
					else
						local offset = skin == "SuperNOVA2" and 219 or 327
						local width = skin == "SuperNOVA2" and 240 or 160
						score = SelectionEXRow(number, (p1 and -offset or offset) * T.sx, scoreY, .5, width, .50)
					end
				end
				t[#t+1] = Def.ActorFrame{
					InitCommand=function(s) s:x(SCREEN_CENTER_X):draworder(99) end,
					separators or Def.Actor{},
					Def.BitmapText{
						Condition=(T.labelFont ~= nil),
						Font=T.labelFont or "_arial black 28px",
						InitCommand=function(s)
							if not T.labelFont then return end
							-- labelAlign を持つ版だけ P2 で鏡像(持たない版は従来どおり左ぞろえ)
							local ha = 0
							if T.labelAlign then ha = p1 and T.labelAlign or (1 - T.labelAlign) end
							s:halign(ha):zoom(T.zoom):xy((p1 and T.labelX or T.labelX2) * T.sx, T.labelY):settext("SCORE")
						end,
					};
					score,
					-- 難易度のシート(Extreme。2x6: 列 = P1 / P2、行 = Beginner..Edit)
					Def.Sprite{
						Condition=(T.diffSheet ~= nil),
						InitCommand=function(s)
							if not T.diffSheet then return end
							local p = ""
							pcall(function() p = THEME:GetPathB("ScreenGameplay", "decorations/ScoreFrame/DDRSelection/" .. skin .. "/" .. T.diffSheet.file, true) end)
							if p == "" then s:visible(false) return end
							local rev = (type(IsReverse) == "function") and IsReverse(pn) or false
							local dy = T.diffSheet.y
							if rev then dy = T.diffSheet.yReverse or dy
							elseif T.alwaysRev then dy = dy + (T.diffSheet.yNormalDrop or 0) end
							s:Load(p):pause():x((p1 and T.diffSheet.x or (SCREEN_WIDTH - T.diffSheet.x)) - SCREEN_CENTER_X):y(dy)
							local ct, cb = T.diffSheet.croptop, T.diffSheet.cropbottom
							if rev and T.diffSheet.cropRev then ct, cb = T.diffSheet.cropRev[1], T.diffSheet.cropRev[2] end
							if ct then s:croptop(ct) end
							if cb then s:cropbottom(cb) end
							if T.diffSheet.zoomX then s:zoomx(T.diffSheet.zoomX) end
							if T.diffSheet.draworder then s:draworder(T.diffSheet.draworder) end
							s:playcommand("Set")
						end,
						CurrentSongChangedMessageCommand=function(s) s:playcommand("Set") end,
						CurrentStepsP1ChangedMessageCommand=function(s) s:playcommand("Set") end,
						CurrentStepsP2ChangedMessageCommand=function(s) s:playcommand("Set") end,
						SetCommand=function(s)
							if not T.diffSheet then return end
							local rows = { Difficulty_Beginner = 0, Difficulty_Easy = 1, Difficulty_Medium = 2, Difficulty_Hard = 3, Difficulty_Challenge = 4, Difficulty_Edit = 5 }
							local steps = GAMESTATE:GetCurrentSteps(pn)
							if not steps then return end
							local row = rows[steps:GetDifficulty()] or 5
							local rev = (type(IsReverse) == "function") and IsReverse(pn) or false
							s:setstate(row * (T.diffSheet.mult or 2) + (p1 and 0 or 1) + ((rev and T.diffSheet.reverseAdd) or 0))
						end,
					};
					-- 難易度名(diffX があるときだけ。左右ぞろえは P1 = 左 / P2 = 右)
					Def.BitmapText{
						Condition=(T.diffX ~= nil),
						Font="_arial black 28px",
						InitCommand=function(s)
							if not T.diffX then return end
							s:halign(p1 and 0 or 1):zoom(T.diffZoom):maxwidth(T.diffMaxW / T.diffZoom):xy((p1 and T.diffX or -T.diffX) * T.sx, T.diffY):playcommand("Set")
						end,
						CurrentSongChangedMessageCommand=function(s) s:playcommand("Set") end,
						CurrentStepsP1ChangedMessageCommand=function(s) s:playcommand("Set") end,
						CurrentStepsP2ChangedMessageCommand=function(s) s:playcommand("Set") end,
						SetCommand=function(s)
							if not T.diffX then return end
							local steps = GAMESTATE:GetCurrentSteps(pn)
							if not steps then return end
							local diff = steps:GetDifficulty()
							s:settext(THEME:GetString("CustomDifficulty", ToEnumShortString(diff))):diffuse(CustomDifficultyToColor(diff))
						end,
					};
				}
			end
			return t
		else
			Trace("[DDRSelection] スコア枠のフォントが無いので従来のまま skin=" .. tostring(skin))
		end
	end
end

local SKIN, SKIN_DIR = nil, nil
do
	local skin = (type(DDRSelectionSkin) == "function") and DDRSelectionSkin() or nil
	if skin and SKIN_DIM[skin] then
		local dir = "decorations/ScoreFrame/DDRSelection/" .. skin .. "/"
		local ok = true
		for _, f in ipairs({ "score_p1", "score_p2", "song" }) do
			local p = ""
			pcall(function() p = THEME:GetPathB("ScreenGameplay", dir .. f, true) end)
			if p == "" then ok = false end
		end
		if ok then
			SKIN, SKIN_DIR = SKIN_DIM[skin], dir
			Trace("[DDRSelection] スコア枠 skin=" .. skin)
		else
			Trace("[DDRSelection] スコア枠の素材が揃っていないので従来のまま skin=" .. tostring(skin))
		end
	end
end

if SKIN then
	local D = SKIN
	local skinName = DDRSelectionSkin()
	local t = Def.ActorFrame{}
	-- 曲名枠(画面中央の下)。本家は曲名 / アーティストが白の太字・黒縁で左ぞろえ
	if not GAMESTATE:IsDemonstration() then
		t[#t+1] = Def.ActorFrame{
			InitCommand=function(s) s:xy(D.songCX, D.songCY):draworder(99) end,
			Def.Sprite{
				Texture=THEME:GetPathB("ScreenGameplay", SKIN_DIR .. "song"),
				InitCommand=function(s) s:zoom(D.imgZoom) end,
			};
			Def.BitmapText{
				Font="_arial black 28px",
				InitCommand=function(s) s:halign(0):zoom(D.titleZoom):maxwidth(D.titleMaxW / D.titleZoom):xy(D.titleX, D.titleY) end,
				CurrentSongChangedMessageCommand=function(s)
					local song = GAMESTATE:GetCurrentSong()
					if song then s:settext(GetSongName(song)) end
				end,
			};
			Def.BitmapText{
				Font="_arial black 28px",
				InitCommand=function(s) s:halign(0):zoom(D.artistZoom):maxwidth(D.artistMaxW / D.artistZoom):xy(D.artistX, D.artistY) end,
				CurrentSongChangedMessageCommand=function(s)
					local song = GAMESTATE:GetCurrentSong()
					if song then s:settext(GetArtistName(song)) end
				end,
			};
		}
	end
	-- プレイヤーごとのスコア箱。上段に難易度名(本家: 赤い DIFFICULT)、下段に桃色の数字。P2 は鏡像
	for _, pn in pairs(GAMESTATE:GetEnabledPlayers()) do
		local p1 = (pn == PLAYER_1)
		local cx = p1 and D.scoreCX or (SCREEN_WIDTH - D.scoreCX)
		local cy = D.scoreCY
		local rn_type, data_source = "RollingNumbers", "AScoring"
		if IsEXScore() then rn_type, data_source = "RollingNumbersDDRSelectionEX", "EXScore" end
		local last_value = 0
		local number = Def.RollingNumbers{
			Name="ScoreCounter" .. ToEnumShortString(pn),
			File=THEME:GetPathF("_helveticaneuelt pro 65 md", "24px"),
			InitCommand=function(s)
				s:Load(rn_type)
				s:halign(p1 and 0 or 1):x(p1 and D.numX or -D.numX):y(D.numY)
				s:zoomx(D.numZoomX):zoomy(D.numZoomY):shadowlength(0)
				s:diffusetopedge(color(D.numColorTop)):diffusebottomedge(color(D.numColorBottom)):strokecolor(color(D.numStroke))
			end,
			AfterStatsEngineMessageCommand=function(s, p)
				if p.Player == pn then
					local value = p.Data[data_source].Score
					if value ~= last_value then
						s:targetnumber(value)
						last_value = value
					end
				end
			end,
		}
		local score = data_source == "EXScore"
			and SelectionEXRow(number, 0, D.numY, .5, 220, .55) or number
		t[#t+1] = Def.ActorFrame{
			InitCommand=function(s) s:xy(cx, cy):draworder(99) end,
			Def.Sprite{
				Texture=THEME:GetPathB("ScreenGameplay", SKIN_DIR .. (p1 and "score_p1" or "score_p2")),
				InitCommand=function(s) s:zoom(D.imgZoom) end,
			};
			Def.BitmapText{
				Font="_arial black 28px",
				InitCommand=function(s) s:zoom(D.diffZoom):maxwidth(D.diffMaxW / D.diffZoom):xy(p1 and D.diffX or -D.diffX, D.diffY):playcommand("Set") end,
				CurrentSongChangedMessageCommand=function(s) s:playcommand("Set") end,
				CurrentStepsP1ChangedMessageCommand=function(s) s:playcommand("Set") end,
				CurrentStepsP2ChangedMessageCommand=function(s) s:playcommand("Set") end,
				SetCommand=function(s)
					local steps = GAMESTATE:GetCurrentSteps(pn)
					if not steps then return end
					local diff = steps:GetDifficulty()
					s:settext(THEME:GetString("CustomDifficulty", ToEnumShortString(diff))):diffuse(CustomDifficultyToColor(diff))
				end,
			};
			score,
		}
	end
	return t
end
local t = Def.ActorFrame{
    CurrentSongChangedMessageCommand=function(s) s:queuecommand("Set") end,
};	

if not GAMESTATE:IsDemonstration() then
t[#t+1] = Def.ActorFrame{
    InitCommand=function(s) s:draworder(99) end,
    Def.ActorFrame{
        Name="TextBanner",
        -- Lesson by DJ を背景の本家の動画で遊ぶ回は曲名を動画のものに任せる(Scripts/07 DanceStages.lua の LessonByDJMovie)
        Condition = not ((type(LessonByDJMovie) == "function") and LessonByDJMovie() ~= nil),
        InitCommand=function(s)
            s:xy(_screen.cx,yval):zoom(0.67)
            -- SINGLE の CENTER ではプレイしていない側の半分へ
            if CenterSingle() then s:x(_screen.cx + CenterSingleSide() * A3_CENTER_TITLE_DX) end
        end,
        Def.Sprite{
            Texture=THEME:GetPathG("","_shared/song info"),
			InitCommand=function(s) s:setsize(380,54) end,
        };
		--Song
        Def.BitmapText{
            Font="_arial black 28px",
            InitCommand=function(s) s:zoom(0.9):maxwidth(374):x(1):y(-9 + A3_TITLE_DY) end,
            CurrentSongChangedMessageCommand=function(s)
                local song = GAMESTATE:GetCurrentSong()
                if song then
                     s:settext(GetSongName(song))
                end
            end,
        };
		--Artist
        Def.BitmapText{
            Font="_arial black 28px",
            InitCommand=function(s) s:zoom(0.7):maxwidth(450):y(17 + A3_TITLE_DY) end,
            CurrentSongChangedMessageCommand=function(s)
                local song = GAMESTATE:GetCurrentSong()
                if song then
                    s:settext(GetArtistName(song))
                end
            end,
        }
    };
};
end

--Players
for _,pn in pairs(GAMESTATE:GetEnabledPlayers()) do
    t[#t+1] = Def.ActorFrame{
        InitCommand=function(s) s:y(144):draworder(10):zoom(0.67):x(pn==PLAYER_1 and SCREEN_LEFT+128 or SCREEN_RIGHT-128) end,
        Def.ActorFrame{
            InitCommand=function(s)
                s:y(IsReverse(pn) and SCREEN_TOP-143 or (yval-29)):zoomx(1.02)
				s:x(IsReverse(pn) and (pn==PLAYER_1 and 24 or -22) or 0) end,
			--Graphic
			Def.ActorFrame{
			InitCommand=function(s) s:xy(pn==PLAYER_1 and 0 or 0,-5) end,
				Def.Sprite{
					Texture=Model().."name",
					InitCommand=function(s) 
                        s:rotationx(IsReverse(pn) and 180 or 0)
						s:x(75)
					end,
				};
				Def.Sprite{
					Texture=Model().."diff",
					InitCommand=function(s) 
						s:rotationx(IsReverse(pn) and 180 or 0)
						s:x(-80)
					end,
				};
            };
			Def.BitmapText{
            Font="scorename",
            InitCommand=function(s)
				s:settext(ShowBPMDisplay()==true and "BPM" or (string.upper(PROFILEMAN:GetPlayerName(pn)))):diffuse(color("#feec0a"))
				s:x(pn==PLAYER_1 and (ShowBPMDisplay()==true and 40 or 80) or (ShowBPMDisplay()==true and 40 or 77)):zoom(0.72):maxwidth(180)
				s:y(IsReverse(pn) and -6 or -2)
            end,
        };
            Def.ActorFrame{
                InitCommand=function(s) s:x(pn==PLAYER_1 and -63 or -63) end,
			--Difficulty Name
                Def.BitmapText{
                    Font="_commador extended 32px",
                    InitCommand=function(s) s:halign(1):zoomy(0.6):zoomx(0.76):playcommand("Set") end,
                    SetCommand=function(s)
                         local steps = GAMESTATE:GetCurrentSteps(pn)
                        if not steps then return end
                        local diff = steps:GetDifficulty()
                        local sDifficulty = ToEnumShortString( diff );
                        if diff then
                            s:settext(THEME:GetString("CustomDifficulty",sDifficulty))
                            :diffuse(CustomDifficultyToColor(diff))
                            if sDifficulty == 'Edit' then
                                s:maxwidth(126)
                            end
                            local meter = tonumber(((type(LevelConvertMeter)=="function") and LevelConvertMeter(GAMESTATE:GetCurrentSteps(pn), nil) or GAMESTATE:GetCurrentSteps(pn):GetMeter()))
                            local sDiffWidth = 0;
		                    local sMeterWidth = 0;

		                    if meter <= 0 then
		                    	sMeterWidth = 18;
		                    elseif meter <= 9 then
		                    	sMeterWidth = 18 ;
		                    elseif meter <= 99 then
		                    	sMeterWidth = 0;
		                    else
		                    	sMeterWidth = -18;
                            end;
                            if sDifficulty == 'Beginner' then
                                sDiffWidth = 80;
                            elseif sDifficulty == 'Easy' then
                                sDiffWidth = 48;
                            elseif sDifficulty == 'Medium' then
                                sDiffWidth = 84;
                            elseif sDifficulty == 'Hard' then
                                sDiffWidth = 60;
                            elseif sDifficulty == 'Challenge' then
                                sDiffWidth = 86;
                            else
                                sDiffWidth = 78;
                            end;
                            local totalWidth = sDiffWidth+sMeterWidth;
                            local additionXPos = totalWidth/2-42;
                            s:x(25+additionXPos)
							s:y(IsReverse(pn) and -6 or -1.5)
                        end
                    end
                };
				--Number
                Def.BitmapText{
                    Font="_impact 32px",
                    InitCommand=function(s) s:halign(0):zoomx(1):zoomx(0.9):zoomy(0.68) end,
                    SetCommand=function(s)
                        local meter = ((type(LevelConvertMeter)=="function") and LevelConvertMeter(GAMESTATE:GetCurrentSteps(pn), nil) or GAMESTATE:GetCurrentSteps(pn):GetMeter());
                        local diff = GAMESTATE:GetCurrentSteps(pn):GetDifficulty()
                        if GAMESTATE:IsCourseMode() then
                            diff = GAMESTATE:GetCurrentTrail(pn):GetTrailEntry(GAMESTATE:GetCourseSongIndex()):GetSteps():GetDifficulty();
                            local ce = GAMESTATE:GetCurrentTrail(pn):GetTrailEntry(GAMESTATE:GetCourseSongIndex()); meter = ((type(LevelConvertMeter)=="function") and LevelConvertMeter(ce:GetSteps(), ce:GetSong()) or ce:GetSteps():GetMeter());
                        end
                        local sDifficulty = ToEnumShortString(diff)

                        local sDiffWidth = 0;
				        local sMeterWidth = 0;
	
				        if meter <= 0 then
				        	sMeterWidth = 18;
				        elseif meter <= 9 then
				        	sMeterWidth = 18 ;
				        elseif meter <= 99 then
				        	sMeterWidth = 0;
				        else
				        	sMeterWidth = -18;
				        end;

				        if sDifficulty == 'Beginner' then
				        	sDiffWidth = 85;
				        elseif sDifficulty == 'Easy' then
				        	sDiffWidth = 52;
				        elseif sDifficulty == 'Medium' then
				        	sDiffWidth = 84;
				        elseif sDifficulty == 'Hard' then
				        	sDiffWidth = 62;
				        elseif sDifficulty == 'Challenge' then
				        	sDiffWidth = 86;
				        else
				        	sDiffWidth = 80;
				        end;

				        local totalWidth = sDiffWidth+sMeterWidth;
                        local additionXPos = totalWidth/2-42;
                        s:settext(meter):x(29+additionXPos)
						s:y(IsReverse(pn) and -7 or -2)
                    end,
                };
            };
            
        };
		Def.ActorFrame{
			InitCommand=function(s) s:y(yval+2.4) end,
			Def.Sprite{
				Texture=Model().."score",
			};
			LoadActor("score_counter",pn);
		};
		Def.Sprite{
			Texture=THEME:GetPathG("","_shared/EX"),
			InitCommand=function(s) s:xy(pn==PLAYER_1 and -83 or -83,_screen.cy+203):visible(IsEXScore()) end,
		};
		LoadActor("BPMDisplay")..{ 
			InitCommand=function(s) s:x(pn==PLAYER_1 and (IsReverse(pn) and 147 or 124) or (IsReverse(pn) and 102 or 124)):y(IsReverse(pn) and SCREEN_TOP-150 or (yval-32)):diffusealpha(ShowBPMDisplay() and 1 or 0) end,
		};
    };
end

return t;
