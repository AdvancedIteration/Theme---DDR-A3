local pn = ...;
local t = Def.ActorFrame {};
-- IMPORTANT: ファイルスコープの直呼びなので、pn が渡らない経路を作ると**即ハードエラー**になる
-- (現状はゲストでもダミープロファイルが返るので落ちない)。ゲストプレーに備えて 0 に倒す。
local CaloriesToday = 0
do
	local ok, v = pcall(function()
		return pn and PROFILEMAN:GetProfile(pn):GetCaloriesBurnedToday()
	end)
	if ok and type(v) == "number" then CaloriesToday = v end
end
-- Another の PR #30 の移植: OutFox 0.5 系はプロファイルの日付ごとの記録(CalorieData)が
-- 作られず「今日」が 0 になる。0 のときは今回の起動で遊んだ全ステージの合計で代える。
-- 0.4.19 は記録が作られるので、その日の 1 曲目より前以外は効かない。
if CaloriesToday <= 0 and pn then
	pcall(function()
		local sum = 0
		for i = 1, STATSMAN:GetStagesPlayed() do
			local ss = STATSMAN:GetPlayedStageStats(i)
			if ss then sum = sum + ss:GetPlayerStageStats(pn):GetCaloriesBurned() end
		end
		CaloriesToday = sum
	end)
end

-- 「今日」の段階(kcal の上限)。段階ごとに絵(kcal_00..28)が変わり、% はその上限に対する割合。
-- 900 を超えたら最後の段階のまま 100%。
local CAL_STEPS = { 5, 30, 50, 60, 70, 85, 100, 120, 150, 200, 220, 235, 250, 280, 300,
	330, 355, 400, 430, 450, 505, 550, 570, 600, 620, 700, 740, 870, 900 }

local CaloriesPercent = 100
local CaloriesStage = #CAL_STEPS - 1
for i, lim in ipairs(CAL_STEPS) do
	if CaloriesToday <= lim then
		CaloriesPercent = math.max(0, CaloriesToday) / lim * 100
		CaloriesStage = i - 1
		break
	end
end

-- バーの切り取り量(1% 刻み。0% で 1 = 全部隠す、100% で 0)
local CaloriesCrop = 1 - math.floor(CaloriesPercent) / 100

t[#t+1] = LoadActor("BASE");
t[#t+1] = LoadActor(Language().."kcal_base");

t[#t+1] = LoadFont("_itc avant garde pro bk 20px")..{
	InitCommand=function(s) s:player(pn):xy(41,-91):maxwidth(40):zoom(1.2) end,
	OnCommand=function(s)
	local CaloriesBurned = STATSMAN:GetCurStageStats():GetPlayerStageStats(pn):GetCaloriesBurned();
		s:settextf("%04.1f",CaloriesBurned) end,
};

t[#t+1] = LoadFont("_itc avant garde pro bk 20px")..{
	InitCommand=function(s) s:player(pn):xy(41,-59):maxwidth(40):zoom(1.2):diffuse(color("#000000")) end,
	OnCommand=function(s) s:settextf("%04.1f",CaloriesToday) end,
};

t[#t+1] = LoadActor("BAR")..{
	InitCommand=function(s) s:xy(207,40):rotationz(-90):cropright(1) end,
	OnCommand=function(s) s:linear(1):cropright(CaloriesCrop) end,
};

t[#t+1] = LoadFont("_itc avant garde std bk 50px")..{
	InitCommand=function(s) s:xy(100,46):diffuse(color("#3e3d3d")):maxwidth(90) end,
	OnCommand=function(s) s:settextf("%0.0f",CaloriesPercent) end,
};

t[#t+1] = Def.Sprite{
	OnCommand=function(self)
		self:Load(THEME:GetPathB("ScreenEvaluation",
			string.format("decorations/frame/kcal/%skcal_%02d", Language(), CaloriesStage)))
	end,
};

return t;
