-- オプション画面(ScreenPlayerOptions / Restricted / Dan)が閉じ始めたら、閉じ終わる(最前面が替わる)までの
-- 押下を捨てる(2026-10-30。選曲の「決定音が重なり、進まない」件)。
-- 原因(実機ログ 10/30 1:30): 閉じる途中はプロフィール保存で約 0.5 秒止まり、その間に押した Start を
--   エンジンのオプション画面が(遷移の待ちが終わった後で)もう一度「閉じる」に使う。決定音と保存
--   (SaveStatsXmlToDir)が 2 重になり 0.6 秒止まる。端を超えて閉じた直後に曲を決めようとすると起きやすい。
-- 閉じ始め = 最前面のオプション画面が一度「遷移中でない」になった後に「遷移中」へ変わった瞬間(開くときの遷移は数えない)。
-- SystemLayer の入力コールバックは各画面より先に走り、true を返すと画面へ届かない(_LCYLInputGuard と同じ)。
-- 離す(Release)は通す。
local GUARD_ENABLE = true
local IDLE_BEFORE_CLOSE = 0.25   -- 遷移中でない状態がこれだけ続いてから遷移中になったら「閉じ始め」(開く途中の 1 フレームを数えない)
-- 最終行の Start(2026-10-30 候補 E): エンジンは最終行の Start で SM_BeginFadingOut を出し、それを受けた
--   ScreenPlayerOptions が**書き出し前に**全員のプロフィールを保存し、書き出し後にもう一度保存する(exe で確認。
--   VERSUS で 0.35 秒止まる)。最終行の Start はここで先に受け取り、端で回って閉じるときと同じ
--   SM_ExportOptions で閉じる(保存は書き出し後の 1 回だけ)。決定音はエンジンと同じ Common start。
--   この画面は ShowExitRow=false なので最終行 = 閉じる行。行の数・見た目は変えない
local START_CLOSE_ON_LAST_ROW = true
local GUARD_KEY = "DDR_OPTIONS_CLOSE_GUARD"
local installed
local watch = { screen = nil, idleFrom = nil, closing = false, pendingClose = false }

local function IsOptionsScreen(top)
	if not top then return false end
	local ok, name = pcall(function() return top:GetName() end)
	return ok and type(name) == "string" and name:find("^ScreenPlayerOptions") ~= nil
end

return Def.ActorFrame{
	InitCommand=function(self)
		if not GUARD_ENABLE then return end
		self:queuecommand("InstallGuard")
		self:SetUpdateFunction(function()
			local top = SCREENMAN:GetTopScreen()
			if top ~= watch.screen then watch = { screen = top, idleFrom = nil, closing = false, pendingClose = false } end
			-- 最終行の Start で受け取った閉じる指示。入力コールバックの中では画面を動かさず、次のフレームのここで閉じる
			if watch.pendingClose then
				watch.pendingClose = false
				watch.closing = true
				local ok = pcall(function() top:StartTransitioningScreen("SM_ExportOptions") end)
				Trace(string.format("[OptionsCloseGuard] t=%.3f 最終行の Start で閉じます(SM_ExportOptions ok=%s)", GetTimeSinceStart(), tostring(ok)))
				if not ok then watch.closing = false end
				return
			end
			if watch.closing or not IsOptionsScreen(top) then return end
			local trans = false
			pcall(function() trans = top:IsTransitioning() end)
			local now = GetTimeSinceStart()
			if not trans then
				watch.idleFrom = watch.idleFrom or now
			elseif not (watch.idleFrom and now - watch.idleFrom >= IDLE_BEFORE_CLOSE) then
				watch.idleFrom = nil
			else
				watch.closing = true
				Trace(string.format("[OptionsCloseGuard] t=%.3f %s が閉じ始めました。閉じ終わるまで押下を捨てます",
					GetTimeSinceStart(), tostring(top:GetName())))
			end
		end)
	end,
	InstallGuardCommand=function(self)
		local screen = self:GetParent()
		for _ = 1, 8 do
			if not screen or screen:GetName() == "ScreenSystemLayer" then break end
			screen = screen:GetParent()
		end
		if not (screen and screen:GetName() == "ScreenSystemLayer" and type(screen.AddInputCallback) == "function") then
			Trace("[OptionsCloseGuard] SystemLayer が見つからないので働きません")
			return
		end
		local previous = _G[GUARD_KEY]
		if previous then pcall(function() previous.screen:RemoveInputCallback(previous.callback) end) end
		local function LastRowStart(event)
			if not (START_CLOSE_ON_LAST_ROW and event.type == "InputEventType_FirstPress" and event.GameButton == "Start") then return false end
			local pn = event.PlayerNumber
			local top = SCREENMAN:GetTopScreen()
			if not pn or top ~= watch.screen or not IsOptionsScreen(top) or watch.pendingClose then return false end
			-- 開き終わって落ち着いている(遷移中でない状態が IDLE_BEFORE_CLOSE 続いた)ときだけ
			if not (watch.idleFrom and GetTimeSinceStart() - watch.idleFrom >= IDLE_BEFORE_CLOSE) then return false end
			local ok, last = pcall(function()
				if top:IsTransitioning() then return false end
				return top:GetCurrentRowIndex(pn) == top:GetNumRows() - 1
			end)
			if not (ok and last) then return false end
			SOUND:PlayOnce(THEME:GetPathS("Common", "start"))
			watch.pendingClose = true
			return true
		end
		local function Filter(event)
			if not event then return false end
			local shortcut=DDR_OPTIONS_CLOSE_INPUT
			if not watch.closing and not watch.pendingClose and shortcut and shortcut.screen==SCREENMAN:GetTopScreen() and shortcut.filter(event) then watch.closing=true;return true end
			-- Consume a boundary move before ScreenOptions plays its row-change sound.
			local top=SCREENMAN:GetTopScreen()
			if not watch.closing and not watch.pendingClose and top==watch.screen and IsOptionsScreen(top)
				and watch.idleFrom and GetTimeSinceStart()-watch.idleFrom>=IDLE_BEFORE_CLOSE
				and event.PlayerNumber and (event.type=="InputEventType_FirstPress" or event.type=="InputEventType_Repeat") then
				local ok,edge=pcall(function()
					if top:IsTransitioning() then return false end
					local row=top:GetCurrentRowIndex(event.PlayerNumber)
					local b=event.GameButton
					return (row==0 and (b=="MenuUp" or b=="Up")) or (row==top:GetNumRows()-1 and (b=="MenuDown" or b=="Down"))
				end)
				if ok and edge then
					SOUND:PlayOnce(THEME:GetPathS("ScreenSelectMusic","swoosh"))
					watch.pendingClose=true
					Trace("[OptionsCloseGuard] boundary close before native row sound")
					return true
				end
			end
			if not watch.closing and LastRowStart(event) then return true end
			if watch.pendingClose and event.type ~= "InputEventType_Release" then return true end   -- 閉じるまでの 1 フレームも捨てる
            local blocked=DDR_OPTIONS_BLOCKED_INPUT
            if not watch.closing and not watch.pendingClose and blocked and blocked.screen==SCREENMAN:GetTopScreen() then
                if blocked.filter(event) then return true end
            end
			if not watch.closing or event.type == "InputEventType_Release" then return false end
			local top = SCREENMAN:GetTopScreen()
			if top ~= watch.screen then return false end
			if event.type == "InputEventType_FirstPress" then
				Trace(string.format("[OptionsCloseGuard] t=%.3f 閉じる途中の押下を捨てました btn=%s dev=%s",
					GetTimeSinceStart(), tostring(event.GameButton), tostring(event.DeviceInput and event.DeviceInput.button)))
			end
			return true
		end
		screen:AddInputCallback(Filter)
		installed = { screen = screen, callback = Filter }
		_G[GUARD_KEY] = installed
		Trace("[OptionsCloseGuard] installed")
	end,
	OffCommand=function()
		if installed then pcall(function() installed.screen:RemoveInputCallback(installed.callback) end) end
		if _G[GUARD_KEY] == installed then _G[GUARD_KEY] = nil end
	end,
}
