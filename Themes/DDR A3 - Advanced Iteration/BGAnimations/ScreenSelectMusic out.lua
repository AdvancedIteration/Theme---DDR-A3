-- 選曲画面の out トランジション。
-- ここで積んだ tween の長さがそのまま「次の画面が読み込まれるまでの間」になる
-- (エンジンは StartTransitioning の直後に GetTweenTimeLeft() で尺を測る)。

-- 曲を決定したとき。決定演出の尺に合わせた従来値。
local NORMAL_SECONDS = 2

-- CATEGORY : カテゴリから コース/段位 の画面へ移るとき。
-- あちらは画面遷移ではなく「並び替えの延長」として見せているため、
-- 決定演出ぶんの 2 秒を挟むと明らかに待たされて見える(実機で指摘あり)。
-- 合図は SELECT_MUSIC_QUICK_OUT(ScreenSelectMusic decorations/InputHandler.lua が立てる)。
--
-- IMPORTANT: **Sounds/MusicWheel sort.ogg の長さ(0.63 秒)より短くしない。**
-- 画面が切り替わると鳴っている途中の音が切れる。0.25 秒にしたら
-- 並び替え音が鳴らなくなった(実機で指摘あり)。
local CATEGORY_SECONDS = 0.7

-- INTRO : DDR SELECTION の導入ムービーがある曲(→ docs/ddr-selection.md「導入ムービー」)。
-- 決定してすぐ動画を始めたいので、決定演出の 2 秒を待たない(2026-09-20 ユーザー指定)。
-- IMPORTANT: **決定音 Sounds/Common start.ogg(0.71 秒)より短くしない。**
-- CATEGORY_SECONDS と同じ理由で、画面が切り替わると鳴っている途中の音が切れる。
local INTRO_SECONDS = 0.8

-- 導入ムービーが出る曲か。Scripts が古い / 素材が無い / DDR SELECTION でない なら false
local function HasIntroMovie()
	if type(DDRSelectionIntroMovie) ~= "function" then return false end
	-- この時点で曲は決定済み・ソートは Preferred なので、ここで判定し直してよい
	if type(DDRSelectionDetect) == "function" then pcall(DDRSelectionDetect) end
	local ok, m = pcall(DDRSelectionIntroMovie)
	return (ok and m ~= nil)
end

return Def.ActorFrame{
	StartTransitioningCommand=function(s)
		local quick = (SELECT_MUSIC_QUICK_OUT == true)
		SELECT_MUSIC_QUICK_OUT = nil   -- 一度きり。持ち越して曲決定を早めない
		local sec = NORMAL_SECONDS
		if quick then
			sec = CATEGORY_SECONDS
		elseif HasIntroMovie() then
			sec = INTRO_SECONDS
		end
		s:sleep(sec)
	end,
};
