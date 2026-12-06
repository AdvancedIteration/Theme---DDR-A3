-- ショートカットの割り当て一覧と変更・リセットダイアログ。

local SCREEN_NAME = "ScreenGameSettingShortcut"
local PANEL_W, PANEL_H = 600, 350
local SELECTOR_W, SELECTOR_H = 280, 68
local SELECTOR_BORDER = color("#2A9AA8")
local SELECTOR_BG = color("#2A2A2A")
local SELECTOR_CURSOR = color("#E83CC8")
local TEXT_YELLOW = color("#FFE400")
local TEXT_WHITE = color("#FFFFFF")

-- 割り当てを受け付けないボタン(エンジンが使う)。Back はキャンセルに使う。
local REJECT_GAME_BUTTONS = { Start = true, Back = true, Coin = true, Operator = true }
local REJECT_DEVICE_BUTTONS = {
	["enter"] = true, ["KP enter"] = true, ["escape"] = true, ["scroll lock"] = true, ["pause"] = true,
	["F1"] = true, ["F2"] = true, ["F3"] = true, ["F4"] = true, ["F5"] = true, ["F6"] = true,
	["F7"] = true, ["F8"] = true, ["F9"] = true, ["F10"] = true, ["F11"] = true, ["F12"] = true,
}
local CLEAR_DEVICE_BUTTON = "backspace"   -- ダイアログ中にこのキーで未設定に戻す

local MENU_PAIRS = {
	{"MenuLeft", "MenuUp"}, {"MenuUp", "MenuRight"}, {"MenuRight", "MenuDown"},
	{"MenuDown", "MenuLeft"}, {"MenuLeft", "MenuRight"}, {"MenuUp", "MenuDown"},
}
local PANEL_PAIRS = {
	{"Left", "Up"}, {"Up", "Right"}, {"Right", "Down"},
	{"Down", "Left"}, {"Left", "Right"}, {"Up", "Down"},
}
local ORIGINAL_PANEL_PAIR = {
	StyleToggle={"Up", "Down"}, PaneDetail={"Left", "Up"}, PaneScores={"Left", "Down"},
	CategoryPopup={"Left", "Right"},
}

local ACTION_LABEL = {
    DifficultyEasier="難易度を下げる", DifficultyHarder="難易度を上げる",
	StyleToggle   = "プレースタイル切り替え",
	PaneDetail    = "スコア詳細表示",
	PaneScores    = "ターゲット表示",
	CategoryPopup = "ソートメニュー表示",
	TargetUp      = "ターゲット変更 (上方向)",
	TargetDown    = "ターゲット変更 (下方向)",
}

local G = (type(GSText) == "function") and GSText or function(k, f) return f end

local function SettingBindingLabel(binding)
	return ShortcutLabel(binding, G("ScGridKeypad", "テンキー"))
end

local function PlayPanelSound(name)
	local path
	pcall(function() path=THEME:GetPathS("",name,true) end)
	if path and path~="" then pcall(function() SOUND:PlayOnce(path) end) end
end

local function PlayerOf(pnShort)
	return (pnShort == "P2") and PLAYER_2 or PLAYER_1
end

local function DeviceButtonOf(event)
	local btn
	pcall(function() btn = tostring(event.DeviceInput.button) end)
	if not btn then return nil end
	return (string.gsub(btn, "^DeviceButton_", ""))
end

local function PairIdentity(binding)
	local parsed = ShortcutParse(binding)
	if not parsed or parsed.kind ~= "GB" or #parsed.buttons ~= 2 then return nil end
	local buttons = { parsed.buttons[1], parsed.buttons[2] }
	table.sort(buttons)
	return table.concat(buttons, "+")
end

local function PairBinding(pair)
	return "GB:" .. pair[1] .. "+" .. pair[2]
end

local function DedicatedMenuButtons()
	local value = true
	pcall(function() value = PREFSMAN:GetPreference("OnlyDedicatedMenuButtons") end)
	return value ~= false and value ~= 0 and value ~= "0"
end

local function OrderedPairs(source, preferred)
	local result, used = {}, {}
	local function add(pair)
		if not pair then return end
		local binding, identity = PairBinding(pair), PairIdentity(PairBinding(pair))
		if identity and not used[identity] then
			used[identity] = true
			result[#result+1] = binding
		end
	end
	add(preferred)
	for _, pair in ipairs(source) do add(pair) end
	return result
end

local function CaptureFrame()
	local panel, msg, hint, confirm, selectorFrame, selectorText, leftArrow, rightArrow
	local pending, notice = nil, nil
	local active  = false
	local actions = {
		"StyleToggle", "CategoryPopup", "PaneDetail", "PaneScores",
		"TargetUp", "TargetDown", "DifficultyEasier", "DifficultyHarder",
	}
	local row, column = 1, 1
	local hintRow, exitRow = #actions+1, #actions+2
	local grid, cursor, hintValue
	local cells = {}
	local xOffset = math.min(250, SCREEN_WIDTH * 0.29)
	local cellWidth = math.min(208, SCREEN_WIDTH * 0.24)
	local rowStep = 28
	local first = -138
	local hintY, exitY = first+(#actions+1)*rowStep, first+(#actions+3)*rowStep

	local function RefreshGrid()
		for i, action in ipairs(actions) do
			for side, player in ipairs({PLAYER_1, PLAYER_2}) do
				cells[i][side]:settext(SettingBindingLabel(ShortcutGet(action, player)))
			end
		end
		local bindingMode = ShortcutHintMode()=="Binding"
		local label = bindingMode and G("HintBinding", "設定キー表示")
			or G("HintArcade", "本家表示")
		hintValue:settext(bindingMode and ("◀  "..label) or (label.."  ▶"))
		if row == hintRow then
			cursor:xy(0,hintY):zoomx(2.1)
		elseif row == exitRow then
			cursor:xy(0,exitY):zoomx(0.8)
		else
			cursor:xy(column == 1 and -xOffset or xOffset,first+(row-1)*rowStep):zoomx(1)
		end
	end
	local added   = false   -- AddInputCallback 済みか
	local callbackScreen = nil
	local target  = nil     -- { action, pnShort, pn }
	local mode    = "choose"   -- "choose" = 組み合わせ選択＋単独キー直接入力 / "reset" = 既定値確認
	local choices, choiceIndex = {}, 1

	local function Redirect(on)
		for _, pn in ipairs({PLAYER_1, PLAYER_2}) do
			pcall(function() SCREENMAN:set_input_redirected(pn, on) end)
		end
	end

	local function SetVisible(v)
		for _, a in pairs({ panel, msg, hint, confirm, selectorFrame }) do a:visible(v) end
		grid:visible(not v)
	end

	local function BuildChoices(action)
		local result, seen = {}, {}
		local current = ShortcutGet(action, target.pn)
		local function add(kind, binding, label)
			local identity = PairIdentity(binding) or binding or kind
			if not seen[identity] then
				seen[identity] = true
				result[#result+1] = { kind=kind, binding=binding, label=label }
			end
		end
		local parsed = ShortcutParse(current)
		local currentMenu, currentPanel
		if parsed and parsed.kind == "GB" and #parsed.buttons == 2 then
			local menu = string.match(parsed.buttons[1], "^Menu") and string.match(parsed.buttons[2], "^Menu")
			if menu then currentMenu = parsed.buttons else currentPanel = parsed.buttons end
		end
		local function addGroup(kind, source, preferred, formatKey, fallback)
			for _, binding in ipairs(OrderedPairs(source, preferred)) do
				add(kind, binding, string.format(G(formatKey, fallback), SettingBindingLabel(binding)))
			end
		end
		local function addMenu()
			addGroup("binding", MENU_PAIRS, currentMenu, "ScMenuPair", "Menuキー: %s")
		end
		local function addPanel()
			addGroup("binding", PANEL_PAIRS, ORIGINAL_PANEL_PAIR[action] or currentPanel, "ScPanelPair", "パネル: %s")
		end
		if DedicatedMenuButtons() then addMenu(); addPanel() else addPanel(); addMenu() end
		if B2LKeypadAvailable and B2LKeypadAvailable[target.pnShort] then
			for _,key in ipairs({0,100,1,2,3,4,5,6,7,8,9,10,11}) do
				local binding="DB:B2L"..target.pnShort..":"..key
				add("binding",binding,SettingBindingLabel(binding))
			end
		end
		return result
	end

	local function RefreshCandidate()
		local title=target.pnShort.." "..G("Sc"..target.action,ACTION_LABEL[target.action])
		local current=SettingBindingLabel(ShortcutGet(target.action,target.pn))
		local body, selectorColor
		if mode == "choose" then
			if pending ~= nil then
				body = pending=="" and G("ScUnassign", "未設定")
					or string.format(G("ScSingleCandidate", "単独キー: %s"), SettingBindingLabel(pending))
				selectorColor = pending=="" and TEXT_WHITE or TEXT_YELLOW
			else
				local item = choices[choiceIndex]
				body = item and item.label or "---"
				selectorColor = TEXT_WHITE
			end
		elseif mode == "reset" then
			body = string.format(G("ScResetTo", "既定値に戻します: %s"), SettingBindingLabel(pending))
			selectorColor = TEXT_WHITE
		end
		msg:settext(title.."\n"..string.format(G("ScCurrent","現在: %s"),current))
		selectorText:settext(body):diffuse(selectorColor or TEXT_WHITE)
		leftArrow:visible(mode=="choose" and choiceIndex > 1)
		rightArrow:visible(mode=="choose" and choiceIndex < #choices)
		local defaultHint = mode == "choose" and G("ScHintChoose", "左右で組み合わせを選択\nキーを押すと単独キー")
			or mode == "reset" and G("ScHintReset", "Start(Enter): 決定\nEsc: 戻る")
			or G("ScHintCapture", "Esc: 戻る / Backspace: 未設定にする")
		hint:settext(notice or (defaultHint:gsub("\\n", "\n"))):diffuse(notice and color("#FF4040") or TEXT_WHITE)
		confirm:settext(mode=="choose" and (G("ScHintConfirm", "■ 決定\nBackspace 未設定\nESC 戻る"):gsub("\\n", "\n")) or ""):diffusealpha(1)
	end
	local function CheckCandidate(binding,event)
		local issue=ShortcutRegistrationIssue(target.action,target.pn,binding,event)
		if issue then
			pending=nil
			notice=issue=="used" and G("ScUsed","そのキーは既に使われています。")
				or G("ScMapped","そのキーは本体の操作に使われています。")
		else pending=binding; notice=nil end
		RefreshCandidate()
		return issue==nil
	end

	local function Close()
		active = false
		SetVisible(false)
		RefreshGrid()
	end

	local function Open(action, pnShort, newMode)
		target = { action = action, pnShort = pnShort, pn = PlayerOf(pnShort) }
		mode = newMode or "choose"
		pending,notice=nil,nil
		active = true
		if mode=="reset" then
			pending=ShortcutDefault(action)
		else
			choices=BuildChoices(action)
			choiceIndex=1
			local current=ShortcutGet(action,target.pn)
			local identity=PairIdentity(current) or current
			for i,item in ipairs(choices) do
				if item.kind~="capture" and (PairIdentity(item.binding) or item.binding)==identity then choiceIndex=i; break end
			end
		end
		RefreshCandidate()
		SetVisible(true)
	end

	local listActor
	local leaving = false
	local function OnInput(event)
		if leaving then return true end
		if not active then
			local first = event.type == "InputEventType_FirstPress"
			if not first and event.type ~= "InputEventType_Repeat" then return true end
			local button, raw, key = event.GameButton, event.button, DeviceButtonOf(event)
			local oldRow, oldColumn = row, column
			if button=="MenuUp" or button=="Up" or raw=="Up" or key=="up" then
				row = math.max(1, row-1)
			elseif button=="MenuDown" or button=="Down" or raw=="Down" or key=="down" then
				row = math.min(exitRow, row+1)
			elseif button=="MenuLeft" or button=="Left" or raw=="Left" or key=="left" then
				if row == hintRow then
					if ShortcutHintMode() ~= "Arcade" then
						WritePrefToFile("ShortcutHintMode", "Arcade")
						PlayPanelSound("Profile Move")
						RefreshGrid()
					end
				elseif row < hintRow then column = 1 end
			elseif button=="MenuRight" or button=="Right" or raw=="Right" or key=="right" then
				if row == hintRow then
					if ShortcutHintMode() ~= "Binding" then
						WritePrefToFile("ShortcutHintMode", "Binding")
						PlayPanelSound("Profile Move")
						RefreshGrid()
					end
				elseif row < hintRow then column = 2 end
			elseif first then
				if button=="Back" or key=="escape" then
					leaving = true
					PlayPanelSound("_Screen cancel")
					listActor:queuecommand("Leave")
				elseif button=="Start" or raw=="Start" or key=="enter" or key=="KP enter" then
					if actions[row] then
						PlayPanelSound("Common start")
						Open(actions[row], "P"..column, "choose")
					elseif row == exitRow then
						leaving = true
						PlayPanelSound("Common start")
						listActor:queuecommand("Leave")
					end
				elseif actions[row] and (button=="Select" or raw=="Select" or key=="delete") then
					PlayPanelSound("Common start")
					Open(actions[row], "P"..column, "reset")
				end
			end
			if row~=oldRow or column~=oldColumn then
				PlayPanelSound("Profile Move")
				RefreshGrid()
			end
			return true
		end
		if event.type ~= "InputEventType_FirstPress" then return true end
		local gb = event.GameButton
		if gb == "Back" or DeviceButtonOf(event)=="escape" then
			Trace("[Shortcut] " .. mode .. " cancelled")
			PlayPanelSound("_Screen cancel")
			Close()
			return true
		end
		local dbtn = DeviceButtonOf(event)
		local raw = event.button
		if mode=="choose" and (gb=="MenuLeft" or raw=="Left") then
			if choiceIndex <= 1 then return true end
			choiceIndex=choiceIndex-1
			pending,notice=nil,nil; PlayPanelSound("Profile Move"); RefreshCandidate(); return true
		end
		if mode=="choose" and (gb=="MenuRight" or raw=="Right") then
			if choiceIndex >= #choices then return true end
			choiceIndex=choiceIndex+1
			pending,notice=nil,nil; PlayPanelSound("Profile Move"); RefreshCandidate(); return true
		end
		if gb=="Start" or dbtn=="enter" or dbtn=="KP enter" then
			if mode=="choose" then
				if notice then return true end
				local item=choices[choiceIndex]
				local binding=pending~=nil and pending or (item and item.binding)
				if binding~=nil and CheckCandidate(binding) then
					PlayPanelSound("Common start")
					ShortcutSet(target.action,target.pn,binding)
					Trace("[Shortcut] confirmed "..target.pnShort.." "..target.action.." -> "..binding)
					Close()
				end
			elseif pending~=nil and CheckCandidate(pending) then
				PlayPanelSound("Common start")
				ShortcutSet(target.action,target.pn,pending)
				Trace("[Shortcut] confirmed "..target.pnShort.." "..target.action.." -> "..pending)
				Close()
			end
			return true
		end
		if mode=="reset" then return true end
		if gb ~= nil and gb ~= "" and REJECT_GAME_BUTTONS[gb] then
			pending=nil; notice=G("ScMapped","そのキーは本体の操作に使われています。"); RefreshCandidate(); return true
		end
		if dbtn == CLEAR_DEVICE_BUTTON then
			if CheckCandidate("") then PlayPanelSound("Profile Move") end
			return true
		end
		if dbtn and REJECT_DEVICE_BUTTONS[dbtn] then
			pending=nil; notice=G("ScMapped","そのキーは本体の操作に使われています。"); RefreshCandidate(); return true
		end
		local binding = ShortcutFromEvent(event)
		if not binding then return true end
		if CheckCandidate(binding,event) then PlayPanelSound("Profile Move") end
		return true
	end

	local function gridText(x, y, width, label, foreground, register)
		return Def.BitmapText{
			Font="_helveticaneuelt w1g 75 bd 24px", Text=label,
			InitCommand=function(s)
				s:xy(x,y):zoom(0.63):maxwidth(width/0.63):diffuse(foreground):shadowlength(0)
				if register then register(s) end
			end,
		}
	end

	local listing = Def.ActorFrame{InitCommand=function(s)
		grid=s
		s:xy(SCREEN_CENTER_X,SCREEN_CENTER_Y)
	end}
	local listWidth = xOffset * 2 + cellWidth + 28
	listing[#listing+1] = Def.Quad{InitCommand=function(s)
		s:y((first-rowStep+exitY)/2):setsize(listWidth,exitY-first+2*rowStep):diffuse(color("0,0,0,0.82"))
	end}
	listing[#listing+1] = Def.Quad{InitCommand=function(s)
		cursor=s
		s:setsize(cellWidth,rowStep-3):diffuse(color("#762C70"))
	end}
	listing[#listing+1] = gridText(-xOffset,first-rowStep,cellWidth,"1P",TEXT_YELLOW)
	listing[#listing+1] = gridText(xOffset,first-rowStep,cellWidth,"2P",TEXT_YELLOW)
	for index, action in ipairs(actions) do
		local pair = {}
		cells[index] = pair
		local y = first+(index-1)*rowStep
		listing[#listing+1] = gridText(0,y,2*xOffset-cellWidth-16,G("Sc"..action,ACTION_LABEL[action]),TEXT_YELLOW)
		listing[#listing+1] = gridText(-xOffset,y,cellWidth-14,"",TEXT_WHITE,function(s) pair[1]=s end)
		listing[#listing+1] = gridText(xOffset,y,cellWidth-14,"",TEXT_WHITE,function(s) pair[2]=s end)
	end
	listing[#listing+1] = gridText(96,hintY,185,"",TEXT_WHITE,function(s) hintValue=s end)
	listing[#listing+1] = gridText(-100,hintY,190,G("ScGridHints","操作案内の表示"),TEXT_YELLOW)
	listing[#listing+1] = gridText(0,exitY,cellWidth-14,G("ScGridExit","EXIT"),TEXT_WHITE)

	return Def.ActorFrame{
		B2LKeypadActionMessageCommand=function(s,params)
			if not active or mode~="choose" or not target or params.Side~=target.pnShort then return end
			local binding="DB:B2L"..params.Side..":"..tostring(params.Key)
			if CheckCandidate(binding) then PlayPanelSound("Profile Move") end
		end,
		InitCommand = function(s)
			listActor=s
			s:draworder(200)
		end,
		OnCommand = function(s)
			RefreshGrid()
			s:queuecommand("BindInput")
		end,
		BindInputCommand = function()
			callbackScreen=SCREENMAN:GetTopScreen()
			if not callbackScreen or callbackScreen:GetName()~=SCREEN_NAME then return end
			callbackScreen:AddInputCallback(OnInput)
			added=true
			Redirect(true)
		end,
		LeaveCommand = function()
			Redirect(false)
			if callbackScreen then callbackScreen:StartTransitioningScreen("SM_GoToPrevScreen") end
		end,
		OffCommand = function(s)
			Redirect(false)
			if callbackScreen and added then callbackScreen:RemoveInputCallback(OnInput) end
			added=false; callbackScreen=nil
		end,
		listing,
		Def.Quad{
			InitCommand = function(s)
				panel = s
				s:xy(SCREEN_CENTER_X, SCREEN_CENTER_Y):setsize(PANEL_W, PANEL_H)
					:diffuse(color("0,0,0,1")):visible(false)
			end,
		},
		Def.BitmapText{
			Font = "_helveticaneuelt w1g 75 bd 24px",
			InitCommand = function(s)
				msg = s
				s:xy(SCREEN_CENTER_X, SCREEN_CENTER_Y - 105):zoom(0.68):diffuse(TEXT_WHITE):shadowlength(0)
					:wrapwidthpixels(PANEL_W / 0.6 - 40):visible(false)
			end,
		},
		Def.ActorFrame{
			InitCommand=function(s)
				selectorFrame=s;s:xy(SCREEN_CENTER_X,SCREEN_CENTER_Y-5):visible(false)
			end,
			Def.Quad{InitCommand=function(s) s:setsize(SELECTOR_W,SELECTOR_H):diffuse(SELECTOR_BORDER) end},
			Def.Quad{InitCommand=function(s) s:setsize(SELECTOR_W-4,SELECTOR_H-4):diffuse(SELECTOR_BG) end},
			Def.Quad{InitCommand=function(s)
				s:setsize(SELECTOR_W-6,SELECTOR_H-6):diffuseshift():effectperiod(1.2)
					:effectcolor1(color("0.91,0.24,0.78,0.25")):effectcolor2(color("0.91,0.24,0.78,0.5"))
			end},
			Def.BitmapText{
				Font="_helveticaneuelt w1g 75 bd 24px",
				InitCommand=function(s)
					selectorText=s;s:zoom(0.72):maxwidth((SELECTOR_W-36)/0.72):diffuse(TEXT_WHITE):shadowlength(0)
				end,
			},
			Def.BitmapText{Font="Common Normal",Text="◀",InitCommand=function(s) leftArrow=s;s:x(-SELECTOR_W/2-28):zoom(0.7):diffuse(TEXT_WHITE) end},
			Def.BitmapText{Font="Common Normal",Text="▶",InitCommand=function(s) rightArrow=s;s:x( SELECTOR_W/2+28):zoom(0.7):diffuse(TEXT_WHITE) end},
		},
		Def.BitmapText{
			Font="_helveticaneuelt w1g 75 bd 24px",
			InitCommand=function(s)
				confirm=s;s:xy(SCREEN_CENTER_X,SCREEN_CENTER_Y+120):zoom(0.52):diffuse(TEXT_YELLOW):shadowlength(0):visible(false)
			end,
		},
		Def.BitmapText{
			Font = "_helveticaneuelt w1g 75 bd 24px",
			InitCommand = function(s)
				hint = s
				s:xy(SCREEN_CENTER_X, SCREEN_CENTER_Y + 65):zoom(0.52)
					:wrapwidthpixels((PANEL_W-30)/0.52):diffuse(TEXT_WHITE):shadowlength(0):visible(false)
			end,
		},
	}
end

return Def.ActorFrame{
	CaptureFrame(),
}
