-- =============================================================
-- ゲーム開始後に選んだ言語(OptionRowLanguage = Language())に追従する文字列(2026-09-23)
--
-- THEME:GetString は**エンジンの言語**(Save/Preferences.ini の Language)しか見ない。
-- エンジンの言語を実行中に切り替える API は無い(→ docs/game-setting.md「オプション画面だけ言語に追従」)ので、
-- Languages/<ini>.ini を自前で読んで引く。オプション画面(ScreenPlayerOptions underlay/options.lua の LStr)と同じ作り。
--
-- 使う側(2026-09-23 ユーザー指定: ソートボタンもオプション画面と同じ仕様に):
--   Graphics/MusicWheelItem Custom NormalPart.lua … 選曲ホイールのカテゴリボタン + ModeMenu の項目
--   Graphics/MusicWheelItem/CategoryStyle.lua     … DisplayLabel(コース / 段位画面)
--   BGAnimations/ScreenSortList overlay/default.lua … ↔ ポップアップ
--
--   ThemeLStr(section, key)          … 選んだ言語 -> 英語 -> エンジンの言語 の順に引く
--   ThemeLStrShown(section, shown)   … エンジンの言語で出来上がった文字(params.Label など)を、
--                                      同じキーの「選んだ言語」の文字に置き換える。見つからなければそのまま
-- =============================================================

LANGSTR_INI = { ["jp_"] = "ja", ["en_"] = "en", ["kor_"] = "ko" }
-- Language() は呼ぶたびに設定ファイルを読むので、この秒数だけ結果を使い回す
-- (ホイールの項目ごとに呼ばれるため)。言語を変えるのはタイトルの言語選択と SYSTEM SETTING だけ
LANGSTR_RECHECK_SECONDS = 0.5

local cache = {}          -- ini 名 -> { セクション -> { キー -> 値 } } / 読めなければ false
local rev = {}            -- ini 名 -> セクション -> { 値 -> キー }
local curIni, curAt = nil, -1

local function Load(name)
	if cache[name] ~= nil then return cache[name] end
	local raw
	pcall(function()
		local f = RageFileUtil:CreateRageFile()
		if f:Open(THEME:GetCurrentThemeDirectory() .. "Languages/" .. name .. ".ini", 1) then
			raw = f:Read() f:Close()
		end
		f:destroy()
	end)
	local t = false
	if type(raw) == "string" and raw ~= "" then
		t = {}
		local sec
		-- IMPORTANT: キーは空白やタブの字下げを含み、値の中に " = " が入ることもある(→ CLAUDE.md)。
		--   最初の = で切り、キーの前後だけ削る
		for line in raw:gmatch("[^" .. string.char(13) .. string.char(10) .. "]+") do
			local s = line:match("^%s*%[(.+)%]%s*$")
			if s then
				sec = s
				t[sec] = t[sec] or {}
			elseif sec then
				local k, v = line:match("^%s*(.-)%s*=(.*)$")
				if k and k ~= "" then t[sec][k] = (v:gsub(string.char(92) .. "n", string.char(10))) end
			end
		end
	else
		Trace("[LangStr] Languages/" .. name .. ".ini が読めません。エンジンの言語で出します")
	end
	cache[name] = t
	return t
end

-- 選んだ言語の ini 名(ja / en / ko)
function ThemeLangIni()
	local now = 0
	pcall(function() now = GetTimeSinceStart() end)
	if curIni == nil or now - curAt > LANGSTR_RECHECK_SECONDS or now < curAt then
		local ok, l = pcall(Language)
		curIni = (ok and LANGSTR_INI[l]) or "en"
		curAt = now
	end
	return curIni
end

function ThemeLStr(section, key)
	local ini = ThemeLangIni()
	if ini ~= THEME:GetCurLanguage() then
		for _, name in ipairs({ ini, "en" }) do
			local t = Load(name)
			if t and t[section] and t[section][key] ~= nil then return t[section][key] end
		end
	end
	return THEME:GetString(section, key)
end

function ThemeLStrShown(section, shown)
	if type(shown) ~= "string" or shown == "" then return shown end
	local ini = ThemeLangIni()
	local eng = THEME:GetCurLanguage()
	if ini == eng then return shown end
	-- エンジンの言語の ini から「値 -> キー」を引く(セクション単位で 1 回だけ作る)
	rev[eng] = rev[eng] or {}
	if rev[eng][section] == nil then
		local m = {}
		local t = Load(eng)
		if t and t[section] then
			-- 同じ文字の対訳が複数あるとき(ja の TitleText と CustomItemCatTitleText は同じ「曲名から選ぶ」)は
			-- カテゴリボタンのキー(CustomItem*)を優先して、引き直す先を決め打ちにする
			for k, v in pairs(t[section]) do
				if m[v] == nil or (k:find("^CustomItem") and not m[v]:find("^CustomItem")) then m[v] = k end
			end
		end
		rev[eng][section] = m
	end
	local key = rev[eng][section][shown]
	if key == nil then return shown end
	return ThemeLStr(section, key)
end
