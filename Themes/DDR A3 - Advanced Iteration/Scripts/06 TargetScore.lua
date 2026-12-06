-- TARGET_SCORE : ターゲットスコア枠の項目収集(→ docs/rival-target.md)
--
-- 「行 = 描画スロット」「項目 = データ」に分けるための、項目側の実装。
-- 自分(self)・筐体内 1〜3 位(machine)・RIVAL 1〜3(rival)を集め、
-- スコアの高い順に並べ替えた配列を返す。描画側(Scores/default.lua)は
-- この配列をスロットに流し込むだけにする(段階 3)。
--
-- 項目 1 つ = { kind, key, label, name, score, grade, hs, id, slot, order }
--   kind  : "self" | "machine" | "rival"
--   key   : "self" | "machine:1".."machine:3" | "rival:<プロファイル ID>"(保存・カーソル用の識別子)
--   label : "ハイスコア" | "筐体内 N 位" | "RIVAL N"(Languages の [TargetScore] から)
--   name  : 表示名(自分 = SessionPlayerName / 筐体内 = ResolveHighScoreName / RIVAL = プロファイルの表示名)
--   score : 0 なら記録なし
--   grade : HighScore:GetGrade()(記録なしは "Grade_Tier01"。env TargetGrade_ の従来値と同じ)
--   hs    : HighScore オブジェクト(ステージ情報の FC ランプが判定数を読む)。記録なしは nil
--   id    : ローカルプロファイル ID(rival のみ)
--   slot  : machine は順位(1..3)、rival は PLAYER SETTING の欄番号(1..3)
--   order : 生成順(並べ替えの最終的な同点処理に使う。table.sort の比較を全順序にするため)
--
-- IMPORTANT: 名前の関数は Scripts/06 PlayerName.lua のものをそのまま使う(書き換えない)。
-- IMPORTANT: 他人のプロファイルの記録は GetHighScoreListIfExists で読む
-- (GetHighScoreList は無ければ空の一覧を作ってしまう)。自分とマシンは従来どおり GetHighScoreList。

local TAG = "[TargetEntries]"

-- ---- 調整値 ------------------------------------------------------
local MACHINE_ROWS = 3          -- 筐体内 N 位の行数
local SA_MACHINE_ROWS = 1       -- SKILL ATTACK 連動中の筐体内の行数(本家の枠: ハイスコア / RIVAL 1〜3 / 全国1位 / エリア1位 / 筐体内1位 = 7 行)
local RIVAL_SLOTS  = 3          -- PLAYER SETTING の Rival1〜3


-- ---- HighScore の安全な読み --------------------------------------
local function HsScore(hs)
	local v = 0
	if hs then pcall(function() v = hs:GetScore() end) end
	return tonumber(v) or 0
end

local function HsDate(hs)
	local d = ""
	if hs then pcall(function() d = tostring(hs:GetDate()) end) end
	return d
end

local function HsGrade(hs)
	local g = "Grade_Tier01"
	if hs then pcall(function() g = hs:GetGrade() end) end
	return g or "Grade_Tier01"
end

-- 点数降順・同点は日時の新しい順(Scores/default.lua の CompareScores と同じ)。
function CompareHighScores(a, b)
	local sa, sb = HsScore(a), HsScore(b)
	if sa ~= sb then return sa > sb end
	return HsDate(a) > HsDate(b)
end

-- 同じ記録か(点数と日時の一致)。筐体内の行から自分/RIVAL と同じものを外すため。
local function SameRecord(a, b)
	if not (a and b) then return false end
	return HsScore(a) == HsScore(b) and HsDate(a) == HsDate(b)
end

-- プロファイルの一覧を点数順の配列にして返す。無ければ空配列。
--   ifExists = true なら GetHighScoreListIfExists(他人のプロファイルに空の一覧を作らない)
local function SortedScores(prof, songOrCourse, stepsOrTrail, ifExists)
	local scores = nil
	if prof and songOrCourse and stepsOrTrail then
		pcall(function()
			local list
			if ifExists and prof.GetHighScoreListIfExists then
				list = prof:GetHighScoreListIfExists(songOrCourse, stepsOrTrail)
			else
				list = prof:GetHighScoreList(songOrCourse, stepsOrTrail)
			end
			if list then scores = list:GetHighScores() end
		end)
	end
	if type(scores) ~= "table" then return {} end
	local out = {}
	for _, hs in ipairs(scores) do
		if HsScore(hs) > 0 then out[#out + 1] = hs end
	end
	table.sort(out, CompareHighScores)
	return out
end

-- ---- プロファイルの解決 ------------------------------------------
-- pn のローカルプロファイル ID("00000001")。ゲストや未ログインは nil。
-- LoadDDRProfileData(pn)(Scripts/02 DDRProfileData.lua)と同じ GUID の突き合わせ。
function PlayerLocalProfileID(pn)
	if not GAMESTATE:IsHumanPlayer(pn) then return nil end
	if not PROFILEMAN:IsPersistentProfile(pn) then return nil end
	local ok, id = pcall(function()
		local prof = PROFILEMAN:GetProfile(pn)
		if not prof then return nil end
		local guid = prof:GetGUID()
		local n = PROFILEMAN:GetNumLocalProfiles() or 0
		for i = 0, n - 1 do
			local p = PROFILEMAN:GetLocalProfileFromIndex(i)
			if p and p:GetGUID() == guid then
				return PROFILEMAN:GetLocalProfileIDFromIndex(i)
			end
		end
		return nil
	end)
	if ok and type(id) == "string" and id ~= "" then return id end
	return nil
end

-- ID からローカルプロファイル。消えた ID は nil(nil を返すか例外かは実機未確認なので両方受ける)。
function LocalProfileByID(id)
	if type(id) ~= "string" or id == "" then return nil end
	local ok, prof = pcall(function() return PROFILEMAN:GetLocalProfile(id) end)
	if ok and prof then return prof end
	return nil
end

-- PLAYER SETTING の Rival1〜3。{ { id = "00000001", slot = 1 }, ... }(欄番号順)。
-- 実在チェック・重複除去に加えて **自分自身の ID も除外** する
-- (プロファイル切替の猶予 0.2〜0.4 秒の間に自分の ID が書かれ得る。→ docs/rival-target.md)。
-- ゲスト(ローカルプロファイル無し)はライバルを持たない。
function RivalProfileIDs(pn)
	local out = {}
	local selfID = PlayerLocalProfileID(pn)
	if not selfID then return out end
	local data = LoadDDRProfileData(pn)
	local opt = (type(data) == "table" and type(data.Option) == "table") and data.Option or {}
	local seen = {}
	for slot = 1, RIVAL_SLOTS do
		local id = opt["Rival" .. slot]
		if type(id) == "string" and id ~= "" and id ~= selfID and not seen[id] then
			if LocalProfileByID(id) then
				seen[id] = true
				out[#out + 1] = { id = id, slot = slot }
			end
		end
	end
	return out
end

-- PLAYER SETTING の Rival1〜3 のうち **SA の DDR-CODE が登録されているスロット**。
-- { { code = "12345678", slot = 1 }, ... }(欄番号順)。
-- IMPORTANT: ローカルプロファイルのような実在チェックは行わない。SkillAttackRivalRecord /
-- SkillAttackDancerInfo が「データが無い」を自分で判定するので、消えた・誤入力のコードは
-- ただ記録が出ないだけで安全(→ Scripts/07 SkillAttack.lua)。
-- ゲスト(ローカルプロファイル無し)は RivalProfileIDs と同じ理由でライバルを持たない。
function RivalSkillAttackCodes(pn)
	local out = {}
	-- SKILL ATTACK は本体の言語が日本語のときだけ(→ Scripts/07 SkillAttack.lua)
	if type(SkillAttackLangOK) == "function" and not SkillAttackLangOK() then return out end
	local selfID = PlayerLocalProfileID(pn)
	if not selfID then return out end
	local data = LoadDDRProfileData(pn)
	local opt = (type(data) == "table" and type(data.Option) == "table") and data.Option or {}
	for slot = 1, RIVAL_SLOTS do
		local v = opt["Rival" .. slot]
		local code = (type(v) == "string") and v:match("^SA:(%d+)$") or nil
		if code then out[#out + 1] = { code = code, slot = slot } end
	end
	return out
end

-- ---- ラベル ------------------------------------------------------
-- Languages の [TargetScore] Self / Machine / Rival。無ければ英語の既定。
local LABEL_DEFAULT = { Self = "HIGHSCORE", Machine = "MACHINE #%d", Rival = "RIVAL %d",
                        National = "NATIONAL #1", Area = "AREA #1" }

local function LabelString(key)
	local s = nil
	pcall(function()
		if THEME:HasString("TargetScore", key) then s = THEME:GetString("TargetScore", key) end
	end)
	if type(s) ~= "string" or s == "" then s = LABEL_DEFAULT[key] end
	return s
end

local function FormatLabel(key, n)
	local fmt = LabelString(key)
	if n == nil then return fmt end
	local ok, s = pcall(string.format, fmt, n)
	return ok and s or (fmt .. " " .. tostring(n))
end

-- 種別からラベル。kind = "self" / "machine" / "rival"、n = 順位 or 欄番号。
-- リザルトの比較パネル(今回のプレイを筐体内の順位に差し込む)がラベルを付け直すために公開。
function TargetLabel(kind, n)
	if kind == "self" then return FormatLabel("Self") end
	if kind == "machine" then return FormatLabel("Machine", n) end
	if kind == "rival" then return FormatLabel("Rival", n) end
	if kind == "national" then return FormatLabel("National") end
	if kind == "area" then return FormatLabel("Area") end
	return ""
end

local function CleanName(name)
	if type(name) ~= "string" then return "" end
	if type(IsPlaceholderName) == "function" and IsPlaceholderName(name) then return "" end
	return name
end

-- ---- 並べ替え ----------------------------------------------------
-- 記録あり: score 降順 → 同点は self → rival → national → area → machine → 日時の新しい順
-- 記録なし: 記録ありの後ろに、self → rival → national → area → machine の順(rival は欄番号順)
--   本家の既定表示(記録なしの曲 / ソートボタン上)は ハイスコア → RIVAL 1〜3 → 全国 1 位 → エリア 1 位 → 筐体内 1 位
--   (2026-09-06 ユーザー確認。全国 / エリアは SKILL ATTACK 連動 2026-09-16 → docs/skill-attack.md)
local KIND_ORDER_SCORED = { self = 1, rival = 2, national = 3, area = 4, machine = 5 }
local KIND_ORDER_EMPTY  = { self = 1, rival = 2, national = 3, area = 4, machine = 5 }

local function CompareEntries(a, b)
	local sa, sb = (a.score > 0), (b.score > 0)
	if sa ~= sb then return sa end
	if sa then
		if a.score ~= b.score then return a.score > b.score end
		local ka, kb = KIND_ORDER_SCORED[a.kind] or 9, KIND_ORDER_SCORED[b.kind] or 9
		if ka ~= kb then return ka < kb end
		local da, db = HsDate(a.hs), HsDate(b.hs)
		if da ~= db then return da > db end
	else
		local ka, kb = KIND_ORDER_EMPTY[a.kind] or 9, KIND_ORDER_EMPTY[b.kind] or 9
		if ka ~= kb then return ka < kb end
		if (a.slot or 0) ~= (b.slot or 0) then return (a.slot or 0) < (b.slot or 0) end
	end
	return a.order < b.order
end

-- 並べ替え(CompareEntries)を外からも使えるように。順序は上記のとおり。
-- order が無い項目(外で作ったもの)には末尾の番号を振る。
function SortTargetEntries(list)
	if type(list) ~= "table" then return list end
	local maxOrder = 0
	for _, e in ipairs(list) do
		if type(e.order) == "number" and e.order > maxOrder then maxOrder = e.order end
	end
	for _, e in ipairs(list) do
		if type(e.order) ~= "number" then maxOrder = maxOrder + 1; e.order = maxOrder end
		if type(e.score) ~= "number" then e.score = 0 end
	end
	table.sort(list, CompareEntries)
    local areas, indices = {}, {}
    for i, entry in ipairs(list) do
        if entry.kind == "area" then
            areas[#areas+1]=entry
            indices[#indices+1]=i
        end
    end
    table.sort(areas,function(a,b) return a.order<b.order end)
    for i,index in ipairs(indices) do list[index]=areas[i] end
	return list
end

-- extra(任意): hs を持たない項目(SKILL ATTACK の全国 / エリア)の { score, fc, area, date, ties }。
--   score があればそれを使い、グレードは GetDDRA3TierString(score) から作る(hs から取れないため)。
--   fc   : "mfc" | "pfc" | "fc" | nil(SONG INFORMATION の FC ランプが見る)
--   area : 持ち主の所属エリアのキー(JP-13 等。SONG INFORMATION のエリア表示が見る)
local function MakeEntry(list, kind, key, label, name, hs, id, slot, extra)
	local e = {
		kind  = kind,
		key   = key,
		label = label,
		name  = CleanName(name),
		score = HsScore(hs),
		grade = HsGrade(hs),
		hs    = hs,
		id    = id,
		slot  = slot,
		order = #list + 1,
	}
	if type(extra) == "table" then
		if type(extra.score) == "number" and extra.score > 0 then
			e.score = extra.score
			if type(GetDDRA3TierString) == "function" then
				local ok, g = pcall(GetDDRA3TierString, extra.score, false)
				if ok and type(g) == "string" then e.grade = g end
			end
		end
		e.fc    = extra.fc
		e.area  = extra.area
		e.date  = extra.date
		e.ties  = extra.ties
	end
	list[#list + 1] = e
	return e
end

-- SKILL ATTACK(全国 1 位 / エリア 1 位)。Scripts/07 SkillAttack.lua が無い / Off / コース のときは nil。
-- 戻り値 { top = SkillAttackTop の結果 | nil, active = bool }。active なら記録が無くても行を出す(本家の既定表示)。
local function SkillAttackFor(songOrCourse, stepsOrTrail)
	if type(SkillAttackTop) ~= "function" or type(SkillAttackActive) ~= "function" then return nil end
	if GAMESTATE:IsCourseMode() then return nil end
	local okA, active = pcall(SkillAttackActive)
	if not okA or not active then return nil end
	local ok, top = pcall(SkillAttackTop, songOrCourse, stepsOrTrail)
	if not ok or type(top) ~= "table" then top = { areaKey = "" } end
	return { top = top, active = true }
end

-- ---- 本体 --------------------------------------------------------
-- 並べ替え済みの項目配列を返す。
-- 曲/譜面が無いとき(ソートボタン上など)は記録なしの既定の一覧(自分 → RIVAL → 筐体内 1 位)を返す。
-- opts.dedupe(既定 true): 自分 / RIVAL として出している記録と同じ筐体内の記録を飛ばして順位を繰り上げる。
--   本家は飛ばさない(RIVAL 2 と 全国 1 位 に同じ人の同じ記録が並ぶ)。false で本家どおり。
function CollectTargetEntries(pn, songOrCourse, stepsOrTrail, opts)
	local entries = {}
	if not pn then return entries end
	local dedupe = true
	if type(opts) == "table" and opts.dedupe == false then dedupe = false end

	-- 自分。ゲスト(プロファイル無し)は記録なしの行だけ出す。
	local selfHs = nil
	if PROFILEMAN:IsPersistentProfile(pn) then
		local prof = PROFILEMAN:GetProfile(pn)
		selfHs = SortedScores(prof, songOrCourse, stepsOrTrail, false)[1]
	end
	local selfName = (type(SessionPlayerName) == "function") and SessionPlayerName(pn) or ""
	MakeEntry(entries, "self", "self", FormatLabel("Self"), selfName, selfHs, nil, nil)

	-- RIVAL。スロット(1〜3)ごとに **ローカルプロファイル** か **SA の個人** のどちらか一方。
	-- (→ docs/skill-attack.md「RIVAL に SA の個人を登録」。2026-09-18)
	local rivalSlots = {}
	for _, r in ipairs(RivalProfileIDs(pn)) do
		rivalSlots[r.slot] = { kind = "profile", id = r.id }
	end
	for _, r in ipairs(RivalSkillAttackCodes(pn)) do
		rivalSlots[r.slot] = { kind = "sa", code = r.code }
	end
	for slot = 1, RIVAL_SLOTS do
		local rs = rivalSlots[slot]
		if rs and rs.kind == "profile" then
			local prof = LocalProfileByID(rs.id)
			local hs = SortedScores(prof, songOrCourse, stepsOrTrail, true)[1]
			local name = ""
			pcall(function() name = prof:GetDisplayName() or "" end)
			MakeEntry(entries, "rival", "rival:" .. rs.id, FormatLabel("Rival", slot), name, hs, rs.id, slot)
		elseif rs and rs.kind == "sa" then
			local rec = (type(SkillAttackRivalRecord) == "function")
				and SkillAttackRivalRecord(rs.code, songOrCourse, stepsOrTrail) or nil
			local dinfo = (type(SkillAttackDancerInfo) == "function") and SkillAttackDancerInfo(rs.code) or nil
            local name = (rec and rec.name) or (dinfo and dinfo.name) or ""
            local area = SkillAttackAreaNameToKey(rec and rec.area or dinfo and dinfo.area)
            name,area=SkillAttackPresentation(rs.code,name,area)
            local extra = rec and { score=rec.score,fc=rec.fc,area=area } or nil
			MakeEntry(entries, "rival", "rival:SA:" .. rs.code, FormatLabel("Rival", slot), name, nil, nil, slot, extra)
		end
	end

	-- SKILL ATTACK の 全国 1 位 / エリア 1 位(→ docs/skill-attack.md)。連動中は記録が無くても行を出す。
	-- エリアの行は SYSTEM SETTING でエリアを指定しているときだけ。
	local machineRows = MACHINE_ROWS
	local sa = SkillAttackFor(songOrCourse, stepsOrTrail)
	if sa then
		machineRows = SA_MACHINE_ROWS
        local function ranking(kind,key,label,record,bucket)
            local name,area="",bucket
            if record then
                name,area=SkillAttackPresentation(record.code,record.name,SkillAttackAreaNameToKey(record.area) or bucket)
            end
            MakeEntry(entries,kind,key,label,name,nil,nil,nil,{
                score=record and record.score,fc=record and record.fc,date=record and record.date,
                ties=record and record.ties,area=area,rankingArea=bucket
            })
        end
        ranking("national","national",FormatLabel("National"),sa.top.national)
        if #(SkillAttackAreaKeys() or {})>0 then
            ranking("area","area",FormatLabel("Area"),sa.top.area,sa.top.areaKey)
        end
	end

	-- 筐体内。自分/RIVAL として既に出している記録と同じものは飛ばして順位を繰り上げる。
	local shown = {}
	for _, e in ipairs(entries) do
		if e.hs then shown[#shown + 1] = e.hs end
	end
	local machine = SortedScores(PROFILEMAN:GetMachineProfile(), songOrCourse, stepsOrTrail, false)
	-- 落ちた回(E)はエンジンが筐体に入れないので、テーマが持つ記録を混ぜる(→ Scripts/07 MachineFailedScores.lua)
	if type(MachineFailedMerge) == "function" then
		local okM, merged = pcall(MachineFailedMerge, machine, songOrCourse, stepsOrTrail)
		if okM and type(merged) == "table" then machine = merged end
	end
	local rank = 0
	for _, hs in ipairs(machine) do
		if rank >= machineRows then break end
		local dup = false
		if dedupe then
			for _, s in ipairs(shown) do
				if SameRecord(hs, s) then dup = true break end
			end
		end
		if not dup then
			rank = rank + 1
			local name = ""
			if type(ResolveHighScoreName) == "function" then
				name = ResolveHighScoreName(songOrCourse, stepsOrTrail, hs)
			end
			MakeEntry(entries, "machine", "machine:" .. rank, FormatLabel("Machine", rank), name, hs, nil, rank)
		end
	end
	-- 筐体内に記録が 1 件も無いときだけ「筐体内 1 位」を記録なしの行として出す(本家の既定表示と同じ)。
	-- 2 位・3 位の空行は出さない。
	if rank == 0 then
		MakeEntry(entries, "machine", "machine:1", FormatLabel("Machine", 1), "", nil, nil, 1)
	end

	SortTargetEntries(entries)
	return entries
end

-- 保存した識別子 → 項目。無ければ nil。
function TargetEntryByKey(entries, key)
	if type(entries) ~= "table" or type(key) ~= "string" then return nil end
	for _, e in ipairs(entries) do
		if e.key == key then return e end
	end
	return nil
end

