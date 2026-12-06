-- =============================================================
-- 通常コース 選択画面
-- 置き場所: BGAnimations\ScreenSelectCourse overlay\default.lua
--
-- 中身は段位認定と共通で、BGAnimations\_CourseWheel.lua にある。
-- ここはコース固有の設定を渡すだけ。
--
-- コース固有の点:
--   ・Coursesのグループをワイドバーとして表示(エンジン未対応のため自前処理)
--   ・Dan / Dan - バージョン名は段位として同じ一覧へ統合
--   ・グループ内は通常コース名順、段位は段位順
--   ・オプション画面は開いているフォルダに合わせて切り替える
--
-- 同じフォルダの stage.lua / info.lua / diff.lua は _CourseWheel から
-- 読まれている(段位画面もこれらを流用している)。
-- =============================================================

local CONFIG = {
	ScreenName      = "ScreenSelectCourse",
	GroupFolders    = COURSE_GROUP_ENABLE == true,
	Group           = nil,
	ExcludeGroup    = not COURSE_GROUP_ENABLE and "Dan" or nil,
	OptionsScreen   = "ScreenPlayerOptions",
	NextScreen      = "ScreenStageInformation",
	-- キャンセルはタイトルへ(選曲画面と同じ扱い)。
	-- カテゴリ「〜から選ぶ」で選曲画面へ移るのは MusicScreen 側。
	PrevScreen      = (type(Branch) == "table" and Branch.TitleMenu) and Branch.TitleMenu() or "ScreenTitleMenu",
	MusicScreen     = "ScreenSelectMusic",
	TrailDifficulty = "Difficulty_Medium",
	SortByDanRank   = false,
	LogTag          = "CourseSelect",
	-- CATEGORY : カテゴリ群の最後に出す「もう一方のコース種別」への入口
	CrossItem       = "Dan",
	-- CATEGORY : この画面自身の項目。一覧の最後に色付きで出す(選曲画面と同じ)
	SelfItem        = "Course",
	CrossScreen     = "ScreenSelectDan",
}

-- 読み込みに失敗しても画面を無反応にしないよう、理由をログへ出す。
local path = THEME:GetPathB("", "_CourseWheel")
local chunk, err = loadfile(path)
if not chunk then
	Trace("[CourseSelect] loadfile failed: " .. tostring(err))
	return Def.ActorFrame{}
end

local ok, result = pcall(chunk, CONFIG)
if not ok or type(result) ~= "table" then
	Trace("[CourseSelect] module failed: " .. tostring(result))
	return Def.ActorFrame{}
end

return result
