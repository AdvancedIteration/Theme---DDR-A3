-- 選曲画面の背景。従来はこのファイルが無く、Fallback 連鎖で
-- ScreenWithMenuElements background(gold_background.avi / blue_background.avi)に落ちていた。
-- GALAXY STAGE(Scripts/07 Galaxy.lua の GalaxyBackgroundPath() が非 nil)のときだけ
-- 専用の動画に差し替え、それ以外は従来と同じ Model().."background" を出す。
--
-- IMPORTANT: 判断は訪問ごと(InitCommand と OnCommand)に行い、ファイル先頭では決めない。
-- ScreenSelectMusic は PersistScreens で残るため、Init が走らず OnCommand だけ来る訪問があり得る。
-- 同じパスを二度読まないよう、読み込んだパスをアクターごとに覚える(弱参照)。
local BG_TRACE = false

local loadedFor = setmetatable({}, { __mode = "k" })

local function Pick()
	if type(GalaxyBackgroundPath) == "function" then
		local ok, p = pcall(GalaxyBackgroundPath, "ScreenSelectMusic")
		if ok and type(p) == "string" and p ~= "" then return p, "galaxy" end
	end
	return THEME:GetPathB("ScreenWithMenuElements", "background/" .. Model() .. "background"), "normal"
end

local function Apply(s, why)
	local p, kind = Pick()
	if loadedFor[s] == p then return end
	local ok, err = pcall(function() s:Load(p):FullScreen() end)
	if not ok then
		Trace("[GalaxyBG] 背景の読み込みに失敗: " .. tostring(p) .. " : " .. tostring(err))
		return
	end
	loadedFor[s] = p
	if BG_TRACE then Trace("[GalaxyBG] 選曲の背景 = " .. kind .. " (" .. why .. ") " .. tostring(p)) end
end

return Def.ActorFrame{
	Def.Sprite{
		InitCommand = function(s) Apply(s, "init") end,
		OnCommand   = function(s) Apply(s, "on") end,
	},
}
