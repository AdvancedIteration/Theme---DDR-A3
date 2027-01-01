-- IMPORTANT: 演出の起点は OnCommand ではなく StartTransitioningMessageCommand。
-- 理由は out/Normal.lua の冒頭コメントと同じ。この out 演出はゲームプレイ開始時に
-- あらかじめ生成されるため、OnCommand だと**曲が終わるずっと前にアニメーションが
-- 走り終わってしまう**。out トランジションは開始されるまで描画されないので、
-- 実際に見えるのは「既にドアが閉じ切った最終状態」だけになる。
--
-- これが『コース Final の CLEARED やサウンドは遅れたのに、ドアだけ先に閉じていて
-- フルコンボ演出が見えない』(2026-09-05 ユーザー報告)の原因だった。
-- CLEARED と効果音は out/default.lua(メッセージ起点)にあるので
-- COURSE_OUT_EXTRA が効き、ドアだけ効いていなかった。
-- GOLD / SILVER / BRONZE リーグのときだけこのファイルが使われる。
--
-- COURSE_MODE : コース終了時だけドア閉じを遅らせる。値の意味と理由は
-- BGAnimations/ScreenGameplay out/default.lua の同名定数のコメントを参照。
-- 3 ファイルで同じ値にすること。
local COURSE_OUT_EXTRA = 0.8
local AnimationSleep = 1.35 + (GAMESTATE:IsCourseMode() and COURSE_OUT_EXTRA or 0)

return Def.ActorFrame{
	Def.Sprite{
		Texture=THEME:GetPathG("","_doors/GoldenLeague/"..GoldenLeague().."/background"),
		InitCommand=function(s) s:FullScreen():SetAllStateDelays(0.09):diffusealpha(0) end,
		StartTransitioningMessageCommand=function(s) s:sleep(LessonDoorDelay(AnimationSleep)+0.035):linear(0.1):diffusealpha(1) end,
	};
	LoadActor(THEME:GetPathG("","_doors/GoldenLeague/"..GoldenLeague().."/stairs"))..{
		StartTransitioningMessageCommand=function(s) 
			s:zoom(1.83):Center():diffusealpha(0):sleep(LessonDoorDelay(AnimationSleep)+0.035):linear(0.2)
			s:zoom(1.63):diffusealpha(1):decelerate(0.7)
			s:zoom(1.33)
		end,
	};
	LoadActor(THEME:GetPathG("","_doors/GoldenLeague/"..GoldenLeague().."/stairs"))..{
		StartTransitioningMessageCommand = function(s) s:blend('BlendMode_Add')
			s:zoom(1.83):Center():diffusealpha(0):sleep(LessonDoorDelay(AnimationSleep)+0.035):linear(0.2)
			s:zoom(1.63):diffusealpha(1):decelerate(0.7)
			s:zoom(1.33):diffusealpha(0)
		end,
	};
	LoadActor(THEME:GetPathG("","_doors/GoldenLeague/"..GoldenLeague().."/shadow"))..{
		InitCommand = function(s) s:FullScreen():diffusealpha(0) end,
		StartTransitioningMessageCommand=function(s) s:sleep(LessonDoorDelay(AnimationSleep)+0.035):linear(0.1):diffusealpha(1) end,
	};
	LoadActor(THEME:GetPathG("","_doors/GoldenLeague/"..GoldenLeague().."/circle"))..{
		InitCommand=function(s) s:xy(_screen.cx,_screen.cy-200):zoom(2.5):blend('BlendMode_Add'):spin():effectmagnitude(0,0,-10):diffusealpha(0) end,
		StartTransitioningMessageCommand=function(s) s:sleep(LessonDoorDelay(AnimationSleep)+0.035):linear(0.3):diffusealpha(0.4) end, 
	};
	LoadActor(THEME:GetPathG("","_doors/GoldenLeague/"..GoldenLeague().."/dot"))..{
		InitCommand=function(s) s:Center() end,
		StartTransitioningMessageCommand=function(s) s:blend('BlendMode_Add');
			s:diffusealpha(0):sleep(LessonDoorDelay(AnimationSleep)+0.035):linear(0.7):addx(100):addy(-60):diffusealpha(0.6):linear(0.7):addx(100):addy(-60):diffusealpha(0);
		end,
	};
	LoadActor(THEME:GetPathG("","_doors/GoldenLeague/"..GoldenLeague().."/dot"))..{
		InitCommand=function(s) s:Center() end,
		StartTransitioningMessageCommand=function(s) s:blend('BlendMode_Add')
			s:diffusealpha(0):sleep(LessonDoorDelay(AnimationSleep)+0.035):linear(0.7):addx(-60):addy(-100):diffusealpha(0.6):linear(0.7):addx(-60):addy(-100):diffusealpha(0);
		end,
	};
	LoadActor(THEME:GetPathG("","_doors/GoldenLeague/"..GoldenLeague().."/dot"))..{
		InitCommand=function(s) s:Center() end,
		StartTransitioningMessageCommand=function(s) s:blend('BlendMode_Add')
			s:diffusealpha(0):sleep(LessonDoorDelay(AnimationSleep)+0.035):linear(0.7):addx(100):addy(100):diffusealpha(0.6):linear(0.7):addx(100):addy(100):diffusealpha(0);
		end,
	};
	LoadActor(THEME:GetPathG("","_doors/GoldenLeague/"..GoldenLeague().."/boots high"))..{
		InitCommand=function(s) s:xy(_screen.cx+186,_screen.cy+129):diffusealpha(0) end,
		StartTransitioningMessageCommand = function(s)
			s:zoom(1.167):sleep(LessonDoorDelay(AnimationSleep)+0.035):diffusealpha(1):decelerate(0.8)
			s:zoom(0.667):decelerate(0.4):addy(-10)
		end,
	};
	LoadActor(THEME:GetPathG("","_doors/GoldenLeague/"..GoldenLeague().."/boots low"))..{
		InitCommand=function(s) s:xy(_screen.cx+186,_screen.cy+129):diffusealpha(0) end,
		StartTransitioningMessageCommand = function(s)
			s:zoom(1.167):sleep(LessonDoorDelay(AnimationSleep)+0.035):diffusealpha(1):decelerate(0.8)
			s:zoom(0.667):diffusealpha(0.7):linear(0.3):diffusealpha(0);
		end,
	};
	LoadActor(THEME:GetPathG("","_doors/GoldenLeague/"..GoldenLeague().."/boots high"))..{
		InitCommand=function(s) s:xy(_screen.cx-186,_screen.cy+129):rotationy(-180):diffusealpha(0) end,
		StartTransitioningMessageCommand = function(s)
			s:zoom(1.167):sleep(LessonDoorDelay(AnimationSleep)+0.035):diffusealpha(1):decelerate(0.8)
			s:zoom(0.667):decelerate(0.4):addy(-10)
		end,
	};
	LoadActor(THEME:GetPathG("","_doors/GoldenLeague/"..GoldenLeague().."/boots low"))..{
		InitCommand=function(s) s:xy(_screen.cx-186,_screen.cy+129):rotationy(-180):diffusealpha(0) end,
		StartTransitioningMessageCommand = function(s)
			s:zoom(1.167):sleep(LessonDoorDelay(AnimationSleep)+0.035):diffusealpha(1):decelerate(0.8)
			s:zoom(0.667):diffusealpha(0.7):linear(0.3):diffusealpha(0);
		end,
	};
	LoadActor(THEME:GetPathG("","_doors/GoldenLeague/"..GoldenLeague().."/boots high"))..{
		InitCommand=function(s) s:xy(_screen.cx+347,_screen.cy-184):rotationy(-180):rotationz(-180):diffusealpha(0) end,
		StartTransitioningMessageCommand = function(s)
			s:zoom(1.167):sleep(LessonDoorDelay(AnimationSleep)+0.035):diffusealpha(1):decelerate(0.8)
			s:zoom(0.667):decelerate(0.4):addy(10)
		end,
	};
	LoadActor(THEME:GetPathG("","_doors/GoldenLeague/"..GoldenLeague().."/boots low"))..{
		InitCommand=function(s) s:xy(_screen.cx+347,_screen.cy-184):rotationy(-180):rotationz(-180):diffusealpha(0) end,
		StartTransitioningMessageCommand = function(s)
			s:zoom(1.167):sleep(LessonDoorDelay(AnimationSleep)+0.035):diffusealpha(1):decelerate(0.8)
			s:zoom(0.667):diffusealpha(0.7):linear(0.3):diffusealpha(0);
		end,
	};
	LoadActor(THEME:GetPathG("","_doors/GoldenLeague/"..GoldenLeague().."/boots high"))..{
		InitCommand=function(s) s:xy(_screen.cx-347,_screen.cy-184):rotationz(-180):diffusealpha(0) end,
		StartTransitioningMessageCommand = function(s)
			s:zoom(1.167):sleep(LessonDoorDelay(AnimationSleep)+0.035):diffusealpha(1):decelerate(0.8)
			s:zoom(0.667):decelerate(0.4):addy(10)
		end,
	};
	LoadActor(THEME:GetPathG("","_doors/GoldenLeague/"..GoldenLeague().."/boots low"))..{
		InitCommand=function(s) s:xy(_screen.cx-347,_screen.cy-184):rotationz(-180):diffusealpha(0) end,
		StartTransitioningMessageCommand = function(s)
			s:zoom(1.167):sleep(LessonDoorDelay(AnimationSleep)+0.035):diffusealpha(1):decelerate(0.8)
			s:zoom(0.667):diffusealpha(0.7):linear(0.3):diffusealpha(0);
		end,
	};	
};