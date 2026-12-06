-- IMPORTANT: 演出の起点は OnCommand ではなく **StartTransitioningMessageCommand**。
-- この failed 演出はゲームプレイ開始時にあらかじめ生成されるため、OnCommand だと
-- 曲が終わるずっと前にアニメーションが走り終わり、実際に見えるのは「既に終わった
-- 最終状態」だけになる(= ドアが一瞬で出る)。Normal.lua は既にこの形。
-- 2026-09-08: **このファイルだけ 15 個すべてが OnCommand のまま取り残されていた**
-- (ユーザー報告「コースで Failed のときドアアニメーションがなくインスタントに表示される」)。
-- out/GoldenLeague.lua で 2026-09-05 に直したのと同一のバグ。→ docs/course-mode.md
-- 末尾の Def.Quad の sleep は遷移の尺そのもの(エンジンが StartTransitioning 直後に
-- GetTweenTimeLeft() で測る)なので、これも移す必要がある。

local AnimationSleep = 0

return Def.ActorFrame{
	Def.Quad{
		InitCommand=function(s) s:diffuse(color("#1f2e45")):FullScreen():Center():diffusealpha(1) end,
	};
	LoadActor(THEME:GetPathG("","_doors/GoldenLeague/"..GoldenLeague().."/stairs"))..{
		StartTransitioningMessageCommand=function(s) 
			s:zoom(1.83):Center():diffusealpha(0):sleep(AnimationSleep+0.035):linear(0.2)
			s:zoom(1.63):diffusealpha(1):decelerate(0.7)
			s:zoom(1.33)
		end,
	};
	LoadActor(THEME:GetPathG("","_doors/GoldenLeague/"..GoldenLeague().."/stairs"))..{
		StartTransitioningMessageCommand = function(s) s:blend('BlendMode_Add')
			s:zoom(1.83):Center():diffusealpha(0):sleep(AnimationSleep+0.035):linear(0.2)
			s:zoom(1.63):diffusealpha(1):decelerate(0.7)
			s:zoom(1.33):diffusealpha(0)
		end,
	};
	LoadActor(THEME:GetPathG("","_doors/GoldenLeague/"..GoldenLeague().."/shadow"))..{
		InitCommand = function(s) s:FullScreen():diffusealpha(0) end,
		StartTransitioningMessageCommand=function(s) s:sleep(AnimationSleep+0.035):linear(0.1):diffusealpha(1) end,
	};
	LoadActor(THEME:GetPathG("","_doors/GoldenLeague/"..GoldenLeague().."/dot"))..{
		InitCommand=function(s) s:Center() end,
		StartTransitioningMessageCommand=function(s) s:blend('BlendMode_Add');
			s:diffusealpha(0):sleep(AnimationSleep+0.035):linear(0.7):addx(100):addy(-60):diffusealpha(0.6):linear(0.7):addx(100):addy(-60):diffusealpha(0);
		end,
	};
	LoadActor(THEME:GetPathG("","_doors/GoldenLeague/"..GoldenLeague().."/dot"))..{
		InitCommand=function(s) s:Center() end,
		StartTransitioningMessageCommand=function(s) s:blend('BlendMode_Add')
			s:diffusealpha(0):sleep(AnimationSleep+0.035):linear(0.7):addx(-60):addy(-100):diffusealpha(0.6):linear(0.7):addx(-60):addy(-100):diffusealpha(0);
		end,
	};
	LoadActor(THEME:GetPathG("","_doors/GoldenLeague/"..GoldenLeague().."/dot"))..{
		InitCommand=function(s) s:Center() end,
		StartTransitioningMessageCommand=function(s) s:blend('BlendMode_Add')
			s:diffusealpha(0):sleep(AnimationSleep+0.035):linear(0.7):addx(100):addy(100):diffusealpha(0.6):linear(0.7):addx(100):addy(100):diffusealpha(0);
		end,
	};
	LoadActor(THEME:GetPathG("","_doors/GoldenLeague/"..GoldenLeague().."/boots medium"))..{
		InitCommand=function(s) s:xy(_screen.cx+186,_screen.cy+129):diffusealpha(0) end,
		StartTransitioningMessageCommand = function(s)
			s:zoom(1.167):sleep(AnimationSleep+0.035):diffusealpha(1):decelerate(0.8)
			s:zoom(0.667):decelerate(0.4):addy(-10)
		end,
	};
	LoadActor(THEME:GetPathG("","_doors/GoldenLeague/"..GoldenLeague().."/boots low"))..{
		InitCommand=function(s) s:xy(_screen.cx+186,_screen.cy+129):diffusealpha(0) end,
		StartTransitioningMessageCommand = function(s)
			s:zoom(1.167):sleep(AnimationSleep+0.035):diffusealpha(1):decelerate(0.8)
			s:zoom(0.667):diffusealpha(0.7):linear(0.3):diffusealpha(0);
		end,
	};
	LoadActor(THEME:GetPathG("","_doors/GoldenLeague/"..GoldenLeague().."/boots medium"))..{
		InitCommand=function(s) s:xy(_screen.cx-186,_screen.cy+129):rotationy(-180):diffusealpha(0) end,
		StartTransitioningMessageCommand = function(s)
			s:zoom(1.167):sleep(AnimationSleep+0.035):diffusealpha(1):decelerate(0.8)
			s:zoom(0.667):decelerate(0.4):addy(-10)
		end,
	};
	LoadActor(THEME:GetPathG("","_doors/GoldenLeague/"..GoldenLeague().."/boots low"))..{
		InitCommand=function(s) s:xy(_screen.cx-186,_screen.cy+129):rotationy(-180):diffusealpha(0) end,
		StartTransitioningMessageCommand = function(s)
			s:zoom(1.167):sleep(AnimationSleep+0.035):diffusealpha(1):decelerate(0.8)
			s:zoom(0.667):diffusealpha(0.7):linear(0.3):diffusealpha(0);
		end,
	};
	LoadActor(THEME:GetPathG("","_doors/GoldenLeague/"..GoldenLeague().."/boots medium"))..{
		InitCommand=function(s) s:xy(_screen.cx+347,_screen.cy-174):rotationy(-180):rotationz(-180):diffusealpha(0) end,
		StartTransitioningMessageCommand = function(s)
			s:zoom(1.167):sleep(AnimationSleep+0.035):diffusealpha(1):decelerate(0.8)
			s:zoom(0.667):decelerate(0.4):addy(10)
		end,
	};
	LoadActor(THEME:GetPathG("","_doors/GoldenLeague/"..GoldenLeague().."/boots low"))..{
		InitCommand=function(s) s:xy(_screen.cx+347,_screen.cy-174):rotationy(-180):rotationz(-180):diffusealpha(0) end,
		StartTransitioningMessageCommand = function(s)
			s:zoom(1.167):sleep(AnimationSleep+0.035):diffusealpha(1):decelerate(0.8)
			s:zoom(0.667):diffusealpha(0.7):linear(0.3):diffusealpha(0);
		end,
	};
	LoadActor(THEME:GetPathG("","_doors/GoldenLeague/"..GoldenLeague().."/boots medium"))..{
		InitCommand=function(s) s:xy(_screen.cx-347,_screen.cy-174):rotationz(-180):diffusealpha(0) end,
		StartTransitioningMessageCommand = function(s)
			s:zoom(1.167):sleep(AnimationSleep+0.035):diffusealpha(1):decelerate(0.8)
			s:zoom(0.667):decelerate(0.4):addy(10)
		end,
	};
	LoadActor(THEME:GetPathG("","_doors/GoldenLeague/"..GoldenLeague().."/boots low"))..{
		InitCommand=function(s) s:xy(_screen.cx-347,_screen.cy-174):rotationz(-180):diffusealpha(0) end,
		StartTransitioningMessageCommand = function(s)
			s:zoom(1.167):sleep(AnimationSleep+0.035):diffusealpha(1):decelerate(0.8)
			s:zoom(0.667):diffusealpha(0.7):linear(0.3):diffusealpha(0);
		end,
	};	
	Def.Quad{
		InitCommand=cmd(diffusealpha,0);
		StartTransitioningMessageCommand=cmd(sleep,1.5);
	};
};