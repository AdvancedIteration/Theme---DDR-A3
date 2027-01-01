-- 適正レベル測定(DDR WORLD の LET'S CHECK YOUR LEVEL! = 専用曲「Steps to the Star」)。→ docs/legacy-diff.md「B-2」
--
-- 本家: 1st STAGE に失敗したノーマルプレーの救済として自動で流れる(bemaniwiki / RemyWiki)。
-- このテーマ(A 案。2026-09-24 ユーザー確定): **普通に選べる曲**として扱い、この曲のときだけプレーを強制する。
--   ・ゲージ … 満タン開始・減らない(段位ゲージと同じく [LifeMeterBar] の増減を差し替える。98_Scripts_FlareGauge.lua)
--   ・ゲージ種別 … NORMAL(bar)に強制。フレア / LIFE4 / RISKY を選んでいても、この曲だけ NORMAL
--   ・速度 … x1 に強制。プレー中の速度変更も無効
--   ・オプション画面では変えられる(見た目は x1 にフォーカス)が、プレーでは強制(DDR SELECTION 1st と同じ作法)
--   ・上部のステージ表示 CHECKING / 説明画像 3 枚 / ゲージの白黒点滅(Legacy から移植)
-- 強制はプロファイルに残さない: 曲の前に Preferred を控え、リザルトの後(ScreenProfileSave の前)に戻す。
LCYL_ENABLE = true
LCYL_TRACE  = false
LCYL_TITLES  = { ["steps to the star"] = true, ["let's check your level!"] = true }   -- 小文字で比べる(表示名 / 翻字名 / 曲フォルダ名)
LCYL_FORCED_MODS = "1x, bar, no randomspeed"      -- ModsLevel_Preferred / Song / Current に当てる
-- オプション画面で「見た目だけ」強制値にフォーカスを移す行(0 始まり)。Speed の 3 = x1
LCYL_FORCED_CHOICE = { Speed = 3 }
-- ゲージ(満タン開始・減らない・増えない)
LCYL_GAUGE = { Change = 0, Initial = 1.0, Danger = 0.0 }

local function Log(msg) if LCYL_TRACE then Trace("[LCYL] " .. msg) end end

function IsLCYLSong(song)
	if not LCYL_ENABLE or not song then return false end
	local ok, hit = pcall(function()
		local names = { song:GetDisplayFullTitle(), song:GetTranslitFullTitle() }
		local dir = song:GetSongDir() or ""
		names[#names + 1] = string.match(dir, "([^/]+)/*$")
		for _, n in ipairs(names) do
			if type(n) == "string" and LCYL_TITLES[string.lower(n)] then return true end
		end
		return false
	end)
	return ok and hit == true
end

function LCYLActive()
	if not LCYL_ENABLE then return false end
	if GAMESTATE:IsCourseMode() then return false end
	return IsLCYLSong(GAMESTATE:GetCurrentSong())
end

-- 控え(曲の前の Preferred と FlareMode)。素の Lua グローバルなので画面をまたいで残る
LCYL_SAVED = LCYL_SAVED or { pref = {}, flareSet = false, flare = nil }

-- 強制を当てる。ステージ情報画面の in.lua(控え + Preferred)と、
-- ゲームプレイの decorations(Speed-Appearance が Preferred を書き直した後)から呼ぶ。
function LCYLApply(pn, quiet)
	if not LCYLActive() then return false end
	if not LCYL_SAVED.flareSet then
		LCYL_SAVED.flareSet = true
		LCYL_SAVED.flare = FlareMode
		FlareMode = nil
	end
	FlareMode = nil
	local ok = pcall(function()
		local ps = GAMESTATE:GetPlayerState(pn)
		if LCYL_SAVED.pref[pn] == nil then
			LCYL_SAVED.pref[pn] = ps:GetPlayerOptionsString("ModsLevel_Preferred")
			Log("控え pn=" .. tostring(pn) .. " " .. tostring(LCYL_SAVED.pref[pn]))
		end
		for _, lv in ipairs({ "ModsLevel_Preferred", "ModsLevel_Song", "ModsLevel_Current" }) do
			local po = ps:GetPlayerOptions(lv)
			po:FromString(LCYL_FORCED_MODS)
		end
	end)
	if not quiet then Log("強制 pn=" .. tostring(pn) .. " ok=" .. tostring(ok)) end
	return ok
end

-- 控えへ戻す。リザルトの後(プロファイル保存の前)/ 選曲画面 / セッション開始で呼ぶ。何度呼んでもよい。
function LCYLRestore(where)
	local any = false
	for pn, str in pairs(LCYL_SAVED.pref) do
		any = true
		local ok = pcall(function()
			GAMESTATE:GetPlayerState(pn):SetPlayerOptions("ModsLevel_Preferred", str)
		end)
		Log("戻す(" .. tostring(where) .. ") pn=" .. tostring(pn) .. " ok=" .. tostring(ok))
	end
	LCYL_SAVED.pref = {}
	if LCYL_SAVED.flareSet then
		any = true
		FlareMode = LCYL_SAVED.flare
		LCYL_SAVED.flareSet = false
		LCYL_SAVED.flare = nil
	end
	return any
end

-- ============================================================
-- 測定(LET'S CHECK YOUR LEVEL! だけ)。2026-09-25 ユーザーと相談して決めた方式(公式の算出方法は不明):
--   ① 譜面を密度の段階で 6 つに区切る(LCYL_SEGMENTS。拍で開始位置)
--   ② 段階ごとに判定を重み付けで点数化し(LCYL_WEIGHT)、割合がその段階の LCYL_PASS 以上なら足あとを点灯
--   ③ 適正レベル = 1 段階目から**続けて**点灯した数(1〜6。0 個でも 1)
--   ④ 6 段階すべてが LCYL_OVER 以上(満点に近い)なら「6↑」
-- タップの判定は「譜面の行の順」に 1 つずつ割り当てる(判定が来た時刻ではなく、どの行の判定かで段階を決める)。
-- フリーズの O.K. / N.G. はその時点の拍の段階に入れる。
-- ============================================================
-- 2026-09-26: Steps to the Star(DDR WORLD 版)も同じ測定・結果画面にする(ユーザー指定)。
-- ただし 1st の失敗の救済で流すのは LET'S CHECK YOUR LEVEL! のまま(LCYL_RESCUE_TITLE)
LCYL_MEASURE_TITLES = { ["let's check your level!"] = true, ["steps to the star"] = true }
LCYL_RESCUE_TITLE = "let's check your level!"
-- 各段階の開始拍(曲ごと。譜面は SP BEGINNER)
LCYL_SEGMENTS_OF = {
	["let's check your level!"] = { 36, 52, 84, 132, 160, 192 },   -- 小節 9 / 13 / 21 / 33 / 40 / 48
	["steps to the star"]       = { 36, 52, 84, 132, 164, 192 },   -- 小節 9 / 13 / 21 / 33 / 41 / 48(1 小節の行数 1 → 1-2 → 1-3 → 3-4 → 3-4 → 4)
}
LCYL_SEGMENTS = LCYL_SEGMENTS_OF["let's check your level!"]   -- 測定の開始で曲に合わせて差し替える
LCYL_WEIGHT = {
	TapNoteScore_W1 = 1.0, TapNoteScore_W2 = 0.9, TapNoteScore_W3 = 0.6, TapNoteScore_W4 = 0.3,
	TapNoteScore_W5 = 0, TapNoteScore_Miss = 0,
	HoldNoteScore_Held = 1.0, HoldNoteScore_LetGo = 0, HoldNoteScore_MissedHold = 0,
}
-- 段階ごとの合格ライン。後半ほど厳しい(2026-09-25 実機 3 回で調整。
--   前半正確 88/95/90/78/68/77 → 4 / なるべく正確 78/96/95/96/96/93 → 6 / 後半正確 23/40/42/78/97/97 → 1)
-- 第 1 段階はノーツが 4 行しかなく GREAT 1 つで大きく下がるので緩くしてある
LCYL_PASS = { 0.50, 0.60, 0.70, 0.75, 0.80, 0.80 }
-- 判定をノーツへ割り当てるときの拍の幅(判定の拍から前後どこまで探すか)
LCYL_MATCH_BEHIND, LCYL_MATCH_AHEAD = 1.5, 1.0
LCYL_OVER = 0.95
-- 確認用: true で測定結果を必ず 6↑ にする(over の矢印の見た目の確認。2026-09-25。確認が済んだら false)
LCYL_DEBUG_FORCE_OVER = false
-- プレー開始の READY / HERE WE GO を早める(説明画像がジャケットで隠れないように。2026-09-25 ユーザー指定)。
-- 測定の曲(LCYL_TITLES)だけ BeginReadyDelay() をこの秒数以下にする(Scripts/09 Gameplay.lua)。nil で従来どおり
LCYL_READY_DELAY = 0.3

local function MeasureKey(song)
	local key = nil
	pcall(function()
		for _, n in ipairs({ song:GetDisplayFullTitle(), song:GetTranslitFullTitle() }) do
			if type(n) == "string" and LCYL_MEASURE_TITLES[string.lower(n)] then key = string.lower(n); return end
		end
	end)
	return key
end

function IsLCYLMeasureSong(song)
	if not song then return false end
	local ok, hit = pcall(function()
		for _, n in ipairs({ song:GetDisplayFullTitle(), song:GetTranslitFullTitle() }) do
			if type(n) == "string" and LCYL_MEASURE_TITLES[string.lower(n)] then return true end
		end
		return false
	end)
	return ok and hit == true
end

-- プレイヤーごとの状態。LCYL_MEASURE[pn] = { rows = {拍...}, ptr, seg = { {pt, max}, ... } }
LCYL_MEASURE = LCYL_MEASURE or {}
LCYL_RESULT  = LCYL_RESULT or {}   -- LCYL_RESULT[pn] = { level, over, seg = { rate... } }(リザルトが読む)

local function SegOf(beat)
	local k = 0
	for i, b in ipairs(LCYL_SEGMENTS) do if beat >= b - 0.01 then k = i end end
	return k
end

function LCYLMeasureStart(pn, nd)
	local rows, seen = {}, {}
	for _, n in ipairs(nd or {}) do
		local nt = n[3] or n.notetype
		local b = n[1] or n.beat
		if type(b) == "number" and (nt == "TapNoteType_Tap" or nt == "TapNoteType_HoldHead" or nt == "TapNoteType_Lift"
			or nt == "TapNoteSubType_Hold" or nt == "TapNoteSubType_Roll") then
			-- IMPORTANT: タップの Judgment メッセージは**行ごとに 1 回**(同時踏みも 1 回)。
			-- 2026-09-25 実機ログで確定: タップ判定 126 回 = 譜面の行数 126(ノーツは 136)
			local key = math.floor(b * 48 + 0.5)
			if not seen[key] then seen[key] = true; rows[#rows + 1] = b end
		end
	end
	table.sort(rows)
	local key = MeasureKey(GAMESTATE:GetCurrentSong())
	LCYL_SEGMENTS = (key and LCYL_SEGMENTS_OF[key]) or LCYL_SEGMENTS_OF[LCYL_RESCUE_TITLE]
	local seg = {}
	for i = 1, #LCYL_SEGMENTS do seg[i] = { pt = 0, max = 0 } end
	LCYL_MEASURE[pn] = { rows = rows, ptr = 0, seg = seg }
	LCYL_RESULT[pn] = nil
	Log(string.format("測定の開始 pn=%s 曲=%s 行=%d", tostring(pn), tostring(key), #rows))
end

local function Add(pn, k, w)
	local m = LCYL_MEASURE[pn]
	if not m or k < 1 or not m.seg[k] then return end
	m.seg[k].pt = m.seg[k].pt + w
	m.seg[k].max = m.seg[k].max + 1
end

function LCYLMeasureJudgment(params, curBeat)
	if not params or not params.Player then return end
	local pn = params.Player
	local m = LCYL_MEASURE[pn]
	if not m then return end
	if params.HoldNoteScore and LCYL_WEIGHT[params.HoldNoteScore] ~= nil then
		Add(pn, SegOf(curBeat or 0), LCYL_WEIGHT[params.HoldNoteScore])
	elseif params.TapNoteScore and LCYL_WEIGHT[params.TapNoteScore] ~= nil then
		-- 判定の拍に近い「まだ判定していない」ノーツのうち、いちばん早いものに割り当てる。
		-- 判定がノーツ 1 個ごとでも行ごとでも数え方が崩れない(行ごとなら同時踏みの片方が残るだけ)。
		local cb = curBeat or 0
		m.judged = (m.judged or 0) + 1
		m.used = m.used or {}
		local pick = nil
		for i = 1, #m.rows do
			local b = m.rows[i]
			if b > cb + LCYL_MATCH_AHEAD then break end
			if not m.used[i] and b >= cb - LCYL_MATCH_BEHIND then pick = i; break end
		end
		local b = cb
		if pick then m.used[pick] = true; b = m.rows[pick] else m.unmatched = (m.unmatched or 0) + 1 end
		Add(pn, SegOf(b), LCYL_WEIGHT[params.TapNoteScore])
	end
end

-- 結果を確定する(曲の終わり)。何度呼んでもよい。
function LCYLMeasureFinish(pn)
	local m = LCYL_MEASURE[pn]
	if not m then return LCYL_RESULT[pn] end
	local rates, level, allOver, streak = {}, 0, true, true
	for i, s in ipairs(m.seg) do
		local r = (s.max > 0) and (s.pt / s.max) or 0
		rates[i] = r
		local pass = (type(LCYL_PASS) == "table") and (LCYL_PASS[i] or 0.8) or LCYL_PASS
		if streak and r >= pass then level = i else streak = false end
		if r < LCYL_OVER then allOver = false end
	end
	local res = { level = math.max(1, level), lit = level, over = (level == #m.seg and allOver), seg = rates }
	if LCYL_DEBUG_FORCE_OVER then
		res.level, res.lit, res.over = #m.seg, #m.seg, true
		Log("確認用に 6↑ にした(LCYL_DEBUG_FORCE_OVER)")
	end
	LCYL_RESULT[pn] = res
	local parts = {}
	for i, r in ipairs(rates) do parts[#parts + 1] = string.format("%d:%.0f%%(%d)", i, r * 100, m.seg[i].max) end
	Log(string.format("測定結果 pn=%s 適正レベル=%d%s 点灯=%d  %s  (タップ判定=%d / 行=%d / 割り当て外=%d)", tostring(pn), res.level, res.over and "↑" or "", level, table.concat(parts, " "), m.judged or 0, #m.rows, m.unmatched or 0))
	return res
end

-- ============================================================
-- オススメ楽曲(2026-09-25 ユーザー指定の目安)。Songs の曲からランダムに LCYL_RECOMMEND_COUNT 曲。
--   diff = 選んでよい難易度 / meterMin・meterMax = レベル / bpmMax = 最大 BPM / noSpeedChange = 速度変化なし
-- 条件に合う曲が足りないときは、BPM と速度変化の条件を外して探し直す。
-- ============================================================
LCYL_RECOMMEND_COUNT = 3
-- レベル変換の対象曲(旧 10 段階の譜面。LevelConvertJudge)は最後に回す(LEVEL CONVERT の On/Off に関係なく)
LCYL_RECOMMEND_OLD_LAST = true
LCYL_RECOMMEND = {
	-- 2026-09-25 見直し: 本家は **DIFFICULT(Medium)以下・レベル 12 以下**しか出ない(ユーザー確認)。
	-- それに合わせて上限を 12 にし、段階ごとに少しずつ重ねながら上げる
	[1]  = { diff = { "Beginner", "Easy" }, meterMax = 3, bpmMax = 150, noSpeedChange = true },
	[2]  = { diff = { "Beginner", "Easy" }, meterMax = 4, bpmMax = 160, noSpeedChange = true },
	[3]  = { diff = { "Beginner", "Easy", }, meterMin = 4, meterMax = 5, bpmMax = 180 },
	[4]  = { diff = { "Beginner", "Easy", "Medium" }, meterMin = 5, meterMax = 7 },
	[5]  = { diff = { "Beginner", "Easy", "Medium" }, meterMin = 7, meterMax = 9 },
	[6]  = { diff = { "Beginner", "Easy", "Medium" }, meterMin = 10, meterMax = 12 },
	over = { diff = { "Beginner", "Easy", "Medium", "Hard" }, meterMin = 12, meterMax = 14 },
}

local function Candidates(rule, st, strict)
	local out = {}
	local okDiff = {}
	for _, d in ipairs(rule.diff or {}) do okDiff["Difficulty_" .. d] = true end
	for _, song in ipairs(SONGMAN:GetAllSongs()) do
		local ok = pcall(function()
			if IsLCYLSong(song) or song:IsTutorial() then return end
			-- Curated FIRST/NEXT songs only; the measured-level rule still selects the chart.
			if type(PickupFolder) ~= "function" or not PickupFolder(song) then return end
			if strict then
				local b = song:GetDisplayBpms()
				if rule.bpmMax and (song:IsDisplayBpmRandom() or not b or (b[2] or 0) > rule.bpmMax) then return end
				if rule.noSpeedChange and song:HasSignificantBPMChangesOrStops() then return end
			end
			local list = {}
			for _, steps in ipairs(song:GetStepsByStepsType(st)) do
				local m = steps:GetMeter()
				if okDiff[steps:GetDifficulty()] and (not rule.meterMin or m >= rule.meterMin) and (not rule.meterMax or m <= rule.meterMax) then
					list[#list + 1] = steps
				end
			end
			if #list > 0 then out[#out + 1] = { song = song, steps = list[math.random(#list)] } end
		end)
	end
	return out
end

-- 戻り値: { { song, steps }, ... }(最大 LCYL_RECOMMEND_COUNT 件)
function LCYLRecommend(pn, level, over)
	local rule = over and LCYL_RECOMMEND.over or LCYL_RECOMMEND[level] or LCYL_RECOMMEND[1]
	local st = "StepsType_Dance_Single"
	pcall(function() st = GAMESTATE:GetCurrentStyle():GetStepsType() end)
	local c = Candidates(rule, st, true)
	if #c < LCYL_RECOMMEND_COUNT then c = Candidates(rule, st, false) end
	-- 旧 10 段階の譜面(レベル変換の対象曲)は後回し。新しい譜面だけで足りなければ補う
	local main, old = {}, {}
	for _, e in ipairs(c) do
		local isOld = false
		if LCYL_RECOMMEND_OLD_LAST and type(LevelConvertJudge) == "function" then
			local ok, r = pcall(LevelConvertJudge, e.song)
			isOld = ok and r == true
		end
		if isOld then old[#old + 1] = e else main[#main + 1] = e end
	end
	local picked = {}
	for _, pool in ipairs({ main, old }) do
		for i = 1, #pool do
			if #picked >= LCYL_RECOMMEND_COUNT then break end
			local j = math.random(i, #pool)
			pool[i], pool[j] = pool[j], pool[i]
			picked[#picked + 1] = pool[i]
		end
	end
	local names = {}
	for _, p in ipairs(picked) do names[#names + 1] = p.song:GetDisplayFullTitle() .. "/" .. ToEnumShortString(p.steps:GetDifficulty()) .. p.steps:GetMeter() end
	Log(string.format("オススメ pn=%s レベル=%s%s 候補=%d(旧譜面 %d)-> %s", tostring(pn), tostring(level), over and "↑" or "", #c, #old, table.concat(names, " , ")))
	return picked
end

-- 1 プレーにつき 1 回だけ選ぶ(リザルトのページと窓の両方が使う。結果の表 res.rec に控える)
function LCYLRecommendFor(pn)
	local res = (type(LCYL_RESULT) == "table") and LCYL_RESULT[pn] or nil
	if not res then return {} end
	if res.rec == nil then
		local ok, rec = pcall(LCYLRecommend, pn, res.level, res.over)
		res.rec = (ok and type(rec) == "table") and rec or {}
		if not ok then Log("オススメの例外: " .. tostring(rec)) end
	end
	return res.rec
end

-- ============================================================
-- リザルトの演出(2026-09-25。本家 DDR A20 PLUS の動画どおり)。→ BGAnimations/ScreenEvaluation decorations/LCYLPopup/
--   ① 画面上部に図解(測定結果を参考に難易度を選ぼう)を画面の最初から出す
--   ② 自分の側に「測定結果」の窓: 足あとが 1 つずつ点灯 → 適正レベルの数字 →(6↑なら)over の矢印
--   ③ 「オススメ楽曲」の窓(3 曲)
--   ④ 窓が閉じたら下の「測定結果」のページに結果が出る(それまでは足あと消灯・「ー」。本家どおり)
-- 窓の間はそのプレイヤーの入力をテーマが握り(set_input_redirected)、**窓は決定(■)で閉じる**(自動では閉じない)。
-- メニュータイマーは止めない。0 になったら: 測定結果の途中なら閉じてオススメ楽曲へ(残り timeoutRec 秒)/
-- オススメ楽曲なら閉じて次の画面へ(2026-09-25 ユーザー指定)。
-- ============================================================
LCYL_POPUP_ENABLE = true
LCYL_POPUP_TIME = {
	delay      = 0.8,   -- 画面に入ってから窓が開くまで(ドアが開き切ってから)
	open       = 0.15,  -- 窓が開く / 閉じる時間
	footWait   = 0.35,  -- 窓が開いてから 1 つ目の足あとまで
	footStep   = 0.33,  -- 足あとの間隔(本家の動画の実測)
	resultWait = 0.35,  -- 最後の足あとから LCYL result の音まで
	levelWait  = 0.8,   -- LCYL result の音から適正レベルの数字(LCYL level の音)まで
	overWait   = 1.2,   -- 数字から over の矢印まで(数字のフェードインが終わってから。2026-09-25 ユーザー指定)
	gap        = 0.3,   -- 窓と窓の間
	timeoutRec = 10,    -- 測定結果の途中で時間切れになったとき、オススメ楽曲の窓に与える秒数
}
-- 効果音(Sounds/ の名前。"" で鳴らさない)。2026-09-25 ユーザー指定。
-- 差し替えるときは Sounds/ に置いてここの名前を変えるだけ(前方一致で 1 つに決まる名前にすること)。
LCYL_SOUNDS = {
	screen    = "LCYL newrecord",            -- 2026-09-26: 元の音の頭の無音 2.35 秒を切った複製(元は通常の新記録でも使うので触らない)   -- リザルト画面が出たとき(このときは ScreenEvaluation Score を鳴らさない)
	open      = "_swoosh in",       -- 測定結果の窓が開く
	foot      = "LCYL foot",        -- 足あとが 1 つ点灯
	result    = "LCYL result",      -- 足あとが点き切った
	level     = "LCYL level",       -- 適正レベルの数字が出る
	over      = "",                 -- over の矢印(指定なし)
	closeA    = "_swoosh out",      -- 測定結果の窓を閉じる
	openB     = "MusicWheel sort",  -- オススメ楽曲の窓が開く
	closeB    = "_swoosh out",      -- オススメ楽曲の窓を閉じる
	opening   = "LCYL opening",     -- 導入画面に入った瞬間(2026-09-26 ユーザー指定。検証/LCYL/素材/LCYLopening.ogg)
	intro     = "_swoosh in",       -- 導入画面の帯が開く
	introSkip = "Common start",     -- 導入画面を決定で飛ばす
	playSkip  = "Common start",     -- 救済の測定のプレー中に決定で飛ばす
}

function LCYLSound(key)
	local name = (type(LCYL_SOUNDS) == "table") and LCYL_SOUNDS[key] or nil
	if type(name) ~= "string" or name == "" then return end
	local ok, path = pcall(function() return THEME:GetPathS("", name, true) end)
	if ok and type(path) == "string" and path ~= "" then SOUND:PlayOnce(path) end
end

-- このリザルトで演出を出すか(測定の曲・コース以外・誰かの結果がある)
function LCYLResultActive()
	if GAMESTATE:IsCourseMode() then return false end
	if not IsLCYLMeasureSong(GAMESTATE:GetCurrentSong()) then return false end
	for _, pn in ipairs(GAMESTATE:GetEnabledPlayers()) do
		if type(LCYL_RESULT) == "table" and LCYL_RESULT[pn] then return true end
	end
	return false
end

-- そのプレイヤーの窓をこれから出すか(下のページはこれが真のあいだ結果を伏せる)
function LCYLPopupWanted(pn)
	if not LCYL_POPUP_ENABLE then return false end
	local res = (type(LCYL_RESULT) == "table") and LCYL_RESULT[pn] or nil
	return res ~= nil and not res.shown and LCYLResultActive()
end

-- ============================================================
-- ゲストの救済(B 案。2026-09-24 ユーザー確定)。1st STAGE をゲストが失敗したら、ゲームを終える代わりに
-- LET'S CHECK YOUR LEVEL! を 1 曲遊ばせ、そのあとはトータルリザルトへ(FINAL STAGE へは進まない)。
--   ・EVENT MODE では出さない(1-a)/ VERSUS は全員がゲストで全員が失敗したときだけ(2-a)
--   ・ライフ制(LIFE4 / RISKY)の失敗は対象外(このテーマはライフ制の失敗ではゲームを続けるため。Branches.lua)
--   ・コース / Extra は対象外 / SINGLE だけ(この曲には SINGLE の譜面しか無い)
-- 流れ: リザルト → ScreenLCYLIntro(導入)→ ステージ情報(ENJOY)→ プレー → リザルト(測定結果)→ トータルリザルト。
-- 判定は Branch.AfterEvaluation の先頭(Scripts/02 Branches.lua)。セッション開始(ScreenSelectStyle in.lua)で戻す。
-- IMPORTANT: 分岐の関数は同じ画面で 2 度呼ばれても同じ答えを返すこと(副作用は最初の 1 回だけ)。
-- ============================================================
LCYL_RESCUE_ENABLE = true
LCYL_RESCUE = LCYL_RESCUE or {}

function LCYLRescueReset(where)
	if type(LCYL_RESCUE) == "table" and LCYL_RESCUE.state then
		Log("救済の状態を戻す(" .. tostring(where) .. ") " .. tostring(LCYL_RESCUE.state))
	end
	LCYL_RESCUE = {}
end

local function FindMeasureSong()
	local found = nil
	pcall(function()
		for _, song in ipairs(SONGMAN:GetAllSongs()) do
			if MeasureKey(song) == LCYL_RESCUE_TITLE then found = song; return end
		end
	end)
	return found
end

local function StagesPlayed()
	local n = 0
	pcall(function() n = STATSMAN:GetStagesPlayed() end)
	return n
end

-- 救済の対象の人: ゲスト、または GOLDEN LEAGUE の所属なし(LeagueRank 0)のプロファイル(2026-09-25 ユーザー指定)。
-- 参加している全員がどちらかのときだけ真
local function RescueTargetPlayer(pn)
	if type(IsGuestPlayer) == "function" and IsGuestPlayer(pn) then return true end
	local id = nil
	if type(LeagueProfileIDForPlayer) == "function" then pcall(function() id = LeagueProfileIDForPlayer(pn) end) end
	if not id or type(LoadDDRProfileDataByProfileID) ~= "function" then return false end
	local rank = 0
	pcall(function()
		local d = LoadDDRProfileDataByProfileID(id)
		rank = tonumber(type(d) == "table" and d.LeagueRank) or 0
	end)
	return rank <= 0
end

function RescueTargetPlayers()
	local n = 0
	for _, pn in ipairs(GAMESTATE:GetHumanPlayers()) do
		n = n + 1
		if not RescueTargetPlayer(pn) then return false end
	end
	return n > 0
end

-- 救済の条件。戻り値: ok, 理由
local function RescueWanted()
	if not LCYL_RESCUE_ENABLE then return false, "無効(LCYL_RESCUE_ENABLE)" end
	if GAMESTATE:IsEventMode() then return false, "EVENT MODE" end
	if GAMESTATE:IsCourseMode() then return false, "コース" end
	if (tonumber(ManualExtraStageLevel) or 0) >= 1 then return false, "Extra / Encore" end
	if StagesPlayed() ~= 1 then return false, "1st STAGE ではない(遊んだ数 " .. StagesPlayed() .. ")" end
	local failed = false
	pcall(function() failed = STATSMAN:GetCurStageStats():AllFailed() end)
	if not failed then return false, "全員が失敗したわけではない" end
	if not RescueTargetPlayers() then return false, "ゲストでもリーグ所属なしのプロファイルでもない人が参加している" end
	if type(AnyHumanPlayerUsesLivesMeter) == "function" then
		local ok, lives = pcall(AnyHumanPlayerUsesLivesMeter)
		if ok and lives then return false, "ライフ制のゲージ(このテーマではゲームが続く)" end
	end
	local st = ""
	pcall(function() st = GAMESTATE:GetCurrentStyle():GetStepsType() end)
	if st ~= "StepsType_Dance_Single" then return false, "SINGLE 以外(" .. tostring(st) .. ")" end
	return true, ""
end

-- 曲と譜面を当てる(最初の 1 回だけ)
local function RescueSetup()
	local song = FindMeasureSong()
	if not song then return false, "LET'S CHECK YOUR LEVEL! が曲一覧に無い" end
	local steps = nil
	pcall(function() steps = song:GetOneSteps("StepsType_Dance_Single", "Difficulty_Beginner") end)
	if not steps then
		pcall(function()
			for _, s in ipairs(song:GetStepsByStepsType("StepsType_Dance_Single")) do steps = s; return end
		end)
	end
	if not steps then return false, "SINGLE の譜面が無い" end
	local ok, err = pcall(function()
		GAMESTATE:SetCurrentSong(song)
		for _, pn in ipairs(GAMESTATE:GetHumanPlayers()) do
			GAMESTATE:SetCurrentSteps(pn, steps)
			if GAMESTATE:GetNumStagesLeft(pn) < 1 then GAMESTATE:AddStageToPlayer(pn) end
		end
	end)
	if not ok then return false, "曲 / 譜面を当てられない: " .. tostring(err) end
	return true, song:GetDisplayFullTitle()
end

function LCYLRescueArmed()
	return type(LCYL_RESCUE) == "table" and LCYL_RESCUE.state == "armed"
end

-- Branch.AfterEvaluation の先頭から呼ぶ。救済に入る / 救済の測定を終えたときだけ画面名、それ以外は nil
function LCYLAfterEvaluation()
	local R = LCYL_RESCUE
	if R.state == "done" then return nil end
	if R.state == "armed" then
		if StagesPlayed() > (R.played or 0) then
			-- 測定を遊んだ。プロファイルを使っていて FINAL 未満なら次のステージへ(トータルリザルトへ行かない)。
			-- ゲストだけ / FINAL だった → トータルリザルト(FINAL へは進まない)
			if type(FailContinueToFinal) == "function" and FailContinueToFinal("LCYL の後") then
				R.state = "done"
				Log("救済の測定のあと → 次のステージへ(プロファイルあり・FINAL 未満)")
				return "ScreenProfileSave"
			end
			return "ScreenEvaluationSummary"
		end
		return "ScreenLCYLIntro"               -- 同じリザルトで 2 度呼ばれても同じ答え
	end
	if R.state == "failed" then return nil end
	local ok, why = RescueWanted()
	if not ok then
		local key = tostring(StagesPlayed()) .. why
		if R.lastWhy ~= key then Log("救済なし: " .. why); R.lastWhy = key end
		return nil
	end
	local ok2, info = RescueSetup()
	if not ok2 then
		R.state = "failed"
		Log("救済に入れない: " .. tostring(info))
		return nil
	end
	R.state = "armed"
	R.played = StagesPlayed()
	Log("救済: 1st STAGE をゲスト / 所属なしが失敗 → " .. tostring(info) .. " へ(導入画面から)")
	return "ScreenLCYLIntro"
end

-- ステージ情報 / プレー中に抜けたとき(Branch.BackOutOfStageInformation)。救済の測定を遊ばずに抜けたらトータルリザルトへ
function LCYLBackOut()
	if type(LCYL_RESCUE) == "table" and LCYL_RESCUE.backOut then return LCYL_RESCUE.backOut end
	if LCYLRescueArmed() and StagesPlayed() <= (LCYL_RESCUE.played or 0) then
		-- 2026-09-26: プロファイルを使っている回は ■ で飛ばしても FINAL まで続ける(遊んだ後と同じ扱い)
		if type(FailContinueToFinal) == "function" and FailContinueToFinal("LCYL を飛ばした") then
			LCYL_RESCUE.state = "done"
			LCYL_RESCUE.backOut = "ScreenProfileSave"   -- 2 度目の呼び出しにも同じ答えを返す
			Log("救済の測定を遊ばずに抜けた → 次のステージへ(プロファイルあり・FINAL 未満)")
			return "ScreenProfileSave"
		end
		Log("救済の測定を遊ばずに抜けた → トータルリザルト")
		return "ScreenEvaluationSummary"
	end
	return nil
end
