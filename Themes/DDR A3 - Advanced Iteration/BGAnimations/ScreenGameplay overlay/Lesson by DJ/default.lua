-- プレイ中の Lesson by DJ(HOW TO PLAY)の字幕。
-- 2026-09-30: 画面の読み込みから sleep で数えていたため曲とずれ、重なることもあった(ユーザー報告)。
--   **曲の再生位置(GetMusicSeconds)で出し入れする**ように作り直した。時刻は従来の値(DDR タイミングのとき = 曲の秒)のまま。
--   背景に本家の動画(字幕を消したもの)を出す回(Scripts/07 DanceStages.lua の LessonByDJMovie)は、
--   動画に残してある「D D R !」を Theme からは出さない(各言語共通の表示なので動画のものを使う)。
-- 時刻は下の表だけを触る。{ 画像, 出る秒, 消える秒, y のずらし, 動画のときも出すか }
local SUBS = {
	{ "IN THIS GAME",        5.8, 11.8 },
	{ "STEP ON THE ARROWS", 12.0, 16.7 },
	{ "FEEL THE RHYTHM",    16.8, 19.8 },
	{ "COM'ON",             20.0, 22.0 },
	{ "RIGHT!",             22.0, 24.0 },
	{ "LEFT!",              24.0, 26.0 },
	{ "UP! UP!",            26.0, 28.0 },
	{ "DOWN! DOWN!",        28.0, 30.0 },
	{ "UP! UP! UP!",        30.0, 34.0 },
	{ "SAY DOWN!",          34.0, 40.0, -10 },
	{ "OH YEAH! OH YEAH!",  40.5, 44.5 },
	{ "DON'T RETURN",       44.6, 49.0 },
	{ "COM'ON",             50.0, 52.0 },   -- Com'on, let me hear you say
	{ "RIGHT!",             52.0, 54.0 },
	{ "LEFT!",              54.0, 56.0 },
	{ "RIGHT! LEFT!",       56.0, 58.0 },
	{ "LEFT! RIGHT!",       58.0, 60.0 },
	{ "RIGHT! LEFT! LEFT!", 60.0, 64.0 },
	{ "LEFT! RIGHT! RIGHT!",64.0, 67.6 },
	{ "I WANNA",            68.0, 70.0 },
	{ "RIGHT! RIGHT! LEFT! LEFT! RIGHT! LEFT! RIGHT!", 70.0, 77.8, -10 },
	{ "JUMP!",              78.0, 79.8 },
	{ "JUMP!",              80.0, 81.8 },
	{ "JUMP!",              82.0, 83.8 },
	{ "LET ME",             84.5, 86.0 },
	{ "DOWN! DOWN! RIGHT!", 86.0, 86.8 },
	{ "D D R !",            87.0, 87.8, 0, "ddr" },
	{ "DOWN! DOWN! RIGHT!", 88.0, 88.8 },
	{ "D D R !",            89.0, 90.3, 0, "ddr" },
	{ "LET ME",             92.5, 94.0 },
	{ "DOWN! DOWN! RIGHT!", 94.0, 94.8 },
	{ "D D R !",            95.0, 95.8, 0, "ddr" },
	{ "DOWN! DOWN! RIGHT!", 96.0, 96.8 },
	{ "D D R !",            97.0, 98.3, 0, "ddr" },
}
local SUB_OFFSET = 0.0   -- 全体を前後にずらす(+ で遅く)

-- 描く層(2026-09-30): リバースのときは字幕が矢印・ステップゾーンの前に来て邪魔になる(ユーザー報告)ので、
-- underlay(動画より上・矢印より下)から読む。overlay から "over"、underlay から "under" を渡して呼ばれる。
local LAYER = ... or "over"
local function AnyReverse()
	for _, pn in ipairs(GAMESTATE:GetHumanPlayers()) do
		if IsReverse(pn) then return true end
	end
	return false
end
local wantLayer = "over"
pcall(function() if AnyReverse() then wantLayer = "under" end end)
if LAYER ~= wantLayer then return Def.Actor{} end
-- 日本語で動画を出す回は、動画に日本語字幕が入っているのでテーマの字幕を出さない
if type(LessonByDJJapanese) == "function" and LessonByDJJapanese()
	and type(LessonByDJMovie) == "function" and LessonByDJMovie() ~= nil then
	return Def.Actor{}
end

local withMovie = (type(LessonByDJMovie) == "function") and LessonByDJMovie() ~= nil

local t = Def.ActorFrame{
	InitCommand=function(s)
		s:x(_screen.cx):y(SCREEN_BOTTOM-117):zoom(0.667)
		local shown = {}
		s:SetUpdateFunction(function(self)
			local sec = -9999
			pcall(function() sec = GAMESTATE:GetSongPosition():GetMusicSeconds() end)
			sec = sec - SUB_OFFSET
			for i, e in ipairs(SUBS) do
				local on = sec >= e[2] and sec < e[3]
				if shown[i] ~= on then
					shown[i] = on
					local c = self:GetChild("Sub" .. i)
					if c then c:visible(on) end
				end
			end
		end)
	end,
}
for i, e in ipairs(SUBS) do
	if not (withMovie and e[5] == "ddr") then
		t[#t+1] = LoadActor(e[1] .. ".png")..{
			Name = "Sub" .. i,
			InitCommand=function(s) s:y(e[4] or 0):visible(false) end,
		}
	end
end
return t
