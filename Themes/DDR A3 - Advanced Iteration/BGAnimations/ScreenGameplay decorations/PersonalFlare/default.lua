-- 固定 FLARE I〜EX の残量をプレイヤー別に管理する。
-- metrics の減少値は共通なので通常ゲージで走らせ、この側だけ次フレームに SetLife する。
local pending = {}

local JUDGE_COL = {
	TapNoteScore_W2 = "PERFECT",
	TapNoteScore_W3 = "GREAT",
	TapNoteScore_W4 = "GOOD",
	TapNoteScore_W5 = "MISS",
	TapNoteScore_Miss = "MISS",
	HoldNoteScore_LetGo = "MISS",
	HoldNoteScore_MissedHold = "MISS",
}

local function PlayerActor(pn)
	local screen = SCREENMAN:GetTopScreen()
	return screen and screen:GetChild("Player" .. ToEnumShortString(pn)) or nil
end

local function Push(pn)
	local st = PERSONAL_FLARE_STATE[pn]
	if not st then return end
	local life = math.max(0, st.value) / 100
	local player = PlayerActor(pn)
	if not player or type(player.SetLife) ~= "function" then
		Trace("[PersonalFlare] SetLife 不可 pn=" .. tostring(pn))
		return
	end
	if life == 0 then
		for _, lv in ipairs({ "ModsLevel_Song", "ModsLevel_Current" }) do
			pcall(function() GAMESTATE:GetPlayerState(pn):GetPlayerOptions(lv):FailSetting("FailType_Immediate") end)
		end
	end
	local ok, err = pcall(function() player:SetLife(life) end)
	if not ok then Trace("[PersonalFlare] SetLife 失敗 " .. tostring(err)) end
end

return Def.ActorFrame{
	InitCommand=function(s)
		pending = {}
		PERSONAL_FLARE_STATE = {}
		for _, pn in ipairs(GAMESTATE:GetEnabledPlayers()) do
			if FixedFlareSelected(pn) then
				local level = FlareModeForPlayer(pn)
				PERSONAL_FLARE_STATE[pn] = { value = 100, level = level }
				pending[pn] = true
				Trace("[PersonalFlare] 開始 " .. ToEnumShortString(pn) .. " level=" .. level)
			end
		end
		s:SetUpdateFunction(function()
			for pn in pairs(pending) do Push(pn) end
			pending = {}
		end)
	end,
	JudgmentMessageCommand=function(_, params)
		local pn = params and params.Player
		local st = pn and PERSONAL_FLARE_STATE[pn]
		if not st or st.value <= 0 then return end
		local col = JUDGE_COL[params.HoldNoteScore or params.TapNoteScore]
		local t = FLARE_TABLE[st.level]
		local loss = col and t and t[col] or 0
		st.value = math.max(0, st.value - loss)
		pending[pn] = true -- 無減少の判定でも、エンジンの通常ゲージ回復を取り消す
		if loss > 0 and st.value == 0 then Trace("[PersonalFlare] FAILED " .. ToEnumShortString(pn) .. " level=" .. st.level) end
	end,
}
