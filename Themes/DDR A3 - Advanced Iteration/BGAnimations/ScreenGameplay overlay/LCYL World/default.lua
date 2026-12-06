-- 適正レベル測定(Steps to the Star)の説明画像 3 枚。Legacy の「LET'S CHECK YOUR LEVEL! (World)」を移植。
-- IMPORTANT: 起点は OnCommand(画面の開始)。InitCommand だとステージ情報画面の間の事前準備で走り終わる。
local IMG = {   -- { 画像, 出す時刻(秒), 出している秒数 }
	{ "1", 3.0, 2.7 },
	{ "2", 6.0, 3.7 },
	{ "3", 10.0, 4.3 },
}
local t = Def.ActorFrame{
	InitCommand=function(s) s:x(_screen.cx):y(SCREEN_BOTTOM-100):zoom(0.55) end,
}
for _, v in ipairs(IMG) do
	t[#t+1] = LoadActor(v[1])..{
		InitCommand=function(s) s:diffusealpha(0) end,
		OnCommand=function(s) s:stoptweening():diffusealpha(0):sleep(v[2]):diffusealpha(1):sleep(v[3]):diffusealpha(0) end,
	}
end
return t
