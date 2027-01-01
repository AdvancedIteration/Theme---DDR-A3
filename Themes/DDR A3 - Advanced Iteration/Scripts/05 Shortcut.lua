-- ショートカット(テーマ独自の操作)の割り当て。
-- 対象は選曲 / コース / 段位画面の操作。P1 / P2 で別々に持ち、マシン共通
-- (Save/UserPrefs/<テーマ名>/Shortcut_<操作>_<P1|P2>.cfg)に保存する。
-- 設定 UI は GAME SETTING → SHORTCUT SETTING。→ docs/shortcut.md
--
-- 割り当て文字列の書式:
--   "GB:MenuDown+MenuRight" … ゲームボタン(Keymaps で割り当てた名前)。"+" で同時押し。
--                              設定 UI では Menu 方向またはパネル方向の2ボタン組み合わせを選べる。
--   "DB:Key:3" / "DB:Key:KP 3" / "DB:Joy1:B1"
--                           … デバイスのボタンそのもの。event.DeviceInput.device / .button から
--                              "InputDevice_" / "DeviceButton_" を落としたもの。
--                              未割当キーは event.PlayerNumber が付かないので、どのプレイヤーの
--                              操作かは設定側(P1 用 / P2 用)で決まる。
--   ""                       … 未設定。
--
-- IMPORTANT: 実機で確定した事実(2026-09-03、[KeyProbe] で確認)
--   * 未割当キー(3 / k / m / テンキー)は選曲画面・コース画面のどちらでもコールバックに届く。
--     PlayerNumber=nil、GameButton=""、DeviceInput.device="InputDevice_Key"、
--     button="DeviceButton_3"(テンキーは "DeviceButton_KP 3" と空白入り)。
--   * JOYPAD は同じ経路のはずだが未検証(接続無しで押下ログが取れていない)。
--   * Back(Esc)はコールバックに届かない(→ docs/select-music.md)ので割り当て不可。
--   * ゲームボタンに割り当て済みのキー(MenuDown 等)を使うと、エンジン側の動作も同時に起きる。

SHORTCUT_ACTIONS = {
    "DifficultyEasier", "DifficultyHarder",
	"StyleToggle",   -- Single / Double の切替
	"OptionsPopup",  -- 本体の Select 操作。ショートカット設定には表示しない。
	"PaneDetail",    -- ターゲットスコアのパネル: Detail
	"PaneScores",    -- 同: Scores
	"CategoryPopup", -- ↔ カテゴリのポップアップ
	"TargetUp",      -- ターゲットの切替(自己ベスト → エリア 1 位 → 2 位 → 3 位 → オフ)。本家はテンキー 0
	"TargetDown",    -- ターゲットの切替(逆順)。本家はテンキー 00。既定は UpLeft
}

SHORTCUT_DEFAULTS = {
    DifficultyEasier="", DifficultyHarder="",
	StyleToggle   = "GB:MenuDown+MenuRight",
	OptionsPopup  = "GB:Select",
	PaneDetail    = "GB:MenuLeft+MenuUp",
	PaneScores    = "GB:MenuUp+MenuRight",
	CategoryPopup = "GB:MenuLeft+MenuRight",
	TargetUp      = "GB:UpRight",
	TargetDown    = "GB:UpLeft",
}

-- 同じパネルのショートカットを再度押すと操作案内へ戻す。入力機器を問わない。
function ShortcutPaneAction(action, pn)
    if action == "PaneScores" or action == "PaneDetail" then
        local profile = PROFILEMAN:GetProfile(pn)
        local saved = profile and type(ReadOrCreatePaneControlForPlayerSide) == "function"
            and ReadOrCreatePaneControlForPlayerSide(profile:GetGUID())
        if saved == (action == "PaneScores" and "OpenPanes3" or "OpenPanes1") then return "PaneNoPane" end
    end
    return action
end

function ShortcutScoresPaneOpen(pn)
    if type(ReadOrCreatePaneControlForPlayerSide) ~= "function" then return true end
    local prof = PROFILEMAN:GetProfile(pn)
    local guid = prof and prof:GetGUID()
    if not guid then return true end
    local ok, st = pcall(ReadOrCreatePaneControlForPlayerSide, guid)
    if not ok then return true end
    return st == "OpenPanes3"
end

-- Temporary B2L test map; keep existing Shortcut preferences intact.
function B2LShortcutFind(key,pn)
	local binding="DB:B2L"..ToEnumShortString(pn)..":"..tostring(key)
	for _,action in ipairs(SHORTCUT_ACTIONS) do
		if ShortcutGet(action,pn)==binding then return action end
	end
end
function B2LKeypadTestAction(key, pn)
	local action=B2LShortcutFind(key,pn)
	if action=="TargetUp" or action=="TargetDown" then
		MESSAGEMAN:Broadcast("SelectionTargetMove",{PlayerNumber=pn,Direction=action=="TargetUp" and -1 or 1})
		return nil
	end
	return ShortcutPaneAction(action, pn)
end

-- 選曲画面だけ、フットパネルの Up/Down/Left/Right を Menu* の代わりとして
-- 同時押しに数える(従来の挙動。→ docs/select-music.md の「既知の重複」)。
local FOOT_ALIAS = { MenuUp = "Up", MenuDown = "Down", MenuLeft = "Left", MenuRight = "Right" }

local function PrefName(action, pn)
	return "Shortcut_" .. action .. "_" .. ToEnumShortString(pn)
end

function ShortcutDefault(action)
	return SHORTCUT_DEFAULTS[action] or ""
end

-- 保存値を読む。ファイルが無ければ既定値で作る(ReadPrefFromFile が毎回エラーをログに吐くため)。
function ShortcutGet(action, pn)
    -- オプションは本体のキーマッピングで管理する。旧独自割当は保存したまま使用しない。
    if action == "OptionsPopup" then return "GB:Select" end
    if action == "PaneNoPane" then return "" end
	local v = ReadPrefFromFile(PrefName(action, pn))
	if v == nil then
		v = ShortcutDefault(action)
		WritePrefToFile(PrefName(action, pn), v)
	end
	return v
end

function ShortcutSet(action, pn, value)
	WritePrefToFile(PrefName(action, pn), value or "")
end

-- 入力イベントの cooked(GameButton) と semi-raw(button) の両方を押下表へ反映する。
-- OnlyDedicatedMenuButtons の設定に関係なく、Menu* とフットパネル方向を区別して
-- 2 ボタン同時押しとして保存・判定できるようにする。
function ShortcutUpdatePressed(pressed, event)
	if type(pressed) ~= "table" or type(event) ~= "table" then return pressed end
	local down = event.type ~= "InputEventType_Release"
    pressed.shortcutMenuHeld = pressed.shortcutMenuHeld or {}
    if ShortcutSortInputAllowed(event) then
        for _, button in ipairs({event.GameButton, event.button}) do
            if type(button) == "string" and button:match("^Menu") then
                pressed.shortcutMenuHeld[button] = down and true or nil
            end
        end
    end
	local seen = {}
	for _, button in ipairs({ event.GameButton, event.button }) do
		if type(button) == "string" and button ~= "" and not seen[button] then
			seen[button] = true
			pressed[button] = down and true or nil
		end
	end
	return pressed
end

-- ソートメニューだけは本体の「専用Menuボタンのみ使用」に従う。
function ShortcutDedicatedMenus()
    local value = PREFSMAN:GetPreference("OnlyDedicatedMenuButtons")
    return value == true or value == 1 or value == "1"
end
function ShortcutSortInputAllowed(event)
    if not ShortcutDedicatedMenus() then return true end
    local raw = event and event.button
    return raw ~= "Left" and raw ~= "Right" and raw ~= "Up" and raw ~= "Down"
        and raw ~= "UpLeft" and raw ~= "UpRight" and raw ~= "DownLeft" and raw ~= "DownRight"
end

-- 文字列 → 判定用テーブル。不正な文字列や未設定は nil。
function ShortcutParse(binding)
	if type(binding) ~= "string" or binding == "" then return nil end
	local gb = string.match(binding, "^GB:(.+)$")
	if gb then
		local buttons = {}
		for b in string.gmatch(gb, "[^+]+") do buttons[#buttons + 1] = b end
		if #buttons == 0 then return nil end
		return { kind = "GB", buttons = buttons }
	end
	local dev, btn = string.match(binding, "^DB:([^:]+):(.+)$")
	if dev and btn then
		return { kind = "DB", device = dev, button = btn }
	end
	return nil
end

-- 入力イベント → "DB:..." 文字列(設定 UI の取り込み用)。取れなければ nil。
function ShortcutFromEvent(event)
	local dev, btn
	pcall(function()
		dev = tostring(event.DeviceInput.device)
		btn = tostring(event.DeviceInput.button)
	end)
	if not dev or not btn then return nil end
	dev = string.gsub(dev, "^InputDevice_", "")
	btn = string.gsub(btn, "^DeviceButton_", "")
	if dev == "" or btn == "" or dev == "nil" or btn == "nil" then return nil end
	return "DB:" .. dev .. ":" .. btn
end

-- 表示用の文字。未設定は "---"。
function ShortcutLabel(binding, keypadLabel)
	local p = ShortcutParse(binding)
	if not p then return "---" end
	if p.kind == "GB" then return table.concat(p.buttons, " + ") end
	if p.device and p.device:match("^B2LP[12]$") then
		local names={["10"]=".",["11"]="ENTER",["100"]="00",["214"]="DEL / BACKSPACE",["253"]="/",["255"]="*",["274"]="-",["278"]="+",["765"]="/"}
		return (keypadLabel or (type(ShortcutHintText)=="function" and ShortcutHintText("Keypad")) or "Keypad").." "..(names[p.button] or p.button)
	end
	local dev = (p.device == "Key") and "" or (string.upper(p.device) .. " ")
	return dev .. string.upper(p.button)
end

-- 案内モードはマシン共通。割り当ては必ず表示側pnのものを読む。
function ShortcutHintMode()
	local value = ReadPrefFromFile("ShortcutHintMode")
	if value == nil then WritePrefToFile("ShortcutHintMode", "Arcade") end
	return value == "Binding" and "Binding" or "Arcade"
end
function ShortcutHintText(key)
	if type(ThemeLStr) == "function" then return ThemeLStr("ShortcutHints", key) end
	return THEME:GetString("ShortcutHints", key)
end
function ShortcutStyleHintAvailable()
	local style = GAMESTATE:GetCurrentStyle()
	return style and style:GetName() ~= "versus" and #GAMESTATE:GetHumanPlayers() == 1
end
SHORTCUT_HINT_ARROWS = { MenuLeft=0, MenuUp=90, MenuRight=180, MenuDown=270,
	Left=0, Up=90, Right=180, Down=270, UpLeft=45, UpRight=135, DownRight=225, DownLeft=315 }
local HINT_GLYPHS = { MenuLeft="←", MenuUp="↑", MenuRight="→", MenuDown="↓",
	Left="←", Up="↑", Right="→", Down="↓", UpLeft="↖", UpRight="↗", DownLeft="↙", DownRight="↘" }
function ShortcutHintFont()
    local lang=THEME:GetCurLanguage()
    return lang=="ko" and "Korean/_ddrkorean mixed 20px" or "_avenirnext lt pro bold Bold 20px"
end
local function HintKeyName(button)
    local names={["10"]=".",["11"]="Enter",["100"]="00",["214"]="Del",["253"]="/",["255"]="*",["274"]="-",["278"]="+",["765"]="/"}
    return names[tostring(button)] or tostring(button)
end
function ShortcutHintLabel(binding, pn)

	local p = ShortcutParse(binding)
	if not p then return ShortcutHintText("Unassigned") end
	if p.kind == "DB" then
        local side=p.device and p.device:match("^B2L(P[12])$")
        if side then
            local prefix=(pn and ToEnumShortString(pn)~=side) and (side:sub(2).."P ") or ""
            return prefix..ShortcutHintText("Keypad").." "..HintKeyName(p.button)
        end
        if p.device=="Key" then
            local kp=p.button:match("^KP (.+)$")
            if kp then return ShortcutHintText("Keypad").." "..kp:upper() end
            return p.button:upper()
        end
        return ShortcutLabel(binding)
    end
	local names = {}
	for _, button in ipairs(p.buttons) do names[#names+1] = HINT_GLYPHS[button] or button end
	return table.concat(names, " + ")
end
function ShortcutTargetHint(pn)
	if ShortcutHintMode() ~= "Binding" then
		return type(ThemeLStr) == "function" and ThemeLStr("TargetScore", "ChangeHint") or THEME:GetString("TargetScore", "ChangeHint")
	end
	local keys = {}
	for _, action in ipairs({"TargetUp", "TargetDown"}) do
		local binding = ShortcutGet(action, pn)
		if ShortcutParse(binding) then keys[#keys+1] = ShortcutHintLabel(binding,pn) end
	end
	if #keys == 0 then return ShortcutHintText("TargetUnassigned") end
	local up,down=ShortcutParse(ShortcutGet("TargetUp",pn)),ShortcutParse(ShortcutGet("TargetDown",pn))
    if #keys==2 and up and down and up.kind=="DB" and down.kind=="DB" and up.device==down.device and (up.device:match("^B2LP[12]$") or (up.device=="Key" and up.button:match("^KP ") and down.button:match("^KP "))) then
        local suffix=down.device=="Key" and down.button:sub(4):upper() or HintKeyName(down.button)
        keys[2]=suffix
    end
    local label = table.concat(keys, " / ")
	return string.format(ShortcutHintText("TargetChange"), label), label
end

-- プレイヤー 1 人ぶんの割り当て(判定用テーブル)をまとめて読む。画面に入るたびに呼ぶ
-- 登録時だけ使う。P1/P2共通の物理キー重複と、Keymapsの本体割り当てを調べる。
local function BindingIdentity(binding)
	local p = ShortcutParse(binding)
	if not p then return nil end
	if p.kind == "DB" then return string.lower(p.device .. ":" .. p.button) end
	local buttons = {}; for _, b in ipairs(p.buttons) do buttons[#buttons+1]=b end
	table.sort(buttons); return "GB:" .. table.concat(buttons,"+")
end
function ShortcutMappedButtons(binding)
	local parsed = ShortcutParse(binding)
	local found = {}
	if not parsed or parsed.kind ~= "DB" then return found end
	local raw, game = nil, "dance"
	pcall(function() game = GAMESTATE:GetCurrentGame():GetName() end)
	pcall(function()
		local f=RageFileUtil:CreateRageFile()
		if f:Open("Save/Keymaps.ini",1) then raw=f:Read(); f:Close() end
		f:destroy()
	end)
	if type(raw) ~= "string" then return found end
	local section
	for line in raw:gmatch("[^\r\n]+") do
		local name=line:match("^%s*%[(.-)%]%s*$")
		if name then section=name
		elseif section==game then
			local side, button, values=line:match("^%s*([12])_(.-)%s*=(.*)$")
			if side then
				for value in values:gmatch("[^:]+") do
					local dev, key=value:match("^%s*([^_]+)_(.-)%s*$")
					if dev and BindingIdentity("DB:"..dev..":"..key)==BindingIdentity(binding) then
						found[#found+1]={pn=side=="1" and PLAYER_1 or PLAYER_2, button=button}
					end
				end
			end
		end
	end
	return found
end
function ShortcutRegistrationIssue(action, pn, binding, event)
	local identity=BindingIdentity(binding)
	if not identity then return nil end -- 未設定への変更は常に可。
	local parsed=ShortcutParse(binding)
	local mapped=ShortcutMappedButtons(binding)
	for _, player in ipairs({PLAYER_1,PLAYER_2}) do
		for _, other in ipairs(SHORTCUT_ACTIONS) do
			if player~=pn or other~=action then
				local existing=ShortcutGet(other,player)
				if BindingIdentity(existing)==identity and (parsed.kind=="DB" or player==pn) then return "used" end
				local p=ShortcutParse(existing)
				if p and p.kind=="GB" and #p.buttons==1 then
					for _, map in ipairs(mapped) do if map.pn==player and map.button==p.buttons[1] then return "used" end end
				end
			end
		end
	end
	if parsed.kind=="DB" then
		if #mapped>0 then return "mapped" end
		local button=event and event.GameButton
		if button and button~="" then return "mapped" end
		local foot={Up=true,Down=true,Left=true,Right=true,UpLeft=true,UpRight=true,DownLeft=true,DownRight=true}
		if event and foot[event.button] then return "mapped" end
	end
	return nil
end

-- (入力イベントごとにファイルを読まないため)。
function ShortcutTable(pn)
	local t = {}
	for _, action in ipairs(SHORTCUT_ACTIONS) do
		t[action] = ShortcutParse(ShortcutGet(action, pn))
	end
	return t
end

-- 両プレイヤーぶん。{ [PLAYER_1] = ..., [PLAYER_2] = ... }
function ShortcutTables()
	return { [PLAYER_1] = ShortcutTable(PLAYER_1), [PLAYER_2] = ShortcutTable(PLAYER_2) }
end

-- この FirstPress イベントで割り当てが成立するか。
--   parsed    … ShortcutParse の戻り(nil なら常に false)
--   pn        … 判定するプレイヤー
--   event     … 入力コールバックのイベント
--   pressed   … 呼び出し側が持つ押下中のゲームボタン表(同時押しの判定用。無ければ単押しだけ見る)
--   footAlias … フットパネルの Up/Down/Left/Right を Menu* の代わりに数える(選曲画面だけ true)
function ShortcutMatch(parsed, pn, event, pressed, footAlias)
	if not parsed then return false end
	-- Screen callbacks may see the original keyboard event before SystemLayer consumes it.
	if B2LKeypadAvailable then
		local di=event.DeviceInput or {}
		local key=tostring(di.button or ""):lower()
		if tostring(di.device)=="InputDevice_Key" and (key:find("kp",1,true) or key=="devicebutton_backspace") then return false end
	end
	if event.type ~= "InputEventType_FirstPress" then return false end
	if parsed.kind == "DB" then
		local dev, btn
		pcall(function()
			dev = tostring(event.DeviceInput.device)
			btn = tostring(event.DeviceInput.button)
		end)
		return dev == "InputDevice_" .. parsed.device and btn == "DeviceButton_" .. parsed.button
	end
	-- GB: ゲームボタンはプレイヤーが付いて届く。
	-- IMPORTANT: event.GameButton に入るのは**メニューボタン**(MenuLeft / Start / Select 等)だけ。
	-- UpRight やフットパネルの Up/Down/Left/Right のような**ゲームボタンは event.button に入り、
	-- GameButton は空**で届く(実機 2026-09-03: e キー = UpRight が GameButton だけ見ていて効かなかった)。
	if event.PlayerNumber ~= pn then return false end
	local gb, raw = event.GameButton, event.button
	if (gb == nil or gb == "") and (raw == nil or raw == "") then return false end
	local function isNow(b)
		return gb == b or raw == b
			or (footAlias and (FOOT_ALIAS[b] == gb or FOOT_ALIAS[b] == raw)) or false
	end
	local function isHeld(b)
		if isNow(b) then return true end
		if pressed and pressed[b] then return true end
		if footAlias and FOOT_ALIAS[b] and pressed and pressed[FOOT_ALIAS[b]] then return true end
		return false
	end
	local buttons = parsed.buttons
	if #buttons == 1 then return isNow(buttons[1]) end
	-- 同時押し: いま押されたボタンが構成要素で、残りが押されたままなら成立
	local member = false
	for _, b in ipairs(buttons) do
		if isNow(b) then member = true end
	end
	if not member then return false end
	for _, b in ipairs(buttons) do
		if not isHeld(b) then return false end
	end
	return true
end

function ShortcutCategoryMatch(parsed, pn, event, pressed, footAlias)
    if parsed and parsed.kind == "GB" and ShortcutDedicatedMenus() then
        if not ShortcutSortInputAllowed(event) then return false end
        for _, button in ipairs(parsed.buttons) do
            if button == "Left" or button == "Right" or button == "Up" or button == "Down"
                or button == "UpLeft" or button == "UpRight" or button == "DownLeft" or button == "DownRight" then
                return false
            end
        end
        return ShortcutMatch(parsed, pn, event, pressed and pressed.shortcutMenuHeld, false)
    end
    return ShortcutMatch(parsed, pn, event, pressed, footAlias)
end

-- プレイヤーと操作を総当たりして最初に成立したものを返す。戻り値: action, pn(無ければ nil)。
--   tables … ShortcutTables() の戻り
function ShortcutFind(tables, event, pressed, footAlias)
	for _, pn in ipairs({ PLAYER_1, PLAYER_2 }) do
		local t = tables and tables[pn]
		if t and GAMESTATE:IsHumanPlayer(pn) then
			for _, action in ipairs(SHORTCUT_ACTIONS) do
                local match = action == "CategoryPopup" and ShortcutCategoryMatch or ShortcutMatch
                if match(t[action], pn, event, pressed, footAlias) then
                    return ShortcutPaneAction(action, pn), pn
                end
			end
		end
	end
	return nil
end

-- The same eligible chart list as TwoPartDiff; no song/chart/score files are edited.
function ShortcutMoveSongDifficulty(pn,dir)
    if not pn or not GAMESTATE:IsHumanPlayer(pn) then return false end
    local song=GAMESTATE:GetCurrentSong()
    local choices=song and type(DDRStagePlayableSteps)=="function" and DDRStagePlayableSteps(song) or {}
    if #choices==0 then
        if song then return true end
        local order={"Difficulty_Beginner","Difficulty_Easy","Difficulty_Medium","Difficulty_Hard","Difficulty_Challenge"}
        local current=GAMESTATE:GetPreferredDifficulty(pn);local i=1
        for n,d in ipairs(order) do if d==current then i=n end end
        GAMESTATE:SetPreferredDifficulty(pn,order[math.max(1,math.min(#order,i+dir))])
        return true
    end
    local current=GAMESTATE:GetCurrentSteps(pn);local i
    for n,steps in ipairs(choices) do if steps==current then i=n break end end
    if not i then
        local preferred=GAMESTATE:GetPreferredDifficulty(pn)
        for n,steps in ipairs(choices) do if steps:GetDifficulty()==preferred then i=n break end end
    end
    local nextIndex=math.max(1,math.min(#choices,(i or 1)+dir))
    if choices[nextIndex]~=current then
        GAMESTATE:SetCurrentSteps(pn,choices[nextIndex]);GAMESTATE:SetPreferredDifficulty(pn,choices[nextIndex]:GetDifficulty())
        SOUND:PlayOnce(THEME:GetPathS("","ScreenSelectMusic difficulty harder"))
    end
    return true
end
