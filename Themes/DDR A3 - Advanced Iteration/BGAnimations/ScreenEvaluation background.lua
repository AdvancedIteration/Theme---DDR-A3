-- リザルト画面の背景(ScreenEvaluationSummary は .redir でここに来る)と、
-- リザルト以降で使う条件の確定。
--
-- IMPORTANT: **BGM はこのファイルでは鳴らさない**(2026-09-10 に移した)。
--   トータルリザルトには背景レイヤーが読み込まれないため、ここに ActorSound を置くと
--   トータルが無音になり、リザルトで決定を押した瞬間にも OffCommand で音が切れる。
--   実体は常駐レイヤーの BGAnimations/_ResultBGM.lua。→ docs/galaxy-stage.md
--
-- 背景は「条件」で決める。Extra / Encore を遊んだ回だけ _result background、
-- それ以外は従来どおり。**GalaxyActive() で決めてはいけない**: FINAL のリザルトでは
-- decorations が Extra 進出を確定させて ManualExtraStageLevel を 0 → 1 に上げるため、
-- まだ Extra を遊んでいないのに GALAXY 扱いになる(2026-09-10 実機で発生)。
--
-- 画面は PersistScreens で使い回されるので、判断はファイル先頭で決めず訪問ごとに行う。
local BG_TRACE = false

local screenName = (...) or Var "LoadingScreen"

local function PickBG()
	if type(ResultConditionBackgroundPath) == "function" then
		local ok, p = pcall(ResultConditionBackgroundPath, screenName)
		if ok and type(p) == "string" and p ~= "" then return p, "result" end
	end
	return THEME:GetPathB("ScreenWithMenuElements", "background/" .. Model() .. "background"), "normal"
end

-- 読み込んだパスをアクターごとに覚える(同じものを二度読まない。弱参照)
local loadedFor = setmetatable({}, { __mode = "k" })

local function ApplyBG(s, why)
	local p, kind = PickBG()
	if loadedFor[s] == p then return end
	local ok, err = pcall(function() s:Load(p):FullScreen() end)
	if not ok then
		Trace("[GalaxyBG] リザルトの背景の読み込みに失敗: " .. tostring(p) .. " : " .. tostring(err))
		return
	end
	loadedFor[s] = p
	if BG_TRACE then Trace("[GalaxyBG] リザルトの背景 = " .. kind .. " (" .. why .. ") " .. tostring(p)) end
end

return Def.ActorFrame {
	-- GALAXY STAGE : リザルト以降(トータル / ログアウト / THANK YOU)で使う条件を
	-- ここで 1 回だけ確定させる。以降の画面は ResultConditionName() を読むだけ。
	--
	-- IMPORTANT: InitCommand ではなく OnCommand。この画面は PersistScreens で使い回され、
	--   InitCommand は前の画面にいるあいだに走るため、STATSMAN がまだ前のステージを指す。
	-- IMPORTANT: トータルリザルトでは決め直さない(直前のリザルトの条件をそのまま使う)。
	Def.Actor{
		OnCommand=function(s)
			if screenName == "ScreenEvaluationSummary" then return end
			if screenName == "ScreenLCYLIntro" then return end   -- 2026-09-26: 導入画面も背景を共用(.redir)。条件は決め直さない
			if type(GalaxyMarkResult) == "function" then pcall(GalaxyMarkResult) end
		end,
	};

	Def.Sprite{
		InitCommand = function(s) ApplyBG(s, "init") end,
		OnCommand   = function(s) ApplyBG(s, "on") end,
	};
	(screenName == "ScreenEvaluationSummary") and LoadActor(
		THEME:GetPathB("", "_ResultBackgroundHandoff"), PickBG
	) or nil,
};
