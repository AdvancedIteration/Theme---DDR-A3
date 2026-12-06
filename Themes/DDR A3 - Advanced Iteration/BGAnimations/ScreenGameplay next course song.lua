-- COURSE_MODE : コース中の曲間の「間」を作るファイル。
-- エンジンは曲が終わると、この BGAnimation を遷移として再生し、
-- このアニメーションが終わるまで次の曲の読み込みを待つ。
-- つまり、この sleep の長さがそのまま曲間の長さになる。
--
-- 【段位の2段hold】
--   段位は「BreakTime本体(DAN_BREAK_SECONDS)」→「演出フェーズ(DAN_OUTRO_SECONDS)」の
--   2段で待ってから曲をロードする。
--   ・ChangeCourseSongIn で、まず本体+演出の合計を仮に待つ(通常時のフォールバック)。
--   ・DanBreakToOutro を受けたら本体を打ち切り、演出フェーズ(DAN_OUTRO_SECONDS)だけ
--     待って曲ロード=ドア開きと一致させる。CourseTransition がカウント0/スキップで送る。
--   ・DanBreakSkip も本体打ち切りの合図(CourseTransition が DanBreakToOutro と共に送る)。
-- 通常コースは従来どおり COURSE_TRANSITION_SECONDS だけ待つ。
local COURSE_TRANSITION_SECONDS = 3.0

local t = Def.ActorFrame{}

t[#t+1] = Def.Actor{
	ChangeCourseSongInMessageCommand=function(s)
		if IsDanCourse() then
			-- フォールバック: 合図が来なくても本体+演出ぶんで必ず進む
			s:finishtweening():sleep((DAN_COUNT_START_DELAY or 3) + (DAN_BREAK_SECONDS or 60) + (DAN_OUTRO_SECONDS or 3) + 5)
		else
			s:finishtweening():sleep(COURSE_TRANSITION_SECONDS)
		end
	end,

	-- BreakTime本体の終了(カウント0 or スキップ)。本体を打ち切り、演出フェーズだけ待つ。
	DanBreakToOutroMessageCommand=function(s)
		s:finishtweening():sleep(DAN_OUTRO_SECONDS or 3)
	end,
}

return t