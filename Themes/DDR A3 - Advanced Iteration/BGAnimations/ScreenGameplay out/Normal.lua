-- COURSE_MODE : 演出の起点は OnCommand ではなく StartTransitioningMessageCommand。
-- この out 演出はゲームプレイ開始時にあらかじめ生成されるため、OnCommand だと
-- 曲が終わるずっと前にアニメーションが走り終わってしまい、実際に表示される
-- 段階ではドアが閉じきった状態しか見えない(=インの演出がスキップされて見える)。
-- なお StartTransitioningCommand(非メッセージ形式)はこのActorに届かないことを
-- 実機ログで確認済みのため、メッセージ形式を使う(Another も同じ形式)。
-- COURSE_MODE : コース終了時だけドア閉じを遅らせる。値の意味と理由は
-- BGAnimations/ScreenGameplay out/default.lua の同名定数のコメントを参照。
-- 3 ファイルで同じ値にすること。
local COURSE_OUT_EXTRA = 0.8
-- Lesson by DJ(背景動画の回)は曲の終わりの余韻を残す(2026-09-30)
local LBDJ_OUT_EXTRA = 1.0
local AnimationSleep = 1.35 + (GAMESTATE:IsCourseMode() and COURSE_OUT_EXTRA or 0)
	+ ((type(LessonByDJMovie) == "function" and LessonByDJMovie()) and LBDJ_OUT_EXTRA or 0)

return Def.ActorFrame{
	LoadActor(THEME:GetPathG("","_doors/background_black"))..{
		InitCommand=function(s) s:FullScreen():diffusealpha(0) end,
		StartTransitioningMessageCommand=function(s) s:sleep(AnimationSleep):linear(0.1):diffusealpha(1):sleep(0.3):linear(0.1):diffusealpha(0) end,
	};
	Def.Sprite{
		Texture=BackgroundCleared(),
		InitCommand=function(s) s:FullScreen():SetAllStateDelays(0.032):diffusealpha(0) end,
		-- B-1 : EVENT MODE の閉店なら CLEARED ではなく赤い背景にする。
		-- IMPORTANT: **Texture= では間に合わない**(この out はゲームプレイ開始時に
		--   生成されるので、そのとき EveryoneFailed はまだ false)。**鳴らす瞬間に読み直す**。
		StartTransitioningMessageCommand=function(s)
			if EveryoneFailed == true then
				local red = THEME:GetPathG("", "_doors/background_red", true)
				if red and red ~= "" then s:Load(red):FullScreen():SetAllStateDelays(0.032) end
			end
			s:sleep(AnimationSleep+0.3):linear(0.1):diffusealpha(1)
		end,
	};
	LoadActor(THEME:GetPathG("","_doors/squares"))..{
		InitCommand=function(s) s:FullScreen():blend(('BlendMode_Add')):diffusealpha(0) end,
		StartTransitioningMessageCommand=function(s) s:sleep(AnimationSleep+0.3):linear(0.1):diffusealpha(0.14) end,
	};
	Def.Sprite{
		Texture=THEME:GetPathG("","_doors/lines"),
		InitCommand=function(s) s:FullScreen():blend(('BlendMode_Add')):diffusealpha(0) end,
		StartTransitioningMessageCommand=function(s) s:sleep(AnimationSleep+0.3):linear(0.1):diffusealpha(0.14) end,
	};
	Def.ActorFrame{
	InitCommand=function(s) s:x(_screen.cx) end,	
		LoadActor(THEME:GetPathG("","_doors/"..GetCurrentModel().."/door up"))..{ 
			InitCommand=function(s) s:zoom(0.667):y(SCREEN_TOP+30):diffusealpha(0) end,
			StartTransitioningMessageCommand=function(s) s:sleep(AnimationSleep):linear(0.1):y(SCREEN_TOP+63):diffusealpha(1) end, 
		}; 
		LoadActor(THEME:GetPathG("","_doors/"..GetCurrentModel().."/door down"))..{  
			InitCommand=function(s) s:zoom(0.667):y(SCREEN_BOTTOM-30):diffusealpha(0) end,
			StartTransitioningMessageCommand=function(s) s:sleep(AnimationSleep):linear(0.1):y(SCREEN_BOTTOM-63):diffusealpha(1) end, 
		}; 		
	};
};