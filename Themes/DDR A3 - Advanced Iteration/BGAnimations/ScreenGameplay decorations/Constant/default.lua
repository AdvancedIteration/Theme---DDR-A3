-- CONSTANT: BPM に関わらず矢印の表示時間を一定に保つ(DDR WORLD の CONSTANT の再現)。
--
-- 仕組み:
--   Speed-Appearance が Preferred に入れた Sudden を土台に、現在の BPM と速度倍率から
--   「表示時間 = 設定 ms」になる SuddenOffset を毎フレーム求め、PlayerOptions の setter で
--   ModsLevel_Song に書く。0.5 の透明度チャンネルは Song / Current の両方へ適用する。
--   他のモディファイア(ゲージ種別・フレア等)には一切触らない。
--   Legacy(Constant/P1.lua P2.lua)は曲の BPM 範囲を -33%..200% に線形補間するだけで
--   ms を指定できなかった。本ファイルはそれを 1 ファイル + プレイヤーループに統合し、
--   式を実測(下記)に基づく ms 指定に置き換えたもの。
--
-- 表示時間の式(atwiki「(DDR)ノーツの表示時間」の実測 375000 / (BPM × 倍率) ms と一致する):
--   矢印の縦位置 yOffset は 1 拍 = 64 単位(× 速度倍率)。
--   よって yOffset L 単位ぶんの時間[ms] = L × 60000 / (64 × BPM × 倍率) = L × 937.5 / (BPM × 倍率)
--   → 設定 ms を実現する L = ms × (BPM × 倍率) / 937.5
-- Sudden の境界(SM5 ArrowEffects.cpp、Hidden 併用なし):
--   出現し始める線 = 160 + 40 + 160 × SuddenOffset / 完全に見える線 = 160 + 160 × SuddenOffset
--   → SuddenOffset = (L − 160 − 40 × FADE_ANCHOR) / 160
--
-- 判定できない状況(曲なし・BPM 0・速度 0)では何もしない。設定値はプロファイルの
-- Option.Constant(ON/OFF)と Option.ConstantMs(2026-09-04 に APPEARANCE の選択肢から独立行へ作り直し)。
--
-- ログ: [Constant] タグ。有効化時、SuddenOffset が変わるたび(1 曲 LOG_LIMIT 回まで)、
-- 最初の書き込みの VERIFY_AFTER 秒後に Song / Current の値(反映確認用)。

-- ===== 調整値 =====
local UNIT_MS      = 937.5 -- yOffset 1 単位 × (BPM × 倍率) あたりの ms。60000 / 64
local LINE_CENTER  = 160   -- SM5 ArrowEffects の CENTER_LINE_Y
local LINE_FADE    = 40    -- 同 FADE_DIST_Y
local FADE_ANCHOR  = 0.5   -- 設定 ms をどの線に合わせるか。0.5 = フェード中央(従来の出現線) / 1.0 = 出現し始める線 / 0 = 完全に見える線
local OFFSET_MIN   = -1.2  -- SuddenOffset の下限(これ以下は出現線が判定ラインに重なる)
local OFFSET_MAX   = 2.5   -- 上限(レーンの外。Sudden が事実上かからない)
local OFFSET_STEP  = 0.01  -- この刻みで丸めて書き換え回数を抑える
local APPROACH     = 100   -- Current が Song に追従する速さ(1 秒あたりの変化量)。大きいほど即時
local VERIFY_AFTER = 1.0   -- 最初の書き込みからこの秒数後に Song / Current の値をログに出す
local LOG_LIMIT    = 40    -- 1 曲あたりの変更ログ上限
-- 先読み(2026-09-27): 見える範囲の端 =「今から ms 後に受け皿へ届く位置」。BPM が上がる手前で前もって範囲が広がり、
-- 下がる手前で縮む(一度見えたノーツは隠れない)。拍の差 = timing:GetBeatFromElapsedTime(今 + ms) - (今の拍)。
-- false で従来(今の BPM だけで長さを決める)。CMod は時間基準で元から一定なので従来の式のまま。
local LOOKAHEAD_ENABLE = true
-- 停止(STOP)対策(2026-09-27 実機: 長い停止の間、端が受け皿へ下がって矢印が上から消え、停止明けに描き直されていた)。
-- 端の拍は「これまでの最大」を保ち、後ろへ戻さない。曲が変わる / 今の拍が戻ったら捨てる。
-- フリーズアローは CONSTANT の影響を受けない(本家)。エンジンの GetPercentVisible はホールドの部品(NotePart 6..8)だけ
-- StealthHolds の値を「見え方」から引くので、負の値を入れると Sudden で隠れず終点まで見える(exe rva 0x312cda〜0x312cfc)。
local HOLD_EXEMPT_ENABLE = false  -- 2026-09-27 実機: 帯と終点だけ見え、始点(HoldHead = NotePart 4)は隠れて変な見た目。
                                  -- StealthHolds が効くのは NotePart 6..8(TopCap / Body / BottomCap)だけで、始点は外せない
local LOOKAHEAD_STEP = 0.0625   -- 先読みで BPM を積む刻み(拍)
local LOOKAHEAD_MAX_STEPS = 4000
local LEGACY04 = type(ProductVersion)=="function" and tostring(ProductVersion()):match("^0%.4") ~= nil
local HOLD_STEALTH_VALUE = -3   -- 見え方は 0〜1 に丸められるので、Sudden の分を打ち消せる十分な負の値
-- 0.5 は通常 Sudden の二値判定を外し、透明度専用の SuddenColor で連続フェードする。
-- 以下のグロー設定は API が使えない場合の従来方式。通常 Sudden は「見え方 50% の線で 0→1 の二値」で、その前後にグロー(既定は白)を
-- 山型に乗せる(50% で最大)。グローの色を暗くすると、出現直後は暗い影に覆われ、終端の線へ向けて色が
-- 抜けていく = 暗いレーンでは「透明からのフェードイン」に見える(ユーザー要望でダークグレー。黒だと違和感)。
local NATIVE_ALPHA_ENABLE = true -- 0.5: Sudden on the alpha channel, without the binary normal-Sudden gate
local ALPHA_CHANNEL = "ColorType_Alpha"
local ALPHA_APPROACH = 1000
local ALPHA_PROBE_MIN = -64
local ALPHA_PROBE_STEP = 4
local ALPHA_PROBE_MAX = 800
local activeStates = {}
local FADE_GLOW_ENABLE = true                  -- false = エンジン既定の白発光のまま
local FADE_GLOW_RGB    = { 0.25, 0.25, 0.25 }  -- グローの色(0〜1)。暗いほどレーンに溶ける
local FADE_GLOW_ALPHA  = 1.0                   -- グローの不透明度。0 で消す(= 一定のラインで突然出現)
-- 通常の SUDDEN / HIDDEN(CONSTANT なし)も CONSTANT と同じ消え方にする(2026-10-28 ユーザー指定)。
-- 0.5 は透明度チャンネル(SuddenColor / HiddenColor)、使えなければ上のダークグレーのグロー。位置はエンジン標準のまま。
local FADE_UNIFY_ENABLE = true   -- false = 通常の SUDDEN / HIDDEN はエンジン既定の見え方
local FADE_GLOW_REAPPLY = 0.5    -- グロー方式でグローを当て直す間隔(秒)。Song が組み直されると消えるため

local function Log(fmt, ...)
	Trace("[Constant] " .. string.format(fmt, ...))
end

-- このプレイヤーが CONSTANT で遊ぶか。Speed-Appearance の判断と揃える。
local function IsConstantPlayer(pn)
	if not GAMESTATE:IsHumanPlayer(pn) then return false end
	local forced = type(EncoreConstantForced) == "function" and EncoreConstantForced()
	if not forced and type(IsConstantOptionEnabled) == "function" and not IsConstantOptionEnabled() then
		Log("%s CONSTANT off: option row disabled", ToEnumShortString(pn));return false
	end
	local prof = PROFILEMAN:GetProfile(pn)
	if not prof then return false end
	if not ConstantReadPref(pn) then
		Log("%s CONSTANT off: effective setting=false cspeed=%s selectionLock=%s", ToEnumShortString(pn),
			tostring(type(CSpeedActive)=="function" and CSpeedActive(pn)),
			tostring(type(DDRSelectionOptionLock)=="function" and DDRSelectionOptionLock()));return false
	end
	-- APPEARANCE が HIDDEN / SUDDEN / STEALTH なら CONSTANT は使わない(Speed-Appearance と同じ判断)
	if not forced and type(ConstantBlockedByAppearance) == "function" and ConstantBlockedByAppearance(pn) then
		Log("%s CONSTANT off: APPEARANCE が HIDDEN / SUDDEN / STEALTH", ToEnumShortString(pn))
		return false
	end
	-- Speed-Appearance が Sudden を入れていないなら(コースの譜面指定で飛ばされた等)何もしない。
	local mods = GAMESTATE:GetPlayerState(pn):GetPlayerOptionsString("ModsLevel_Preferred") or ""
	local enabled=string.find(mods, "Sudden") ~= nil
	if not enabled then Log("%s CONSTANT off: Preferred Sudden missing; mods=%s", ToEnumShortString(pn),mods) end
	return enabled
end

-- 速度倍率込みのスクロール BPM。SpeedKill.lua と同じ判定順(CMod → MMod → XMod)。
-- CMod は PlayerOptions:CMod() が信用できない(SpeedKill.lua のコメント)ので文字列から取る。
-- 2026-10-30: 文字列(GetPlayerOptionsString)を毎フレーム作ると CONSTANT の処理の約 8 割(2 人で約 0.5ms/フレーム)を
--   占めていた。XMod / MMod / CMod() の値を覚えておき、どれかが変わったとき、または SPEED_REREAD_SEC ごとに
--   文字列を読み直す(判定は従来どおり。CMod() が当てにならず CMod 同士の切替を見逃しても、この間隔で追いつく)。
local SPEED_REREAD_SEC = 0.25
local function ScrollBpm(state, ps, bpm, maxBpm)
	local po = ps:GetPlayerOptions("ModsLevel_Current")
	local mmod = po:MMod() or 0
	local xmod = po:XMod() or 0
	local craw = nil
	if type(po.CMod) == "function" then craw = po:CMod() end
	local now = GetTimeSinceStart()
	if state.cmod == nil or state.spdX ~= xmod or state.spdM ~= mmod or state.spdC ~= craw
		or now - (state.spdAt or 0) >= SPEED_REREAD_SEC then
		state.spdX, state.spdM, state.spdC, state.spdAt = xmod, mmod, craw, now
		local mods = ps:GetPlayerOptionsString("ModsLevel_Current") or ""
		state.cmod = tonumber(string.match(mods, "%f[%w][Cc](%d+)")) or 0
	end
	local cmod = state.cmod
	if cmod >= 0.5 then return cmod, true end
	if mmod >= 0.5 and maxBpm > 0 then return bpm * mmod / maxBpm end
	if xmod > 0 then return bpm * xmod end
	return bpm
end

-- MMod の基準になる最大 BPM。エンジンはコース中は Trail、単曲は Song の表示 BPM を使う。
local function MaxDisplayBpm(pn, song)
	local src = song
	if GAMESTATE:IsCourseMode() then
		local trail = GAMESTATE:GetCurrentTrail(pn)
		if trail and type(trail.GetDisplayBpms) == "function" then src = trail end
	end
	local bpms = src:GetDisplayBpms()
	return (bpms and tonumber(bpms[2])) or 0
end

-- Keep the old 1/16-beat integration exactly; cache only native BPM lookups on 0.4.
local function LegacyBpmSegments(state, timing, beat, currentBpm)
    if not LEGACY04 then return nil end
    if state.bpmCacheTiming ~= timing then
        state.bpmCacheTiming, state.bpmCache = timing, false
        if type(timing.GetBPMsAndTimes)=="function" then
            local ok, raw=pcall(function()return timing:GetBPMsAndTimes()end)
            if ok and type(raw)=="table" and #raw>0 then
                local cache, valid={},true
                for _, item in ipairs(raw) do
                    local b,v=type(item)=="table" and item[1],type(item)=="table" and item[2]
                    if type(b)~="number" or type(v)~="number" or b~=b or v~=v
                        or math.abs(b)==math.huge or v<=0 or v==math.huge
                        or (#cache>0 and b<cache[#cache][1]) then valid=false;break end
                    if #cache>0 and b==cache[#cache][1] then cache[#cache][2]=v
                    else cache[#cache+1]={b,v} end
                end
                if valid then state.bpmCache=cache end
            end
        end
    end
    local cache=state.bpmCache
    if not cache then return nil end
    local low,high=1,#cache
    while low<high do
        local mid=math.floor((low+high+1)/2)
        if cache[mid][1]<=beat then low=mid else high=mid-1 end
    end
    -- Unsupported/mutated timing data falls back to the original native queries.
    if math.abs(cache[low][2]-currentBpm)>0.000001 then return nil end
    return cache,low
end

-- 現在の状況から SuddenOffset を求める。求められないときは nil。
local function Compute(state, ps)
	local song = GAMESTATE:GetCurrentSong()
	if not song then return nil end
    local legacySteps=LEGACY04 and GAMESTATE:GetCurrentSteps(state.pn) or nil
    if song ~= state.song or (LEGACY04 and legacySteps~=state.legacySteps) then
        if LEGACY04 then
            state.legacySteps=legacySteps
            state.glowWait=0
            state.bpmCacheTiming=nil
        end
		-- 曲が変わった(コース)ら BPM 範囲とタイミングデータを取り直す。
		state.song = song
		state.maxBpm = MaxDisplayBpm(state.pn, song)
		local steps = GAMESTATE:GetCurrentSteps(state.pn)
		state.timing = (steps and steps:GetTimingData()) or song:GetTimingData()
		state.logs = 0
		Log("%s song=%s maxBpm=%.1f ms=%d", state.name, tostring(song:GetDisplayMainTitle()), state.maxBpm, state.ms)
	end
	if not state.timing then return nil end
	local bpm = state.timing:GetBPMAtBeat(GAMESTATE:GetSongBeat())
	if not bpm or bpm <= 0 then return nil end
	local scroll, isC = ScrollBpm(state, ps, bpm, state.maxBpm)
	state.isCMod = isC and true or false
	if not scroll or scroll <= 0 then return nil end
	local L = state.ms * scroll / UNIT_MS
	local la = nil
	if LOOKAHEAD_ENABLE and not state.isCMod then
		local ok, dBeat = pcall(function()
			local rate = 1
			local so = GAMESTATE:GetSongOptionsObject("ModsLevel_Current")
			if so and so.MusicRate then rate = so:MusicRate() or 1 end
			-- 停止(STOP / DELAY)は時間に数えない(本家は停止中も見えていた矢印が消えない)。
			-- 今の拍から BPM だけで時間を積み、ms に届く拍を端にする。拍が進むほど端も進むので一度見えた矢印は隠れない。
			local b0 = GAMESTATE:GetSongBeat()
			local remain = state.ms / 1000 * rate
            local segments, segmentIndex=LegacyBpmSegments(state,state.timing,b0,bpm)
			local b, n = b0, 0
			while remain > 0 and n < LOOKAHEAD_MAX_STEPS do
                local bpm2
                if segments then
                    while segmentIndex<#segments and segments[segmentIndex+1][1]<=b do segmentIndex=segmentIndex+1 end
                    bpm2=segments[segmentIndex][2]
                else bpm2=state.timing:GetBPMAtBeat(b) end
				if not bpm2 or bpm2 <= 0 then break end
				local dt = LOOKAHEAD_STEP * 60 / bpm2
				if dt >= remain then b = b + LOOKAHEAD_STEP * remain / dt; remain = 0
				else b = b + LOOKAHEAD_STEP; remain = remain - dt end
				n = n + 1
			end
			local b1 = b
			if state.edgeSong ~= state.song or state.lastB0 == nil or b0 < state.lastB0 - 0.01 then
				state.edge = nil
				state.edgeSong = state.song
			end
			state.lastB0 = b0
			if state.edge == nil or b1 > state.edge then state.edge = b1 end
			return state.edge - b0
		end)
		if ok and type(dBeat) == "number" and dBeat > 0 then
			la = dBeat * 64 * (scroll / bpm)   -- 速度倍率込みの yOffset(1 拍 = 64 単位)
			L = la
		end
	end
	local off = (L - LINE_CENTER - LINE_FADE * FADE_ANCHOR) / LINE_CENTER
	if off < OFFSET_MIN then off = OFFSET_MIN end
	if off > OFFSET_MAX then off = OFFSET_MAX end
	off = math.floor(off / OFFSET_STEP + 0.5) * OFFSET_STEP
	return off, bpm, scroll, L
end

-- フェード中のグローの色を差し替える。エンジンは Sudden / Hidden / Stealth の境目で
-- 「見え方 50% のとき最大」の白いグローを乗せる(SM5 ArrowEffects::GetGlow)。一方 GetAlpha は
-- 通常の Sudden は 50% を境に 0/1 の二値になる。0.5 の透明度専用経路は ApplyAlpha で別に扱う。
-- OutFox は StealthGlow の Gradient でグロー色をアルファ込みで差し替えられる(OutFox Wiki "Color
-- modifiers": StealthGlow = Visibility 系モディファイアのグロー色。1 点なら列全体が単色)ので、
-- 各列に 1 点だけ(FADE_GLOW_RGB / FADE_GLOW_ALPHA)を置く。暗い色にすると「暗い影からのフェードイン」になる。
-- Song と Current の両方に置く(Current は Song からコピーされた後は配列を追従しないため)。
-- 呼び出しは SuddenOffset を書き直すときと同じタイミング。エンジンが Song を組み直すと
-- SuddenOffset も消えるので、その検知に相乗りして当て直せる。
local function ApplyGlow(state, ps)
	if not FADE_GLOW_ENABLE then return end
	local style = GAMESTATE:GetCurrentStyle()
	local cols = (style and style:ColumnsPerPlayer()) or 4
	for _, level in ipairs({ "ModsLevel_Song", "ModsLevel_Current" }) do
		local po = ps:GetPlayerOptions(level)
		for col = 1, cols do
			po:StealthGlowNumGradientPoints(col, 1)
			po:StealthGlowGradientPoint(col, 1, 0)
			po:StealthGlowGradientColor(col, 1, FADE_GLOW_RGB[1], FADE_GLOW_RGB[2], FADE_GLOW_RGB[3], FADE_GLOW_ALPHA)
		end
	end
	if not state.glowLogged then
		state.glowLogged = true
		Log("%s fade glow rgb=(%.2f,%.2f,%.2f) alpha=%.2f cols=%d", state.name, FADE_GLOW_RGB[1], FADE_GLOW_RGB[2], FADE_GLOW_RGB[3], FADE_GLOW_ALPHA, cols)
	end
end

-- The normal visibility channel is thresholded at 0.5 by GetAlpha. Once it
-- passes that gate, 0.5's renderer returns the separately calculated alpha
-- channel continuously. Keep normal Sudden off and move only alpha Sudden.
local function NativeAlphaAvailable(ps)
	if not NATIVE_ALPHA_ENABLE or type(ProductVersion) ~= "function" then return false end
	if not tostring(ProductVersion()):match("^0%.5") then return false end
	-- 0.5 dance selects ArrowEffectsOriginal unless GimmickMode is enabled.
	-- That renderer ignores alpha-channel Sudden even though its setters succeed.
	local okMode, mode = pcall(function() return PREFSMAN:GetPreference("GimmickMode") end)
	if not okMode or mode ~= true then return false end
	local po = ps:GetPlayerOptions("ModsLevel_Current")
	return type(po.SuddenColor) == "function" and type(po.SuddenOffsetColor) == "function"
end

local function RestoreAlpha(state, ps)
	if not state.alphaSaved then return end
	for level, saved in pairs(state.alphaSaved) do
		local po = ps:GetPlayerOptions(level)
		-- Restore only values that still belong to this CONSTANT instance.
		-- Restore the normal gate first, including when a color API failed midway.
		if po:Sudden() == 0 then po:Sudden(saved.normal, ALPHA_APPROACH) end
		if po:SuddenColor(ALPHA_CHANNEL) == 1 then po:SuddenColor(ALPHA_CHANNEL, saved.sudden, ALPHA_APPROACH) end
		local off = po:SuddenOffsetColor(ALPHA_CHANNEL)
		if state.alphaOff and off and math.abs(off-state.alphaOff) < 0.001 then
			po:SuddenOffsetColor(ALPHA_CHANNEL, saved.offset, ALPHA_APPROACH)
		end
	end
	state.alphaSaved = nil
end

local function ApplyAlpha(state, ps, off)
	state.alphaSaved = state.alphaSaved or {}
	for _, level in ipairs({"ModsLevel_Song", "ModsLevel_Current"}) do
		local po = ps:GetPlayerOptions(level)
		if not state.alphaSaved[level] then
			state.alphaSaved[level] = {normal=po:Sudden() or 0,
				sudden=po:SuddenColor(ALPHA_CHANNEL) or 0, offset=po:SuddenOffsetColor(ALPHA_CHANNEL) or 0}
		end
		if po:Sudden() ~= 0 then po:Sudden(0, ALPHA_APPROACH) end
		if po:SuddenColor(ALPHA_CHANNEL) ~= 1 then po:SuddenColor(ALPHA_CHANNEL, 1, ALPHA_APPROACH) end
		local value = po:SuddenOffsetColor(ALPHA_CHANNEL)
		if value == nil or math.abs(value-off) > OFFSET_STEP/2 then
			po:SuddenOffsetColor(ALPHA_CHANNEL, off, ALPHA_APPROACH)
		end
	end
	state.alphaOff = off
	if not state.alphaLogged then
		state.alphaLogged = true
		if state.verify == nil then state.verify = VERIFY_AFTER end
		Log("%s fade mode=native-alpha; normal Sudden=0; RGB unchanged", state.name)
	end
end

local function ProbeAlpha(state, ps)
	if state.alphaProbed or not state.alphaSaved then return end
	state.alphaProbed = true
	for _, level in ipairs({"ModsLevel_Song", "ModsLevel_Current"}) do
		local po = ps:GetPlayerOptions(level)
		Log("%s alpha state %s: normal=%s alpha=%s offset=%s", state.name, level,
			tostring(po:Sudden()), tostring(po:SuddenColor(ALPHA_CHANNEL)), tostring(po:SuddenOffsetColor(ALPHA_CHANNEL)))
	end
	if type(ArrowEffects) ~= "table" or type(ArrowEffects.GetAlpha) ~= "function" then return false end
	local middle, examples, lowest, highest = 0, {}, 1, 0
	for y = ALPHA_PROBE_MIN, ALPHA_PROBE_MAX, ALPHA_PROBE_STEP do
		-- Suppress the independent far-edge fade when sampling the CONSTANT fade.
		local a = ArrowEffects.GetAlpha(ps, 1, y, -1, nil, 100000, 0, "NotePart_TapNote")
		if type(a) == "number" then lowest = math.min(lowest,a); highest = math.max(highest,a) end
		if type(a) == "number" and a > 0.001 and a < 0.999 then
			middle = middle+1
			if #examples < 12 then examples[#examples+1] = string.format("y%d=%.3f", y, a) end
		end
	end
	Log("%s alpha probe intermediate=%d min=%.3f max=%.3f %s", state.name, middle, lowest, highest, table.concat(examples, " "))
	return middle > 0 and lowest < 0.01 and highest > 0.99
end

-- ===== 通常の SUDDEN / HIDDEN の消え方(FADE_UNIFY_ENABLE) =====
-- オプション文字列に name(Sudden / Hidden)が単独の項目としてあるか("50% Hidden" も可、SuddenOffset 等は除く)。
local function HasMod(mods, name)
	for raw in string.gmatch(mods or "", "[^,]+") do
		local item = string.match(raw, "^%s*(.-)%s*$")
		item = string.gsub(item, "^[%d%.]+%%%s*", "")
		if string.lower(item) == string.lower(name) then return true end
	end
	return false
end

-- CONSTANT でない人のうち、SUDDEN / HIDDEN を使う人。STEALTH は対象外(Speed-Appearance が同時には入れない)。
local function FadeTarget(pn)
	if not FADE_UNIFY_ENABLE or not GAMESTATE:IsHumanPlayer(pn) then return nil end
	if type(DDRCompatSMFamily)=="function" and DDRCompatSMFamily()
		and type(DDRSelectionOptionLock)=="function" and DDRSelectionOptionLock() then return nil end
	local mods = GAMESTATE:GetPlayerState(pn):GetPlayerOptionsString("ModsLevel_Preferred") or ""
	if HasMod(mods, "Stealth") then return nil end
	local sudden, hidden = HasMod(mods, "Sudden"), HasMod(mods, "Hidden")
	if not sudden and not hidden then return nil end
	return { sudden = sudden, hidden = hidden }
end

-- 種類ごとの PlayerOptions の口(normal / 透明度 / 透明度の位置 / 通常の位置)。
local FADE_KINDS = {
	sudden = { "Sudden", "SuddenColor", "SuddenOffsetColor", "SuddenOffset" },
	hidden = { "Hidden", "HiddenColor", "HiddenOffsetColor", "HiddenOffset" },
}

local function FadeRestore(state, ps)
	if not state.fadeSaved then return end
	for level, saved in pairs(state.fadeSaved) do
		local po = ps:GetPlayerOptions(level)
		for kind, s in pairs(saved) do
			local k = FADE_KINDS[kind]
			if po[k[1]](po) == 0 then po[k[1]](po, s.normal, ALPHA_APPROACH) end
			if po[k[2]](po, ALPHA_CHANNEL) == 1 then po[k[2]](po, ALPHA_CHANNEL, s.alpha, ALPHA_APPROACH) end
			po[k[3]](po, ALPHA_CHANNEL, s.offset, ALPHA_APPROACH)
		end
	end
	state.fadeSaved = nil
end

-- ApplyAlpha と同じ手順(通常の値を 0、透明度を 1、透明度の位置 = 通常の位置)を Sudden / Hidden それぞれに。
local function FadeApplyAlpha(state, ps)
	state.fadeSaved = state.fadeSaved or {}
	for _, level in ipairs({"ModsLevel_Song", "ModsLevel_Current"}) do
		local po = ps:GetPlayerOptions(level)
		state.fadeSaved[level] = state.fadeSaved[level] or {}
		for kind, k in pairs(FADE_KINDS) do
			if state[kind] then
				local saved = state.fadeSaved[level][kind]
				if not saved then
					saved = { normal = po[k[1]](po) or 0, alpha = po[k[2]](po, ALPHA_CHANNEL) or 0,
						offset = po[k[3]](po, ALPHA_CHANNEL) or 0 }
					state.fadeSaved[level][kind] = saved
				end
				-- エンジンが Preferred から組み直すと normal が戻る。そのときだけ書き直す。
				local normal = po[k[1]](po) or 0
				if normal ~= 0 then saved.normal = normal; po[k[1]](po, 0, ALPHA_APPROACH) end
				if po[k[2]](po, ALPHA_CHANNEL) ~= 1 then po[k[2]](po, ALPHA_CHANNEL, 1, ALPHA_APPROACH) end
				local want = po[k[4]](po) or 0
				local value = po[k[3]](po, ALPHA_CHANNEL)
				if value == nil or math.abs(value - want) > OFFSET_STEP / 2 then
					po[k[3]](po, ALPHA_CHANNEL, want, ALPHA_APPROACH)
				end
			end
		end
	end
	if not state.alphaLogged then
		state.alphaLogged = true
		state.verify = VERIFY_AFTER
		Log("%s fade mode=native-alpha sudden=%s hidden=%s", state.name, tostring(state.sudden), tostring(state.hidden))
	end
end

-- ProbeAlpha と同じ判定(途中の濃さの点があり、0 と 1 の両方に届く)。
local function FadeProbe(state, ps)
	if type(ArrowEffects) ~= "table" or type(ArrowEffects.GetAlpha) ~= "function" then return false end
	local middle, examples, lowest, highest = 0, {}, 1, 0
	for y = ALPHA_PROBE_MIN, ALPHA_PROBE_MAX, ALPHA_PROBE_STEP do
		local a = ArrowEffects.GetAlpha(ps, 1, y, -1, nil, 100000, 0, "NotePart_TapNote")
		if type(a) == "number" then lowest = math.min(lowest,a); highest = math.max(highest,a) end
		if type(a) == "number" and a > 0.001 and a < 0.999 then
			middle = middle+1
			if #examples < 12 then examples[#examples+1] = string.format("y%d=%.3f", y, a) end
		end
	end
	Log("%s alpha probe intermediate=%d min=%.3f max=%.3f %s", state.name, middle, lowest, highest, table.concat(examples, " "))
	return middle > 0 and lowest < 0.01 and highest > 0.99
end

local function ApplyFade(state, dt)
	local ps = GAMESTATE:GetPlayerState(state.pn)
	if not ps then return end
	if state.sudden and not state.hidden and DDRCompatDrawFadeAvailable(ps) then
		local off=ps:GetPlayerOptions("ModsLevel_Song"):SuddenOffset() or 0
		DDRCompatApplyDrawFade(state,ps,180+160*off)
		return
	end
	if not state.alphaFailed and NativeAlphaAvailable(ps) then
		local ok, err = pcall(FadeApplyAlpha, state, ps)
		if not ok then
			state.alphaFailed = true
			pcall(FadeRestore, state, ps)
			Log("%s native alpha unavailable; legacy glow fallback: %s", state.name, tostring(err))
		end
	else
		state.alphaFailed = true
	end
	if state.verify then
		state.verify = state.verify - (dt or 1 / 60)
		if state.verify <= 0 then
			state.verify = false
			local okProbe, verified = pcall(FadeProbe, state, ps)
			if not okProbe or verified ~= true then
				state.alphaFailed = true
				pcall(FadeRestore, state, ps)
				Log("%s alpha not verified; restored normal + legacy glow (%s)", state.name, tostring(verified))
			end
			Log("%s verify: mods=%s", state.name, tostring(ps:GetPlayerOptionsString("ModsLevel_Current")))
		end
	end
	if state.alphaFailed and not state.glowFailed then
		state.glowWait = (state.glowWait or 0) - (dt or 1 / 60)
		if state.glowWait <= 0 then
			state.glowWait = FADE_GLOW_REAPPLY
			local okGlow, errGlow = pcall(ApplyGlow, state, ps)
			if not okGlow then
				state.glowFailed = true
				Log("%s glow error (glow left as engine default): %s", state.name, tostring(errGlow))
			end
		end
	end
end

-- 1 フレームぶんの処理。エンジンの現在値と比べて違うときだけ書く
-- (SpeedKill.lua の速度変更で Preferred が当て直され、Song 側が巻き戻ることがあるため、
--  前回書いた値ではなく毎回エンジンから読み戻して比べる)。
local function Apply(state, dt)
	local ps = GAMESTATE:GetPlayerState(state.pn)
	if not ps then return end
	local off, bpm, scroll, L = Compute(state, ps)
	if off == nil then return end
	local po = ps:GetPlayerOptions("ModsLevel_Song")
	if HOLD_EXEMPT_ENABLE and not state.holdFailed and not (DDRShockNoteOpacity and DDRShockNoteOpacity[state.pn] ~= nil) then
		local okH, errH = pcall(function()
			for _, level in ipairs({ "ModsLevel_Song", "ModsLevel_Current" }) do
				local p2 = ps:GetPlayerOptions(level)
				local v = p2:StealthHolds()
				if v == nil or math.abs(v - HOLD_STEALTH_VALUE) > 0.001 then
					p2:StealthHolds(HOLD_STEALTH_VALUE, 1000)
					if not state.holdLogged then
						state.holdLogged = true
						Log("%s フリーズアローを CONSTANT から外します StealthHolds=%s -> %.1f", state.name, tostring(v), HOLD_STEALTH_VALUE)
					end
				end
			end
		end)
		if not okH then
			state.holdFailed = true
			Log("%s StealthHolds が使えません: %s", state.name, tostring(errH))
		end
	end
	local alpha = false
	if DDRCompatDrawFadeAvailable(ps) then
		alpha=DDRCompatApplyDrawFade(state,ps,LINE_CENTER+LINE_FADE*FADE_ANCHOR+LINE_CENTER*off)
	end
	if not alpha and not state.alphaFailed and NativeAlphaAvailable(ps) then
		local okAlpha, errAlpha = pcall(ApplyAlpha, state, ps, off)
		alpha = okAlpha
		if not okAlpha then
			state.alphaFailed = true
			pcall(RestoreAlpha, state, ps)
			Log("%s native alpha unavailable; legacy glow fallback: %s", state.name, tostring(errAlpha))
		end
	end
	local cur = po:SuddenOffset()
    local offsetChanged = cur == nil or math.abs(cur-off)>OFFSET_STEP/2
    -- Legacy glow is independent of whether the offset needs changing.
    -- Reapply periodically after native options are rebuilt at a song boundary.
    if not alpha and not state.glowFailed then
        state.glowWait=(state.glowWait or 0)-(dt or 1/60)
        if (not LEGACY04 and offsetChanged) or state.glowWait<=0 then
            state.glowWait=FADE_GLOW_REAPPLY
            local okGlow,errGlow=pcall(ApplyGlow,state,ps)
            if not okGlow then
                state.glowFailed=true
                Log("%s glow error (glow left as engine default): %s",state.name,tostring(errGlow))
            end
        end
    end
	if offsetChanged then
		po:SuddenOffset(off, APPROACH)
		if state.verify == nil then state.verify = VERIFY_AFTER end
		if state.logs < LOG_LIMIT then
			state.logs = state.logs + 1
			Log("%s bpm=%.2f scroll=%.1f L=%.1f offset=%.2f (was %s) readback=%s",
				state.name, bpm, scroll, L, off, tostring(cur), tostring(po:SuddenOffset()))
		end
	end
	if state.verify then
		state.verify = state.verify - (dt or 1 / 60)
		if state.verify <= 0 then
			state.verify = false
			local okProbe, verified = pcall(ProbeAlpha, state, ps)
			if state.alphaSaved and (not okProbe or verified ~= true) then
				state.alphaFailed = true
				RestoreAlpha(state, ps)
				ApplyGlow(state, ps)
				Log("%s alpha not verified; restored normal Sudden + legacy glow (%s)", state.name, tostring(verified))
			end
			Log("%s verify: Song=%s Current=%s mods=%s", state.name,
				tostring(ps:GetPlayerOptions("ModsLevel_Song"):SuddenOffset()),
				tostring(ps:GetPlayerOptions("ModsLevel_Current"):SuddenOffset()),
				tostring(ps:GetPlayerOptionsString("ModsLevel_Current")))
		end
	end
end

-- DrawSimpleHolds draws Body, TopCap, BottomCap, then the head/tail.
-- Capture the body's native head-position alpha and reuse it for BottomCap.
local constantHoldAlpha = {}

function DDRConstantHoldAlpha(pn, sprite, button, element)
    local part = element:lower()
    local body = string.find(part, "body", 1, true)
    if body then sprite:cropbottom(0):fadebottom(0) end
    local enabled = false
    for _, state in ipairs(activeStates) do
        if state.pn == pn and not state.fade then enabled = true; break end
    end
    if not enabled then constantHoldAlpha[pn] = nil; return end
    if body then
        constantHoldAlpha[pn] = constantHoldAlpha[pn] or {}
        constantHoldAlpha[pn][button] = sprite:GetDiffuseAlpha()
    elseif string.find(part, "bottomcap", 1, true) then
        local alpha = constantHoldAlpha[pn] and constantHoldAlpha[pn][button]
        if alpha ~= nil then sprite:diffusealpha(alpha) end
    end
end

return Def.ActorFrame{
	InitCommand = function(self)
		-- 状態は毎回ここで作り直す(BGAnimation の定義は使い回されることがあり、
		-- ファイル外側の local に置くと前回の値が残る)。
		local states = {}
		activeStates = states
		if not GAMESTATE:IsDemonstration() then
			for _, pn in ipairs(GAMESTATE:GetEnabledPlayers()) do
				local ok, isConst = pcall(IsConstantPlayer, pn)
				if ok and isConst then
					states[#states + 1] = { pn = pn, name = ToEnumShortString(pn), ms = ConstantMsReadPref(pn), logs = 0 }
					Log("%s enabled ms=%d", ToEnumShortString(pn), states[#states].ms)
				elseif not ok then
					Log("%s check failed: %s", ToEnumShortString(pn), tostring(isConst))
				else
					local okF, target = pcall(FadeTarget, pn)
					if okF and target then
						states[#states + 1] = { pn = pn, name = ToEnumShortString(pn) .. " fade", fade = true,
							sudden = target.sudden, hidden = target.hidden, logs = 0 }
						Log("%s fade enabled sudden=%s hidden=%s", ToEnumShortString(pn), tostring(target.sudden), tostring(target.hidden))
					elseif not okF then
						Log("%s fade check failed: %s", ToEnumShortString(pn), tostring(target))
					end
				end
			end
		end
		if #states == 0 then return end
		local failed = false
		self:SetUpdateFunction(function(s, dt)
			if failed then return end
			for _, st in ipairs(states) do
				local ok, err = pcall(st.fade and ApplyFade or Apply, st, dt)
				if not ok then
					-- 毎フレーム同じエラーでログを埋めないよう、最初の 1 回で止める。
					failed = true
					Log("update error (stopped): %s", tostring(err))
					return
				end
			end
		end)
	end,
	OffCommand = function(self)
		pcall(function() self:SetUpdateFunction(nil) end)
		for _, state in ipairs(activeStates) do
			pcall(DDRCompatRestoreDrawFade,state,GAMESTATE:GetPlayerState(state.pn))
			pcall(function() (state.fade and FadeRestore or RestoreAlpha)(state, GAMESTATE:GetPlayerState(state.pn)) end)
		end
		activeStates = {}
		constantHoldAlpha = {}
	end,
}
