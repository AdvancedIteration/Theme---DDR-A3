-- =============================================================
-- 筐体内の記録に、落ちた回(E)も載せる(2026-10-30 ユーザー指定。本家は E でも筐体の順位に残る)
--
-- エンジンは落ちた回を筐体の記録(MachineProfile/Stats.xml)に入れず、Lua から筐体の記録へ足す口も無い。
-- そこでテーマが Save/DDRMachineFailedScores.lua に別に持ち、筐体内の順位を作るとき
-- (Scripts/06 TargetScore.lua の CollectTargetEntries)にエンジンの記録と混ぜる。
--   - 記録する: リザルトで、プロフィールありの人が落ちていて、エンジンが筐体に入れなかった回
--               (ゲスト / オートプレイ / コース / 点数 0 / 達成率が MinPercentageForMachineSongHighScore 未満は除く)
--   - 残す基準: 譜面ごとに、エンジンの記録と合わせて点数順(同点は新しい順)で上位 MFS_KEEP 位に入るものだけ。
--               その譜面のリザルト(落ちた回もクリアした回も)のたびに整理する。遊ばれない譜面は順位が変わらない。
--   - 過去の落ちた回は取り込まない(ユーザー指定。これから遊ぶ分だけ)
-- 記録はエンジンの HighScore と同じ呼び方(GetScore / GetDate / GetGrade / GetName ...)ができる表で返す。
-- IMPORTANT: 本番機のセーブ合わせ込み(Tools/依頼ツール/本番共有と同期/Tools_prod_share.ps1)もこのファイルを両方の版で合わせる。
-- =============================================================

local MFS_FILE  = "Save/DDRMachineFailedScores.lua"
local MFS_KEEP  = 3        -- 筐体内の行は最大 3 位までなので、それより下は持たない
local MFS_TRACE = false

local function MTrace(msg) if MFS_TRACE then Trace("[MachineFailed] " .. msg) end end

local cache = nil   -- [譜面キー] = { 記録, ... }

-- 譜面キー: 曲フォルダの末尾 2 つ(グループ/曲)|StepsType|難易度(エディットは説明も)。/Songs/ と /AdditionalSongs/ の違いは見ない
function MachineFailedKey(song, steps)
	if not (song and steps and song.GetSongDir and steps.GetStepsType) then return nil end
	local ok, key = pcall(function()
		local dir = song:GetSongDir() or ""
		local tail = string.match(dir, "([^/]+/[^/]+)/?$") or dir
		local k = tail .. "|" .. tostring(steps:GetStepsType()) .. "|" .. tostring(steps:GetDifficulty())
		if steps:GetDifficulty() == "Difficulty_Edit" then k = k .. "|" .. tostring(steps:GetDescription()) end
		return k
	end)
	return ok and key or nil
end

local function Load()
	if cache then return cache end
	cache = {}
	local f = RageFileUtil:CreateRageFile()
	if f:Open(MFS_FILE, 1) then
		local raw = f:Read()
		f:Close()
		local fn = raw and raw ~= "" and loadstring(raw) or nil
		if fn then
			setfenv(fn, {})
			local ok, data = pcall(fn)
			if ok and type(data) == "table" then cache = data end
		end
	end
	f:destroy()
	return cache
end

local function Q(v)
	if type(v) == "number" then return (string.format("%.6f", v):gsub("%.?0+$", "")) end
	return string.format("%q", tostring(v))
end

local function Save()
	local keys = {}
	for k, list in pairs(cache or {}) do if #list > 0 then keys[#keys + 1] = k end end
	table.sort(keys)
	local out = { "-- 筐体内の記録に載せる落ちた回(E)。Scripts/07 MachineFailedScores.lua が書く。手で直さない", "return {" }
	for _, k in ipairs(keys) do
		out[#out + 1] = "\t[" .. Q(k) .. "] = {"
		for _, r in ipairs(cache[k]) do
			local parts = {}
			for _, f in ipairs({ "name", "score", "date", "pdp", "maxcombo" }) do parts[#parts + 1] = f .. " = " .. Q(r[f]) end
			for _, g in ipairs({ "tns", "hns" }) do
				local sub, names = {}, {}
				for n in pairs(r[g] or {}) do names[#names + 1] = n end
				table.sort(names)
				for _, n in ipairs(names) do sub[#sub + 1] = n .. " = " .. Q(r[g][n]) end
				parts[#parts + 1] = g .. " = { " .. table.concat(sub, ", ") .. " }"
			end
			out[#out + 1] = "\t\t{ " .. table.concat(parts, ", ") .. " },"
		end
		out[#out + 1] = "\t},"
	end
	out[#out + 1] = "}"
	local f = RageFileUtil:CreateRageFile()
	local ok = false
	if f:Open(MFS_FILE, 2) then
		f:Write(table.concat(out, "\n") .. "\n")
		f:Close()
		ok = true
	end
	f:destroy()
	return ok
end

-- エンジンの HighScore と同じ呼び方ができる表
local HS = {}
HS.__index = HS
function HS:GetScore() return tonumber(self.score) or 0 end
function HS:GetDate() return tostring(self.date or "") end
function HS:GetGrade() return "Grade_Failed" end
function HS:GetName() return tostring(self.name or "") end
function HS:IsFillInMarker() return false end
function HS:GetPercentDP() return tonumber(self.pdp) or 0 end
function HS:GetMaxCombo() return tonumber(self.maxcombo) or 0 end
function HS:GetModifiers() return "" end
function HS:GetSurvivalSeconds() return 0 end
function HS:GetStageAward() return nil end
function HS:GetPeakComboAward() return nil end
function HS:GetTapNoteScore(t) return tonumber((self.tns or {})[ToEnumShortString(t)]) or 0 end
function HS:GetHoldNoteScore(t) return tonumber((self.hns or {})[ToEnumShortString(t)]) or 0 end

local function Wrap(r)
	return setmetatable({ score = r.score, date = r.date, name = r.name, pdp = r.pdp, maxcombo = r.maxcombo,
		tns = r.tns, hns = r.hns, themeFailed = true }, HS)
end

-- この譜面のテーマ側の記録(HighScore と同じ呼び方の表)
function MachineFailedRecords(song, steps)
	local key = MachineFailedKey(song, steps)
	if not key then return {} end
	local out = {}
	for _, r in ipairs(Load()[key] or {}) do out[#out + 1] = Wrap(r) end
	return out
end

local function Cmp(a, b)
	if type(CompareHighScores) == "function" then return CompareHighScores(a, b) end
	if a:GetScore() ~= b:GetScore() then return a:GetScore() > b:GetScore() end
	return a:GetDate() > b:GetDate()
end

-- エンジンの記録の配列(点数順)に、この譜面のテーマ側の記録を混ぜて点数順にして返す
function MachineFailedMerge(engineList, song, steps)
	local extra = MachineFailedRecords(song, steps)
	if #extra == 0 then return engineList end
	local out = {}
	for _, hs in ipairs(engineList or {}) do out[#out + 1] = hs end
	for _, hs in ipairs(extra) do out[#out + 1] = hs end
	table.sort(out, Cmp)
	return out
end

local function EngineMachineScores(song, steps)
	local out = {}
	pcall(function()
		local list = PROFILEMAN:GetMachineProfile():GetHighScoreList(song, steps)
		for _, hs in ipairs(list and list:GetHighScores() or {}) do
			if (tonumber(hs:GetScore()) or 0) > 0 then out[#out + 1] = hs end
		end
	end)
	return out
end

-- この譜面のテーマ側の記録のうち、エンジンの記録と合わせて上位 MFS_KEEP 位から外れたものを消す。消したら true
local function Prune(key, song, steps)
	local list = Load()[key]
	if not list or #list == 0 then return false end
	local merged = EngineMachineScores(song, steps)
	for i, r in ipairs(list) do local w = Wrap(r); w.index = i; merged[#merged + 1] = w end
	table.sort(merged, Cmp)
	local keep = {}
	for rank, hs in ipairs(merged) do
		if type(hs) == "table" and hs.themeFailed and rank <= MFS_KEEP then keep[#keep + 1] = list[hs.index] end
	end
	table.sort(keep, function(a, b) return Cmp(Wrap(a), Wrap(b)) end)
	if #keep == #list then return false end
	cache[key] = (#keep > 0) and keep or nil
	return true
end

local function NowString()
	return string.format("%04d-%02d-%02d %02d:%02d:%02d", Year(), MonthOfYear() + 1, DayOfMonth(), Hour(), Minute(), Second())
end

-- リザルトで 1 回呼ぶ(BGAnimations/ScreenEvaluation decorations/default.lua)。参加者ごとに記録と整理をする
function MachineFailedRecordResult()
	if GAMESTATE:IsCourseMode() then return end
	local changed = false
	for _, pn in ipairs(GAMESTATE:GetHumanPlayers()) do
		local ok, err = pcall(function()
			local pss = STATSMAN:GetCurStageStats():GetPlayerStageStats(pn)
			local song = STATSMAN:GetCurStageStats():GetPlayedSongs()[1]
			local steps = pss and pss:GetPlayedSteps()[1]
			local key = MachineFailedKey(song, steps)
			if not key then return end
			local guest = (type(IsGuestPlayer) == "function" and IsGuestPlayer(pn)) or not PROFILEMAN:IsPersistentProfile(pn)
			local auto = type(WasAutoplayUsed) == "function" and WasAutoplayUsed(pn)
			local score = tonumber(pss:GetScore()) or 0
			local pdp = tonumber(pss:GetPercentDancePoints()) or 0
			local minPct = tonumber(PREFSMAN:GetPreference("MinPercentageForMachineSongHighScore")) or 0
			local engineKept = (tonumber(pss:GetMachineHighScoreIndex()) or -1) >= 0
			if pss:GetFailed() and not guest and not auto and score > 0 and pdp >= minPct and not engineKept then
				local tns, hns = {}, {}
				for _, n in ipairs({ "W1", "W2", "W3", "W4", "W5", "Miss", "HitMine", "AvoidMine", "CheckpointHit", "CheckpointMiss" }) do
					tns[n] = pss:GetTapNoteScores("TapNoteScore_" .. n)
				end
				for _, n in ipairs({ "Held", "LetGo", "MissedHold" }) do hns[n] = pss:GetHoldNoteScores("HoldNoteScore_" .. n) end
				local name = (type(SessionPlayerName) == "function") and SessionPlayerName(pn) or ""
				-- 日時は個人の記録(エンジンの HighScore)と同じにする。取れなければ今の時刻
				local date = nil
				pcall(function() date = tostring(pss:GetHighScore():GetDate()) end)
				if not date or date == "" then date = NowString() end
				local list = Load()[key] or {}
				local dup = false
				for _, r in ipairs(list) do
					if r.name == name and tonumber(r.score) == score and r.date == date then dup = true end
				end
				if not dup then
					list[#list + 1] = { name = name, score = score, date = date, pdp = pdp,
						maxcombo = pss:MaxCombo(), tns = tns, hns = hns }
					cache[key] = list
					changed = true
					MTrace(string.format("%s 落ちた回を記録 %s %s score=%d", ToEnumShortString(pn), key, name, score))
				end
			end
			if Prune(key, song, steps) then
				changed = true
				MTrace(string.format("%s 上位 %d 位から外れた記録を整理 %s 残り=%d", ToEnumShortString(pn), MFS_KEEP, key, #(cache[key] or {})))
			end
		end)
		if not ok then MTrace("失敗 " .. tostring(pn) .. " " .. tostring(err)) end
	end
	if changed then
		local ok = Save()
		MTrace("保存 " .. (ok and "ok" or "失敗") .. " " .. MFS_FILE)
	end
end
