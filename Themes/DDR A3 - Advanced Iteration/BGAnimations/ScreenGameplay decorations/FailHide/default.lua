-- =============================================================
-- 落ちたプレイヤーの後始末(→ docs/fail-behavior.md)
--
-- ① VERSUS で落ちた側の判定表示を消す(2026-09-22)
--   当初の推定「落ちた Player はエンジンが更新を止める」は誤り(2026-09-26 に実機ログで確定。
--   落ちた後も判定は届き続ける)。
--   2026-09-26: 本家は VERSUS で片方が NORMAL ゲージで落ちても譜面が流れ続けるので、
--   **NORMAL の人は隠さない**。隠すのはバッテリー系(LIFE4 / RISKY)とフレアの人だけ。
--   ただし EVENT MODE / コース / Extra は従来どおり全員隠す(ユーザー判断 C「当てはめない」)。
--   1 人プレイは隠さない(FAIL_HIDE_MIN_PLAYERS)。
--
-- ② 落ちた時点で集計を止める(2026-09-26。段階 3)
--   落ちた後も矢印が流れる回は、判定もコンボも表示は続けるが、集計は「生きている間」だけにする。
--   落ちた瞬間に判定数・最大コンボ・ショック行の数を控え、**プレー中は毎フレーム
--   PlayerStageStats の判定数を控えた値へ書き戻す**(→ リザルト / ゴールデンリーグ / 保存される記録の判定数が揃う)。
--   最大コンボは書き戻す API が無いので控え FAIL_FREEZE[pn].maxCombo をリザルトが読む
--   (記録に残る最大コンボは落ちた後の値のまま = ユーザー了承済み)。
--   スコアは元から StatsEngine が落ちた時点で止めている。
--   対象は ① と同じく EVENT MODE / コース / Extra 以外。
--
-- 2026-09-27 変更(ユーザー指定):
--   ・EVENT MODE も通常ステージと同じに(NORMAL は譜面を流し続け、集計は落ちた時点で止める)。FAIL_EVENT_AS_NORMAL
--   ・Extra / Encore Extra は隠す(全員)まま、集計だけ落ちた時点で止める。
--     (実機: Encore で譜面を隠した後も、ショックアローの通過で加点されていた = ShockFreeze が呼ばれていなかった)FAIL_FREEZE_IN_EXTRA
--   ・コースは従来どおり(全員隠す・集計は止めない)。
--
-- IMPORTANT: visible は待ち行列に積まれずその場で効く。毎フレームの見張りは Def.ActorFrame に載せる。
-- =============================================================
local FAIL_HIDE_ENABLE      = true
local FAIL_HIDE_MIN_PLAYERS = 2
local FAIL_HIDE_NORMAL_KEEP = true   -- false で従来(2 人以上なら全員隠す)に戻る
local FAIL_FREEZE_ENABLE    = true   -- false で集計を止めない(従来)
local FAIL_HIDE_TRACE       = false
local FAIL_EVENT_AS_NORMAL  = true   -- false で EVENT MODE は従来(全員隠す・集計は止めない)
local FAIL_FREEZE_IN_EXTRA  = true   -- false で Extra / Encore の集計を止めない(従来)
local FAIL_FREEZE_IN_COURSE = true   -- 2026-09-27 ユーザー確定: コースも落ちた時点で集計を止める。false で従来
-- 2026-09-27(4 回目): 隠した人の譜面を空にする(Player:SetNoteDataFromLua({}))。
--   隠しても NoteField はエンジンが動かし続けるので、押しっぱなしでショックアローを踏むと
--   エンジンの感電音(Sounds/player mine.ogg)が鳴っていた。ノーツが無ければ踏むものが無い。
--   集計は FAIL_FREEZE が控えた値へ書き戻すので、譜面を空にしても数は変わらない。false で従来。
local FAIL_HIDE_CLEAR_NOTES = true
-- コースの 2 曲目以降、エンジンが隠した Player を表示に戻す(2026-09-27 実機ログ visible=true)。
-- 毎フレーム見張って隠し直し、曲替わりの後に譜面も空にし直す。false で従来。
local FAIL_HIDE_KEEP_HIDDEN = true

local TNS_LIST = { "W1", "W2", "W3", "W4", "W5", "Miss", "HitMine", "AvoidMine", "CheckpointHit", "CheckpointMiss" }
local HNS_LIST = { "Held", "LetGo", "MissedHold" }

-- リザルトが読む控え。pn -> { tns = {...}, hns = {...}, maxCombo = n }。ゲームプレイの頭で捨てる
FAIL_FREEZE = {}
-- 隠した人。pn -> true。ShockArrow の感電演出(全レーン)がこれを見て出さない
FAIL_HIDDEN = {}

local done = {}
local written = {}   -- pn -> 書き戻した回数(ログ用)

local function FTrace(msg) if FAIL_HIDE_TRACE then Trace("[FailHide] " .. msg) end end

-- 隠し方を本家 A3 に合わせる回(NORMAL は隠さない)= コース / Extra / デモ以外。
-- EVENT MODE は FAIL_EVENT_AS_NORMAL が真なら含む。
local function IsTargetMode()
	if Var "LoadingScreen" == "ScreenDemonstration" then return false end
	if GAMESTATE:IsCourseMode() then return false end
	if GAMESTATE:IsEventMode() and not FAIL_EVENT_AS_NORMAL then return false end
	if (ManualExtraStageLevel or 0) >= 1 then return false end
	return true
end

-- 落ちた時点で集計を止める回 = 上の回 + Extra / Encore Extra
local function IsFreezeMode()
	if IsTargetMode() then return true end
	if Var "LoadingScreen" == "ScreenDemonstration" then return false end
	if GAMESTATE:IsCourseMode() then return FAIL_FREEZE_IN_COURSE end
	if GAMESTATE:IsEventMode() and not FAIL_EVENT_AS_NORMAL then return false end
	return FAIL_FREEZE_IN_EXTRA and (ManualExtraStageLevel or 0) >= 1
end

local function GaugeInfo(pn)
	local life = "?"
	pcall(function()
		life = tostring(GAMESTATE:GetPlayerState(pn):GetPlayerOptions("ModsLevel_Current"):LifeSetting())
	end)
	local flare = (type(IsFlarePlayer) == "function") and IsFlarePlayer(pn) or false
	return life, flare
end

local function ShouldHide(pn, target)
	if not target or not FAIL_HIDE_NORMAL_KEEP then return true end
	local life, flare = GaugeInfo(pn)
	if life == "LifeType_Battery" then return true end
	if flare then return true end
	return false
end

local function PSS(pn)
	return STATSMAN:GetCurStageStats():GetPlayerStageStats(pn)
end

local function Snapshot(pn)
	local pss = PSS(pn)
	local snap = { tns = {}, hns = {}, maxCombo = 0 }
	for _, k in ipairs(TNS_LIST) do snap.tns[k] = pss:GetTapNoteScores("TapNoteScore_" .. k) or 0 end
	for _, k in ipairs(HNS_LIST) do snap.hns[k] = pss:GetHoldNoteScores("HoldNoteScore_" .. k) or 0 end
	snap.maxCombo = pss:MaxCombo() or 0
	return snap
end

-- 控えた判定数へ書き戻す(違うものだけ)
local function WriteBack(pn)
	local snap = FAIL_FREEZE[pn]
	if not snap then return end
	local pss = PSS(pn)
	for _, k in ipairs(TNS_LIST) do
		local name = "TapNoteScore_" .. k
		if (pss:GetTapNoteScores(name) or 0) ~= snap.tns[k] then
			pss:SetTapNoteScores(name, snap.tns[k])
			written[pn] = (written[pn] or 0) + 1
		end
	end
	for _, k in ipairs(HNS_LIST) do
		local name = "HoldNoteScore_" .. k
		if (pss:GetHoldNoteScores(name) or 0) ~= snap.hns[k] then
			pss:SetHoldNoteScores(name, snap.hns[k])
			written[pn] = (written[pn] or 0) + 1
		end
	end
end

-- 隠した人の譜面を空にする(感電音・判定を止める)
local function ClearNotes(player, pn, why)
	if not FAIL_HIDE_CLEAR_NOTES or not player then return end
	if type(player.SetNoteDataFromLua) ~= "function" then
		FTrace("SetNoteDataFromLua が無いので譜面を空にできません"); return
	end
	FTrace(ToEnumShortString(pn) .. " 譜面を空にします(" .. why .. ")")
	local ok, err = pcall(function() player:SetNoteDataFromLua({}) end)
	FTrace(ToEnumShortString(pn) .. " 譜面を空にしました ok=" .. tostring(ok) .. (ok and "" or (" " .. tostring(err))))
end

local function FailedOf(pn) return PSS(pn):GetFailed() end
local players = {}   -- 参加者(InitCommand で 1 回控える。プレー中は変わらない)

-- 毎フレーム。誰も落ちていない間は「落ちたか」だけを見る(隠す / 止める回の判定は落ちた瞬間に 1 回)
local function Check()
	if not FAIL_HIDE_ENABLE then return end
	local screen = SCREENMAN:GetTopScreen()
	if not screen then return end
	for _, pn in ipairs(players) do
		if not done[pn] then
			local ok, failed = pcall(FailedOf, pn)
			if ok and failed then
				done[pn] = true
				local target = IsTargetMode()
				local freeze = IsFreezeMode()
				local many = GAMESTATE:GetNumPlayersEnabled() >= FAIL_HIDE_MIN_PLAYERS
				local life, flare = GaugeInfo(pn)
				-- ② 集計の控え
				if freeze and FAIL_FREEZE_ENABLE then
					local okS, snap = pcall(Snapshot, pn)
					if okS and snap then
						FAIL_FREEZE[pn] = snap
						if type(ShockFreeze) == "function" then pcall(ShockFreeze, pn) end
						FTrace(string.format("%s 落ちた時点で集計を控えました W1=%d W2=%d W3=%d W4=%d Miss=%d Held=%d LetGo=%d MaxCombo=%d",
							ToEnumShortString(pn), snap.tns.W1, snap.tns.W2, snap.tns.W3, snap.tns.W4, snap.tns.Miss,
							snap.hns.Held, snap.hns.LetGo, snap.maxCombo))
					else
						FTrace(ToEnumShortString(pn) .. " 控えに失敗: " .. tostring(snap))
					end
				end
				-- ① 表示を隠すか
				if many and ShouldHide(pn, target) then
					local player = screen:GetChild("Player" .. ToEnumShortString(pn))
					if player then player:visible(false) end
					FAIL_HIDDEN[pn] = true
					ClearNotes(player, pn, "落ちた")
					-- 譜面が消えてプレイできなくなったので GAME OVER を出してもらう(2026-09-27。overlay/GameOver)
					MESSAGEMAN:Broadcast("FailHideHidden", { Player = pn })
					FTrace(ToEnumShortString(pn) .. " が落ちたので判定表示を消しました life=" .. life .. " flare=" .. tostring(flare))
				else
					FTrace(ToEnumShortString(pn) .. " が落ちたが隠しません life=" .. life .. " flare=" .. tostring(flare)
						.. " target=" .. tostring(target) .. " players=" .. tostring(GAMESTATE:GetNumPlayersEnabled()))
				end
			end
		end
	end
	for pn, _ in pairs(FAIL_FREEZE) do pcall(WriteBack, pn) end
	if FAIL_HIDE_KEEP_HIDDEN then
		for pn, _ in pairs(FAIL_HIDDEN) do
			local player = screen:GetChild("Player" .. ToEnumShortString(pn))
			if player and player:GetVisible() then
				player:visible(false)
				FTrace(ToEnumShortString(pn) .. " エンジンが表示に戻したので隠し直しました")
			end
		end
	end
end

return Def.ActorFrame{
	InitCommand=function(s)
		done = {}
		written = {}
		FAIL_FREEZE = {}
		FAIL_HIDDEN = {}
		players = GAMESTATE:GetEnabledPlayers()
		s:SetUpdateFunction(Check)
	end,
	-- コースの 2 曲目以降で、隠した Player をエンジンが表示に戻すか(2026-09-27。GAME OVER を出して確認する回の切り分け用)
	CurrentSongChangedMessageCommand=function(s)
		if not GAMESTATE:IsCourseMode() then return end
		s:sleep(0.5):queuecommand("CourseVisCheck")
	end,
	CourseVisCheckCommand=function(s)
		local screen = SCREENMAN:GetTopScreen()
		if not screen then return end
		for pn, _ in pairs(FAIL_HIDDEN) do
			local player = screen:GetChild("Player" .. ToEnumShortString(pn))
			if player then
				local ok, v = pcall(function() return player:GetVisible() end)
				FTrace(string.format("コース 曲替わり %s 落ちた側の Player visible=%s", ToEnumShortString(pn), tostring(ok and v)))
				if FAIL_HIDE_KEEP_HIDDEN then
					player:visible(false)
					ClearNotes(player, pn, "コースの曲替わり")
				end
			end
		end
	end,
	-- 切り分け(2026-09-27): 隠した人がいる間の HealthState の変化を記録する。
	-- エンジンは「全員が DANGER 以下(落ちた人を含む)かつ全員は落ちていない」とき曲の背景を
	-- danger all の層に差し替える(BackgroundImpl::IsDangerAllVisible。exe で確認)。背景が消えた時刻と照らし合わせる。
	HealthStateChangedMessageCommand=function(s, p)
		if not p or next(FAIL_HIDDEN) == nil then return end
		FTrace(string.format("HealthState %s -> %s", ToEnumShortString(p.PlayerNumber), tostring(p.HealthState)))
	end,
	OffCommand=function(s)
		for pn, n in pairs(written) do
			FTrace(ToEnumShortString(pn) .. " 落ちた後の判定数を " .. tostring(n) .. " 回書き戻しました")
		end
	end,
}
