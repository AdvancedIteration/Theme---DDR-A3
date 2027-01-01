-- SYSTEM SETTING の画面まわり(2026-10-11 新設)。
-- FREEZE ARROW ASSIST(行 HoldWindow)の秒数を決めるダイヤルのポップアップ。
--   ・カーソルを OFF から ON へ動かした瞬間に開く(ユーザー確定「1 a」)。行に入っただけ(既に ON)では開かない
--     既に ON の場合は、決定キーでも秒数を変更できる。
--   ・X.XX の 3 桁。上下で数字を回し(1 桁目は 0〜5)、左右で桁を移る。範囲外の間は数字を赤く出す。
--   ・決定: 範囲内なら保存(HoldWindowSetSec)して閉じる / 範囲外ならメッセージを出してそのまま(もう一度回してもらう)。
--   ・Back(ESC): 保存せずに閉じる(OFF から開いたなら OFF のまま)。
--   ・閉じたら次のフレームで画面を作り直す(行の表示「ON (1.50 sec)」と選択の下線を正しくするため)。
--     IMPORTANT: 入力コールバックの中で SetNewScreen を呼ばない(操作不能になる。PLAYER SETTING で実績)。
--     IMPORTANT: 作り直すとカーソルは先頭の行に戻る。ScreenOptions に行を動かす Lua API は無い(Lua.xml で確認)。
--   ・パネルの間は set_input_redirected で入力を全部受け取る(Menu キーもエンジンに渡らない)。
-- 調整値はここの定数だけを触ること。
local ROW_NAME      = "HoldWindow"
local SCREEN_NAME   = "ScreenGameSettingSystem"
local PANEL_W       = 380
local PANEL_H       = 230
local DIGIT_FONT    = "_arial black 28px"
local DIGIT_W       = 46       -- 数字の枠
local DIGIT_H       = 56
local DIGIT_ZOOM    = 1.1
local DIGIT_X       = { -78, -14, 40 }   -- 3 桁の中心(パネル中心から)。小数点は 1 桁目と 2 桁目の間
local DOT_X         = -46
local UNIT_X        = 96
local DIGIT_Y       = 6
local ARROW_GAP     = 8        -- 数字の枠と ▲▼ の隙間
local ARROW_W       = 22
local ARROW_H       = 12
local COL_TEXT      = color("#FFE400")
local COL_BAD       = color("#FF4040")
local COL_BORDER    = color("#2A9AA8")
local COL_BG        = color("#2A2A2A")
local COL_CURSOR    = color("#E83CC8")
local COL_ARROW     = color("#FFFFFF")
local SOUND_ENABLE  = true
local TRACE         = false

local function T(msg) if TRACE then Trace("[HoldDial] " .. msg) end end
local function Txt(key, fb)
	if type(GSText) == "function" then return GSText(key, fb) end
	return fb
end
local function PlaySound(name)
	if not SOUND_ENABLE then return end
	local path = THEME:GetPathS("", name, true)
	if path and path ~= "" then SOUND:PlayOnce(path) end
end

local MIN = (type(HOLD_WINDOW_MIN) == "number") and HOLD_WINDOW_MIN or 0.26
local MAX = (type(HOLD_WINDOW_MAX) == "number") and HOLD_WINDOW_MAX or 5.00
local DIGIT_MAX = { 5, 9, 9 }

local active, added, rebuild = false, false, false
local digits, cursor = { 0, 4, 0 }, 1
local lastRow, lastChoice = nil, nil
local panelFrame = nil
local digitText, cursorQuad, arrowUp, arrowDown = {}, {}, nil, nil
local currentText, errorText = nil, nil

local function Value() return digits[1] + digits[2] / 10 + digits[3] / 100 end
local function InRange()
	if type(HoldWindowInRange) == "function" then return HoldWindowInRange(Value()) end
	local v = Value()
	return v >= MIN - 1e-9 and v <= MAX + 1e-9
end

local function Paint()
	local ok = InRange()
	for i = 1, 3 do
		if digitText[i] then digitText[i]:settext(tostring(digits[i])):diffuse(ok and COL_TEXT or COL_BAD) end
		if cursorQuad[i] then cursorQuad[i]:visible(i == cursor) end
	end
	local x = DIGIT_X[cursor]
	if arrowUp then arrowUp:x(x) end
	if arrowDown then arrowDown:x(x) end
end

local function Redirect(on)
	for _, pn in ipairs(GAMESTATE:GetHumanPlayers()) do
		pcall(function() SCREENMAN:set_input_redirected(pn, on) end)
	end
end

local function Close(save)
	active = false
	if panelFrame then panelFrame:visible(false) end
	Redirect(false)
	if save then
		local v = Value()
		local okS = (type(HoldWindowSetSec) == "function") and HoldWindowSetSec(v)
		T(string.format("決定 %.2f 秒 保存=%s", v, tostring(okS)))
	else
		T("取り消し")
	end
	rebuild = true
end

local function Open()
	local sec = (type(HoldWindowUserSec) == "function") and HoldWindowUserSec() or 0.40
	local c = math.floor(sec * 100 + 0.5)
	digits = { math.floor(c / 100), math.floor(c / 10) % 10, c % 10 }
	if digits[1] > DIGIT_MAX[1] then digits = { 5, 0, 0 } end
	cursor = 1
	active = true
	if currentText then
		local cur = string.format(Txt("HoldDialCurrent", "現在 %s 秒"), string.format("%.2f", sec))
		local on = (type(HoldWindowEnabled) == "function") and HoldWindowEnabled()
		currentText:settext(on and cur or "")
	end
	if errorText then errorText:settext(""):visible(false) end
	Paint()
	if panelFrame then panelFrame:visible(true) end
	Redirect(true)
	T(string.format("開く 初期値 %.2f 秒", sec))
end

local function OnInput(event)
	local b = event.GameButton
	if b == nil or b == "" then b = event.button end
	if not active then
		-- Native Start may already have moved the option focus before this callback.
		-- Use the previous frame's row/choice, just like the LEVEL CONVERT bridge.
		if event.type == "InputEventType_FirstPress" and (b == "Start" or b == "Center")
			and not rebuild and lastRow == ROW_NAME and lastChoice == 1 then
			local screen = SCREENMAN:GetTopScreen()
			if screen and screen:GetName() == SCREEN_NAME then
				PlaySound("Common start")
				T("ON の決定キーで開く")
				Open()
				return true
			end
		end
		return false
	end
	if event.type ~= "InputEventType_FirstPress" and event.type ~= "InputEventType_Repeat" then return true end
	local rep = event.type == "InputEventType_Repeat"
	if b == "MenuLeft" or b == "Left" then
		if rep then return true end
		cursor = (cursor > 1) and (cursor - 1) or 3
		PlaySound("Profile Move")
	elseif b == "MenuRight" or b == "Right" then
		if rep then return true end
		cursor = (cursor < 3) and (cursor + 1) or 1
		PlaySound("Profile Move")
	elseif b == "MenuUp" or b == "Up" then
		digits[cursor] = (digits[cursor] + 1) % (DIGIT_MAX[cursor] + 1)
		PlaySound("Profile Move")
	elseif b == "MenuDown" or b == "Down" then
		digits[cursor] = (digits[cursor] - 1) % (DIGIT_MAX[cursor] + 1)
		PlaySound("Profile Move")
	elseif b == "Start" or b == "Center" then
		if rep then return true end
		if InRange() then
			PlaySound("Common start")
			Close(true)
			return true
		end
		-- 範囲外: 音は鳴らさず、メッセージを出してパネルに留まる(SHORTCUT SETTING と同じ流れ)
		if errorText then errorText:settext(Txt("HoldDialError", "0.26〜5.00 秒の範囲で入力してください。")):visible(true) end
		T(string.format("範囲外 %.2f 秒", Value()))
	elseif b == "Back" then
		if rep then return true end
		PlaySound("_Screen cancel")
		Close(false)
		return true
	end
	if errorText and InRange() then errorText:visible(false) end
	Paint()
	return true
end

local function Watch()
	local current = SCREENMAN:GetTopScreen()
	if not current or current:GetName() ~= SCREEN_NAME then return end
	if rebuild then
		rebuild = false
		Redirect(false)
		SCREENMAN:SetNewScreen(SCREEN_NAME)
		return
	end
	if active then return end
	local screen = SCREENMAN:GetTopScreen()
	if not screen then return end
	if not added then
		if pcall(function() screen:AddInputCallback(OnInput) end) then added = true end
	end
	local pn = GAMESTATE:GetMasterPlayerNumber()
	local name, choice = nil, nil
	pcall(function()
		local idx = screen:GetCurrentRowIndex(pn)
		local row = screen:GetOptionRow(idx)
		name = row:GetName()
		choice = row:GetChoiceInRowWithFocus(pn)
	end)
	-- OFF(0)から ON(1)へ動いた瞬間だけ開く
	if name == ROW_NAME and choice == 1 and lastRow == ROW_NAME and lastChoice == 0 then
		lastRow, lastChoice = name, choice
		Open()
		return
	end
	lastRow, lastChoice = name, choice
end

local function Box(i)
	local w, h = DIGIT_W, DIGIT_H
	return Def.ActorFrame{
		InitCommand = function(s) s:xy(DIGIT_X[i], DIGIT_Y) end,
		Def.Quad{ InitCommand = function(s) s:setsize(w, h):diffuse(COL_BORDER) end },
		Def.Quad{ InitCommand = function(s) s:setsize(w - 3, h - 3):diffuse(COL_BG) end },
		Def.Quad{
			InitCommand = function(s)
				cursorQuad[i] = s
				s:setsize(w - 3, h - 3):diffuse(COL_CURSOR)
					:diffuseshift():effectcolor1(COL_CURSOR):effectcolor2({ COL_CURSOR[1], COL_CURSOR[2], COL_CURSOR[3], 0.35 })
					:effectperiod(1.2):visible(false)
			end,
		},
		Def.BitmapText{
			Font = DIGIT_FONT, Text = "0",
			InitCommand = function(s) digitText[i] = s s:zoom(DIGIT_ZOOM):diffuse(COL_TEXT) end,
		},
	}
end

local function Arrow(up)
	local y0 = DIGIT_Y + (up and -1 or 1) * (DIGIT_H / 2 + ARROW_GAP)
	local tip = up and -ARROW_H or ARROW_H
	return Def.ActorMultiVertex{
		InitCommand = function(s)
			if up then arrowUp = s else arrowDown = s end
			s:SetDrawState{ Mode = "DrawMode_Triangles" }
			s:SetVertices({
				{ { -ARROW_W / 2, 0, 0 }, COL_ARROW },
				{ {  ARROW_W / 2, 0, 0 }, COL_ARROW },
				{ { 0, tip, 0 }, COL_ARROW },
			})
			s:y(y0)
		end,
	}
end

local panel = Def.ActorFrame{
	InitCommand = function(s)
		panelFrame = s
		s:xy(SCREEN_CENTER_X, SCREEN_CENTER_Y):visible(false)
	end,
	Def.Quad{ InitCommand = function(s) s:setsize(PANEL_W, PANEL_H):diffuse(color("0,0,0,0.92")) end },
	Def.BitmapText{
		Font = "Common Normal",
		InitCommand = function(s)
			s:settext(Txt("HoldDialTitle", "FREEZE ARROW ASSIST")):y(-PANEL_H / 2 + 20):zoom(0.6)
		end,
	},
	Def.BitmapText{
		Font = "Common Normal",
		InitCommand = function(s) currentText = s s:y(-PANEL_H / 2 + 44):zoom(0.45):diffuse(color("#BBBBBB")) end,
	},
	Box(1), Box(2), Box(3),
	Def.BitmapText{
		Font = DIGIT_FONT, Text = ".",
		InitCommand = function(s) s:xy(DOT_X, DIGIT_Y + 8):zoom(DIGIT_ZOOM):diffuse(COL_TEXT) end,
	},
	Def.BitmapText{
		Font = "Common Normal", Text = "sec",
		InitCommand = function(s) s:xy(UNIT_X, DIGIT_Y + 8):zoom(0.7) end,
	},
	Arrow(true), Arrow(false),
	Def.BitmapText{
		Font = "Common Normal",
		InitCommand = function(s)
			errorText = s
			s:y(PANEL_H / 2 - 44):zoom(0.45):diffuse(COL_BAD):visible(false)
		end,
	},
	Def.BitmapText{
		Font = "Common Normal",
		InitCommand = function(s)
			s:settext(Txt("HoldDialHelp", "上下: 数字を変更 / 左右: 桁を移動 / 決定: OK / ESC: やめる"))
			s:y(PANEL_H / 2 - 18):zoom(0.4):maxwidth((PANEL_W - 20) / 0.4)
		end,
	},
}

return Def.ActorFrame{
	InitCommand = function(s)
		s:draworder(210)
		active, added, rebuild = false, false, false
		lastRow, lastChoice = nil, nil
		Redirect(false)
		s:SetUpdateFunction(function() Watch() end)
	end,
	OffCommand = function(s) Redirect(false) end,
	panel,
	(type(LevelConvertGroups) == "table" and type(LevelConvertGroups.OptionInputBridge) == "function")
		and LevelConvertGroups.OptionInputBridge() or Def.Actor{},
}
