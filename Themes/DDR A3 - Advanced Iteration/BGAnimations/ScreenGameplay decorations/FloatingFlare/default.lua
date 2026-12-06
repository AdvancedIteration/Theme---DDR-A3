-- =============================================================
-- FLOATING FLARE の段階 2(2026-10-07。→ docs/level-sort-all.md)
-- 判定ごとに全レベルの値を減らし(Scripts/07 FloatingFlare.lua の FloatingApplyJudge)、
-- 今のレベルの値を Player:SetLife でゲージへ書く。
-- 共通 metrics は通常ゲージ値なので、減少のない判定でも上書きする。
-- IMPORTANT: SetLife は判定メッセージの中では呼ばず、次のフレームの更新関数でまとめて呼ぶ
--   (SetLife は LifeChanged を配る。配達の途中で入れ子にしない)。
-- 失敗の種類(全滅するまで落ちない)は decorations/default.lua の見張りが FloatingWantFail を見る。
-- =============================================================
if type(FloatingActive) ~= "function" or type(FloatingApplyJudge) ~= "function" or not FloatingActive() then
	-- 前の曲の状態が残っていると lifeframe / アイコンが FLOATING と見なすので捨てる
	return Def.Actor{ InitCommand=function() if type(FLOATING_STATE) == "table" then FLOATING_STATE = {} end end }
end

local function FTrace(msg) if FLOATING_FLARE_TRACE then Trace("[Floating] " .. msg) end end

local pending = {}   -- pn -> true(次のフレームで SetLife する)
local lastLevel = {} -- pn -> 最後に知らせたレベル(段階 3: 色とアイコンは FloatingLevelChanged で追従する)
local firstJudgment = {} -- pn -> 最初の判定のみログへ。P2側の受信を切り分ける。

local function PlayerActor(pn)
	local screen = SCREENMAN:GetTopScreen()
	if not screen then return nil end
	return screen:GetChild("Player" .. ToEnumShortString(pn))
end

local function Push(pn)
	local st = FLOATING_STATE[pn]
	if not st then return end
	local life = FloatingLife(st)
	-- レベルが変わったら知らせる(lifeframe の色 / グレー、オプションアイコン)。Level = nil は全滅
	if lastLevel[pn] ~= (st.level or "dead") then
		lastLevel[pn] = st.level or "dead"
		MESSAGEMAN:Broadcast("FloatingLevelChanged", { Player = pn, Level = st.level })
		-- I に下がった瞬間: すでにゲージが少なければ DANGER の演出をここから出す(エンジンは状態が変わらないと配らない)
		if st.level == "1" then
			local hs = nil
			pcall(function() hs = GAMESTATE:GetPlayerState(pn):GetHealthState() end)
			if hs then MESSAGEMAN:Broadcast("HealthStateChanged", { PlayerNumber = pn, HealthState = hs }) end
		end
	end
	local p = PlayerActor(pn)
	if not p or type(p.SetLife) ~= "function" then
		FTrace("Player:SetLife が使えません pn=" .. tostring(pn))
		return
	end
	if st.failed then
		-- 落とすときは先に Immediate にしてから 0 を書く(見張りの当て直しを待たない)
		for _, lv in ipairs({ "ModsLevel_Song", "ModsLevel_Current" }) do
			pcall(function() GAMESTATE:GetPlayerState(pn):GetPlayerOptions(lv):FailSetting("FailType_Immediate") end)
		end
	end
	local ok, err = pcall(function() p:SetLife(life) end)
	if not ok then FTrace("SetLife 失敗 " .. tostring(err)) end
end

return Def.ActorFrame{
	InitCommand=function(s)
		pending, lastLevel, firstJudgment = {}, {}, {}
		for _, pn in ipairs(GAMESTATE:GetEnabledPlayers()) do
			if IsFloatingPlayer(pn) then
				FloatingReset(pn)
				pending[pn] = true -- metrics は通常ゲージ初期値なので、開始時に 100% へ合わせる
				FTrace("開始 " .. ToEnumShortString(pn) .. " level=EX")
			else
				FLOATING_STATE[pn] = nil
			end
		end
		s:SetUpdateFunction(function()
			for pn, _ in pairs(pending) do Push(pn) end
			pending = {}
		end)
	end,
	JudgmentMessageCommand=function(s, params)
		if not params then return end
		local pn = params.Player
		local st = pn and FLOATING_STATE[pn]
		if pn and not firstJudgment[pn] then
			firstJudgment[pn] = true
			FTrace("初回判定 owner=" .. tostring(pn) .. " state=" .. tostring(st ~= nil)
				.. " judge=" .. tostring(params.HoldNoteScore or params.TapNoteScore))
		end
		if not st or st.failed then return end
		-- フリーズの判定にも TapNoteScore が付いてくるので HoldNoteScore を先に見る
		local judge = params.HoldNoteScore or params.TapNoteScore
		if not judge then return end
		local before = st.level
		FloatingApplyJudge(st, judge)
		if st.level ~= before then
			FTrace(ToEnumShortString(pn) .. " " .. tostring(before) .. " -> " .. tostring(st.level)
				.. " (" .. tostring(judge) .. ") life=" .. string.format("%.3f", FloatingLife(st)))
		end
		pending[pn] = true
	end,
}
