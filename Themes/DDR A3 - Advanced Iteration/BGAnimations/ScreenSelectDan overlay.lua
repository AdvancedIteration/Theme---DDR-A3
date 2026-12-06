-- =============================================================
-- 段位認定 選択画面
-- 置き場所: BGAnimations\ScreenSelectDan overlay.lua
--
-- 中身は通常コースと共通で、BGAnimations\_CourseWheel.lua にある。
-- ここは段位固有の設定を渡すだけ。
--
-- 段位固有の点:
--   ・Courses\Dan グループだけを出す
--   ・段位順に並べる(DanRankValue / Scripts\03 DanRecord.lua)
--   ・遊ぶ譜面は .crs 記載どおり = コース難易度 Medium の Trail
--     (→ docs/dan-select.md「意匠の移植で確定した事実」)
--   ・オプションは段位専用の ScreenPlayerOptionsDan(制限表現つき)
-- =============================================================

local CONFIG = {
	ScreenName      = "ScreenSelectDan",
	Group           = "Dan",
	ExcludeGroup    = nil,
	OptionsScreen   = "ScreenPlayerOptionsDan",
	NextScreen      = "ScreenStageInformation",
	-- キャンセルはタイトルへ(選曲画面と同じ扱い)。
	-- カテゴリ「〜から選ぶ」で選曲画面へ移るのは MusicScreen 側。
	PrevScreen      = (type(Branch) == "table" and Branch.TitleMenu) and Branch.TitleMenu() or "ScreenTitleMenu",
	MusicScreen     = "ScreenSelectMusic",
	TrailDifficulty = "Difficulty_Medium",
	SortByDanRank   = true,
	DiffMode        = "fixed",   -- 段位は CHALLENGE 固定
	LogTag          = "DanSelect",
	-- CATEGORY : カテゴリ群の最後に出す「もう一方のコース種別」への入口
	OptionLock      = true,   -- オプション制限の告知画像を出す
	CrossItem       = "Course",
	-- CATEGORY : この画面自身の項目。一覧の最後に色付きで出す(選曲画面と同じ)
	SelfItem        = "Dan",
	CrossScreen     = "ScreenSelectCourse",
}

-- 読み込みに失敗しても画面を無反応にしないよう、理由をログへ出す。
-- loadfile はエラーを投げず nil とメッセージを返すため、
-- そのまま呼ぶと「何も起きない空画面」になって原因が分からなくなる。
local path = THEME:GetPathB("", "_CourseWheel")
Trace("[DanSelect] module path = " .. tostring(path))

local chunk, err = loadfile(path)
if not chunk then
	Trace("[DanSelect] loadfile failed: " .. tostring(err))
	return Def.ActorFrame{}
end

local ok, result = pcall(chunk, CONFIG)
if not ok then
	Trace("[DanSelect] module error: " .. tostring(result))
	return Def.ActorFrame{}
end
if type(result) ~= "table" then
	Trace("[DanSelect] module returned " .. type(result) .. " (expected table)")
	return Def.ActorFrame{}
end

return result
