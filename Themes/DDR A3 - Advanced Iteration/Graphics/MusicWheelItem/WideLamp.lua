-- =============================================================
-- ワイドバー(フォルダ見出し)の左右八角形に出すクリアランプ(2026-09-10)
-- 置き場所: Graphics\MusicWheelItem\WideLamp.lua
--
-- 本家: 閉じたフォルダの左右の八角形が、難易度選択パネルと同じ色で点灯する。
-- 条件は「そのフォルダの全曲を、いま選んでいる難易度でクリアしている」。
--   * 色はフォルダ内の曲の**いちばん低いランプ**(1 曲でも素クリアがあれば Cleared 色)
--   * 未プレイの曲が 1 曲でもあれば消灯。Failed は未達成のランプ(薄い橙)として出す
--     (2026-10-01 に本家どおりへ変更。旧: Failed は未プレイ扱い)
--   * その難易度の譜面を**持たない曲は数に入れない**((a)案。ユーザー判断)
--   * VERSUS は左 = P1 / 右 = P2。1 人なら両側同じ
--   * 難易度を変えた瞬間に判定し直す(SectionCollapsed が CurrentSteps*Changed で引き直す)
--
-- IMPORTANT: エンジンは「どの曲がどのフォルダに入るか」を Lua に教えてくれない
-- (MusicWheel から取れるのは GetCurrentSections = 名前の一覧だけ)。そのため
-- SM5 の SongUtil::GetSectionNameFromSongAndSort と同じ規則で曲 → フォルダ名を
-- こちらで組み立てる。
-- 規則(SM5 準拠。OutFox で同じかは実機ログで確認する):
--   Group     … song:GetGroupName()
--   Title     … 英字読みタイトルの 1 文字目(A-Z / 0-9 / その他)
--   Genre     … #GENRE(空なら [Sort] NotAvailable)
--   BPM       … 表示 BPM の最大を 20 刻みで "%03d-%03d"
--   *Meter    … その難易度の譜面レベル "%02d"(無ければ [Sort] NotAvailable)
--   TopGrades … **マシンプロファイルの Stats.xml を直接読んで**再現する(下記)
--
-- IMPORTANT: クリアランクの譜面数 "x N" は Lua の API からは再現できない(2026-09-10 実機で確定)。
-- エンジンの N は Stats.xml の <Steps> エントリ数で、**同じ譜面の古いハッシュの
-- エントリも数える**(実測 "AAAA x 11"。1 曲の譜面数を超える。→ docs/player-name.md の
-- 「同じ記録が複数の <Steps> に並ぶ」)。API(GetHighScoreList)は現在のハッシュしか引けない。
-- そこで **Save/MachineProfile/Stats.xml を RageFile で読み、SM5 の Profile::GetGrades と
-- 同じ数え方**(StepsType が一致する <Steps> ごとに先頭 <HighScore> の <Grade> を数え、
-- いちばん高いグレードを "%4s x %d")で組み立てる。Python で同じ数え方をしたところ
-- エンジンの 15 フォルダと完全に一致した(2026-09-10)。
-- ファイルが読めないときはグレードの語だけで束ねる(数が違う同グレードのフォルダは同じランプ)。
-- 記録なしのフォルダ(エンジンは "???")は対象外。
--
-- キャッシュ: グローバル WIDE_LAMP_CACHE。選曲画面に入るたびに InputHandler の
-- InitCommand が捨てる(プレイ後に記録が変わるため)。難易度はキーに含める。
--
-- 使う側:
--   local chunk = loadfile(THEME:GetPathG("","MusicWheelItem/WideLamp.lua"))
--   local WideLamp = chunk and chunk()
--   local lamp = WideLamp.LampFor(sectionText, pn)  -- "MarvelousFC" / "PerfectFC" / "GreatFC" /
--                                                   -- "GoodFC" / "Risky" / "Cleared" / nil(消灯)
-- =============================================================

local BPM_GROUP = 20        -- SM5 の BPM 区切り(実機の見出し "140-159" と一致)

local M = {}

-- 2026-10-21: approved FC preview, strength 80%. Halo pixels are pre-baked.
M.FC_PULSE = { sec = 1/12, strength = .80, cardMin = .35, hexMin = .15, cardThreshold = .20 }
M.FC_CORE_GAIN = { MarvelousFC = 1, PerfectFC = 1.25, GreatFC = 1.05, GoodFC = 1.25 }
M.FC_ASSET_DIR = "_shared/fc pulse/"

-- ---------- 小道具 ----------
local function SortString(name)
	local ok, s = pcall(function() return THEME:GetString("Sort", name) end)
	if ok and type(s) == "string" and s ~= "" then return s end
	return nil
end
local function GradeString(tier)
	local ok, s = pcall(function() return THEME:GetString("Grade", tier) end)
	if ok and type(s) == "string" then return s end
	return nil
end
local function Cache()
	if type(WIDE_LAMP_CACHE) ~= "table" then WIDE_LAMP_CACHE = { maps = {}, lamps = {} } end
	return WIDE_LAMP_CACHE
end
function M.Reset() WIDE_LAMP_CACHE = nil end

local function CurrentStepsType()
	local st
	pcall(function() st = GAMESTATE:GetCurrentStyle():GetStepsType() end)
	return st
end

-- レベルソートの難易度("SortOrder_DoubleHardMeter" → "Difficulty_Hard")
local function MeterSortDifficulty(sort)
	local d = string.gsub(sort, "^SortOrder_", "")
	d = string.gsub(d, "^Double", "")
	d = string.gsub(d, "Meter$", "")
	return "Difficulty_" .. d
end

-- ---------- 曲 → フォルダ名 ----------
local GRADE_TIERS = {}
for i = 1, 17 do GRADE_TIERS[#GRADE_TIERS + 1] = string.format("Tier%02d", i) end

local function TopGradesSection(song, st)
	local prof = PROFILEMAN:GetMachineProfile()
	local counts = {}
	local all = {}
	pcall(function() all = song:GetStepsByStepsType(st) end)
	for _, steps in ipairs(all or {}) do
		local grade
		pcall(function()
			local list = prof:GetHighScoreListIfExists(song, steps)
			local hs = list and list:GetHighScores()
			if hs and hs[1] then grade = tostring(hs[1]:GetGrade()) end
		end)
		if grade ~= nil and string.find(grade, "Tier") then
			counts[grade] = (counts[grade] or 0) + 1
		end
	end
	for _, tier in ipairs(GRADE_TIERS) do
		local n = counts["Grade_" .. tier]
		if n and n > 0 then
			return GradeString(tier) or tier   -- グレードの語だけ("AAAA" / "AAA" / ...)
		end
	end
	return nil   -- 記録なし(Grade_NoData の見出し。ランプ対象外)
end

-- エンジンの見出しをこちらのキーに正規化する
-- (クリアランクで Stats.xml が読めなかったときだけ、グレードの語だけに落とす)
local function NormalizeSection(sort, name)
	if sort == "SortOrder_TopGrades" then
		local c = Cache()
		local st = CurrentStepsType()
		if c.stats and c.stats[tostring(st)] then return name end
		local g = string.match(tostring(name), "^%s*(%S+)%s*x%s*%d+")
		return g or tostring(name)
	end
	return name
end

-- Stats.xml の <Song Dir=...> → クリアランクのフォルダ名。StepsType ごとに 1 回だけ読む。
-- 読めなければ nil(呼び出し側がグレードの語だけの束ねに落ちる)。
local STATS_PATH = "/Save/MachineProfile/Stats.xml"
local function StepsTypeXml(st)
	-- "StepsType_Dance_Single" → "dance-single"
	local s = string.gsub(tostring(st), "^StepsType_", "")
	return string.lower((string.gsub(s, "_", "-")))
end
local function TopGradesFromStats(st)
	local c = Cache()
	c.stats = c.stats or {}
	local key = tostring(st)
	if c.stats[key] ~= nil then return c.stats[key] or nil end
	local raw
	pcall(function()
		local f = RageFileUtil:CreateRageFile()
		if f:Open(STATS_PATH, 1) then raw = f:Read() f:Close() end
		f:destroy()
	end)
	if type(raw) ~= "string" or raw == "" then
		Trace("[WideLamp] Stats.xml が読めない。クリアランクはグレードの語だけで束ねる")
		c.stats[key] = false
		return nil
	end
	local want = "StepsType='" .. StepsTypeXml(st) .. "'"
	local map, nsong = {}, 0
	local pos = 1
	while true do
		local a, b, dir = string.find(raw, "<Song Dir='([^']*)'>", pos)
		if a == nil then break end
		local e1, e2 = string.find(raw, "</Song>", b + 1, true)
		if e1 == nil then break end
		local body = string.sub(raw, b + 1, e1 - 1)
		local counts = {}
		local sp = 1
		while true do
			local sa, sb, attrs = string.find(body, "<Steps ([^>]*)>", sp)
			if sa == nil then break end
			local se1, se2 = string.find(body, "</Steps>", sb + 1, true)
			if se1 == nil then break end
			if string.find(attrs, want, 1, true) then
				local sbody = string.sub(body, sb + 1, se1 - 1)
				local hs = string.find(sbody, "<HighScore>", 1, true)
				if hs then
					local grade = string.match(sbody, "<Grade>(%w+)</Grade>", hs)
					if grade then counts[grade] = (counts[grade] or 0) + 1 end
				end
			end
			sp = se2 + 1
		end
		for _, tier in ipairs(GRADE_TIERS) do
			local n = counts[tier]
			if n and n > 0 then
				map[dir] = string.format("%4s x %d", GradeString(tier) or "", n)
				nsong = nsong + 1
				break
			end
		end
		pos = e2 + 1
	end
	c.stats[key] = map
	return map
end

local function SectionOf(song, sort, st)
	if sort == "SortOrder_Group" then
		return song:GetGroupName()
	elseif sort == "SortOrder_Title" then
		local t = ""
		pcall(function() t = song:GetTranslitMainTitle() end)
		local c = string.upper(string.sub(t, 1, 1))
		if string.match(c, "^%a$") then return c end
		if string.match(c, "^%d$") then return "0-9" end
		return SortString("Other") or "Other"
	elseif sort == "SortOrder_Genre" then
		local g = ""
		pcall(function() g = song:GetGenre() end)
		if type(g) == "string" and g ~= "" then return g end
		return SortString("NotAvailable") or "NotAvailable"
	elseif sort == "SortOrder_BPM" then
		local bpms
		pcall(function() bpms = song:GetDisplayBpms() end)
		local mx = bpms and tonumber(bpms[2]) or 0
		local hi = math.floor(mx)
		hi = hi + BPM_GROUP - (hi % BPM_GROUP) - 1
		return string.format("%03d-%03d", hi - (BPM_GROUP - 1), hi)
	elseif string.find(sort, "Meter") then
		local steps
		pcall(function() steps = song:GetOneSteps(st, MeterSortDifficulty(sort)) end)
		if steps == nil then return SortString("NotAvailable") or "NotAvailable" end
		return string.format("%02d", steps:GetMeter())
	elseif sort == "SortOrder_TopGrades" then
		local stats = TopGradesFromStats(st)
		if stats ~= nil then
			local dir = ""
			pcall(function() dir = song:GetSongDir() end)
			dir = string.gsub(tostring(dir), "^/", "")   -- XML は先頭の / を持たない
			return stats[dir]                              -- 無ければ記録なし(対象外)
		end
		return TopGradesSection(song, st)
	end
	return nil
end

-- そのソートの「フォルダ名 → 曲の配列」。ソートと StepsType ごとに 1 回だけ組む。
local function SectionMap(sort, st)
	local c = Cache()
	local key = sort .. "|" .. tostring(st)
	if c.maps[key] then return c.maps[key] end
	local map = {}
	local songs = {}
	pcall(function() songs = SONGMAN:GetAllSongs() end)
	for _, song in ipairs(songs or {}) do
		local ok, has = pcall(function() return song:HasStepsType(st) end)
		if ok and has then
			local name = SectionOf(song, sort, st)
			if name ~= nil then
				map[name] = map[name] or {}
				local list = map[name]
				list[#list + 1] = song
			end
		end
	end
	c.maps[key] = map
	return map
end

-- ---------- 1 譜面のランプ(難易度選択パネル TwoPartDiff と同じ判定) ----------
-- 2026-09-12: 3 = Risky(LIFE4 / RISKY でのクリア。本家は赤)を挟んだ。通常クリア(2)は黄
-- 2026-10-01: 2 = Assist(アシストクリア。紫点滅)を挟んだ。本家の優先度順
local NAME = { [8] = "MarvelousFC", [7] = "PerfectFC", [6] = "GreatFC", [5] = "GoodFC", [4] = "Risky", [3] = "Cleared", [2] = "Assist", [1] = "Failed" }
local LAMP_MAX = 8

local function ProfileFor(pn)
	local prof
	pcall(function()
		if PROFILEMAN:IsPersistentProfile(pn) then prof = PROFILEMAN:GetProfile(pn)
		else prof = PROFILEMAN:GetMachineProfile() end
	end)
	return prof
end

local function StepsRank(prof, song, steps)
	local rank = 0
	pcall(function()
		local list = prof:GetHighScoreListIfExists(song, steps)
		local hs = list and list:GetHighScores()
		local top = hs and hs[1]
		if top == nil then return end
		-- Failed は未達成(1)。FC 判定より先に見る
		if tostring(top:GetGrade()) == "Grade_Failed" then rank = 1 return end
		do   -- アシスト(CUT / JUMP OFF / FREEZE OFF)は FC でもアシスト
			local mods = string.lower(tostring(top:GetModifiers() or ""))
			if string.find(mods, "little", 1, true) or string.find(mods, "nojumps", 1, true) or string.find(mods, "noholds", 1, true) or string.find(mods, "dizzyholds", 1, true) then
				if ((type(AssistFCPenalty) ~= "function") or AssistFCPenalty(top, steps) == 1) then rank = 2 return end
			end
		end
		local misses = top:GetTapNoteScore("TapNoteScore_Miss") + top:GetTapNoteScore("TapNoteScore_CheckpointMiss")
			+ top:GetHoldNoteScore("HoldNoteScore_LetGo") + top:GetHoldNoteScore("HoldNoteScore_MissedHold")
		-- IMPORTANT: ショックアローを踏んだ記録は FC にしない(→ docs/score.md)
		local mines = 0
		pcall(function() mines = top:GetTapNoteScore("TapNoteScore_HitMine") end)
		misses = misses + (mines or 0)
		local boos = top:GetTapNoteScore("TapNoteScore_W5")
		local goods = top:GetTapNoteScore("TapNoteScore_W4")
		local greats = top:GetTapNoteScore("TapNoteScore_W3")
		local perfects = top:GetTapNoteScore("TapNoteScore_W2")
		local marvelous = top:GetTapNoteScore("TapNoteScore_W1")
		if (misses + boos) == 0 and top:GetScore() > 0 and (marvelous + perfects) > 0 then
			if (greats + perfects) == 0 then rank = 8
			elseif greats == 0 then rank = 7
			elseif (misses + boos + goods) == 0 then rank = 6
			else rank = 5 end
		else
			-- LIFE4 / RISKY(モディファイア "4Lives" / "1Lives")でのクリアは 4、通常は 3
			local battery = false
			pcall(function()
				local mods = top:GetModifiers()
				battery = type(mods) == "string" and string.find(string.lower(mods), "lives", 1, true) ~= nil
			end)
			rank = battery and 4 or 3
		end
	end)
	return rank
end

-- そのプレイヤーが見ている難易度。
-- IMPORTANT: カーソルがフォルダに乗っている間は GetCurrentSteps が nil になる。
-- テーマの難易度変更(TwoPartDiff)は SetCurrentSteps で行うので PreferredDifficulty は
-- 追従しない恐れがある。**直前に見えていた難易度**を覚えておき、それを優先する。
local function DifficultyFor(pn)
	local c = Cache()
	c.lastDiff = c.lastDiff or {}
	local d
	-- 曲が無い(フォルダの上)ときは CurrentSteps に直前の曲の譜面が残っている(2026-10-04 ログで確定)ので見ない
	local noSong = true
	pcall(function() noSong = GAMESTATE:GetCurrentSong() == nil end)
	if not noSong then pcall(function()
		local steps = GAMESTATE:GetCurrentSteps(pn)
		if steps then d = tostring(steps:GetDifficulty()) end
	end) end
	if d ~= nil and d ~= "nil" then
		c.lastDiff[tostring(pn)] = d
		return d
	end
	-- 曲が無い(フォルダの上)ときは、難易度パネルが出している PreferredDifficulty を見る
	-- (2026-10-03 本番: フォルダの上で難易度を変えてもランプが前の難易度のままだった)。
	-- 難易度パネルと同じく DOUBLE の BEGINNER は EASY に丸める。取れなければ直前の難易度。
	pcall(function() d = tostring(GAMESTATE:GetPreferredDifficulty(pn)) end)
	if d == "Difficulty_Beginner" then
		local dbl = false
		pcall(function() dbl = GAMESTATE:GetCurrentStyle():GetStyleType() == "StyleType_OnePlayerTwoSides" end)
		if dbl then d = "Difficulty_Easy" end
	end
	if d == nil or d == "nil" then d = c.lastDiff[tostring(pn)] end
	if d == nil or d == "nil" then d = "Difficulty_Medium" end
	return d
end

-- フォルダのランプ名(消灯なら nil)
function M.LampFor(section, pn)
	-- 新レベルソートのフォルダは譜面の一覧で判定する(画面が LevelSortFolderLamp を置く。→ Scripts/07 LevelSortAll.lua)
	-- LevelSortFolderLamp は新レベルソートの画面の外では handled = false を返す(従来の判定へ落ちる)
	if LEVEL_SORT_ACTIVE == true and type(LevelSortFolderLamp) == "function" then
		local ok, handled, v = pcall(LevelSortFolderLamp, section, pn)
		if ok and handled then return v end
	end
	if type(section) ~= "string" or section == "" or pn == nil then return nil end
	local sort = tostring(GAMESTATE:GetSortOrder())
	local st = CurrentStepsType()
	if st == nil or sort == "nil" or sort == "SortOrder_ModeMenu" then return nil end
	local diff = DifficultyFor(pn)
	local c = Cache()
	local key = table.concat({ sort, tostring(st), tostring(pn), diff, section }, "|")
	local hit = c.lamps[key]
	if hit ~= nil then
		if hit == false then return nil end
		return hit
	end
	local map = SectionMap(sort, st)
	local songs = map[NormalizeSection(sort, section)]
	local result = nil
	if songs ~= nil then
		local prof = ProfileFor(pn)
		local worst, eligible = 99, 0
		if prof ~= nil then
			for _, song in ipairs(songs) do
				local steps
				pcall(function() steps = song:GetOneSteps(st, diff) end)
				if steps ~= nil then
					eligible = eligible + 1
					local r = StepsRank(prof, song, steps)
					if r < worst then worst = r end
					if worst <= 0 then break end   -- 未プレイが 1 曲でもあれば消灯
				end
			end
		end
		-- 2026-10-01: 本家どおり未達成(Failed)も「いちばん低いランプ」として出す(薄い橙)
		if eligible > 0 and worst >= 1 and worst <= LAMP_MAX then result = NAME[worst] end
	end
	c.lamps[key] = result or false
	return result
end

-- 新レベルソート(ScreenSelectLevel)のフォルダ = 譜面の一覧({ { song, steps }, ... })のランプ(2026-10-07)。
-- いちばん低いランプ。未プレーが 1 譜面でもあれば消灯(nil)。判定は LampFor と同じ StepsRank。
function M.LampForCharts(entries, pn, personalOnly)
	if type(entries) ~= "table" or #entries == 0 or pn == nil then return nil end
	if personalOnly and not PROFILEMAN:IsPersistentProfile(pn) then return nil end
	local prof = ProfileFor(pn)
	if prof == nil then return nil end
	local worst = 99
	for _, e in ipairs(entries) do
		local r = StepsRank(prof, e.song, e.steps)
		if r < worst then worst = r end
		if worst <= 0 then return nil end
	end
	if worst >= 1 and worst <= LAMP_MAX then return NAME[worst] end
	return nil
end

-- ---------- ゴースト層(共通。ワイドバー / 難易度選択パネル / 曲カード / コースカード) ----------
-- 2026-10-21: FC4種は固定12Hzの芯＋広い光彩。八角形本体は常時点灯。
-- カードは元素材の白い芯を使用し、本体RGBは35〜100%。アシストは従来通り。
-- IMPORTANT: 曲カード / コースカードのランプ画像は「横長の透明画像の左右の端に細い縦バー」なので
-- 横に拡大するとバーが左右に離れる。カードは growX = false(縦だけ広げる)で呼ぶ。
M.PULSE  = { from = 1.00, to = 1.40, alpha = 0.70, sec = 0.50 }   -- 点滅のゴースト(拡大の始めと終わり / 始めの透明度 / 1 回の秒数)
M.PULSE_SLOW = { from = 1.00, to = 1.40, alpha = 0.70, sec = 2.00 }  -- アシストクリア(紫)だけゆっくり(2026-10-05。死にかけの電池のように)
M.SLOW_LAMPS = { Assist = true }
-- 2026-10-07: アシストクリアは本体そのものを 0 ⇔ 100% でフェードイン・アウトするループ(ゴースト無し)。
-- 周期は ASSIST_FADE_SEC(1 往復)。false にすると従来(ゆっくりのゴースト)に戻る。
M.ASSIST_FADE = true
M.ASSIST_FADE_SEC = 1.3   -- 2026-10-07 ユーザー指定(旧 2.0)
M.FADE_LAMPS = { Assist = true }
function M.IsFadeLamp(lamp) return M.ASSIST_FADE and M.FADE_LAMPS[M.CanonLamp(lamp or "")] == true end
-- ランプ本体に呼ぶ(Load と diffuse の後)。フェードのランプなら明滅を付け、他は止める。
-- IMPORTANT: diffuseshift はトゥイーンではなくエフェクトなので、点滅の待ち行列の罠に当たらない。
function M.ApplyBodyFade(body, lamp)
	if body == nil then return end
	if M.IsFadeLamp(lamp) then
		body:diffuseshift():effectcolor1(color("1,1,1,1")):effectcolor2(color("1,1,1,0")):effectperiod(M.ASSIST_FADE_SEC)
	else
		body:stopeffect()
	end
end
M.STEADY = { zoom = 1.12, alpha = 0.35 }                           -- MFC の動かないゴースト
M.STEADY_LAMPS = { MarvelousFC = true }
-- 六角のゴーストに本体と別の画像を使うランプ。MFC は内側の白まで重ねると周りの虹がぼけるので
-- **虹のリングだけ**の画像(Legacy の MFC から彩度の低い白を抜いたもの)。無ければ本体の画像。
-- IMPORTANT: grade hex フォルダに置くと "Cleared MarvelousFC" の前方一致が 2 件になるので別フォルダ。
M.HEX_GHOST_IMAGE = { MarvelousFC = "_shared/lamp ghost/hex MarvelousFC.png" }                            -- 動かないゴーストを重ねる点灯ランプ(目視で増減する)
-- 1 層だけ(旧 2 層。呼び出し側は GHOST_LAYERS[2] が無ければ 2 層目を作らない)
M.GHOST_LAYERS = { { zoom = 1 } }

-- 呼び出し側ごとに違うランプ名を本家の名前にそろえる
local LAMP_ALIAS = { MFC = "MarvelousFC", PFC = "PerfectFC", LifeBar = "Cleared" }
function M.CanonLamp(lamp) return LAMP_ALIAS[lamp] or lamp end
function M.IsBlinkLamp(lamp)
	lamp = M.CanonLamp(lamp)
	if lamp == "Assist" and M.ASSIST_FADE then return false end   -- 本体のフェードで表す
	return lamp == "PerfectFC" or lamp == "GreatFC" or lamp == "GoodFC" or lamp == "Assist"
end
-- ゴースト層を出すランプか(点滅 + 動かないゴーストの点灯)
function M.IsAnimatedLamp(lamp)
	return M.IsBlinkLamp(lamp) or M.STEADY_LAMPS[M.CanonLamp(lamp)] == true
end

function M.IsFastFC(lamp) return M.FC_CORE_GAIN[M.CanonLamp(lamp)] ~= nil end
function M.FCLevels(seconds)
	local p = M.FC_PULSE
	local wave = .5 + .5 * math.sin(2 * math.pi * ((seconds % p.sec) / p.sec))
	local card = math.max(0, (wave - p.cardThreshold) / (1 - p.cardThreshold)) ^ 2
	return p.hexMin + (1 - p.hexMin) * wave ^ 2, card
end
local function FCNow(fallback)
	return type(GetTimeSinceStart) == "function" and GetTimeSinceStart() or (fallback or 0)
end
local function HaloSprite(pn)
	return Def.Sprite{
		Name = "FCHalo",
		InitCommand=function(s)
			s:blend("BlendMode_Add"):visible(false)
			if pn and #GAMESTATE:GetHumanPlayers() == 2 then
				if pn == PLAYER_1 then s:cropright(.5) else s:cropleft(.5) end
			end
		end,
	}
end

-- IMPORTANT: 点滅のループを「queuecommand で自分を呼び直す」形にしてはいけない(2026-10-01 に踏んだ)。
-- 親から finishtweening が伝わると待ち行列を即座に全部実行し、呼び直しが無限に続いて
-- ゲームが固まる(難易度パネルが開くときにフリーズした)。**毎フレームの更新で計算する。**
-- ゴーストの Sprite は GhostHolder(ActorFrame)の中に置き、その更新関数が GhostUpdate を呼ぶ。
function M.GhostUpdate(spr, dt)
	if spr == nil then return end
	if not spr.ghostPulse or not spr:GetVisible() then
		if spr.fcHalo then spr.fcHalo:visible(false) end
		return
	end
	if spr.fcLamp then
		spr.ghostT = (spr.ghostT or 0) + (dt or 0)
		local hex, card = M.FCLevels(FCNow(spr.ghostT))
		local level = spr.ghostGrowX and hex or card
		local a = M.FC_PULSE.strength * level
		local gain = spr.ghostGrowX and M.FC_CORE_GAIN[spr.fcLamp] or 1
		spr:diffusealpha(math.min(1, a * gain))
		if spr.fcHalo then spr.fcHalo:visible(true):diffusealpha(a) end
		if spr.fcBody and spr.fcBody:GetVisible() then
			local v = M.FC_PULSE.cardMin + (1 - M.FC_PULSE.cardMin) * card
			-- Refresh can restore white even during the flat minimum; enforce the current RGB.
			spr.fcBody:diffuse(v,v,v,1)
		end
		return
	end
	local p = spr.ghostPulseDef or M.PULSE
	spr.ghostT = ((spr.ghostT or 0) + (dt or 0)) % p.sec
	local t = spr.ghostT / p.sec
	local f = p.from + (p.to - p.from) * t
	local gx = spr.ghostGrowX and 1 or 0
	spr:zoomx(spr.ghostZX * (1 + (f - 1) * gx)):zoomy(spr.ghostZY * f):diffusealpha(p.alpha * (1 - t))
end
-- ゴーストの Sprite を包む枠。sprite = Def.Sprite{ Name = name, ... }
function M.GhostHolder(sprite, name, pn)
	return Def.ActorFrame{
		Name = name .. "Holder",   -- 呼び出し側は GetChild(name.."Holder"):GetChild(name) で取る
		InitCommand=function(s)
			s:SetUpdateFunction(function(f, dt)
				local ok = pcall(function() M.GhostUpdate(f:GetChild(name), dt) end)
				if not ok then f:SetUpdateFunction(nil) end
			end)
		end,
		sprite,
		HaloSprite(pn),
	}
end
-- ランプに合わせてゴーストの光り方を決める(画像の Load は呼び出し側)。
-- zx / zy = 本体の zoom。growX = 横にも広げるか。
-- IMPORTANT: card = 曲カード(210x160)、course = コースカード(632x172)。素材の縦線の位置が違うので、
-- コースカードが card を読むとバナー中央に縦線が 2 本増える(2026-10-28 本番機で発見)。
function M.SetGhost(spr, lamp, zx, zy, growX, body, cardKind)
	local kind = growX and "hex" or (cardKind or "card")
	spr:stoptweening()
	spr.ghostPulse = false
	spr.ghostT = 0
	spr.ghostZX, spr.ghostZY, spr.ghostGrowX = zx or 1, zy or 1, growX
	spr.fcLamp, spr.fcBody = nil, nil
	local parent = spr:GetParent()
	spr.fcHalo = parent and parent:GetChild("FCHalo") or nil
	if spr.fcHalo then spr.fcHalo:visible(false) end
	if M.IsFastFC(lamp) then
		local name = M.CanonLamp(lamp)
		spr.fcLamp, spr.fcBody = name, body
		spr.ghostPulse = true
		if growX then
			spr:Load(THEME:GetPathG("", M.FC_ASSET_DIR .. "hex-core-" .. name .. ".png"))
		elseif name == "MarvelousFC" then
			spr:Load(THEME:GetPathG("", M.FC_ASSET_DIR .. kind .. "-core-MarvelousFC.png"))
		end
		spr:zoomx(spr.ghostZX):zoomy(spr.ghostZY):visible(true):diffuse(1,1,1,0)
		if spr.fcHalo then
			spr.fcHalo:Load(THEME:GetPathG("", M.FC_ASSET_DIR .. kind .. "-halo-" .. name .. ".png"))
			spr.fcHalo:zoomx(spr.ghostZX):zoomy(spr.ghostZY):diffuse(1,1,1,0)
		end
		M.GhostUpdate(spr, 0)
	elseif M.IsBlinkLamp(lamp) then
		spr.ghostPulse = true
		spr.ghostPulseDef = M.SLOW_LAMPS[M.CanonLamp(lamp)] and M.PULSE_SLOW or nil
		spr:visible(true):diffuse(1,1,1,0)
	elseif M.STEADY_LAMPS[M.CanonLamp(lamp)] then
		local st = M.STEADY
		spr:visible(true):diffuse(1,1,1,st.alpha)
		spr:zoomx(spr.ghostZX * (growX and st.zoom or 1)):zoomy(spr.ghostZY * st.zoom)
	else
		spr:visible(false)
	end
end

-- 難易度パネルの六角ランプの位置(2026-10-01)。**パネル画像(TwoPartDiff/<モデル><難易度>.png 258x136)の
-- 八角形の穴が難易度ごとに 1px ずれている**ので、穴の中心を画像ごとに実測して表にした(画像 px)。
-- x: Beginner / Hard = 234.25、他 = 235.25 / y: 19.5、Edit と gold の Medium = 20.5。
-- ランプ画像(62x62)も不透明部の中心が (31.5, 30.5) と 0.5px ずれている(MFC だけ x 31.0)ので打ち消す。
-- 戻り値はランプを置く枠(パネル中心 (0,-2) から xy 84.6,-59 / zoom 0.75)の中の座標。
-- 呼び出し: TwoPartDiff/default.lua / _CourseWheel.lua。パネルの位置や枠を変えたら HEX_FRAME も直す。
M.HEX_HOLE_X = { Beginner = 234.25, Hard = 234.25 }   -- 無ければ 235.25
M.HEX_HOLE_Y = { Edit = 20.5, gold_Medium = 20.5 }      -- 無ければ 19.5
M.HEX_IMG_OFS = { MarvelousFC = { 0.0, -0.5 } }          -- 無ければ { 0.5, -0.5 }(ランプ画像 px)
M.HEX_ANCHOR_ZOOM = 0.88   -- 左上を合わせた時の zoom(2026-10-01 実機で確認)
M.HEX_OPAQUE_HALF = 17.5
M.HEX_FRAME = { x = 84.6 + 1, y = -59 + 1,   -- +1 = 実機でランプを 1px 左・1px 上へ(2026-10-01)
	 zoom = 0.75, panelW = 258, panelH = 136, panelY = -2 }
function M.HexLampPos(diffShort, lampName, lampZoom)
	local f = M.HEX_FRAME
	local model = (type(Model) == "function") and Model() or "gold_"
	local hx = M.HEX_HOLE_X[diffShort] or 235.25
	local hy = M.HEX_HOLE_Y[model .. tostring(diffShort)] or M.HEX_HOLE_Y[diffShort] or 19.5
	local px = hx - f.panelW / 2
	local py = hy - f.panelH / 2 + f.panelY
	local o = M.HEX_IMG_OFS[M.CanonLamp(lampName or "")] or { 0.5, -0.5 }
	local z = lampZoom or 1
	-- Flat 32px octagons fit the 24px panel hole at parent zoom .75.
	-- Do not apply the glow asset's left/top anchor growth or its historical -1px shift.
	local name = M.CanonLamp(lampName)
	local solid = name=="Failed" or name=="Risky" or name=="Cleared"
	if solid then
		return (px - (f.x - 1)) / f.zoom - o[1] * z,
			(py - (f.y - 1)) / f.zoom - o[2] * z
	end
	-- 2026-10-01(2 回目): 実機で「左上は合っていて右下に隙間」。zoom を上げても
	-- **左上の位置を保つ**よう、基準の zoom(HEX_ANCHOR_ZOOM)から増えた分の半分だけ右下へ寄せる
	-- (HEX_OPAQUE_HALF = ランプ画像の不透明部の半分の大きさ。35px / 2)。
	local grow = (z - M.HEX_ANCHOR_ZOOM) * M.HEX_OPAQUE_HALF
	return (px - f.x) / f.zoom - o[1] * z + grow, (py - f.y) / f.zoom - o[2] * z + grow
end

-- 六角ランプのゴースト(ワイドバー / 難易度選択パネル)。
-- pos = { x, y, zoom(本体の zoom) }。layer は互換のため受けるだけ。
-- getLamp(frame) がランプ名(または nil)を返す。呼び出し側は Refresh を playcommand する。
function M.GhostFrame(pos, layer, getLamp)
	local z = pos.zoom or 1
	return Def.ActorFrame{
		InitCommand=function(s)
			s:xy(pos.x or 0, pos.y or 0)
			s:SetUpdateFunction(function(f, dt)
				local ok = pcall(function() M.GhostUpdate(f:GetChild("Ghost"), dt) end)
				if not ok then f:SetUpdateFunction(nil) end
			end)
		end,
		RefreshCommand=function(s)
			local ok, err = pcall(function()
				local spr = s:GetChild("Ghost")
				if spr == nil then return end
				local lamp = getLamp(s)
				if not M.IsAnimatedLamp(lamp) then
					s.lamp = nil
					spr.ghostPulse = false spr:visible(false)
					return
				end
				if s.lamp ~= lamp then   -- 同じランプなら動きを続ける(やり直さない)
					s.lamp = lamp
					local name = M.CanonLamp(lamp)
					-- Fast FC loads its own core in SetGhost.
                    if not M.IsFastFC(name) then
                        local path = M.HEX_GHOST_IMAGE[name] and THEME:GetPathG("", M.HEX_GHOST_IMAGE[name], true)
                        if not path or path=="" then path=THEME:GetPathG("_shared/grade hex/Cleared",name) end
                        spr:Load(path)
                    end
                    M.SetGhost(spr, lamp, z, z, true)
				end
			end)
			if not ok then Trace("[WideLamp] ghost Refresh で例外: " .. tostring(err)) end
		end,
		Def.Sprite{
			Name = "Ghost",
			InitCommand=function(s) s:zoom(z):blend("BlendMode_Add"):visible(false) end,
		},
		HaloSprite(),
	}
end

return M
