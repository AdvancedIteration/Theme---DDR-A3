-- 動画と音声の言語は本体の言語で決める(2026-09-30。タイトル系の表示 ArcadeDecorations と同じ基準)
-- ja = 日本語 / ko = 韓国語 / それ以外 = 英語
local function HowToLang()
	local l = ""
	pcall(function() l = THEME:GetCurLanguage() or "" end)
	if l == "ja" then return "jp_" end
	if l == "ko" then return "kor_" end
	return "en_"
end

-- タイトル(アトラクト)の HOW TO PLAY。2026-09-30 に Legacy と同じ**動画版**へ差し替えた(ユーザー指定)。
-- 旧版(静止画 background.png + how.lua + Lesson by DJ の字幕を実際の譜面で流す)は
-- 退避/DDR A3 unused HowToPlay (static)/ にある。
-- 動画は <言語><モデル>howtoplay.mp4(Legacy から複製。約 41 秒・1316x720)、音は <言語>music.ogg(韓国語は en の redir)。
-- IMPORTANT: 動画に合わせて metrics.ini [ScreenHowToPlay] UsePlayer=false(譜面を流さない)。
-- 画面の長さは metrics の TimerSeconds(42)。白のフェードアウトはその直前(39.8 秒から 1.2 秒)。
local FADE_OUT_AT  = 39.8
local FADE_OUT_SEC = 1.2

local t = Def.ActorFrame{}

t[#t+1] = Def.ActorFrame{
	LoadActor(HowToLang()..Model().."howtoplay")..{
		InitCommand=function(self) self:Center():FullScreen() end,
		OnCommand=function(self) self:play() end,
	},
	LoadActor(HowToLang().."music")..{
		OnCommand=function(self) self:play() end,
	},
}

-- 入場の白フェード / 終わりの白フェード(Legacy と同じ)
t[#t+1] = Def.Quad{
	InitCommand=function(s) s:diffuse(color("#ffffff")):FullScreen():diffusealpha(1) end,
	OnCommand=function(s) s:sleep(0.01):linear(0.25):diffusealpha(0) end,
}
t[#t+1] = Def.Quad{
	InitCommand=function(s) s:diffuse(color("#ffffff")):FullScreen():diffusealpha(0) end,
	OnCommand=function(s) s:sleep(FADE_OUT_AT):linear(FADE_OUT_SEC):diffusealpha(1) end,
}

-- PASELI / START などの飾りは他の画面と共通のものを使う(Legacy は同じ内容をこのファイルに持っていた)
t[#t+1] = LoadActor(THEME:GetPathG("", "ArcadeDecorations"))

return t
