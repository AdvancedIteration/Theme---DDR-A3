local t = LoadFallbackB();


t[#t+1] = Def.ActorFrame {
	Def.Actor{
		OnCommand=function() DDRSideSound.Play("Profile","In") end;
	};
	-- Profile Load はカードリーダー一式(決定後)の出現音なので overlay 側で鳴らす(2026-09-19)

};
  
return t