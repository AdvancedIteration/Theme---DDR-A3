local t = Def.ActorFrame{};

-- PLAYER_NAME : ゲーム終了時(最終曲・失敗曲の後)も ScreenProfileSave overlay と同じことをする
-- (→ docs/player-name.md。本体は Scripts/06 PlayerName.lua)。
-- ScreenProfileSaveSummary overlay.redir がこのファイルを指しているので、両画面で走る。
t[#t+1] = Def.Actor {
	InitCommand=function(self)
		if type(LCYLRestore) == "function" then LCYLRestore("DataSaveSummaryEnd") end   -- 適正レベル測定の強制を戻す
		if type(ApplyRankingNames) == "function" then ApplyRankingNames("DataSaveSummaryEnd") end
	end;
	BeginCommand=function(self)
		if SCREENMAN:GetTopScreen():HaveProfileToSave() then self:sleep(0); end;
			self:queuecommand("Load");
		end;
	LoadCommand=function()
		if type(SaveMachineProfileNow) == "function" then SaveMachineProfileNow("DataSaveSummaryEnd") end
		SCREENMAN:GetTopScreen():Continue();
	end;
};

return t;
