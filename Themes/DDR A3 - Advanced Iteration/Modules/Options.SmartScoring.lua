-- AScoring owns the numeric score. OutFox's fallback SmartScoring otherwise
-- adds its own points after a hold Judgment message (even with internal scoring
-- disabled), leaving the last hold's points in the saved PlayerStageStats.
-- Keep each installed engine's percent/grade/life/timing behavior unchanged.
local fallback = assert(loadfile("Appearance/Themes/_fallback/Modules/Options.SmartScoring.lua"))(...)
local originalInit = fallback.InitCommand
local originalWindow = fallback.ScoringWindowMessageCommand

fallback.InitCommand = function(self)
	if originalInit then originalInit(self) end
	self.ddrThemeScoreOnly = not THEME:GetMetric("Gameplay", "UseInternalScoring")
	self.ddrNativeScoreTraces = 0
	Trace("[DDRNativeScore] initialized themeOnly=" .. tostring(self.ddrThemeScoreOnly) .. " Lua=" .. tostring(_VERSION))
end

fallback.ScoringWindowMessageCommand = function(self, params)
	if not self.ddrThemeScoreOnly then
		if originalWindow then originalWindow(self, params) end
		return
	end
	-- No dependency on fallback weights/custom timing sets for numeric points.
	-- This must also accept new/unknown note types without executing their scorer.
	params.score, params.ScoreLimit = 0, 0
	if self.ddrNativeScoreTraces < 4 then
		self.ddrNativeScoreTraces = self.ddrNativeScoreTraces + 1
		Trace(string.format("[DDRNativeScore] blocked type=%s score=0 ScoreLimit=0",
			tostring(params.Type)))
	end
end

return fallback
