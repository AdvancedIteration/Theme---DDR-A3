-- Keep native F7/F8 actions and status text, but never open the F3 debug menu.
-- ScreenManager dispatches SystemLayer's Lua callbacks before ScreenDebugOverlay::Input.
-- Do not consume F7/F8: the native overlay must handle and display them normally.
local GUARD_KEY = "DDR_DEBUG_MENU_GUARD"
local installed

return Def.Actor{
	InitCommand=function(self)
		self:queuecommand("InstallGuard")
	end,
	InstallGuardCommand=function(self)
		local screen = self:GetParent()
		for _ = 1, 8 do
			if not screen or screen:GetName() == "ScreenSystemLayer" then break end
			screen = screen:GetParent()
		end
		assert(screen and screen:GetName() == "ScreenSystemLayer"
			and type(screen.AddInputCallback) == "function", "DebugMenuGuard: SystemLayer input unavailable")
		local previous = _G[GUARD_KEY]
		if previous then
		    -- A display/theme reload may already have destroyed the old SystemLayer.
		    local ok = pcall(function() previous.screen:RemoveInputCallback(previous.callback) end)
		    if not ok then Trace("[DebugMenuGuard] [InputGuardRebind] previous SystemLayer unavailable; installing current layer") end
		end
		local function Filter(event)
			local key = event and event.DeviceInput and event.DeviceInput.button
			key = tostring(key or (event and event.button) or ""):lower()
			if key == "devicebutton_f3" or key == "f3" then
				if event.type == "InputEventType_FirstPress" then
					Trace("[DebugMenuGuard] F3 blocked; native F7/F8 remain enabled")
				end
				-- FirstPress, Repeat and Release must all stop before the native overlay.
				return true
			end
			return false
		end
		screen:AddInputCallback(Filter)
		installed = { screen = screen, callback = Filter }
		_G[GUARD_KEY] = installed
		Trace("[DebugMenuGuard] installed before native debug input")
	end,
	OffCommand=function()
		if installed then pcall(function() installed.screen:RemoveInputCallback(installed.callback) end) end
		if _G[GUARD_KEY] == installed then _G[GUARD_KEY] = nil end
	end,
}
