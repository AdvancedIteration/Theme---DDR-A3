-- =============================================================
-- カテゴリボタンの見た目(共通の数値)
-- 置き場所: Graphics\MusicWheelItem\CategoryStyle.lua
--
-- 使う側:
--   選曲ホイール … Graphics\MusicWheelItem Custom NormalPart.lua
--   コース/段位  … BGAnimations\_CourseWheel.lua
--
-- 絵はエンジンの ModeMenu が使う Graphics\MusicWheelItem Sort ColorPart\ を流用する。
-- 数値を変えると両方の画面に同時に効く(片方だけ古くならないよう、ここに集約する)。
-- =============================================================

local M = {
	COLUMN_X      = 235,   -- 左右に振り分ける幅
	BUTTON_Y      = -8,    -- ボタンの縦位置
	BUTTON_ZOOM   = 1.65,  -- ボタンの倍率
	HIGH_ZOOM     = 1.62,  -- カーソル時の光りものの倍率
	HIGH_Y        = -8,
	TEXT_ZOOM     = 1.5,
	TEXT_ZOOM_JP  = 1.8,
	TEXT_MAXWIDTH = 240,
	FONT          = "MusicWheelItem GroupNames",

	-- 選択中のボタンの両脇に出す矢印(フォルダバーと同じ _shared/*_cursor.png)。
	-- バー側は zoom 1.8 の中に x=287 / zoom 0.85 / 振れ幅 12 で置いてあるので、
	-- 等倍の枠に合わせて 1.8 倍した値にしてある。
	CURSOR_X      = 271,
	CURSOR_ZOOM   = 1.53,
	CURSOR_MAG    = 22,
	CURSOR_PERIOD = 0.8,

	-- ---- 文字の代わりにロゴを出すカテゴリ(2026-09-20 ユーザー指定)-------------
	-- 本家は DDR SELECTION のボタンだけ専用ロゴで、**ボタンより少しはみ出す**。
	-- ここに足せば 選曲ホイール / コース・段位 / ↔ ポップアップ の 3 か所に同時に効く。
	--   キー   … カテゴリの内部名(Scripts/04 DanSelect.lua の CATEGORY_ITEMS)
	--   値     … Graphics/ からの相対パス(拡張子なし)
	LOGO_OF = {
		CatSelection = "MusicWheelItem/selectionfolder",
	},

	-- ロゴの**描画幅**(縦は比率を保つ)。ボタンより少し大きくしてはみ出させる。
	-- IMPORTANT: 単位は「項目の中の座標」。ボタンは 312px の絵を BUTTON_ZOOM(1.65)で
	--   描くので実寸 514.8。LOGO_W はそれより少し大きい値にする。
	--   ポップアップだけボタンが別の絵(TAB.png 176px)なので POPUP_LOGO_W を分けてある。
	LOGO_W        = 410,   -- 546 の 75%(2026-09-20 の実機でユーザー指定。80% = 437 は少し大きかった)
	LOGO_Y        = -8,    -- BUTTON_Y と同じ
	POPUP_LOGO_W  = 140,   -- 187 の 75%(同上)
}

function M.Texture(name)
	return THEME:GetPathG("", "MusicWheelItem Sort ColorPart/" .. Model() .. name)
end

-- Latin capitals share the Korean cap height and baseline in Korean categories.
function M.DisplayTextZoom()
	return type(Language) == "function" and Language() == "jp_" and M.TEXT_ZOOM_JP or M.TEXT_ZOOM
end

function M.DisplayFont()
	if type(Language) == "function" and Language() == "jp_" then
		return "Japanese/_dfheiseigothic-w9 category bold 20px"
	end
	if type(Language) == "function" and Language() == "kor_" then
		return "Korean/_ddrkorean mixed 20px"
	end
	return M.FONT
end

-- 表示名。Languages の [MusicWheel] CustomItem<名前>Text を引く。
function M.Label(name)
	local ok, s = pcall(function()
		return THEME:GetString("MusicWheel", "CustomItem" .. tostring(name) .. "Text")
	end)
	if ok and type(s) == "string" and s ~= "" then return s end
	return tostring(name)
end

-- 画面に出す文字(2026-09-23)。ゲーム開始後に選んだ言語に追従する(Scripts/04 LangStr.lua)。
-- IMPORTANT: **判定には使わない。** 判定(IsOpenLabel / LogoPathForLabel)はエンジンの言語の Label で行う
function M.DisplayLabel(name)
	if type(ThemeLStr) == "function" then
		local ok, s = pcall(ThemeLStr, "MusicWheel", "CustomItem" .. tostring(name) .. "Text")
		if ok and type(s) == "string" and s ~= "" then return s end
	end
	return M.Label(name)
end

-- 「いま開いているカテゴリ」かどうかを**表示名**で判定する。
--
-- ホイールの項目には内部名が届かず、渡ってくるのは params.Label(= 表示名)だけ
-- なので、開いているカテゴリの表示名を作って突き合わせる。どちらも
-- Languages の同じキーから来るので必ず一致する。
--
-- 開いているカテゴリは本家と同じく**隠さずに選択中の色を付ける**
-- (2026-09-05。Scripts/04 DanSelect.lua の CustomWheelItems も参照)。
function M.IsOpenLabel(text)
	if type(text) ~= "string" or text == "" then return false end
	-- 新レベルソート(ScreenSelectLevel)の自前ホイールでは開いているのは常に「レベルから選ぶ」
	-- (GAMESTATE のソートは前の画面のまま。→ Scripts/07 LevelSortAll.lua)
	-- 自前の ModeMenu(ソートボタンだけの状態)では入ってきたときのカテゴリに色を付ける(MODEMENU_OPEN_CATEGORY)
	if LEVEL_WHEEL_SETTING == true then return text == M.Label(MODEMENU_OPEN_CATEGORY or CUSTOM_SONG_CATEGORY or "CatLevel") end
	if type(CurrentCategoryName) ~= "function" then return false end
	local open = CurrentCategoryName()
	if open == nil then return false end
	return text == M.Label(open)
end

-- カテゴリの内部名 -> ロゴのパス(無ければ nil)。
-- IMPORTANT: optional(第 3 引数 true)で引く。**存在しないパスを非 optional で引くと起動が止まる。**
function M.LogoPath(name)
	local rel = name and M.LOGO_OF[name]
	if not rel then return nil end
	local ok, p = pcall(function() return THEME:GetPathG("", rel, true) end)
	if ok and type(p) == "string" and p ~= "" then return p end
	return nil
end

-- 表示名 -> ロゴのパス。選曲ホイールは内部名が届かず params.Label(表示名)しか来ないので、
-- IsOpenLabel と同じく **同じ対訳から作った表示名**で突き合わせる(必ず一致する)。
function M.LogoPathForLabel(text)
	if type(text) ~= "string" or text == "" then return nil end
	for name in pairs(M.LOGO_OF) do
		if text == M.Label(name) then return M.LogoPath(name) end
	end
	return nil
end

return M
