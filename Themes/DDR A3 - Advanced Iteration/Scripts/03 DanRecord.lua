-- =============================================================
-- 段位認定 : 合格段位の記録  / 置き場所: Scripts\03 DanRecord.lua
--
-- Save\LocalProfiles\{ProfileID}\DDRProfileData.lua の
--   SingleDan / DoubleDan
-- に「そのプレイスタイルでの最高合格段位」を記録する。
-- 既に記録されている段位より低い段位に合格しても上書きしない。
--
-- 記録する値の書式は既存データと同じ文字列:
--   "1dan" 〜 "10dan" / "Kaiden"
-- (ログイン/ログアウト画面の GetDanFileName がこの表記を Dan01〜Dan11 に変換する)
--
-- 依存:
--   Scripts\02 DDRProfileData.lua … LoadDDRProfileData / SaveDDRProfileData
--   Scripts\Dan.lua               … IsDanCourse
-- =============================================================

-- 段位の並び(低い順)。DanRankValue の比較に使う。
DAN_KEYS = {
	"1dan", "2dan", "3dan", "4dan", "5dan",
	"6dan", "7dan", "8dan", "9dan", "10dan", "Kaiden",
}

-- コース名から段位を判定できない場合の手動対応表。
-- 実際のコース名(GetDisplayFullTitle の戻り値)をキーにして書けば強制的にその段位になる。
-- 例: DAN_TITLE_OVERRIDES["SP 皆伝"] = "Kaiden"
DAN_TITLE_OVERRIDES = {}

local rankOf = {}
for i, k in ipairs(DAN_KEYS) do rankOf[k:lower()] = i end

-- 表記ゆれを正規の値に寄せる
local aliasOf = {
	["dan01"]="1dan",  ["01"]="1dan",  ["1"]="1dan",
	["dan02"]="2dan",  ["02"]="2dan",  ["2"]="2dan",
	["dan03"]="3dan",  ["03"]="3dan",  ["3"]="3dan",
	["dan04"]="4dan",  ["04"]="4dan",  ["4"]="4dan",
	["dan05"]="5dan",  ["05"]="5dan",  ["5"]="5dan",
	["dan06"]="6dan",  ["06"]="6dan",  ["6"]="6dan",
	["dan07"]="7dan",  ["07"]="7dan",  ["7"]="7dan",
	["dan08"]="8dan",  ["08"]="8dan",  ["8"]="8dan",
	["dan09"]="9dan",  ["09"]="9dan",  ["9"]="9dan",
	["dan10"]="10dan", ["10"]="10dan",
	["dan11"]="Kaiden", ["11"]="Kaiden", ["kaiden"]="Kaiden",
}

-- 任意の表記を正規の段位文字列に直す。判定できなければ nil。
function NormalizeDanKey(v)
	if v == nil then return nil end
	local s = tostring(v)
	if s == "" or s == "0" then return nil end
	local low = s:lower()
	low = aliasOf[low] and aliasOf[low]:lower() or low
	if rankOf[low] then
		for _, k in ipairs(DAN_KEYS) do
			if k:lower() == low then return k end
		end
	end
	return nil
end

-- 段位の強さ。未記録・不明は 0。
function DanRankValue(v)
	local key = NormalizeDanKey(v)
	if not key then return 0 end
	return rankOf[key:lower()] or 0
end

-- コース名から段位を判定する。
-- 数字表記("6dan" / "9th DAN (Single)" / "DAN 6")と
-- 漢字表記(初段〜十段 / 皆伝)の両方に対応。
function DanKeyFromTitle(title)
	if not title or title == "" then return nil end
	local s   = tostring(title)
	local low = s:lower()

	-- 皆伝
	if low:find("kaiden", 1, true) or s:find("皆伝", 1, true) then return "Kaiden" end

	-- 十段は「一〜九」より先に見る(十 が含まれるため)
	if s:find("十段", 1, true) then return "10dan" end

	-- 数字が含まれていればそれを採用(1〜10)
	local n = low:match("(%d+)")
	if n then
		local num = tonumber(n)
		if num and num >= 1 and num <= 10 then return tostring(num) .. "dan" end
		if num == 11 then return "Kaiden" end
	end

	-- 漢数字
	local kanji = {
		{ "初段", 1 }, { "一段", 1 }, { "二段", 2 }, { "三段", 3 }, { "四段", 4 },
		{ "五段", 5 }, { "六段", 6 }, { "七段", 7 }, { "八段", 8 }, { "九段", 9 },
	}
	for _, kv in ipairs(kanji) do
		if s:find(kv[1], 1, true) then return tostring(kv[2]) .. "dan" end
	end

	return nil
end

-- いま遊んでいる段位コースの段位
function CurrentDanKey()
	local c = GAMESTATE:GetCurrentCourse()
	if not c then return nil end
	local title = (c.GetDisplayFullTitle and c:GetDisplayFullTitle()) or ""
	return DAN_TITLE_OVERRIDES[title] or DanKeyFromTitle(title)
end

-- 記録先のフィールド名。ダブルプレイなら DoubleDan、それ以外は SingleDan。
function CurrentDanProfileField()
	local st = GAMESTATE:GetCurrentStyle()
	if not st then return "SingleDan" end
	local ok, name = pcall(function() return st:GetName() end)
	if ok and name then
		local low = tostring(name):lower()
		if low:find("double", 1, true) then return "DoubleDan" end
		if low:find("single", 1, true) then return "SingleDan" end
	end
	local ok2, sType = pcall(function() return st:GetStyleType() end)
	if ok2 and sType == "StyleType_OnePlayerTwoSides" then return "DoubleDan" end
	return "SingleDan"
end

-- そのプレイヤーが合格したか(段位は1曲でも落ちたら不合格)
local function DanPlayerCleared(pn)
	local ss = STATSMAN:GetCurStageStats()
	if not ss then return false end
	local ok, pss = pcall(function() return ss:GetPlayerStageStats(pn) end)
	if ok and pss then
		local ok2, failed = pcall(function() return pss:GetFailed() end)
		if ok2 and failed ~= nil then return not failed end
	end
	-- GetFailed が使えない環境向けの保険
	return not ss:AllFailed()
end

-- 1人分の記録。更新したら true。
function RecordDanClearForPlayer(pn)
	if type(IsDanCourse) ~= "function" or not IsDanCourse() then return false end
	if not GAMESTATE:IsHumanPlayer(pn) then return false end
	-- 得点判定時に Autoplay 中だったコースは記録しない。
	-- 判定時監視の本体は Scripts\02 DDRProfileData.lua の AUTOPLAY_WATCH。
	if type(WasAutoplayUsed) == "function" and WasAutoplayUsed(pn) then
		Trace("[DanRecord] Autoplay を使ったため記録しません")
		return false
	end
	if not DanPlayerCleared(pn) then
		Trace("[DanRecord] 不合格のため記録しません")
		return false
	end

	local key = CurrentDanKey()
	if not key then
		Trace("[DanRecord] コース名から段位を判定できませんでした: "
			.. tostring(GAMESTATE:GetCurrentCourse() and GAMESTATE:GetCurrentCourse():GetDisplayFullTitle()))
		return false
	end

	local field = CurrentDanProfileField()
	local data  = LoadDDRProfileData(pn)
	if type(data) ~= "table" then
		Trace("[DanRecord] プロファイルデータを読めませんでした")
		return false
	end

	local newRank = DanRankValue(key)
	local oldRank = DanRankValue(data[field])
	if newRank <= oldRank then
		Trace(string.format("[DanRecord] %s: %s 合格(既に %s のため更新なし)",
			tostring(field), tostring(key), tostring(data[field])))
		return false
	end

	local oldVal = tostring(data[field])
	data[field] = key
	SaveDDRProfileData(pn, data)
	Trace(string.format("[DanRecord] %s を %s → %s に更新しました",
		tostring(field), oldVal, tostring(key)))
	return true
end

-- 全プレイヤー分をまとめて記録。ScreenEvaluation の DanResult から呼ぶ。
--
-- IMPORTANT: 以前ここに「コース + ステージ番号」をキーにした重複防止ガードを
-- 置いていたが、Scripts のファイルレベル local はゲーム起動中ずっと残るため、
-- 同一セッションで同じ段位コースを 2 回目に遊ぶと(プロファイルを変えても)
-- 記録処理ごと弾かれていた。実績あり。
-- 呼び出し元は DanResult/default.lua の InitCommand 1 箇所だけで、
-- あのファイルはリザルト画面ごとに読み直されるため、ガード自体が不要。
function RecordDanClearAllPlayers()
	local updated = false
	for _, pn in ipairs(GAMESTATE:GetHumanPlayers()) do
		if RecordDanClearForPlayer(pn) then updated = true end
	end
	return updated
end
