local pn = ...
local pnStr = ToEnumShortString(pn)

local function OwnFlare()
	if type(FlareModeForPlayer) == "function" then return FlareModeForPlayer(pn) end
	return FlareMode
end

-- =============================================================
-- 調整値(実機の体感で追い込む前提のため、数値は本文に散らさない)
-- =============================================================

-- ゲージバーの描画サイズ。全レイヤー共通。ここから外へは出ない。
local BAR_W, BAR_H = 296, 20

-- 流速(テクスチャ幅/秒)。dir() で P1/P2 の流れる向きを反転する。
local BASE_SPEED = 0.6   -- 通常ゲージ
local DAN_SPEED  = 0.6   -- 段位ゲージ

-- ---- フレアゲージ(従来方式:グレースケール画像をテーマ側で着色)----
local FLARE_DIR          = "ScreenGameplay decorations/lifeframe/flare/"
local FLARE_BASE_SPEED   = 0          -- ベースは流さない(従来どおり)
local FLARE_DANGER_COLOR = "#555555"  -- DANGER 時は下地と両overlayをダークグレーにする
local FLARE_EX_COLOR     = "#FFFFFF"  -- EX は彩色済み画像なので無着色

-- ---- フレアのオーバーレイ(炎のゆらめき)------------------------
-- アクターの形は BAR_W x BAR_H のまま一切動かさず、テクスチャ座標だけを
-- 動かす。どれだけ揺らしてもフレームの外へはみ出さない。
local GHOST_ENABLE = true   -- false = 従来どおりの単層スクロールに戻す
-- 2026-10-13: 白い噴流2層＋追従する影2層。調整値はFlareOverlayFrame内。
-- 通常／段位／バッテリーの描画とフレア配色は変更しない。
local GHOST_TINT = 0

-- =============================================================

-- LIFE4(バッテリー/oni)判定。true のとき下地を隠す等の分岐に使う(現行維持)。
local lifeTypeLogged = {}
local function LifeFrame(pn)
	-- The available API, not Lua's version, determines the gauge type.
	-- PlayerIsUsingModifier('battery') returns false on OutFox even for LIFE4.
	local ok, life = pcall(function()
		return GAMESTATE:GetPlayerState(pn):GetPlayerOptions('ModsLevel_Current'):LifeSetting()
	end)
	if ok and life ~= nil then
		local k = tostring(pn) .. ":" .. tostring(life)
		if not lifeTypeLogged[k] then
			lifeTypeLogged[k] = true
			Trace("[LifeFrameCompat] pn=" .. tostring(pn) .. " life=" .. tostring(life) .. " Lua=" .. tostring(_VERSION))
		end
		return life == 'LifeType_Battery'
	end
	return (GAMESTATE:PlayerIsUsingModifier(pn,'battery') or GAMESTATE:GetPlayMode() == 'PlayMode_Oni')
end

-- 段位コースか(表示分岐用)
local function IsDan() return (IsDanCourse and IsDanCourse()) and true or false end

local function dir(v) return (pn==PLAYER_2 and v or -v) end

-- DDR SELECTION: 版ごとにバー(とフレーム)を横にずらす(Scripts/07 DDRSelection.lua の DDRSELECTION_LIFE_DX。metrics の LifeP1X / LifeP2X も同じ値を足す)
local LIFE_DX = 0
if type(DDRSelectionLifeDX) == "function" then
	local ok, v = pcall(DDRSelectionLifeDX, pn)
	if ok and type(v) == "number" then LIFE_DX = v end
end
local function FrameX() return ((pn==PLAYER_1) and (_screen.cx-231) or (_screen.cx+229)) + LIFE_DX end
-- 縦も同じ(Scripts/07 DDRSelection.lua の DDRSELECTION_LIFE_DY。metrics の LifeP1Y / LifeP2Y も同じ値を足す)。
-- IMPORTANT: 画面に固定の絵(共有フレーム / 黒い帯 / ステージ名 / 電池)は `- FrameY()` で打ち消しているので動かない。
--   動くのはバーと、バーに付いている下地・DANGER の脈動だけ。
local LIFE_DY = 0
if type(DDRSelectionLifeDY) == "function" then
	local ok, v = pcall(DDRSelectionLifeDY, pn)
	if ok and type(v) == "number" then LIFE_DY = v end
end
local function FrameY() return SCREEN_TOP + 23 + LIFE_DY end

local BP = "ScreenGameplay decorations/lifeframe/stream/base/"  -- ベース層フォルダ
local SP = "ScreenGameplay decorations/lifeframe/stream/"       -- オーバーレイ層フォルダ

-- =============================================================
-- DDR SELECTION の版スキン(→ docs/ddr-selection.md「段階 2b-2」)。
-- 素材: lifeframe/DDRSelection/<skin>/{under.png, over.png, normal (stretch).png, hot (stretch).png}
--   X2 = エンジン標準の LifeMeterBar under / over と StreamDisplay normal / hot をそのまま複製したもの。
-- フレア / 段位のときは版スキンを使わない(フレアは A3 固有の見せ方なので従来どおり)。
-- バーの位置と大きさ(BAR_W x BAR_H。エンジンの Z マスクの位置)は変えない。フレーム画像だけ版のものに
-- 差し替え、その「窓」がバーの中心に来るよう SKIN_DIM の実測値でずらす。
-- =============================================================
local SKIN_DIR = nil
-- 段階 8(2026-09-17): dangerColor = DANGER でバーを着色する版(原典に DANGER の絵が無い SuperNOVA2 だけ。X2 / 2014 / Extreme の原典はバーを染めない)
--   dangerPulse = 原典 LifeMeterBar danger.lua(赤い Quad の diffuseshift、拍に同期)をバーの下に敷く。減った部分から透ける
--   batteryOver = LIFE4 / RISKY のときのフレーム画像(Extreme の ONI 用フレーム = 残ライフの窓がある)。無い版は over のまま
local SKIN_DIM = {
	-- winCX/winCY: over.png の透明な窓の中心(画像 px。左上原点)。imgW/imgH: over.png の実寸。
	-- 2026-09-16 実測: over 546x54 の窓は x 69..500 / y 14..36 → 中心 (284.5, 25)
	-- IMPORTANT: 一度 Tools_x2hud.py でビーズ状のバーと台形フレームを生成して差し替えたが、**「前の方がよかった」でユーザーが元テーマの画像に戻した**(2026-09-16)。
	--   生成版に戻すときは underSameAsOver = true(under を over と同じ位置に置く分岐)を使う。
	-- X2(DDR-X2-Inori-master 原典。1280x720): LifeFrame normal 16_9(536x40)は cx∓372、バーは cx∓240 → フレーム中心はバー中心の 132 x 0.667 = 88px 外側(frameDX)。
	--   under = LifeMeterBar under/back(460x28)をバーに伸ばす。DANGER の文字(danger 2x1)はバー中心の +26.5 x 0.667 ≒ +18px。HOT は 0.25 灰の点滅(hotFlicker)
	-- IMPORTANT(2026-09-22 ユーザー指摘「フレームからずれている」): 上の frameDX -88 は写し間違いで、バーが窓より約 80px 右にあった。
	--   over.png の窓は x 51..508 / y 8..30(26 穴、18px 間隔)= 窓の中心は画像中心から (+11.5, -1)。
	--   frameDX = -(11.5 x 0.667)、frameDY = +0.67 で窓の中心 = バーの中心。枠は画面の左端のまま(DDRSELECTION_LIFE_DX を -1.33 に)。
	--   barW = 26 穴 x 12.0(ピルの間隔 DDRSELECTION_PILL_SPACING.X2 と同じ)。DANGER の文字は画面上の位置を保つため dx 18 → 98
	-- 2026-09-22(2 回目): LIFE4 / RISKY は本家のスクリーンショット(検証/SELECTION/X2)から作った 4 区画の電池(batteryOver + x2cells。
	--   素材は Tools_x2battery.py)。DANGER は本家どおり斜めの「DANGER!!」(中が黒・縁取りが赤 → 橙)が 1.2 倍へ拡大して戻るのを繰り返す
	--   (dangerSheet.pulse。位置は本家の実測 = 電池の内側寄り、窓の中心から 81px)
	X2 = { imgW = 536, imgH = 40, frameDX = -11.5 * 0.667, frameDY = 0.67, barW = 26 * 12.0, zoom = 0.667, dangerPulse = true, underStretch = true,
	       batteryOver = "battery over", x2cells = true,
	       dangerSheet = { file = "danger pulse", dx = 81, dy = -2, zoom = 1 / 2.5 * 0.85,   -- 0.85 倍(2026-09-22 3 回目)
	                       pulse = { rot = -7, scale = 1.2, sec = 0.5, from = "#F0140A", to = "#FF9A0A" } },
	       hotFlicker = { a = 0.25 } },
	-- SuperNOVA2(2026-09-17 段階 4b): over.png は**全幅の共有フレーム**(原典 ScreenGameplay life frame 640x38 を 1280x63 に。zoomy 1.1 込み)で
	-- 1 枚だけ画面中央に置く(sharedOver。P2 で鏡像にしない)。under は原典 LifeMeterBar frame(296x10)をバーの大きさに伸ばす(underStretch)。
	-- 原典の位置: フレーム (320, 26) / バー P1 (148, 26)。こちらはバーの位置(cx-239, 23)を変えないのでフレームの y を 26 に合わせるだけ
	-- cropSingle: 1 人プレイのとき相手側を切る割合(2026-09-17 ユーザー指摘「SINGLE なのに 2P 側が見える」)。
	-- stageImage: STAGE の文字の下に出す小さいステージ名(StageFrame/DDRSelection/<skin>/<short>.png。lifeframe が draworder 99 で
	--   StageFrame(1)を覆うので、ここで描く)。位置は画面 px
	-- 2026-09-22(ユーザー指摘): バーが窓(over.png x 58..538 = 画面 38..359)より狭く、左右に背景が透けていた →
	--   barW = バーの絵の幅(窓 320 + 両端を不透明な枠の下に 6px ずつ)。位置は DDRSELECTION_LIFE_DX(+11)、
	--   エンジンのマスクの幅はピルの間隔と幅(DDRSELECTION_PILL_SPACING / _WIDTH)で広げる。
	--   halfFrame = 2 人のときは自分の半分だけ描く(Extreme と同じ。相手のバーがフレームの上に出ないように)。
	--   dangerSheet = ゲージ中央の「DANGER!」赤 / 緑の交互(danger 2x1.png。Tools_sn2danger.py で作る。テクスチャは画面の 2.5 倍)。
	--     位置はバーの中心から(窓の中心はバーの中心とほぼ同じ x、y は 2.3px 下)。delay = 交互の間隔(秒。2026-09-22 ユーザー指定 0.3)
	--     dx2 = P2 のずらし(P2 はバーを斜線に合わせて 2.6px 右へ寄せた分だけ窓の中心へ戻す)
	SuperNOVA2 = { imgW = 1280, imgH = 63, winCX = 296, winCY = 31.5, zoom = 0.667, dangerColor = "#FF3030", sharedOver = true, halfFrame = true, sharedY = SCREEN_TOP + 26, underStretch = true,
	               barW = 332, cropSingle = 0.42, singleOver = { P1 = "single p1", P2 = "single p2" }, stageImage = { x = 322 * 853 / 640, y = 34, zoomX = 853 / 640, zoomY = 1 },
	--     singleOver = 1 人プレイのときの枠(2026-09-23 ユーザー指定)。cropSingle で相手側を切ると端が途切れて見えたので、
	--       原典の 1P 用 ScreenGameplayNormal1 / 2P 用 ScreenGameplayNormal2 life frame を over.png と同じ手順
	--       (Lanczos で 1280x63)で作ったものを使う。あれば cropSingle より優先。VERSUS は従来どおり over の半分ずつ
	--     batteryFile = LIFE4 / RISKY のときの絵(黒い仕切りなし)。仕切りが電池の残 1 の右端(斜め)にちょうど重なり、
	--     直角に削れて見えた(2026-09-22 3 回目)
	               dangerSheet = { dx = 0, dx2 = -2.4, dy = 2.3, zoom = 1 / 2.5, delay = 0.3, batteryFile = "danger battery 2x1" } },
	-- Extreme(2026-09-17 段階 5): over = 原典 ScreenGameplay LifeFrame(854x116。854 幅 = 16:9)を 1280x174 に。全幅の共有フレーム。
	--   原典のバー P1 は x cx-172(= 254)だがこちらのバーは cx-239(= 187)で動かせない(エンジンのマスク)ので、フレームを 67px 左へずらす(sharedDX)。
	--   バーの絵は 48x32 の葉(ピル)を横に 6 回繰り返す(texRepeat)。STAGE の下に小さいステージ名(gp_stage 104x24)
	--   2026-09-17 実機: 67px ずらすと右端が足りず中央からずれて見える → フレームは画面中央(sharedDX 0)。バーと窓のずれは許容
	-- Extreme(DDR-EXTREME-JP-SM5-master 原典。854x480 ネイティブ): LifeFrame normal(854x58)を (cx, TOP+20) に全幅で 1 枚(sharedOver)。バーは cx∓180(LIFE_DX 59 で合わせる)。
	--   under = 黒 268x24 をバーに伸ばす。バーの絵は 48x32 の葉を横に繰り返す(texRepeat)。STAGE の下の小画像 gp_stage(104x24)は (cx, TOP+40)。
	--   topBand = 原典 underlay の黒い帯(854x58、TOP+20)。letterbox = 原典 underlay の frame.png(846x480)
	-- 2026-09-22: halfFrame = 全幅の共有フレームを**プレイヤーごとに自分の半分だけ**描く(2 人のとき)。
	--   旧: マスターだけが 1 枚描いていたので、あとから描かれる相手側のバーがフレームの上に出ていた(P2 の流動ゲージが最前面)。
	--   マスターのアクターは draworder 100(相手 99)= 中央の小さいステージ名は最後に描かれる。
	--   バーの位置はフレームのギザギザの窓(over.png x 123..378 / 475..730 = 画面 cx∓176)の中心に合わせた(LIFE_DX 63)。
	--   battery = LIFE4 / RISKY の本家の電池(EXT_BATTERY。素材は Tools_extbattery.py)。旧 batteryOver(原典 ONI 用フレーム)は廃止
	Extreme = { imgW = 854, imgH = 58, winCX = 427, winCY = 29, zoom = 853 / 854, dangerPulse = true, sharedOver = true, halfFrame = true, sharedY = SCREEN_TOP + 20, sharedDX = 0, underStretch = true,
	            texRepeat = 6, stageImage = { x = SCREEN_CENTER_X, y = 40, zoomX = 1, zoomY = 1 },
	            topBand = { y = SCREEN_TOP + 20, h = 58 }, battery = true },
	--   (letterbox = 原典 underlay の frame.png は 4:3 のピラーボックス(左右が黒)なので使わない。2026-09-17 実機で左右が隠れた)
	-- 2014: フレームは X2 のもの(2014 の元テーマにフレーム無し)。バーは 2014 の StreamDisplay normal / hot
	-- 2014(DDR-2014-Inori-master 原典。1280x720): LifeFrame normal 16_9(546x54)は cx∓367、バーは cx∓230 → フレーム中心はバー中心の 137 x 0.667 = 91px 外側。
	--   under = 原典の Quad(#444444 → #636363、444x30)を画像にしてバーに伸ばす。DANGER の文字は +16.5 x 0.667 ≒ +11px
	-- IMPORTANT(2026-09-23 ユーザー指摘「フレームからずれている」): 上の frameDX -91 / LIFE_DX 86 は X2 と同じ写し間違いで、
	--   バーが窓より約 86px 右にあった。over.png の穴は x 63..499(26 穴・17px 間隔)/ y 14..33 = 窓の中心は画像中心から (+8, -3.5)。
	--   frameDX = -(8 x 0.667)、frameDY = +(3.5 x 0.667) で窓の中心 = バーの中心。枠は画面の左端のまま(DDRSELECTION_LIFE_DX を 0 に)。
	--   barW = 26 穴 x 11.339(= ピルの間隔 DDRSELECTION_PILL_SPACING["2014"])。
	--   LIFE4 / RISKY は本家のスクリーンショット(検証/SELECTION/2014)から作った 4 区画の電池(batteryOver + x2cells + cellStyle "2014"。
	--   素材は Tools_2014battery.py)。DANGER は斜めの「DANGER!!」が赤 → 黄 → 緑と色を変えながら上下に揺れる(dangerWave)
	["2014"] = { imgW = 546, imgH = 54, frameDX = -8 * 0.667, frameDY = 3.5 * 0.667, barW = 26 * 17 * 0.667, zoom = 0.667, dangerPulse = true, underStretch = true,
	             batteryOver = "battery over", x2cells = true, cellStyle = "2014",
	             dangerWave = { file = "danger wave", dx = 107.5, dy = 5, zoom = 1 / 2.5 * 0.7,   -- 0.7 倍(2026-09-23 2 回目)
	                            rot = -9,
	                            amp = 7, bobSec = 1.6, hueSec = 1.2, hueFrom = 0, hueTo = 120, sat = 0.95, val = 0.92 },
	             hotFlicker = { a = 0.5 } },
}
local SKIN = nil
do
	local skin = (type(DDRSelectionSkin) == "function") and DDRSelectionSkin() or nil
	if skin and SKIN_DIM[skin] and not OwnFlare() and not IsDan() then
		local dir = "ScreenGameplay decorations/lifeframe/DDRSelection/" .. skin .. "/"
		local okAll = true
		for _, f in ipairs({ "under", "over", "normal (stretch)", "hot (stretch)" }) do
			local pth = ""
			pcall(function() pth = THEME:GetPathB("", dir .. f, true) end)
			if pth == "" then okAll = false end
		end
		if okAll then
			SKIN_DIR = dir
			SKIN = SKIN_DIM[skin]
			if SKIN.barW then BAR_W = SKIN.barW end   -- 版ごとのバーの幅(エンジンのマスクの幅は metrics のピルで合わせる)
			Trace("[DDRSelection] ゲージ skin=" .. skin)
		else
			Trace("[DDRSelection] ゲージの素材が揃っていないので従来のまま skin=" .. tostring(skin))
		end
	end
end

-- 2 人とも参加していて、共有フレームを半分ずつ描く版か
local function HalfFrame()
	return SKIN ~= nil and SKIN.halfFrame == true and GAMESTATE:GetNumPlayersEnabled() >= 2
end
local IS_MASTER = (pn == GAMESTATE:GetMasterPlayerNumber())

-- =============================================================
-- EXTREME の LIFE4 / RISKY(2026-09-22。本家 DDR SELECTION の画面 検証/SELECTION/extlife.png / extlifelost.png を模したもの)。
-- 素材は Tools_extbattery.py(2P の向き。1P は左右反転):
--   battery patch.png … over.png と同じ 854x58。自分の側のギザギザの窓を黒く覆う
--   battery frame.png … 白い枠 + 端子 + 黒。区画(4 つの斜めの枠)だけ透明 = 下の流れる緑が見える
--   battery green (stretch).png … 流れる緑 / battery off 1x4 … 消灯 / battery red 1x4 … 赤
-- 動き: 失った区画は短いフェード(BAT_EXT_FADE)で赤くなり BAT_EXT_LOST_SEC 秒保って、短いフェードで消灯。
--   LIFE4 の残 1 は最後の区画が**赤だけ**点滅(緑は見せない。消灯と赤の交互)。
--   RISKY(総ライフ 1)は**最後の区画 1 本だけ**赤で点灯(点滅なし。2026-09-22 ユーザー指定)
-- =============================================================
local EXT_BATTERY = {
	k = 853 / 1920,              -- 素材は本家の 1920 基準の大きさ
	x = 213.7,                   -- 箱の中心(画面中央からの距離。本家の実測 1920 基準 x 1441)
	y = SCREEN_TOP + 16,         -- 〃 縦(フレームのギザギザの窓の中心)
	greenDX = 3.5, greenDY = 0.45, greenW = 641, greenH = 33,   -- 緑の帯(素材の px。箱の中心から)
	greenTexW = 240,             -- 緑のテクスチャの幅(素材の px)
	greenSpeed = 0.2,            -- 緑の流れる速さ(テクスチャ幅/秒)
	blinkPeriod = 0.5,           -- 残 1 の赤の点滅の周期(秒)
	blinkLow = 0,                -- 〃 暗いときの赤の不透明度(0 = 消灯。下は消灯の絵なので緑は見えない)
}
local BAT_EXT_LOST_SEC = 0.3
local BAT_EXT_FADE     = 0.08   -- 赤くなる / 赤から消灯するときのフェード(秒)

-- =============================================================
-- 1st(IR)のゲージ: エンジンのマスクを使わず、原典(DDR1st/BGAnimations/_lifebar/default.lua)と同じ
-- 「下地 + 41 個のピル」を LifeChanged で点灯 / 消灯する(2026-09-17。段階 3b)。
-- 素材: lifeframe/DDRSelection/1st/under.png(250x38)/ pills 42x1.png(252x28、1 コマ 6px)。
-- 原典は 640x480 なので x だけ 1.333 倍(zoomx)。フレア / 段位 / LIFE4 のときは従来どおり(この分岐に入らない)。
-- =============================================================
local PILL_SKIN = {
	-- 2026-09-17 実機: ステップゾーンと重なる → 原典(under TOP+28 / ピル TOP+48)より 22px 上へ
	["1st"] = { count = 41, sx = 853 / 640, underX = -175, underY = SCREEN_TOP + 6, pillX0 = -305, pillStep = 6, pillY = SCREEN_TOP + 26 },
}
do
	local skin = (type(DDRSelectionSkin) == "function") and DDRSelectionSkin() or nil
	local P = skin and PILL_SKIN[skin]
	if P and not OwnFlare() and not IsDan() and not LifeFrame(pn) then
		local dir = "ScreenGameplay decorations/lifeframe/DDRSelection/" .. skin .. "/"
		local under, pills = "", ""
		pcall(function() under = THEME:GetPathB("", dir .. "under", true) end)
		pcall(function() pills = THEME:GetPathB("", dir .. "pills", true) end)
		if under ~= "" and pills ~= "" then
			Trace("[DDRSelection] ゲージ(ピル方式) skin=" .. skin)
			local p1 = (pn == PLAYER_1)
			local t = Def.ActorFrame{
				Name="LifeFrame",
				InitCommand=function(s) s:x(SCREEN_CENTER_X):draworder(99) end,
				Def.Sprite{
					Texture=under,
					InitCommand=function(s)
						s:valign(0):y(P.underY):x((p1 and P.underX or -P.underX) * P.sx):zoomx(p1 and P.sx or -P.sx)
					end,
				};
			}
			for i = 1, P.count do
				t[#t+1] = Def.Sprite{
					Texture=pills,
					InitCommand=function(s)
						local off = (P.pillX0 + P.pillStep * i) * P.sx
						s:y(P.pillY):x(p1 and off or -off):zoomx(P.sx):pause():setstate(i - 1)
					end,
					LifeChangedMessageCommand=function(s, param)
						if param.Player ~= pn or not param.LifeMeter then return end
						local life = param.LifeMeter:GetLife() or 0
						s:visible(math.floor(life * P.count + 0.5) >= i)
					end,
				}
			end
			return t
		else
			Trace("[DDRSelection] ゲージ(ピル方式)の素材が揃っていないので従来のまま skin=" .. tostring(skin))
		end
	end
end

-- =============================================================
-- 1st(IR)の LIFE4 / RISKY: 版の電池ゲージ(2026-09-21)。
-- 素材は Tools_1stbattery.py が 検証/SELECTION の 3 枚から作る。
--   battery lives 1x5 … 残ライフ 0,1,2,3,4(消えた区画はグレーのバーが残る)
--   battery lost 1x4  … 区画 1..4 を失う瞬間(その区画の下のほうが赤。BAT_LOST_SEC 秒だけ)
-- 位置と大きさは**通常ゲージ(ピル方式)の枠とぴったり同じ**にしてある。
-- IMPORTANT: 絵はここで描く(この画面は SCREEN_CENTER_X 基準で置けるので楽)。
--   Graphics/LifeMeterBattery lives.lua は STYLE "1st" で**空**を返し、音だけ鳴らす。
-- IMPORTANT: **`visible` は待ち行列に積まれない**(→ CLAUDE.md)。赤の 0.3 秒は `diffusealpha` で出し入れする。
-- =============================================================
local BAT_SKIN = {
	["1st"] = { x = -175, y = SCREEN_TOP + 6, w = 250, h = 38, sx = 853 / 640, total = 4 },
}
local BAT_LOST_SEC = 0.3    -- 失った区画を赤いまま出しておく秒数(2026-09-21 ユーザー指定)
do
	local skin = (type(DDRSelectionSkin) == "function") and DDRSelectionSkin() or nil
	local B = skin and BAT_SKIN[skin]
	if B and not OwnFlare() and not IsDan() and LifeFrame(pn) then
		local d = "ScreenGameplay decorations/lifeframe/DDRSelection/" .. skin .. "/"
		local sLives, sLost = "", ""
		pcall(function() sLives = THEME:GetPathB("", d .. "battery lives 1x5", true) end)
		pcall(function() sLost  = THEME:GetPathB("", d .. "battery lost 1x4", true) end)
		if sLives ~= "" and sLost ~= "" then
			Trace("[DDRSelection] バッテリー(版の絵) skin=" .. skin)
			local p1 = (pn == PLAYER_1)
			local function LivesNow()
				local n = nil
				pcall(function()
					local sc = SCREENMAN:GetTopScreen()
					local lm = sc and sc:GetLifeMeter(pn)
					if lm and lm.GetLivesLeft then n = lm:GetLivesLeft() end
				end)
				return n
			end
			local function Place(s)
				s:pause():halign(0.5):valign(0)
				s:x((p1 and B.x or -B.x) * B.sx):y(B.y)
				s:zoomto((p1 and 1 or -1) * B.w * B.sx, B.h)
			end
			return Def.ActorFrame{
				Name="LifeFrame",
				InitCommand=function(s) s:x(SCREEN_CENTER_X):draworder(99) end,
				LifeChangedMessageCommand=function(s, param)
					if not param or param.Player ~= pn or param.LivesLeft == nil then return end
					local n = math.min(math.max(param.LivesLeft, 0), B.total)
					local lv, lo = s:GetChild("BatLives"), s:GetChild("BatLost")
					if param.LostLife and lo then
						-- 失ったのは「残り n 個の 1 つ上」の区画(左から数えて total - n 番目)
						local idx = math.min(math.max((B.total - 1) - n, 0), B.total - 1)
						lo:stoptweening():setstate(idx):diffusealpha(1):sleep(BAT_LOST_SEC):diffusealpha(0)
						if lv then lv:stoptweening():diffusealpha(0):sleep(BAT_LOST_SEC):diffusealpha(1) end
					end
					if lv then lv:setstate(n) end
				end,
				Def.Sprite{
					Name="BatLives", Texture=sLives,
					InitCommand=function(s) Place(s) s:setstate(B.total) end,
					BeginCommand=function(s) s:playcommand("Set") end,
					CurrentSongChangedMessageCommand=function(s) s:sleep(0.05):queuecommand("Set") end,
					SetCommand=function(s)
						s:stoptweening():diffusealpha(1)
						s:setstate(math.min(math.max(LivesNow() or B.total, 0), B.total))
					end,
				};
				Def.Sprite{
					Name="BatLost", Texture=sLost,
					InitCommand=function(s) Place(s) s:setstate(0):diffusealpha(0) end,
					CurrentSongChangedMessageCommand=function(s) s:stoptweening():diffusealpha(0) end,
				};
			}
		else
			Trace("[DDRSelection] バッテリーの絵が揃っていないので従来のまま skin=" .. tostring(skin))
		end
	end
end

-- =============================================================
-- ベース層(下地の上・オーバーレイの下)のテクスチャと色。
-- state は "normal" / "hot" / "danger"。
--   フレア  : flare_gray を FLARE_COLORS で着色(EX のみ彩色済み画像)
--   段位    : grade
--   通常    : normal(HOT のみ full)
--   DANGER  : フレア=グレー / それ以外=danger_base
-- =============================================================
-- FLOATING FLARE(段階 3。2026-10-07): 今のレベルで着色し、グレーは I のときだけ。
-- 戻り値: 色に使うレベル, FLOATING か。全滅したら "1"(グレー)。
local function CurFlare()
	local st = (type(FLOATING_STATE) == "table") and FLOATING_STATE[pn] or nil
	if st and type(IsFloatingPlayer) == "function" and IsFloatingPlayer(pn) then
		return st.level or "1", true
	end
	return OwnFlare(), false
end

local function BaseSkin(state)
	local lv, floating = CurFlare()
	if lv then
		if state == "danger" and (not floating or lv == "1") then
			return FLARE_DIR.."flare_gray", color(FLARE_DANGER_COLOR)
		end
		if lv == "EX" then
			return FLARE_DIR.."ex", color(FLARE_EX_COLOR)
		end
		local c = type(GetFlareGaugeColor) == "function" and GetFlareGaugeColor(lv)
			or (FLARE_COLORS and FLARE_COLORS[lv])
		return FLARE_DIR.."flare_gray", (c and color(c) or color("#FFFFFF"))
	end
	local white = color("#FFFFFF")
	if SKIN_DIR then
		-- 版スキン: normal / hot の 2 枚。DANGER は normal を赤く着色(X2 に DANGER 専用のバー画像は無い)
		if state == "danger" then return SKIN_DIR.."normal (stretch)", (SKIN.dangerColor and color(SKIN.dangerColor) or white) end
		if state == "hot"    then return SKIN_DIR.."hot (stretch)", white end
		return SKIN_DIR.."normal (stretch)", white
	end
	if state == "danger" then return BP.."danger_base (stretch)", white end
	if IsDan()             then return BP.."grade (stretch)",     white end
	if state == "hot"      then return BP.."full (stretch)",      white end
	return BP.."normal (stretch)", white
end

local function BaseSpeed()
	if OwnFlare() then return FLARE_BASE_SPEED end
	if IsDan()   then return dir(DAN_SPEED) end
	return dir(BASE_SPEED)
end

-- オーバーレイ層(非フレア専用)。テクスチャ・アルファ・流速を返す。
local function OverlaySkin(state)
	if state == "danger" then
		return SP.."danger_base (stretch)", 0.5, (IsDan() and dir(DAN_SPEED*4) or dir(4))
	end
	local speed = IsDan() and dir(DAN_SPEED) or dir(BASE_SPEED)
	if IsDan()        then return SP.."grade (stretch)", 1, speed end
	if state == "hot" then return SP.."full (stretch)",  1, speed end
	return SP.."normal (stretch)", 1, speed
end

local function HealthToState(hs)
	if hs == "HealthState_Danger" or hs == "HealthState_Danger_NoComment" then return "danger" end
	if hs == "HealthState_Hot" then return "hot" end
	return "normal"
end

-- ベース層 / オーバーレイ層を状態ごとに 3 枚ずつ作る(→ 上の GAUGE_LAYER_PER_STATE)
local GAUGE_LAYER_PER_STATE = true
local GAUGE_STATES = { "normal", "hot", "danger" }
local function GaugeLayerSprite(kind, state, presetTexture)
	local function Setup(s, st)
		if kind == "base" then
			local tex, col = BaseSkin(st)
			tex = presetTexture or tex
			s:Load(THEME:GetPathB("", tex))
				:scaletoclipped(BAR_W, BAR_H)
				:MaskDest():ztestmode("ZTestMode_WriteOnFail"):customtexturerect(0,0,(SKIN and SKIN.texRepeat) or 1,1)
				:diffuse(col):texcoordvelocity(BaseSpeed(),0)
			-- 名前に (stretch) の無い画像(flare_gray 534x29)はエンジンが 2 の累乗(1024x32)の余白付きで読むので、
			-- 0..1 の範囲だと絵が左の約半分にしか乗らず、残りは透明 = 下地のグレーが見えていた(2026-09-27 本番。EX は (stretch) なので無事)。
			-- 絵の実寸の割合で範囲を切る。
			local t = s:GetTexture()
			if t and t.GetImageWidth and t.GetTextureWidth then
				local iw, tw = t:GetImageWidth(), t:GetTextureWidth()
				local ih, th = t:GetImageHeight(), t:GetTextureHeight()
				if iw > 0 and tw > 0 and ih > 0 and th > 0 and (iw < tw or ih < th) then
					s:customtexturerect(0, 0, iw / tw, ih / th)
				end
			end
		else
			local tex, a, speed = OverlaySkin(st)
			s:Load(THEME:GetPathB("", tex))
				:scaletoclipped(BAR_W, BAR_H)
				:MaskDest():ztestmode("ZTestMode_WriteOnFail"):customtexturerect(0,0,1,1)
				:diffusealpha(a):texcoordvelocity(speed,0)
		end
	end
	local function Enabled()
		if kind == "overlay" then return OwnFlare() == nil and SKIN_DIR == nil end
		return true
	end
	local currentState = "normal"
	local function Refresh(s)
		local selectedTexture = true
		if presetTexture then
			local tex, col = BaseSkin(state)
			selectedTexture = tex == presetTexture
			s:diffuse(col) -- No Load/resize/UV reset during level changes.
		end
		s:visible(Enabled() and selectedTexture and (state == nil or state == currentState))
	end
	return Def.Sprite{
		InitCommand=function(s) s:x(pn==PLAYER_1 and -8 or 10) end,
		OnCommand=function(s)
			Setup(s, state or "normal")
			Refresh(s)
		end,
		-- FLOATING: レベルが変わったら自分の状態のテクスチャと色を当て直す(表示 / 非表示は変えない)
		FloatingLevelChangedMessageCommand=function(s, param)
			if kind ~= "base" or param.Player ~= pn or state == nil then return end
			if presetTexture then Refresh(s) return end
			local vis = s:GetVisible()
			Setup(s, state)
			s:visible(vis)
		end,
		HealthStateChangedMessageCommand=function(s, param)
			if type(FloatingHealthParam) == "function" then param = FloatingHealthParam(param) end -- FLOATING: II 以上は DANGER を出さない
			if param.PlayerNumber ~= pn then return end
			if kind == "overlay" and OwnFlare() then return end
			local now = HealthToState(param.HealthState)
			currentState = now
			if state == nil then
				-- 従来: 1 枚を読み直す
				if kind == "base" then
					local tex, col = BaseSkin(now)
					s:Load(THEME:GetPathB("", tex)):diffuse(col):texcoordvelocity(BaseSpeed(),0)
				else
					local tex, a, speed = OverlaySkin(now)
					s:Load(THEME:GetPathB("", tex)):diffusealpha(a):texcoordvelocity(speed,0)
				end
				return
			end
			Refresh(s)
		end,
	}
end

-- =============================================================
-- フレア用オーバーレイ(ゴースト層)
-- =============================================================

-- 白→フレア色へ GHOST_TINT だけ寄せた色を返す(ゴーストの着色用)
-- 状態ごとの 3 枚をまとめた枠(GAUGE_LAYER_PER_STATE = false なら従来の 1 枚)
local function GaugeStateLayers(kind)
	if not GAUGE_LAYER_PER_STATE then
		return Def.ActorFrame{ GaugeLayerSprite(kind, nil) }
	end
	local f = Def.ActorFrame{}
	for _, st in ipairs(GAUGE_STATES) do
		if kind == "base" and OwnFlare() then
			-- Pin both textures even when starting in FLOATING EX. The state can use
			-- either texture later; switching only visibility/color preserves UVs.
			f[#f+1] = GaugeLayerSprite(kind, st, FLARE_DIR.."ex")
			f[#f+1] = GaugeLayerSprite(kind, st, FLARE_DIR.."flare_gray")
		else f[#f+1] = GaugeLayerSprite(kind, st) end
	end
	return f
end

local function GhostColor(baseCol)
	local k = GHOST_TINT
	return { 1+(baseCol[1]-1)*k, 1+(baseCol[2]-1)*k, 1+(baseCol[3]-1)*k, 1 }
end

-- ゴースト層の状態はこの関数の中だけに閉じる。
-- BGAnimation の定義がプレイヤー間・画面訪問間で使い回されても混ざらないよう、
-- ファイル外側の local には置かない(P1/P2 でスプライト参照が入れ替わるのを防ぐ)。
local function FlareOverlayFrame()
 local spr, shade = {}, {}
 local time, on = 0, false
 local last = "normal"
 -- Set false to restore the one-swelling-layer comparison, without asset edits.
 local BOTH_SWELL = false
 local FADE_MEAN, SHADOW_STRENGTH = 0.35, 0
 local FADE_FLOOR, FADE_SEGMENTS = 0.55, 64
 -- Keep motion intact; additive white core + color-tinted glow preserve chroma.
 local WHITE_LIGHT_GAIN, COLOR_LIGHT_GAIN = 1.00, 0.70
 local COLOR_GLOW_TINT, SHADOW_LIGHT_GAIN = 0.60, 0.40
 local schedules = {{ends={0}}, {ends={0}}}
 -- 白い芯の網目(頂点 FADE_SEGMENTS*4 個)。表は最初の Update で 1 回だけ作り、毎フレームは数値だけ書き換える
 local mesh, meshK, meshUpper, colA, uvX = nil, {}, {}, {}, {}
 local QUAD_CORNERS = {{0,true},{0,false},{1,false},{1,true}}
 local function fract(v) return v-math.floor(v) end
 local function clamp(v,a,b) return math.max(a,math.min(b,v)) end
 local function noise(t,seed)
  local n=math.floor(t)
  local u=t-n; u=u*u*(3-2*u)
  local function hash(x) return fract(math.sin(x*127.1+seed*311.7)*43758.5453) end
  return hash(n)*(1-u)+hash(n+1)*u
 end
 local function Fade(t,i)
  local ends=schedules[i].ends
  while ends[#ends]<=t do
   local cycle=#ends-1
   local seed=BOTH_SWELL and (i-1)*53.3 or 0
   local r=fract(math.sin((cycle+1)*127.1+19.7+seed)*43758.5453)
   ends[#ends+1]=ends[#ends]+FADE_MEAN*(.55+.9*r)
  end
  local lo,hi=1,#ends
  while hi-lo>1 do
   local mid=math.floor((lo+hi)/2)
   if ends[mid]<=t then lo=mid else hi=mid end
  end
  local phase=(t-ends[lo])/(ends[hi]-ends[lo])
  local rise=.5-.5*math.cos(phase*2*math.pi)
  return rise*rise*(3-2*rise), phase
 end
 local function Parameters(i)
  local offset=BOTH_SWELL and (i-1)*.41 or 0
  local t=time+offset
  local fade,fadePhase=1,0
  if i==1 or BOTH_SWELL then fade,fadePhase=Fade(t,i) end
  if not BOTH_SWELL and i==1 then return 1,0,1,fadePhase end
  local ph=t*1.5
  local period=(BOTH_SWELL and i==1) and 1.35 or 1.05
  local puff=ph/period
  local cycle=math.floor(puff)
  local u=puff-cycle
  local seed=BOTH_SWELL and (i-1)*37.9 or 0
  local r=fract(math.sin((cycle+1)*91.73+43.1+seed)*43758.5453)
  local h=.96-(.96-(.38+.22*r))*math.sin(math.pi*u)^2
  local sway=.07*(.6*math.sin(ph*10.4)+.4*math.sin(ph*17.1+.7))
   +.04*(noise(ph*4.2,57+(BOTH_SWELL and (i-1)*31 or 0))-.5)
  return h,clamp(sway,-(1-h)/2,(1-h)/2),.65*fade
 end
 local function Update(self,dt)
  if not on then return end
  time=time+dt
  for i=1,2 do
   local h,v,a,fadePhase=Parameters(i)
   local speed=i==1 and 1.845 or 1.23
   local u=dir(time*speed+(i==2 and .37 or 0))%1
   local left,right=u,u+1
   if pn==PLAYER_2 then left,right=1-left,1-right end
   local top,bottom=.5-h/2+v,.5+h/2+v
   if spr[i] then
    local lightGain=i==1 and WHITE_LIGHT_GAIN or COLOR_LIGHT_GAIN
    if i==1 then
     -- One textured mesh, not 64 independently drawn Sprites.
     -- 隣り合う四角形は縦線を共有するので、alpha と UV は縦線 FADE_SEGMENTS+1 本ぶんだけ計算する。
     if not mesh then
      mesh={}
      for j=0,FADE_SEGMENTS-1 do
       for _,c in ipairs(QUAD_CORNERS) do
        local k=j+c[1]
        local x=k/FADE_SEGMENTS
        mesh[#mesh+1]={{(x-.5)*BAR_W,c[2] and -BAR_H/2 or BAR_H/2,0},{1,1,1,1},{0,0}}
        meshK[#mesh]=k
        meshUpper[#mesh]=c[2]
       end
      end
     end
     local direction=pn==PLAYER_2 and -1 or 1
     for k=0,FADE_SEGMENTS do
      local x=k/FADE_SEGMENTS
      local wave=.5-.5*math.cos(2*math.pi*(x+direction*(fadePhase or 0)))
      local alpha=FADE_FLOOR+(1-FADE_FLOOR)*wave*wave*(3-2*wave)
      colA[k]=alpha*WHITE_LIGHT_GAIN
      uvX[k]=left+(right-left)*x
     end
     for n=1,#mesh do
      local vtx,k=mesh[n],meshK[n]
      vtx[2][4]=colA[k]
      vtx[3][1]=uvX[k]
      vtx[3][2]=meshUpper[n] and top or bottom
     end
     spr[i]:SetVertices(mesh)
     spr[i]:diffusealpha(1)
    else
     spr[i]:customtexturerect(left,top,right,bottom):diffusealpha(a*lightGain)
    end
   end
   if shade[i] then
    -- Gray multiply is equivalent to black-over with alpha*(1-80/255).
    -- Normal blend supports alpha fades, unlike legacy BlendMode_Modulate.
    local strength=(BOTH_SWELL or i==2) and SHADOW_STRENGTH or 0
    shade[i]:customtexturerect(left,top,right,bottom):diffusealpha(a*strength*(1-80/255)*SHADOW_LIGHT_GAIN)
   end
  end
 end
 local function Apply(state)
  on=(OwnFlare()~=nil) and GHOST_ENABLE
  local _,baseColor=BaseSkin(state)
  local glow={1+(baseColor[1]-1)*COLOR_GLOW_TINT,
   1+(baseColor[2]-1)*COLOR_GLOW_TINT,1+(baseColor[3]-1)*COLOR_GLOW_TINT,1}
  local core={1,1,1,1}
  if state=="danger" then
   -- FLOATING's higher levels are filtered before reaching this DANGER state.
   core=color(FLARE_DANGER_COLOR)
   glow={core[1],core[2],core[3],1}
  end
  for i=1,2 do
   if spr[i] then spr[i]:visible(OwnFlare()~=nil):diffuse(i==1 and core or glow):diffusealpha(0) end
   if shade[i] then shade[i]:visible(OwnFlare()~=nil):diffuse({0,0,0,1}):diffusealpha(0) end
  end
  if on then Update(nil,0) end
 end
 local f=Def.ActorFrame{
  InitCommand=function(s)
   s:x(pn==PLAYER_1 and -8 or 10)
   time=0
   if GHOST_ENABLE then s:SetUpdateFunction(Update) end
  end,
  HealthStateChangedMessageCommand=function(s,param)
   if type(FloatingHealthParam)=="function" then param=FloatingHealthParam(param) end
   if param.PlayerNumber~=pn then return end
   last=HealthToState(param.HealthState); Apply(last)
  end,
  FloatingLevelChangedMessageCommand=function(s,param)
   if param.Player~=pn then return end
   Apply(last)
  end,
 }
 -- No shadow actors are created for the approved shadow-free setup.
 f[#f+1]=Def.ActorMultiVertex{
  Name="FlareSpatialFade",
  InitCommand=function(s) spr[1]=s; s:visible(false) end,
  OnCommand=function(s)
   s:LoadTexture(THEME:GetPathB("",FLARE_DIR.."overlay.png"))
   s:SetDrawState{Mode="DrawMode_Quads"}
   s:MaskDest():ztestmode("ZTestMode_WriteOnFail"):texturewrapping(true)
    :blend("BlendMode_Add")
   Apply("normal")
  end,
 }
 f[#f+1]=Def.Sprite{
  Name="FlareSwellingGlow",
  Texture=THEME:GetPathB("",FLARE_DIR.."overlay.png"),
  InitCommand=function(s) spr[2]=s; s:visible(false) end,
  OnCommand=function(s)
   s:scaletoclipped(BAR_W,BAR_H):MaskDest():ztestmode("ZTestMode_WriteOnFail")
    :texturewrapping(true):customtexturerect(0,0,1,1):blend("BlendMode_Add")
   Apply("normal")
  end,
 }
 return f
end

-- =============================================================
-- X2 の電池(LIFE4 / RISKY)。2026-09-22。本家のスクリーンショット(検証/SELECTION/X2、2P 側)の実測:
--   満タン = 区画をまたいで虹色が流れる / 残り 2〜3 = 緑(内側が暗く外側が明るい)/ 残り 1(と RISKY)= 桃 → 紫紅 /
--   失った区画 = 赤く光る → 暗い赤紫 → 空(空の灰は battery over.png に焼き込み)。区画 1 = 内側 = 最初に消える。
-- 座標は over.png の画像 px(枠の Sprite と同じ位置・zoom・向きの ActorFrame の中)。Tools_x2battery.py の CELL_* と同じ値にすること
-- =============================================================
local X2_BATTERY = {
	cx = 279.5, pitch = 112.5, w = 98, h = 21, cy = 19,   -- 区画(画像 px)。画像の中心は (268, 20)
	hueStart = 295, hueStep = 75, hueSpeed = 120,          -- 虹: 内側の区画の内側の端の色相 / 1 区画ぶんの色相差 / 流れる速さ(度/秒)
	sat = 0.85, val = 0.97,
	greenIn = { 0, 135, 15 }, greenOut = { 0, 205, 45 },    -- 緑(内側 → 外側)
	pinkIn = { 253, 50, 95 }, pinkOut = { 255, 30, 200 },   -- 残り 1(内側 → 外側)
	lostRed = { 236, 12, 72 }, lostDim = { 150, 52, 78 },   -- 失った瞬間の赤 / そのあとの暗い赤紫
	lostRedSec = 0.3, lostDimIn = 0.4, lostDimHold = 0.8, lostOut = 0.3,
}
-- 2014 の電池(2026-09-23。本家のスクリーンショット 検証/SELECTION/2014、2P 側の実測):
--   満タン = 4 区画にまたがる静止のグラデーション(内側 緑 → 黄 → 橙 → 外側 桃。hueIn → hueOut)/
--   残り 2〜3 = 青緑 / 残り 1(と RISKY)= 橙赤 / 失った区画 = 橙赤に光って消える(空の灰は battery over.png に焼き込み)。
-- 座標は Tools_2014battery.py の CELL_* と同じ値にすること(型は縁の線を残すため 1px 小さい)
local BAT_2014 = {
	style = "2014",
	cx = 281.1, pitch = 112.6, w = 98, h = 24, cy = 24,
	hueIn = 130, hueOut = -35, sat = 1.0, val = 0.86,
	mid = { 0, 228, 160 }, low = { 255, 72, 14 },
	lostRed = { 218, 57, 14 }, lostRedSec = 0.3, lostOut = 0.25,
}
local CELL_STYLES = { ["2014"] = BAT_2014 }
local function X2Col(c, a) return color(string.format("%f,%f,%f,%f", c[1] / 255, c[2] / 255, c[3] / 255, a or 1)) end
local function X2Lerp(a, b, u) return { a[1] + (b[1] - a[1]) * u, a[2] + (b[2] - a[2]) * u, a[3] + (b[3] - a[3]) * u } end
local function X2Hue(h, S, V)
	h = (h % 360) / 60
	local i = math.floor(h); local f = h - i
	local p, q, t = V * (1 - S), V * (1 - S * f), V * (1 - S * (1 - f))
	local r, g, b
	if i == 0 then r, g, b = V, t, p elseif i == 1 then r, g, b = q, V, p elseif i == 2 then r, g, b = p, V, t
	elseif i == 3 then r, g, b = p, q, V elseif i == 4 then r, g, b = t, p, V else r, g, b = V, p, q end
	return color(string.format("%f,%f,%f,1", r, g, b))
end
local function X2BatteryFrame()
	if not (SKIN and SKIN.x2cells and SKIN_DIR and LifeFrame(pn)) then return Def.Actor{} end
	local pCell = ""
	pcall(function() pCell = THEME:GetPathB("", SKIN_DIR .. "battery cell", true) end)
	if pCell == "" then
		Trace("[DDRSelection] X2 の電池の素材(battery cell)が無いので出しません")
		return Def.Actor{}
	end
	local B = (SKIN.cellStyle and CELL_STYLES[SKIN.cellStyle]) or X2_BATTERY
	Trace("[DDRSelection] 区画の電池 style=" .. tostring(B.style or "X2") .. " pn=" .. tostring(pn))
	local fill, flash = {}, {}
	local mode, lit, clock = "none", 0, 0
	local function LifeMeter()
		local lm = nil
		pcall(function() local sc = SCREENMAN:GetTopScreen(); lm = sc and sc:GetLifeMeter(pn) end)
		return lm
	end
	local function Total()
		local n = nil
		pcall(function() local lm = LifeMeter(); if lm and lm.GetTotalLives then n = lm:GetTotalLives() end end)
		return n or 4
	end
	local function Lives()
		local n = nil
		pcall(function() local lm = LifeMeter(); if lm and lm.GetLivesLeft then n = lm:GetLivesLeft() end end)
		return n
	end
	-- 区画 k(0 = 外側 = 画像の左)の左右の端の色。画像の右 = 内側(P2 は枠ごと鏡像なので画面では左が内側になる)
	local function Paint()
		for k = 0, 3 do
			local s = fill[k]
			if s then
				if k >= lit or mode == "none" then
					s:diffusealpha(0)
				elseif B.style == "2014" then
					if mode == "rainbow" then
						-- 静止のグラデーション。k = 0 が外側(画像の左)
						local j = 3 - k
						local hIn  = B.hueIn + (B.hueOut - B.hueIn) * (j / 4)
						local hOut = B.hueIn + (B.hueOut - B.hueIn) * ((j + 1) / 4)
						s:diffuserightedge(X2Hue(hIn, B.sat, B.val)):diffuseleftedge(X2Hue(hOut, B.sat, B.val))
					else
						s:diffuse(X2Col(mode == "pink" and B.low or B.mid, 1))
					end
				elseif mode == "rainbow" then
					local j = 3 - k                         -- 内側から数えた番号
					local h = B.hueStart + clock * B.hueSpeed - B.hueStep * j
					s:diffuserightedge(X2Hue(h, B.sat, B.val)):diffuseleftedge(X2Hue(h - B.hueStep, B.sat, B.val))
				else
					local cin, cout = B.greenIn, B.greenOut
					if mode == "pink" then cin, cout = B.pinkIn, B.pinkOut end
					-- 点いている区画全体で外側(左)→ 内側(右)のグラデーション
					local uL, uR = k / lit, (k + 1) / lit
					s:diffuseleftedge(X2Col(X2Lerp(cout, cin, uL))):diffuserightedge(X2Col(X2Lerp(cout, cin, uR)))
				end
			end
		end
	end
	local function Refresh(n, total)
		n = math.min(math.max(0, n or 0), 4)
		lit = n
		if n <= 0 then mode = "none"
		elseif total <= 1 or n == 1 then mode = "pink"
		elseif n >= 4 then mode = "rainbow"
		else mode = "green" end
		Paint()
	end
	local function Flash(k)
		local s = flash[k]
		if not s then return end
		s:stoptweening():diffuse(X2Col(B.lostRed, 1)):sleep(B.lostRedSec)
		if B.lostDim then s:linear(B.lostDimIn):diffuse(X2Col(B.lostDim, 1)):sleep(B.lostDimHold) end
		s:linear(B.lostOut):diffusealpha(0)
	end
	local barX = (pn == PLAYER_1) and -8 or 10
	local f = Def.ActorFrame{
		InitCommand=function(s)
			s:x(pn == PLAYER_1 and (barX + SKIN.frameDX) or (barX - SKIN.frameDX)):y(SKIN.frameDY or 0)
			 :zoom(SKIN.zoom):rotationy(pn == PLAYER_2 and 180 or 0)
			-- 虹は毎フレーム塗り直す(虹のときだけ。他の状態は Refresh の 1 回で足りる)
			s:SetUpdateFunction(function(self, dt)
				clock = clock + (dt or 0)
				if mode == "rainbow" and B.style ~= "2014" then Paint() end
			end)
		end,
		BeginCommand=function(s) s:playcommand("BatSet") end,
		CurrentSongChangedMessageCommand=function(s) s:sleep(0.05):queuecommand("BatSet") end,
		BatSetCommand=function(s) Refresh(Lives() or Total(), Total()) end,
		LifeChangedMessageCommand=function(s, param)
			if not param or param.Player ~= pn or param.LivesLeft == nil then return end
			local n = math.max(0, param.LivesLeft)
			Refresh(n, Total())
			if param.LostLife and n <= 3 then Flash(n) end
		end,
	}
	for k = 0, 3 do
		local x = B.cx + (k - 1.5) * B.pitch - SKIN.imgW / 2
		f[#f+1] = Def.Sprite{ Texture=pCell, InitCommand=function(s) fill[k] = s; s:xy(x, B.cy - SKIN.imgH / 2):zoomto(B.w, B.h):diffusealpha(0) end }
	end
	for k = 0, 3 do
		local x = B.cx + (k - 1.5) * B.pitch - SKIN.imgW / 2
		f[#f+1] = Def.Sprite{ Texture=pCell, InitCommand=function(s) flash[k] = s; s:xy(x, B.cy - SKIN.imgH / 2):zoomto(B.w, B.h):diffusealpha(0) end }
	end
	return f
end

-- EXTREME の電池(LIFE4 / RISKY)。条件を満たさなければ空
local function ExtBatteryFrame()
	if not (SKIN and SKIN.battery and SKIN_DIR and LifeFrame(pn)) then return Def.Actor{} end
	local function Opt(name)
		local p = ""
		pcall(function() p = THEME:GetPathB("", SKIN_DIR .. name, true) end)
		return p
	end
	local pPatch, pFrame, pGreen, pOff, pRed = Opt("battery patch"), Opt("battery frame"), Opt("battery green (stretch)"), Opt("battery off"), Opt("battery red")
	if pPatch == "" or pFrame == "" or pGreen == "" or pOff == "" or pRed == "" then
		Trace("[DDRSelection] EXTREME の電池の素材が揃っていないので出しません")
		return Def.Actor{}
	end
	Trace("[DDRSelection] EXTREME の電池 pn=" .. tostring(pn))
	local B = EXT_BATTERY
	local p1 = (pn == PLAYER_1)
	local sgn = p1 and -1 or 1
	local off, red = {}, {}
	local function LifeMeter()
		local lm = nil
		pcall(function() local sc = SCREENMAN:GetTopScreen(); lm = sc and sc:GetLifeMeter(pn) end)
		return lm
	end
	local function Total()
		local n = nil
		pcall(function() local lm = LifeMeter(); if lm and lm.GetTotalLives then n = lm:GetTotalLives() end end)
		return n or 4
	end
	local function Lives()
		local n = nil
		pcall(function() local lm = LifeMeter(); if lm and lm.GetLivesLeft then n = lm:GetLivesLeft() end end)
		return n
	end
	-- 残ライフから 4 区画の状態を決める(区画 1 = 内側 = 最初に消える)。
	-- 総ライフに関わらず「残り n 本 = 外側から n 区画」。RISKY(総 1)は最後の区画だけが残る
	local function Refresh(n, total)
		n = math.min(math.max(0, n or 0), 4)
		for i = 1, 4 do
			local o, r = off[i], red[i]
			if o and r then
				local lit = (i > 4 - n)
				o:stoptweening():diffusealpha(lit and 0 or 1)
				r:stopeffect()
				if lit and total <= 1 then
					-- RISKY: 赤で点灯(点滅なし)
					r:stoptweening():diffusealpha(1)
				elseif lit and n == 1 then
					-- LIFE4 の残 1: 赤だけ点滅(下は消灯 = 緑を見せない)
					o:diffusealpha(1)
					r:stoptweening():diffusealpha(1):diffuseshift():effectperiod(B.blinkPeriod)
					 :effectcolor1(1, 1, 1, 1):effectcolor2(1, 1, 1, B.blinkLow)
				else
					r:stoptweening():diffusealpha(0)
				end
			end
		end
	end
	-- 失った区画: 緑 -> (フェード)赤 -> 保つ -> (フェード)消灯。
	-- 消灯の絵は赤が出きってから下に敷く(フェードの途中で緑が暗く見えないように)
	local function Flash(i)
		local o, r = off[i], red[i]
		if not r then return end
		if o then o:stoptweening():diffusealpha(0):sleep(BAT_EXT_FADE):diffusealpha(1) end
		r:stopeffect():stoptweening():diffusealpha(0):linear(BAT_EXT_FADE):diffusealpha(1)
		 :sleep(BAT_EXT_LOST_SEC):linear(BAT_EXT_FADE):diffusealpha(0)
	end
	local box = Def.ActorFrame{
		InitCommand=function(s)
			s:x(SCREEN_CENTER_X + sgn * B.x - FrameX()):y(B.y - FrameY()):zoomx(sgn * B.k):zoomy(B.k)
		end,
		BeginCommand=function(s) s:playcommand("BatSet") end,
		CurrentSongChangedMessageCommand=function(s) s:sleep(0.05):queuecommand("BatSet") end,
		BatSetCommand=function(s) Refresh(Lives() or Total(), Total()) end,
		LifeChangedMessageCommand=function(s, param)
			if not param or param.Player ~= pn or param.LivesLeft == nil then return end
			local total = Total()
			local n = math.max(0, param.LivesLeft)
			Refresh(n, total)
			if param.LostLife then
				Flash(math.min(math.max(4 - n, 1), 4))
			end
		end,
		-- 流れる緑(区画の形は上の枠の透明な部分で切り抜かれる)
		Def.Sprite{
			Texture=pGreen,
			InitCommand=function(s)
				s:xy(B.greenDX, B.greenDY):zoomto(B.greenW, B.greenH)
				 :customtexturerect(0, 0, B.greenW / B.greenTexW, 1):texcoordvelocity(B.greenSpeed, 0)
			end,
		},
		Def.Sprite{ Texture=pFrame },
	}
	for i = 1, 4 do
		box[#box+1] = Def.Sprite{ Texture=pOff, InitCommand=function(s) off[i] = s; s:animate(false):setstate(i - 1):diffusealpha(0) end }
	end
	for i = 1, 4 do
		box[#box+1] = Def.Sprite{ Texture=pRed, InitCommand=function(s) red[i] = s; s:animate(false):setstate(i - 1):diffusealpha(0) end }
	end
	return Def.ActorFrame{
		-- 自分の側のギザギザの窓を黒で覆う(over.png と同じ位置・大きさ。1P は鏡像)
		Def.Sprite{
			Texture=pPatch,
			InitCommand=function(s)
				s:x(SCREEN_CENTER_X - FrameX() + (SKIN.sharedDX or 0)):y(SKIN.sharedY - FrameY())
				 :zoomy(SKIN.zoom):zoomx(p1 and -SKIN.zoom or SKIN.zoom)
			end,
		},
		box,
	}
end

-- flare計算actor(LoadActor("flare"))の存在確認。
-- 画像移植で lifeframe\flare\ フォルダが欠けても、段位では未使用なので落とさない。
local hasFlareCalc = FILEMAN:DoesFileExist(
	THEME:GetCurrentThemeDirectory().."BGAnimations/ScreenGameplay decorations/lifeframe/flare/default.lua")

return Def.ActorFrame{
	InitCommand=function(s)
		-- 半分ずつ描く版は、マスターを最後に描く(中央のステージ名が相手側のフレームに隠れないように)
		s:xy(FrameX(),FrameY()):draworder((HalfFrame() and IS_MASTER) and 100 or 99)
	end,
	Name="LifeFrame",

	-- 一番下の下地(版スキンでは under.png。バーの中心に合わせて置く)
	Def.Sprite{
		Texture=THEME:GetPathB("", SKIN_DIR and (SKIN_DIR.."under") or (BP.."normal (stretch)")),
		InitCommand=function(s)
			if SKIN_DIR and SKIN.underSameAsOver then
				-- over.png と同じ大きさなので、同じずらし方で窓の中心をバーの中心へ
				local dx = (SKIN.winCX - SKIN.imgW / 2) * SKIN.zoom
				local dy = (SKIN.winCY - SKIN.imgH / 2) * SKIN.zoom
				local barX = (pn==PLAYER_1) and -8 or 10
				s:x(pn==PLAYER_1 and (barX - dx) or (barX + dx)):y(-dy):zoom(SKIN.zoom):rotationy(pn==PLAYER_2 and 180 or 0)
					:diffusealpha(LifeFrame(pn) and 0 or 1)
			elseif SKIN_DIR and SKIN.underStretch then
				s:x(pn==PLAYER_1 and -8 or 10):zoomto(BAR_W,BAR_H):diffusealpha(LifeFrame(pn) and 0 or 1)
			elseif SKIN_DIR then
				s:x(pn==PLAYER_1 and -8 or 10):zoom(SKIN.zoom):diffusealpha(LifeFrame(pn) and 0 or 1)
			else
				s:x(pn==PLAYER_1 and -7 or 9):zoomto(BAR_W,BAR_H):diffusealpha(LifeFrame(pn) and 0 or 1)
			end
		end,
	};

	-- 版の DANGER の赤い脈動(原典 LifeMeterBar danger.lua: 赤い Quad を diffuseshift、拍に同期)。
	-- ベース層(残りのバー)の下なので、減った部分から透けて見える。バーゲージのときだけ(バッテリーには無い)
	Def.Quad{
		Condition=(SKIN ~= nil and SKIN.dangerPulse == true),
		InitCommand=function(s)
			s:x(pn==PLAYER_1 and -8 or 10):zoomto(BAR_W, BAR_H):visible(false)
			 :diffuseshift():effectcolor1(1,0,0,0.8):effectcolor2(1,0,0,0):effectclock("music")
		end,
		HealthStateChangedMessageCommand=function(s, param)
			if type(FloatingHealthParam) == "function" then param = FloatingHealthParam(param) end -- FLOATING: II 以上は DANGER を出さない
			if param.PlayerNumber ~= pn or not (SKIN and SKIN.dangerPulse) or LifeFrame(pn) then return end
			s:visible(HealthToState(param.HealthState) == "danger")
		end,
	};

	-- ベース層(フレアは固定+着色、段/通常は流れる)
	-- 2026-09-27: 状態(normal / hot / danger)ごとに別のスプライトを置き、表示だけ切り替える。
	--   以前は 1 枚のスプライトに HealthStateChanged で Load し直していたため、満タン(HOT)になった瞬間に
	--   テクスチャの読み込みと流れ(texcoordvelocity)の位置のリセットが起き、一瞬かくついて見えた(全版共通)。
	--   GAUGE_LAYER_PER_STATE = false で従来(読み直し)に戻る。
	GaugeStateLayers("base");

	-- オーバーレイ層(非フレア。全種流れる。DANGER時は速く)
	GaugeStateLayers("overlay");

	-- フレア専用オーバーレイ(ゴースト層=炎のゆらめき)
	FlareOverlayFrame();

	-- DANGER時の点滅フラッシュ(非フレア=通常/段のみ。加算ブレンドで速く流す)
	Def.Sprite{
		InitCommand=function(s) s:x(pn==PLAYER_1 and -8 or 10) end,
		OnCommand=function(s) s:scaletoclipped(BAR_W, BAR_H)
			:MaskDest():ztestmode("ZTestMode_WriteOnFail"):customtexturerect(0,0,1,1)
			:Load(THEME:GetPathB("", SP.."danger_flash (stretch)"))
			:blend('BlendMode_Add'):diffusealpha(0.6):texcoordvelocity(4,0):visible(false)
		end,
		-- 通常/段位共通。フレアは除外。
		HealthStateChangedMessageCommand=function(self, param)
			if type(FloatingHealthParam) == "function" then param = FloatingHealthParam(param) end -- FLOATING: II 以上は DANGER を出さない
			if param.PlayerNumber ~= pn or OwnFlare() or SKIN_DIR then return end
			self:visible(HealthToState(param.HealthState) == "danger")
		end,
	};

	-- 適正レベル測定(Steps to the Star): ゲージの白黒のゆっくりした点滅(Legacy から移植。加算合成、周期 LCYL_PULSE_PERIOD)
	Def.Quad{
		Condition=(type(LCYLActive) == "function" and LCYLActive()),
		InitCommand=function(s)
			s:x(pn==PLAYER_1 and -8 or 10):zoomto(BAR_W, BAR_H):blend('BlendMode_Add')
			 :diffuseshift():effectcolor1(color("#000000")):effectcolor2(color("#FFFFFF")):effectperiod(5)
		end,
	};

	-- フレーム画像(現行維持)
	Def.Sprite{
		Name="LifeFrame"..pn,
		InitCommand=function(s)
			if SKIN_DIR and SKIN.sharedOver then
				-- 全幅の共有フレーム: マスタープレイヤーの分だけ 1 枚、画面中央に(鏡像にしない)。
				-- halfFrame の版で 2 人のときは、それぞれが自分の半分だけ描く(自分のバーの上に自分のフレームが来る)
				if HalfFrame() then
					if pn == PLAYER_1 then s:cropright(0.5) else s:cropleft(0.5) end
				elseif pn ~= GAMESTATE:GetMasterPlayerNumber() then s:visible(false) return end
				local frameX = FrameX()
				s:x(SCREEN_CENTER_X - frameX + (SKIN.sharedDX or 0)):y(SKIN.sharedY - FrameY()):zoom(SKIN.zoom)
				if SKIN.singleOver and GAMESTATE:GetNumPlayersEnabled() == 1 then
					-- 1 人用の枠を BeginCommand で読む(切らない)
				elseif SKIN.cropSingle and GAMESTATE:GetNumPlayersEnabled() == 1 then
					if pn == PLAYER_1 then s:cropright(SKIN.cropSingle) else s:cropleft(SKIN.cropSingle) end
				end
			elseif SKIN_DIR and SKIN.frameDX then
				-- 原典の配置そのまま: フレーム中心 = バー中心 + frameDX(P1。P2 は鏡像)
				local barX = (pn==PLAYER_1) and -8 or 10
				s:x(pn==PLAYER_1 and (barX + SKIN.frameDX) or (barX - SKIN.frameDX)):y(SKIN.frameDY or 0):zoom(SKIN.zoom):rotationy(pn==PLAYER_2 and 180 or 0)
			elseif SKIN_DIR then
				-- 版のフレーム: 透明な窓の中心がバーの中心(x = -8 / +10, y = 0)に来るようにずらす
				local dx = (SKIN.winCX - SKIN.imgW / 2) * SKIN.zoom
				local dy = (SKIN.winCY - SKIN.imgH / 2) * SKIN.zoom
				local barX = (pn==PLAYER_1) and -8 or 10
				s:x(pn==PLAYER_1 and (barX - dx) or (barX + dx)):y(-dy):zoom(SKIN.zoom):rotationy(pn==PLAYER_2 and 180 or 0)
			else
				s:x(pn==PLAYER_1 and -3.97 or 6):zoom(0.667):rotationy(pn==PLAYER_2 and 180 or 0):y(-0.5)
			end
		end,
		BeginCommand=function(self)
			if SKIN_DIR then
				-- LIFE4 / RISKY で版が専用フレームを持つならそれ(Extreme の ONI 用)。無ければ通常の over
				local file = (LifeFrame(pn) and SKIN.batteryOver) or "over"
				if file == "over" and SKIN.singleOver and GAMESTATE:GetNumPlayersEnabled() == 1 then
					local one = SKIN.singleOver[ToEnumShortString(pn)]
					local pth = ""
					if one then pcall(function() pth = THEME:GetPathB("", SKIN_DIR..one, true) end) end
					if pth ~= "" then file = one end
				end
				self:Load(THEME:GetPathB("", SKIN_DIR..file))
			elseif LifeFrame(pn) then
				self:Load(THEME:GetPathB("ScreenGameplay","decorations/lifeframe/"..Model().."life"))
			else
				self:Load(THEME:GetPathB("ScreenGameplay","decorations/lifeframe/"..Model().."normal"))
			end
		end
	};

	-- X2 の LIFE4 / RISKY(本家の 4 区画の電池)。枠(battery over)の上、DANGER の文字の下に描く
	X2BatteryFrame();
	-- 版の DANGER の文字(X2 / 2014 の danger 2x1: コマ 0/1 を交互に。DANGER の間だけ)
	Def.Sprite{
		Condition=(SKIN ~= nil and SKIN.dangerSheet ~= nil),
		InitCommand=function(s)
			if not (SKIN and SKIN.dangerSheet) then return end
			local p = ""
			local file = (LifeFrame(pn) and SKIN.dangerSheet.batteryFile) or SKIN.dangerSheet.file or "danger 2x1"
			pcall(function() p = THEME:GetPathB("", SKIN_DIR .. file, true) end)
			if p == "" then s:visible(false) return end
			local D = SKIN.dangerSheet
			local barX = (pn==PLAYER_1) and -8 or 10
			s:Load(p):x(barX + (pn==PLAYER_1 and D.dx or (D.dx2 or -D.dx))):y(D.dy):zoom(D.zoom):visible(false)
			if D.pulse then s:rotationz(D.pulse.rot or 0) else s:SetAllStateDelays(D.delay or 0.1) end
		end,
		HealthStateChangedMessageCommand=function(s, param)
			if type(FloatingHealthParam) == "function" then param = FloatingHealthParam(param) end -- FLOATING: II 以上は DANGER を出さない
			if param.PlayerNumber ~= pn or not (SKIN and SKIN.dangerSheet) then return end
			local on = (param.HealthState == "HealthState_Danger")
			local P = SKIN.dangerSheet.pulse
			if P then
				-- 拡大(色も赤 → 橙)して戻す、を繰り返す。既に出ているときは繰り返しを積み直さない
				if on and not s:GetVisible() then s:visible(true):playcommand("DangerPulse")
				elseif not on then s:stoptweening():visible(false) end
				return
			end
			s:visible(on)
		end,
		DangerPulseCommand=function(s)
			local D = SKIN and SKIN.dangerSheet
			local P = D and D.pulse
			if not P or not s:GetVisible() then return end
			s:stoptweening():zoom(D.zoom):diffuse(color(P.from))
			 :linear(P.sec):zoom(D.zoom * P.scale):diffuse(color(P.to))
			 :queuecommand("DangerPulse")
		end,
	};
	-- 2014 の DANGER(2026-09-23 ユーザー指定): 斜めの「DANGER!!」が赤 → 黄 → 緑とグラデーションのように色を変えながら
	-- ゆらゆらと上下に動く。SetUpdateFunction は ActorFrame のメソッドなので枠で包む。DANGER の間だけ(バー / 電池とも)
	Def.ActorFrame{
		Condition=(SKIN ~= nil and SKIN.dangerWave ~= nil),
		InitCommand=function(s)
			local W = SKIN and SKIN.dangerWave
			if not W then return end
			local p = ""
			pcall(function() p = THEME:GetPathB("", SKIN_DIR .. W.file, true) end)
			local spr = s:GetChild("Wave")
			if p == "" or not spr then s:visible(false) return end
			local barX = (pn==PLAYER_1) and -8 or 10
			spr:Load(p):zoom(W.zoom):rotationz(W.rot or 0)
			s:x(barX + (pn==PLAYER_1 and W.dx or -W.dx)):y(W.dy):visible(false)
			local clock = 0
			s:SetUpdateFunction(function(self, dt)
				if not self:GetVisible() then return end
				clock = clock + (dt or 0)
				spr:y(W.amp * math.sin(clock * 2 * math.pi / W.bobSec))
				-- 色相を hueFrom ↔ hueTo の間で行き来させる(赤 → 黄 → 緑 → 黄 → 赤)
				local u = 0.5 - 0.5 * math.cos(clock * 2 * math.pi / W.hueSec)
				spr:diffuse(X2Hue(W.hueFrom + (W.hueTo - W.hueFrom) * u, W.sat, W.val))
			end)
		end,
		HealthStateChangedMessageCommand=function(s, param)
			if type(FloatingHealthParam) == "function" then param = FloatingHealthParam(param) end -- FLOATING: II 以上は DANGER を出さない
			if param.PlayerNumber ~= pn or not (SKIN and SKIN.dangerWave) then return end
			s:visible(param.HealthState == "HealthState_Danger")
		end,
		Def.Sprite{ Name="Wave" },
	};
	-- 版の HOT の点滅(原典 flicker.lua: バーの上に灰色 0.25 の Quad を毎フレーム出し入れ)
	Def.Quad{
		Condition=(SKIN ~= nil and SKIN.hotFlicker ~= nil),
		InitCommand=function(s)
			if not (SKIN and SKIN.hotFlicker) then return end
			s:x(pn==PLAYER_1 and -8 or 10):zoomto(BAR_W, BAR_H):diffuse(0.25, 0.25, 0.25, SKIN.hotFlicker.a):visible(false)
			 :diffuseblink():effectperiod(1 / 30):effectcolor1(0.25, 0.25, 0.25, SKIN.hotFlicker.a):effectcolor2(0, 0, 0, 0)
		end,
		HealthStateChangedMessageCommand=function(s, param)
			if type(FloatingHealthParam) == "function" then param = FloatingHealthParam(param) end -- FLOATING: II 以上は DANGER を出さない
			if param.PlayerNumber ~= pn or not (SKIN and SKIN.hotFlicker) then return end
			s:visible(param.HealthState == "HealthState_Hot")
		end,
	};
	-- 版の黒い帯(Extreme の原典 underlay。全幅フレームの後ろ)と枠(letterbox)。マスタープレイヤーの分だけ
	Def.Quad{
		Condition=(SKIN ~= nil and SKIN.topBand ~= nil),
		InitCommand=function(s)
			if not (SKIN and SKIN.topBand) then s:visible(false) return end
			if HalfFrame() then
				-- 2 人: 自分の側の半分だけ(中央から外へ)
				s:halign(pn == PLAYER_1 and 1 or 0)
			elseif pn ~= GAMESTATE:GetMasterPlayerNumber() then s:visible(false) return end
			s:x(SCREEN_CENTER_X - FrameX()):y(SKIN.topBand.y - FrameY()):zoomto(HalfFrame() and SCREEN_WIDTH / 2 or SCREEN_WIDTH, SKIN.topBand.h):diffuse(Color.Black):draworder(-2)
		end,
	};
	Def.Sprite{
		Condition=(SKIN ~= nil and SKIN.letterbox ~= nil),
		InitCommand=function(s)
			if not (SKIN and SKIN.letterbox) or pn ~= GAMESTATE:GetMasterPlayerNumber() then s:visible(false) return end
			local p = ""
			pcall(function() p = THEME:GetPathG("", SKIN.letterbox, true) end)
			if p == "" then s:visible(false) return end
			s:Load(p):x(SCREEN_CENTER_X - FrameX()):y(SCREEN_CENTER_Y - FrameY()):draworder(-3)
		end,
	};
	-- EXTREME の LIFE4 / RISKY(本家の電池)。フレームの上に、自分の側のギザギザを黒で覆ってから描く
	ExtBatteryFrame();
	-- 版の小さいステージ名(SuperNOVA2。全幅フレームの STAGE の下)
	Def.Sprite{
		Condition=(SKIN ~= nil and SKIN.stageImage ~= nil),
		InitCommand=function(s)
			if not (SKIN and SKIN.stageImage) then return end
			if pn ~= GAMESTATE:GetMasterPlayerNumber() then s:visible(false) return end
			local p = ""
			if type(DDRSelectionStageShort) == "function" then
				pcall(function() p = THEME:GetPathB("ScreenGameplay", "decorations/StageFrame/DDRSelection/" .. DDRSelectionSkin() .. "/" .. DDRSelectionStageShort(), true) end)
			end
			if p == "" then s:visible(false) return end
			local frameX = FrameX()
			local I = SKIN.stageImage
			s:Load(p):x(I.x - frameX):y(I.y - FrameY()):zoomx(I.zoomX):zoomy(I.zoomY)
		end,
	};

	-- フレアゲージの判定受信・計算部分(存在する場合のみ読み込む)。
	-- 段位では未使用のため、flareフォルダが無くてもここで落ちないようガード。
	hasFlareCalc and LoadActor("flare", pn) or Def.Actor{};
};
