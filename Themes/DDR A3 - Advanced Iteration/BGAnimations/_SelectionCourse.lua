-- ScreenSelectLevelの子として既存コース／段位UIを読み込む。一度だけ受け取る設定。
local cfg = SELECTION_COURSE_CONFIG
SELECTION_COURSE_CONFIG = nil
if type(cfg) ~= "table" then error("[SelectionCourse] 設定がありません") end
local chunk, err = loadfile(THEME:GetPathB("", "_CourseWheel"))
if not chunk then error("[SelectionCourse] " .. tostring(err)) end
-- 動的ロードは画面ロード時のLoadingScreenが無い。フッター等にも画面名を明示する。
local ok, result = xpcall(function()
	return lua.RunWithThreadVariables(function() return chunk(cfg) end, { LoadingScreen = cfg.ScreenName })
end, debug.traceback)
if not ok then
	Trace("[SelectionCourse] module failed: " .. tostring(result))
	error(result)
end
result.Name = "CourseView"
return result
