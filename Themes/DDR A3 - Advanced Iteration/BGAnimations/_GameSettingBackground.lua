-- GAME SETTING(メニュー / PLAYER / SYSTEM / SHORTCUT)共通の背景。
-- 各画面の "<画面名> background.redir" がこのファイルを指す。
local MOVIE = "BGAnimations/ScreenWithMenuElements background/_galaxy background.mp4"
return Def.ActorFrame{
	Def.Quad{ InitCommand=function(s) s:FullScreen():diffuse(color("#000000")) end },
	Def.Sprite{
		InitCommand=function(s)
			local path = THEME:GetCurrentThemeDirectory() .. MOVIE
			if FILEMAN:DoesFileExist(path) then
				s:Load(path):FullScreen()
			else
				Trace("[GameSettingBG] 動画が見つかりません " .. path)
				s:visible(false)
			end
		end,
	},
}
