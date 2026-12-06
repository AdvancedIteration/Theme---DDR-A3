return Def.ActorFrame{
	PlayerJoinedMessageCommand=function(self,param)
		SCREENMAN:GetTopScreen():SetNextScreenName("ScreenSelectMusic"):StartTransitioningScreen("SM_GoToNextScreen")
  	end;
	LoadActor("InputHandler");
	-- 選曲画面の BGM(テーマ側で鳴らす。エンジン側は _silent に固定。理由は SelectBGM/default.lua 冒頭)
	LoadActor("SelectBGM");
	OffCommand=function(s)
		SOUND:PlayOnce(THEME:GetPathB("","_music_out"))
	end,
	-- 操作案内のフッターは overlay へ移した(難易度パネル TwoPartDiff より手前に描くため。2026-10-01)
}