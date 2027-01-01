-- THANK YOU FOR PLAYING(ScreenGameOver)の背景。
-- **リザルト / トータルリザルトと同じ動画**を出す(2026-09-11 ユーザー指定):
--   babylon → _result background / galaxy → _galaxy background。条件の無い回は標準背景。
--   (2026-09-10 の「babylon のときだけ」は撤回。galaxy の回が連動していなかった)
--
-- IMPORTANT: この画面は metrics の ResetGameState=true で GAMESTATE と STATSMAN が使えないが、
--   **素の Lua グローバルは消えない**ので、リザルトで控えた条件(GALAXY_RESULT)はそのまま読める。
--   条件は BGAnimations/ScreenSelectStyle in.lua がセッション開始で捨てるため、
--   起動直後やアトラクトでは nil = 何も出さない。→ docs/galaxy-stage.md
--
-- IMPORTANT: この画面はもともと背景レイヤーを持っていなかった(テーマにも _fallback にも無く、
--   汎用の Screen background に落ちていた)。新規フォルダなので反映には再起動が要る。
--
-- IMPORTANT: 無いパスを Load すると起動を止めるダイアログになる。パスの存在確認は
--   Scripts/07 Galaxy.lua の ResultConditionBackgroundPath が FILEMAN で行っている。
local BG_TRACE = false

local screenName = Var "LoadingScreen"

-- 条件があればリザルトと同じ動画、無ければ**テーマの標準背景**。
-- IMPORTANT: 条件が無いときに何も出さないと真っ黒になる(2026-09-10 ユーザー報告)。
--   「通常プレイと同じ」= 標準背景を出すこと。
local function PickBG()
	if type(ThankYouBackgroundPath) == "function" then
		local ok, p = pcall(ThankYouBackgroundPath)
		if ok and type(p) == "string" and p ~= "" then return p, "result" end
	end
	return THEME:GetPathB("ScreenWithMenuElements", "background/" .. Model() .. "background"), "normal"
end

local loadedFor = setmetatable({}, { __mode = "k" })

local function ApplyBG(s, why)
	local p, kind = PickBG()
	if p == nil or p == "" then s:visible(false) return end
	s:visible(true)
	if loadedFor[s] == p then return end
	local ok, err = pcall(function() s:Load(p):FullScreen() end)
	if not ok then
		Trace("[GalaxyBG] THANK YOU の背景の読み込みに失敗: " .. tostring(p) .. " : " .. tostring(err))
		s:visible(false)
		return
	end
	loadedFor[s] = p
	if BG_TRACE then Trace("[GalaxyBG] THANK YOU の背景 = " .. tostring(kind) .. " (" .. why .. ") " .. tostring(p)) end
end

return Def.ActorFrame{
	Def.Sprite{
		InitCommand = function(s) s:visible(false); ApplyBG(s, "init") end,
		OnCommand   = function(s) ApplyBG(s, "on") end,
	};
};
