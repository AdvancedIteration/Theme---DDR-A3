-- sm-ssc Default Theme Preferences Handler

-- Example usage of new system (not really implemented yet)
local Prefs = {}

ThemePrefs.InitAll(Prefs)


function InitUserPrefs()
	local Prefs = {
		UserPrefGameplayShowStepsDisplay = true,
		UserPrefGameplayShowStepsDisplay = true,
		UserPrefGameplayShowScore = false,
		UserPrefScoringMode = 'DDR Extreme',
		UserPrefShowLotsaOptions = true,
		UserPrefAutoSetStyle = false,
		UserPrefLongFail = false,
		UserPrefNotePosition = true,
		UserPrefComboOnRolls = false,
		UserPrefProtimingP1 = false,
		UserPrefProtimingP2 = false,
		UserPrefGameplayShowCalories=true,
		FlashyCombos = false,
		UserPrefComboUnderField = true,
		UserPrefFancyUIBG = true,
		UserPrefTimingDisplay = true
	}
	for k, v in pairs(Prefs) do
		-- kind of xxx
		local GetPref = type(v) == "boolean" and GetUserPrefB or GetUserPref
		if GetPref(k) == nil then
			SetUserPref(k, v)
		end
	end
	-- screen filter
	setenv("ScreenFilterP1",0)
	setenv("ScreenFilterP2",0)
end

-- =============================================================
-- 所属エリア(2026-09-06 に作り直し)
--
-- IMPORTANT: 保存値は **キー文字列**("JP-13" / "US-CA" / "CTY-KR" / "" = 未設定)。
-- 以前は 0〜49 の数値インデックスだったが、項目が 113 個に増えて位置がずれるため
-- キーに変えた。旧データは MigrateAreaValue() が読むときに変換する(保存は上書き時)。
--   旧 0        -> ""(未設定)
--   旧 1〜47    -> JP-01〜JP-47(順番はそのまま)
--   旧 48(海外)-> CTY-OVERSEAS
--   旧 49(奈多)-> ""(ユーザー判断で削除。2026-09-06)
--
-- IMPORTANT: **表示名はテーマの言語(SYSTEM SETTING の OptionRowLanguage)に追従**する。
-- エンジンの Language=ja(Languages/*.ini)ではない。韓国語は画像が既にあり、
-- Languages/ko.ini が無くてもこの表だけで表示できる。
-- 韓国語名は「国・地域」と「未設定」だけ用意してある(**未検証。要レビュー**)。
-- 都道府県と米国の州は kor が空なので en にフォールバックする。
--
-- 全地域の保存・表示用マスター。既存プロフィールの所属エリアは言語で制限しない。
-- 2026-11-17: 新規登録の候補のみ_DDRRegister.luaで言語別に絞る。
-- 日本語はJP詳細、英語はUS詳細、韓国語は国・地域のみ。他国は国単位で選ぶ。
-- =============================================================

-- グループの並び。選択パネルのタブの順でもある。
AREA_GROUPS = {
	{ key = "CTY", jp = "国・地域",       en = "Country/Region", kor = "국가・지역" },
	{ key = "JP",  jp = "日本の都道府県", en = "Japan",          kor = "일본" },
	{ key = "US",  jp = "アメリカの州",   en = "USA",            kor = "미국" },
}

-- 未設定。**「国・地域」グループの先頭**に置く(開いてすぐ選べるように)。
AREA_UNSET = { key = "", jp = "未設定", en = "Not Set", kor = "미설정" }

AREA_LIST = {
	CTY = {
		AREA_UNSET,
		{ key = "CTY-JP", jp = "日本", en = "Japan", kor = "일본" },
		{ key = "CTY-HK", jp = "香港", en = "Hong Kong", kor = "홍콩" , short = "HKG" },
		{ key = "CTY-KR", jp = "韓国", en = "Korea", kor = "한국" },
		{ key = "CTY-TW", jp = "台湾", en = "Taiwan", kor = "대만" },
		{ key = "CTY-TH", jp = "タイ", en = "Thailand", kor = "태국" },
		{ key = "CTY-SG", jp = "シンガポール", en = "Singapore", kor = "싱가포르" , short = "SGP" },
		{ key = "CTY-PH", jp = "フィリピン", en = "Philippines", kor = "필리핀" , short = "PHL" },
		{ key = "CTY-ID", jp = "インドネシア", en = "Indonesia", kor = "인도네시아" , short = "IDN" },
		{ key = "CTY-AU", jp = "オーストラリア", en = "Australia", kor = "호주" , short = "AUS" },
		{ key = "CTY-NZ", jp = "ニュージーランド", en = "New Zealand", kor = "뉴질랜드" , short = "NZL" },
		{ key = "CTY-CA", jp = "カナダ", en = "Canada", kor = "캐나다" },
		{ key = "CTY-US", jp = "アメリカ合衆国", en = "USA", kor = "미국" },
		{ key = "CTY-EU", jp = "ヨーロッパ", en = "Europe", kor = "유럽" },
		{ key = "CTY-OVERSEAS", jp = "海外", en = "Overseas", kor = "해외" },
	},
	JP = {
		{ key = "JP-01", jp = "北海道", en = "Hokkaido" },
		{ key = "JP-02", jp = "青森県", en = "Aomori" },
		{ key = "JP-03", jp = "岩手県", en = "Iwate" },
		{ key = "JP-04", jp = "宮城県", en = "Miyagi" },
		{ key = "JP-05", jp = "秋田県", en = "Akita" },
		{ key = "JP-06", jp = "山形県", en = "Yamagata" },
		{ key = "JP-07", jp = "福島県", en = "Fukushima" },
		{ key = "JP-08", jp = "茨城県", en = "Ibaraki" },
		{ key = "JP-09", jp = "栃木県", en = "Tochigi" },
		{ key = "JP-10", jp = "群馬県", en = "Gunma" },
		{ key = "JP-11", jp = "埼玉県", en = "Saitama" },
		{ key = "JP-12", jp = "千葉県", en = "Chiba" },
		{ key = "JP-13", jp = "東京都", en = "Tokyo" },
		{ key = "JP-14", jp = "神奈川県", en = "Kanagawa" },
		{ key = "JP-15", jp = "新潟県", en = "Niigata" },
		{ key = "JP-16", jp = "富山県", en = "Toyama" },
		{ key = "JP-17", jp = "石川県", en = "Ishikawa" },
		{ key = "JP-18", jp = "福井県", en = "Fukui" },
		{ key = "JP-19", jp = "山梨県", en = "Yamanashi" },
		{ key = "JP-20", jp = "長野県", en = "Nagano" },
		{ key = "JP-21", jp = "岐阜県", en = "Gifu" },
		{ key = "JP-22", jp = "静岡県", en = "Shizuoka" },
		{ key = "JP-23", jp = "愛知県", en = "Aichi" },
		{ key = "JP-24", jp = "三重県", en = "Mie" },
		{ key = "JP-25", jp = "滋賀県", en = "Shiga" },
		{ key = "JP-26", jp = "京都府", en = "Kyoto" },
		{ key = "JP-27", jp = "大阪府", en = "Osaka" },
		{ key = "JP-28", jp = "兵庫県", en = "Hyogo" },
		{ key = "JP-29", jp = "奈良県", en = "Nara" },
		{ key = "JP-30", jp = "和歌山県", en = "Wakayama" },
		{ key = "JP-31", jp = "鳥取県", en = "Tottori" },
		{ key = "JP-32", jp = "島根県", en = "Shimane" },
		{ key = "JP-33", jp = "岡山県", en = "Okayama" },
		{ key = "JP-34", jp = "広島県", en = "Hiroshima" },
		{ key = "JP-35", jp = "山口県", en = "Yamaguchi" },
		{ key = "JP-36", jp = "徳島県", en = "Tokushima" },
		{ key = "JP-37", jp = "香川県", en = "Kagawa" },
		{ key = "JP-38", jp = "愛媛県", en = "Ehime" },
		{ key = "JP-39", jp = "高知県", en = "Kochi" },
		{ key = "JP-40", jp = "福岡県", en = "Fukuoka" },
		{ key = "JP-41", jp = "佐賀県", en = "Saga" },
		{ key = "JP-42", jp = "長崎県", en = "Nagasaki" },
		{ key = "JP-43", jp = "熊本県", en = "Kumamoto" },
		{ key = "JP-44", jp = "大分県", en = "Oita" },
		{ key = "JP-45", jp = "宮崎県", en = "Miyazaki" },
		{ key = "JP-46", jp = "鹿児島県", en = "Kagoshima" },
		{ key = "JP-47", jp = "沖縄県", en = "Okinawa" },
	},
	US = {
		{ key = "US-AL", en = "Alabama"  },
		{ key = "US-AK", en = "Alaska"  },
		{ key = "US-AZ", en = "Arizona"  },
		{ key = "US-AR", en = "Arkansas"  },
		{ key = "US-CA", en = "California"  },
		{ key = "US-CO", en = "Colorado"  },
		{ key = "US-CT", en = "Connecticut"  },
		{ key = "US-DE", en = "Delaware"  },
		{ key = "US-DC", en = "District of Columbia" , short = "DC" },
		{ key = "US-FL", en = "Florida"  },
		{ key = "US-GA", en = "Georgia"  },
		{ key = "US-HI", en = "Hawaii"  },
		{ key = "US-ID", en = "Idaho"  },
		{ key = "US-IL", en = "Illinois"  },
		{ key = "US-IN", en = "Indiana"  },
		{ key = "US-IA", en = "Iowa"  },
		{ key = "US-KS", en = "Kansas"  },
		{ key = "US-KY", en = "Kentucky"  },
		{ key = "US-LA", en = "Louisiana"  },
		{ key = "US-ME", en = "Maine"  },
		{ key = "US-MD", en = "Maryland"  },
		{ key = "US-MA", en = "Massachusetts"  },
		{ key = "US-MI", en = "Michigan"  },
		{ key = "US-MN", en = "Minnesota"  },
		{ key = "US-MS", en = "Mississippi"  },
		{ key = "US-MO", en = "Missouri"  },
		{ key = "US-MT", en = "Montana"  },
		{ key = "US-NE", en = "Nebraska"  },
		{ key = "US-NV", en = "Nevada"  },
		{ key = "US-NH", en = "New Hampshire"  },
		{ key = "US-NJ", en = "New Jersey"  },
		{ key = "US-NM", en = "New Mexico"  },
		{ key = "US-NY", en = "New York"  },
		{ key = "US-NC", en = "North Carolina" , short = "NC" },
		{ key = "US-ND", en = "North Dakota"  },
		{ key = "US-OH", en = "Ohio"  },
		{ key = "US-OK", en = "Oklahoma"  },
		{ key = "US-OR", en = "Oregon"  },
		{ key = "US-PA", en = "Pennsylvania"  },
		{ key = "US-RI", en = "Rhode Island"  },
		{ key = "US-SC", en = "South Carolina" , short = "SC" },
		{ key = "US-SD", en = "South Dakota"  },
		{ key = "US-TN", en = "Tennessee"  },
		{ key = "US-TX", en = "Texas"  },
		{ key = "US-UT", en = "Utah"  },
		{ key = "US-VT", en = "Vermont"  },
		{ key = "US-VA", en = "Virginia"  },
		{ key = "US-WA", en = "Washington"  },
		{ key = "US-WV", en = "West Virginia"  },
		{ key = "US-WI", en = "Wisconsin"  },
		{ key = "US-WY", en = "Wyoming"  },
	},
}

-- 旧データ(数値)を新しいキーへ。文字列ならそのまま。
function MigrateAreaValue(v)
	if type(v) == "string" then return v end
	local n = tonumber(v)
	if n == nil or n <= 0 then return "" end
	if n >= 1 and n <= 47 then return string.format("JP-%02d", n) end
	if n == 48 then return "CTY-OVERSEAS" end
	return ""   -- 49(奈多)とそれ以外
end

-- キー -> 1 件の定義。見つからなければ nil。
function AreaEntryByKey(key)
	key = MigrateAreaValue(key)
	if key == "" then return AREA_UNSET end
	for _, g in ipairs(AREA_GROUPS) do
		for _, e in ipairs(AREA_LIST[g.key]) do
			if e.key == key then return e end
		end
	end
	return nil
end

-- 表示名。テーマの言語(jp_ / en_ / kor_)に追従し、無ければ en にフォールバック。
function AreaLangKey()
	local l = (type(Language) == "function") and Language() or "en_"
	if l == "jp_" then return "jp" end
	if l == "kor_" then return "kor" end
	return "en"
end

-- 表示幅の分岐用: 文字列に全角(かな・漢字・ハングル等、U+3000 以上)が含まれるか。
-- 所属エリア名の maxwidth / zoom は**テーマの言語ではなく文字列の中身**で決める
-- (日本語表示でも米国の州は英語名で出るため)。
function AreaTextIsWide(text)
	if type(text) ~= "string" then return false end
	-- Lua 5.1 には utf8 ライブラリが無いので UTF-8 の先頭バイトで判定する。
	-- 0xE0 以上 = 3 バイト以上の文字 = U+0800 以上。エリア名に出るのはかな・漢字・ハングル・
	-- 全角記号だけなので、これで「全角かどうか」と一致する。
	for i = 1, #text do
		if text:byte(i) >= 0xE0 then return true end
	end
	return false
end

function AreaNameOf(e)
	if type(e) ~= "table" then return "" end
	local lang = AreaLangKey()
	return e[lang] or e.en or e.jp or ""
end

-- 狭い表示場所(ログイン画面・SONG INFORMATION など)で使う略称。
-- IMPORTANT: **一覧と選択パネルではフルネームを使う**(探すときに必要なため)。
-- 略称は「その地域で一般的な表記」に限る。
--   米国の州 … **英名が 14 文字以上のものだけ** USPS の 2 文字コード(DC / NC / SC)。
--              13 文字以下(Massachusetts / New Hampshire まで)はフルネームで出す(2026-09-06 ユーザー判断。
--              ログイン画面の枠 100px に、字幅を詰めた _hgpgothice-italic 32px で収まる限界)
--   国・地域 … 2026-11-17: 枠に収まるため、各言語のフル表記を使う。
--   都道府県 … 付けない(日本語 3〜4 文字 / 英語も最長 9 文字で収まる)
-- 言語に依らない記号なので short は 1 つだけ持つ。
function AreaShortNameOf(e)
	if type(e) ~= "table" then return "" end
	if type(e.key) == "string" and e.key:match("^CTY%-") then return AreaNameOf(e) end
	return e.short or AreaNameOf(e)
end

function GetAreaShortName(value)
	local e = AreaEntryByKey(value)
	if e == nil or e.key == "" then return "" end
	return AreaShortNameOf(e)
end

-- 保存値(キー文字列 または 旧数値)-> 表示名。
function GetAreaName(value)
	local e = AreaEntryByKey(value)
	if e == nil then return "" end
	if e.key == "" then return "" end   -- 未設定は空文字(呼び出し側が出し分ける)
	return AreaNameOf(e)
end

-- 旧 API。数値でも文字列でも受ける(ScoreDisplay が GetBirthYear() の数値を渡す経路がある)。
function GetRegionNameByID(id)
	return GetAreaName(id)
end
