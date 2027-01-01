-- =============================================================
-- フォルダ見出しの表示文字
-- 置き場所: Graphics\MusicWheelItem\SectionName.lua
--
-- SectionCollapsed / SectionExpanded の両方から使う。分けて書くと片方だけ
-- 直してもう片方が古いまま、という食い違いが起きるためここに集約する。
--
-- 使う側:
--   local chunk = loadfile(THEME:GetPathG("","MusicWheelItem/SectionName.lua"))
--   local SectionDisplayName = chunk and chunk() or function(g) return tostring(g or "") end
--   self:settext(SectionDisplayName(params.Text))
--   SectionDisplayName.ApplyColor(self, params)        -- 閉じているフォルダ
--   SectionDisplayName.ApplyColor(self, params, true)  -- 開いているフォルダ(どのソートでも黒)
--
-- IMPORTANT: 戻り値は **呼べるテーブル**(__call)。従来どおり関数として呼べるうえ、
--   `.ApplyColor` のような付属の関数を持てる。**色は 2 か所(SectionCollapsed /
--   SectionExpanded)で使うので、判定も色もここに 1 つだけ置く。**
-- =============================================================

local LEVEL_PREFIX = "LEVEL SORT "   -- レベルソートの見出し("15" → "LEVEL SORT 15")
local TITLE_PREFIX = "MUSIC SORT "   -- 曲名ソートの見出し("A" → "MUSIC SORT A")
local BPM_PREFIX   = "BPM SORT "     -- BPM ソートの見出し("140-159" -> "BPM SORT 140 ～")
local RANK_PREFIX  = "CLEAR RANK "   -- クリアランクソートの見出し(" AAA x 3" -> "CLEAR RANK AAA x 3")
-- IMPORTANT: 使うのは **U+FF5E(～ 全角チルダ)**。**U+301C(波ダッシュ)ではない。**
--   見出しフォント `Japanese/_dfghsgothic-w9 20px` は U+007E(~) しか持たず、import 先の
--   `Japanese/_dfheiseigothic-w9 black 20px` が **U+FF5E** を持つ。**U+301C はどちらにも無い**ので、
--   使うと `Common default` へフォールバックして**濁点のような字が下に付く**
--   (2026-09-09 に実機で発生)。`docs/fonts-extra-chars.txt` は「入れる予定の一覧」であって、
--   **生成後のフォントの中身は ini の Line を見て確かめること。**
-- 半角スペース + ～ で本家の表記に合わせる(2026-09-09 ユーザー指定)。
local BPM_SUFFIX   = " ～"
local NOT_APPLICABLE_TEXT = "HOW TO PLAY"

local function NotApplicableName()
	local ok, s = pcall(function() return THEME:GetString("Sort", "NotAvailable") end)
	if ok and type(s) == "string" and s ~= "" then return s end
	return nil
end

-- 曲名ソートで「英数字で始まらない曲」が入るフォルダの名前。
-- エンジンが [Sort] Other の対訳を使う(日本語は「その他」)。
local function OtherName()
	local ok, s = pcall(function() return THEME:GetString("Sort", "Other") end)
	if ok and type(s) == "string" and s ~= "" then return s end
	return nil
end

-- ジャンルソートの見出し(2026-09-30。→ docs/genre-preset.md)
-- IMPORTANT: simfile の #GENRE は**日本語のキー 1 つに固定**し(エンジンがフォルダ分けに使う文字列なので
--   言語ごとに変えるとフォルダが揃わなくなる)、表示だけをここで言語に追従させる。
--   言語は ThemeLangIni()(Scripts/04 LangStr.lua。ゲーム開始後に選んだ言語)。
--   固有名詞(ひなビタ♪ / バンめし♪ / U.M.U×BEMANI / FOR MUSIC GAMERS / Dancemania)は表に無い = 全言語そのまま。
--   英語は本家 A3 の英語版の表記(JAPANESE POPS / POPULAR SONGS / Anime & Game / TOUHOU arrange / Variety /
--   TOKIMEKI IDOL / How to play)。韓国語は本家の一次情報が無いので、英語版が英字のままの行は英字、
--   一般名詞だけ韓国語(2026-09-30 ユーザー確定)。
local GENRE_NAMES = {
	["J-POP"]          = { en = "JAPANESE POPS",  ko = "JAPANESE POPS" },
	["洋楽"]           = { en = "POPULAR SONGS",  ko = "POPULAR SONGS" },
	["アニメ・ゲーム"] = { en = "Anime & Game",   ko = "애니메이션 & 게임" },
	["東方アレンジ"]   = { en = "TOUHOU arrange", ko = "동방 어레인지" },
	["バラエティ"]     = { en = "Variety",        ko = "버라이어티" },
	["ボーカロイド"]   = { en = "VOCALOID",       ko = "보컬로이드" },
	["ときめきアイドル"] = { en = "TOKIMEKI IDOL", ko = "TOKIMEKI IDOL" },
	["遊び方"]         = { en = "How to play",    ko = "플레이 방법" },
}
-- #GENRE を持たない曲(DDR オリジナル等 760 曲)はエンジンが [Sort] NotAvailable(「該当なし」)の
-- フォルダに入れる。ジャンルソートではその見出しをこの文字にする(言語別)。
local GENRE_NONE_TEXT = { ja = "DDR オリジナル", en = "DDR ORIGINAL", ko = "DDR ORIGINAL" }

local function GenreDisplayName(group)
	local lang = "ja"
	pcall(function() if type(ThemeLangIni) == "function" then lang = ThemeLangIni() end end)
	local na = NotApplicableName()
	if group == "" or (na ~= nil and group == na) then
		return GENRE_NONE_TEXT[lang] or GENRE_NONE_TEXT.ja
	end
	local t = GENRE_NAMES[group]
	if t == nil or lang == "ja" then return group end
	return t[lang] or t.en or group
end

-- レベルソートで「その難易度の譜面を持たない曲」が入るフォルダの名前。
-- エンジンが [Sort] NotAvailable の対訳を使う(日本語は「該当なし」)。
local function SectionDisplayName(group, params)
	group = tostring(group or "")
	-- 初回復元でもデータを組んだ画面のカテゴリを優先する。共有変数は他画面の準備でも変わる。
	local category = params and params.CustomSongCategory
		or (LEVEL_WHEEL_SETTING == true and CUSTOM_SONG_CATEGORY or nil)
	if category == "CatEvent" and EVENT_SORT_ENABLE then return EventTitle(group) or group end
	if category == "CatPickup" then return PickupDescription(group) or group end
	if category == "Course" then return group end
	if category == "CatSelection" then return SongAttributes.GetGroupName(group) end
	if category == "CatGenre" then return GenreDisplayName(group) end
	if category == "CatTitle" then return TITLE_PREFIX .. group end
	if category and RANK_SORT_ENABLE and RankSortPlayer(category) then
		return group == "NO PLAY" and group or (RANK_PREFIX .. group)
	end
	if category == "CatVersion" then
		local name = SongAttributes.GetGroupName(group)
		-- 分類・並びは生グループ名のまま。DDRシリーズの番号は表示だけ外す。
		if DDRGroupParts(group) then
			return DDRGroupLabel(name)
		end
		return name
	end
	if category == "CatBpm" then
		local n = string.match(group, "%d+")
		return n and (BPM_PREFIX .. tostring(tonumber(n)) .. BPM_SUFFIX) or group
	end
	-- 新レベルソート(ScreenSelectLevel)のフォルダ名はレベルの数字(GAMESTATE のソートは前の画面のまま)
	-- IMPORTANT: LEVEL_SORT_ACTIVE ではなく LEVEL_WHEEL_SETTING(自前ホイールが Set を流している間だけ true)を見る。
	--   LEVEL_SORT_ACTIVE は選曲画面の On まで残るので、事前準備された選曲画面の見出しまで巻き込む
	if category == "CatLevel" and string.match(group, "^%d+$") then
		return LEVEL_PREFIX .. tostring(tonumber(group))
	end
	local sort = tostring(GAMESTATE:GetSortOrder())

	if string.find(sort, "Meter") then
		-- レベルソートのフォルダ名は "01" "15" のような数字
		if string.match(group, "^%d+$") then
			return LEVEL_PREFIX .. tostring(tonumber(group))
		end
		local na = NotApplicableName()
		if na ~= nil and group == na then
			return NOT_APPLICABLE_TEXT
		end
	end

	if sort == "SortOrder_Title" then
		-- 曲名ソートのフォルダ名はエンジンが "A"〜"Z" / "0-9" / [Sort] Other の 3 種に分ける
		-- (SM5 SongUtil::GetSectionNameFromSongAndSort と同じ)。レベルソートと同じ書式にする。
		-- IMPORTANT: 末尾の SongAttributes.GetGroupName(group) より前に置くこと。
		-- 後ろだと素の "A" が先に返って何も変わらない。
		if string.match(group, "^[A-Za-z]$") then
			return TITLE_PREFIX .. string.upper(group)
		end
		if group == "0-9" then
			return TITLE_PREFIX .. group
		end
		-- IMPORTANT: レベルソートの「該当なし」は対訳(THEME:GetString)で来るが、
		-- 曲名ソートの「その他」はエンジンがリテラル "Other" を返す実装の可能性がある
		-- (SM5 の SongUtil::GetSectionNameFromSongAndSort は SORT_TITLE 側だけ対訳を使わない)。
		-- どちらでも拾えるように両方見る。
		local other = OtherName()
		if group == "Other" or (other ~= nil and group == other) then
			-- 対訳があれば日本語(「その他」)を優先する。リテラル "Other" が
			-- 来ても対訳側に置き換わるので、表示言語が混ざらない。
			return TITLE_PREFIX .. (other or group)
		end
	end

	-- BPM ソート(2026-09-09 ユーザー指定)。
	-- 従来のエンジンホイール向け。自前BPMは上のCatBpm分岐とBpmSortBuildで10刻みに分類する。
	-- IMPORTANT: **本家は 10 単位だが、エンジンホイールの区切りは Lua から変えられない**
	-- (現行は 110〜200 が 10 単位、その上が 250 / 300 と粗い)。よって**表記だけ**
	-- `MUSIC SORT A` / `LEVEL SORT 15` に揃える。→ docs/category.md
	-- IMPORTANT: **エンジンが返す生の見出しは "060-079" / "140-159" 形式**
	-- (3 桁ゼロ詰め・**20 単位**。2026-09-09 に実機ログで確定)。**本家の 10 単位ではない。**
	-- 形が変わっても壊れないよう、**最初に現れた数字だけ**を取り出して組み立てる。
	-- 空文字が来ることもある(その場合は下の従来経路に落ちる)。
	if sort == "SortOrder_BPM" then
		local n = string.match(group, "%d+")
		if n ~= nil then return BPM_PREFIX .. tostring(tonumber(n)) .. BPM_SUFFIX end
		-- 数字が無い(「その他」等)ときは従来どおり
		return SongAttributes.GetGroupName(group)
	end

	if sort == "SortOrder_Genre" then
		return GenreDisplayName(group)
	end

	if sort == "SortOrder_Group" then
		-- フォルダ名の頭の "01 - " を落とす
		return (string.gsub(SongAttributes.GetGroupName(group), "^%d%d? ?%- ?", ""))
	elseif sort == "SortOrder_TopGrades" then
		-- クリアランクソート(2026-09-09 ユーザー指定)。他のソートと同じ書式にそろえる。
		-- エンジンの生の見出しは SM5 SongUtil::GetSectionNameFromSongAndSort の
		-- `"%4s x %d"`(OutFox.exe にも同じ書式文字列が 1 件。左が 4 桁詰めなので
		-- " AAA x 3" のように**先頭に空白が付く**)。ランクと譜面数を取り出して
		-- "CLEAR RANK AAA x 3" にする。**譜面数は落とさない**(同じランクでも数が違えば
		-- 別フォルダになるため。ユーザー判断)。AAAA は従来どおり AAA+ に言い換える。
		local g, n = string.match(group, "^%s*(%S+)%s*x%s*(%d+)%s*$")
		if g ~= nil then
			return RANK_PREFIX .. (string.gsub(g, "AAAA", "AAA+")) .. " x " .. n
		end
		-- 書式が違う見出し(未プレイの曲が入るフォルダ等)は接頭辞だけ付けて素通し。
		-- 空の見出しが来ることもある(BPM ソートで実機確認済み)ので、そのときは空のまま。
		if string.match(group, "^%s*$") then return "" end
		return RANK_PREFIX .. (string.gsub(string.gsub(group, "AAAA", "AAA+"), "^%s+", ""))
	end

	return SongAttributes.GetGroupName(group)
end


-- =============================================================
-- 見出しの色
-- =============================================================
-- DDR SELECTION(`SortOrder_Preferred`)のフォルダだけ、本家に合わせて**金のグラデーション**。
-- **上が濃く下が明るい**(2026-09-23 ユーザー指定で上下を入れ替えた)。値は実機で追い込む。
--
-- IMPORTANT: 色の規則(2026-09-26 ユーザー指定で「開いているフォルダは全ソートで黒」に拡張。
--   下の 2026-09-23 の版を訂正):
--   **決定して開いているフォルダ(SectionExpanded)はどのソートでも黒**
--   (選択中の色の帯 = 水色/黄色 の上に白文字だと読めない。本家も黒)。
--   閉じているフォルダは DDR SELECTION なら金グラデ(カーソルが当たっていても金)、
--   DDR SELECTION 以外のソートは従来どおり白。
local GOLD_TOP    = color("#C98A16")   -- 上端(濃い)
local GOLD_BOTTOM = color("#FFF4B0")   -- 下端(明るい)
local OPEN_COLOR  = color("#000000")   -- DDR SELECTION で開いているフォルダの見出し
local PLAIN       = color("#FFFFFF")   -- それ以外の見出し(従来どおり)

-- IMPORTANT: **見出しのアクターは使い回される**ので、金にしたら白へ戻す道も必ず要る
--   (戻さないと、一度 DDR SELECTION を開いた後に他のソートの見出しまで金のままになる)。
-- IMPORTANT: `diffuse` は上下とも同じ色にするので、**先に diffuse、後から diffusetopedge**
--   の順で呼ぶ(→ docs/dan-options.md の GRADE の文字色と同じ作法)。
-- actor   … 見出しの BitmapText
-- params  … Set の params(`HasFocus` を見る)。省略 / nil なら「未選択」とみなす
-- opened  … true なら開いているフォルダ(SectionExpanded)= どのソートでも黒
local function ApplyColor(actor, params, opened)
    if actor == nil then return end
    -- 開いている(決定した)フォルダの見出しは、選択中の色の帯の上に乗るので
    -- どのソートでも黒文字にする(白では帯に埋もれて読めない。2026-09-26)。
    if opened then
        actor:diffuse(OPEN_COLOR)
        return
    end
    local selection = false
    pcall(function()
        if params and params.CustomSongCategory then
            selection = params.CustomSongCategory == "CatSelection"
        elseif LEVEL_WHEEL_SETTING == true then
            selection = CUSTOM_SONG_CATEGORY == "CatSelection"
        else
            selection = GAMESTATE:GetSortOrder() == "SortOrder_Preferred"
        end
    end)
    if selection then
        actor:diffuse(GOLD_BOTTOM)
        actor:diffusetopedge(GOLD_TOP)
    else
        actor:diffuse(PLAIN)
    end
end

-- 呼べるテーブルにして返す(従来の使い方はそのまま + ApplyColor が生える)。
local M = { ApplyColor = ApplyColor }
setmetatable(M, { __call = function(_, group, params) return SectionDisplayName(group, params) end })
return M
