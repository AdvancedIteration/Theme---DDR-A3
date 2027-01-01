-- SKILL ATTACK 連動(全国 1 位 / エリア 1 位)。→ docs/skill-attack.md
--
-- データはオフラインの PowerShell(インストール直下 Tools_skillattack.ps1。ダブルクリック用の
-- Tools_skillattack.bat あり。2026-09-20 に Python 版から書き換えた。→ docs/skill-attack.md)が生成する
-- Save/SkillAttack/sa_top.lua(Lua テーブルを return するファイル)。テーマはそれを読むだけ。
-- 消費側はターゲットスコア枠(Scripts/06 TargetScore.lua の CollectTargetEntries)。
--
-- IMPORTANT: 母集団は SA 登録者。本家の全国とは違う(表記は本家どおり「全国1位」。ユーザー判断 2026-09-16)。
-- IMPORTANT: 曲の照合はツール側(Tools_skillattack.ps1)で済ませ、キーは Song:GetSongDir()
--            ("/Songs/<グループ>/<フォルダ>/")。テーマ側で曲名を正規化しない。
-- IMPORTANT: 新規 Scripts なので反映には再起動が要る。消費側は type(SkillAttackTop) == "function" で確かめる。

-- ---- 調整値 ------------------------------------------------------
SKILLATTACK_TRACE = false                                  -- [SkillAttack] のログ(読み込み時と、曲ごとの引き当て)
local DATA_PATH   = "/Save/SkillAttack/sa_top.lua"        -- Tools_skillattack.bat の出力
local PREF_ENABLE = "OptionRowSkillAttack"                -- SYSTEM SETTING: Off / On(既定 On)
local PREF_AREA   = "SkillAttackArea"                     -- SYSTEM SETTING: 所属エリアのキー(JP-13 等。"" = 未設定)
local LOG_LIMIT   = 60                                    -- 曲ごとのログの上限(セッション内)

local TAG = "[SkillAttack]"
local logCount = 0
local function Log(fmt, ...)
	if not SKILLATTACK_TRACE or logCount >= LOG_LIMIT then return end
	logCount = logCount + 1
	Trace(TAG .. " " .. string.format(fmt, ...))
end

-- ---- 設定(UserPref)。無いファイルを読むたびにエンジンがログを吐くので、セッション内で 1 回だけ読む ----
local prefCache = {}
function SkillAttackPrefsChanged()
	prefCache = {}
end

local function ReadPref(name, default)
	if prefCache[name] ~= nil then return prefCache[name].v end
	local v = default
	pcall(function()
		if ReadPrefFromFile(name) ~= nil then
			local p = GetUserPref(name)
			if p ~= nil then v = p end
		end
	end)
	prefCache[name] = { v = v }
	return v
end

-- SYSTEM SETTING の SKILL ATTACK が On か(既定 On。ファイルが無ければ On)
-- SKILL ATTACK 連携は日本向け専用(2026-09-24 ユーザー指定)。**本体の言語**(Preferences.ini の Language)が
-- 日本語のときだけ有効。テーマの言語(ログイン前の言語選択)は見ない。本体の言語は再起動まで変わらない。
-- 日本語以外では設定・データは消さずに、表示と項目だけを出さない。
SKILL_ATTACK_LANGS = { ja = true }
function SkillAttackLangOK()
	local ok, lang = pcall(function() return PREFSMAN:GetPreference("Language") end)
	if not ok or type(lang) ~= "string" then return false end
	return SKILL_ATTACK_LANGS[lang] == true
end

-- SYSTEM SETTING の行の並び(metrics [ScreenCustomOptions] LineNames から呼ぶ)。日本語以外は SA の 2 行を抜く。
-- withHold = true は SYSTEM SETTING(ScreenGameSettingSystem)。オペレーターメニューには FREEZE ARROW ASSIST を出さない
--   (秒数のダイヤルは SYSTEM SETTING の overlay にしか無いため。2026-10-11)
function CustomOptionsLineNames(withHold)
	local sa = SkillAttackLangOK() and "SkillAttack," or ""
	local hold = "TimingMode,JudgeDifficulty," .. (withHold and "HoldWindow," or "")
	local mode = type(OptionRowDanceStageMode) == "function" and "StageMode," or ""
	return "1,2,LeaguePeriod,ExtraStageType,GrooveRadar,LevelConvert," .. hold .. sa .. "4,5,6,7,MachineSkin,DemoFilter,DemoGuide,OptionSet,DDRSeriesOnly,EventDisplay,8,9,12,15,16,18,19,20,21,22," .. mode .. "23,24,CaptureMonitor,25"
end

function SkillAttackEnabled()
	if not SkillAttackLangOK() then return false end
	return ReadPref(PREF_ENABLE, "On") ~= "Off"
end

-- SYSTEM SETTING の SKILL ATTACK AREA(エリアキー)。未設定は ""
function SkillAttackAreaKey()
	local v = ReadPref(PREF_AREA, "")
	if type(v) ~= "string" then return "" end
	return v
end

-- Separate presentation settings from downloaded scores.
local managerDisplay
local function DisplaySettings()
    if managerDisplay then return managerDisplay end
    local f=RageFileUtil:CreateRageFile()
    local raw
    if f:Open("/Save/SkillAttack/manager-display.tsv",1) then raw=f:Read();f:Close() end
    f:destroy()
    local out={areas={},aliases={},configured=false}
    local seen={}
    for line in (raw or ""):gmatch("[^\r\n]+") do
        if line=="version\t1" then out.configured=true end
        local key=line:match("^area\t([%w%-]+)$")
        if key and not seen[key] and #out.areas<3 then
            seen[key]=true;out.areas[#out.areas+1]=key
        end
        local code,name,area=line:match("^alias\t(%d+)\t([^\t]*)\t([%w%-]*)$")
        if code and #code==8 then out.aliases[code]={name=name,area=area} end
    end
    managerDisplay=out
    return out
end

function SkillAttackAreaKeys()
    local cfg=DisplaySettings()
    if cfg.configured then return cfg.areas end
    local legacy=SkillAttackAreaKey()
    return legacy~="" and {legacy} or {}
end

function SkillAttackPresentation(code, name, area)
    local alias=DisplaySettings().aliases[tostring(code or "")]
    if not alias then return name,area end
    return alias.name~="" and alias.name or name, alias.area~="" and alias.area or area
end

-- ---- データ ------------------------------------------------------
local data = nil
local loaded = false
local byTail = {}   -- 小文字の「グループ/曲フォルダ」→ SA の曲番号

-- IMPORTANT(2026-09-24): 曲の置き場は /Songs/ だけではない。本番は AdditionalSongFolders で
--   GetSongDir() が "/AdditionalSongs/<グループ>/<曲>/" を返す。フルパスが一致しなくても
--   末尾の「グループ/曲フォルダ」で引けるようにする(DDRSelection の SongKey と同じ考え方)。
local function TailKey(dir)
	if type(dir) ~= "string" then return nil end
	local g, s = string.match(string.gsub(dir, "\\", "/"), "([^/]+)/([^/]+)/?$")
	if not g then return nil end
	return string.lower(g .. "/" .. s)
end
local function SongIndex(t, dir)
	local idx = (t.songs or {})[dir]
	if idx then return idx end
	local k = TailKey(dir)
	return k and byTail[k] or nil
end

-- 次回の SkillAttackData() で読み直す(ファイルを作り直したときに、再起動せずに拾えるように)
function SkillAttackReload()
	data = nil
	loaded = false
	byTail = {}
    managerDisplay = nil
end

-- Save/SkillAttack/sa_top.lua を読む。無ければ nil(何も出さないだけ)。セッション内で 1 回だけ読む。
function SkillAttackData()
	if loaded then return data end
	loaded = true
	local ok, err = pcall(function()
		local f = RageFileUtil:CreateRageFile()
		if not f:Open(DATA_PATH, 1) then
			f:destroy()
			Log("データが無い %s(Tools_skillattack.bat で生成する)", DATA_PATH)
			return
		end
		local raw = f:Read()
		f:Close()
		f:destroy()
		if type(raw) ~= "string" or raw == "" then
			Log("データが空 %s", DATA_PATH)
			return
		end
		local chunk, cerr = loadstring(raw)
		if not chunk then
			Log("データの構文エラー: %s", tostring(cerr))
			return
		end
		setfenv(chunk, {})
		local ok2, t = pcall(chunk)
		if not ok2 or type(t) ~= "table" then
			Log("データの実行エラー: %s", tostring(t))
			return
		end
		data = t
		local nSongs, nNat = 0, 0
		byTail = {}
		for k, v in pairs(t.songs or {}) do
			nSongs = nSongs + 1
			local tk = TailKey(k)
			if tk then byTail[tk] = v end
		end
		for _ in pairs(t.national or {}) do nNat = nNat + 1 end
		local areas = {}
		for k in pairs(t.area or {}) do areas[#areas + 1] = k end
		Log("読み込み 生成=%s 曲=%d 全国=%d エリア=%s", tostring(t.generated), nSongs, nNat, table.concat(areas, ","))
	end)
	if not ok then
		Log("読み込みの例外: %s", tostring(err))
		data = nil
	end
	return data
end

-- 設定 On かつデータがある。ターゲットスコア枠が「筐体内は 1 位だけ」にする判定にも使う
function SkillAttackActive()
	if not SkillAttackEnabled() then return false end
	return SkillAttackData() ~= nil
end

-- ---- SA のエリア名 → テーマの所属エリアキー(SONG INFORMATION のエリア表示用) ----
-- SA は「東京都」「アメリカ」「海外」のような日本語 1 語。AREA_LIST の jp と突き合わせ、違う言い回しは別名表で吸収する。
local SA_AREA_ALIAS = { ["アメリカ"] = "CTY-US", ["海外"] = "CTY-OVERSEAS", ["日本"] = "CTY-JP" }
local areaNameCache = nil
function SkillAttackAreaNameToKey(name)
	if type(name) ~= "string" or name == "" then return nil end
	if SA_AREA_ALIAS[name] then return SA_AREA_ALIAS[name] end
	if not areaNameCache then
		areaNameCache = {}
		if type(AREA_LIST) == "table" then
			for _, group in pairs(AREA_LIST) do
				for _, e in ipairs(group) do
					if type(e.jp) == "string" and e.jp ~= "" and type(e.key) == "string" and e.key ~= "" then
						areaNameCache[e.jp] = e.key
					end
				end
			end
		end
	end
	return areaNameCache[name]
end

-- ---- 引き当て ----------------------------------------------------
local DIFF_TO_SA = {
	Difficulty_Beginner  = "beginner",
	Difficulty_Easy      = "basic",
	Difficulty_Medium    = "difficult",
	Difficulty_Hard      = "expert",
	Difficulty_Challenge = "challenge",
}

-- steps → "sp"/"dp", "beginner".."challenge"。dance 以外や Edit は nil
local function ChartKey(steps)
	if not steps then return nil end
	local st, df = nil, nil
	pcall(function() st = steps:GetStepsType() end)
	pcall(function() df = steps:GetDifficulty() end)
	local style
	if st == "StepsType_Dance_Single" then style = "sp"
	elseif st == "StepsType_Dance_Double" then style = "dp"
	else return nil end
	local diff = DIFF_TO_SA[df]
	if not diff then return nil end
	return style, diff
end

-- song(Song)と steps から { national = rec|nil, area = rec|nil, areaKey = "JP-13"|"", index = SA の曲番号|nil }。
-- rec = { score, name, code, ties, fc = "mfc"|"pfc"|"fc"|nil, date = "YYYY/MM/DD HH:MM"|nil, area = SA のエリア名|nil }
-- コース / 曲が無い / 設定 Off / データ無し / 照合できない曲 は national も area も nil(項目を出さない)。
function SkillAttackTop(song, steps)
	local out = { national = nil, area = nil, areaKey = "", index = nil }
	if not SkillAttackEnabled() then return out end
	local t = SkillAttackData()
	if not t then return out end
	if not song or type(song.GetSongDir) ~= "function" then return out end
	local dir = nil
	pcall(function() dir = song:GetSongDir() end)
	if type(dir) ~= "string" then return out end
	-- エリアキーは照合の可否に関わらず返す(消費側は「エリアを指定しているか」で行の有無を決める)
	local areas = SkillAttackAreaKeys()
	local akey = areas[1] or ""
	out.areas = {}
	out.areaKey = akey
	local idx = SongIndex(t, dir)
	if not idx then
		Log("照合なし %s", dir)
		return out
	end
	out.index = idx
	local style, diff = ChartKey(steps)
	if not style then return out end
	local nat = (t.national or {})[idx]
	if nat and nat[style] then out.national = nat[style][diff] end
	for _, key in ipairs(areas) do
		local a=(t.area or {})[key]
		local ch=a and a.charts and a.charts[idx]
        local rec=ch and ch[style] and ch[style][diff]
        if rec and (not out.area or (tonumber(rec.score) or 0) > (tonumber(out.area.score) or 0)) then
            out.area=rec
            out.areaKey=key
        end
    end
    -- One winner across the union. Equal scores keep the configured region order.
    if #areas>0 then out.areas={{key=out.areaKey,record=out.area}} end
	Log("%s %s/%s 全国=%s エリア(%s)=%s", string.sub(dir, -28), style, diff,
		out.national and (out.national.name .. " " .. tostring(out.national.score)) or "-",
		akey, out.area and (out.area.name .. " " .. tostring(out.area.score)) or "-")
	return out
end

-- ---- RIVAL1〜3 に登録した SA の個人(→ docs/skill-attack.md「RIVAL に SA の個人を登録」) --------
-- Tools_skillattack.bat が Save/LocalProfiles/*/DDRProfileData.lua の Option.Rival1〜3("SA:<code>")を
-- 自動で拾い、対象の DDR-CODE の**本人の全記録**(勝者選びではない)を sa_top.lua の rivals ブロックに書く。
-- code(引数)は "SA:12345678" ではなく **数字だけ**("12345678")。呼び出し側で prefix を剥がすこと。

-- 指定した SA コードの、その曲・その譜面の本人の記録。
-- 戻り値: { score, name(生の名前), code, fc, area } | nil(データ無し・その曲/その譜面に記録が無い・照合できない曲)
function SkillAttackRivalRecord(code, song, steps)
	if not SkillAttackEnabled() then return nil end
	if type(code) ~= "string" or code == "" then return nil end
	local t = SkillAttackData()
	if not t then return nil end
	if not song or type(song.GetSongDir) ~= "function" then return nil end
	local dir = nil
	pcall(function() dir = song:GetSongDir() end)
	if type(dir) ~= "string" then return nil end
	local idx = SongIndex(t, dir)
	if not idx then return nil end
	local style, diff = ChartKey(steps)
	if not style then return nil end
	local riv = (t.rivals or {})[code]
	local ch = riv and riv.charts and riv.charts[idx]
	local rec = ch and ch[style] and ch[style][diff]
	Log("rival=%s %s %s/%s -> %s", code, string.sub(dir, -24), style, diff,
		rec and (rec.name .. " " .. tostring(rec.score)) or "-")
	return rec
end

-- ---- 確認表示用の登録者一覧(Save/SkillAttack/sa_dancers.lua。4,234 人ぶん、コード → 生の名前・エリア) ----
-- PLAYER SETTING の DDR-CODE 登録パネルが、登録直後にその場で名前を確認表示するためだけに使う。
-- 本家のダンサーネーム規則への整形(8 文字化)はしていない生の名前(sa_top.lua の rivals には整形済みがある)。
local DANCERS_PATH = "/Save/SkillAttack/sa_dancers.lua"
local dancersData = nil
local dancersLoaded = false

function SkillAttackDancersReload()
	dancersData = nil
	dancersLoaded = false
end

local function SkillAttackDancersTable()
	if dancersLoaded then return dancersData end
	dancersLoaded = true
	local ok = pcall(function()
		local f = RageFileUtil:CreateRageFile()
		if not f:Open(DANCERS_PATH, 1) then
			f:destroy()
			Log("登録者一覧が無い %s(Tools_skillattack.bat で生成する)", DANCERS_PATH)
			return
		end
		local raw = f:Read()
		f:Close()
		f:destroy()
		if type(raw) ~= "string" or raw == "" then return end
		local chunk = loadstring(raw)
		if not chunk then return end
		setfenv(chunk, {})
		local ok2, t = pcall(chunk)
		if ok2 and type(t) == "table" then dancersData = t end
	end)
	if not ok then dancersData = nil end
	return dancersData
end

-- code(数字だけ)→ { name = 生の名前, area = SA のエリア名 } | nil(一覧が無い / 未登録のコード)。
-- DDR-CODE 入力パネルが、登録した直後にその場で名前を確認表示するために使う。
function SkillAttackDancerInfo(code)
	if type(code) ~= "string" or code == "" then return nil end
	local t = SkillAttackDancersTable()
	if not t then return nil end
	local d = t[code]
	if type(d) ~= "table" then return nil end
	return d
end

-- Only tool-registered candidates with generated chart data are selectable.
function SkillAttackRivalCandidates()
    if not SkillAttackLangOK() then return {} end
    local t=SkillAttackData()
    if not t then return {} end
    local f=RageFileUtil:CreateRageFile()
    local raw
    if f:Open("/Save/SkillAttack/manager-rivals.tsv",1) then raw=f:Read();f:Close() end
    f:destroy()
    local out,seen={},{}
    for code in (raw or ""):gmatch("rival\t(%d+)") do
        local r=(t.rivals or {})[code]
        if #code==8 and not seen[code] and r and type(r.charts)=="table" and next(r.charts) then
            seen[code]=true
            local name,area=SkillAttackPresentation(code,r.name or code,SkillAttackAreaNameToKey(r.area))
            out[#out+1]={code=code,name=name,area=area}
        end
    end
    return out
end
