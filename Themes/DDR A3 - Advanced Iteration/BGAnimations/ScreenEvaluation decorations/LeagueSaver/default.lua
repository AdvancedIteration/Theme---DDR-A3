-- ゴールデンリーグの加点フック(段階 1)。→ docs/golden-league.md
--
-- 作法は同じ階層の FlareClearSaver に合わせてある。
-- IMPORTANT: **InitCommand でなければならない。** OnCommand はタブ切り替え等で
--   複数回再発火することがあり、スター加算がそれで繰り返された実績がある
--   (ScreenEvaluation decorations/default.lua の nineGroup のコメント)。
--
-- IMPORTANT: 必要な関数はここで **1 か所にまとめて確認**し、1 つでも欠けていたら
--   何もしないに落とす。Scripts/ に関数を足しただけでは再起動するまで存在せず、
--   呼んだ瞬間に attempt to call a nil value でハンドラが途中で死ぬため
--   (→ CLAUDE.md。ShockRowAtBeat で実際に踏んだ)。
local REQUIRED = { "AddLeagueScoreAllPlayers" }

return Def.ActorFrame{
	InitCommand=function(s)
        if type(PickupRecordClears)=="function" then
            local ok,err=pcall(PickupRecordClears)
            if not ok then Trace("[Pickup] clear-error "..tostring(err)) end
        end
		for _, name in ipairs(REQUIRED) do
			if type(_G[name]) ~= "function" then
				Trace("[League] " .. name .. " がありません。Scripts/07 League.lua を読むには再起動が要ります")
				return
			end
		end
		local ok, err = pcall(AddLeagueScoreAllPlayers)
		if not ok then
			Trace("[League] 例外: " .. tostring(err))
		end
	end,
}
