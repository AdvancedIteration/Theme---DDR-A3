-- =============================================================
-- EXTRA_SKIP : Extra Stage への進出を見送ってトータルリザルトへ行く
--
-- FINAL STAGE のリザルトで進出条件を満たしたとき、Select(既定では "/")を
-- 長押しするとトータルリザルトへ抜ける。本家に無い確認ダイアログは出さず、
-- 「押している間だけ文字が出る」ことをそのまま合図にしている。
--
-- IMPORTANT: ステージを取り消す API はエンジンに無い(GameState にあるのは
-- AddStageToPlayer / GetNumStagesLeft だけで、減らす手段が無い)。
-- そのため進出処理自体は取り消さず、**行き先を上書きする**方式にしている。
-- トータルリザルト以降(AfterSummary → ProfileSaveSummary → …)は
-- ステージ数を見ないので、増えたステージは二度と参照されない。
--
-- armed の判定と星の退避は ScreenEvaluation decorations/default.lua が行う
-- (SkipExtraArmed / SkipExtraStarBackup)。
-- =============================================================

-- ---- 調整値 -------------------------------------------------
local HOLD_SECONDS  = 2.0     -- 長押しでスキップが成立するまでの秒数
local TIMEOUT_MARGIN = 0.05  -- 本体の自動進出が先に走るのを防ぐ境界猶予
local FADE_IN       = 0.35    -- 文字が出るまで
local FADE_OUT      = 0.20    -- 離したときに消えるまで
local TEXT          = "SKIP EXTRA STAGE"
local FONT          = "_eurostile outline"
local TEXT_Y        = 0       -- 画面中央からのずれ
local ZOOM_FROM     = 0.62    -- 押した瞬間の大きさ
local ZOOM_TO       = 0.72    -- 長押し完了時の大きさ(じわっと寄る = 進捗の代わり)
local TEXT_COLOR    = "#FFFFFF"
local NEXT_SCREEN   = "ScreenEvaluationSummary"
-- IMPORTANT: Select(`/`)は使えない。エンジンがスクリーンショットに使っており、
-- 長押しするとスクリーンショットが撮れてしまう(実機で確認)。
-- MenuDown はリザルト画面では未使用。この画面のコードは
-- metrics.ini [ScreenEvaluation] CodeNames="Left,Right"(= MenuLeft / MenuRight)
-- のみで、パネル切り替えとも衝突しない。
local HOLD_BUTTON   = "MenuDown"

-- ---- 状態 ---------------------------------------------------
-- ファイル外側の local は画面訪問をまたいで残ることがあるため、
-- 1 訪問 1 回のリセットは InitCommand で行う(CLAUDE.md の注意事項)。
local holding = false
local fired   = false
local HOLD_T0 = nil

local function Armed()
	return SkipExtraArmed == true
end

return Def.ActorFrame{
	InitCommand = function(s)
		holding = false
		fired   = false
		s:draworder(1000)
	end,

	OnCommand = function(s)
		SCREENMAN:GetTopScreen():AddInputCallback(function(event)
			if not Armed() or fired then return false end
			if SCREENMAN:GetTopScreen():IsTransitioning() then return false end
			if event.GameButton ~= HOLD_BUTTON then return false end

			if event.type == "InputEventType_FirstPress" then
				if not holding then
					holding = true
					s:playcommand("HoldStart")
				end
			elseif event.type == "InputEventType_Release" then
				if holding then
					holding = false
					s:playcommand("HoldStop")
				end
			end
			-- 消費はしない。リザルト画面では Select に既定の動作が無いため、
			-- 通してもエンジン側で何も起きない。
			return false
		end)
	end,

	HoldStartCommand = function(s)
		-- 保留中のキューを捨ててから測り直す。
		s:stoptweening()
		s:playcommand("ShowLabel")
		HOLD_T0 = GetTimeSinceStart()
		Trace("[ExtraSkip] hold start t=" .. string.format("%.2f", HOLD_T0))
		local wait = HOLD_SECONDS
		if PREFSMAN:GetPreference("MenuTimer") then
			local timer = SCREENMAN:GetTopScreen():GetChild("Timer")
			if timer then
				wait = math.min(wait, math.max(0, timer:GetSeconds() - TIMEOUT_MARGIN))
			end
		end
		s:sleep(wait):queuecommand("Fire")
	end,

	HoldStopCommand = function(s)
		-- IMPORTANT: finishtweening は保留キューを「即完了」させるため使わない。
		-- 途中で離したのに Fire が走ってしまう。
		s:stoptweening()
		s:playcommand("HideLabel")
	end,

	-- 長押し成立。
	FireCommand = function(s)
		-- stoptweening でキューが落ちなかった場合の保険。
		-- 離しているのに発火したら何もしない。
		if not holding or fired or not Armed() then return end
		local screen = SCREENMAN:GetTopScreen()
		if screen:IsTransitioning() then return end
		local timer = screen:GetChild("Timer")
		if timer then timer:pause() end
		fired   = true
		holding = false

		-- 進出時に 0 にしたスターを戻す。
		-- 進出しなかったのに没収されるのは損なので「戻す」で確定(ユーザー合意済み)。
		if type(UpdatePlayerStarCount) == "function" and type(SkipExtraStarBackup) == "table" then
			for pn in ivalues(GAMESTATE:GetEnabledPlayers()) do
				if GAMESTATE:IsHumanPlayer(pn) then
					local keep = SkipExtraStarBackup[pn] or 0
					if keep > 0 then
						-- 進出処理で 0 にリセット済みなので、加算するだけで元に戻る。
						UpdatePlayerStarCount(pn, keep, false)
					end
					Trace("[ExtraSkip] restore stars " .. ToEnumShortString(pn) .. "=" .. tostring(keep))
				end
			end
		end

		-- DIY 版 Extra ステージの状態を解除する。
		-- 残したままだとトータルリザルトに EXTRA の行が出る。
		ManualExtraStageLevel = 0
		SkipExtraArmed = false
		-- 進出時に足した 1 ステージはエンジン側に残る(取り消す API が無い)。
		-- トータルリザルトが「残り 1 = FINAL ではない」と誤らないよう印を残す(2026-10-13)。
		SkipExtraUsed = true

		-- 「TRY EXTRA STAGE」の演出を止める(これが効いたことの合図にもなる)。
		MESSAGEMAN:Broadcast("SkipExtraStage")

		s:playcommand("Confirmed")

		Trace(string.format("[ExtraSkip] skipped -> %s 押してから %.2f 秒 t=%.2f", NEXT_SCREEN, GetTimeSinceStart() - (HOLD_T0 or 0), GetTimeSinceStart()))
		SCREENMAN:GetTopScreen():SetNextScreenName(NEXT_SCREEN)
			:StartTransitioningScreen("SM_GoToNextScreen")
	end,

	Def.BitmapText{
		Name = "SkipLabel",
		Font = FONT,
		Text = TEXT,
		InitCommand = function(s)
			s:xy(_screen.cx, _screen.cy + TEXT_Y)
			s:zoom(ZOOM_FROM):diffuse(color(TEXT_COLOR)):diffusealpha(0)
			s:shadowlength(2)
		end,
		-- 押している間だけ出す。押し続けるほどわずかに寄ってくるので、
		-- 確認ダイアログを出さずに「もう少しで成立する」ことが伝わる。
		ShowLabelCommand = function(s)
			s:stoptweening()
			s:zoom(ZOOM_FROM)
			s:linear(FADE_IN):diffusealpha(1)
			s:linear(HOLD_SECONDS - FADE_IN):zoom(ZOOM_TO)
		end,
		HideLabelCommand = function(s)
			s:stoptweening():linear(FADE_OUT):diffusealpha(0)
		end,
		ConfirmedCommand = function(s)
			s:stoptweening():diffusealpha(1)
			s:linear(0.08):zoom(ZOOM_TO * 1.12)
			s:linear(0.12):diffusealpha(0)
		end,
	},
}
