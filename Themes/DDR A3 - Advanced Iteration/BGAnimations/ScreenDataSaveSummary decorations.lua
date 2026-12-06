local t = LoadFallbackB();


t[#t+1] = Def.ActorFrame {
	LoadActor(THEME:GetPathS("","Profile In"))..{
		OnCommand=cmd(play);
	};
	-- Profile Load はカードリーダー一式(決定後)の出現音なので overlay 側で鳴らす(2026-09-19)
	LoadActor( THEME:GetPathS("","Profile Start") )..{
		OffCommand=cmd(play);
	};
};
  
return t