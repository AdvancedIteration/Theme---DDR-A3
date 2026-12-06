local t = LoadFallbackB();

t[#t+1] = Def.ActorFrame {
	LoadActor(THEME:GetPathB("","ModDate"));
	
	LoadActor(THEME:GetPathS("Profile","In"))..{
		-- 新規登録の画面から戻ったときは鳴らさない(→ _DDRRegister.lua)。
		OnCommand=function(s) if not _G.DDR_REGISTER_RETURNING then s:play() end end;
	};
	
	-- Profile Load は P1/P2 の画像の出現音なので overlay 側で鳴らす(2026-09-18)

};

return t
