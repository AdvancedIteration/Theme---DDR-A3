-- === DDRProfileData Core Module ===
DDRProfileData = {}

-- CONSTANT(矢印の表示時間)の範囲。DDR WORLD 準拠: 100〜3000ms を 10ms 刻み、既定 1000ms。
-- オプション行(Scripts/03 OptionRow.lua の OptionRowConstantMs)とプレイ中の毎フレーム処理が
-- 参照する。ここが唯一の定義。
CONSTANT_MS_MIN = 100
CONSTANT_MS_MAX = 3000
CONSTANT_MS_STEP = 10
CONSTANT_MS_DEFAULT = 1000

local defaultDDRProfileData = {
    Area = 0,
    Star = 0,
    League = 0,
    BPL = 0,
    SingleDan = 0,
    DoubleDan = 0,
    Flare = 0,
    FlareLevel = 0,
    Detail = 0,
    Paseli = {Balance = 1000, Auto = true, AutoAmount = 1000},
    Option = {
        FastSlow = false,
        ScreenFilter = 0,
        -- IMPORTANT: ガイドライン(Option.Guidelines)は**ここに既定値を置かない**。
        -- DeepMergeTable が必ず値を埋めてしまうと「未設定」を表現できなくなり、
        -- GuidelineReadPref(pn) の「プロファイルに無ければ SYSTEM SETTING の共通設定」という
        -- フォールバックが到達不能になる(2026-09-04 の検証で判明)。
        -- 値を書くのは OptionRowGuideLineProfile() の SaveSelections だけ。
        ArrowType = 0,
        JudgePriority = 0, 
        -- フレアクリア記録の有効/無効。既定は ON。
        -- GAME SETTING(ScreenGameSettingDetail)の OptionRowFlareRecord() で切り替える。
        FlareRecord = true,
        -- 使用キャラクター。"Random" またはフォルダ名。
        -- 読み出しは CharacterReadPref(pn)(Scripts/04 Other.lua)経由。
        Character = "Random",
        -- CONSTANT の矢印の表示時間(ms)。読み出しは ConstantMsReadPref(pn)(Scripts/04 Other.lua)経由。
        ConstantMs = CONSTANT_MS_DEFAULT,
        -- CONSTANT の ON/OFF(本家 DDR WORLD の「コンスタント」行)。読み出しは ConstantReadPref(pn)(Scripts/04 Other.lua)。
        Constant = false,
    }
}

local function DeepMergeTable(target, src)
    target = target or {}
    for k, v in pairs(src) do
        if type(v) == "table" then
            if type(target[k]) ~= "table" then
                target[k] = {}
            end
            DeepMergeTable(target[k], v)
        else
            if target[k] == nil then
                target[k] = v
            end
        end
    end
    return target
end

local function SerializeLuaValue(val, depth)
    depth = depth or 0
    local valType = type(val)
    if valType == "table" then
        local str = "{\n"
        local indent = string.rep("  ", depth + 1)
        for k, v in pairs(val) do
            -- キーは常に[...]+クォート付きで出力する。数字以外のキー(曲フォルダパスの
            -- ようにスラッシュ・スペース・カッコを含むもの)を裸のまま出力すると、
            -- 文法的に不正なLuaコードになり、保存後に読み込めなくなるバグがあったため。
            local keyStr
            if type(k) == "number" then
                keyStr = "[" .. k .. "]"
            else
                keyStr = "[" .. string.format("%q", k) .. "]"
            end
            str = str .. indent .. keyStr .. " = " .. SerializeLuaValue(v, depth + 1) .. ",\n"
        end
        str = str .. string.rep("  ", depth) .. "}"
        return str
    elseif valType == "string" then
        return string.format("%q", val)
    elseif valType == "boolean" or valType == "number" then
        return tostring(val)
    else
        return "nil"
    end
end

-- === LoadDDRProfileDataByProfileID ===
function LoadDDRProfileDataByProfileID(profileID)
    if not profileID or profileID == "" then return DeepMergeTable({}, defaultDDRProfileData) end
    local dir = PROFILEMAN:LocalProfileIDToDir(profileID)
    if not dir or dir == "" then return DeepMergeTable({}, defaultDDRProfileData) end

    if string.sub(dir, -1) ~= "/" and string.sub(dir, -1) ~= "\\" then
        dir = dir .. "/"
    end

    local filePath = dir .. "DDRProfileData.lua"
    local file = RageFileUtil:CreateRageFile()
    local loadedData = nil

    if file:Open(filePath, 1) then
        -- Read to actual EOF: a newly-created/expanded file can have a stale
        -- cached length during immediate registration save/readback.
        local chunks = {}
        while true do
            local chunk = file:ReadBytes(65536)
            if not chunk or chunk == "" then break end
            chunks[#chunks + 1] = chunk
            if #chunk < 65536 then break end
        end
        local rawContent = table.concat(chunks)
        file:Close()
        if rawContent and rawContent ~= "" then
            local loadedFunc = loadstring(rawContent)
            if loadedFunc then
                setfenv(loadedFunc, {})
                local success, dataRet = pcall(loadedFunc)
                if success and type(dataRet) == "table" then
                    loadedData = dataRet
                end
            end
        end
    end
    file:destroy()

    if not loadedData then loadedData = {} end
    return DeepMergeTable(loadedData, defaultDDRProfileData)
end

function SaveDDRProfileDataByProfileID(profileID, dataTable)
    if not profileID or profileID == "" or not (dataTable and type(dataTable) == "table") then return false end
    local dir = PROFILEMAN:LocalProfileIDToDir(profileID)
    if not dir or dir == "" then return false end

    if string.sub(dir, -1) ~= "/" and string.sub(dir, -1) ~= "\\" then
        dir = dir .. "/"
    end

    local filePath = dir .. "DDRProfileData.lua"
    local file = RageFileUtil:CreateRageFile()
    local success = false

    if file:Open(filePath, 2) then
        local content = "return " .. SerializeLuaValue(dataTable, 0)
        file:Write(content)
        file:Close()
        success = true
    end
    file:destroy()
    return success
end

function LoadDDRProfileData(pn)
    if not GAMESTATE:IsHumanPlayer(pn) then return DeepMergeTable({}, defaultDDRProfileData) end
    local prof = PROFILEMAN:GetProfile(pn)
    if prof then
        local numProfiles = PROFILEMAN:GetNumLocalProfiles()
        for i = 0, numProfiles - 1 do
            local id = PROFILEMAN:GetLocalProfileIDFromIndex(i)
            local pObj = PROFILEMAN:GetLocalProfileFromIndex(i)
            if pObj and prof:GetGUID() == pObj:GetGUID() then
                return LoadDDRProfileDataByProfileID(id)
            end
        end
    end
    return DeepMergeTable({}, defaultDDRProfileData)
end

function SaveDDRProfileData(pn, dataTable)
    if not GAMESTATE:IsHumanPlayer(pn) then return false end
    local prof = PROFILEMAN:GetProfile(pn)
    if prof then
        local numProfiles = PROFILEMAN:GetNumLocalProfiles()
        for i = 0, numProfiles - 1 do
            local id = PROFILEMAN:GetLocalProfileIDFromIndex(i)
            local pObj = PROFILEMAN:GetLocalProfileFromIndex(i)
            if pObj and prof:GetGUID() == pObj:GetGUID() then
                return SaveDDRProfileDataByProfileID(id, dataTable)
            end
        end
    end
    return false
end

function CalculateEarnedStars(pn)
	if not GAMESTATE:IsHumanPlayer(pn) then return 0 end
	local pss = STATSMAN:GetCurStageStats():GetPlayerStageStats(pn)
	if not pss then return 0 end

	-- スコア条件: クリアランク(生スコアから直接判定。Tier変換関数は
	-- 複数箇所で閾値の対応が食い違っていたため、依存しない)
	local scoreStars = 0
	if not pss:GetFailed() then
		local score = pss:GetScore()
		if score >= 990000 then
			scoreStars = 3 -- AAA
		elseif score >= 890000 then
			scoreStars = 2 -- AA-/AA/AA+
		else
			scoreStars = 1 -- A~D
		end
	end
	-- E(クリア失敗)は0のまま

	-- 達成条件その1: フルコンボ(ノーミス)
	local achievementStars = 0
	local misses = (pss:GetTapNoteScores('TapNoteScore_Miss') or 0) + (pss:GetTapNoteScores('TapNoteScore_W5') or 0)
	if misses == 0 then
		achievementStars = achievementStars + 1
	end

	-- 達成条件その2: ゲージオプションがNORMAL以外(LIFE4/RISKY/フレア)
	local pOptions = GAMESTATE:GetPlayerState(pn):GetPlayerOptionsArray("ModsLevel_Preferred")
		local isNonNormalGauge = (type(FlareModeForPlayer) == "function" and FlareModeForPlayer(pn) ~= nil)
			or table.search(pOptions, '4Lives') or table.search(pOptions, '1Lives')
	if isNonNormalGauge then
		achievementStars = achievementStars + 1
	end

	local total = scoreStars + achievementStars
	if total > 3 then total = 3 end
	return total
end

function GetPlayerStarCount(pn)
    local data = LoadDDRProfileData(pn)
    return data.Star or 0
end

function UpdatePlayerStarCount(pn, earnedStars, isExtraAdvanced)
    local data = LoadDDRProfileData(pn)
    if isExtraAdvanced then
        data.Star = 0
    else
        local current = data.Star or 0
        data.Star = math.min(9, current + earnedStars)
    end
    SaveDDRProfileData(pn, data)
    return data.Star
end
-- 独自のスター計算(CalculateEarnedStars)に基づき、Extraステージへ
-- 進出できる状態かどうかを判定する。ネイティブのAllowExtraStage/
-- HasEarnedExtraStageには一切依存しない。
-- (ステージ判定は他ファイルのlocal関数に頼らず、ここで完結させる)
function IsStarExtraQualified()
	local ss = STATSMAN:GetCurStageStats()
	local stage = type(DDRStageResultRole)=="function" and DDRStageResultRole()
		or (ss and tostring(ss:GetStage()) or tostring(GAMESTATE:GetCurrentStage()))

	local isExtra = (stage == "Stage_Extra1" or stage == "Extra1" or stage == "Stage_Extra2" or stage == "Extra2")
	if isExtra then return false end

	local isFinal = (stage == "Stage_Final" or stage == "Final")
	if not isFinal then return false end

	-- 2026-09-26: 適正レベル測定の救済(1st の失敗で足した 1 ステージ)はエンジン上 Final に見えるが本当の FINAL ではない。
	-- ここで Extra に進むと FailContinueToFinal が効かずトータルリザルトへ行く(実機で確認。スターも 0 に戻される)
	if type(LCYLRescueArmed) == "function" and LCYLRescueArmed() then return false end

	if STATSMAN:GetCurStageStats():AllFailed() then return false end

	local totalStars = 0
	for pn in ivalues(GAMESTATE:GetEnabledPlayers()) do
		-- ゲストはスターを獲得しないので合算しない(2026-09-18 ユーザー指定。→ Scripts/07 Card.lua)
		if GAMESTATE:IsHumanPlayer(pn) and not (type(IsGuestPlayer) == "function" and IsGuestPlayer(pn)) then
			totalStars = totalStars + GetPlayerStarCount(pn) + CalculateEarnedStars(pn)
		end
	end

	return totalStars >= 9
end

ManualExtraStageLevel = ManualExtraStageLevel or 0

-- ネイティブの Extra Stage 機構を必ず切っておく。
--
-- IMPORTANT: 本テーマは DIY 方式(ManualExtraStageLevel + AddStageToPlayer)で
-- Extra へ進出させる前提で組んである。ネイティブの AllowExtraStage が ON だと
-- エンジンの自動追加と DIY の AddStageToPlayer が二重に走り、ステージ表示が
-- 「1st〜4th, Final, EXTRA, EXTRA」のように壊れる(実機で確認済み)。
--
-- AllowExtraStage は **テーマ単位ではなく全体設定**(Save/Preferences.ini)なので、
-- 他のテーマで ON にされたまま戻ってくると設定漏れになる。
-- そのため OPTIONS からは項目ごと外し(metrics.ini [ScreenOptionsArcade])、
-- ここでセッション開始時に毎回 OFF へ倒す。
--
-- 呼び出し元: BGAnimations/ScreenSelectStyle in.lua(必ず 1 回通る)
function EnforceNoNativeExtraStage()
	local ok, cur = pcall(function() return PREFSMAN:GetPreference("AllowExtraStage") end)
	if not ok then
		Trace("[ExtraStage] AllowExtraStage を読めなかった")
		return
	end
	if cur then
		PREFSMAN:SetPreference("AllowExtraStage", false)
		-- 次回以降の起動でも OFF で始まるようファイルへ落とす。
		pcall(function() PREFSMAN:SavePreferences() end)
		Trace("[ExtraStage] AllowExtraStage was ON -> forced OFF")
	else
		Trace("[ExtraStage] AllowExtraStage=OFF (ok)")
	end
end

-- =============================================================
-- GAME SETTING(PLAYER SETTING)の編集対象プロファイル
--
-- IMPORTANT: この画面は ScreenSelectProfile を経由しない。
-- あちらは C++ 固定テンプレートで **2P 側のパネルとカーソルを消せない**ため、
-- 画面ごと使うのをやめ、設定画面の 1 行目でプロファイルを選ぶ形にした。
--
-- そのため GAMESTATE にプロファイルは載っていない。各行は pn ではなく
-- **ここで選ばれたプロファイル ID** を見る。読み書きは
-- LoadGameSettingProfileData() / SaveGameSettingProfileData() に閉じている。
--
-- 呼び出し元:
--   Scripts\03 OptionRow.lua … OptionRowGameSettingProfile() と PLAYER SETTING の各行
--   BGAnimations\ScreenGameSettingDetail overlay.lua … 切替の検知と画面再構築
-- =============================================================

GAMESETTING_PROFILE_ID = GAMESETTING_PROFILE_ID or nil

-- ローカルプロファイルの一覧。{ { id = "00000000", name = "LEFTSIDE" }, ... }
-- 1 件も無ければ空テーブル。
function GameSettingProfileList()
	local list = {}
	local ok = pcall(function()
		local n = PROFILEMAN:GetNumLocalProfiles()
		for i = 0, n - 1 do
			local id = PROFILEMAN:GetLocalProfileIDFromIndex(i)
			local pf = PROFILEMAN:GetLocalProfileFromIndex(i)
			local name = "PROFILE " .. tostring(i + 1)
			if pf then
				local ok2, dn = pcall(function() return pf:GetDisplayName() end)
				if ok2 and dn and dn ~= "" then name = dn end
			end
			if id then list[#list + 1] = { id = id, name = name } end
		end
	end)
	if not ok then return {} end
	return list
end

-- いま編集対象のプロファイル ID。未設定・行方不明なら先頭に寄せる。
-- 1 件も無ければ nil。
function GetGameSettingProfileID()
	local list = GameSettingProfileList()
	if #list == 0 then
		GAMESETTING_PROFILE_ID = nil
		return nil
	end
	for _, e in ipairs(list) do
		if e.id == GAMESETTING_PROFILE_ID then return GAMESETTING_PROFILE_ID end
	end
	GAMESETTING_PROFILE_ID = list[1].id
	return GAMESETTING_PROFILE_ID
end

function SetGameSettingProfileID(id)
	GAMESETTING_PROFILE_ID = id
end

-- 編集対象プロファイルの DDRProfileData。プロファイルが無ければ既定値。
function LoadGameSettingProfileData()
	local id = GetGameSettingProfileID()
	if not id then return DeepMergeTable({}, defaultDDRProfileData) end
	return LoadDDRProfileDataByProfileID(id)
end

-- 編集対象プロファイルへ保存。プロファイルが無ければ何もしない。
function SaveGameSettingProfileData(data)
	local id = GetGameSettingProfileID()
	if not id then return false end
	return SaveDDRProfileDataByProfileID(id, data)
end

-- === Autoplay 監視 ===================================================
--
-- 記録系(フレアクリア・段位合格)は Autoplay では残さない。
--
-- IMPORTANT: コントローラを毎フレーム監視すると、譜面が始まる前に
-- Autoplay を切り替えただけで不正扱いになる。本体側の判定に合わせ、
-- JudgmentMessage が発生した瞬間だけコントローラを確認する。
-- スコア対象の判定時に Human 以外なら、そのプレーを記録しない(sticky)。
--
-- エンジンの PlayerStageStats:IsDisqualified() は使えない。
-- Save\Preferences.ini の Disqualification=0 のとき常に false を返すため
-- (この環境は 0)。全体設定なのでテーマから倒すのも避ける。
--
-- 呼び出し元:
--   ResetAutoplayWatch() / MarkAutoplayAtJudgment()
--     … BGAnimations\ScreenGameplay decorations\default.lua
--   WasAutoplayUsed(pn)
--     … SaveFlareClearRecord() と Scripts\03 DanRecord.lua
--
-- 値は「判定発生時に観測した非 Human のコントローラ名」。nil = 素のプレー。
AUTOPLAY_WATCH = AUTOPLAY_WATCH or {}

-- いまのコントローラ。取れなければ nil。
local function ControllerOf(pn)
	local ok, controller = pcall(function()
		return GAMESTATE:GetPlayerState(pn):GetPlayerController()
	end)
	if not ok then return nil end
	return controller
end

-- ScreenGameplay に入るたびに 1 回。コース/段位は 1 コース = 1 ScreenGameplay
-- なので、コース全体を通しての監視になる(段位の合格判定と同じ粒度)。
function ResetAutoplayWatch()
	AUTOPLAY_WATCH = {}
	Trace("[Autoplay] watch reset")
end

-- 判定が発生した瞬間だけ確認する。曲開始前の切替や、得点ステップに
-- 到達しない間の設定状態は失格にしない。
function MarkAutoplayAtJudgment(pn)
	if not pn or AUTOPLAY_WATCH[pn] then return end
	local controller = ControllerOf(pn)
	if controller and controller ~= 'PlayerController_Human' then
		AUTOPLAY_WATCH[pn] = controller
		Trace(string.format("[Autoplay] %s: 判定時に %s を検出。このプレーは記録しません",
			tostring(ToEnumShortString(pn)), tostring(controller)))
	end
end

-- 記録側から見る判定。スコア対象判定時に検出した場合だけ true。
function WasAutoplayUsed(pn)
	return AUTOPLAY_WATCH[pn] ~= nil
end

-- =============================================================
-- フレアクリア記録(曲・難易度ごとの過去最高フレアレベル)
--
-- 保存先は **プロファイルごとの専用ファイル**:
--   Save/LocalProfiles/{ProfileID}/DDRFlareClears.lua
--
-- IMPORTANT: 以前は DDRProfileData.lua の FlareClears フィールドに同居させて
-- いたが、曲数に比例して 1 ファイルが肥大し、壊れたときの巻き添え範囲が
-- 大きすぎた(実際にプロファイルデータ全体が初期化された事故がある)。
-- そのため別ファイルへ切り出した。
--
-- 旧データは **消さずに残してある**。DDRProfileData.lua の FlareClears は
-- 移行後もそのまま。戻したくなったらそちらを読めばよい。
--
-- キーは song:GetSongDir()(曲フォルダのパス、一意)+ 難易度文字列。
-- =============================================================

local FLARE_CLEARS_FILE = "DDRFlareClears.lua"

-- プロファイル ID からディレクトリ(末尾スラッシュ付き)。取れなければ nil。
local function ProfileDirByID(profileID)
	if not profileID or profileID == "" then return nil end
	local dir = PROFILEMAN:LocalProfileIDToDir(profileID)
	if not dir or dir == "" then return nil end
	if string.sub(dir, -1) ~= "/" and string.sub(dir, -1) ~= "\\" then
		dir = dir .. "/"
	end
	return dir
end

-- プレイヤー番号 → プロファイル ID。取れなければ nil。
-- LoadDDRProfileData / SaveDDRProfileData と同じ突き合わせ方(GUID 一致)。
local function ProfileIDForPlayer(pn)
	if not GAMESTATE:IsHumanPlayer(pn) then return nil end
	local prof = PROFILEMAN:GetProfile(pn)
	if not prof then return nil end
	local numProfiles = PROFILEMAN:GetNumLocalProfiles()
	for i = 0, numProfiles - 1 do
		local id = PROFILEMAN:GetLocalProfileIDFromIndex(i)
		local pObj = PROFILEMAN:GetLocalProfileFromIndex(i)
		if pObj and prof:GetGUID() == pObj:GetGUID() then
			return id
		end
	end
	return nil
end

-- 専用ファイルを読む。無ければ nil(= 未移行かもしれない)。
local function ReadFlareClearsFile(profileID)
	local dir = ProfileDirByID(profileID)
	if not dir then return nil end

	local file = RageFileUtil:CreateRageFile()
	local loaded = nil
	if file:Open(dir .. FLARE_CLEARS_FILE, 1) then
		local raw = file:Read()
		file:Close()
		if raw and raw ~= "" then
			local fn = loadstring(raw)
			if fn then
				setfenv(fn, {})
				local ok, ret = pcall(fn)
				if ok and type(ret) == "table" then loaded = ret end
			end
		end
	end
	file:destroy()
	return loaded
end

-- 専用ファイルへ書く。成功したら true。
function SaveFlareClearsByProfileID(profileID, tbl)
	if type(tbl) ~= "table" then return false end
	local dir = ProfileDirByID(profileID)
	if not dir then return false end

	local file = RageFileUtil:CreateRageFile()
	local ok = false
	if file:Open(dir .. FLARE_CLEARS_FILE, 2) then
		-- IMPORTANT: キーは必ず ["..."] 形式で出す(SerializeLuaValue がやる)。
		-- 曲フォルダパスはスラッシュ・スペース・カッコを含むため、裸のキーで
		-- 出すと不正な Lua になり、読み込めなくなる。過去に実際に壊した。
		file:Write("return " .. SerializeLuaValue(tbl, 0))
		file:Close()
		ok = true
	end
	file:destroy()
	return ok
end

-- 専用ファイルを読む。無ければ旧 DDRProfileData.lua の FlareClears から移行する。
function LoadFlareClearsByProfileID(profileID)
	local loaded = ReadFlareClearsFile(profileID)
	if loaded then return loaded end

	-- 未移行。旧データがあれば引き継いで専用ファイルを作る。
	local old = LoadDDRProfileDataByProfileID(profileID)
	local fromOld = (type(old) == "table") and old.FlareClears or nil
	if type(fromOld) == "table" and next(fromOld) ~= nil then
		if SaveFlareClearsByProfileID(profileID, fromOld) then
			Trace("[FlareClear] " .. tostring(profileID)
				.. ": DDRProfileData.lua から " .. FLARE_CLEARS_FILE .. " へ移行しました")
		else
			Trace("[FlareClear] " .. tostring(profileID) .. ": 移行の書き込みに失敗しました")
		end
		return fromOld
	end

	return {}
end

-- レベルの大小比較。1~9 は数値の大小、EX は常に最上位。
local function FlareLevelRank(level)
	if level == "EX" then return 100 end
	local n = tonumber(level)
	return n or 0
end

-- 選曲画面で曲を切り替えるたびに読まれるため、毎回ファイルを開くと重い。
-- 1 プレイヤーにつき最初の 1 回だけ読み、以降はメモリ上のキャッシュを使う。
FlareClearCache = FlareClearCache or {}

local function FlareClearsForPlayer(pn)
	if not FlareClearCache[pn] then
		local id = ProfileIDForPlayer(pn)
		FlareClearCache[pn] = id and LoadFlareClearsByProfileID(id) or {}
	end
	return FlareClearCache[pn]
end

-- 記録の有効/無効(プロファイル別)。既定は ON。
-- 切り替えは GAME SETTING の OptionRowFlareRecord()(Scripts/03 OptionRow.lua)。
-- IMPORTANT: 塞ぐのは**書き込みだけ**。OFF にしても、それまでに貯めた記録は
-- 選曲画面のバッジに出続ける(消す機能ではない)。
function IsFlareRecordEnabled(pn)
	local data = LoadDDRProfileData(pn)
	local v = data and data.Option and data.Option.FlareRecord
	-- 既定値が入る前の古いプロファイル(nil)は ON 扱い。
	return v ~= false
end

-- 保存: newLevel が記録済みの値より「上」であれば更新する。
function SaveFlareClearRecord(pn, songDir, difficulty, newLevel)
	if not songDir or not difficulty or not newLevel then return end
	if WasAutoplayUsed(pn) then
		Trace("[FlareClear] Autoplay を使ったため記録しません")
		return
	end
	if not IsFlareRecordEnabled(pn) then
		Trace("[FlareClear] 記録が OFF のため記録しません")
		return
	end

	local id = ProfileIDForPlayer(pn)
	if not id then
		Trace("[FlareClear] プロファイル ID が取れないため記録しません")
		return
	end

	local clears = FlareClearsForPlayer(pn)
	clears[songDir] = clears[songDir] or {}

	local current = clears[songDir][difficulty]
	if current and FlareLevelRank(newLevel) <= FlareLevelRank(current) then return end

	clears[songDir][difficulty] = newLevel
	SaveFlareClearsByProfileID(id, clears)
end

-- 取得: 記録が無ければ nil。
function GetFlareClearRecord(pn, songDir, difficulty)
	if not songDir or not difficulty then return nil end
	local clears = FlareClearsForPlayer(pn)
	if not clears[songDir] then return nil end
	return clears[songDir][difficulty]
end
