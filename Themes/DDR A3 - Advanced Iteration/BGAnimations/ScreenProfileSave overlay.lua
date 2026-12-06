local x = Def.ActorFrame{};

-- PLAYER_NAME : 通常モードの記録の穴埋め印を本名に置き換え、マシン記録を毎曲保存する
-- (→ docs/player-name.md。本体は Scripts/06 PlayerName.lua)。
-- この画面は毎曲の後に通る。最終曲・失敗曲は ScreenProfileSaveSummary → ScreenDataSaveSummaryEnd を
-- 通るので、あちらの overlay にも同じ呼び出しがある。
-- スコアは ScreenGameplay の終わりで確定済みなので、画面生成時(InitCommand)に当てれば
-- この画面のプロファイル保存より前に間に合う。
local STORE_RANKING_NAME = true
local SAVE_MACHINE_PROFILE = true

x[#x+1] = Def.Actor {
	InitCommand=function(self)
		-- 適正レベル測定の強制(x1 / NORMAL)をプロファイル保存の前に戻す(→ Scripts/07 LCYL.lua)
		if type(LCYLRestore) == "function" then LCYLRestore("ProfileSave") end
		if STORE_RANKING_NAME and type(ApplyRankingNames) == "function" then ApplyRankingNames("ProfileSave") end
	end;
	BeginCommand=function(self)
		if SCREENMAN:GetTopScreen():HaveProfileToSave() then self:sleep(0.5); end;
		self:queuecommand("Load");
	end;
	LoadCommand=function()
		if SAVE_MACHINE_PROFILE and type(SaveMachineProfileNow) == "function" then SaveMachineProfileNow("ProfileSave") end
		SCREENMAN:GetTopScreen():Continue();
	end;
};


return x;
