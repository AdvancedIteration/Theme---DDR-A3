-- =============================================================
-- 最後の 90 度同時踏みの向きをランダムにする(Tohoku EVOLVED)(2026-09-09)
--
-- 本家 DDR X3 の Tohoku EVOLVED は、Beginner 以外の最終ノーツ(90 度の同時踏み)の
-- 向きがプレーのたびに変わる。実データ(ramification/1..4.sm)を突き合わせると
-- **各チャート 1 行だけ**が 4 通りに回転しているだけだった。→ docs/random-song.md F-8
--
-- ここでは曲の頭で Player:GetNoteData() を読み、最終ノーツが
-- 「同じ側の隣接 2 パネル」ならその 2 列を回転させて SetNoteDataFromLua() で書き戻す。
--
-- IMPORTANT: **ノーツの総数は変えない。** 変えなければ
--            PlayerStageStats:SetDancePointLimits を呼ぶ必要が無く、
--            スコア・レーダー・フルコンボ判定・記録に一切影響しない。
-- IMPORTANT: **往復で件数が変わったら何もしない**に倒すこと。
--            SetNoteDataFromLua は譜面を丸ごと置き換えるので、
--            GetNoteData の戻りに欠けがあると譜面が壊れる。
-- IMPORTANT: 列番号が 0 始まりか 1 始まりかは決め打ちしない。
--            譜面全体の最小列から自動で判定する(下の DetectBase)。
-- IMPORTANT: `Player:GetPlayerTimingData()` は呼ばない(戻り値のメソッドでゲームごと落ちる)。
-- IMPORTANT: `RANDOM_STEP_ENABLE = false` で丸ごと止まる。切り分けの第一手。
-- =============================================================

local RANDOM_STEP_ENABLE = true
local RETRY_SECONDS      = 5.0     -- Player から譜面が取れるまで待つ上限
local RETRY_INTERVAL     = 0.1
local BEAT_EPS           = 0.001   -- 「同じ拍」とみなす幅

-- 対象曲。曲フォルダのパスに含まれる文字列で判定する。
-- **ここに載っていない曲には一切触らない。**
local TARGETS = {
	"Tohoku EVOLVED",
}

-- 隣接 2 パネル(90 度)を**時計回りの順**に並べたもの。片側 4 パネルの中でのローカル列番号。
-- 0=左 1=下 2=上 3=右。
--   {0,2}=左上 → {2,3}=右上 → {1,3}=右下 → {0,1}=左下 → 左上へ戻る
-- 実データの TYPE1→2→3→4 がちょうどこの順に一巡している(docs/random-song.md F-8)。
local PAIRS = { {0,2}, {2,3}, {1,3}, {0,1} }

-- 判定の対象になるノーツ(最終ノーツを探すときに見るもの)
local REAL_NOTE = {
	["TapNoteType_Tap"]      = true,
	["TapNoteType_Lift"]     = true,
	["TapNoteType_Mine"]     = true,
	["TapNoteType_HoldHead"] = true,
	["TapNoteSubType_Hold"]  = true,
	["TapNoteSubType_Roll"]  = true,
}

local function IsTargetSong()
	local song = GAMESTATE:GetCurrentSong()
	if song == nil then return false end
	local dir = song:GetSongDir() or ""
	for _, key in ipairs(TARGETS) do
		if string.find(dir, key, 1, true) then return true end
	end
	return false
end

-- 「同じ曲か」を見分ける鍵。コースでは同じ曲が 2 回出ることがあるので曲順も混ぜる。
local function SongKey()
	local song = GAMESTATE:GetCurrentSong()
	if song == nil then return nil end
	local idx = 0
	local ok, v = pcall(function() return GAMESTATE:GetCourseSongIndex() end)
	if ok and type(v) == "number" then idx = v end
	return song:GetSongDir() .. "#" .. tostring(idx)
end

local function PlayerActor(pn)
	local screen = SCREENMAN:GetTopScreen()
	if not screen then return nil end
	return screen:GetChild("Player" .. ToEnumShortString(pn))
end

-- 列番号が 0 始まりか 1 始まりかを譜面全体の最小列から決める
local function DetectBase(nd)
	local mn = nil
	for _, e in ipairs(nd) do
		local c = e[2]
		if type(c) == "number" and (mn == nil or c < mn) then mn = c end
	end
	return mn
end

-- PAIRS の何番目か(順不同で照合)。無ければ nil
local function PairIndex(a, b)
	local lo, hi = math.min(a, b), math.max(a, b)
	for i, p in ipairs(PAIRS) do
		local plo, phi = math.min(p[1], p[2]), math.max(p[1], p[2])
		if plo == lo and phi == hi then return i end
	end
	return nil
end

-- 譜面を書き換える。成功したら true
local function Rotate(pn, nd, offset)
	local n = #nd
	if n == 0 then return false end

	local base = DetectBase(nd)
	if base ~= 0 and base ~= 1 then
		return false
	end

	-- 最終ノーツの拍
	local last = nil
	for _, e in ipairs(nd) do
		if REAL_NOTE[e[3]] then
			local b = e[1]
			if type(b) == "number" and (last == nil or b > last) then last = b end
		end
	end
	if last == nil then return false end

	-- その拍にあるタップを集める
	local idx = {}
	for i, e in ipairs(nd) do
		if math.abs(e[1] - last) <= BEAT_EPS and REAL_NOTE[e[3]] then
			idx[#idx + 1] = i
		end
	end
	if #idx ~= 2 then
		return false
	end

	local c1, c2 = nd[idx[1]][2], nd[idx[2]][2]
	local l1, l2 = c1 - base, c2 - base
	local side1 = (l1 >= 4) and 4 or 0
	local side2 = (l2 >= 4) and 4 or 0
	if side1 ~= side2 then
		return false
	end

	local cur = PairIndex(l1 - side1, l2 - side2)
	if cur == nil then
		return false
	end

	local pick = PAIRS[((cur - 1 + offset) % #PAIRS) + 1]
	local n1 = side1 + pick[1] + base
	local n2 = side1 + pick[2] + base
	nd[idx[1]][2] = n1
	nd[idx[2]][2] = n2

	if #nd ~= n then
		return false
	end

	local player = PlayerActor(pn)
	if player == nil or type(player.SetNoteDataFromLua) ~= "function" then
		return false
	end
	local ok, err = pcall(function() player:SetNoteDataFromLua(nd) end)
	if not ok then
		return false
	end

	Trace("[RandomStep] applied pn="..tostring(pn).." beat="..last.." columns="..n1..","..n2.." offset="..offset.." notes="..n)
	return true
end

local t = Def.ActorFrame{
	InitCommand = function(self)
		self.tries  = {}
		self.done   = {}
		self.offsets = {}
		self.songKey = nil
		self:queuecommand("RandomStepStart")
	end,

	-- コースでも曲が変わるたびにやり直す
	CurrentSongChangedMessageCommand = function(self)
		self:playcommand("RandomStepStart")
	end,

	RandomStepStartCommand = function(self)
		if not RANDOM_STEP_ENABLE then return end
		if not IsTargetSong() then self.songKey = nil return end
		-- IMPORTANT: InitCommand と CurrentSongChanged の**両方**が飛んでくる
		--            (実機ログで確認。1 秒ほど離れて 2 回)。二重に抽選して二重に
		--            書き戻さないよう、同じ曲の 2 回目以降は無視する。
		local key = SongKey()
		if self.songKey == key then return end
		self.songKey = key
		self.tries = {}
		self.done  = {}
		self.offsets = {}
		-- 各プレイヤーで1回ずつ独立抽選。同じ向きになることも許容する。
		-- 読み込みリトライでは再抽選せず、同じ曲の二重通知でも結果を維持。
		for _, pn in ipairs(GAMESTATE:GetEnabledPlayers()) do
			local k = tostring(pn)
			self.tries[k] = 0
			self.done[k]  = false
			self.offsets[k] = math.random(0, 3)
		end
		self:queuecommand("RandomStepScan")
	end,

	RandomStepScanCommand = function(self)
		local pending = false
		for _, pn in ipairs(GAMESTATE:GetEnabledPlayers()) do
			local k = tostring(pn)
			if self.done[k] == false then
				local player = PlayerActor(pn)
				if player and (type(player.GetNoteData) ~= "function" or type(player.SetNoteDataFromLua) ~= "function") then
					self.done[k] = true
					Trace("[RandomStep] unavailable pn="..k.." engine="..tostring(ProductFamily()).." version="..tostring(ProductVersion()).." requires Player:GetNoteData and SetNoteDataFromLua")
				end
				local nd = nil
				if player and type(player.GetNoteData) == "function" then
					local ok, res = pcall(function() return player:GetNoteData() end)
					if ok then nd = res end
				end
				if self.done[k] then
					-- Missing native capability was reported above.
				elseif type(nd) == "table" then
					self.done[k] = true
					Rotate(pn, nd, self.offsets[k])
				else
					self.tries[k] = (self.tries[k] or 0) + 1
					if self.tries[k] * RETRY_INTERVAL >= RETRY_SECONDS then
						self.done[k] = true
					else
						pending = true
					end
				end
			end
		end
		if pending then self:sleep(RETRY_INTERVAL):queuecommand("RandomStepScan") end
	end,

	-- 曲側の .lua(GOLD RUSH の randommusic.lua)が CurrentSteps を一時的に
	-- 差し替えたまま戻せなかったときの保険。曲側の actor が先に戻していれば
	-- MUSIC_SWAP_RESTORE は nil なので何も起きない(冪等)。
	-- IMPORTANT: 戻せないと**リザルトの難易度表示がずれる**(記録そのものは
	--            SetupSong の時点で確定しているので影響しない。→ docs/random-song.md)。
	-- IMPORTANT: **成功したときだけ退避を捨てる。** 先に捨てると、失敗したときに
	--            残りの復帰口と StatsEngine のスコア満点ガードが同時に無効になる。
	DoneLoadingNextSongMessageCommand = function(self)
		local r = MUSIC_SWAP_RESTORE
		if r ~= nil then
			local ok, err = pcall(function() GAMESTATE:SetCurrentSteps(r.pn, r.steps) end)
			if ok then MUSIC_SWAP_RESTORE = nil end
			Trace("[RandMusic] 復帰(theme の保険) " ..
				(ok and "ok" or ("例外(退避は残す): " .. tostring(err))))
		end
	end,
}

return t
