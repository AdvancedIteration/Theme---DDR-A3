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
	t[#t+1] = LoadActor("LCYL World");   -- 適正レベル測定(Steps to the Star)の説明画像(Legacy の (World) を移植)
elseif curTitle == "Lesson by DJ" then
	-- 字幕は曲の再生位置で出す。背景の本家の動画は日本語字幕を消してあるので、動画の回もテーマの字幕を出す
	t[#t+1] = LoadActor("Lesson by DJ", "over");   -- リバースのときは underlay 側が描く
end;

t[#t+1] = LoadActor("CourseTransition")
return t;