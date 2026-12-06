local t = Def.ActorFrame {};

-- CATEGORY : コース/段位の画面からカテゴリを選んで来たときは、画面遷移ではなく
-- 「並び替え」として見せたいので入場演出(swoosh とドア)を出さない。
-- PENDING_CATEGORY は Scripts/04 DanSelect.lua のグローバル。
-- 取り出す(TakePendingCategory)のは decorations/InputHandler.lua なので、
-- ここではまだ値が残っている。
local fromCategory = (PENDING_CATEGORY ~= nil)

-- 適正レベル測定の強制(x1 / NORMAL)が残っていたら戻す(保険。本命は ScreenProfileSave)
if type(LCYLRestore) == "function" then pcall(LCYLRestore, "SelectMusic") end

-- DDR SELECTION : 版のアナウンサーが残っていたら戻す(保険。本命はリザルトの decorations)
if type(DDRSelectionRestoreAnnouncer) == "function" then pcall(DDRSelectionRestoreAnnouncer, "SelectMusic") end

if not fromCategory then
	t[#t+1] = Def.ActorFrame{
		OnCommand=function(s) s:sleep(0.27):queuecommand("Play") end,
		PlayCommand=function(s) SOUND:PlayOnce(THEME:GetPathS("ScreenSelectMusic","swoosh")) end,
	};

	-- IMPORTANT: GALAXY の入場演出(ドア開 / 白明け)はここには置かない。
	-- in トランジションは画面が描かれ始めてから 1 フレーム遅れて出るため、
	-- 次の画面の背景動画が一瞬見えてしまう(2026-09-10 実機で発生)。
	-- 画面のレイヤー(overlay/GalaxyIn)に持たせて 1 フレーム目から覆う。
	if(GAMESTATE:GetCurrentStage()=='Stage_1st') or GAMESTATE:GetCurrentStageIndex()==0 then
		t[#t+1] = LoadActor(THEME:GetPathB("","_doors open"));
	end;
end

return t;
