local Sound

if (GAMESTATE:HasEarnedExtraStage() and GAMESTATE:IsExtraStage()) then
	Sound = THEME:GetPathS("ScreenEvaluation","Final")
else	
	Sound = THEME:GetPathS("ScreenEvaluation","Normal")
end

-- GALAXY : リザルトから次の選曲画面へ移るときの演出。→ Scripts/07 Galaxy.lua
--   FINAL → Extra  … ドアを閉じて DOOR_SECONDS 秒
--   Extra → Encore … 画面全体を白へフェード
-- どちらでもない回(通常プレー / 進出しなかった回 / 非 GALAXY)は 1 ミリも変わらない。
--
-- IMPORTANT: **絵はここでは描かない。** リザルトの次は選曲画面ではなく ScreenProfileSave を
--   経由し、その画面は演出を持たず背景動画をそのまま出す(2026-09-10 実機ログで確定)。
--   画面のレイヤーに覆いを置く限り、その 1 画面ぶんが必ず素で見える。
--   実体は常駐レイヤーの BGAnimations/_ScreenCover.lua。ここは合図を送り、尺を決めるだけ。
-- IMPORTANT: **合図を OnCommand で送ってはいけない。** out トランジションは画面が読み込まれた
--   時点で生成されるため、決定するずっと前に走ってしまう(既知の罠)。
-- IMPORTANT: 尺は根の StartTransitioningCommand に積んだ tween で決まる
--   (エンジンが StartTransitioning の直後に GetTweenTimeLeft() で測る)。

local DOOR_SECONDS  = 1.2    -- ドアが閉じ切ってから画面を渡すまで
local WHITE_SECONDS = 1.3    -- 白へフェードしてから画面を渡すまで
local OPEN_ON       = (type(LevelSortAllUse) == "function" and LevelSortAllUse())
	and "ScreenSelectLevel" or "ScreenSelectMusic" -- 実際の選曲画面に着いたら覆いが開く

local function Need(fn)
	if type(_G[fn]) ~= "function" then return false end
	local ok, v = pcall(_G[fn])
	return ok and v == true
end

return Def.ActorFrame {
	StartTransitioningCommand = function(s)
		DDRResultBackgroundHandoff = GetTimeSinceStart()
		if SkipExtraUsed then
			-- Skip確定後は選曲画面を待つEXTRA進出用カバーを開始しない。
			return
		elseif Need("GalaxyExtraDoorNeeded") then
			Trace("[Galaxy] Extra へドアで渡します(" .. tostring(DOOR_SECONDS) .. " 秒)")
			MESSAGEMAN:Broadcast("ScreenCover", { op = "close", kind = "door", openOn = OPEN_ON })
			s:sleep(DOOR_SECONDS)
		elseif Need("GalaxyEncoreWhiteNeeded") then
			Trace("[Galaxy] Encore へ白で渡します(" .. tostring(WHITE_SECONDS) .. " 秒)")
			MESSAGEMAN:Broadcast("ScreenCover", { op = "close", kind = "white", openOn = OPEN_ON })
			s:sleep(WHITE_SECONDS)
		else
			Trace("[Galaxy] リザルトの退場は従来どおり(演出なし)")
		end
	end,

	Def.Sound{
		File=Sound,
		OnCommand=function(s) s:sleep(2.4) end,
		OffCommand=function(s) s:play() end,
	};
};
