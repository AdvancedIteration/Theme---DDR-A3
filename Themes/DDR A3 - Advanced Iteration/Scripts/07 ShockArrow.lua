-- =============================================================
-- ショックアローを「行」で数える(2026-09-08)
--
-- 本家 DDR は **ショックアロー 1 行を 1 ノーツ**として数える。
-- 一方 OutFox のエンジンは `.sm` の mine を **1 個ずつ**数えるので、
-- 総ノーツ数が膨らんで 1 点あたりの重みが小さくなり、スコアが本家とずれる。
--
-- 実測(検証/Tsukematsukeru.sm dance-single Challenge。タップ 276 / フリーズ 11 /
-- ショック 28 行 = mine 112 個)で、本家 2 例が**行数えなら円単位で一致**した:
--   全回避 991,940 : 行数え 991,940 / ノート数え 993,540
--   全部踏 890,010 : 行数え 890,010 / ノート数え 702,470
-- テスト環境のログ(962,180)は**ノート数えと一致** = 現行の実装がノート数え。
-- → docs/score.md
--
-- IMPORTANT: **パネル数で割ってはいけない。**
-- DOUBLE には**片側にだけショックアローがある譜面が存在する**(ユーザー指摘 2026-09-08)ので、
-- 「mine 数 ÷ 8」は成立しない。代わりに **「3 個以上の mine が同時にある行 = ショック 1 行」**
-- を採点・O.K./N.G.表示の互換基準にする。コンボ加算は別に、正確な行の全4列/片側4列/全8列だけで判定する。
--
-- IMPORTANT: 実測で分かったエンジンの挙動(ログの [ShockProbe]):
--   * `TapNoteScore_HitMine` は集計される(踏んだ mine ノート数)
--   * **`TapNoteScore_AvoidMine` の累計は常に 0**。判定イベントは飛ぶが
--     PlayerStageStats には集計されない
--   * `GetRadarActual().Mines` = **避けた** mine ノート数 /
--     `GetRadarPossible().Mines` = 全 mine ノート数(actual + HitMine = possible)
--
-- IMPORTANT: **`SHOCK_FIX_ENABLE = false` で全部が従来動作に戻る。** 切り分けの第一手。
-- =============================================================

-- ▼ 調整値 ------------------------------------------------------
SHOCK_FIX_ENABLE  = true   -- false でショックアロー関連の改修を丸ごと無効化する
SHOCK_MIN_PANELS  = 3      -- 同時にこの数以上の mine がある行を「ショックアロー 1 行」とみなす
SHOCK_PASS_MARGIN = 0.15   -- 行の拍をこの秒数ぶん過ぎたら「通過した」とみなす(実時間ではなく拍で使う)
SHOCK_LEGACY_HIT_TIME_SLACK = 0.05 -- rowless hit candidates: allow native input/update latency (seconds)
SHOCK_LEGACY_AVOID_TIME_SLACK = 0.001 -- reject a future note when a rowless avoid arrives
-- Native beat-to-row units: 0.4.19 uses 48; this 0.5 uses 768.
-- Confirmed from each installed EXE; keep exact rows separate from grouping.
SHOCK_JUDGMENT_ROWS_PER_BEAT = 48
if type(ProductVersion) == "function" then
	local ok, version = pcall(ProductVersion)
	if ok and tostring(version):match("^0%.5") then SHOCK_JUDGMENT_ROWS_PER_BEAT = 768 end
end
Trace("[ScoreCompat] judgmentRowsPerBeat=" .. SHOCK_JUDGMENT_ROWS_PER_BEAT)
-- ---------------------------------------------------------------

-- プレイヤー別の状態。ファイル外側に置くが、**1 曲ごとに ShockReset で必ず作り直す**
-- (BGAnimations と違い Scripts は 1 回しか読まれないので、持ち越しは自分で断つ)。
local STATE = {}

local function key(pn) return tostring(pn) end

local function blank()
	return {
		beats   = {},    -- ショック行の拍(昇順)
		mineRows = {}, strayJudged = {}, strayAvoided = 0,
		legacyTracks = {}, legacyJudged = {}, legacyEvents = setmetatable({}, { __mode = "k" }),
		legacyBlocked = {}, legacyMatched = 0,
		legacyStrayTracks = {}, legacyAggregateCounts = {}, legacyAnyHit = false,
		legacyAggregateEvents = setmetatable({}, { __mode = "k" }),
		legacyUncertainEvents = setmetatable({}, { __mode = "k" }),
		withheldShock = {},
		comboRows = {}, comboByRow = {}, comboPassN = 0, comboAvoided = 0,
		stray   = 0,     -- 3 個未満の孤立した mine の個数(ショックではないので個別に数える)
		hit     = {},    -- [index] = true (その行を踏んだ)
		hitN    = 0,
		passN   = 0,     -- 通過済みの行数(先頭から数えた本数)
		mines   = 0,     -- この譜面の mine ノートの総数(コースの分母補正に使う)
		scanned = false,
	}
end

-- =============================================================
-- コース通算の蓄積
-- IMPORTANT: **STATE は曲ごとに ShockReset() で消える**(ShockArrow/default.lua の
-- CurrentSongChangedMessageCommand)。一方コースのスコアもリザルトも**コース全体の合計**を
-- 扱うので、曲ごとの値をそのまま使うと最終曲ぶんしか反映されない
-- (2026-09-09 に FC 判定で発覚。同じ穴がスコアとリザルト表示にもあった)。
-- そこで曲が変わる直前に COURSE へ足し込み、「通算 = COURSE + 現在の曲」で答える。
local COURSE = {}

local function cst(pn)
	local k = key(pn)
	if not COURSE[k] then COURSE[k] = { mines = 0, counted = 0, hit = 0, avoided = 0, strayAvoided = 0 } end
	return COURSE[k]
end

function ShockCourseResetAll() COURSE = {} end

-- 曲が終わった時点で呼ぶ(ShockReset の直前)。スキャンできていない曲は何もしない。
function ShockCourseFlush(pn)
	local s = STATE[key(pn)]
	if not s or not s.scanned or s.flushed then return end
	s.flushed = true
	local c = cst(pn)
	c.anyHit = c.anyHit or ShockAnyHit(pn)
	c.mines   = c.mines   + (s.mines or 0)
	c.counted = c.counted + #s.beats + (s.stray or 0)
	-- 落ちた後(控えがある)は控えた時点の数だけ(2026-09-27。コースも落ちた時点で集計を止める)
	local hitN = s.frozen and s.frozen.hit or s.hitN
	c.hit     = c.hit     + hitN
	local av = ShockRowsAvoidedFinal(pn) or 0
	if av < 0 then av = 0 end
	c.avoided = c.avoided + av
	c.strayAvoided = c.strayAvoided + (s.frozen and s.frozen.strayAvoided or s.strayAvoided)
end

function ShockReset(pn)
	STATE[key(pn)] = blank()
	-- コースで落ちた人は、次の曲も最初から「控えあり(0 行)」= 以後のショックを数えない
	local c = COURSE[key(pn)]
	if c and c.failed then STATE[key(pn)].frozen = { hit = 0, pass = 0, strayAvoided = 0, comboAvoided = 0 } end
end

function ShockResetAll()
	STATE = {}
end

local function st(pn)
	local k = key(pn)
	if not STATE[k] then STATE[k] = blank() end
	return STATE[k]
end

-- Player:GetNoteData() の戻りからショック行を組み立てる。
-- 1 件は { beat, column, notetype, quantization, length }。
-- timingはSteps所有のTimingData。ワープ/FAKEで判定できないmineを数えない。
-- 戻り値: 行数(スキャンできなければ nil)
function ShockScanFromNoteData(pn, nd, timing)
	if type(nd) ~= "table" then return nil end
	local s = st(pn)
	-- 拍ごとに mine の数を数える
	local perBeat, order, exactRows, groupIndex = {}, {}, {}, {}
	local comboCandidates, comboColumns = {}, 0
	pcall(function() comboColumns = GAMESTATE:GetCurrentStyle():ColumnsPerPlayer() end)
	if comboColumns ~= 4 and comboColumns ~= 8 then comboColumns = 0 end
	local filterTiming = timing ~= nil and type(timing.IsJudgableAtBeat) == "function"
	local judgable, skipped = {}, 0
	for _, n in ipairs(nd) do
		local nt = n[3] or n.notetype
		if nt == "TapNoteType_Mine" then
			local b = n[1] or n.beat
			if type(b) == "number" then
				local accepted = true
				if filterTiming then
					if judgable[b] == nil then
						local ok, value = pcall(function() return timing:IsJudgableAtBeat(b) end)
						if not ok or type(value) ~= "boolean" then
							Trace("[ScoreAudit] timing filter failed pn=" .. tostring(pn) .. "; using raw scan")
							return ShockScanFromNoteData(pn, nd)
						end
						judgable[b] = value
					end
					accepted = judgable[b]
				end
				if not accepted then
					skipped = skipped + 1
				else
					-- Native row identity absorbs float noise without merging distinct
					-- dense rows (especially the 768 rows/beat used by 0.5).
					local bk = math.floor(b * SHOCK_JUDGMENT_ROWS_PER_BEAT + 0.5)
					if perBeat[bk] == nil then perBeat[bk] = 0; order[#order+1] = bk end
					perBeat[bk] = perBeat[bk] + 1
					local row = math.floor(b * SHOCK_JUDGMENT_ROWS_PER_BEAT + 0.5)
					exactRows[row] = bk
					-- GetNoteData uses one-based columns; judgment FirstTrack uses zero-based tracks.
					local column = n[2] or n.column
					local candidate = comboCandidates[row]
					if not candidate then
						candidate = { columns = {}, count = 0 }
						comboCandidates[row] = candidate
					end
					if type(column) ~= "number" or column ~= math.floor(column) or column < 1 or column > comboColumns then
						candidate.invalid = true
					elseif not candidate.columns[column] then
						candidate.columns[column] = true
						candidate.count = candidate.count + 1
					end
				end
			end
		end
	end
	table.sort(order)
	local beats, stray = {}, 0
	for _, bk in ipairs(order) do
		if perBeat[bk] >= SHOCK_MIN_PANELS then
			beats[#beats+1] = bk / SHOCK_JUDGMENT_ROWS_PER_BEAT
			groupIndex[bk] = #beats
		else
			-- 3 個未満の孤立した mine。DDR の公式譜面には存在しないが、変換譜面にはあり得る。
			-- これはショックアローではないので行にまとめず、**従来どおり 1 個 1 ノーツ**として残す
			-- (ここで捨てると総ノーツ数が減って、その譜面のスコアが従来と変わってしまう)。
			stray = stray + perBeat[bk]
		end
	end
	local mineTotal = 0
	for _, bk in ipairs(order) do mineTotal = mineTotal + perBeat[bk] end
	s.mineRows = {}
	for row, bk in pairs(exactRows) do s.mineRows[row] = { shockIndex = groupIndex[bk] } end
	-- 0.4.19 mine messages have FirstTrack but no Row. Retain the actual
	-- post-transform, timing-filtered mine sequence for each native track.
	s.legacyTracks, s.legacyJudged, s.legacyBlocked = {}, {}, {}
	s.legacyEvents, s.legacyMatched = setmetatable({}, { __mode = "k" }), 0
	s.legacyStrayTracks, s.legacyAggregateCounts, s.withheldShock = {}, {}, {}
	s.legacyAggregateEvents = setmetatable({}, { __mode = "k" })
	s.legacyUncertainEvents = setmetatable({}, { __mode = "k" })
	s.legacyAnyHit = false
	for _, n in ipairs(nd) do
		local b, column, nt = n[1] or n.beat, n[2] or n.column, n[3] or n.notetype
		if nt == "TapNoteType_Mine" and type(b) == "number" and type(column) == "number"
			and column >= 1 and column == math.floor(column) and (not filterTiming or judgable[b]) then
			local row, second = math.floor(b * SHOCK_JUDGMENT_ROWS_PER_BEAT + 0.5), nil
			if timing and type(timing.GetElapsedTimeFromBeat) == "function" then
				local ok, value = pcall(function() return timing:GetElapsedTimeFromBeat(b) end)
				if ok and type(value) == "number" then second = value end
			end
			local track = column - 1
			s.legacyTracks[track] = s.legacyTracks[track] or {}
			s.legacyTracks[track][#s.legacyTracks[track] + 1] = { row = row, second = second }
		end
	end
	for track, notes in pairs(s.legacyTracks) do
		table.sort(notes, function(a, b) return a.row < b.row end)
		local onlyStrays = true
		for _, note in ipairs(notes) do
			if s.mineRows[note.row].shockIndex then onlyStrays = false; break end
		end
		s.legacyStrayTracks[track] = onlyStrays
	end
	-- Combo eligibility uses exact native rows, independently of the historical score grouping.
	local comboOrder, comboRows, comboByRow = {}, {}, {}
	for row in pairs(comboCandidates) do comboOrder[#comboOrder + 1] = row end
	table.sort(comboOrder)
	for _, row in ipairs(comboOrder) do
		local candidate = comboCandidates[row]
		local c = candidate.columns
		local left = c[1] and c[2] and c[3] and c[4]
		local right = c[5] and c[6] and c[7] and c[8]
		local eligible = candidate.count == 4 and (left or (comboColumns == 8 and right))
			or (comboColumns == 8 and candidate.count == 8 and left and right)
		if not candidate.invalid and eligible then
			local entry = { row = row, beat = row / SHOCK_JUDGMENT_ROWS_PER_BEAT,
				columns = c, index = #comboRows + 1, hit = false }
			comboRows[#comboRows + 1], comboByRow[row] = entry, entry
		end
	end
	s.comboRows, s.comboByRow, s.comboPassN, s.comboAvoided = comboRows, comboByRow, 0, 0
	s.strayJudged, s.strayAvoided, s.strayWarned = {}, 0, false
	s.mines   = mineTotal
	s.stray   = stray
	s.beats   = beats
	s.hit     = {}
	s.hitN    = 0
	s.passN   = 0
	s.scanned = true
	Trace(string.format("[ScoreAudit] scan pn=%s shockRows=%d strayMines=%d mineNotes=%d counted=%d timingFiltered=%s skippedMines=%d",
		tostring(pn), #beats, stray, mineTotal, #beats + stray, tostring(filterTiming), skipped))
	Trace(string.format("[ShockCombo] scan pn=%s columns=%d eligibleRows=%d", tostring(pn), comboColumns, #comboRows))
	return #beats
end

function ShockScanned(pn)      return st(pn).scanned end
function ShockRowTotal(pn)     return #(st(pn).beats) end
local function WithheldShocks(s, passedOnly)
	local n = 0
	for idx in pairs(s.withheldShock) do
		if not s.hit[idx] and (not passedOnly or idx <= s.passN) then n = n + 1 end
	end
	return n
end
function ShockRowsHit(pn)
	local s = st(pn)
	if s.frozen then return s.frozen.hit end
	return s.hitN
end
function ShockRowsPassed(pn)
	local s = st(pn)
	if s.frozen then return s.frozen.pass end
	return s.passN
end

-- 落ちた時点の行数を控える(2026-09-26。→ docs/fail-behavior.md 段階 3)。
-- 以後、踏んだ行 / 避けた行の数はこの値を返す(表示の O.K. / N.G. と内部の hit[] は動き続ける)。
-- 控えは ShockReset(曲の頭)で消える。
function ShockFreeze(pn)
	local s = st(pn)
	if s.frozen then return end
	s.frozen = { hit = s.hitN, pass = s.passN, strayAvoided = s.strayAvoided,
		comboAvoided = s.comboAvoided, withheld = WithheldShocks(s, true) }
	if GAMESTATE:IsCourseMode() then cst(pn).failed = true end
end
function ShockFrozen(pn) return st(pn).frozen ~= nil end

-- 通過済みのうち踏まなかった行数。スコアの加点対象はこれ。
function ShockRowsAvoided(pn)
	local s = st(pn)
	local withheld = s.frozen and (s.frozen.withheld or 0) or WithheldShocks(s, true)
	local n = ShockRowsPassed(pn) - ShockRowsHit(pn) - withheld
	if n < 0 then n = 0 end
	return n
end

-- Combo-only count. Scores and O.K./N.G. still use the original shock-row counters.
function ShockComboRowsAvoided(pn)
	if SHOCK_FIX_ENABLE ~= true then return 0 end
	local s = st(pn)
	if not s.scanned then return 0 end
	return s.frozen and (s.frozen.comboAvoided or 0) or s.comboAvoided
end

local function MarkComboHit(s, row, track)
	if s.frozen then return end
	local entry = s.comboByRow[row]
	if not entry or entry.hit or not entry.columns[track + 1] then return end
	entry.hit = true
	if entry.index <= s.comboPassN then s.comboAvoided = math.max(0, s.comboAvoided - 1) end
end

-- 現在の拍までに通過した行数を更新する。戻り値: 今回新たに通過した行の index の配列
function ShockAdvance(pn, beat)
	local s = st(pn)
	local newly = nil
	while s.passN < #s.beats and beat >= s.beats[s.passN + 1] + SHOCK_PASS_MARGIN do
		s.passN = s.passN + 1
		newly = newly or {}
		newly[#newly+1] = s.passN
	end
	if not s.frozen then
		while s.comboPassN < #s.comboRows and beat >= s.comboRows[s.comboPassN + 1].beat + SHOCK_PASS_MARGIN do
			s.comboPassN = s.comboPassN + 1
			if not s.comboRows[s.comboPassN].hit then s.comboAvoided = s.comboAvoided + 1 end
		end
	end
	return newly
end

-- 指定の拍に最も近いショック行の index を返す。1 拍以上離れていたら nil。
function ShockRowAtBeat(pn, beat)
	local s = st(pn)
	if #s.beats == 0 then return nil end
	local best, bestd = nil, nil
	for i = 1, #s.beats do
		local d = math.abs(s.beats[i] - beat)
		if bestd == nil or d < bestd then best, bestd = i, d end
	end
	if best == nil or bestd > 1.0 then return nil end
	return best
end

function ShockRowIsHit(pn, idx)
	local s = st(pn)
	return idx ~= nil and s.hit[idx] == true
end

-- 現在の拍に最も近いショック行を「踏んだ」ことにする。
-- 戻り値: 新たに踏んだ行なら index、既に踏んでいた行 / 該当なしなら nil
function ShockMarkHitAtBeat(pn, beat)
	local s = st(pn)
	local best = ShockRowAtBeat(pn, beat)
	if best == nil then return nil end
	if s.hit[best] then return nil end
	s.hit[best] = true
	s.hitN = s.hitN + 1
	return best
end

-- 0.4.19 broadcasts avoided mines in row order within each track, once per
-- note (native bHidden prevents replay). Hits can precede an earlier avoid;
-- match hits only when chart-owned timing leaves a single possible note.
-- Never choose the nearest shock across columns or guess an ambiguous hit.
local function SuspendLegacyTrack(pn, s, track, event, reason, currentShock)
	s.legacyBlocked[track], s.legacyAnyHit = true, true
	local possibleShock = false
	-- A suspended column also loses the identities of FUTURE notifications.
	-- Do not award those shocks merely because their beat passes. Keep unknown
	-- rows separate from actual hits; no invented N.G. count or guessed row.
	for _, note in ipairs(s.legacyTracks[track] or {}) do
		local id = tostring(note.row) .. ":" .. tostring(track)
		local info = s.mineRows[note.row]
		if not s.legacyJudged[id] and info and info.shockIndex then
			s.withheldShock[info.shockIndex] = true
			MarkComboHit(s, note.row, track)
			possibleShock = true
		end
	end
	s.legacyUncertainEvents[event] = possibleShock and currentShock ~= false and "pending" or "none"
	Trace("[MineCompat] " .. reason .. " pn=" .. tostring(pn) .. " track=" .. track
		.. "; column suspended, unresolved shocks withheld")
end

local function LegacyMineRow(pn, s, event, track, tns)
	local cached = s.legacyEvents[event]
	if cached then return cached end
	if s.legacyBlocked[track] then
		if tns == "TapNoteScore_HitMine" and not s.legacyUncertainEvents[event] then
			SuspendLegacyTrack(pn, s, track, event, "hit on suspended column")
		end
		return nil
	end
	local notes = s.legacyTracks[track]
	if not notes then return nil end
	local now
	pcall(function() now = GAMESTATE:GetPlayerState(pn):GetSongPosition():GetMusicSeconds() end)
	local chosen
	if tns == "TapNoteScore_AvoidMine" then
		for _, note in ipairs(notes) do
			if not s.legacyJudged[tostring(note.row) .. ":" .. tostring(track)] then
				-- No beat approximation: consume the oldest native notification
				-- for this column, after excluding already identified early hits.
				if type(now) == "number" and note.second and note.second > now + SHOCK_LEGACY_AVOID_TIME_SLACK then return nil end
				chosen = note
				break
			end
		end
	else
		if type(now) ~= "number" then
			SuspendLegacyTrack(pn, s, track, event, "missing hit clock")
			return nil
		end
		local window, scale, add, rate, latency = 0.09, 1, 0, 1, 0
		pcall(function()
			window = PREFSMAN:GetPreference("TimingWindowSecondsMine")
			scale = PREFSMAN:GetPreference("TimingWindowScale")
			add = PREFSMAN:GetPreference("TimingWindowAdd")
			latency = PREFSMAN:GetPreference("MaxInputLatencySeconds")
		end)
		pcall(function() rate = GAMESTATE:GetSongOptionsObject("ModsLevel_Current"):MusicRate() end)
		local tolerance = ((tonumber(window) or 0.09) * (tonumber(scale) or 1) + (tonumber(add) or 0))
			* (tonumber(rate) or 1) + (tonumber(latency) or 0) + SHOCK_LEGACY_HIT_TIME_SLACK
		local candidates = {}
		for _, note in ipairs(notes) do
			if note.second and math.abs(note.second - now) <= tolerance
				and not s.legacyJudged[tostring(note.row) .. ":" .. tostring(track)] then
				candidates[#candidates + 1] = note
			end
		end
		if #candidates == 1 then chosen = candidates[1]
		else
			-- There is insufficient information in the native event to recover
			-- which of these mines was hit. Stop consuming this column rather
			-- than shift every later notification onto the wrong note.
			local currentShock = #candidates == 0
			for _, note in ipairs(candidates) do
				if s.mineRows[note.row].shockIndex then currentShock = true end
			end
			SuspendLegacyTrack(pn, s, track, event,
				string.format("ambiguous-hit seconds=%.6f candidates=%d", now, #candidates), currentShock)
		end
	end
	if not chosen then return nil end
	s.legacyJudged[tostring(chosen.row) .. ":" .. tostring(track)] = tns
	s.legacyEvents[event] = chosen.row
	s.legacyMatched = s.legacyMatched + 1
	if s.legacyMatched <= 3 then
		Trace(string.format("[MineCompat] rowless pn=%s track=%d row=%d judgment=%s",
			tostring(pn), track, chosen.row, tns))
	end
	return chosen.row
end

function ShockMineCompatAudit(pn)
	local s = st(pn)
	local blocked = 0
	for _ in pairs(s.legacyBlocked) do blocked = blocked + 1 end
	if s.legacyMatched > 0 or blocked > 0 then
		Trace(string.format("[MineCompat] summary pn=%s matched=%d mines=%d blockedTracks=%d strayAvoided=%d withheldShocks=%d",
			tostring(pn), s.legacyMatched, s.mines, blocked, ShockStrayAvoided(pn), WithheldShocks(s, false)))
	end
end

-- Use native Row whenever provided; the rowless compatibility path is per-track.
function ShockRecordMineJudgment(pn, event)
	local s = st(pn)
	if not s.scanned or s.frozen or type(event) ~= "table" then return end
	local tns = event.TapNoteScore
	if tns ~= "TapNoteScore_AvoidMine" and tns ~= "TapNoteScore_HitMine" then return end
	local row, track = event.Row, event.FirstTrack
	if row == nil and s.legacyStrayTracks[track] then
		-- Every mine in this column is a separate, equal-weight scoring item.
		-- Its native row is irrelevant: count each native notification once.
		-- This handles dense hits, stops/delays and missing clocks exactly.
		if s.legacyAggregateEvents[event] then return end
		s.legacyAggregateEvents[event] = true
		local n = (s.legacyAggregateCounts[track] or 0) + 1
		if n > #s.legacyTracks[track] then
			Trace("[MineCompat] extra stray notification pn=" .. tostring(pn) .. " track=" .. track)
			return
		end
		s.legacyAggregateCounts[track] = n
		s.legacyMatched = s.legacyMatched + 1
		if tns == "TapNoteScore_AvoidMine" then s.strayAvoided = s.strayAvoided + 1
		else s.legacyAnyHit = true end
		return
	end
	if row == nil and type(track) == "number" and track >= 0 and track == math.floor(track) then
		row = LegacyMineRow(pn, s, event, track, tns)
	end
	local info = type(row) == "number" and s.mineRows[row] or nil
	if not info or type(track) ~= "number" or track < 0 or track ~= math.floor(track) then
		if not s.strayWarned then
			s.strayWarned = true
			Trace("[ScoreAudit] unmatched mine judgment pn=" .. tostring(pn) .. " row=" .. tostring(row) .. " track=" .. tostring(track))
		end
		return
	end
	s.legacyJudged[tostring(row) .. ":" .. tostring(track)] = tns
	if tns == "TapNoteScore_HitMine" then MarkComboHit(s, row, track) end
	if info.shockIndex then return row end
	local id = tostring(row) .. ":" .. tostring(track)
	local before = s.strayJudged[id]
	-- Hit wins if conflicting/duplicate notifications ever occur.
	if before == "TapNoteScore_HitMine" or before == tns then return row end
	if before == "TapNoteScore_AvoidMine" then s.strayAvoided = s.strayAvoided - 1 end
	s.strayJudged[id] = tns
	if tns == "TapNoteScore_AvoidMine" then s.strayAvoided = math.min(s.stray, s.strayAvoided + 1) end
	return row
end

function ShockStrayAvoided(pn)
	local s = st(pn)
	return s.frozen and s.frozen.strayAvoided or s.strayAvoided
end

-- Separate score totals from the existing shock-only O.K./N.G. counts.
function ShockScoreAvoided(pn) return ShockRowsAvoided(pn) + ShockStrayAvoided(pn) end
function ShockScoreAvoidedFinal(pn)
	local rows = ShockRowsAvoidedFinal(pn)
	if rows == nil then return nil end
	return rows + ShockStrayAvoided(pn)
end
function ShockTotalScoreAvoided(pn)
	return ShockTotalAvoided(pn) + cst(pn).strayAvoided + ShockStrayAvoided(pn)
end

function ShockMarkHitFromJudgment(pn, event, fallbackBeat)
	local s = st(pn)
	local resolved = ShockRecordMineJudgment(pn, event)
	local row = type(event.Row) == "number" and event.Row or resolved
	local info = type(row) == "number" and s.mineRows[row] or nil
	if not info then
		if event.Row == nil then
			if s.legacyUncertainEvents[event] == "pending" then
				s.legacyUncertainEvents[event] = "consumed"
				return 0 -- conservative combo break, not an invented shock row
			end
			return nil
		end
		-- An explicit native row outside the scanned chart is not evidence
		-- that the nearest valid shock was hit (e.g. excluded/changed notes).
		return nil
	end
	local idx = info.shockIndex
	if not idx or s.hit[idx] then return nil end
	s.hit[idx], s.hitN = true, s.hitN + 1
	return idx
end

-- =============================================================
-- スコア側から使うヘルパ
-- =============================================================

-- 総ノーツ数に足すべきショックの数を返す。
-- 行数が分かっていればその数、分からなければ従来どおり mine ノート数を返す。
function ShockCountForTotal(pn, mineNotes)
	if not SHOCK_FIX_ENABLE then return mineNotes end
	local s = st(pn)
	if not s.scanned then return mineNotes end
	-- ショックは 1 行 1 ノーツ、孤立 mine は従来どおり 1 個 1 ノーツ
	return #s.beats + (s.stray or 0)
end

-- 加点対象の「避けたショック」の数を返す。
-- スキャンできていなければ nil(呼び出し側は従来の AvoidMine を使う)。
function ShockAvoidedForScore(pn)
	if not SHOCK_FIX_ENABLE then return nil end
	local s = st(pn)
	if not s.scanned then return nil end
	return ShockScoreAvoided(pn)
end

-- リザルト表示・FC 判定用。曲が終わった後は「通過済み = 全部」なので
-- 避けた行数 = 全行 - 踏んだ行数 でよい。
-- 落ちた回は「落ちた時点までに通過した行 - 踏んだ行」(それ以降の行は O.K. にも Miss にも数えない)。
function ShockRowsAvoidedFinal(pn)
	local s = st(pn)
	if not s.scanned then return nil end
	if s.frozen then
		local n = s.frozen.pass - s.frozen.hit - (s.frozen.withheld or 0)
		if n < 0 then n = 0 end
		return n
	end
	return #s.beats - s.hitN - WithheldShocks(s, false)
end

-- =============================================================
-- コース通算の値(= 蓄積 + 現在の曲)。**コースではこちらを使う。**
-- 単曲では蓄積が空なので、単曲用の関数と同じ値になる。
-- IMPORTANT: 未プレーの曲は mine 数も行数も分からないので**含まれない**。
-- スコアの分母補正はスキャン済みのぶんだけ当てる(未プレーの曲は補正 0 で、
-- その曲に入った時点で足りるようになる。最終曲の判定時点では全曲ぶんが揃う)。
function ShockTotalMines(pn)
	local s = STATE[key(pn)]
	return cst(pn).mines + ((s and s.scanned) and (s.mines or 0) or 0)
end

function ShockTotalCounted(pn)
	local s = STATE[key(pn)]
	return cst(pn).counted + ((s and s.scanned) and (#s.beats + (s.stray or 0)) or 0)
end

function ShockTotalHit(pn)
	local s = STATE[key(pn)]
	return cst(pn).hit + ((s and s.scanned) and ShockRowsHit(pn) or 0)
end

-- プレー中の加点用(通過済みのぶんだけ)
function ShockTotalAvoided(pn)
	return cst(pn).avoided + ShockRowsAvoided(pn)
end

-- リザルト用(曲が終わっているので「全行 - 踏んだ行」)
function ShockTotalAvoidedFinal(pn)
	local s = STATE[key(pn)]
	local cur = 0
	if s and s.scanned then
		cur = ShockRowsAvoidedFinal(pn) or 0
		if cur < 0 then cur = 0 end
	end
	return cst(pn).avoided + cur
end

-- その譜面のショックを 1 つでも踏んだか(FC 判定に使う)
function ShockAnyHit(pn)
	local s = st(pn)
	if GAMESTATE:IsCourseMode() and cst(pn).anyHit then return true end
	if not s.scanned then return false end
	if s.legacyAnyHit then return true end
	if s.hitN > 0 then return true end
	for _, judgment in pairs(s.strayJudged) do
		if judgment == "TapNoteScore_HitMine" then return true end
	end
	return false
end

-- HighScore から「ショックアローを踏んだか」を見る(選曲画面 / コース画面のクリアランプ用)。
-- 記録側は mine を 1 個ずつ数えているので、0 でなければ踏んだと判断できる。
function ShockHitInHighScore(hs)
	if hs == nil then return false end
	local ok, n = pcall(function() return hs:GetTapNoteScore("TapNoteScore_HitMine") end)
	return ok and type(n) == "number" and n > 0
end

-- ==== アシスト(CUT / JUMP OFF / FREEZE OFF)でフルコンボ不可(2026-10-01) ====
-- 本家(bemaniwiki): 易化オプションで該当する矢印が 1 つでも消えたらフルコンボ不可能。
-- 「消えたか」は推測しない(8 分の無い曲の CUT は何も消さない)。
-- **判定された数(タップの行 = W1..W5 + Miss / フリーズ = Held + LetGo + MissedHold)が
-- 譜面の数(レーダーの TapsAndHolds / Holds + Rolls)より少なければ消えている。**
-- タップの判定数は行単位(同時踏みは 1。2026-09-08 の実機ログで確認済み)。
ASSIST_BLOCKS_FC = true
local function HasAssistMod(mods)
	if type(mods) ~= "string" then return false end
	mods = string.lower(mods)
	return string.find(mods, "little", 1, true) ~= nil or string.find(mods, "nojumps", 1, true) ~= nil
		or string.find(mods, "noholds", 1, true) ~= nil
		or ((type(Cut2Supported)~="function" or Cut2Supported())
			and string.find(mods, "dizzyholds", 1, true) ~= nil) -- Ignore unsupported saved CUT2 markers.
end
local function RadarOf(steps, cat)
	local ok, v = pcall(function() return steps:GetRadarValues(PLAYER_1):GetValue(cat) end)
	return (ok and type(v) == "number") and v or 0
end
local function ChartCounts(stepsList)
	local taps, holds = 0, 0
	for _, s in ipairs(stepsList) do
		if s then
			taps  = taps + RadarOf(s, "RadarCategory_TapsAndHolds")
			holds = holds + RadarOf(s, "RadarCategory_Holds") + RadarOf(s, "RadarCategory_Rolls")
		end
	end
	return taps, holds
end
local function StepsListOf(st)
	if st == nil then return {} end
	if st.GetTrailEntries then
		local list = {}
		pcall(function() for _, e in ipairs(st:GetTrailEntries()) do list[#list+1] = e:GetSteps() end end)
		return list
	end
	return { st }
end
-- tap(name) / hold(name) は判定数を返す関数(HighScore と PlayerStageStats で名前が違うため)
local function Removed(mods, stepsList, tap, hold)
	if ASSIST_BLOCKS_FC ~= true or not HasAssistMod(mods) or #stepsList == 0 then return false end
	local ct, ch = ChartCounts(stepsList)
	local jt = 0
	for _, n in ipairs({ "W1", "W2", "W3", "W4", "W5", "Miss" }) do jt = jt + (tap("TapNoteScore_" .. n) or 0) end
	local jh = 0
	for _, n in ipairs({ "Held", "LetGo", "MissedHold" }) do jh = jh + (hold("HoldNoteScore_" .. n) or 0) end
	return (ct > 0 and jt < ct) or (ch > 0 and jh < ch)
end
-- 記録(HighScore)用。ミス数に足す形で使う(0 / 1)。
function AssistFCPenalty(hs, stepsOrTrail)
	if hs == nil then return 0 end
	local ok, r = pcall(function()
		return Removed(hs:GetModifiers(), StepsListOf(stepsOrTrail),
			function(n) return hs:GetTapNoteScore(n) end, function(n) return hs:GetHoldNoteScore(n) end)
	end)
	return (ok and r) and 1 or 0
end
local function AssistBlocksStage(pss)
	local ok, r = pcall(function()
		local list = pss:GetPlayedSteps()
		return Removed(pss:GetHighScore():GetModifiers(), (type(list) == "table") and list or {},
			function(n) return pss:GetTapNoteScores(n) end, function(n) return pss:GetHoldNoteScores(n) end)
	end)
	return ok and r == true
end
local function AssistBlocksPlay(pn)
	local ok, r = pcall(function()
		local pss = STATSMAN:GetCurStageStats():GetPlayerStageStats(pn)
		local st
		if GAMESTATE:IsCourseMode() then st = GAMESTATE:GetCurrentTrail(pn) else st = GAMESTATE:GetCurrentSteps(pn) end
		return Removed(GAMESTATE:GetPlayerState(pn):GetPlayerOptionsString("ModsLevel_Current"), StepsListOf(st),
			function(n) return pss:GetTapNoteScores(n) end, function(n) return pss:GetHoldNoteScores(n) end)
	end)
	return ok and r == true
end

-- プレー直後のフルコンボ判定に使う。ショックを 1 つでも踏んでいたら false。
-- IMPORTANT: エンジンの `pss:FullCombo()` は **ショックアローを見ていない**
-- (2026-09-08 の実機ログ: HitMine=10 でも FullCombo=true)。必ずこれを併用する。
function ShockBlocksFullCombo(pn)
	-- アシストで矢印が消えた回もここで弾く(呼び出し側は全部これを見ている)
	if AssistBlocksPlay(pn) then return true end
	if SHOCK_FIX_ENABLE ~= true then return false end
	if type(ShockAnyHit) ~= "function" then return false end
	return ShockAnyHit(pn) == true
end

-- ステージの集計からショックを踏んだかを見る(トータルリザルト用)。
-- IMPORTANT: **行数は要らない。** 0 かどうかを見るだけなので mine ノート単位の
-- `HitMine` で足りる。トータルリザルトは各ステージの PlayerStageStats を持っているので、
-- **曲ごとに正しく判定できる**(ショック行数を持ち回る必要が無い)。
function ShockHitInStageStats(pss)
	if pss == nil then return false end
	if AssistBlocksStage(pss) then return true end
	if SHOCK_FIX_ENABLE ~= true then return false end
	local ok, n = pcall(function() return pss:GetTapNoteScores("TapNoteScore_HitMine") end)
	return ok and type(n) == "number" and n > 0
end

-- ノートフィールドの中心 x。**表示側の 2 か所で共有する**
-- (`ScreenGameplay decorations/ShockArrow/default.lua` の感電演出と、
--  `BGAnimations/_ShockLabel.lua` の O.K./N.G. ラベル)。
-- IMPORTANT: 以前は ShockArrow の local だった。ラベルを別の層へ分けた 2026-09-09 に、
-- **2 か所へ写して食い違うのを避けるため**ここへ出した。求め方は FullCombo/default.lua と同じ。
function ShockFieldX(pn)
	local st = GAMESTATE:GetCurrentStyle():GetStepsType()
	if st == "StepsType_Dance_Double" or st == "StepsType_Dance_Solo"
		or Center1Player() then
		return SCREEN_WIDTH / 2
	end
	local np = GAMESTATE:GetNumPlayersEnabled()
	local ns = GAMESTATE:GetNumSidesJoined()
	local strPlayer = (np == 1) and "OnePlayer" or "TwoPlayers"
	local strSide   = (ns == 1) and "OneSide" or "TwoSides"
	local ok, x = pcall(function()
		return THEME:GetMetric("ScreenGameplay", "Player"..ToEnumShortString(pn)..strPlayer..strSide.."X")
	end)
	if ok and type(x) == "number" then return x end
	return SCREEN_WIDTH / 2
end
