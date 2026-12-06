-- =============================================================
-- N.G.(フリーズアローを離した)でコンボを切る
--
-- 本家 DDR は「N.G. 判定が出るとコンボが切れるが、O.K. 判定が出てもコンボは
-- 増えない」(bemaniwiki A3/基礎知識)。実測でも本家は NG 9 回で
-- MAX COMBO 81(= 満コンボ 123 から切断)になる一方、現テーマは NG 7 回でも
-- MAX COMBO 123 のままだった(検証/検証-本家-NG9のみ.png と
-- 検証/検証-OutFox-NG複数.jpg)。→ docs/score.md
--
-- IMPORTANT: **エンジンにこれを切り替えるメトリックは無い**。
-- OutFox.exe を全走査したが HoldsBreakCombo / LetGoBreaksCombo の類は 0 件で、
-- [Player] にあるのは RollBodyIncrementsCombo / AvoidMineIncrementsCombo /
-- MineHitIncrementsMissCombo だけ。コンボは PlayerStageStats 側にあるが
-- Lua に setter が無い(SetCurCombo / SetMaxCombo は存在しない)。
-- 利用するのは **Player アクターの SetCombo**(Docs/Luadoc/Lua.xml の
-- <Class base='ActorFrame' name='Player'> に記載)なので、それを呼ぶ。
--
-- ショック回避の加算と同じ Player:SetCombo でネイティブのコンボ履歴も更新する。
--
-- IMPORTANT: **MissedHold ではコンボを切らない。** 頭を踏み外した時点で
-- エンジンが Miss としてコンボを切っており、MissedHold の判定が届くのは
-- フリーズが終わる瞬間。そこで切ると、頭を外した後に叩き直したコンボまで
-- 巻き添えで 0 になる。切るのは LetGo(= 途中で離した)だけでよい。
-- なおリザルトの MISS 表示には MissedHold も足す(あちらは数え上げなので別問題)。
-- =============================================================

local BREAK_ON = {
	HoldNoteScore_LetGo = true,
}

local warned = false

local function PlayerActor(pn)
	local screen = SCREENMAN:GetTopScreen()
	if not screen then return nil end
	return screen:GetChild("Player" .. ToEnumShortString(pn))
end

-- Both installed engines skip Player::HandleTapRowScore for Autoplay outside
-- demonstration mode. Judgment still arrives, so restore only that missing
-- row increment here. Human/CPU/demo rows are already counted by the engine.
-- Scores, held tails, and shock increments remain owned by their existing paths.
local TAP = {
	TapNoteScore_W1 = 6, TapNoteScore_W2 = 5, TapNoteScore_W3 = 4,
	TapNoteScore_W4 = 3, TapNoteScore_W5 = 2, TapNoteScore_Miss = 1,
}
local function AutoplayCombo(params)
	local pn = params.Player
	local rank = TAP[params.TapNoteScore]
	if not pn or not rank or params.HoldNoteScore then return end
	if GAMESTATE:IsDemonstration() then return end
	local ok, controller = pcall(function()
		return GAMESTATE:GetPlayerState(pn):GetPlayerController()
	end)
	if not ok or controller ~= "PlayerController_Autoplay" then return end
	local player = PlayerActor(pn)
	if not player or type(player.SetCombo) ~= "function" then return end
	local pss = STATSMAN:GetCurStageStats():GetPlayerStageStats(pn)
	local continue = TAP[THEME:GetMetric("Gameplay", "MinScoreToContinueCombo")]
	local maintain = TAP[THEME:GetMetric("Gameplay", "MinScoreToMaintainCombo")]
	if not continue or not maintain then return end
	local value = pss:GetCurrentCombo()
	if rank >= continue then value = value + 1
	elseif rank < maintain then value = 0
	else return end
	local success = pcall(function() player:SetCombo(value, 0) end)
	if not success and not warned then
		warned = true
		Trace("[DDRCombo] Autoplay row update failed")
	end
end

return Def.ActorFrame{
	JudgmentMessageCommand = function(self, params)
		if params == nil then return end
		AutoplayCombo(params)
		local hns = params.HoldNoteScore
		if hns == nil or not BREAK_ON[hns] then return end

		local pn = params.Player
		if pn == nil then return end

		local player = PlayerActor(pn)
		if player == nil then return end

		local fn = player.SetCombo
		if type(fn) ~= "function" then
			if not warned then
				warned = true
				Trace("[DDRCombo] Player:SetCombo が見つかりません(コンボ切断は行われません)")
			end
			return
		end

		-- 引数の本数が環境で違う可能性があるので、1 引数 → 2 引数の順に試す。
		local ok = pcall(function() fn(player, 0) end)
		if not ok then
			ok = pcall(function() fn(player, 0, 0) end)
		end
		if not ok and not warned then
			warned = true
			Trace("[DDRCombo] Player:SetCombo の呼び出しに失敗しました")
		end
	end,
}
