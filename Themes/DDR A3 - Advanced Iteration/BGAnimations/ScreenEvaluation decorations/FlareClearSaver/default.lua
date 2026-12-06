return Def.ActorFrame{
	InitCommand=function(s)
		for pn in ivalues(GAMESTATE:GetEnabledPlayers()) do
			if GAMESTATE:IsHumanPlayer(pn) then
				local pss = STATSMAN:GetCurStageStats():GetPlayerStageStats(pn)
				local flare
				if type(FlareModeForPlayer) == "function" then flare = FlareModeForPlayer(pn) else flare = FlareMode end
				if pss and not pss:GetFailed() and flare then
					local song = STATSMAN:GetCurStageStats():GetPlayedSongs()[1]
					local steps = pss:GetPlayedSteps()[1]
					if song and steps then
						local songDir = song:GetSongDir()
						local difficulty = tostring(steps:GetDifficulty())
						-- FLOATING はクリアした時点のレベルで記録する(Scripts/07 FloatingFlare.lua)
						local level = flare
						if type(FloatingResultLevel) == "function" then level = FloatingResultLevel(pn) or level end
						SaveFlareClearRecord(pn, songDir, difficulty, level)
					end
				end
			end
		end
	end,
}
