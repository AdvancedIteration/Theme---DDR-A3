-- 新レベルソート(ScreenSelectLevel)の out トランジション。選曲画面(ScreenSelectMusic out.lua)と同じ。
-- ここで積んだ tween の長さが「次の画面が読み込まれるまでの間」になる。
local NORMAL_SECONDS   = 2     -- 曲を決定したとき(決定演出の尺)
-- カテゴリ / ↔ ポップアップで別の画面へ移るとき(並び替えの延長)。
-- IMPORTANT: Sounds/MusicWheel sort.ogg(0.63 秒)より短くしない(鳴っている途中で切れる)
local CATEGORY_SECONDS = 0.7
local INTRO_SECONDS = 0.8   -- DDR SELECTIONの導入ムービー。決定音が鳴り切る時間は確保する。

local function HasIntroMovie()
	if type(DDRSelectionIntroMovie) ~= "function" then return false end
	if type(DDRSelectionDetect) == "function" then pcall(DDRSelectionDetect) end
	local ok, m = pcall(DDRSelectionIntroMovie)
	return ok and m ~= nil
end

return Def.ActorFrame{
	StartTransitioningCommand=function(s)
		local quick = (SELECT_MUSIC_QUICK_OUT == true)
		SELECT_MUSIC_QUICK_OUT = nil   -- 一度きり
		local sec = NORMAL_SECONDS
		if SELECTION_COURSE_PLAYING then sec = 0
		elseif quick then sec = CATEGORY_SECONDS elseif HasIntroMovie() then sec = INTRO_SECONDS end
		SELECTION_COURSE_PLAYING = nil
		s:sleep(sec)
	end,
};
