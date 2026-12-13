local t = Def.ActorFrame{}

-- DDR SELECTION の導入ムービー(2026-09-20。→ docs/ddr-selection.md)。
-- 版フォルダ(1st - 5th / MAX - EXTREME / SuperNOVA / X / 2013-)から選んだ曲だけ、
-- この画面の先頭に版の導入ムービーを全画面で流し、**従来の演出を丸ごと INTRO 秒だけ後ろへずらす**。
-- IMPORTANT: ずらすのはこのファイルだけではない。Announcer.lua / StageDisplay.lua /
--   ScoreDisplay/default.lua / Doors/<skin>.lua も同じ DDRSelectionIntroDelay() を足している。
--   秒数を変えるときは Scripts/07 DDRSelection.lua の DDRSELECTION_INTRO_DELAY を触ること。
-- IMPORTANT: 判定(DDRSelectionDetect)はこのファイルの先頭で行う。Doors/default.lua も呼ぶが、
--   このファイルの上の方(音のアクター)は Doors より先に定義されるので、ここで先に確定させる。
if type(DDRSelectionDetect) == "function" then pcall(DDRSelectionDetect) end
local INTRO = 0
local INTRO_MOVIE, INTRO_SOUND = nil, nil
if type(DDRSelectionIntroDelay) == "function" then
	local ok, d = pcall(DDRSelectionIntroDelay)
	if ok and type(d) == "number" then INTRO = d end
	if INTRO > 0 then
		local ok2, m = pcall(DDRSelectionIntroMovie); if ok2 then INTRO_MOVIE = m end
		local ok3, v = pcall(DDRSelectionIntroSound); if ok3 then INTRO_SOUND = v end
	end
end

-- 2026-09-12: Extra / Encore の演出モード(StageDisplay.lua と同じ規則)。
--   "flare"  = フレアゲージで Extra / Encore に来た … ATTACK! FLARE GAUGE + FlareExtra.ogg
--   "encore" = フレアでない Encore Extra … 画像と音は従来、動きだけ新しい
--   "normal" = それ以外(従来どおり)
-- IMPORTANT: 判定は「これから遊ぶ段」なので ManualExtraStageLevel をそのまま見る(→ docs/extra-stage.md)。
local function StageInfoMessageMode()
	if GAMESTATE:IsCourseMode() then return "normal" end
	local lv = tonumber(ManualExtraStageLevel) or 0
	-- DDR SELECTION の版スキン中は A3 の Extra / Encore の演出(ATTACK! FLARE GAUGE / ENCORE EXTRA)を出さず、
	-- 版のステージ名に任せる(2026-09-30 ユーザー指定)。StageDisplay.lua にも同じ判定がある。**片方だけ直さないこと。**
	if lv >= 1 and type(DDRSelectionSkin) == "function" and DDRSelectionSkin() then return "normal" end
	if lv >= 1 and FlareMode ~= nil then return "flare" end
	if lv == 2 then return "encore" end
	return "normal"
end
local MSG_MODE = StageInfoMessageMode()
local JACKET_HOLD_NEW = 1.3   -- 新モードでジャケットを見せている時間(従来 0.7)。画面の尺がこの分伸びる
-- 火の粉(フレアのときだけ)。**ジャケットの後ろ**のレイヤー(2026-09-12 ユーザー: 本家はジャケットの後ろ)で、
-- ステージ名の帯(BROWN)の最終位置と同じ範囲に出し、ドアが開く(画面が終わる)まで出しっぱなし。
-- 素材 _shared/message/embers (stretch).png(642x362、ドアの lines と同じ比率に無数の細かな粒。PIL 生成)。
-- 帯の画面上の位置・大きさは StageDisplay の親(xy 140,80 / zoom 0.667)を掛けて求める。
local EMBER_ENABLE       = true
local EMBER_ZOOM         = 0.667                 -- StageDisplay の親の zoom
local EMBER_X            = 140 + SCREEN_CENTER_X * EMBER_ZOOM        -- 帯の中心(画面座標)
local EMBER_Y            = 80 + (SCREEN_CENTER_Y + 10) * EMBER_ZOOM
local EMBER_W, EMBER_H   = 1278 * EMBER_ZOOM, 318 * EMBER_ZOOM      -- 帯(BROWN)と同じ大きさ
local EMBER_ALPHA        = 0.6    -- 濃さ
local EMBER_START        = 0.12   -- 出始め(秒。文字が横幅いっぱいで止まった頃 = StageDisplay の ATTACK_WIDE_IN)
local EMBER_IN           = 0.25   -- 出始めのフェード(秒)
local EMBER_SCROLL_V     = 1.65   -- 上へ流れる速さ(テクスチャ座標/秒)。1.10 の 1.5 倍(2026-09-12 ユーザー)
local EMBER_SCROLL_U     = 0.03   -- 横のゆらぎ(テクスチャ座標/秒)
local EMBER_REPEAT_X     = 2.0    -- 横方向にテクスチャを何枚並べるか
local EMBER_REPEAT_Y     = 0.88   -- 縦(318 / 362 = 粒が原寸)
local EMBER_FADE_TB      = 0.30   -- 上下の縁を溶かす割合(fadetop / fadebottom)
local EMBER_FLICKER      = 0.06   -- 明滅の周期(秒)
t[#t+1] = Def.Quad{
	InitCommand=function(s) s:FullScreen():diffusecolor(Color.Black):diffusealpha(1) end,
};

-- 導入ムービー本体。0 秒から全画面で流し、INTRO 秒後に始まる従来の演出(ドア)に覆われる。
-- 音は動画から抜いた ogg(動画テクスチャは映像だけで音が出ない)。
-- IMPORTANT: この画面の長さは子の tween で決まる(_fallback の WaitForChildrenBeforeTweeningOut)。
--   従来の演出が丸ごと INTRO 秒ずれるので尺は自動で伸びる。ここの sleep は動画が途中で切れないための保険。
if INTRO_MOVIE then
	-- IMPORTANT: 動画のアクターを**ファイル内の local に控える**(同期のため)。
	--   BGAnimation は使い回されるので、InitCommand で毎回入れ直す。
	-- IMPORTANT: **宣言は同期のクロージャを作るより前**に置くこと(Lua のローカルは
	--   宣言前に作ったクロージャからは見えず、グローバル扱いで nil になる)。
	local INTRO_MOVIE_ACTOR = nil
	-- ITGmania uploads no movie frames while rate=0. Keep its unfilled
	-- texture hidden through the pause and a short upload allowance.
	-- This is a bounded visual trial, not a decoded-frame readiness signal.
	local ITG_FIRST_FRAME_GUARD = type(ProductFamily)=="function" and ProductFamily()=="ITGmania"
	local firstFrameDelay = ITG_FIRST_FRAME_GUARD and 0.08 or 0
	-- 映像を動き出させるまでの待ち(Scripts の DDRSELECTION_INTRO_MOVIE_DELAY)。読み込んだ直後は rate 0 で止めておく
	local mdelay = 0
	if type(DDRSelectionIntroMovieDelay) == "function" then
		local okm, d = pcall(DDRSelectionIntroMovieDelay)
		if okm and type(d) == "number" then mdelay = d end
	end
	local function MovieRate(s, r)
		pcall(function() local tex = s:GetTexture(); if tex and tex.rate then tex:rate(r) end end)
		if type(ProductFamily)=="function" and ProductFamily()=="ITGmania" then
			Trace("[MovieCompat] intro rate="..tostring(r).." delay="..tostring(mdelay).." movie="..tostring(INTRO_MOVIE))
		end
	end
	t[#t+1] = Def.Sprite{
		InitCommand=function(s) s:Center(); INTRO_MOVIE_ACTOR = s end,
		OnCommand=function(s)
			local loadStart=GetTimeSinceStart()
			if ITG_FIRST_FRAME_GUARD then s:diffusealpha(0) end
			s:Load(INTRO_MOVIE)
			if type(ProductFamily)=="function" and ProductFamily()=="ITGmania" then
				Trace("[MovieCompat] intro loadSeconds="..tostring(GetTimeSinceStart()-loadStart).." movie="..tostring(INTRO_MOVIE))
			end
			s:FullScreen()
			if s.SetSecondsIntoAnimation then pcall(function() s:SetSecondsIntoAnimation(0) end) end
			if mdelay > 0 then
				MovieRate(s, 0)
				s:sleep(mdelay):queuecommand("IntroMoviePlay")
				if ITG_FIRST_FRAME_GUARD then s:sleep(firstFrameDelay):queuecommand("IntroMovieReveal") end
				s:sleep(math.max(0, INTRO + 1.0 - mdelay - firstFrameDelay))
			else
				if ITG_FIRST_FRAME_GUARD then
					s:sleep(firstFrameDelay):queuecommand("IntroMovieReveal")
				end
				s:sleep(math.max(0, INTRO + 1.0 - firstFrameDelay))
			end
		end,
		IntroMoviePlayCommand=function(s) MovieRate(s, 1) end,
		IntroMovieRevealCommand=function(s)
			if not ITG_FIRST_FRAME_GUARD then return end
			-- Alpha setters target the last queued tween. The remaining hold
			-- would otherwise stay transparent until the intro has finished.
			s:stoptweening():diffusealpha(1)
			s:sleep(math.max(0, INTRO + 1.0 - mdelay - firstFrameDelay))
			Trace("[MovieFirstFrame] intro reveal allowance="..firstFrameDelay.." movie="..tostring(INTRO_MOVIE))
		end,
	};
	if INTRO_SOUND then
		-- IMPORTANT: **動画は Load から実際に出るまで少し掛かる**ので、音だけ待ってから鳴らす
		-- (2026-09-20 実機: 音が約 1 秒早かった)。値は Scripts の DDRSELECTION_INTRO_SOUND_DELAY。
		local sdelay = 0
		if type(DDRSelectionIntroSoundDelay) == "function" then
			local okd, d = pcall(DDRSelectionIntroSoundDelay)
			if okd and type(d) == "number" then sdelay = d end
		end
		t[#t+1] = Def.Sound{
			File = INTRO_SOUND,
			OnCommand = function(s)
				if sdelay > 0 then s:sleep(sdelay) end
				s:queuecommand("IntroPlay")
			end,
			IntroPlayCommand = function(s) s:play() end,
		};

		-- ---- 映像を音に追従させる(2026-09-20)----------------------------------
		-- IMPORTANT: **動画がカクつくと映像だけ遅れて、ずれが積み上がる**(固定の待ちでは直らない)。
		--   音を基準にして、映像の位置を SYNC_EVERY 秒ごとに書き直す。
		--   位置を**読む**口は無いので、ずれを測るのではなく**こちらの時計を書き込む**。
		-- IMPORTANT: 毎フレームの見張りは **`Def.ActorFrame`** に載せる
		--   (`Def.Actor` の SetUpdateFunction は存在せず、黙って動かない)。
		local severy = 0
		if type(DDRSelectionIntroSyncEvery) == "function" then
			local oks, v = pcall(DDRSelectionIntroSyncEvery)
			if oks and type(v) == "number" then severy = v end
		end
		if severy > 0 then
			local bias = DDRSELECTION_INTRO_SYNC_BIAS
			if type(bias) ~= "number" then bias = 0 end
			t[#t+1] = Def.ActorFrame{
				InitCommand = function(self)
					local clock, next_at, done = 0, 0, false
					self:SetUpdateFunction(function(_, dt)
						if done then return end
						clock = clock + (dt or 0)
						-- 音が鳴り始めるまでは何もしない
						local pos = clock - sdelay
						if pos < 0 or pos < next_at then return end
						next_at = pos + severy
						local mv = INTRO_MOVIE_ACTOR
						if mv == nil then return end
						local ok = pcall(function()
							local tex = mv:GetTexture()
							if tex and tex.position then tex:position(pos + bias) end
						end)
						if not ok then
							-- GetTexture / position が無い環境。1 回だけ知らせて以後やめる
							done = true
							Trace("[DDRSelection] 映像の同期ができないので従来どおり(固定の待ち)")
						end
					end)
				end,
			};
			Trace(string.format("[DDRSelection] 映像を音へ同期 %.2f 秒ごと(音の待ち %.2f / ずらし %.2f)",
				severy, sdelay, bias))
		end
	end
	Trace("[DDRSelection] 導入ムービー " .. tostring(INTRO_MOVIE) .. " 音=" .. tostring(INTRO_SOUND) .. " 遅延=" .. tostring(INTRO))
end

t[#t+1] = Def.ActorFrame{
	OnCommand=function(s) s:sleep(INTRO):queuecommand("Play") end,
	PlayCommand=function(s)
		-- 鳴らす瞬間に判定し直す(BGAnimation の定義が使い回されてもステージごとに正しくなるように)
		if INTRO > 0 then
			-- DDR SELECTION の導入ムービーの回は A3 の StageSound を鳴らさない(2026-09-22 ユーザー指定)
		elseif type(DDRSelectionSuppressStageSound) == "function" and DDRSelectionSuppressStageSound() then
			-- DDR SELECTION の版によっては効果音なし(Extreme)
		elseif StageInfoMessageMode() == "flare" and THEME:GetPathS("", "FlareExtra", true) ~= "" then
			SOUND:PlayOnce(THEME:GetPathS("", "FlareExtra"))
		else
			SOUND:PlayOnce(THEME:GetPathS("ScreenStageInformation","StageSound"))
		end
	end,
};

t[#t+1] = Def.ActorFrame{
	OnCommand=function(s)
		-- 版によってはドアを遅らせる(DDRSELECTION_DOOR_DELAY_ADD。SuperNOVA2 = 0.7)。音も同じだけずらす
		local add = 0
		if type(DDRSelectionDoorDelayAdd) == "function" then
			local ok, d = pcall(DDRSelectionDoorDelayAdd)
			if ok and type(d) == "number" then add = d end
		end
		-- 効果音だけを遅らせる版(DDRSELECTION_DOOR_SOUND_DELAY_ADD。2026-09-23: 2014 = 0.2)
		if type(DDRSelectionDoorSoundDelayAdd) == "function" then
			local ok, d = pcall(DDRSelectionDoorSoundDelayAdd)
			if ok and type(d) == "number" then add = add + d end
		end
		s:sleep(INTRO + 0.3 + add):queuecommand("Play")
	end,
	PlayCommand=function(s)
		-- 版によっては複数の音を同時に鳴らす(SuperNOVA2 = A3 のドア閉音 + ShutterSE。DDRSelectionStageInDoorSounds)
		if type(DDRSelectionStageInDoorSounds) == "function" then
			local ok, list = pcall(DDRSelectionStageInDoorSounds)
			if ok and type(list) == "table" and #list > 0 then
				for _, p in ipairs(list) do SOUND:PlayOnce(p) end
				return
			end
		end
		-- DDR SELECTION の版スキン中はその版のドア音(Sounds/DDRSelection <skin> DoorClose)。無ければ従来
		local snd = nil
		if type(DDRSelectionDoorSkin) == "function" and type(DDRSelectionSoundPath) == "function" then
			local ok, skin = pcall(DDRSelectionDoorSkin)
			if ok and skin then
				local ok2, p = pcall(DDRSelectionSoundPath, "DoorClose")
				if ok2 and type(p) == "string" then snd = p end
			end
		end
		SOUND:PlayOnce(snd or THEME:GetPathS("","DoorClose"))
	end,
};

-- DDR SELECTION の版ごとの音(Scripts の DDRSELECTION_STAGEIN_SOUNDS。INTRO からの秒数ごとに同時に鳴らす)。
-- 2026-09-22(X2): ドアが閉まる瞬間に DONK + 2014 の stage 音声、ハイスコアが出るときに _swoosh in
do
	local list = nil
	if INTRO > 0 and type(DDRSelectionStageInSounds) == "function" then
		local ok, l = pcall(DDRSelectionStageInSounds)
		if ok and type(l) == "table" then list = l end
	end
	for _, e in ipairs(list or {}) do
		t[#t+1] = Def.Actor{
			OnCommand=function(s) s:sleep(INTRO + (e.at or 0)):queuecommand("Play") end,
			PlayCommand=function(s) for _, p in ipairs(e.paths or {}) do SOUND:PlayOnce(p) end end,
		}
	end
end

-- JacketSound。ATTACK! FLARE GAUGE の演出(フレアで Extra / Encore)のときは鳴らさない(2026-09-12 ユーザー指定)
t[#t+1] = Def.ActorFrame{
	OnCommand=function(s) s:sleep(INTRO + 1.55):queuecommand("Play") end,
	PlayCommand=function(s)
		local top=SCREENMAN:GetTopScreen()
		if not top or top:GetName()~='ScreenStageInformation' then return end
		if StageInfoMessageMode() == "flare" then return end
		-- DDR SELECTION の版スキン中は A3 の JacketSound を鳴らさない(2026-09-20 ユーザー指定)
		if type(DDRSelectionSuppressJacketSound) == "function" and DDRSelectionSuppressJacketSound() then return end
		SOUND:PlayOnce(THEME:GetPathS("ScreenStageInformation","JacketSound"))
		Trace('[StageInformationAudio] played JacketSound on ScreenStageInformation')
	end,
};

-- ステージ名の発声。導入ムービーがあるときだけ、Announcer.lua が預けた内容を INTRO 秒後に鳴らす
--(= 従来の演出と同じ流れ。動画の頭では鳴らさない)。INTRO が 0 なら Announcer.lua が読み込み時に鳴らし済み。
-- IMPORTANT: 遅延させるときは `SOUND:PlayAnnouncer` が鳴らないので、Announcer.lua 側が
--   フォルダを自分で読んで `SOUND:PlayOnce` する。→ 同ファイルの IMPORTANT
if INTRO > 0 then
	t[#t+1] = Def.ActorFrame{
		OnCommand=function(s)
			-- IMPORTANT: 待ちは INTRO ではなく **ステージ名が出る時刻**(版ごと)。
			-- 値は Scripts の DDRSELECTION_ANNOUNCE_AT。早い / 遅いはそこだけ触る。
			local at = INTRO
			if type(DDRSelectionAnnounceDelay) == "function" then
				local oka, d = pcall(DDRSelectionAnnounceDelay)
				if oka and type(d) == "number" and d > 0 then at = d end
			end
			s:sleep(at):queuecommand("Play")
		end,
		PlayCommand=function(s)
			if type(DDRSelectionPlayStageAnnounce) == "function" then DDRSelectionPlayStageAnnounce() end
		end,
	};
end

t[#t+1] = LoadActor("Doors");

-- 火の粉(ジャケットより前に足す = ジャケットの後ろに描かれる)。消さない(ドアが開くまで)
if MSG_MODE == "flare" and EMBER_ENABLE and THEME:GetPathG("", "_shared/message/embers", true) ~= "" then
	t[#t+1] = Def.Sprite{
		Texture=THEME:GetPathG("", "_shared/message/embers"),
		InitCommand=function(self)
			self:xy(EMBER_X, EMBER_Y):zoomto(EMBER_W, EMBER_H):blend(Blend.Add):diffusealpha(0)
			self:customtexturerect(0, 0, EMBER_REPEAT_X, EMBER_REPEAT_Y)
			self:texcoordvelocity(EMBER_SCROLL_U, EMBER_SCROLL_V)
			self:fadetop(EMBER_FADE_TB):fadebottom(EMBER_FADE_TB)
			self:diffuseshift():effectcolor1(color("1,1,1,1")):effectcolor2(color("1,1,1,0.7")):effectperiod(EMBER_FLICKER)
		end,
		OnCommand=function(self)
			self:sleep(INTRO + EMBER_START):linear(EMBER_IN):diffusealpha(EMBER_ALPHA)
		end,
	}
end


-- DDR SELECTION の版スキン中のジャケット演出(→ docs/ddr-selection.md「段階 2b-3」)。
-- X2 は走査線状に現れる枠が無く、**黒い板 + ジャケットが zoom 4 → 1 で飛び込み、加算合成の複製が 1 → 1.15 に広がって消える**。
-- 出る時刻(1.85 秒)と保持時間は A3 のまま。数値は JK_* に集約。
local JK_SKIN = (type(DDRSelectionSkin) == "function") and DDRSelectionSkin() or nil
-- board 方式(X2 / 2014 の Inori 版原典): 黒い板 + ジャケットが zoom 4 から飛び込む。寸法は原典(1280x720)x 0.667、時刻は原典 + 0.6(ドアが閉じ始める時刻)
--   X2  : 板 464 / ジャケット 460 を cy-20 に。1.455 秒で zoom 4 → 0.75(0.15 秒)→ 1(0.1 秒)。加算複製が 0.5 で出て 0.3 秒で zoom 1.4 へ広がり消える
--   2014: 板 326 / ジャケット 320 を中央に。1.9 秒で zoom 4 → 1(0.2 秒)。複製なし
local JK_BOARD_DIM = {
	X2     = { size = 460 * 0.667, pad = 4 * 0.667, y = -20 * 0.667, at = INTRO + 0.6 + 1.455, sec1 = 0.15, z1 = 0.75, sec2 = 0.1, flash = true,  hold = 2.7 },
	["2014"] = { size = 320 * 0.667, pad = 6 * 0.667, y = 0,           at = INTRO + 0.6 + 1.9,   sec1 = 0.2,  z1 = 1,    sec2 = 0,   flash = false, hold = 1.6, qy = -12 },   -- qy: 板をジャケットと同じ位置に(親が +12)
}
-- 時刻を Scripts の DDRSELECTION_STAGEIN_TIMING で持つ版(2026-09-22: X2)は at と hold をそこから決める。
-- hold = 飛び込みが終わってから画面が終わる(= ドアが開く)まで。この画面の尺はこの tween で決まる
do
	local T = (type(DDRSelectionStageInTiming) == "function") and DDRSelectionStageInTiming(JK_SKIN) or nil
	local B = JK_SKIN and JK_BOARD_DIM[JK_SKIN]
	if T and B then
		B.at = INTRO + T.jacket
		B.hold = math.max(0, T.open - T.jacket - B.sec1 - B.sec2)
	end
end
-- ステージ名をジャケットより手前に描く版(2026-09-22 ユーザー指摘: X2 はステージ名がジャケットの後ろに隠れていた)
-- 2026-09-23: 2014 も同じ(ユーザー指摘)
local STAGE_OVER_JACKET = { X2 = true, ["2014"] = true }
local STAGE_ON_TOP = (JK_SKIN ~= nil) and STAGE_OVER_JACKET[JK_SKIN] == true
local JK_X2 = (JK_SKIN == "X2")
-- 1st: ジャケットの代わりに CD 画像(無ければ何も出さない)。枠も黒い板も出さない(→ Scripts/07 DDRSelection.lua DDRSelectionJacket)
local JK_MODE, JK_CD = "a3", nil
if type(DDRSelectionJacket) == "function" then
	local ok, m, p = pcall(DDRSelectionJacket, GAMESTATE:GetCurrentSong())
	if ok then JK_MODE, JK_CD = m, p end
end
local JK_CDMODE = (JK_MODE == "cd")
local JK_BOARD = (JK_MODE == "board") and JK_BOARD_DIM[JK_SKIN] or nil
JK_X2 = (JK_BOARD ~= nil)     -- 走査線の枠を出さない(旧 X2 分岐を board に流用)
if JK_CDMODE then Trace("[DDRSelection] ジャケットは CD 画像 " .. tostring(JK_CD)) end
if JK_BOARD then Trace("[DDRSelection] ジャケットは board 方式 skin=" .. tostring(JK_SKIN)) end
-- CD の出入り(2026-09-17 ユーザー指定): シャッターが閉まり始める(Doors/1st.lua の DOOR_WAIT 0.6)と同時に上から高速スピンで滑り込み、
-- 閉まり切る(0.6 + 0.157)瞬間に定位置へ着地。数値は Doors/1st.lua と同じにすること
local CD_IN_START = INTRO + 0.6      -- シャッターが閉まり始める時刻(秒)
local CD_IN_SEC   = 0.157    -- 閉まり切るまで(秒)= 滑り込みの時間
local CD_FROM_Y   = -420     -- 出発点(定位置からの px。画面の上外)
local CD_SPIN     = 1080     -- 滑り込む間に回る角度
local JK_PAD       = 4      -- 黒い板がジャケットより広い px(X2 原典 486 vs 480 を A3 の 300 に写した値)
local JK_ZOOM_FROM = 4      -- 飛び込み始めの zoom(原典 4)
local JK_IN        = 0.2    -- 飛び込みの秒数(原典 0.2)
local JK_FLASH_SEC = 0.7    -- 加算複製が消えるまで(原典 decelerate 0.7)
local JK_FLASH_ZOOM= 1.15   -- 加算複製の最終 zoom(原典 1.15)
local JK_SZ = JK_BOARD and JK_BOARD.size or 300

t[#t+1] = Def.ActorFrame{
	Name="Jacket",
	InitCommand=function(s) s:setsize(300,300):xy(_screen.cx,_screen.cy+12) end,
	Def.Quad{
		Condition=JK_X2,
		InitCommand=function(s) s:zoomto(JK_SZ + (JK_BOARD and JK_BOARD.pad or JK_PAD), JK_SZ + (JK_BOARD and JK_BOARD.pad or JK_PAD)):y(JK_BOARD and (JK_BOARD.qy or JK_BOARD.y) or 0):diffuse(Color.Black):diffusealpha(0) end,
		OnCommand=function(s)
			local B = JK_BOARD
			s:zoom(JK_ZOOM_FROM):sleep(B.at):linear(B.sec1):diffusealpha(1):zoom(B.z1)
			if B.sec2 > 0 then s:linear(B.sec2):zoom(1) end
			s:sleep(B.hold)
		end,
	};
	Def.Sprite{
		Condition=not JK_X2 and not JK_CDMODE,
		Texture=THEME:GetPathG("","_doors/jacket frame"),
		OnCommand=function(s)
			s:zoomy(0.0129):zoomx(1.3):diffusealpha(0)
			:sleep(INTRO + 1.2):diffusealpha(1)
			:sleep(0.017):diffusealpha(0):zoomy(0.0645)
			:sleep(0.017):diffusealpha(1)
			:sleep(0.017):diffusealpha(0):zoomy(0.1741)
			:sleep(0.033):diffusealpha(1)
			:sleep(0.017):diffusealpha(0):zoomy(0.2806):zoomx(1.265)
			:sleep(0.017):diffusealpha(1)
			:sleep(0.017):diffusealpha(0):zoomy(0.407):zoomx(1.245)
			:sleep(0.017):diffusealpha(1)
			:sleep(0.017):diffusealpha(0):zoomy(0.527):zoomx(1.201)
			:sleep(0.017):diffusealpha(1)
			:sleep(0.017):diffusealpha(0):zoomy(0.7):zoomx(1.126)
			:sleep(0.017):diffusealpha(1)
			:sleep(0.017):diffusealpha(0):zoomy(0.790):zoomx(1.116)
			:sleep(0.017):diffusealpha(1)
			:sleep(0.017):diffusealpha(0):zoomy(0.952):zoomx(1.066)
			:sleep(0.017):diffusealpha(1)
			:sleep(0.017):diffusealpha(0)
		end,
	};
	Def.Sprite{
		Condition=not JK_X2 and not JK_CDMODE,
		Texture=THEME:GetPathG("","_doors/jacket frame"),
		OnCommand=function(s) s:diffusealpha(0)
			:sleep(INTRO + 1.5):zoomy(1.033):zoomx(1.033)
			:sleep(0.034):diffusealpha(1)
			:sleep(0.017):diffusealpha(0)
			:sleep(0.016):diffusealpha(1)
			:sleep(0.018):diffusealpha(0)
			:sleep(0.017):diffusealpha(1)
			:sleep(0.016):diffusealpha(0)
			:sleep(0.018):diffusealpha(1)
			:sleep(0.017):diffusealpha(0)
			:sleep(0.016):diffusealpha(1)
			:sleep(0.018):diffusealpha(0)
			:sleep(0.150):diffusealpha(1)
			:sleep(0.017):diffusealpha(0)
		end,
	};
};

-- 従来モードではジャケットより先(= 下)に描く。新モードはメッセージがジャケットの上に乗るので後ろで足す
if MSG_MODE == "normal" and not STAGE_ON_TOP then
	t[#t+1] = LoadActor("StageDisplay")..{ InitCommand=function(s) s:xy(140,80):zoom(0.667) end, };
end

t[#t+1] = LoadActor("APFC")..{
	Condition=GAMESTATE:IsExtraStage2();
	InitCommand=function(s) s:xy(_screen.cx,_screen.cy-157):zoom(0.637) end, 
	OnCommand=function(s) s:diffusealpha(0):sleep(INTRO + 1.85):linear(0.2):diffusealpha(1):sleep(0.5):linear(0.2):diffusealpha(0) end,
};

-- ジャケット本体。X2 は zoom 4 → 1 で飛び込む(alpha のフェードと時刻は A3 と同じ)
local function JacketLoad(s)
	if JK_CDMODE then
		if JK_CD and JK_CD ~= "" then s:Load(JK_CD):setsize(300,300) else s:visible(false) end
		return
	end
	-- コースモードでは GAMESTATE:GetCurrentSong() が nil のため、
	-- Trail の1曲目から直接ジャケットを取る(Another と同じ実装)。
	if GAMESTATE:IsCourseMode() then
		local trail = GAMESTATE:GetCurrentTrail(GAMESTATE:GetMasterPlayerNumber())
		if trail then
			local ent = trail:GetTrailEntries()
			if ent and ent[1] and ent[1]:GetSong() then
				s:Load(GetJacketPath(ent[1]:GetSong()))
			end
		end
	else
		local song = GAMESTATE:GetCurrentSong()
		if song then
			s:Load(GetJacketPath(song))
		end
	end
	s:setsize(JK_SZ, JK_SZ)
end
t[#t+1] = Def.Sprite {
	InitCommand=function(s) s:x(_screen.cx):y(_screen.cy+12):diffusealpha(0) end,
	OnCommand=function(s)
		s:queuecommand("Set")
		if JK_CDMODE then
			-- CD: 上からスピンしながら滑り込み、シャッターが閉まり切る瞬間に着地。以後は画面の終わりまで保つ
			s:diffusealpha(1):addy(CD_FROM_Y):rotationz(0)
			 :sleep(CD_IN_START):linear(CD_IN_SEC):addy(-CD_FROM_Y):rotationz(CD_SPIN)
			 :sleep((INTRO + 1.85) + JK_IN + 0.7 - CD_IN_START - CD_IN_SEC)
			return
		end
		if JK_BOARD then
			local B = JK_BOARD
			s:y(_screen.cy + B.y):zoom(JK_ZOOM_FROM):sleep(B.at):linear(B.sec1):diffusealpha(1):zoom(B.z1)
			if B.sec2 > 0 then s:linear(B.sec2):zoom(1) end
			s:sleep(B.hold)
			return
		end
		s:sleep(INTRO + 1.85):linear(JK_IN):diffusealpha(1)
		s:sleep(StageInfoMessageMode() == "normal" and 0.7 or JACKET_HOLD_NEW)
	end,
	SetCommand=function(s) JacketLoad(s) end,
};
-- X2: 加算合成の複製が 1 → 1.15 に広がりながら消える
t[#t+1] = Def.Sprite {
	Condition=(JK_BOARD ~= nil and JK_BOARD.flash),
	InitCommand=function(s) s:x(_screen.cx):y(_screen.cy + (JK_BOARD and JK_BOARD.y or 0)):diffusealpha(0):blend(Blend.Add) end,
	OnCommand=function(s)
		local B = JK_BOARD
		s:queuecommand("Set"):zoom(JK_ZOOM_FROM):sleep(B.at):linear(B.sec1):diffusealpha(0.5):zoom(B.z1):linear(B.sec2):zoom(1)
		 :linear(0.3):diffusealpha(0):zoom(1.4)
	end,
	SetCommand=function(s) JacketLoad(s) end,
};

-- 画面全体の白いフラッシュ(A3 の StageSound と同時)。DDR SELECTION の導入ムービーの回は出さない(2026-09-22)
t[#t+1] = Def.Quad{
	Condition=(INTRO == 0),
	InitCommand=function(s) s:FullScreen():diffusecolor(Color.White):diffusealpha(0) end,
	OnCommand=function(s) s:sleep(INTRO + 0.164):linear(0.2):diffusealpha(0.7):linear(0.3):diffusealpha(0) end,
};

if MSG_MODE ~= "normal" or STAGE_ON_TOP then
	t[#t+1] = LoadActor("StageDisplay")..{ InitCommand=function(s) s:xy(140,80):zoom(0.667) end, };
end
t[#t+1] = LoadActor("ScoreDisplay")..{ InitCommand=function(s) s:zoom(0.667) end, };

return t
