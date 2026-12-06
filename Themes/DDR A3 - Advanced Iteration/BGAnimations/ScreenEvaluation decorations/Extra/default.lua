return Def.ActorFrame{
	Def.Sound{
		File=THEME:GetPathS("ScreenEvaluation","ExtraStage"),
		PlayExtraDecorationMessageCommand=function(s) s:sleep(1.5):queuecommand("Play") end,
		PlayCommand=function(s) s:play() end,
	},

	Def.ActorFrame{
		InitCommand=function(s) s:xy(_screen.cx,_screen.cy+177):diffusealpha(0) end,
		PlayExtraDecorationMessageCommand=function(s)
			s:stoptweening()
			s:sleep(1.5)
			s:diffusealpha(0.5):zoomx(8):zoomy(0.667)
			s:linear(0.25):zoomx(0.667*1.3):diffusealpha(1)
			s:decelerate(0.15):zoomx(0.667)
			s:sleep(1):queuecommand("Pulse")
		end,
		-- 登場後の明滅(2026-10-13 ユーザー指定。本家に合わせる。Legacy の間は本家と違った)。
		-- 1 秒待ってから、1.5 秒で完全に消える → 1.5 秒で戻る → 1.5 秒保つ、を繰り返す。
		PulseCommand=function(s)
			s:linear(1.5):diffusealpha(0)
			s:linear(1.5):diffusealpha(1)
			s:sleep(1.5)
			s:queuecommand("Pulse")
		end,
		-- EXTRA_SKIP : 進出を見送ったら告知を引っ込める。
		-- 確認ダイアログを出さない代わりに、これが「効いた」合図になる。
		SkipExtraStageMessageCommand=function(s)
			s:stoptweening():linear(0.2):diffusealpha(0)
		end,
		OffCommand=function(s) s:stoptweening():linear(0.1):zoomx(0.23):zoomy(0) end,
		LoadActor("bg"),
		LoadActor("tex")
	}
}