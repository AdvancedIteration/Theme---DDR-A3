-- DDR SELECTION(収録バージョンごとの HUD・ドア・アナウンサー差し替え)。→ docs/ddr-selection.md
--
-- 段階 1(2026-09-16): **見た目を 1 ミリも変えない**。やるのは
--   ① Other/SongManager PreferredSongs.txt(7 フォルダ)を読んで 曲フォルダ → フォルダ名 の表を作る
--   ② ゲームプレイ開始時に「DDR SELECTION カテゴリ(SortOrder_Preferred)から選んだ曲か」を判定し、
--      グローバル DDR_SELECTION_ACTIVE({ bucket, skin, dir } または nil)に置いて Trace する
-- スキン側(HUD / ドア / アナウンサー / 背景)は段階 2 以降で DDR_SELECTION_ACTIVE を見る。
--
-- ユーザー判断(2026-09-16): ① トリガーは「DDR SELECTION カテゴリから選んだ曲だけ」(本家と同じ。
--   対象曲でも他のフォルダから選べば従来どおり)/ ② コース・段位では無効 / ③ GALAXY・リーグ・Extra より版スキンを優先 /
--   ④ 版スキン中はモデル(GOLD / WHITE)分岐を止める。
-- IMPORTANT: 新規 Scripts なので再起動が要る。消費側は type(DDRSelectionDetect) == "function" で確かめる。

-- ---- 調整値 ------------------------------------------------------
DDRSELECTION_ENABLE = true                                  -- false で判定ごと止める(常に nil)
DDRSELECTION_TRACE  = true                                  -- [DDRSelection] のログ
local LIST_PATH = "/Other/SongManager PreferredSongs.txt"   -- テーマ相対。THEME:GetCurrentThemeDirectory() を前置する

-- フォルダ名(PreferredSongs.txt の --- 行)→ スキン名。無いフォルダ(20th Anniversary / Celebration)は DDR A のまま(nil)
DDRSELECTION_SKIN_OF = {
	["[1998-2001] DanceDanceRevolution 1st - 5th"] = "1st",        -- 元テーマ DDR SELECTION/DDR1st(IR)
	["[2001-2002] DDRMAX - DDR EXTREME"]           = "Extreme",    -- DDRExtreme-main
	["[2006-2007] DDR SuperNOVA"]                  = "SuperNOVA2", -- DDR SuperNOVA2
	["[2008-2011] DDR X"]                          = "X2",         -- DDR X2
	["[2013-] DanceDanceRevolution - DDR A"]       = "2014",       -- DDR2014
}

local TAG = "[DDRSelection]"
local function Log(fmt, ...)
	if not DDRSELECTION_TRACE then return end
	Trace(TAG .. " " .. string.format(fmt, ...))
end

-- ---- PreferredSongs.txt の読み込み(セッション内で 1 回) ----------------
local bucketOf = nil    -- 小文字化した "<group>/<song>" → フォルダ名
-- IMPORTANT(2026-09-24): 曲の置き場は /Songs/ だけではない。本番は AdditionalSongFolders(/AdditionalSongs/...)。
--   フルパスで引くと本番で 1 曲も当たらず、DDR SELECTION のカテゴリから選んでも A3 のスキンになった(実機ログで確定)。
--   **末尾の「グループ/曲フォルダ」だけで引く**(PreferredSongs.txt の書式と同じ単位。エンジンも同じ単位で照合している)
function DDRSelectionSongKey(dir)
	if type(dir) ~= "string" then return nil end
	local g, s = string.match(string.gsub(dir, "\\", "/"), "([^/]+)/([^/]+)/?$")
	if not g then return nil end
	return string.lower(g .. "/" .. s)
end
local SongKey = DDRSelectionSongKey
local orderedBuckets = nil

local function LoadBuckets()
	if bucketOf then return bucketOf end
	bucketOf = {}
	orderedBuckets = {}
	local ok, err = pcall(function()
		local path = THEME:GetCurrentThemeDirectory() .. string.sub(LIST_PATH, 2)
		local f = RageFileUtil:CreateRageFile()
		if not f:Open(path, 1) then
			f:destroy()
			Log("PreferredSongs.txt が開けない %s", path)
			return
		end
		local raw = f:Read()
		f:Close()
		f:destroy()
		local section = nil
		local n = 0
		for line in string.gmatch(tostring(raw) .. "\n", "([^\n]*)\n") do
			line = string.gsub(line, "\r$", "")
			if string.sub(line, 1, 3) == "---" then
				section = string.sub(line, 4)
				orderedBuckets[#orderedBuckets+1] = { name=section, keys={} }
			elseif line ~= "" and section then
				local key = SongKey(string.gsub(line, "\\", "/"))
				if key then
					bucketOf[key] = section
					local list = orderedBuckets[#orderedBuckets].keys
					list[#list+1] = key
				end
				n = n + 1
			end
		end
		Log("PreferredSongs.txt を読みました 曲=%d", n)
	end)
	if not ok then Log("読み込みの例外: %s", tostring(err)) end
	return bucketOf
end

-- 自前DDR SELECTIONも同じ一覧を使う。フォルダと曲の記載順を維持する。
function DDRSelectionSections()
	LoadBuckets()
	return orderedBuckets or {}
end

-- 曲 → DDR SELECTION のフォルダ名(載っていなければ nil)。コースや nil には nil
function DDRSelectionBucket(song)
	if not song or type(song.GetSongDir) ~= "function" then return nil end
	local dir = nil
	pcall(function() dir = song:GetSongDir() end)
	local key = SongKey(dir)
	if not key then return nil end
	return LoadBuckets()[key]
end

-- ---- 判定(ゲームプレイ開始時に 1 回) -------------------------------
-- DDR_SELECTION_ACTIVE = { bucket = フォルダ名, skin = スキン名 | nil, dir = 曲フォルダ } または nil
DDR_SELECTION_ACTIVE = nil

function DDRSelectionDetect()
	DDR_SELECTION_ACTIVE = nil
	if not DDRSELECTION_ENABLE then return nil end
	local why = ""
	local ok, err = pcall(function()
		if GAMESTATE:IsCourseMode() then why = "コース"; return end
		-- 自前ホイールではエンジンの古いSortOrderを使わず、明示的な選曲元を見る。
		if LEVEL_SORT_ACTIVE == true then
			if not SELECTION_SORT_ENABLE or CUSTOM_SONG_CATEGORY ~= "CatSelection" then
				why = "DDR SELECTION以外の新ソート"; return
			end
		else
			local so = tostring(GAMESTATE:GetSortOrder())
			if so ~= "SortOrder_Preferred" then why = "ソートが " .. so; return end
		end
		local song = GAMESTATE:GetCurrentSong()
		local bucket = DDRSelectionBucket(song)
		if not bucket then why = "PreferredSongs に無い曲"; return end
		local dir = ""
		pcall(function() dir = song:GetSongDir() end)
		DDR_SELECTION_ACTIVE = { bucket = bucket, skin = DDRSELECTION_SKIN_OF[bucket], dir = dir }
	end)
	if not ok then
		Log("判定の例外: %s", tostring(err))
		DDR_SELECTION_ACTIVE = nil
	end
	if DDR_SELECTION_ACTIVE then
		Log("ACTIVE bucket='%s' skin=%s dir=%s", DDR_SELECTION_ACTIVE.bucket,
			tostring(DDR_SELECTION_ACTIVE.skin), DDR_SELECTION_ACTIVE.dir)
	else
		Log("inactive (%s)", why)
	end
	return DDR_SELECTION_ACTIVE
end

-- 版スキンが有効か(段階 2 以降の消費側用)。skin が nil のフォルダ(20th / Celebration)は false
function DDRSelectionSkin()
	local a = DDR_SELECTION_ACTIVE
	if type(a) == "table" and a.skin then return a.skin end
	return nil
end

-- ---- 段階 2a(2026-09-16): ドア + ステージ名(X2 から) ---------------------
-- 素材の置き場(セット名 = フォルダ名、中のファイル名は全セット共通。前方一致を構造的に避ける):
--   Graphics/_doors/DDRSelection/<skin>/left.png, right.png            (ドア左右。1280x720)
--   Graphics/_shared/message/DDRSelection/<skin>/<1st..6th,Final,Extra1,Extra2,Event>.png (ステージ名。1280x126)
--   Sounds/DDRSelection <skin> DoorClose.*, DoorOpen.*
-- ドアの Lua は BGAnimations/ScreenStageInformation decorations/Doors/<skin>.lua と ScreenGameplay decorations/Doors/<skin>.lua。
-- IMPORTANT: 版スキンは GALAXY / GOLDEN LEAGUE / Extra の赤ドアより優先(ユーザー判断③)。モデル(GOLD / WHITE)は見ない(④)。
-- 値が { noImages = true } の版は left / right の画像を持たない(Extreme = 黒画面)。Lua の実在だけ確かめる
DDRSELECTION_DOOR_SKINS = { X2 = true, ["1st"] = true, SuperNOVA2 = true, ["2014"] = true, Extreme = { noImages = true } }
-- ステージ名の動き(StageDisplay.lua の selection 分岐)。slide = 左右から滑り込む(X2 原典)/ fade = 中央でフェードイン(SuperNOVA2 原典)。
-- zoom は画像の基準(X2 は 1280 基準 = 1 / SuperNOVA2 は 640x480 基準 = 1.5 で縦横比を保つ)
-- none = StageDisplay では出さない(Extreme はステージ情報の Doors/Extreme.lua が黒画面の中に描く)
-- x2 / 2014 = 3 枚重ね(Inori 版の原典)。delay はこの画面の開始からの秒数(原典の秒数 + ドアが閉じ始める 0.6)
-- ステージ情報画面の「間」を版ごとに 1 か所で持つ(INTRO = ドアが閉じ始める 0.6 秒前からの秒数)。
-- 2026-09-22 ユーザー指定(X2): ドアが閉じて 0.5 秒後にジャケット + ハイスコア、その 0.5 秒後にステージ名 + 発声、
--   その 1.5 秒後にドアが開いてプレイ画面。読むのは次の 5 か所(数値を本文に散らさない):
--   STAGE_MOTION.delay / ANNOUNCE_AT(下)、decorations/default.lua の JK_BOARD_DIM(at / hold)、
--   ScoreDisplay/default.lua の SCORE_DOOR_CLOSED、in.lua の IN_PREP_ADD(事前読み込みはステージ名が出そろった後)。
--   jacket = ジャケットとハイスコアが出る時刻 / stage = ステージ名と発声 / open = この画面が終わる(= ドアが開く)時刻
DDRSELECTION_STAGEIN_TIMING = {
	X2 = { closed = 0.6 + 0.25, jacket = 0.6 + 0.25 + 0.5, stage = 0.6 + 0.25 + 1.0, open = 0.6 + 0.25 + 1.0 + 1.5 },
	-- 2026-09-23 ユーザー指定(2014): 上下のドアが閉まり切ってから 0.5 秒でドアが開き(doorOpen。開くのに 0.45 秒)、
	--   ジャケットとステージ名が出る画面を 2 秒(ドアが開き切ってから open まで)。(3 回目で「閉じたまま 0.5 秒」は発声に合わせて 0.15 秒に縮んだ)
	--   ジャケットはドアが開き始める 0.15 秒前(原典の間を保つ)、flash はドアが開き切った瞬間、ステージ名はその 0.1 秒後。
	--   score = 自己ベスト / ターゲットスコアが出る時刻(従来どおりドアが閉じ切った直後。ScoreDisplay が見る)
	--   読むのは X2 と同じ 5 か所 + Doors/2014.lua(ドア / ロゴ / 背景 / flash の時刻)
	["2014"] = (function()
		-- 2026-09-23(3 回目)ユーザー指定: ステージ名を stage 音声の**発声の開始**(歓声が終わった後)に合わせ、ドアの開き・ジャケットもそれに合わせて前へ。
		--   stage 音声(Sounds/DDRSelection 2014 stage *.mp3)は全段とも頭の約 1.0 秒が共通の歓声で、発声はファイルの約 1.0 秒目から(実測)。
		--   並びは従来どおり: ジャケット(ドアが開き始める 0.15 秒前)→ ドアが開く(0.45 秒)→ flash → 0.1 秒後にステージ名 → ドアが開き切ってから 2 秒でプレイ画面
		-- 2026-09-24(4 回目)ユーザー指定: ドアが閉じ切って **1.2 秒**待ってから開き、**開き切った画面**でジャケット、
		--   その **0.8 秒後**にステージ名(+ 発声)。ステージ名からプレイ画面までは従来どおり 1.9 秒。自己ベストは従来どおり閉じ切った直後
		local closed    = 0.6 + 0.25                  -- ドアが閉じ切る
		local CLOSED_HOLD, JACKET_TO_STAGE = 1.5, 0.8   -- 2026-09-24(5 回目): 1.2 -> 1.5
		local doorOpen  = closed + CLOSED_HOLD        -- ドアが開き始める(開くのに 0.45 秒)
		local jacket    = doorOpen + 0.45             -- 開き切った瞬間(flash も同時)
		local stage     = jacket + JACKET_TO_STAGE    -- ステージ名 = 発声の開始
		local VOICE_LEAD = 1.0                        -- 音声ファイルの頭から発声が始まるまで(秒)
		local voice     = stage - VOICE_LEAD
		return { closed = closed, score = jacket, voice = voice, doorOpen = doorOpen, flash = jacket,   -- score: 2026-09-24 ジャケットと同時
		         jacket = jacket, stage = stage, open = stage + 1.9 }
	end)(),
}
function DDRSelectionStageInTiming(skin)
	skin = skin or DDRSelectionSkin()
	return skin and DDRSELECTION_STAGEIN_TIMING[skin] or nil
end
-- ステージ情報画面で鳴らす音(INTRO からの秒数ごと)。decorations/default.lua が鳴らす。
-- "@voice" = 版の音声(Sounds/DDRSelection <DDRSELECTION_DOOR_VOICE_SRC> stage <short>。ステージ名の発声を含む)。
-- 2026-09-22 ユーザー指定(X2): ドアが閉まる瞬間に DONK + 2014 の stage 音声を同時に(アナウンサーの発声は止める = NO_STAGE_ANNOUNCE)、
--   ハイスコア(ターゲットスコア)が出るときに JacketSE(DONK の原本の後半)。DONK は Doors/X2.lua から外した(二重に鳴らさない)
DDRSELECTION_STAGEIN_SOUNDS = {
	X2 = { { at = DDRSELECTION_STAGEIN_TIMING.X2.closed, names = { "DDRSelection X2 Donk", "@voice" } },
	       -- 2026-09-22: _swoosh in の代わりに、DONK の原本の後半(3 秒の無音の後の効果音)を切り出した JacketSE。
	       --   原本は DONK の後半がドアの開く直前に鳴っていた(ユーザーが判明)。DONK は前半 0.52 秒だけにした
	       { at = DDRSELECTION_STAGEIN_TIMING.X2.jacket, names = { "DDRSelection X2 JacketSE" } },
	     },
	-- 2026-09-23(2 回目): 2014 はドアの効果音の直後に stage 音声(発声入り。アナウンサーは止める)
	["2014"] = { { at = DDRSELECTION_STAGEIN_TIMING["2014"].voice, names = { "@voice" } } },
}
DDRSELECTION_DOOR_VOICE_SRC = { X2 = "2014", ["2014"] = "2014" }
local function StageVoicePath(skin)
	if not skin then return nil end
	local stage = DDRSelectionStageShort()
	if skin == "2014" and (stage == "5th" or stage == "6th") then stage = "Event" end
	local p
	pcall(function() p = THEME:GetPathS("", "DDRSelection " .. skin .. " stage " .. stage, true) end)
	return p and p ~= "" and p or nil
end
function DDRSelectionStageInSounds()
	local skin = DDRSelectionSkin()
	local list = skin and DDRSELECTION_STAGEIN_SOUNDS[skin]
	if not list then return nil end
	local out = {}
	for _, e in ipairs(list) do
		local paths = {}
		for _, n in ipairs(e.names) do
			local p = ""
			if n == "@voice" then
				p = StageVoicePath(DDRSELECTION_DOOR_VOICE_SRC[skin]) or ""
			else
				pcall(function() p = THEME:GetPathS("", n, true) end)
			end
			if p ~= "" then paths[#paths+1] = p else Trace("[DDRSelection] ステージ情報の音が見つかりません " .. n) end
		end
		out[#out+1] = { at = e.at, paths = paths }
	end
	return out
end
DDRSELECTION_STAGE_MOTION = {
	X2 = { motion = "x2", zoom = 1, delay = DDRSELECTION_STAGEIN_TIMING.X2.stage },   -- 原典 0.6 + 3.743。2026-09-22 に短縮
	["2014"] = { motion = "2014", zoom = 1, delay = DDRSELECTION_STAGEIN_TIMING["2014"].stage },   -- 原典 0.6 + 3.2。2026-09-23 に短縮
	-- delay = INTRO からフェードインを始めるまで(原典 0.132。2026-09-22 ユーザー指定で +0.3)。発声も同じ時刻(DDRSELECTION_ANNOUNCE_AT)
	-- 2026-09-22(2 回目): ドアが閉じ切ってから 1 秒後(0.6 + 0.7 + 0.198 + 1.0)。ドア → ドア閉音 + 歓声 → ステージ名 + 発声 の順
	SuperNOVA2 = { motion = "fade", zoom = 1.5, delay = 2.498 },
	Extreme = { motion = "none", zoom = 1 },
}
-- ステージ情報画面の StageSound(A3 の効果音)を鳴らさない版(原典にその効果音が無い版。2026-09-17 ユーザー指定)
DDRSELECTION_NO_STAGE_SOUND = { Extreme = true, X2 = true, ["2014"] = true }
-- ステージ名の発声を A3 のアナウンサーではなく版の音声ファイルで鳴らす版(2014 = 原典 SoundStage/*.mp3)。
-- Sounds/DDRSelection <skin> stage <short>.* を optional で引く。無ければ nil = 従来(アナウンサー)
DDRSELECTION_STAGE_VOICE = { ["2014"] = true }
function DDRSelectionStageVoicePath()
	local skin = DDRSelectionSkin()
	if not (skin and DDRSELECTION_STAGE_VOICE[skin]) then return nil end
	return StageVoicePath(skin)
end
-- ゲージ(バー)の横位置のずらし(px。P1 は +、P2 は −)。metrics [ScreenGameplay] LifeP1X / LifeP2X と lifeframe/default.lua の両方が読む
-- (エンジンのマスクとテーマの描画が同じだけ動く)。値は「原典のバー中心 − A3 のバー中心(cx-239)」
-- 2026-09-22: SuperNOVA2 はフレームの窓(over.png x 58..538 = 画面 38..359、中心 198.5)に対してバーが左へ 11px ずれて
--   右に空白が見えた → 11px 右へ(幅は lifeframe の SKIN_DIM.SuperNOVA2.barW とピルの間隔で広げる)
--   値を { P1, P2 } の表にすると左右で違う量をずらせる。SuperNOVA2 の P2 は、フレームの斜線の位相が左右で 2.6px 違うので
--   ピルの端を斜線にそろえるために 8.4(→ DDRSELECTION_PILL_SPACING の説明)
-- 2026-09-22: X2 は旧値 79 だと枠(over.png)の窓の中心より約 80px 右にバーがあった(原典の配置の写し間違い)。
--   窓は over.png x 51..508(26 穴・18px 間隔)= 画面で枠の中心 +7.67。枠は画面の左端のまま、バーを窓の中心へ(-1.33)。
-- 2026-09-23: 2014 も同じ写し間違い(旧 86)。窓は over.png x 63..499(26 穴・17px 間隔)= 画面で枠の中心 +5.34。枠は画面の左端のまま → 0
DDRSELECTION_LIFE_DX = { X2 = -1.33, ["2014"] = 0, Extreme = 63, SuperNOVA2 = { 11, 8.4 } }
function DDRSelectionLifeDX(pn)
	local skin = DDRSelectionSkin()
	local dx = (skin and DDRSELECTION_LIFE_DX[skin]) or 0
	if type(dx) == "table" then dx = ((pn == PLAYER_2) and dx[2] or dx[1]) or 0 end
	if FlareMode then return 0 end                                        -- フレアは従来のゲージ(lifeframe と同じ条件)
	if type(IsDanCourse) == "function" and IsDanCourse() then return 0 end
	if pn == PLAYER_2 then return -dx end
	return dx
end
-- ゲージ(バー)の縦位置のずらし(px。- で上)。metrics [ScreenGameplay] LifeP1Y / LifeP2Y と lifeframe/default.lua の両方が読む。
-- 2026-09-22: Extreme はフレームのギザギザの窓の上に黒い隙間が見えた → 原典の LifeP1Y(TOP+17)に合わせて 7px 上へ
DDRSELECTION_LIFE_DY = { Extreme = -7 }
function DDRSelectionLifeDY(pn)
	local skin = DDRSelectionSkin()
	if FlareMode then return 0 end
	if type(IsDanCourse) == "function" and IsDanCourse() then return 0 end
	return (skin and DDRSELECTION_LIFE_DY[skin]) or 0
end
-- エンジンのマスク(metrics [StreamDisplay] の 26 本のピル)の 1 本の幅。既定 9 は間隔 11.3 より細いので
-- 隙間(約 2.3px)ぶんだけバーが描かれず、**縦の黒い線**に見える。模様が途切れない版は間隔以上にして隙間を消す。
-- 2026-09-22: Extreme の流動ゲージに縦の黒い線が見えた(原典はピルを重ねて隙間を作らない)
-- 2026-09-22: SuperNOVA2 も同じ縦の線(ユーザー指摘)。あわせて窓(幅 320)より狭かったので**間隔も広げる**
--   (26 本 x 12.5 + 幅 13.7 = 約 332px。既定は 25 x 11.3 + 9 = 約 292px)。バーの絵の幅は lifeframe の barW
-- 2026-09-22(2 回目): SuperNOVA2 はゲージの増減の端を**フレームの斜線にそろえる**(ユーザー要望)。
--   フレームの斜線は画像で 14px 間隔(画面 9.338px)・傾き 横 1.2 : 縦 1(垂直から 50.2 度)なので、
--   ピルを 36 本・間隔 9.338・垂直から 50.2 度に倒す(rotationz -90 + 50.2)。幅 6.4 は横に切ると 10.0 = 間隔より少し広い(隙間なし)。
--   位置は metrics の「8 + (i - n/2) x 間隔」のままで P1 の端が斜線の中心に来る(実測で計算)。P2 はフレームの斜線が
--   左右対称でない(2.6px ずれ)ので DDRSELECTION_LIFE_DX の P2 側で合わせた。
-- 2026-09-22: X2 は枠の穴(18px 間隔 x 0.667 = 12.0)に 26 本のピルを合わせる。幅は間隔より少し広く(隙間の縦線を出さない)
-- 2026-09-23: 2014 は枠の穴(17px 間隔 x 0.667 = 11.339)に 26 本を合わせる
DDRSELECTION_PILL_WIDTH = { Extreme = 12.5, SuperNOVA2 = 6.4, X2 = 12.5, ["2014"] = 11.8 }
DDRSELECTION_PILL_SPACING = { SuperNOVA2 = 9.338, X2 = 12.0, ["2014"] = 17 * 0.667 }
DDRSELECTION_PILL_COUNT = { SuperNOVA2 = 36 }
DDRSELECTION_PILL_ROTATION = { SuperNOVA2 = -90 + 50.2 }
DDRSELECTION_PILL_LENGTH = { SuperNOVA2 = 36 }
local function PillValue(tbl, def)
	local skin = DDRSelectionSkin()
	if FlareMode then return def end
	if type(IsDanCourse) == "function" and IsDanCourse() then return def end
	return (skin and tbl[skin]) or def
end
-- ピルの本数 / 倒す角度 / 長さ(metrics [StreamDisplay] NumPills / PillTransformFunction)
function DDRSelectionNumPills() return PillValue(DDRSELECTION_PILL_COUNT, 26) end
function DDRSelectionPillRotation() return PillValue(DDRSELECTION_PILL_ROTATION, -90) end
function DDRSelectionPillLength() return PillValue(DDRSELECTION_PILL_LENGTH, 34) end
function DDRSelectionPillWidth()
	local skin = DDRSelectionSkin()
	if FlareMode then return 9 end
	if type(IsDanCourse) == "function" and IsDanCourse() then return 9 end
	return (skin and DDRSELECTION_PILL_WIDTH[skin]) or 9
end
-- ピルの間隔(metrics [StreamDisplay] PillTransformFunction の spacing_x。既定 11.3)
function DDRSelectionPillSpacing()
	local skin = DDRSelectionSkin()
	if FlareMode then return 11.3 end
	if type(IsDanCourse) == "function" and IsDanCourse() then return 11.3 end
	return (skin and DDRSELECTION_PILL_SPACING[skin]) or 11.3
end
function DDRSelectionSuppressStageSound()
	local skin = DDRSelectionSkin()
	return (skin and DDRSELECTION_NO_STAGE_SOUND[skin]) and true or false
end
function DDRSelectionStageMotion()
	local skin = DDRSelectionSkin()
	return (skin and DDRSELECTION_STAGE_MOTION[skin]) or { motion = "slide", zoom = 1 }
end

-- ドアを差し替える版名(無ければ nil)。ドアの Lua が両画面に実在することも確かめる(無いパスの LoadActor は起動を止める)
function DDRSelectionDoorSkin()
	local skin = DDRSelectionSkin()
	local d = skin and DDRSELECTION_DOOR_SKINS[skin]
	if not d then return nil end
	local noImages = (type(d) == "table" and d.noImages) and true or false
	local ok, found = pcall(function()
		return THEME:GetPathB("ScreenStageInformation", "decorations/Doors/" .. skin, true) ~= ""
		   and THEME:GetPathB("ScreenGameplay", "decorations/Doors/" .. skin, true) ~= ""
		   and (noImages or THEME:GetPathG("", "_doors/DDRSelection/" .. skin .. "/left", true) ~= "")
		   and (noImages or THEME:GetPathG("", "_doors/DDRSelection/" .. skin .. "/right", true) ~= "")
	end)
	if ok and found then return skin end
	if skin then Log("ドアの素材が揃っていないので従来のドア skin=%s", tostring(skin)) end
	return nil
end

-- いま向かうステージの短縮名("1st" / "Final" / "Extra1" / "Event" …)。ScreenStageInformation decorations/StageDisplay.lua と同じ規則
-- (SongsPerPlay 番目は Final / DIY Extra は ManualExtraStageLevel が最優先 / コースは 1st / EVENT MODE は Event)
function DDRSelectionStageShort()
	local s = "Stage_1st"
	pcall(function()
		s = GAMESTATE:GetCurrentStage()
		local map = { Stage_1st = 1, Stage_2nd = 2, Stage_3rd = 3, Stage_4th = 4, Stage_5th = 5, Stage_6th = 6 }
		if map[s] == PREFSMAN:GetPreference("SongsPerPlay") then s = "Stage_Final" end
		if ManualExtraStageLevel == 1 then s = "Stage_Extra1" elseif ManualExtraStageLevel == 2 then s = "Stage_Extra2" end
		if GAMESTATE:IsCourseMode() then s = "Stage_1st" end
		if GAMESTATE:IsEventMode() and map[GAMESTATE:GetCurrentStage()] == nil and s ~= "Stage_Extra1" and s ~= "Stage_Extra2" then s = "Stage_Event" end
	end)
	if not GAMESTATE:IsCourseMode() and type(DDRStageNextRole)=="function" then
		s=(type(DDRStagePlayingRole)=="function" and DDRStagePlayingRole()) or DDRStageNextRole(true)
	end
	return ToEnumShortString(s)
end

-- ステージ名画像(版スキン用)。short = "1st" / "Final" / "Extra1" 等。無ければ nil(従来の画像)
function DDRSelectionStageImage(short)
	local skin = DDRSelectionSkin()
	if not skin or type(short) ~= "string" then return nil end
	local p = ""
	pcall(function() p = THEME:GetPathG("", "_shared/message/DDRSelection/" .. skin .. "/" .. short, true) end)
	if p ~= "" then return p end
	return nil
end

-- ステージ名の帯を持たない版(1st)の「NOW LOADING」画像。_shared/message/DDRSelection/<skin>/Loading.png。無ければ nil
function DDRSelectionLoadingImage()
	local skin = DDRSelectionSkin()
	if not skin then return nil end
	local p = ""
	pcall(function() p = THEME:GetPathG("", "_shared/message/DDRSelection/" .. skin .. "/Loading", true) end)
	if p ~= "" then return p end
	return nil
end

-- ---- 段階 3a(2026-09-16): 版のアナウンサー ------------------------------------------
-- ユーザー確定(docs/ddr-selection.md「アナウンサーの割り当て」): 1st〜5th = DDR 1st Mix / MAX〜SuperNOVA2 = DDR SuperNOVA2 / X 以降 = A3 と同じ。
-- ステージ情報画面のドアローダー(判定の直後)で切り替え、**リザルトの decorations の先頭で DDR A へ戻す**
-- (ScreenEvaluation::Init が evaluation * を解決する前)。保険として選曲画面 / スタイル選択の入場でも戻す。
-- IMPORTANT: ゲームプレイ decorations の READY 前の消音(SaveAnnouncer / RestoreAnnouncer)は「現在のアナウンサー」を退避して戻すので、
--   先にここで切り替えておけば版のアナウンサーが復元される(競合しない)。
-- 2026-09-22: Extreme はユーザーが用意した `DDR Extreme` に。`DDR SuperNOVA2` のフォルダは現在 Announcers/ に無い
--   (DoesAnnouncerExist が false = DDR A のまま)。SN2 は着手時に素材を置き直す予定。
-- 2026-09-22: SuperNOVA2 も `DDR Extreme` を使う(ユーザー指定。`Announcers/DDR SuperNOVA2/` は無い)
DDRSELECTION_ANNOUNCER = { ["1st"] = "DDR 1st Mix", Extreme = "DDR Extreme", SuperNOVA2 = "DDR Extreme" }
DDR_SELECTION_SAVED_ANNOUNCER = nil   -- 切り替える前のアナウンサー(切り替えていなければ nil)

-- IMPORTANT: **アナウンサーが空("")のまま固定されることがある**(2026-09-20 に実機で発生。
--   ログの `アナウンサー nil -> DDR SuperNOVA2` が証拠)。ゲームプレイ decorations の READY 前の消音が
--   `SetCurrentAnnouncer('')` した後、ESC 等で復帰を通らないと空のまま残るため(**このテーマの元からの作り**)。
--   空を退避すると復帰も空になり、**以後どの曲でもアナウンサーが鳴らなくなる**。
--   → 空は退避せず、**既定へ戻す**(下の DDRSELECTION_DEFAULT_ANNOUNCER)。
DDRSELECTION_DEFAULT_ANNOUNCER = "DDR A"

local function AnnouncerFallback()
	local name = A3AnnouncerName(DDRSELECTION_DEFAULT_ANNOUNCER)
	local ok = true
	pcall(function()
		if type(ANNOUNCER.DoesAnnouncerExist) == "function" then ok = ANNOUNCER:DoesAnnouncerExist(name) end
	end)
	if ok then return name end
	return nil
end

function DDRSelectionApplyAnnouncer()
	local skin = DDRSelectionSkin()
	local name = skin and DDRSELECTION_ANNOUNCER[skin]
	if name then name = A3AnnouncerName(name) end
	if not name then return false end
	local ok, err = pcall(function()
		if type(ANNOUNCER.DoesAnnouncerExist) == "function" and not ANNOUNCER:DoesAnnouncerExist(name) then
			Log("アナウンサー '%s' が Announcers/ に無いので切り替えません", name)
			return
		end
		local cur = ANNOUNCER:GetCurrentAnnouncer()
		if cur == name then return end
		if DDR_SELECTION_SAVED_ANNOUNCER == nil then
			if type(cur) == "string" and cur ~= "" then
				DDR_SELECTION_SAVED_ANNOUNCER = cur
			else
				-- 空(= 誰かが消音したまま)。そのまま戻すと永久に無音になるので既定へ
				DDR_SELECTION_SAVED_ANNOUNCER = AnnouncerFallback()
			end
		end
		ANNOUNCER:SetCurrentAnnouncer(name)
		Log("アナウンサー %s -> %s", tostring(cur), name)
	end)
	if not ok then Log("アナウンサー切替の例外: %s", tostring(err)) end
	return ok
end

function DDRSelectionRestoreAnnouncer(where)
	if DDR_SELECTION_SAVED_ANNOUNCER == nil then
		-- 退避が無くても、アナウンサーが空のままなら既定へ戻す(消音したまま抜けた回の後始末)
		local cur = nil
		pcall(function() cur = ANNOUNCER:GetCurrentAnnouncer() end)
		if type(cur) == "string" and cur ~= "" then return false end
		local def = AnnouncerFallback()
		if not def then return false end
		local ok2 = pcall(function() ANNOUNCER:SetCurrentAnnouncer(def) end)
		Log("アナウンサーが空だったので %s に戻しました(%s) ok=%s", def, tostring(where), tostring(ok2))
		return ok2
	end
	local saved = DDR_SELECTION_SAVED_ANNOUNCER
	DDR_SELECTION_SAVED_ANNOUNCER = nil
	local ok, err = pcall(function() ANNOUNCER:SetCurrentAnnouncer(saved) end)
	Log("アナウンサーを %s に戻しました(%s) ok=%s", saved, tostring(where), tostring(ok))
	if not ok then Log("アナウンサー復帰の例外: %s", tostring(err)) end
	return ok
end

-- ---- ジャケット(2026-09-17) ----------------------------------------------
-- 1st(IR)にはジャケット表示が無い。ユーザー指定: **曲の CD 画像があればそれを出し、無ければ何も出さない**。
-- CD 画像は曲フォルダ依存にせずテーマで管理: Graphics/_shared/cd/<曲フォルダ名> cd.png(" cd" を付けて前方一致を避ける)。
-- 戻り値: mode = "a3"(従来のジャケット)/ "cd"(CD 画像。path が "" なら何も出さない)
-- SuperNOVA2 はジャケットを出さない(原典は曲バナーを枠の中に出す = Doors/SuperNOVA2.lua が描く)→ mode "none"
-- fade = A3 のジャケットを出すが、ゲームプレイではドアの背景と一緒にフェードで消す(2014)
-- board = 黒い板 + ジャケットが zoom 4 から飛び込む(X2 / 2014 の Inori 版原典)。寸法と時刻は ScreenStageInformation decorations/default.lua の JK_BOARD_DIM
-- IMPORTANT: 1st は 2026-09-21 に "cd" -> "none" にした。**本家 DDR SELECTION の IR スキンはジャケットを出さない**
--   (bemaniwiki「IRスキンに至ってはスコア・ゲージ・ステージ数以外の表示はすべて省略されている」)。
--   曲フォルダから移した CD 画像 Graphics/_shared/cd/*.png は未使用になったが、記録として残してある。
DDRSELECTION_JACKET_MODE = { ["1st"] = "none", SuperNOVA2 = "none", Extreme = "none", X2 = "board", ["2014"] = "board" }
function DDRSelectionJacket(song)
	local skin = DDRSelectionSkin()
	local mode = skin and DDRSELECTION_JACKET_MODE[skin]
	if mode == "none" then return "cd", "" end     -- "cd" で path 無し = 何も出さない
	if mode == "board" then return "board", nil end
	if mode ~= "cd" then return "a3", nil end
	local p = ""
	pcall(function()
		local dir = song and song:GetSongDir() or ""
		local name = string.match(dir, "([^/]+)/?$") or ""
		if name ~= "" then p = THEME:GetPathG("", "_shared/cd/" .. name .. " cd", true) end
	end)
	return "cd", p
end

-- READY / HERE WE GO の画像(版ごと)。_shared/message/DDRSelection/<skin>/READY(.png / (doubleres).png), GO。無ければ nil
function DDRSelectionMessageImage(name)
	local skin = DDRSelectionSkin()
	if not skin then return nil end
	local p = ""
	pcall(function() p = THEME:GetPathG("", "_shared/message/DDRSelection/" .. skin .. "/" .. name, true) end)
	if p ~= "" then return p end
	return nil
end

-- 版スキンの効果音(name = "DoorClose" / "DoorOpen")。無ければ nil(従来の音)
-- ---- ステージ情報画面のドア(2026-09-22)--------------------------------------
-- ドアが閉じ始める時刻の上乗せ(秒)。この値を足すのは Doors/<skin>.lua の DOOR_WAIT / decorations の DoorClose 音 /
-- ScoreDisplay の SCORE_DOOR_CLOSED / in.lua の事前読み込み。SuperNOVA2 はユーザー指定で 0.7 秒遅らせる
DDRSELECTION_DOOR_DELAY_ADD = { SuperNOVA2 = 0.7 }
-- ドアが閉まる**効果音だけ**を遅らせる秒数(ドアの動きは変えない)。2026-09-23 ユーザー指定: 2014 は 0.2 秒
-- 2026-09-23(2 回目): SuperNOVA2 も 0.5 秒(DDRSELECTION_STAGEIN_DOOR_SOUNDS の 2 つの音が両方ずれる)
DDRSELECTION_DOOR_SOUND_DELAY_ADD = { ["2014"] = 0.3, SuperNOVA2 = 0.5 }   -- 2014: 2026-09-24 0.2 -> 0.3
function DDRSelectionDoorSoundDelayAdd()
	local skin = DDRSelectionSkin()
	return (skin and DDRSELECTION_DOOR_SOUND_DELAY_ADD[skin]) or 0
end
function DDRSelectionDoorDelayAdd()
	local skin = DDRSelectionSkin()
	return (skin and DDRSELECTION_DOOR_DELAY_ADD[skin]) or 0
end
-- ドアが閉じるときに**同時に鳴らす音**の一覧(nil なら従来 = DDRSelectionSoundPath("DoorClose") 1 つ)。
-- SuperNOVA2: A3 のドア閉音 + 検証/SELECTION/DDRSuperNOVA_0554.mp3(Sounds/DDRSelection SuperNOVA2 ShutterSE.mp3)。
-- IMPORTANT: `DDRSelection SuperNOVA2 DoorClose.mp3`(原典 eval_in)は CLEARED / FAILED の out が使うので残す。
--   名前を `DoorCloseSE` にすると `DoorClose` の前方一致が 2 件になり起動が止まる → `ShutterSE`
-- 2026-09-22(3 回目): A3 のドア閉音ではなく DDR SELECTION/DDR X2/Sounds/_Door.ogg(ユーザー指定)。
-- X2 と共有の閉音を使う。
DDRSELECTION_STAGEIN_DOOR_SOUNDS = { SuperNOVA2 = { "DDRSelection X2 Donk", "DDRSelection SuperNOVA2 ShutterSE" } }
function DDRSelectionStageInDoorSounds()
	local skin = DDRSelectionSkin()
	local names = skin and DDRSELECTION_STAGEIN_DOOR_SOUNDS[skin]
	if not names then return nil end
	local list = {}
	for _, n in ipairs(names) do
		local p = ""
		pcall(function() p = THEME:GetPathS("", n, true) end)
		if p ~= "" then list[#list+1] = p else Log("ドアの音が見つかりません %s", n) end
	end
	return list
end

-- 複数の版で使う音源はここで共通のファイルへ向ける。
local sharedSounds = {
	["2014"] = { Failed = "DDRSelection X2 Failed", DoorClose = "DDRSelection X2 Donk" },
	Extreme = { EvalSwoosh = "_swoosh normal" },
	SuperNOVA2 = { BatteryLose = "DDRSelection X2 BatteryLose" },
}
function DDRSelectionSoundPath(name)
	local skin = DDRSelectionSkin()
	if not skin then return nil end
	local aliases = sharedSounds[skin]
	local sound = (aliases and aliases[name]) or ("DDRSelection " .. skin .. " " .. name)
	local p = ""
	pcall(function() p = THEME:GetPathS("", sound, true) end)
	if p ~= "" then return p end
	return nil
end

-- ---- PreferredSongs をエンジンに読み直させる(2026-09-16) -----------------------
-- IMPORTANT: エンジンの Preferred ソートの一覧(SongManager::UpdatePreferredSort)は
--   **起動時(SDL_main)と曲の再読込のときだけ**、そのとき有効なテーマの
--   Other/SongManager PreferredSongs.txt を THEME->GetPathO で読む。
--   ThemeManager::SwitchThemeAndLanguage は呼ばない(exe の .text 全走査で呼び出し元は
--   SDL_main / SongManager::Reload / Lua の SetPreferredSongs・SetPreferredCourses の 4 つ)。
--   よって **別のテーマで起動してから DDR A3 に切り替えると、DDR SELECTION の一覧は
--   その別テーマの PreferredSongs.txt(DDR X2 は旧 A3 のローマ字名 = 1 曲も当たらない)のまま**になり、
--   フォルダ無しの全曲一覧 = 「バージョンソートに見える」症状になる(2026-09-16 実機)。
--   対策: Lua の SONGMAN:SetPreferredSongs(ファイル名) が同じ UpdatePreferredSort を呼ぶので、
--   セッション開始(ScreenSelectStyle in.lua)で DDR A3 のファイルを読み直させる。
--   Scripts はテーマ切替のたびに再実行されるので、この local はテーマごとに 1 回に戻る。
local preferredApplied = false

function DDRSelectionApplyPreferredSongs()
	if preferredApplied then return true end
	if not SONGMAN or type(SONGMAN.SetPreferredSongs) ~= "function" then
		Log("SONGMAN:SetPreferredSongs が無いので PreferredSongs を読み直せません")
		return false
	end
	local ok, err = pcall(function() SONGMAN:SetPreferredSongs("PreferredSongs.txt") end)
	if ok then
		preferredApplied = true
		bucketOf = nil   -- テーマ側の表も同じファイルから作り直す
		Log("PreferredSongs.txt をエンジンに読み直させました(テーマ切替後の DDR SELECTION 対策)")
	else
		Log("SetPreferredSongs の例外: %s", tostring(err))
	end
	return ok
end

-- ---- 段階 8(2026-09-17): バッテリー(LIFE4 / RISKY)と DANGER を版ごとに ----------------
-- バッテリーの描き方(Graphics/LifeMeterBattery lives.lua が見る):
--   inori   = X2 / 2014(Inori 版原典): ストリーム(hot → 1 つ減ると normal)の斜めバーに灰色の覆いが 1 ライフ = SCREEN_WIDTH/10.12 ずつ伸びる。減るたび 0.33 秒赤
--   extreme = 原典 _lives 1x4(白い斜線 68x24。残 4 で 3 本 / 残 1 で 0 本。PlayerColor で着色)+ フレームは ONI 用(battery over.png)
--   sn2     = 原典 lives 1x4(436x12 x 4 段。残 1 = 赤 55px … 残 4 = 虹 235px)。SM3.9 なので動きは無い
--   1st     = 原典に無い → nil。ゲージの選択肢を NORMAL だけにする(DDRSELECTION_GAUGE_NORMAL_ONLY)
-- 減る音 / 増える音は Sounds/DDRSelection <skin> BatteryLose / BatteryGain(無ければ鳴らさない。A3 は _batterylose a3.ogg)。
-- IMPORTANT: エンジンの LifeMeterBattery lose は redir で無音にしてある(版ごとに鳴らし分けるため)。A3 の音も lives.lua が鳴らす。
-- 2026-09-22: X2 は本家のスクリーンショットから作り直した 4 区画の電池(絵は lifeframe/default.lua の X2BatteryFrame。lives.lua は音だけ)
-- 2026-09-23: 2014 も本家のスクリーンショットから作った 4 区画(x2cells。絵は lifeframe の BAT_2014)
DDRSELECTION_BATTERY = { X2 = "x2cells", ["2014"] = "x2cells", Extreme = "extreme", SuperNOVA2 = "sn2", ["1st"] = "1st" }
-- IMPORTANT: 2026-09-21 に 1st を外した。**本家は 1st-5th でもゲージは変更可能**(bemaniwiki の
-- オプション制限表で「ゲージ」は変更可能の側)。電池ゲージの素材が無かったので仮に絞っていただけで、
-- 素材(検証/SELECTION/1stbattery*.png)が揃ったので解除した。**戻さないこと。**
DDRSELECTION_GAUGE_NORMAL_ONLY = {}
-- DANGER の描き方:
--   center = 1st: 中央の桃色 danger!!(502x104)が 0.517 秒周期で点滅(decorations 層)
--   movie  = Extreme: 全画面の動画(原典 _danger.avi → danger.mp4)が拍に同期して点滅(underlay 層 = 背景動画の上・矢印の下)。原典どおり DOUBLE では出さない
--   inori  = X2 / 2014: バー上の DANGER! 文字(lifeframe の dangerSheet)+ バーの赤い脈動(dangerPulse)+ レーン幅の赤い覆い(underlay 層)。拍に同期
--   SuperNOVA2 = 原典に無い(フォルダが空)→ nil = A3 の縄 + DANGER + 赤フィルターのまま
-- 版の DANGER があるときは A3 の縄 / 文字 / 赤フィルターを出さない。
--   gauge  = SuperNOVA2: ゲージの中央に「DANGER!」が赤 / 緑の交互(lifeframe の dangerSheet。素材は Tools_sn2danger.py)。
--            A3 の縄 / 文字 / 赤フィルター / レーンの覆いは出さない(2026-09-22 ユーザー指定。上の「原典に無い」は撤回)
DDRSELECTION_DANGER = { ["1st"] = "center", Extreme = "movie", X2 = "inori", ["2014"] = "inori", SuperNOVA2 = "gauge" }

function DDRSelectionBatteryStyle()
	local skin = DDRSelectionSkin()
	return skin and DDRSELECTION_BATTERY[skin] or nil
end

function DDRSelectionDangerStyle()
	local skin = DDRSelectionSkin()
	return skin and DDRSELECTION_DANGER[skin] or nil
end

-- オプション画面(ScreenPlayerOptions)から呼ぶ。ステージ情報画面より前なので、ここで判定を取り直す
function DDRSelectionGaugeNormalOnly()
	if not DDRSELECTION_ENABLE then return false end
	DDRSelectionDetect()
	local skin = DDRSelectionSkin()
	local only = (skin ~= nil and DDRSELECTION_GAUGE_NORMAL_ONLY[skin] == true)
	if only then Log("ゲージの選択肢を NORMAL だけにします(skin=%s は原典にバッテリーが無い)", skin) end
	return only
end

-- A(2026-09-24 ユーザー指定): 過去スキン共通で、FLARE ゲージを選んでいてもプレイ時に Normal ゲージにする。
--   A3 のフレアゲージの絵は版スキンに無いため(それまでは FlareMode のとき版スキンを使わず A3 のフレアゲージに落ちていた)。
--   FLAREを選んだ側だけ変換する。混在時も相手のLIFE4 / RISKYは維持。
--   ScreenGameplayのライフメーター生成前に実行する。
local selectionGaugeSuppressed = false

-- 次曲の準備の先頭で復元し、その後に当該曲のLCYL／版スキン制限を適用する。
-- 退避した固定値ではなく現在の選択値を見る（途中でオプション変更した場合も正しい）。
function DDRSelectionRestoreGauge()
	if not selectionGaugeSuppressed then return false end
	if type(GaugeSyncFlareMode) ~= "function" then return false end
	GaugeSyncFlareMode()
	selectionGaugeSuppressed = false
	Log("ゲージの曲限定制限を解除しました FlareMode=%s", tostring(FlareMode))
	return true
end

function DDRSelectionForceNormalGauge()
	if not DDRSELECTION_ENABLE then return false end
	DDRSelectionDetect()
	local active = DDR_SELECTION_ACTIVE
	if not active then return false end
	if not FlareMode then return false end
	local converted = false
	for _, pn in ipairs(GAMESTATE:GetEnabledPlayers()) do
		if FlareModeForPlayer(pn) then
			GAMESTATE:ApplyPreferredModifiers(pn, "bar,failimmediate")
			Log("フレアを NORMAL ゲージに変換 pn=%s skin=%s", tostring(pn), tostring(DDRSelectionSkin()))
			converted = true
		end
	end
	if converted then
		selectionGaugeSuppressed = true
		FlareMode = nil
	end
	return converted
end

-- 全画面警告は参加者全員が有効なDANGERのときだけ表示する。
function DDRSelectionAllPlayersInDanger(inDanger, failed)
	local players = GAMESTATE:GetHumanPlayers()
	for _, pn in ipairs(players) do
		if not inDanger[pn] or failed[pn] then return false end
	end
	return #players > 0
end

-- ---- 段階 9(2026-09-17): CLEARED / FAILED / リザルト in を版ごとに ----------------
-- 版のファイルは BGAnimations/ScreenGameplay out/DDRSelection/<skin>.lua(CLEARED)/ ScreenGameplay failed/DDRSelection/<skin>.lua(FAILED)/
-- ScreenEvaluation in/DDRSelection/<skin>.lua(閉じたドアを開く等。リザルトの中身は A3 のまま)。無ければ nil = 従来(A3)。
-- 素材: _shared/message/DDRSelection/<skin>/{CLEARED,FAILED,clearC01..,failF01..,prayP01..,clear reflect}.png、
--       _doors/DDRSelection/<skin>/{left,right,clear stripe lr/rl,fail stripe lr/rl}.png、Sounds/DDRSelection <skin> {Cleared,Failed,EvalSwoosh,EvalScore}.*
-- IMPORTANT: CLEARED / FAILED の声はエンジンが `gameplay cleared` / `gameplay failed` を鳴らす(版のアナウンサーに切り替え済みなので版の声になる)。
--   A3 がテーマ側で鳴らす `stage sound X / SN` / `stage cleared` / DoorClose は版スキンでは鳴らさない(out/default.lua が版の分岐で丸ごと返る)。
function DDRSelectionEndPath(kind)
	local skin = DDRSelectionSkin()
	if not skin then return nil end
	local dir = ({ out = "ScreenGameplay out/DDRSelection/", failed = "ScreenGameplay failed/DDRSelection/", evalin = "ScreenEvaluation in/DDRSelection/" })[kind]
	if not dir then return nil end
	local p = ""
	pcall(function() p = THEME:GetPathB("", dir .. skin, true) end)
	if p ~= "" then return p end
	return nil
end


-- ---- 導入ムービー(2026-09-20。ユーザー指定)--------------------------------
-- DDR SELECTION のフォルダから選んだ曲だけ、ステージ情報画面の**先頭に版の導入ムービー**を流す。
-- 流れ: 曲決定 → 動画(音つき)が全画面で始まる → DDRSELECTION_INTRO_DELAY 秒後に
--       従来のステージ情報の演出(ドアが閉じる → ジャケット → ステージ名 → SONG INFORMATION)が
--       そのまま始まってプレイへ。**従来の演出は 1 つも省かず、丸ごと後ろへずらすだけ**(2026-09-20 ユーザー判断)。
-- IMPORTANT: 動画の音は OutFox の動画テクスチャでは鳴らない(映像だけ)ので、mp4 から抜いた ogg
--   (Sounds/DDRSelection <skin> Intro.ogg)を ActorSound で同時に鳴らす。置いた mp4 は音声トラックを
--   外してある(万一エンジンが鳴らしても二重にならないように)。ファイル名に "loop" を入れないこと。
-- IMPORTANT: 動画は LoadActor ではなく **絶対パス + FILEMAN:DoesFileExist + s:Load()** で読む
--   (GALAXY の背景と同じ作法。THEME:GetPathB("", "フォルダ/名前") はスラッシュの後に空白が入る形なので使わない)。
-- 素材: BGAnimations/DDRSelection Intro/<skin>.mp4(1280x720 / 60fps / 約 6.7〜7.3 秒)
-- ずらす側は次の 8 ファイル(どれも DDRSelectionIntroDelay() を足すだけ):
--   ScreenStageInformation decorations/default.lua(動画と音の本体もここ)/ Announcer.lua /
--   StageDisplay.lua / ScoreDisplay/default.lua / Doors/{1st,X2,2014,Extreme,SuperNOVA2}.lua
--   (Doors は DOOR_WAIT に足すだけでその版の飾り(ステージ名・バナー・雷・ロゴ)も全部追従する)
DDRSELECTION_INTRO_ENABLE = true   -- false で導入ムービーごと止める(従来どおりの流れに戻る)
DDRSELECTION_INTRO_DELAY  = 4.5
-- IMPORTANT: **動画は Load してから実際に絵が出るまで少し掛かる**(2026-09-20 実機: 音の方が
--   約 1 秒早かった)。音だけこのぶん遅らせて合わせる。**動画側は遅らせられない**
--   (Lua から再生開始時刻を指定する口が無い)。合わなければ**ここだけ**動かす。
--   実測: 1.0 で 0.3〜0.4 秒遅れ → 0.65 でまだ 0.2 秒遅れ(2026-09-20)→ **0.45**。
--   大きくすると音が遅れ、小さくすると音が先行する。
--   2026-09-22: 事前読み込みをドアが閉じた後へ移したら「映像が 0.5 秒速い」(全版)→ 音を 0.45 早め(0)、残り 0.05 は映像を待たせる。
--   2026-10-07: 映像と音が合わない(全版)→ 音を 0.3 秒遅らせる。
DDRSELECTION_INTRO_SOUND_DELAY = 0
-- 映像を動き出させるまでの待ち(秒)。読み込んだ直後は止めておき、この秒数で再生を始める(rate 0 -> 1)。
-- 大きくすると映像が遅れる。音の待ちと合わせて「映像と音のずれ」を決める。
DDRSELECTION_INTRO_MOVIE_DELAY = 0.35

-- ---- 映像と音声の同期(2026-09-20)------------------------------------------
-- IMPORTANT: **固定の待ちでは合わせきれない**(動画がカクつくと、そのぶん映像だけ遅れて
--   ずれが積み上がる。環境によって量も変わる)。そこで**音を基準にして、映像の位置を
--   定期的に合わせ直す**(ゲームプレイで矢印が音楽に追従するのと同じ考え方)。
--
-- 使う API(exe の公開シンボルで実在を確認済み):
--   Sprite:GetTexture()        -> LunaSprite::GetTexture   (0x303260)
--   RageTexture:position(秒)   -> LunaRageTexture::position(0x7d6a20。**setter のみ**)
--   IMPORTANT: **位置を読む口は無い**(getter が無い)。だから「ずれを測って直す」ではなく、
--     **こちらの時計(音を鳴らしてからの経過時間)へ毎回書き込む**。
--
-- IMPORTANT: **既定は 0(同期を切ってある)。1 以上に戻さないこと**(2026-09-20 に実機で確定)。
--   1 秒ごとにシークさせたところ、**動画が高速再生になり途中でループした**。
--   exe を読むと `MovieTexture_ModernFFMPEG::SetPosition`(0x48d7e0)は
--   **`av_seek_frame` をフラグ 5(BACKWARD|ANY)で呼ぶ** = キーフレーム以外にも飛ぶので、
--   そのあと追いつくためにデコード済みのフレームが一気に表示される(= 早送りに見える)。
--   GOP を短くしても解決しなかった。**映像を音へ合わせる手は、この API では成立しない。**
--   ずれは `DDRSELECTION_INTRO_SOUND_DELAY`(音の開始)だけで合わせる。
DDRSELECTION_INTRO_SYNC_EVERY = 0   -- 何秒ごとに合わせ直すか(0 で切る)
DDRSELECTION_INTRO_SYNC_BIAS  = 0.0   -- 映像だけ前後にずらす微調整(+ で映像が先へ進む)    -- 動画の開始から「ドアが閉じ始める」までの秒数。
-- IMPORTANT: 当初 6.0(ユーザー指定)だったが、実機で「ドア閉じが遅く、動画の音が終わったあとの
--   無音が目立つ」となり 4.5 へ(2026-09-20)。ここを起点に従来の演出(ドア -> ジャケット -> ステージ名
--   -> SONG INFORMATION。合計 約 3.5 秒)が動くので、**動画の音(約 7 秒)が鳴っているうちに
--   ひととおり出終わる**のがこの値の狙い。長くすると末尾の無音が伸びる。
local INTRO_DIR = "BGAnimations/DDRSelection Intro/"
local INTRO_EXT = { ".mp4", ".avi", ".mov", ".mkv", ".webm" }
local introCache = {}   -- skin -> { movie = パス or false, sound = パス or false }

local function IntroFor(skin)
	local c = introCache[skin]
	if c then return c end
	c = { movie = false, sound = false }
	pcall(function()
		local dir = THEME:GetCurrentThemeDirectory() .. INTRO_DIR
		for _, ext in ipairs(INTRO_EXT) do
			if FILEMAN:DoesFileExist(dir .. skin .. ext) then
				c.movie = dir .. skin .. ext
				break
			end
		end
		local p = THEME:GetPathS("", "DDRSelection " .. skin .. " Intro", true)
		if p ~= "" then c.sound = p end
	end)
	if not c.movie then Log("導入ムービーが見つかりません: %s%s.*", INTRO_DIR, tostring(skin)) end
	introCache[skin] = c
	return c
end

-- 導入ムービーのフルパス(版スキンでない / 素材が無い なら nil)
function DDRSelectionIntroMovie()
	if not DDRSELECTION_INTRO_ENABLE then return nil end
	local skin = DDRSelectionSkin()
	if not skin then return nil end
	return IntroFor(skin).movie or nil
end

-- 導入ムービーの音(動画が無ければ鳴らさない)
function DDRSelectionIntroSound()
	if not DDRSelectionIntroMovie() then return nil end
	return IntroFor(DDRSelectionSkin()).sound or nil
end

-- ---- DDR SELECTION の背景動画(2026-09-21)------------------------------------
-- DDR SELECTION のフォルダから選んだ曲だけ、専用の背景動画を**全画面**で使う(ユーザー指定)。
-- 置き場: BGAnimations/ScreenGameplay background/DDRSe/<曲フォルダ名>[ (DDR SELECTION)].avi
-- 旧配置 DDRSelection/ も互換用に検索する。Manager の導入先は DDRSe/。
-- IMPORTANT: 曲自身の背景動画(エンジンの BGA)とは**二重に再生しない**。
--   ScreenGameplay underlay.lua が PREFSMAN:SetPreference('SongBackgrounds', false) で切る
--   (このテーマが VideoStage() のときに元から使っている手)。
-- IMPORTANT: DanceStage も出さない(ユーザー指定「動画開始までは黒背景」)。
--   → BGAnimations/ScreenGameplay background/default.lua が黒 + 動画だけを返す。
DDRSELECTION_BGMOVIE_ENABLE = true    -- false で従来どおりの背景に戻る(切り分けの第一手)
local BGMOVIE_DIRS = { "BGAnimations/ScreenGameplay background/DDRSe/", "BGAnimations/ScreenGameplay background/DDRSelection/" }
local BGMOVIE_EXT = { ".avi", ".mp4", ".mov", ".mkv", ".webm" }
local BGMOVIE_CACHE = nil    -- 1 曲につき 1 回だけ解決する(曲が変わったら作り直す)

-- 現在の曲の DDR SELECTION 用背景動画のフルパス(無ければ nil)
function DDRSelectionBackgroundMovie()
	if not DDRSELECTION_ENABLE or not DDRSELECTION_BGMOVIE_ENABLE then return nil end
	DDRSelectionDetect()
	if not DDRSelectionSkin() then return nil end
	local dir = ""
	pcall(function()
		local song = GAMESTATE:GetCurrentSong()
		dir = song and song:GetSongDir() or ""
	end)
	if dir == "" then return nil end
	if BGMOVIE_CACHE and BGMOVIE_CACHE.dir == dir then return BGMOVIE_CACHE.path end
	local name = string.match(dir, "([^/]+)/?$") or ""
	local found = nil
	if name ~= "" then
		-- Prefer the exact folder name. Some supplied movies carry this explicit
		-- suffix although the installed song folder does not (PARANOiA/MAX 300).
		local names = { name }
		local suffix = " (DDR SELECTION)"
		if name:lower():sub(-#suffix) == suffix:lower() then
			names[#names+1] = name:sub(1, -#suffix-1)
		else
			names[#names+1] = name .. suffix
		end
		for _, movieDir in ipairs(BGMOVIE_DIRS) do
			for _, movieName in ipairs(names) do
				local base = THEME:GetCurrentThemeDirectory() .. movieDir .. movieName
				for _, ext in ipairs(BGMOVIE_EXT) do
					local p = base .. ext
					local ok = false
					pcall(function() ok = FILEMAN:DoesFileExist(p) end)
					if ok then found = p break end
				end
				if found then break end
			end
			if found then break end
		end
	end
	BGMOVIE_CACHE = { dir = dir, path = found }
	Trace(TAG .. " 背景動画 " .. (found or ("なし(" .. name .. ")")))
	return found
end

-- 従来の演出をどれだけ後ろへずらすか(秒)。導入ムービーが無ければ 0 = 従来どおり
-- 版スキン中は A3 の JacketSound を鳴らさない(2026-09-20 ユーザー指定「旧 Theme では再生不要」)
function DDRSelectionSuppressJacketSound()
	return DDRSelectionSkin() ~= nil
end

-- ---- ステージ名の発声の時刻(2026-09-20)------------------------------------
-- IMPORTANT: **発声は「ステージ名が画面に出るのと同じ時刻」に鳴らす**(ユーザー指定)。
--   INTRO(= ドアが閉じ始める時刻)に鳴らすと**まだ動画の途中**で早すぎる(4 回目の実機)。
--   下の値は **INTRO からの秒数**で、各版のステージ名が実際に出る時刻に合わせてある:
--     X2         0.6 + 0.25 + 1.0 = 1.85(DDRSELECTION_STAGEIN_TIMING.X2.stage。2026-09-22 に 4.343 から短縮)
--     2014       0.6 + 3.2   = 3.8    (同 ["2014"].delay)
--     SuperNOVA2 0.132               (StageDisplay の fade 分岐。そこから 0.264 でフェードイン)
--     Extreme    0.6 + 0.15 + 0.1 = 0.85 (Doors/Extreme.lua の DOOR_WAIT + BLACK_IN + 0.1)
--     1st        0                   (ステージ名は無く NOW LOADING。DDR 1st Mix に音源も無いので無音)
-- IMPORTANT: **StageDisplay.lua / Doors/<skin>.lua の数値を動かしたら、ここも合わせる。**
--   早い / 遅いの調整はこの表だけを触ること。
-- ステージ名を**発声しない**版(2026-09-21 ユーザー指定)。本家の IR スキンはステージ名を発声しない。
-- ScreenStageInformation decorations/Announcer.lua が見る。表示(_stg フォント)は出したまま。
-- 2026-09-22: Extreme も鳴らさない。借りている DDR SuperNOVA2 の stage N は声だけでなく**約 6 秒の効果音(シャッター音)入り**で、
--   原典 EXTREME のステージ表示にその音は無い(ユーザー指摘)。
--   → 同日、Announcers/DDR Extreme を用意したので Extreme は**発声する**に戻した(声だけの素材)。
-- 2026-09-22: X2 もアナウンサーでは鳴らさない(ドアが閉まる瞬間に 2014 の stage 音声 = 発声入りを鳴らす。DDRSELECTION_STAGEIN_SOUNDS)
DDRSELECTION_NO_STAGE_ANNOUNCE = { ["1st"] = true, X2 = true, ["2014"] = true }
function DDRSelectionSuppressStageAnnounce()
	local skin = DDRSelectionSkin()
	return (skin ~= nil) and (DDRSELECTION_NO_STAGE_ANNOUNCE[skin] == true)
end

DDRSELECTION_ANNOUNCE_AT = {
	X2 = DDRSELECTION_STAGEIN_TIMING.X2.stage,   -- = STAGE_MOTION.X2.delay(2026-09-22)
	["2014"] = DDRSELECTION_STAGEIN_TIMING["2014"].stage,   -- = STAGE_MOTION["2014"].delay(2026-09-23)
	SuperNOVA2 = 2.498,   -- = DDRSELECTION_STAGE_MOTION.SuperNOVA2.delay(2026-09-22: ドアが閉じ切って 1 秒後)
	Extreme = 0.85 + 0.5,   -- 2026-09-24: ステージ名を 0.5 秒遅らせた(Doors/Extreme.lua の STAGE_DELAY)
	["1st"] = 0,
}

-- 発声を鳴らすまでの待ち(画面の頭から数えた秒数)
function DDRSelectionAnnounceDelay()
	local intro = DDRSelectionIntroDelay()
	if intro <= 0 then return 0 end   -- 導入ムービーが無い回は従来どおり(読み込み時に鳴らす)
	local skin = DDRSelectionSkin()
	local at = skin and DDRSELECTION_ANNOUNCE_AT[skin]
	if type(at) ~= "number" or at < 0 then at = 0 end
	return intro + at
end

-- 映像を合わせ直す間隔(0 なら同期しない)
function DDRSelectionIntroSyncEvery()
	if not DDRSelectionIntroMovie() then return 0 end
	local v = DDRSELECTION_INTRO_SYNC_EVERY
	if type(v) ~= "number" or v <= 0 then return 0 end
	return v
end

-- 音を鳴らし始めるまでの待ち(動画の頭とそろえるため)
function DDRSelectionIntroSoundDelay()
	if not DDRSelectionIntroMovie() then return 0 end
	local d = DDRSELECTION_INTRO_SOUND_DELAY
	if type(d) ~= "number" or d < 0 then return 0 end
	return d
end

-- 映像を動き出させるまでの待ち
function DDRSelectionIntroMovieDelay()
	if not DDRSelectionIntroMovie() then return 0 end
	local d = DDRSELECTION_INTRO_MOVIE_DELAY
	if type(d) ~= "number" or d < 0 then return 0 end
	return d
end

-- 版ごとの上乗せ(秒)。導入ムービーのあと、ドアが閉じ始めるのを版ごとに遅らせる。
-- この画面の演出(ドア / NOW LOADING / ステージ名 / 発声)は全部 INTRO 起点なので、
-- ここを足すと**全部そろって**後ろへずれる(ずれて食い違うことはない)。
-- 2026-09-21 ユーザー指定: 1st は 0.5 秒遅く。
-- 2026-09-22 ユーザー指定: X2 は導入ムービーを 0.3 秒長く。
DDRSELECTION_INTRO_DELAY_ADD = { ["1st"] = 1.2, X2 = 0.3 }   -- 2026-10-07: 1st 1.5 -> 1.2(0.3 秒早め)

function DDRSelectionIntroDelay()
	if DDRSelectionIntroMovie() then
		local skin = DDRSelectionSkin()
		return DDRSELECTION_INTRO_DELAY + ((skin and DDRSELECTION_INTRO_DELAY_ADD[skin]) or 0)
	end
	return 0
end

-- ============================================================================
-- 1st-5th フォルダのオプション制限(本家。bemaniwiki で確定 2026-09-21)
-- ============================================================================
-- 本家の挙動(wiki 原文):
--   ・このフォルダの曲でオプション画面を開くと、下の制限が反映された値に**強制的に見える**
--   ・そこで強制オプションを**変更してもプレーには反映されない**
--   ・**変更しなかった**ら、次に別の曲を遊んでもこのフォルダ以前のオプションが引き継がれる
--   ・**変更した**ら、その変更が次に遊ぶ曲へ引き継がれる
--
-- IMPORTANT: だから**行の選択値そのものを書き換えてはいけない**。書き換えると
--   エクスポートで以前のオプションが潰れ、3 つ目の条件に反する。
--   **やるのは「値の見た目」と「プレーで実際に使う値」の 2 つだけ**:
--     見た目 … BGAnimations/ScreenPlayerOptions underlay/options.lua(触っていない行だけ強制値を描く)
--     実効値 … 下の DDRSelectionApplyForcedOptions(ModsLevel_Song)と、
--              Scripts/04 Other.lua の読み出し 5 か所(矢印 / 色 / フィルター / ガイドライン / CONSTANT)
-- IMPORTANT: **ApplyPreferredModifiers を使ってはいけない**(ModsLevel_Preferred =
--   次の曲へ引き継がれる層。フレアでアシストが戻る既知の副作用と同じことが起きる)。
-- IMPORTANT: **ゲージ行は固定しない**(本家ではこのフォルダでも変更可能)。
DDRSELECTION_OPTION_LOCK = { ["1st"] = true }

-- 行名 -> 強制する選択肢(0 始まり)。見た目だけに使う。
-- Speed の 3 は metrics の Speed,4="mod,1x"(= x1)。
DDRSELECTION_FORCED_CHOICE = {
	Speed = 3, Accel = 0, AppearancePlus = 0, Hide = 0, Scroll = 0,
	NoteSkins = 3, ArrowColor = 3, ArrowTypePlay = 1,
	ScreenFilterPlay = 0, GuideLinesPlay = 0, Constant = 0,
}

-- プレーで実際に当てるモディファイア(ModsLevel_Song)。
-- metrics.ini の SpeedDefault / AccelDefault / HideDefault / ScrollDefault と、
-- AppearancePlus の「VISIBLE」に当たるものを並べたもの。
DDRSELECTION_FORCED_MODS = "1x, no randomspeed, no boost, no brake, no wave, no expand, no boomerang, no hidden, no sudden, no stealth, no blink, no randomvanish, no dark, no reverse, no split, no alternate, no cross"

-- オプション画面はステージ情報画面より前なので、判定を取り直す(GaugeNormalOnly と同じ作法)。
-- IMPORTANT: 判定は**曲 / ソートが変わったときだけ**取り直す。
--   オプション画面の行の描画・ガイドライン・毎フレームの当て直しから何度も呼ばれるので、
--   毎回 DDRSelectionDetect を走らせると ACTIVE のログが 1 秒に何行も出る(2026-09-21 実機)。
local OPTION_LOCK_KEY, OPTION_LOCK_VAL = nil, false
function DDRSelectionOptionLock()
	if GAMESTATE:IsCourseMode() then return false end
	local key = tostring(GAMESTATE:GetCurrentSong()) .. "|" .. tostring(GAMESTATE:GetSortOrder())
	if key ~= OPTION_LOCK_KEY then
		pcall(DDRSelectionDetect)
		local skin = DDRSelectionSkin()
		OPTION_LOCK_VAL = (skin ~= nil) and DDRSELECTION_OPTION_LOCK[skin] == true
		OPTION_LOCK_KEY = key
	end
	return OPTION_LOCK_VAL
end

-- F-1(2026-09-24): 位置決め用の「実効リバース」。1st はリバースを強制 OFF(no reverse)なので、
--   IsReverse が ModsLevel_Current の stale な値で true を返しても、常に false(Normal)として扱う。
--   オプションアイコン / Fast/Slow / 難易度バッジの配置はこれを使う(1st は上=Normal 側)。
--   1st 以外(オプション制限なし)は IsReverse そのまま。非 DDR SELECTION も OptionLock=false なので素通り。
function DDRSelectionEffectiveReverse(pn)
	if DDRSelectionOptionLock() then return false end
	return (type(IsReverse) == "function") and IsReverse(pn) or false
end

-- ---- 固定した行の「裏でずれた選択値」を元へ戻す ----
-- オプション画面では固定した行を左右で動かせないようにしている(赤ロック + 押しても戻る)。
-- IMPORTANT: **metrics の list 行(速度 / 動き方 / ステップゾーン / スクロール / 矢印の色)は
--   エンジンが左右で「選択値」も動かし、Lua からはフォーカスしか戻せない**(→ docs/dan-options.md)。
--   放っておくとそのずれた値がエクスポートされ、**次の曲へ引き継がれてしまう**。
-- そこでオプション画面を開いた時点の ModsLevel_Preferred を控え、
-- 曲が始まる前(ステージ情報画面)に**固定した項目だけ**を控えの値へ戻す。
-- Lua の行(見え方 / 矢印 / フィルター / ガイドライン / CONSTANT)は行側で保存しないので対象外。
local LOCK_RESET = "no boost, no brake, no wave, no expand, no boomerang, no dark, no reverse, no split, no alternate, no cross"
local LOCK_WORDS = { "boost", "brake", "wave", "expand", "boomerang", "dark", "reverse", "split", "alternate", "cross" }
DDRSELECTION_PREF_SNAPSHOT = DDRSELECTION_PREF_SNAPSHOT or {}

function DDRSelectionSnapshotPreferred(pn)
	if not DDRSelectionOptionLock() then return end
	if DDRSELECTION_PREF_SNAPSHOT[pn] then return end   -- 同じ曲で開き直しても最初の値を保つ
	local ok, str = pcall(function()
		return GAMESTATE:GetPlayerState(pn):GetPlayerOptionsString("ModsLevel_Preferred")
	end)
	if ok and type(str) == "string" then
		DDRSELECTION_PREF_SNAPSHOT[pn] = str
		Trace(string.format("[DDRSelection] オプションの控え pn=%s %s", tostring(pn), str))
	end
end

function DDRSelectionIsLockedToken(tok)
	local low = string.lower(tok)
	if string.find(low, "^%*?[%d%.]*%s*[%d%.]+x$") then return true end   -- 速度(1.5x / *2 1.5x)
	if string.find(low, "^[cm]%d") then return true end                  -- C400 / M400
	for _, w in ipairs(LOCK_WORDS) do
		if string.find(low, w, 1, true) then return true end
	end
	if NOTESKIN and NOTESKIN.DoesNoteSkinExist then
		local ok, yes = pcall(function() return NOTESKIN:DoesNoteSkinExist(tok) end)
		if ok and yes then return true end
	end
	return false
end

function DDRSelectionRestorePreferred(pn)
	local snap = DDRSELECTION_PREF_SNAPSHOT[pn]
	if not snap then return false end
	DDRSELECTION_PREF_SNAPSHOT[pn] = nil
	local keep = {}
	for tok in string.gmatch(snap, "[^,]+") do
		tok = string.gsub(string.gsub(tok, "^%s+", ""), "%s+$", "")
		if tok ~= "" and DDRSelectionIsLockedToken(tok) then keep[#keep+1] = tok end
	end
	local mods = LOCK_RESET
	if #keep > 0 then mods = mods .. ", " .. table.concat(keep, ", ") end
	local ok = pcall(function() GAMESTATE:ApplyPreferredModifiers(pn, mods) end)
	Trace(string.format("[DDRSelection] 固定した項目を控えへ戻しました pn=%s ok=%s %s", tostring(pn), tostring(ok), mods))
	return ok
end

-- プレー直前に当てる。ModsLevel_Song なので**プロファイルにも次の曲にも残らない**。
-- IMPORTANT: PlayerOptions:FromString は**名指ししたものだけ**を変える(丸ごと組み直さない)ので、
--   ゲージ(bar / battery)やフレアの指定は消えない。
-- プレー中の速度(左右キー)。曲ごとに ScreenStageInformation in.lua で捨てる。
DDRSELECTION_PLAY_XMOD = {}
DDRSELECTION_PLAY_SPEED_STEP = 0.25
DDRSELECTION_PLAY_SPEED_MIN, DDRSELECTION_PLAY_SPEED_MAX = 0.25, 8

-- プレー中の左右キー(SpeedKill.lua の CodeMessageCommand から)。1st-5th で制限中なら true を返し、
-- SpeedKill は自分の処理をしない。
--   ・1x から ±0.25(制限中の素の値 3.75x などからではない)
--   ・倍率は画面に出さない(本家 wiki「ただし倍率は表示されない」)
--   ・**次の曲へ引き継ぐ**(2026-09-22 ユーザー確定)= Preferred にも書く
-- IMPORTANT: Preferred を書くと Song も上書きされるので、直後に強制オプションを当て直す。
function DDRSelectionPlaySpeedStep(pn, delta)
	if not DDRSelectionOptionLock() then return false end
	if delta == 0 then return true end
	local cur = DDRSELECTION_PLAY_XMOD[pn] or 1
	local sp = math.max(DDRSELECTION_PLAY_SPEED_MIN, math.min(cur + delta, DDRSELECTION_PLAY_SPEED_MAX))
	sp = math.floor(sp * 4 + 0.5) / 4
	DDRSELECTION_PLAY_XMOD[pn] = sp
	local ok = pcall(function()
		local ps = GAMESTATE:GetPlayerState(pn)
		-- Option strings do not round-trip every setting (0.5.0 exports battery
		-- life as "4Lives"). Resetting with "default" silently changes LIFE4 to
		-- Bar. Change only the speed; keep the life type, lives and other prefs.
		ps:GetPlayerOptions("ModsLevel_Preferred"):XMod(sp)
	end)
	DDRSelectionApplyForcedOptions(pn, true)
	Trace(string.format("[DDRSelection] プレー中の HS pn=%s -> %gx(Preferred ok=%s)", tostring(pn), sp, tostring(ok)))
	return true
end

function DDRSelectionApplyForcedOptions(pn, quiet)
	if not DDRSelectionOptionLock() then return false end
	local ok = pcall(function()
		-- Legacy native NoteField caches the stage skin while loading. Song/Current
		-- changes alone do not switch its cached column renderers.
		if type(DDRCompatSMFamily)=="function" and DDRCompatSMFamily() and type(ArrowTypePrefix)=="function" then
			GAMESTATE:GetPlayerState(pn):GetPlayerOptions("ModsLevel_Stage"):NoteSkin(ArrowTypePrefix(1) .. "FLAT")
		end
		local po = GAMESTATE:GetPlayerState(pn):GetPlayerOptions("ModsLevel_Song")
		local mods = DDRSELECTION_FORCED_MODS
		-- プレー中に左右キーで変えた速度があればそれ(本家: 楽曲開始時の左右キーで HS 変更は可能)
		local x = DDRSELECTION_PLAY_XMOD[pn]
		if type(x) == "number" then mods = string.gsub(mods, "^1x,", string.format("%gx,", x)) end
		po:FromString(mods)
		pcall(function() po:HiddenOffset(0, 100) end)
		pcall(function() po:SuddenOffset(0, 100) end)
		if type(ArrowTypePrefix) == "function" then po:NoteSkin(ArrowTypePrefix(1) .. "FLAT") end
		-- F-1(2026-09-24): リバース設定時に ① ステップゾーンが下から所定位置へ滑る ② IsReverse が stale で true になる
		--   のを防ぐため、Current にも同じ mods(no reverse 等)を反映する。ModsLevel_Current は保存されないので安全。
		pcall(function()
			local cur = GAMESTATE:GetPlayerState(pn):GetPlayerOptions("ModsLevel_Current")
			cur:FromString(mods)
			cur:HiddenOffset(0, 100)
			cur:SuddenOffset(0, 100)
			if type(ArrowTypePrefix) == "function" then cur:NoteSkin(ArrowTypePrefix(1) .. "FLAT") end
		end)
	end)
	if not quiet then
		Trace(string.format("[DDRSelection] オプション制限 pn=%s ok=%s", tostring(pn), tostring(ok)))
	end
	return ok
end
