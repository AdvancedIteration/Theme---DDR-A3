return Def.ActorFrame { 
	
	Def.ActorFrame{
		OnCommand=function(s)
			if IsLogo() then
				SOUND:PlayAnnouncer("title menu game name")
			end
		end,
	};
	
	LoadActor(Model().."logo")..{
		InitCommand=function(s) s:x(_screen.cx):y(_screen.cy-14):zoom(0.667) end,
	};
	
	-- 著作権表記。
	-- B-7(2026-09-14)で一番下(SCREEN_BOTTOM-27)へ移したが、**それが要るのは
	-- 横並びのボタンが出る ScreenTitleMenu だけ**(ボタン列が旧位置に入るため)。
	-- デモ / HOW TO PLAY / KONAMI ロゴの一連で出るタイトル(ScreenLogo)と
	-- ScreenTitleJoin にはボタンが無いので、**Legacy と同じ旧位置に戻す**
	-- (2026-09-18 ユーザー指定)。
	-- 中央下部の「EVENT MODE / FREE PLAY」(y = SCREEN_BOTTOM-7.3。
	-- ScreenSystemLayer overlay.lua)には被らない位置。
	-- 実測: 522x42 を zoom 0.54 = 282x22.7。y 453 なら 442..464 で、EVENT MODE(467.5〜)の上。
	LoadActor(THEME:GetPathB("ScreenLogo","decorations/copyright"))..{
		InitCommand=function(s)
			s:xy(_screen.cx, SCREEN_BOTTOM-98):zoom(0.54)
		end,
	};
	
	Def.Quad{
		InitCommand=function(s) s:diffuse(Color("White")):FullScreen() end,
		OnCommand=function(s) 
			if IsLogo() then
				s:linear(0.25):diffusealpha(0):sleep(9.5):linear(0.25):diffusealpha(1) 
			elseif IsTitleMenu() or IsTitleJoin then 
				s:linear(0.25):diffusealpha(0)
			end
		end
	};
	LoadActor(THEME:GetPathB("","ModDate"));
	
	LoadActor(THEME:GetPathG("","ArcadeDecorations"));
};
