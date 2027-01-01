local t = Def.ActorFrame{};

for pn in ivalues(GAMESTATE:GetHumanPlayers()) do
	t[#t+1] = LoadActor("FullCombo",pn);
end;

-- GAME OVER は decorations で描く(READY / HERE WE GO より下にするため。2026-09-27)

-- コースモードでは GAMESTATE:GetCurrentSong() が nil になり得る。
-- nilチェック無しで呼ぶとここでエラーになり、このoverlay全体の読み込みが失敗して
-- エンジン標準の表示(パーセンテージや難易度など)が代わりに出てしまう。
local curSong = GAMESTATE:GetCurrentSong();
local curTitle = curSong and curSong:GetDisplayFullTitle() or "";

if curTitle == "LET'S CHECK YOUR LEVEL!" then
	t[#t+1] = LoadActor("LET'S CHECK YOUR LEVEL!");
elseif type(LCYLActive) == "function" and LCYLActive() then
	t[#t+1] = LoadActor("LET'S CHECK YOUR LEVEL!", "World");   -- 適正レベル測定(Steps to the Star)の説明画像(Legacy の (World) を移植)
elseif IsLessonByDJ() then
	-- Keep captions above the field and score frame, including Reverse.
	t.InitCommand=function(s) s:draworder(2000) end
	t[#t+1]=Def.Actor{
		OnCommand=function() MESSAGEMAN:Broadcast("LessonStatus",{active=true}) end,
		OffCommand=function() MESSAGEMAN:Broadcast("LessonStatus",{active=false}) end,
	}
	t[#t+1]=LoadActor("Lesson by DJ","play",Language(),LessonMediaClock,Model())
end;

t[#t+1] = LoadActor("CourseTransition")
return t;