-- 新レベルソート(ScreenSelectLevel)の in トランジション。選曲画面(ScreenSelectMusic in.lua)と同じ。
-- 並び替えとして来たとき(選曲 / コース / 段位のカテゴリ、↔ ポップアップ)は swoosh とドアを出さない。
local t = Def.ActorFrame {};

local fromCategory = (PENDING_CATEGORY ~= nil)
	or (type(SelectQuickEntry) == "function" and SelectQuickEntry())

-- 適正レベル測定の強制 / DDR SELECTION の版のアナウンサーが残っていたら戻す(保険。選曲画面と同じ)
if type(LCYLRestore) == "function" then pcall(LCYLRestore, "SelectLevel") end
if type(DDRSelectionRestoreAnnouncer) == "function" then pcall(DDRSelectionRestoreAnnouncer, "SelectLevel") end

if not fromCategory then
	t[#t+1] = Def.ActorFrame{
		OnCommand=function(s) s:sleep(0.27):queuecommand("Play") end,
		PlayCommand=function(s) SOUND:PlayOnce(THEME:GetPathS("ScreenSelectMusic","swoosh")) end,
	};
	if(GAMESTATE:GetCurrentStage()=='Stage_1st') or GAMESTATE:GetCurrentStageIndex()==0 then
		t[#t+1] = LoadActor(THEME:GetPathB("","_doors open"));
	end;
end

return t;
