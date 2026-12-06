-- 選曲画面の BGM(依頼側)。実体は常駐レイヤーの BGAnimations/_SelectBGM.lua が持つ。
--
-- なぜエンジンの BGM ではないのか(2026-09-10 に exe で確定):
--   ScreenSelectMusic::AfterMusicChange は「SOUND->GetMusicPath()(再生中のファイル)と
--   m_sSampleMusicToPlay(Init 時に THEME:GetPathS で解決した section/sort music のパス)」を
--   バイト比較し、違えば StopMusic する。Lua 音源(Sounds/xxx.lua)を使うと後者が .lua の
--   パスになって絶対に一致せず、ホイールを動かすたびに頭から鳴り直す(実機で確認)。
--   条件で BGM を変えるには、エンジンの選曲 BGM を無音(_silent)に固定し、テーマで鳴らすしかない。
--   エンジン側の無音化は Sounds/ScreenSelectMusic music (loop).redir = _silent
--   (起動時に Scripts/04 Other.lua の SelectMusicBGM() が書く)と、section / sort / random /
--   roulette / course music の各 redir がそれを指すことで成立している。
--   IMPORTANT: random / roulette の redir が _systembgm2 を直接指していると、カテゴリボタンに
--   乗るたびにエンジンがそれを鳴らし、こちらと二重になる(2026-09-10 実機で発生)。
--
-- なぜ実体を画面の外に置くのか(2026-09-10 ユーザー要望):
--   選曲 ⇔ コース / 段位、Single ⇔ Double(SetNewScreen で作り直し)で BGM を途切れさせないため。
--   ここは MESSAGEMAN で頼むだけ。同じ曲が鳴っていれば常駐側が何もしない = 継続。
--
-- 曲の試聴との切り替え(2026-09-10 ユーザー指定):
--   ・曲にカーソルが乗っても、**試聴が始まるまでは鳴らし続ける**。試聴はエンジンが乗ってから
--     SampleMusicDelay(metrics。既定 0.25 秒)後に始めるので、同じ時間だけ待ってから止める(suspend)。
--     その前に曲から外れれば止めずに続ける(曲を素早く通り過ぎるあいだ BGM は切れない)
--   ・曲から外れたら **頭から**鳴らす(resume。止まっていなければ何もしない)
--   ・曲の上で画面に入ったときは paused = true で頼み、鳴らさずに構えてもらう
--
-- 作法:
--   ・鳴らすファイルは Scripts/07 Galaxy.lua の SelectMusicBGMPath()(GALAXY / 通常 / STREAM MODE なら nil)
--   ・IMPORTANT: 依頼は InitCommand ではなく **OnCommand** で送る。この画面は前の画面(Caution 等)の
--     あいだに事前準備(Init)されることがあり、Init で頼むとそこで鳴り始める(2026-09-10 実機で発生)
--   ・OffCommand で release(行き先の画面名を添える。BGM 画面群なら常駐側が止めない)
--   ・作り直し(スタイル切替)で古い実体のメッセージが混ざらないよう、世代番号 SELECT_BGM_GEN で
--     最新の実体だけが suspend / resume を送る
--
-- IMPORTANT: 判定はファイル先頭ではなく命令の中で行う(定義の使い回しで焼き付く既知の罠)。

-- ---- 調整値 ------------------------------------------------------------------
local BGM_ENABLE  = true
local FALLBACK_BGM = "_systembgm2 (loop)"   -- Scripts/07 Galaxy.lua が無いときの従来 BGM
-- 曲に乗ってから止めるまでの秒数。nil なら metrics [ScreenSelectMusic] SampleMusicDelay(= 試聴が始まる時刻)
local PREVIEW_DELAY = nil
local PREVIEW_DELAY_FALLBACK = 0.25
-- 試聴を聞かせないための消音(**保険**)。本体は metrics.ini [ScreenSelectMusic] SampleMusicPreviewMode
-- (Scripts/07 Galaxy.lua の GalaxySampleMusicPreviewModeMetric)で、GALAXY 中は試聴を**始めさせない**。
-- ここは、その metrics が効いていなかったときに音量 0 へ寄せる第 2 の手段としてだけ残す。
-- SOUND:DimMusic(音量, 秒数)は**音楽チャンネルだけ**を下げるので、テーマの ActorSound(BGM)は下がらない。
-- 画面を出るときは DimMusic(1, 0) で解除する。
-- IMPORTANT: **SOUND:DimMusic の第 2 引数は「下げた音量を保つ秒数」**で、フェードの速さではない
--   (2026-09-11 に exe で確定。GameSoundManager::DimMusic / Update)。フェードの速さは
--   **再生中の音自身の FadeOutSeconds**(試聴なら metrics SampleMusicFadeOutSeconds = 1.5 秒)で決まり、
--   保つ秒数が尽きると FadeInSeconds で元の音量へ戻る。さらに新しい音が始まると StartMusic が
--   フェード状態を NONE に戻し、新しい音は音量 1.0 で始まる。
--   → DimMusic では**原理的に頭の一瞬と 1.5 秒のフェードを消せない**(2026-09-10 の
--   「一瞬聞こえてからフェードアウト」はこの仕様どおり)。2026-09-10 の
--   「第 2 引数はフェード時間」という記述は誤りだったので訂正した。
--   毎フレーム呼んでよいのは、DimMusic が音量を書くだけで何も破棄しないから
--   (StopMusic を毎フレーム呼んでゲームを落とした件と対照。下の GuardUpdate 参照)。
local PREVIEW_DIM_SECONDS = 0.06


-- 鳴らすファイル。nil = 鳴らさない(STREAM MODE)
local function ChoosePath()
	if type(SelectMusicBGMPath) == "function" then
		local ok, p = pcall(SelectMusicBGMPath)
		if ok then
			if p == nil or p == "" then return nil end
			if type(p) == "string" then return p end
		end
	end
	if type(StreamingMode) == "function" and StreamingMode() then return nil end
	return THEME:GetPathS("", FALLBACK_BGM)
end

-- GALAXY 中は試聴を鳴らさない(→ Scripts/07 Galaxy.lua)
local function SuppressPreview()
	if type(GalaxySuppressSongPreview) ~= "function" then return false end
	local ok, v = pcall(GalaxySuppressSongPreview)
	return ok and v == true
end

local function PreviewDelay()
	if PREVIEW_DELAY then return PREVIEW_DELAY end
	local v = nil
	pcall(function() v = tonumber(THEME:GetMetric("ScreenSelectMusic", "SampleMusicDelay")) end)
	if v == nil or v < 0 then v = PREVIEW_DELAY_FALLBACK end
	return v
end

local function Send(tbl)
	MESSAGEMAN:Broadcast("SelectBGM", tbl)
end

local t = Def.ActorFrame{ Name = "SelectBGM" }

-- GALAXY 中(Extra / Encore)に曲の試聴を鳴らさないための見張り。
--
-- IMPORTANT: **子アクターに載せてはいけない。** t は名前付きフィールドと関数を持つので、
--   配列の子を混ぜるとエンジンが生成せず、コマンドが 1 度も走らない(2026-09-10 に踏んだ。
--   試聴の頭が聞こえたまま音量も下がらなかった)。→ CLAUDE.md「Def.ActorFrame の子は…」
-- IMPORTANT: **sleep + queuecommand でもいけない。** 曲が変わるたびに t が stoptweening() するので
--   待ちが消える。ActorFrame の SetUpdateFunction なら消えない。
--
-- やることは 1 つだけ。**音楽チャンネルの音量を 0 に保つ**(DimMusic)。
-- 2026-09-11 からは metrics の SampleMusicPreviewMode が試聴を始めさせないので、通常ここで下げる対象は
-- 画面 BGM 代わりの無音(_missing.ogg)だけ。metrics が効いていない場合の保険として残している。
-- DimMusic は音楽チャンネルだけを下げるので、テーマの ActorSound(BGM)は下がらない。
local guard   = false   -- 見張り中か
local dimming = false   -- 自分が音量を下げたか(下げたときだけ戻す)

-- IMPORTANT: **ここで SOUND:StopMusic() を呼んではいけない**(2026-09-10 にゲームを落とした)。
--   毎フレーム呼んでいたところ、スタイル切替(画面の作り直し)の最中に
--   EXCEPTION_ACCESS_VIOLATION でクラッシュした。スタックは
--     RageSound::GetPositionSeconds <- GameSoundManager::Update <- GameLoop::RunGameLoop
--   エンジンが再生中の音を読んでいる最中に、こちらがその音を破棄していた。
--   消音は DimMusic(音量 0)だけで足りる。あちらは音量を書くだけで何も壊さない。
local function GuardUpdate(self, dt)
	if not guard then return end
	dimming = true
	pcall(function() SOUND:DimMusic(0, PREVIEW_DIM_SECONDS) end)
end

local function GuardStop()
	guard = false
	if not dimming then return end
	dimming = false
	pcall(function() SOUND:DimMusic(1, 0) end)
end

-- 状態は訪問ごとに作り直す(OnCommand。事前準備の Init では何も頼まない)
local S = nil

local function Live()
	return S ~= nil and S.active and S.claimed and S.gen == SELECT_BGM_GEN
end

t.InitCommand = function(self)
	S = { gen = nil, active = false, claimed = false }
	GuardStop()
end

-- 画面が実際に始まった時点で頼む。曲の上なら鳴らさずに構えてもらう。
t.OnCommand = function(self)
	if not BGM_ENABLE then return end
	SELECT_BGM_GEN = (tonumber(SELECT_BGM_GEN) or 0) + 1
	local onSong = (GAMESTATE:GetCurrentSong() ~= nil)
	-- IMPORTANT: GALAXY 中は曲の上で入場しても鳴らす(試聴を止めるので構える必要が無い)。
	-- ここで paused = true にすると Extra の選曲画面が無音のままになる。
	local suppress = SuppressPreview()
	S = { gen = SELECT_BGM_GEN, active = true, claimed = true }
	if not SELECT_BGM_PLAYER_READY then
		Trace("[SelectBGM:client] 常駐プレイヤー(_SelectBGM.lua)が居ません。再起動が要ります")
	end
	self:stoptweening()
	Send({ op = "claim", path = ChoosePath(), who = "ScreenSelectMusic", paused = onSong and not suppress })
	-- IMPORTANT: 曲の上で始まったときは、ここで試聴待ちの予約を仕掛ける。コース画面から戻ると
	-- CurrentSongChanged が OnCommand より先に届いて弾かれ、以後は届かないことがある
	-- (2026-09-10 実機ログ live=false)。同じ曲が鳴り続けている(継続)場合を止めるため。
	if suppress then
		-- 入場した瞬間から見張る(試聴が始まる前から音量を 0 にしておく)
		guard, dimming = true, true
		pcall(function() SOUND:DimMusic(0, PREVIEW_DIM_SECONDS) end)
		self:SetUpdateFunction(GuardUpdate)
		return
	end
	if onSong then
		self:sleep(PreviewDelay()):queuecommand("PreviewStart")
	end
end

-- 曲に乗った: 試聴が始まる時刻まで待ってから止める。外れた: 頭から(止まっていなければ何もしない)。
t.CurrentSongChangedMessageCommand = function(self)
	local live = Live()
	if not live then return end
	if SuppressPreview() then return end   -- 見張りが受け持つ。suspend も resume も送らない
	self:stoptweening()
	if GAMESTATE:GetCurrentSong() then
		local d = PreviewDelay()
		self:sleep(d):queuecommand("PreviewStart")
	else
		Send({ op = "resume", who = "ScreenSelectMusic" })
	end
end

t.PreviewStartCommand = function(self)
	if not Live() then return end
	if not GAMESTATE:GetCurrentSong() then return end
	if SuppressPreview() then return end   -- 見張りが受け持つ
	Send({ op = "suspend", who = "ScreenSelectMusic" })
end

t.OffCommand = function(self)
	GuardStop()
	if not S or not S.active then return end
	S.active = false
	self:stoptweening()
	-- IMPORTANT: GALAXY 中は release を送らない(2026-09-10 ユーザー報告)。
	--   OffCommand は「決定した瞬間」= 退場アニメーションの開始で飛ぶので、ここで止めると
	--   通常プレー(エンジンの試聴が次の画面まで鳴り続ける)より 2 秒ほど早く音が切れる。
	--   常駐側は ScreenChanged の保険で「最前面が BGM 画面群でなくなったとき」に止めるので、
	--   送らなければ**画面が実際に切り替わるまで**鳴り続ける。
	if SuppressPreview() then
		return
	end
	local nextName = nil
	pcall(function() nextName = SCREENMAN:GetTopScreen():GetNextScreenName() end)
	Send({ op = "release", next = nextName, who = "ScreenSelectMusic" })
end

-- GALAXY 中は音楽チャンネルを音量 0 に保つ(試聴の頭出しを聞かせない)。
-- IMPORTANT: 本体(t)とは別のアクターに置く。t は曲が変わるたびに stoptweening() するので、
--   同じアクターに載せると掛け直しの待ちが消えてしまう。
return t
