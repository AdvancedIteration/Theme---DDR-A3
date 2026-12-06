-- =============================================================
-- 段位認定 BreakTime(曲間の休憩カウントダウン)
-- 置き場所: BGAnimations\ScreenGameplay overlay\CourseTransition\default.lua
-- (ScreenGameplay overlay\default.lua 内の LoadActor("CourseTransition") で読み込まれる)
--
-- 中断は next course song.lua の hold延長(+DAN_BREAK_SECONDS)で行い、
-- ここは「閉じたドアの裏に出す UI・カウント・BGM・スキップ」だけを担当する。
--
-- 依存:
--   Scripts\Dan.lua … IsDanCourse / PickDanBreakBGM / ResetDanBreakBGM / DAN_BREAK_SECONDS
--   Fonts\BreakNumber(白塗り) / Fonts\BreakBorder(縁・色可変)  ※2レイヤー + ゴースト
--   同フォルダ … back.png / updown.png / header.png
--   ScreenWithMenuElements … Graphics/footer, background/gold_background(avi)
--   Sounds … "MenuTimer tick"
-- =============================================================

local SECS = DAN_BREAK_SECONDS or 60

-- 残りが この秒数以下 になったら縁を赤にし、tick音を鳴らす(本家準拠 = 05)
local DAN_DANGER_FROM = 5

-- ---------------- 入場演出(ホワイトアウト → 白からフェードイン) ----------------
-- 曲の最後のステップを踏んでから、ホワイトアウトを始めるまでの余韻(秒)
local DAN_OUTRO_HOLD    = 0.8
-- 画面が真っ白になるまでの時間(秒)
local DAN_WHITEOUT_TIME  = 0.6
-- 白 → BREAK TIME 画面へ抜けるまでの時間(秒)
local DAN_WHITEIN_TIME   = 1.0
-- 白が抜け切ってからカウントダウンを始めるまでの間(秒)
local DAN_COUNT_AFTER_FADE = 0.2

-- ---------------- UI の登場アニメーション ----------------
-- BreakStart は「画面が真っ白になった瞬間」に呼ばれる。そこから即アニメを始めると
-- 白(DAN_WHITEIN_TIME)の下で全部終わってしまい、半透明の立ち上がりもゴーストも見えない。
-- そのため白がある程度抜けるのを待ってからUIを動かし始める。
local UI_ANIM_DELAY = 0.30

-- フッター: 下からスライドインして定位置(従来位置より 20px 上)へ
local FOOTER_Y_OFFSET  = 20    -- 従来位置(SCREEN_BOTTOM-22)から何px上を定位置にするか
local FOOTER_Y         = SCREEN_BOTTOM - 22 - FOOTER_Y_OFFSET
local FOOTER_START_Y   = SCREEN_BOTTOM + 30   -- スライド開始位置(画面外)
local FOOTER_SLIDE_TIME = 0.40

-- 数字 / BREAK TIME ラベルは、フッターがスライド中(定位置に着く前)に出始める
local ELEM_START_DELAY = 0.15
local ELEM_DELAY = UI_ANIM_DELAY + ELEM_START_DELAY

-- ---- カウント数字 ----
-- 1秒ごとに「半透明・小 → 拡大しつつ不透明化 → 保持 → 消失 → 空白」を1サイクル回す。
-- 前の数字が残っていると次のフェードインが見えないため、保持後に必ず消す。
-- 弾む動き(定常を超えるオーバーシュートや上下の跳ね)は入れない。
-- 合計 1.0 秒未満に収めること。
local NUM_REST_ZOOM   = 1.4    -- 定常サイズ
local NUM_INTRO_ZOOM  = 0.40   -- 出現時のサイズ(定常比 = 定常の40%)
local NUM_INTRO_ALPHA = 0.20   -- 出現時の不透明度
local NUM_RISE_TIME   = 0.35   -- 出現 → 定常サイズ・不透明度100% まで
local NUM_HOLD_TIME   = 0.30   -- 到達後、消え始めるまでの保持
local NUM_VANISH_TIME = 0.10   -- 消失にかける時間
local NUM_TOTAL_TIME  = NUM_RISE_TIME + NUM_HOLD_TIME + NUM_VANISH_TIME

-- ゴースト(左右から本体へ「カチッ」とはまる残像)
--
-- IMPORTANT: 2026-09-05 に作り直した(ユーザー指示。**元の等倍縮小に戻さないこと**)。
-- それ以前は本体と**同時に**動き始めていたため、まだ拡大途中の(= 小さい)本体に向かって
-- ゴーストが縮んでいき、**2 つが一緒にズームしている**ように見えていた。
--
-- 今の作りは次の 3 点。
--   1. 縦は動かさない。**常に定常サイズ(実数字が規定サイズになったときの大きさ)**。
--      これが「実数字が規定サイズになる大きさを基準に」の部分。
--   2. 横だけが左右から寄る。**本体が定常サイズに達する瞬間にピタリと重なる**ように
--      逆算して開始する(同時スタートではない)。
--   3. イージングは accelerate = 最後が速い。減速で滑り込むと「はまる」感じが出ない。
local NUM_GHOST_ZOOM_X = 1.55   -- 開始サイズ・横(定常比)。大きいほど遠くから来る
local NUM_GHOST_ZOOM_Y = 1.00   -- 〃 縦。1.00 = 縦は動かさない。上げるとまたズームに見える
local NUM_GHOST_ALPHA = 0.55   -- ゴーストの開始不透明度
local NUM_GHOST_TIME  = 0.30   -- 寄り切るまでの時間。短いほど「カチッ」と鳴る
local NUM_GHOST_LAND_OFFSET = 0 -- 着地を本体の定常到達から何秒ずらすか(+で遅らせる)
local NUM_GHOST_GLOW  = color("1,1,1,0.35")

-- BREAK TIME ラベル: Yのみ伸ばす → 少し置いてXを左右へ展開 → 発光を定着
local HEADER_ZOOM      = 0.7
local HEADER_INTRO_ALPHA = 0.4
local HEADER_Y_TIME    = 0.22
local HEADER_X_TIME    = 0.18
local HEADER_GAP       = 0.05   -- Y伸長 → X展開 の間
local HEADER_GLOW      = color("1,1,1,0.28")

-- ---- 上下帯(updown.png) ----
-- 上は画面上端にぴったり、下は上下反転して下端にぴったり。横は画面幅いっぱい。
-- updown.png は上端でもアルファが約79%の暗褐色グラデーションのため、
-- 暗い背景の上では非常に薄く見える。同じ絵を重ねて濃度を上げる。
--   1 枚 = 上端 約79% / 2 枚 = 約96% / 3 枚 = 約99%
local BAND_HEIGHT_SCALE = 1.0   -- 帯の高さ倍率
local BAND_LAYERS       = 2     -- 重ね枚数(濃さ)。薄くしたいなら 1

-- ---------------- Break中のAnnouncer差し替え ----------------
-- BreakTime 中はエンジンが gameplay comment danger/good/hot/oni 等を鳴らすことがある。
-- ANNOUNCER:SetCurrentAnnouncer() で参照先アナウンサーを一時的に差し替えて黙らせる。
-- "" は「アナウンサー未選択」の意味で、どのファイルも見つからなくなるため無音になる。
-- "" で止まらない環境では Announcers\Silent\ のような空フォルダを作り、
-- ここを "Silent" に変更すれば同じ効果が得られる。
local DAN_SILENT_ANNOUNCER = ""

-- 状態(upvalue)
local active    = false
local ct        = SECS
local lastShown = -1
local lastTick  = -1
local danBgmPath = nil
local danBgmLen  = nil
local bgmElapsed = 0
local bgmStarted = false
local countDelay = 0
local savedAnnouncer = nil

local COL_NORMAL = color("1,0.95,0.2,1")  -- 縁: 60〜06 = 黄
local COL_DANGER = color("1,0.15,0.15,1") -- 縁: 05以下 = 赤

-- Announcer を黙らせる / 元に戻す(何度呼んでも安全)
local function MuteAnnouncer()
	if savedAnnouncer ~= nil then return end
	savedAnnouncer = ANNOUNCER:GetCurrentAnnouncer()
	ANNOUNCER:SetCurrentAnnouncer(DAN_SILENT_ANNOUNCER)
end
local function RestoreAnnouncer()
	if savedAnnouncer == nil then return end
	ANNOUNCER:SetCurrentAnnouncer(savedAnnouncer)
	savedAnnouncer = nil
end

-- 数字1サイクル分の演出。初回(SECS)も毎秒の更新もこれを使う。
-- delay を渡すと、その秒数だけ待ってから始める。
local function PlayNumberIn(parent, txt, delay)
	delay = delay or 0
	for _, name in ipairs({ "NumBorder", "NumFill" }) do
		local n = parent:GetChild(name)
		if n then
			n:settext(txt)
			n:finishtweening():visible(true)
				:y(SCREEN_CENTER_Y)
				:zoom(NUM_REST_ZOOM * NUM_INTRO_ZOOM):diffusealpha(0)
				:sleep(delay)
				:diffusealpha(NUM_INTRO_ALPHA)
				:decelerate(NUM_RISE_TIME):zoom(NUM_REST_ZOOM):diffusealpha(1)
				:sleep(NUM_HOLD_TIME)
				:linear(NUM_VANISH_TIME):diffusealpha(0)
		end
	end
	local gh = parent:GetChild("NumGhost")
	if gh then
		-- 本体が定常サイズに達する時刻(= NUM_RISE_TIME)に着地させる。
		-- 同時スタートにすると「拡大中の本体」に合わせて縮むことになり、
		-- 2 つが一緒にズームしているように見える(作り直し前の症状)。
		local land  = NUM_RISE_TIME + NUM_GHOST_LAND_OFFSET
		local start = math.max(0, land - NUM_GHOST_TIME)
		local run   = math.max(0.01, land - start)
		gh:settext(txt)
		gh:finishtweening():visible(true)
			:y(SCREEN_CENTER_Y):glow(NUM_GHOST_GLOW)
			-- IMPORTANT: zoom() は縦横をまとめて設定するので使わない。
			-- 縦は定常サイズのまま固定し、横だけを左右から寄せる。
			:zoomx(NUM_REST_ZOOM * NUM_GHOST_ZOOM_X)
			:zoomy(NUM_REST_ZOOM * NUM_GHOST_ZOOM_Y):diffusealpha(0)
			:sleep(delay + start)
			:diffusealpha(NUM_GHOST_ALPHA)
			:accelerate(run)
			:zoomx(NUM_REST_ZOOM):zoomy(NUM_REST_ZOOM):diffusealpha(0)
	end
end

-- 任意アクター(無くても落ちない)
local function OptB(cls, file)
	local p = THEME:GetPathB(cls, file, true)
	return (p ~= "") and LoadActor(p) or Def.Actor{}
end
local function OptRel(file)
	return OptB("", "ScreenGameplay overlay/CourseTransition/"..file)
end
local function OptG(cls, file)
	local p = THEME:GetPathG(cls, file, true)
	return (p ~= "") and LoadActor(p) or Def.Actor{}
end

local UPDOWN_PATH = THEME:GetPathB("", "ScreenGameplay overlay/CourseTransition/updown", true)
Trace("[BreakTime] updown = " .. ((UPDOWN_PATH ~= "") and UPDOWN_PATH or "NOT FOUND"))

-- 上下帯。BAND_LAYERS 枚を重ねた ActorFrame として作る(名前は Up / Down)。
local function BandActor(name, isDown)
	local f = Def.ActorFrame{
		Name=name,
		InitCommand=function(s) s:draworder(992):visible(false) end,
	}
	if UPDOWN_PATH == "" then return f end
	for i = 1, BAND_LAYERS do
		f[#f+1] = LoadActor(UPDOWN_PATH)..{
			InitCommand=function(s)
				local w = (s.GetWidth  and s:GetWidth())  or 0
				local h = (s.GetHeight and s:GetHeight()) or 0
				if w > 0 then s:zoomx(SCREEN_WIDTH / w) end
				if h > 0 then
					s:zoomy(isDown and -BAND_HEIGHT_SCALE or BAND_HEIGHT_SCALE)
					local half = (h * BAND_HEIGHT_SCALE) / 2
					s:xy(SCREEN_CENTER_X, isDown and (SCREEN_BOTTOM - half) or (SCREEN_TOP + half))
				end
				if i == 1 then
					Trace(string.format("[BreakTime] band %s: tex=%dx%d screen=%dx%d pos=(%.1f,%.1f) zoom=(%.3f,%.3f)",
						name, w, h, SCREEN_WIDTH, SCREEN_HEIGHT, s:GetX(), s:GetY(), s:GetZoomX(), s:GetZoomY()))
				end
			end,
		}
	end
	return f
end

local UI = { "Background","Back","Up","Down","Header","Footer","NumBorder","NumFill","NumGhost" }
local BREAK_MOVIE_PATH = THEME:GetPathB("ScreenWithMenuElements", "background/gold_background", true)
local movieGeneration = 0
-- Load(nil)後も同じテクスチャが残る環境があるため、キャッシュの識別子も分ける。
-- Load(path, additionalTextureHints)の第2引数は素材のパスを変更しない。
local movieInstance = tostring({}):gsub("%W", "")

local function ReleaseBreakMovie(bg)
	local ok, err = pcall(function()
		bg:Load(nil)
	end)
	if not ok then Trace("[BreakTime] movie release error=" .. tostring(err)) end
end

-- 同一テクスチャの停止状態を持ち越さない。position()は既知のシーク不具合があるため使わない。
local function ResumeBreakMovie(bg, where)
	if not bg then return end
	local ok, err = pcall(function()
		-- 第2引数はRageTextureIDの一部。ファイルが同じでもキャッシュを分離する。
		bg:Load(nil)
		if BREAK_MOVIE_PATH == "" then error("BREAK TIME movie not found") end
		local nextGeneration = movieGeneration + 1
		local hint = "breaktime_" .. movieInstance .. "_" .. nextGeneration
		bg:Load(BREAK_MOVIE_PATH, hint)
		bg:FullScreen():effectclock("timer")
		movieGeneration = nextGeneration
		-- play()とは別の動画フレーム更新許可。再利用時にも明示的に戻す。
		if type(bg.SetDecodeMovie) == "function" then bg:SetDecodeMovie(true) end
		local texture = bg:GetTexture()
		texture:loop(true)
		texture:rate(1)
		bg:play()
	end)
	if not ok then Trace("[BreakTime] movie resume where=" .. where .. " error=" .. tostring(err)) end
end

return Def.ActorFrame{

	-- 段位開始: BGM履歴リセット + スキップ入力登録 + 毎フレーム更新関数
	OnCommand=function(self)
		if not IsDanCourse() then return end
		ResetDanBreakBGM()

		local scr = SCREENMAN:GetTopScreen()
		if scr and scr.AddInputCallback then
			scr:AddInputCallback(function(event)
				if not active then return end
				if event.type == "InputEventType_FirstPress" then
					local b = event.GameButton
					if b == "Start" or b == "Center" or b == "Back" then
						self:queuecommand("BreakSkip")
					end
				end
			end)
		end

		self:SetUpdateFunction(function(s, delta)
			if not active then return end
			-- BGM手動ループ(再生開始後のみ計測)
			if bgmStarted and danBgmLen and danBgmLen > 0 then
				bgmElapsed = bgmElapsed + delta
				if bgmElapsed >= danBgmLen then
					bgmElapsed = bgmElapsed - danBgmLen
					local mm = s:GetChild("BreakMusic")
					if mm then pcall(function() mm:stop() end); pcall(function() mm:play() end) end
				end
			end
			-- カウント始動遅延: 白が抜け切ってから DAN_COUNT_AFTER_FADE 秒後に始動。
			-- 遅延中は登場アニメが走っているので、ここで数字に触れてはいけない。
			if countDelay > 0 then
				countDelay = countDelay - delta
				return
			end
			ct = math.max(0, ct - delta)
			local cur = math.floor(ct)
			if cur ~= lastShown then
				-- 縁の色は「値が変わった時だけ」設定する。
				-- diffuse は alpha も1に戻すため、毎フレーム呼ぶと
				-- 半透明の立ち上がりも消失も効かなくなる。
				local border = s:GetChild("NumBorder")
				if border then
					border:diffuse((cur <= DAN_DANGER_FROM) and COL_DANGER or COL_NORMAL)
				end
				PlayNumberIn(s, string.format("%02d", cur))
				lastShown = cur
			end
			if cur <= DAN_DANGER_FROM and cur ~= lastTick then
				SOUND:PlayOnce(THEME:GetPathS("", "MenuTimer tick"))
				lastTick = cur
			end
			-- 00 を少し見せてからドア演出へ移行
			-- DanBreakToOutro を受けた側がステージアナウンスを鳴らすため、
			-- Announcer の復帰は Broadcast より先に行う。
			if ct <= 0.5 then
				RestoreAnnouncer()
				MESSAGEMAN:Broadcast("DanBreakToOutro")
				s:playcommand("BreakEnd")
			end
		end)
	end,

	-- 曲間(ChangeCourseSongIn)= Break開始。まずホワイトアウトから。
	ChangeCourseSongInMessageCommand=function(self)
		if not IsDanCourse() then return end
		active    = true
		-- 初回(SECS)の演出が消え終わるタイミングと、次の秒(SECS-1)が出るタイミングを揃える。
		-- 初回演出の終了時刻(BreakStart基準) = ELEM_DELAY + NUM_TOTAL_TIME
		-- カウント始動時刻(BreakStart基準)   = DAN_WHITEIN_TIME + DAN_COUNT_AFTER_FADE
		local countStart = DAN_WHITEIN_TIME + DAN_COUNT_AFTER_FADE
		ct = SECS + math.max(0.05, (ELEM_DELAY + NUM_TOTAL_TIME) - countStart)
		countDelay = DAN_OUTRO_HOLD + DAN_WHITEOUT_TIME + countStart
		lastShown = SECS   -- 登場アニメで既に SECS を出しているので再演出しない
		lastTick  = -1
		bgmStarted = false

		-- Break中はエンジンの gameplay comment 系を鳴らさない
		MuteAnnouncer()

		-- このBreak用BGM(重複なし)を選び、ループ長のため尺を取得
		danBgmPath = PickDanBreakBGM()
		danBgmLen  = nil
		local bgm  = self:GetChild("BreakMusic")
		if bgm and danBgmPath then
			pcall(function() bgm:load(danBgmPath); danBgmLen = bgm:get():get_length() end)
		end

		self:playcommand("WhiteOut")
	end,

	-- 余韻 → ホワイトアウト → 白の裏で BreakStart
	WhiteOutCommand=function(self)
		local w = self:GetChild("WhiteFade")
		if w then
			w:finishtweening():visible(true):diffusealpha(0)
				:sleep(DAN_OUTRO_HOLD)
				:linear(DAN_WHITEOUT_TIME):diffusealpha(1)
		end
		self:stoptweening()
			:sleep(DAN_OUTRO_HOLD + DAN_WHITEOUT_TIME)
			:queuecommand("BreakStart")
	end,

	-- スキップ(決定キー)
	BreakSkipCommand=function(self)
		if not active then return end
		RestoreAnnouncer()
		MESSAGEMAN:Broadcast("DanBreakToOutro")
		ct = 0
		self:playcommand("BreakEnd")
	end,

	-- 次曲ロードでも確実に閉じる(保険)
	CurrentSongChangedMessageCommand=function(self)
		if active then self:playcommand("BreakEnd") end
	end,

	-- 表示ON(画面が真っ白になった瞬間に呼ばれる)
	BreakStartCommand=function(self)
		for _, n in ipairs(UI) do
			local a = self:GetChild(n); if a then a:visible(true) end
		end
		-- 背景は白の裏で用意するので即時表示(白のフェードが入場演出を兼ねる)
		local bg = self:GetChild("Background")
		if bg then bg:finishtweening():visible(true):diffusealpha(1) end
		ResumeBreakMovie(bg, "start")

		-- --- フッター: 下から定位置へスライドイン ---
		local ft = self:GetChild("Footer")
		if ft then
			ft:finishtweening():y(FOOTER_START_Y):diffusealpha(0)
				:sleep(UI_ANIM_DELAY)
				:decelerate(FOOTER_SLIDE_TIME):y(FOOTER_Y):diffusealpha(1)
		end

		-- --- カウント数字(初回) ---
		local border = self:GetChild("NumBorder")
		if border then border:finishtweening():stopeffect():diffuse(COL_NORMAL) end
		PlayNumberIn(self, string.format("%02d", SECS), ELEM_DELAY)

		-- --- BREAK TIME ラベル: Yのみ伸長 → 少し置いてX展開 → 発光を定着 ---
		local h = self:GetChild("Header")
		if h then
			h:finishtweening()
				:glow(color("1,1,1,0")):diffusealpha(0)
				:zoomx(HEADER_ZOOM * 0.04):zoomy(0)
				:sleep(ELEM_DELAY)
				:diffusealpha(HEADER_INTRO_ALPHA)
				:linear(HEADER_Y_TIME):zoomy(HEADER_ZOOM)
				:sleep(HEADER_GAP)
				:linear(HEADER_X_TIME):zoomx(HEADER_ZOOM):diffusealpha(1)
				:queuecommand("HeaderGlow")
		end

		-- 白から BREAK TIME 画面へフェードイン。
		-- BGM は白が抜け切ってから鳴らす。
		local w = self:GetChild("WhiteFade")
		if w then
			w:finishtweening():diffusealpha(1)
				:linear(DAN_WHITEIN_TIME):diffusealpha(0)
				:queuecommand("WhiteDone")
		end
		self:stoptweening():sleep(DAN_WHITEIN_TIME):queuecommand("BreakBgmStart")
	end,

	-- BreakTime BGM: 独立チャンネル(ActorSound)で再生。ループは更新関数で尺に合わせ手動。
	BreakBgmStartCommand=function(self)
		if not active then return end
		bgmElapsed = 0
		bgmStarted = true
		local m = self:GetChild("BreakMusic")
		if m then pcall(function() m:play() end) end
	end,

	-- 表示OFF
	BreakEndCommand=function(self)
		active = false
		bgmStarted = false
		-- 念のための保険(通常は Broadcast 直前に復帰済み)
		RestoreAnnouncer()
		-- 白が残っていたら消す
		local w = self:GetChild("WhiteFade")
		if w then w:finishtweening():diffusealpha(0):visible(false) end
		-- 背景は少しフェードして消す(閉じたドアが見え、そこから開く演出につながる)
		local bg = self:GetChild("Background")
		if bg then bg:finishtweening():linear(0.4):diffusealpha(0):queuecommand("ReleaseMovie") end
		for _, n in ipairs(UI) do
			if n ~= "Background" then
				local a = self:GetChild(n); if a then a:finishtweening():visible(false) end
			end
		end
		-- BreakTime BGM(ActorSound)を止める。曲音量のdimも戻す。
		local m = self:GetChild("BreakMusic")
		if m then pcall(function() m:stop() end) end
		pcall(function() SOUND:DimMusic(1, 0.2) end)
	end,

	-- ============ 子アクター(t の配列要素として登録) ============

	-- 背景(金 avi)
	Def.Sprite{
		Name="Background",
		InitCommand=function(s)
			s:draworder(990):diffusealpha(0):visible(false)
		end,
		ReleaseMovieCommand=function(s) s:visible(false); ReleaseBreakMovie(s) end,
	},

	-- 全画面下地
	OptRel("back")..{
		Name="Back",
		InitCommand=function(s) s:FullScreen():draworder(991):visible(false) end,
	},

	-- 上下の帯
	BandActor("Up", false),
	BandActor("Down", true),

	-- BREAK TIME ラベル
	OptRel("header")..{
		Name="Header",
		InitCommand=function(s) s:Center():y(SCREEN_TOP+100):zoom(HEADER_ZOOM):draworder(999):visible(false) end,
		-- 展開が終わった時点で発光を定着させる
		HeaderGlowCommand=function(s) s:finishtweening():glow(HEADER_GLOW) end,
	},

	-- フッター(決定キーでスキップ = gold + 言語 + esum)。既存フッターと同じ構成・zoom(0.667)。
	Def.ActorFrame{
		Name="Footer",
		InitCommand=function(s) s:xy(SCREEN_CENTER_X, FOOTER_Y):draworder(999):visible(false) end,
		OptG("", "ScreenWithMenuElements footer/gold_base")..{
			InitCommand=function(s) s:zoom(0.667):y(11) end,
		},
		OptG("", "ScreenWithMenuElements footer/gold_"..Language().."esum")..{
			InitCommand=function(s) s:zoom(0.667):xy(0.5, 12) end,
		},
	},

	-- カウント数字(2レイヤー): 奥=縁(色可変)/ 手前=白塗り
	LoadFont("BreakBorder")..{
		Name="NumBorder",
		InitCommand=function(s) s:Center():settext(""):diffuse(COL_NORMAL):zoom(NUM_REST_ZOOM):draworder(999):visible(false) end,
	},
	LoadFont("BreakNumber")..{
		Name="NumFill",
		InitCommand=function(s) s:Center():settext(""):diffuse(color("1,1,1,1")):zoom(NUM_REST_ZOOM):draworder(1000):visible(false) end,
	},

	-- ゴースト: 一回り大きい半透明の像が縮んで本体に重なりながら消える
	LoadFont("BreakNumber")..{
		Name="NumGhost",
		InitCommand=function(s) s:Center():settext(""):diffuse(color("1,1,1,1")):diffusealpha(0):zoom(NUM_REST_ZOOM):draworder(1001):visible(false) end,
	},

	-- ホワイトアウト用の白板。BreakTime のどのUIよりも手前に置く。
	Def.Quad{
		Name="WhiteFade",
		InitCommand=function(s)
			s:FullScreen():diffuse(color("1,1,1,1")):diffusealpha(0):draworder(1010):visible(false)
		end,
		WhiteDoneCommand=function(s) s:visible(false) end,
	},

	-- BreakTime BGM(Break開始時に PickDanBreakBGM を load して再生)
	Def.Sound{ Name="BreakMusic" },
}
