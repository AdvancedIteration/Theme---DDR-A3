-- DDR 新規登録(本番のベース。第1段階 = 入口・同意・本体による作成)。
-- 仕組みは 検証/regist/native-profile-create-test.md(F9 統合テスト)で実機確認済みのものだけを使う:
--   1. 本体の管理画面(ScreenOptionsManageProfiles の別名 ScreenDDRRegister)を見えないまま開く。
--      開始時は行1(既存プロフィール)。対象側の実在の「上」か「左」を1回だけ本体へ通すと行0(新規作成)・編集ID空になる。
--   2. 画面上キーボード版の名前入力(ScreenTextEntryVisual の別名 ScreenDDRRegisterEntry)を見えないまま積み、
--      InitialAnswer=KONAMI を渡す。「はい」での決定キー(印字可能キーか Enter)を本体へ通すと確定し、
--      本体が SM_BackFromEnterNameForNew で管理画面へ戻って採番・保存する。Lua はプロフィールファイルを作らない。
--   3. 作成後は DDRProfileData に登録未完了の印を付け、ログイン画面へ戻って新しいプロフィールを選んだ状態にする。
-- モード: "guard"(ScreenSystemLayer で入力を先取り) / "login"(ログイン画面の入口) /
--         "manager"(管理画面の上の表示と状態遷移) / "entry"(名前入力画面の上の表示)
local mode, cfg = ...
cfg = cfg or {}

-- ===== 調整値(実機の見た目・時間はここで追い込む) =====
local REG_ENABLED = true            -- false で入口を閉じる(MenuLeft は通常の一覧移動に戻る)
local REG_CREATE_NAME = "KONAMI"    -- 同意「はい」で本体に作らせる仮の名前(名前入力は後の段階で反映)
local REG_ITEM_SECONDS = 20         -- [+CREATE NEW PROFILE] の制限時間。時間切れは一覧へ戻る(作成しない)
local REG_CONSENT_SECONDS = 20      -- 同意の制限時間。時間切れは「いいえ」と同じ(作成しない)
local REG_CONSENT_FADE_SECONDS = 0.3 -- パス経由の同意だけフェードイン。入力/制限時間には影響させない。
local REG_DEFAULT_ID_PREFS = { "DefaultLocalProfileIDP1", "DefaultLocalProfileIDP2" } -- 管理画面を積む一瞬だけ空にする(名札対策)
local REG_ENTRY_LOCK_SECONDS = 0    -- ログイン画面に入ってからこの秒数は入口を受け付けない(0 = すぐ。ユーザー指定 2026-10-17)
local REG_CREATE_WAIT_SECONDS = 20  -- 決定後、本体の作成を待つ上限
local REG_ROW_MOVE_WAIT_SECONDS = 0.5 -- 本体入力後の行反映を待つ。未移動なら同意を保持して再入力を受ける。
local REG_PRINTABLE_WAIT = 0.5      -- 決定キーを通した後、文字キーとして処理されたかを待つ秒数
local REG_RETURN_DELAY = 0.6        -- ログイン画面へ戻ってから状態を戻すまでの待ち
local REG_RETURN_SKIP_SECONDS = 1.2 -- 戻った直後、ログイン画面の登場の動きを最後まで進め続ける秒数(状態の復元より長く)
-- SystemLayerの前面通信中。ログインのP1/P2Frame内と同じ位置・倍率。
local REG_PENDING_FRAME_X, REG_PENDING_FRAME_Y, REG_PENDING_ZOOM, REG_PENDING_WINDOW_Y = 214, 9, 0.667, 12
-- 本体の名前確定画面はキーボードの Enter か文字キーでしか確定できない(テンキー Enter・ゲームパッドは不可。
-- exe ScreenTextEntry::Input 0x9a0bc0)。決定(Start)にそれが無いプレイヤーだけ、下のキーで「はい」を確定させ、
-- 「はい」「いいえ」の下に案内を出す(2026-10-18 ユーザー指定)。探す順: 上(MenuUp)の文字キー →
-- 同意で意味を持たないほかのボタンの文字キー(A〜Z は今後のログインで使うので除く) → 決め打ちのキー。
local REG_CONFIRM_FALLBACK_KEY = "space"   -- 決め打ち(スペースキー。ログイン画面では未使用)
local REG_CONFIRM_OTHER_BUTTONS = { "Select", "MenuDown", "Up", "Down", "UpLeft", "UpRight", "DownLeft", "DownRight" }
local REG_CONFIRM_HINT_Y = 254.5 / 2.25 -- 承認案の1080px画面y817。「はい」「いいえ」の下

-- 表示位置(各サイドのパネル中心)。本家はサイドごとに左右半分を使う。
local REG_PANEL_X = { [PLAYER_1] = SCREEN_CENTER_X - 214, [PLAYER_2] = SCREEN_CENTER_X + 214 } -- ログイン画面の P1Frame / P2Frame と同じ
local REG_PANEL_Y = SCREEN_CENTER_Y + 10
-- 2026-10-18承認済みの1920x1080案。内部基準高さ480との比2.25で位置・画像倍率を換算する。
-- 広い半透明下地はログイン側(非保持時はDisplay)の既存BG01を生かし、ここでは重ねない。
local REG_ART_ZOOM = 1 / 2.25
local REG_PANEL_W, REG_PANEL_H = 580 / 2.25, 615 / 2.25
local REG_PANEL_BACK_Y = -14 / 2.25  -- 本文・選択欄の不透明黒。BG01の内側
local REG_BODY_Y = -104 / 2.25      -- 本文画像の中心。質問文の5px追加余白も画像に反映済み
local REG_CHOICE_Y = 170.5 / 2.25
local REG_CHOICE_DX = 127 / 2.25
local REG_CHOICE_W, REG_CHOICE_H = 215 / 2.25, 78 / 2.25
local REG_CHOICE_PULSE_PERIOD = 0.3 -- ScreenSelectLanguageの色面と同じ周期
local REG_CHOICE_LINE_SECONDS = 0.15
local REG_CHOICE_LINE_WAIT = 2
local REG_CHOICE_LABEL_ZOOM = 0.5 -- 文字画像だけ2倍解像度。色面・枠の効果は掛けない
local REG_TIMER_Y = -342.5 / 2.25   -- 本文と重ならない、既存upperの直下。時間計算は従来どおり
local REG_TIMER_FRAME_X = 116      -- 既存PTP1/PTP2と同じ画面座標
local REG_TIMER_FRAME_Y = (SCREEN_TOP or 0) + 30 - REG_PANEL_Y
local REG_CONNECT_ZOOM = 0.667 -- ログイン側と同じ最終倍率
local REG_HELP_Y = 402.5 / 2.25     -- 既存下部バーの中。黒い内面だけ覆い、元のゲーム開始案内との二重表示を防ぐ
local REG_HINT_ICON_SIZE = 32 / 2.25
local REG_HINT_ARROW_X = -62 / 2.25
local REG_HINT_REST_UP_X = -30 / 2.25
local REG_HINT_TEXT_ZOOM = 0.46

-- 画像(GPT が作成して置く。無ければ仮の枠と文字で描く)。THEME:GetPathG("", <値>, true) で引く。
-- {lang} は ja / en / ko に置き換える。前方一致で他の画像と衝突しないよう DDRRegister/ の下に置く。
local REG_IMAGES = {
    background  = nil,                              -- nil ならログイン画面と同じ背景(ScreenSelectStyle background)
    panel       = "DDRRegister/reg_panel",          -- サイドのパネル枠
    consentBody = "DDRRegister/reg_consent_{lang}", -- 同意事項の本文(質問文まで含む)
    yesFocusBack = "DDRRegister/reg_yes_focus_back",
    noFocusBack = "DDRRegister/reg_no_focus_back",
    yesFocusLabel = "DDRRegister/reg_yes_focus_label_{lang}",
    noFocusLabel = "DDRRegister/reg_no_focus_label_{lang}",
    focusColor = "DDRRegister/reg_focus_color",
    focusLine = "DDRRegister/reg_focus_line",
    busy        = "DDRRegister/reg_busy_{lang}",    -- 相手側の「通信中」
    namePanel   = "DDRRegister/reg_name_panel",     -- 名前案内・名前入力のパネル枠(ログイン画面のフレーム内)
    nameGuide   = "DDRRegister/reg_name_guide_{lang}", -- 名前入力の注意(案内の本文)
    newEntry    = "DDRRegister/reg_new_entry_{lang}",  -- [+CREATE NEW PROFILE] 上キーで作成(残り秒数は別に描く)
}

local KEY = "DDR_REGISTER"
local GUARD = "DDR_REGISTER_GUARD"
local MANAGER = "ScreenDDRRegister"
local ENTRY = "ScreenDDRRegisterEntry"
local LOGIN = "ScreenSelectProfile"
local function Log(message) Trace("[DDRRegister] " .. tostring(message)) end
-- メニュータイマーが OFF なら、登録パネルの時間切れを止めて残り秒数も出さない(2026-10-17 ユーザー指定)。
local function TimerOn()
    return not (type(MenuTimerEnabled) == "function" and not MenuTimerEnabled())
end
-- 登録中の本人のログインの残り秒数(ログイン画面のプレイヤーごとのタイマーが裏で減らしている値)。
-- 作成画面はこの秒数を出し、0 でログインの時間切れと同じ扱いにする(20 秒を付与しない。2026-10-17 案1)。
-- 読めないとき(タイマー OFF・口が無い・まだ切り替わる前)は nil。
local function LoginLeft(pn)
    local f = _G.DDR_LOGIN_TIMER_LEFT
    if not TimerOn() or type(f) ~= "function" then return nil end
    local ok, v = pcall(f, pn)
    if ok and type(v) == "number" then return v end
    return nil
end
local function Lang()
    local value = type(GetCurrentLanguage) == "function" and GetCurrentLanguage() or THEME:GetCurLanguage()
    if value == "English" or value == "en" then return "en" end
    if value == "Korean" or value == "kor" or value == "ko" then return "ko" end
    return "ja"
end
local function Text(ja, en, ko)
    local lang = Lang()
    return lang == "en" and en or (lang == "ko" and ko or ja)
end
local REG_SOUNDS = {
    move = {"Profile", "Move"}, enter = {"DDRRegister", "name_enter"},
    consentMove = {"ScreenTitleMenu", "change"}, tick = {"MenuTimer", "tick"},
    back = {"DDRRegister", "name_back"}, decide = {"Common", "start"}, profile = {"Profile", "Start"},
}
local function RegisterSound(which,pn)
    if not SOUND then return end
    local key = REG_SOUNDS[which]
    if key then local context=_G[KEY];DDRSideSound.Play(key[1],key[2],pn or (context and context.player)) end
end
local function ArmReturnRight(pn, event)
    _G.DDR_REGISTER_RETURN_RIGHT = _G.DDR_REGISTER_RETURN_RIGHT or {}
    local device = event.DeviceInput
    _G.DDR_REGISTER_RETURN_RIGHT[pn] = {
        key = device and tostring(device.button), device = device and tostring(device.device),
    }
    Log("right return key armed player=" .. tostring(pn))
end
local function ImagePath(name)
    local value = REG_IMAGES[name]
    if type(value) == "table" then value = value[Lang()] end
    if not value then return "" end
    return THEME:GetPathG("", (value:gsub("{lang}", Lang())), true) or ""
end
local function Other(pn) return pn == PLAYER_1 and PLAYER_2 or PLAYER_1 end
local function ProfileSet()
    local out = {}
    for i = 0, PROFILEMAN:GetNumLocalProfiles() - 1 do
        local profile = PROFILEMAN:GetLocalProfileFromIndex(i)
        out[PROFILEMAN:GetLocalProfileIDFromIndex(i)] = profile and profile:GetDisplayName() or ""
    end
    return out
end
-- The native creator may auto-assign default IDs when creating profile 1/2.
-- Preserve these preferences for the LOGIN flow, which selects the new ID itself.
local function CaptureDefaultIDs()
    local saved = {}
    for _, pref in ipairs(REG_DEFAULT_ID_PREFS) do
        local ok, value = pcall(function() return PREFSMAN:GetPreference(pref) end)
        if not ok or type(value) ~= "string" then return nil end
        saved[pref] = value
    end
    return saved
end
local function RestoreDefaultIDs(context)
    if not context.defaultIDsBefore or context.defaultIDsRestored then return true end
    local changed = 0
    for _, pref in ipairs(REG_DEFAULT_ID_PREFS) do
        local value = context.defaultIDsBefore[pref]
        local ok, current = pcall(function() return PREFSMAN:GetPreference(pref) end)
        if not ok then Log("default IDs restore failed: read " .. pref) return false end
        if current ~= value then
            local wrote = pcall(function() PREFSMAN:SetPreference(pref, value) end)
            local read, actual = pcall(function() return PREFSMAN:GetPreference(pref) end)
            if not wrote or not read or actual ~= value then
                Log("default IDs restore failed: write " .. pref) return false
            end
            changed = changed + 1
        end
    end
    if changed > 0 then
        local ok = pcall(function() PREFSMAN:SavePreferences() end)
        if not ok then Log("default IDs restore failed: save preferences") return false end
    end
    context.defaultIDsRestored = true
    Log("default IDs protected after native creation/cancel; restored=" .. changed)
    return true
end
local function SameProfiles(context)
    local now, count = ProfileSet(), 0
    for id, name in pairs(now) do
        if context.before[id] ~= name then return false end
        count = count + 1
    end
    for _ in pairs(context.before) do count = count - 1 end
    return count == 0
end
-- 作成後の確認: 既存はそのまま、新しい ID がちょうど1つで名前が REG_CREATE_NAME、ファイルがある。
-- IMPORTANT: KONAMI は既に存在し得る(同名可)。名前ではなく ID の差分で探す。
local function FindCreated(context)
    local created
    for id, name in pairs(ProfileSet()) do
        local before = context.before[id]
        if before then
            if before ~= name then return nil, "existing profile name changed id=" .. id end
        elseif created then return nil, "more than one new profile"
        elseif name ~= REG_CREATE_NAME and not (context.okHandled and name == context.nativeConfirmAnswer) then return nil, "unexpected new profile name=" .. tostring(name)
        else created = id end
    end
    for id in pairs(context.before) do
        if not PROFILEMAN:GetLocalProfile(id) then return nil, "existing profile missing id=" .. id end
    end
    if not created then return nil end
    local dir = PROFILEMAN:LocalProfileIDToDir(created)
    local disk = FILEMAN:DoesFileExist(dir .. "Editable.ini")
        and (FILEMAN:DoesFileExist(dir .. "Stats.xml") or FILEMAN:DoesFileExist(dir .. "Stats.xml.gz"))
    if not disk and type(DDRCompatSMFamily)=="function" and DDRCompatSMFamily() then
        -- Newly-created native profiles can become visible to PROFILEMAN before
        -- the directory-existence check catches up. Verify read access as well;
        -- if not ready, keep polling without sending creation a second time.
        local function Readable(name)
            local file = RageFileUtil:CreateRageFile()
            local ok = file:Open(dir .. name, 1)
            if ok then file:Close() end
            file:destroy()
            return ok
        end
        disk = Readable("Editable.ini") and (Readable("Stats.xml") or Readable("Stats.xml.gz"))
        if not disk then
            if not context.fileWaitLogged then
                context.fileWaitLogged = true
                Log("waiting for created profile files id=" .. created .. " dir=" .. tostring(dir))
            end
            return nil
        end
        Log("created profile files readable id=" .. created .. " dir=" .. tostring(dir))
    end
    if not disk then return nil, "created id=" .. created .. " but profile files are missing" end
    -- A printable confirmation key is accepted by the hidden native entry,
    -- avoiding its Invalid sound. Remove that one guarded character before
    -- exposing the new profile; existing profiles are never rewritten here.
    local profile = PROFILEMAN:GetLocalProfile(created)
    if profile:GetDisplayName() ~= REG_CREATE_NAME then
        local previousName = profile:GetDisplayName()
        local ok, saved = pcall(function()
            profile:SetDisplayName(REG_CREATE_NAME)
            return PROFILEMAN:SaveLocalProfile(created)
        end)
        if not ok or saved ~= true then
            profile:SetDisplayName(previousName)
            return nil, "could not normalize new profile name"
        end
        if profile:GetDisplayName() ~= REG_CREATE_NAME then return nil, "new profile name readback mismatch" end
    end
    return created
end
-- 印字可能キー(本体の名前入力が文字として受け取り、カーソルを DONE へ移すもの)か。
-- 本体は文字コード 0x20 以上を文字として扱う(exe 0x9a116f)。キーボードで DeviceButton_ の後ろが1文字のもの
-- (＠は "?" と記録される)・テンキーの数字や記号("KP 5" など。KP enter は除く)・スペース。
local function KeyIsPrintable(name)
    name = tostring(name or ""):lower()
    return #name == 1 or name == "space" or name:match("^kp .$") ~= nil
end
local function IsPrintable(device)
    if not device or tostring(device.device) ~= "InputDevice_Key" then return false end
    return KeyIsPrintable((tostring(device.button):gsub("^DeviceButton_", "")))
end
-- Save/Keymaps.ini(本体のキー設定)から、プレイヤーのボタンごとのキーボードのキー名(小文字)を読む。
-- 書式は Scripts/05 Shortcut.lua の ShortcutMappedButtons と同じ([game] の "1_MenuUp=Key_w::::Key_home")。
local function KeyboardKeysOf(pn)
    local raw, game, keys = nil, "dance", {}
    pcall(function() game = GAMESTATE:GetCurrentGame():GetName() end)
    pcall(function()
        local f = RageFileUtil:CreateRageFile()
        if f:Open("Save/Keymaps.ini", 1) then raw = f:Read() f:Close() end
        f:destroy()
    end)
    if type(raw) ~= "string" then return keys end
    local want, section = pn == PLAYER_1 and "1" or "2", nil
    for line in raw:gmatch("[^\r\n]+") do
        local name = line:match("^%s*%[(.-)%]%s*$")
        if name then section = name
        elseif section == game then
            local side, button, values = line:match("^%s*([12])_(.-)%s*=(.*)$")
            if side == want then
                keys[button] = keys[button] or {}
                for value in values:gmatch("[^:]+") do
                    local key = value:match("^%s*Key_(.-)%s*$")
                    if key and key ~= "" then keys[button][#keys[button] + 1] = key:lower() end
                end
            end
        end
    end
    return keys
end
local function KeyLabel(name)
    if name == "space" then return Text("スペースキー", "SPACE", "스페이스") end
    local kp = name:match("^kp (.)$")
    if kp then return Text("テンキー", "NUMPAD ", "텐키 ") .. kp end
    return name:upper()
end
-- 決定で確定できないプレイヤーの「はい」の確定キーと案内。確定できるなら nil。
local function ConfirmHint(pn)
    if type(DDRCompatSMFamily) == "function" and DDRCompatSMFamily() then
        return {kind="key", devices={devicebutton_enter=true}, label="Enter", key="enter", fallback=true}
    end
    local keys = KeyboardKeysOf(pn)
    for _, k in ipairs(keys.Start or {}) do
        if k == "enter" or KeyIsPrintable(k) then return nil end
    end
    local up = {}
    for _, k in ipairs(keys.MenuUp or {}) do
        if KeyIsPrintable(k) then up["devicebutton_" .. k] = true end
    end
    if next(up) then return { kind = "up", devices = up, label = "MenuUp" } end
    for _, button in ipairs(REG_CONFIRM_OTHER_BUTTONS) do
        for _, k in ipairs(keys[button] or {}) do
            if KeyIsPrintable(k) and not k:match("^[a-z]$") then
                return { kind = "key", devices = { ["devicebutton_" .. k] = true }, label = KeyLabel(k), key = k }
            end
        end
    end
    local k = REG_CONFIRM_FALLBACK_KEY
    return { kind = "key", devices = { ["devicebutton_" .. k] = true }, label = KeyLabel(k), key = k, fallback = true }
end
local function IsEnter(device)
    return device and tostring(device.device) == "InputDevice_Key"
        and tostring(device.button):lower() == "devicebutton_enter"
end

-- ===== guard: 管理画面・名前入力画面へ届く入力を、登録中だけ先取りする =====
if mode == "guard" then
    local installed
    local pendingShown = {}
    local layer = Def.ActorFrame {
        InitCommand = function(self)
            pendingShown = {}
            _G.DDR_REGISTER_PENDING_CONNECTING = {}
            self:queuecommand("InstallGuard")
            self:SetUpdateFunction(function(s) s:playcommand("PendingLayerSync") end)
        end,
        PendingLayerSyncCommand = function(self)
            local top = SCREENMAN:GetTopScreen()
            local name = top and top:GetName() or ""
            local allowed = name == LOGIN or name == MANAGER or name == ENTRY
            local requests = _G.DDR_REGISTER_PENDING_CONNECTING or {}
            for _, pn in ipairs({PLAYER_1, PLAYER_2}) do
                local shown = allowed and requests[pn] ~= nil
                if pendingShown[pn] ~= shown then
                    pendingShown[pn] = shown
                    local window = self:GetChild("PendingConnecting" .. ToEnumShortString(pn))
                    if window then window:playcommand(shown and "PendingPlay" or "PendingAbort") end
                    Log("pending connecting front " .. (shown and "show" or "hide") .. " player=" .. tostring(pn))
                end
                if not allowed then requests[pn] = nil end
            end
        end,
        DDRRegisterPendingLayerChangedMessageCommand = function(self) self:playcommand("PendingLayerSync") end,
        ScreenChangedMessageCommand = function(self)
            if type(CardRouteTrace) == "function" then CardRouteTrace("screen-changed") end
            local top = SCREENMAN:GetTopScreen()
            local name = top and top:GetName() or ""
            if (name == "ScreenTitleMenu" or name == "ScreenTitleJoin") and not CARD_BUSY then
                -- スタイル選択等からのやり直し。保存済みプロフィールには触れず、登録/受付の一時状態だけを捨てる。
                -- パス受付後の白演出中は次のログイン用の状態を消さない。
                _G[KEY], _G.DDR_REGISTER_RETURNING = nil, nil
                _G.DDR_REGISTER_ENTRY_INPUT, _G.DDR_REGISTER_START_FROM_CARD = nil, nil
                _G.DDR_LOGIN_COVERED_CARD_INPUT, _G.DDR_LOGIN_TIMER_LEFT = nil, nil
                _G.DDR_REGISTER_PANELS, _G.DDR_REGISTER_SUSPEND = {}, {}
                _G.DDR_REGISTER_RETURN_RIGHT = {}
                _G.DDR_REGISTER_CONSENT_SHOWN, _G.DDR_REGISTER_CONSENT_FADE = {}, {}
                _G.DDR_REGISTER_PENDING_CONNECTING = {}
                Log("title return: transient registration state cleared")
            end
            self:playcommand("PendingLayerSync")
        end,
        InstallGuardCommand = function(self)
            local screen = self:GetParent()
            for _ = 1, 8 do
                if not screen or screen:GetName() == "ScreenSystemLayer" then break end
                screen = screen:GetParent()
            end
            if not screen or screen:GetName() ~= "ScreenSystemLayer" or type(screen.AddInputCallback) ~= "function" then
                _G[GUARD] = nil
                Log("guard unavailable; registration entry disabled")
                return
            end
            local previous = _G[GUARD]
            if previous and previous.screen and previous.callback then
                -- Display/theme reload can leave a destroyed SystemLayer in the global slot.
                local ok = pcall(function() previous.screen:RemoveInputCallback(previous.callback) end)
                if not ok then Log("[InputGuardRebind] previous SystemLayer unavailable; installing current layer") end
            end
            local function Filter(event)
                DDRSideSound.CaptureEntryInput(event,SCREENMAN:GetTopScreen())
                if type(CardRouteTrace) == "function" then CardRouteTrace("system-input", event) end
                if type(CardLanguageJoinInput) == "function" and CardLanguageJoinInput(event) then return true end
                -- A Start during ingress transition may join only; never confirm/skip.
                local ingressTop=SCREENMAN:GetTopScreen()
                local ingressName=ingressTop and ingressTop:GetName()
                if event.GameButton=="Start" and ingressTop and ingressTop:IsTransitioning()
                    and ((CARD_PRE_GAME_SCREENS and CARD_PRE_GAME_SCREENS[ingressName]) or ingressName=="ScreenSelectLanguage" or ingressName=="ScreenSelectProfile") then
                    return true
                end
                if type(CardTransitionInput) == "function" and CardTransitionInput(event) then
                    if type(CardRouteTrace) == "function" then CardRouteTrace("system-consumed-transition-card", event) end
                    return true
                end
                -- LOGINの入場ロック中/登録画面に覆われている間も、そのカード受付へ先に渡す。
                -- 有効な未割当パスキーだけを処理し、所有者の決定/文字キーは従来へ流す。
                local cardInput = _G.DDR_LOGIN_COVERED_CARD_INPUT
                if type(cardInput) == "function" and cardInput(event) then
                    if type(CardRouteTrace) == "function" then CardRouteTrace("system-consumed-card", event) end
                    return true
                end
                local returning = _G.DDR_REGISTER_RETURN_RIGHT
                for pn, key in pairs(returning or {}) do
                    local device = event.DeviceInput
                    local samePlayer = event.PlayerNumber == pn
                    local sameKey = device and key.key and tostring(device.button) == key.key
                        and tostring(device.device) == key.device
                    local right = event.GameButton == "MenuRight" or event.GameButton == "Right"
                    if (samePlayer and right) or ((samePlayer or event.PlayerNumber == nil) and sameKey) then
                        if event.type == "InputEventType_Release" then
                            returning[pn] = nil
                            Log("right return key released player=" .. tostring(pn))
                            return true
                        elseif event.type == "InputEventType_Repeat" then
                            Log("right return repeat consumed player=" .. tostring(pn))
                            return true
                        elseif event.type == "InputEventType_FirstPress" then
                            local c = _G[KEY]
                            if c and c.player == pn and c.returnRight then return true end
                            returning[pn] = nil -- releaseが画面切替で失われても次の独立した押下は受け付ける。
                        end
                    end
                end
                local entry = _G.DDR_REGISTER_ENTRY_INPUT
                local bridgeContext = _G[KEY]
                local bridgeEnter = bridgeContext and bridgeContext.bridgeConfirmUntil
                    and GetTimeSinceStart() < bridgeContext.bridgeConfirmUntil
                    and event.type == "InputEventType_FirstPress" and IsEnter(event.DeviceInput)
                -- Native engines use the shared Enter key for the active consent,
                -- including P2 when Enter is mapped to P1. Do not forward it to peer login.
                local nativeEnter = type(DDRCompatSMFamily)=="function" and DDRCompatSMFamily()
                    and bridgeContext and bridgeContext.phase=="consent" and bridgeContext.cursor=="yes"
                    and bridgeContext.entryReady and event.type=="InputEventType_FirstPress" and IsEnter(event.DeviceInput)
                if not bridgeEnter and not nativeEnter and type(entry) == "function" and entry(event) then
                    if type(CardRouteTrace) == "function" then CardRouteTrace("system-consumed-entry", event) end
                    return true
                end
                local context = _G[KEY]
                if not context or context.phase == "returned" then return false end
                local top = SCREENMAN:GetTopScreen()
                local name = top and top:GetName() or ""
                if name ~= MANAGER and name ~= ENTRY then return false end
                local first = event.type == "InputEventType_FirstPress"
                local device = event.DeviceInput
                if (context.phase ~= "item" and context.phase ~= "consent") or top:IsTransitioning() then
                    if type(CardRouteTrace) == "function" then CardRouteTrace("system-consumed-native-phase", event) end
                    return true
                end
                -- 「はい」を本体へ渡した後、または「いいえ」/取消を受理した後は、
                -- 次フレームの処理までにBack等で決定を上書きしない。相手の入力は上のentryで処理済み。
                if context.startPending or context.cancel then
                    if first then Log("consent decision locked player=" .. tostring(context.player)) end
                    return true
                end
                if first and device and tostring(device.device) == "InputDevice_Key"
                    and tostring(device.button):lower() == "devicebutton_escape" then
                    context.cancel = "back" return true
                end
                -- 決定で確定できないプレイヤーの確定キー(上の文字キー / ほかの文字キー / 決め打ち)。
                -- 決め打ちのキーはどのボタンにも割り当てられていない(PlayerNumber が無い)ので、所有者の入力として扱う。
                local hint = context.confirmHint
                local altConfirm = hint ~= nil and first and device ~= nil and tostring(device.device) == "InputDevice_Key"
                    and hint.devices[tostring(device.button):lower()] == true
                    and (event.PlayerNumber == context.player or event.PlayerNumber == nil)
                if not bridgeEnter and not nativeEnter and not altConfirm and (event.PlayerNumber ~= context.player or not first) then
                    if type(CardRouteTrace) == "function" then CardRouteTrace("system-consumed-native-owner", event) end
                    return true
                end
                local button = event.GameButton
                -- 同意(2026-10-17 改修: +CREATE NEW PROFILE の画面は廃止し、入口から直接ここへ来る)。
                -- 最初はカーソルがどこにも無い。0.5では公開setterで作成準備を済ませ、左/下を同意選択だけに使う。
                -- 以下の実キーによる行移動はsetterを持たない0.4.19向け。本体を行0へ動かせる向きのキーを押すまで、
                -- 「はい」「いいえ」どちらにもカーソルを合わせない(案内文は出さない。ユーザー指定)。
                --   通常(本体が行1から始まる)は左(-1)。作成直後の2人目(本体が最終行から始まる)は下(+1、折り返し)。
                --   その最初の1押しを本体へ通して行0へ移し、カーソルは「はい」に合わせる。
                --   IMPORTANT: 左で行が動くのは選択肢が1つの行だけ。前回ログインした人の行は名札で2つになるので、
                --   管理画面を積む一瞬だけ既定IDを空にしている(→ login の Begin)。
                if button == "Back" then context.cancel = "back" return true end
                local isLeft = button == "MenuLeft" or button == "Left"
                local isDown = button == "MenuDown" or button == "Down"
                local isUp = button == "MenuUp" or button == "Up"
                -- In 0.4.19 the second registration starts on the last native row.
                -- Left/Up would walk into existing profiles instead of wrapping to Create.
                if name == MANAGER and context.itemKey == "Down" and not context.entryOpen
                    and (isLeft or isUp) then
                    return true
                end
                -- Up/Down move native rows even when the current profile has
                -- multiple choices. Up must also work BEFORE the first YES cursor:
                -- 0.5 profile status adds a choice even with default IDs hidden,
                -- so Left alone can leave the manager on the existing-profile row.
                -- These are real owner inputs; they prepare creation, never submit it.
                if name == MANAGER and not context.directCreate and not context.entryOpen and (isUp or isDown)
                    and (context.cursor ~= nil or isUp or context.itemKey == "Down") then
                    local row, id = top:GetCurrentRowIndex(context.player), GAMESTATE:GetEditLocalProfileID() or ""
                    if context.cursor == nil then Log("consent claimed by first cursor player=" .. tostring(context.player)) end
                    context.cursor = "yes"
                    if row == 0 and id == "" then return true end
                    context.rowMoved, context.rowMoveButton = true, button
                    context.rowMoveCheckStart, context.rowMoveRetry = context.elapsed, nil
                    Log("native row preparation passed button=" .. button .. " row=" .. tostring(row)
                        .. " player=" .. tostring(context.player))
                    return false
                end
                -- Some native profile rows do not move on Left. Up is a real
                -- native row input; let the owner retry without leaving consent.
                if name == MANAGER and context.rowMoveRetry and not context.rowMoved
                    and isLeft then
                    context.rowMoved, context.rowMoveButton = true, button
                    context.rowMoveCheckStart, context.rowMoveRetry = context.elapsed, nil
                    context.cursor = "yes"
                    Log("native row retry passed button=" .. button .. " player=" .. tostring(context.player))
                    return false
                end
                if context.cursor == nil then
                    if button == "MenuRight" or button == "Right" then
                        context.cancel, context.returnRight = "back", true
                        ArmReturnRight(context.player, event)
                        return true
                    end
                    if altConfirm and not (button == "MenuLeft" or button == "Left" or button == "MenuDown" or button == "Down") then
                        return true   -- 「はい」に合う前の確定キーは何もしない
                    end
                    local accept = isLeft or (context.itemKey == "Down" and isDown)
                        or (context.itemKey == "any" and (isLeft or isDown))
                    if not accept then return true end
                    Log("consent claimed by first cursor player=" .. tostring(context.player))
                    context.cursor = "yes"
                    RegisterSound("consentMove")
                    if not context.rowMoved and name == MANAGER then
                        context.rowMoved, context.rowMoveButton = true, button
                        context.rowMoveCheckStart = context.elapsed
                        Log("first cursor press passed to native manager; button=" .. button .. " player=" .. tostring(context.player))
                        return false
                    end
                    return true
                end
                -- 2回目以降: 左＝はい、右＝いいえ。上下は何もしない。本体へ通すのは「はい」での決定キーだけ。
                if button == "MenuRight" or button == "Right" then
                    if context.cursor ~= "no" then RegisterSound("consentMove") end
                    context.cursor = "no" return true
                end
                if isLeft then
                    if context.cursor ~= "yes" then RegisterSound("consentMove") end
                    context.cursor = "yes" return true
                end
                -- 決定(はい): 名前入力画面が準備済みのときだけ、実在のキーを本体へ通す。
                if (button == "Start" or bridgeEnter or nativeEnter or (altConfirm and context.rowMoved)) and context.cursor == "yes" then
                    if name ~= ENTRY or not context.entryReady or context.startPending then
                        Log("confirm ignored; entry not ready") return true
                    end
                    local native = type(DDRCompatSMFamily)=="function" and DDRCompatSMFamily()
                    if IsEnter(device) or (not native and IsPrintable(device)) then
                        context.bridgeConfirmUntil = nil
                        context.appendSeen, context.nativeConfirmAnswer = nil, nil
                        context.startPending, context.startTime = true, context.elapsed
                        Log("confirm passed to native entry; button=" .. tostring(device and device.button))
                        return false
                    end
                    if context.bridgeConfirmUntil and GetTimeSinceStart() < context.bridgeConfirmUntil then return true end
                    if type(_G.B2LRequestNativeConfirm)=="function" then
                        context.bridgeConfirmUntil=GetTimeSinceStart()+2
                        if _G.B2LRequestNativeConfirm() then
                            Log("native Enter requested from bridge player=" .. tostring(context.player))
                            return true
                        end
                        context.bridgeConfirmUntil=nil
                    end
                    Log("confirm key is neither printable nor Enter; bridge unavailable button=" .. tostring(device and device.button))
                    return true
                end
                if button == "Start" and context.cursor == "no" then context.cancel = "no" return true end
                return true
            end
            screen:AddInputCallback(Filter)
            installed = { screen = screen, callback = Filter }
            _G[GUARD] = installed
            Log("guard installed")
        end,
        OffCommand = function()
            if installed then pcall(function() installed.screen:RemoveInputCallback(installed.callback) end) end
            if _G[GUARD] == installed then _G[GUARD] = nil end
        end,
    }
    for _, pn in ipairs({PLAYER_1, PLAYER_2}) do
        local front = Def.ActorFrame {
            Name = "PendingConnecting" .. ToEnumShortString(pn),
            PendingPlayCommand = function(self)
                for _, lang in ipairs({"ja", "en", "ko"}) do
                    local window = self:GetChild(lang)
                    if window then window:playcommand(lang == Lang() and "ConnectPlay" or "ConnectAbort") end
                end
            end,
            PendingAbortCommand = function(self)
                for _, lang in ipairs({"ja", "en", "ko"}) do
                    local window = self:GetChild(lang)
                    if window then window:playcommand("ConnectClose") end
                end
            end,
        }
        for _, lang in ipairs({"ja", "en", "ko"}) do
            front[#front + 1] = LoadActor(THEME:GetPathB("", "_Connecting"), {
                x = SCREEN_CENTER_X + (pn == PLAYER_1 and -REG_PENDING_FRAME_X or REG_PENDING_FRAME_X),
                y = SCREEN_CENTER_Y + REG_PENDING_FRAME_Y + REG_PENDING_WINDOW_Y * REG_PENDING_ZOOM,
                zoom = REG_PENDING_ZOOM, hold = true, language = ({ja = "jp", en = "en", ko = "kor"})[lang],
            }) .. {Name = lang}
        end
        layer[#layer + 1] = front
    end
    return layer
end

-- ===== 表示の部品(画像があれば画像、無ければ仮の枠と文字) =====
local function OptionalSprite(name, attrs)
    local path = ImagePath(name)
    if path == "" then return nil end
    local t = Def.Sprite { Texture = path }
    for k, v in pairs(attrs or {}) do t[k] = v end
    return t
end

-- ===== 第2段階: 名前案内・名前入力(ログイン画面のフレーム内。画面は切り替えない) =====
-- 作成済みのプロフィールの名前を Lua で変える(SetDisplayName + SaveLocalProfile)。本体の入力画面は使わない。
local REG_GUIDE_SECONDS = 15        -- 名前案内の制限時間。時間切れは次(名前入力)へ
local REG_GUIDE_LOCK = 3            -- 名前案内の最初の秒数は決定を受け付けない
local REG_GUIDE_IN_SECONDS, REG_GUIDE_OUT_SECONDS = 0.1, 0.1 -- 黄色い注意ポップだけ縦に開閉
local REG_NAME_SECONDS = 99         -- 名前入力の制限時間。時間切れは入力済みの文字で確定(空欄なら KONAMI)
local REG_NAME_MAX = 8
local REG_AUTO_NAME_HOLD = 0.5     -- 空欄の時間切れだけKONAMIを一括表示してから進む
local REG_LOGIN_PANEL_X = { [PLAYER_1] = SCREEN_CENTER_X - 214, [PLAYER_2] = SCREEN_CENTER_X + 214 } -- P1Frame / P2Frame と同じ
local REG_LOGIN_PANEL_Y = SCREEN_CENTER_Y + 9
local REG_LOGIN_PANEL_W, REG_LOGIN_PANEL_H = 300, 330
local REG_LOGIN_DRAWORDER = 300     -- ゴールデンリーグのパネル(200)より手前
local REG_GUIDE_TEXT_Y = -40
-- 承認済みの名前注意案(1920x1080)。他段階の仮レイアウトは清書時に順次置換する。
local REG_GUIDE_BACK_Y = (548.5 / 2.25) - REG_LOGIN_PANEL_Y
local REG_GUIDE_POPUP_Y = (575.5 / 2.25) - REG_LOGIN_PANEL_Y
local REG_GUIDE_FOOTER_ZOOM = 0.667
local REG_GUIDE_FOOTER_BACK_Y = 218 * REG_GUIDE_FOOTER_ZOOM
local REG_GUIDE_FOOTER_TEXT_X = 8 * REG_GUIDE_FOOTER_ZOOM
local REG_GUIDE_FOOTER_TEXT_Y = 273 * REG_GUIDE_FOOTER_ZOOM
local REG_GUIDE_TIMER_Y = (SCREEN_TOP or 0) + 30 - REG_LOGIN_PANEL_Y
local REG_NAME_TITLE_Y = -140       -- 「DANCER NAMEを登録します」
local REG_NAME_BOX_Y = -95          -- 入力中の名前(8 マス)
local REG_NAME_BOX_W = 26
local REG_GRID_Y = -55              -- キーの 1 行目の中心
local REG_KEY_W, REG_KEY_H, REG_KEY_GAP = 25, 25, 3
local REG_SUBTIMER_Y = -160         -- パネル内の残り秒数
local REG_SUBHELP_Y = 140
-- ===== 第3段階: 所属エリア・取得完了 =====
local REG_AREA_SECONDS = 30         -- 時間切れは最後にカーソルが当たっているエリアで確定
local REG_DONE_SECONDS = 20         -- 取得完了。決定か時間切れでログインの決定へ進む
local REG_TIMER_LIMITS = {
    guide = REG_GUIDE_SECONDS, name = REG_NAME_SECONDS,
    area = REG_AREA_SECONDS, done = REG_DONE_SECONDS,
    consent = REG_CONSENT_SECONDS,
}
local REG_TICK_SECONDS = 5 -- Same audible window as the login timer.
local function RegisterTimerTick(state, step, elapsed, timed)
    local limit = REG_TIMER_LIMITS[step]
    if not timed or not limit then
        state.tickStep, state.tickSecond = nil, nil
        return
    end
    local second = math.max(0, math.ceil(limit - elapsed))
    local previous = state.tickStep == step and state.tickSecond or nil
    state.tickStep, state.tickSecond = step, second
    if previous and second < previous and second >= 1 and second <= REG_TICK_SECONDS then
        RegisterSound("tick",state.pn or state.player)
    end
end
-- 初期選択は言語別一覧の先頭(北海道 / Alabama / 韓国)。未設定は新規登録では選ばない。
local REG_AREA_TITLE_Y = -140
local REG_AREA_ROWS = 7             -- 見える行数(中央が選択中)
local REG_AREA_ROW_H = 26
local REG_AREA_LIST_Y = -10         -- 中央の行
local REG_AREA_GROUP_Y = -112       -- 選択中のグループ名
local REG_AREA_BAR_W = 220
local REG_DONE_TEXT_Y = -40
-- エリアの一覧(Scripts/02 ThemePrefs.lua の AREA_GROUPS / AREA_LIST / AreaNameOf)。無ければエリアは飛ばす。
local function AreaFlat(lang)
    if type(AREA_GROUPS) ~= "table" or type(AREA_LIST) ~= "table" or type(AreaNameOf) ~= "function" then return nil end
    local out = {}
    local groups = {}
    for _, g in ipairs(AREA_GROUPS) do groups[g.key] = g end
    local function AddGroup(key, exclude, only)
        local g = groups[key]
        if not g then return end
        for _, e in ipairs(AREA_LIST[key] or {}) do
            if e.key ~= "" and e.key ~= exclude and (not only or e.key == only) then
                out[#out + 1] = { entry = e, group = g }
            end
        end
    end
    -- 選択言語の国内だけ詳細地域を許可し、他国は国・地域単位にする。
    -- 韓国の詳細地域は既存データに無いため独自追加しない。
    if lang == "ja" then
        AddGroup("JP")
        AddGroup("CTY", "CTY-JP")
    elseif lang == "ko" then
        AddGroup("CTY", nil, "CTY-KR")
        AddGroup("CTY", "CTY-KR")
    else
        AddGroup("US")
        AddGroup("CTY", "CTY-US")
    end
    return #out > 0 and out or nil
end
-- 本家の配列(10 列 × 5 行)。"" は空き、DONE は 2 マス分。
local KEYS = {
    { "A", "B", "C", "D", "E", "F", "G", "H", "I", "J" },
    { "K", "L", "M", "N", "O", "P", "Q", "R", "S", "T" },
    { "U", "V", "W", "X", "Y", "Z", "", "", "", "" },
    { "0", "1", "2", "3", "4", "5", "6", "7", "8", "9" },
    { "?", "!", "$", "&", "-", ".", "SPACE", "BACK", "DONE", "DONE" },
}
local function KeyLabel(key)
    if key == "SPACE" then return Text("空白", "SP", "공백") end
    if key == "BACK" then return Text("戻る", "DEL", "삭제") end
    if key == "DONE" then return Text("決定", "END", "결정") end
    return key
end
-- 移動: 端で反対側へ回る。空きは飛ばす。DONE の 2 マスは 1 つとして扱う(位置は 9 列目に揃える)。
local function MoveCursor(p, dx, dy)
    local r, c = p.row, p.col
    local from = KEYS[r][c]
    for _ = 1, 60 do
        c = (c - 1 + dx) % 10 + 1
        r = (r - 1 + dy) % 5 + 1
        local key = KEYS[r][c]
        if key ~= "" and not (dx ~= 0 and key == "DONE" and from == "DONE") then break end
    end
    if KEYS[r][c] == "DONE" then c = 9 end
    p.row, p.col, p.dirty = r, c, true
    RegisterSound("move",p.pn)
end
local function PanelInput(p, event)
    local b = event.GameButton
    local first = event.type == "InputEventType_FirstPress"
    local repeatable = first or event.type == "InputEventType_Repeat"
    if p.autoNameHold ~= nil or p.step == "guideClosing" then return end -- 自動入力・注意の退場中は本人だけ操作停止
    if p.step == "guide" then
        if first and b == "Start" and p.t >= REG_GUIDE_LOCK then
            p.step, p.t, p.dirty = "guideClosing", 0, true
            RegisterSound("decide",p.pn)
            Log("name guide confirmed player=" .. tostring(p.pn))
        end
        return
    end
    if p.step == "area" then
        local n = #p.areas
        if b == "MenuLeft" or b == "Left" or b == "MenuUp" or b == "Up" then
            if repeatable then p.area, p.dirty = (p.area - 2) % n + 1, true RegisterSound("move",p.pn) end
        elseif b == "MenuRight" or b == "Right" or b == "MenuDown" or b == "Down" then
            if repeatable then p.area, p.dirty = p.area % n + 1, true RegisterSound("move",p.pn) end
        elseif first and b == "Start" then p.finish = "confirm" end
        return
    end
    if p.step == "done" then
        if first and b == "Start" then p.finish = "confirm" end
        return
    end
    if b == "MenuLeft" or b == "Left" then if repeatable then MoveCursor(p, -1, 0) end return end
    if b == "MenuRight" or b == "Right" then if repeatable then MoveCursor(p, 1, 0) end return end
    if b == "MenuUp" or b == "Up" then if repeatable then MoveCursor(p, 0, -1) end return end
    if b == "MenuDown" or b == "Down" then if repeatable then MoveCursor(p, 0, 1) end return end
    if not first then return end
    if b == "Back" then p.name, p.dirty = p.name:sub(1, -2), true RegisterSound("back",p.pn) return end
    if b ~= "Start" then return end
    local key = KEYS[p.row][p.col]
    if key == "DONE" then
        if p.name:gsub("%s+", "") == "" then
            p.name, p.row, p.col, p.dirty = REG_CREATE_NAME, 5, 9, true
            RegisterSound("profile",p.pn)
            Log("empty name confirm -> KONAMI editable player=" .. tostring(p.pn))
        else p.finish = "confirm" RegisterSound("decide",p.pn) end
        return
    end
    if key == "BACK" then p.name = p.name:sub(1, -2) RegisterSound("back",p.pn)
    elseif #p.name < REG_NAME_MAX then
        p.name = p.name .. (key == "SPACE" and " " or key)
        RegisterSound("enter",p.pn)
        -- 8 文字に達したら決定へ(本家と同じ)
        if #p.name >= REG_NAME_MAX then p.row, p.col = 5, 9 end
    end
    p.dirty = true
end
local function FinalName(p)
    local name = p.name:gsub("^%s+", ""):gsub("%s+$", "")
    if name == "" then name = REG_CREATE_NAME end
    return name
end
local function SaveName(p)
    local name = FinalName(p)
    local profile = PROFILEMAN:GetLocalProfile(p.id)
    if not profile then Log("name save skipped: profile missing id=" .. tostring(p.id)) return false end
    if profile:GetDisplayName() == name then
        Log("name kept id=" .. p.id .. " name=" .. name .. " reason=" .. tostring(p.finish))
        return true
    end
    local ok, saved = pcall(function()
        profile:SetDisplayName(name)
        return PROFILEMAN:SaveLocalProfile(p.id)
    end)
    Log("name saved id=" .. p.id .. " name=" .. name .. " call_ok=" .. tostring(ok) .. " saved=" .. tostring(saved)
        .. " reason=" .. tostring(p.finish))
    local context = _G[KEY]
    if ok and saved == true and context and context.keepLogin and context.before[p.id] ~= nil then
        -- 並行操作中の登録パネルが保存した名前だけ、作成前比較へ反映する。
        context.before[p.id] = name
    end
    return ok and saved == true
end
local function SaveArea(p)
    local e = p.areas and p.areas[p.area]
    if not e or type(LoadDDRProfileDataByProfileID) ~= "function" or type(SaveDDRProfileDataByProfileID) ~= "function" then
        Log("area save skipped id=" .. tostring(p.id)) return false
    end
    local data = LoadDDRProfileDataByProfileID(p.id)
    if type(DDRTraceNewProfileDefaults) == "function" then
        DDRTraceNewProfileDefaults(data, "area-before-save:" .. tostring(p.id))
    end
    data.Area = e.entry.key
    local ok = SaveDDRProfileDataByProfileID(p.id, data) == true
    Log("area saved id=" .. p.id .. " key=" .. tostring(e.entry.key) .. " ok=" .. tostring(ok) .. " reason=" .. tostring(p.finish))
    return ok
end
-- 登録完了: 未完了の印を外す。
local function ClearPending(p)
    if type(LoadDDRProfileDataByProfileID) ~= "function" or type(SaveDDRProfileDataByProfileID) ~= "function" then return false end
    local data = LoadDDRProfileDataByProfileID(p.id)
    -- Reassert new-profile metadata after the native creation/rename sequence.
    -- This function only completes a newly registered profile, never an existing login.
    if type(DDRNewProfileDefaults) == "function" then DDRNewProfileDefaults(data) end
    data.LoginSide = p.pn == PLAYER_2 and "P2" or "P1"
    if type(DDRTraceNewProfileDefaults) == "function" then
        DDRTraceNewProfileDefaults(data, "complete-before-save:" .. tostring(p.id))
    end
    data.RegistrationPending = nil
    local ok = SaveDDRProfileDataByProfileID(p.id, data) == true
    Log("registration complete id=" .. p.id .. " pendingCleared=" .. tostring(ok) .. " loginSide=" .. tostring(data.LoginSide))
    return ok
end
local function NameGuideView()
    local previousGuide
    local t = Def.ActorFrame {
        Name = "NameGuideView",
        RegPanelCommand = function(self, a)
            local p = a.p
            local shown = p ~= nil and p.step == "guide"
            -- ゴールデンリーグと同じ縦閉じ。背景の切替は退場完了まで待つ。
            self:visible(p ~= nil)
            if shown and previousGuide ~= p then
                DDRSideSound.Play("Profile","Start",p.pn)
            end
            previousGuide = shown and p or nil
        end,
        Def.Quad {
            InitCommand = function(self)
                self:y(REG_GUIDE_BACK_Y):zoomto(REG_PANEL_W, REG_PANEL_H):diffuse(Color.Black)
            end,
            RegPanelCommand = function(self, a) self:visible(a.p ~= nil and (a.p.step == "guide" or a.p.step == "guideClosing")) end,
        },
    }
    t[#t+1] = LoadActor(THEME:GetPathB("", "_DDRRegisterTypography"), {kind="board", screen="name", lang=Lang()}) .. {
        InitCommand = function(self) self:y(REG_GUIDE_BACK_Y) end,
        RegPanelCommand = function(self, a) self:visible(a.p ~= nil and (a.p.step == "guide" or a.p.step == "guideClosing")) end,
    }
    local popup = OptionalSprite("nameGuide", {
        InitCommand = function(self) self:zoom(REG_ART_ZOOM) end,
    }) or LoadFont("Common Normal") .. {
        InitCommand = function(self)
            self:y(REG_GUIDE_TEXT_Y - REG_GUIDE_POPUP_Y):zoom(0.5):wrapwidthpixels((REG_LOGIN_PANEL_W - 30) / 0.5):diffuse(Color.White)
                :settext(Text("DANCER NAMEを登録します。\n氏名や電話番号等は入力しないでください。",
                    "Register your DANCER NAME.\nPlease do not enter personal information.",
                    "DANCER NAME을 등록합니다.\n개인정보를 입력하지 마세요."))
        end,
    }
    local popupGuide
    t[#t + 1] = Def.ActorFrame {
        Name = "GuidePopup",
        InitCommand = function(self) self:y(REG_GUIDE_POPUP_Y):zoomy(0):visible(false) end,
        RegPanelCommand = function(self, a)
            local p = a.p
            local shown = p ~= nil and p.step == "guide"
            if shown and popupGuide ~= p then
                self:stoptweening():visible(true):zoomy(0):linear(REG_GUIDE_IN_SECONDS):zoomy(1)
            elseif not shown and popupGuide then
                self:stoptweening():linear(REG_GUIDE_OUT_SECONDS):zoomy(0):queuecommand("GuidePopupClosed")
            end
            popupGuide = shown and p or nil
        end,
        GuidePopupClosedCommand = function(self) self:visible(false) end,
        popup,
    }
    -- 既存の下部フレームを同じ位置に重ね、以前のゲーム開始案内だけ隠す。
    t[#t + 1] = LoadActor(THEME:GetPathG("", "ScreenSelectProfile/" .. Model() .. "bottom")) .. {
        Name = "GuideFooterBack",
        InitCommand = function(self) self:valign(0):y(REG_GUIDE_FOOTER_BACK_Y):zoom(REG_GUIDE_FOOTER_ZOOM) end,
        RegPanelCommand = function(self, a) self:visible(a.p ~= nil and (a.p.step == "guide" or a.p.step == "guideClosing")) end,
    }
    local language = ({ja = "jp", en = "en", ko = "kor"})[Lang()]
    t[#t + 1] = LoadActor(THEME:GetPathG("", "ScreenSelectProfile/" .. Model() .. language .. "_gameskip")) .. {
        Name = "GuideSkip",
        InitCommand = function(self)
            self:xy(REG_GUIDE_FOOTER_TEXT_X, REG_GUIDE_FOOTER_TEXT_Y):zoom(REG_GUIDE_FOOTER_ZOOM):visible(false)
        end,
        RegTickCommand = function(self, a)
            self:visible(a.p ~= nil and a.p.step == "guide" and a.p.t >= REG_GUIDE_LOCK)
        end,
    }
    local timer = Def.ActorFrame {
        Name = "GuideTimer",
        InitCommand = function(self) self:xy(REG_TIMER_FRAME_X, REG_GUIDE_TIMER_Y) end,
        RegTickCommand = function(self, a)
            local p = a.p
            local shown = p ~= nil and p.step == "guide" and TimerOn()
            self:visible(shown)
            MenuTimerSetVisualTime(self, shown and REG_GUIDE_SECONDS - p.t or nil)
        end,
        MenuTimerVisual(),
    }
    t[#t + 1] = timer
    return t
end
local function NamePanel(pn, getPanel)
    local t = Def.ActorFrame {
        Name = "RegPanel" .. ToEnumShortString(pn),
        InitCommand = function(self) self:xy(REG_LOGIN_PANEL_X[pn], REG_LOGIN_PANEL_Y):draworder(REG_LOGIN_DRAWORDER):visible(false) end,
        RegPanelCommand = function(self, a) self:visible(a.p ~= nil) end,
    }
    local function Add(actor) if actor then t[#t + 1] = actor end end
    Add(OptionalSprite("namePanel") or Def.Quad {
        InitCommand = function(self) self:zoomto(REG_LOGIN_PANEL_W, REG_LOGIN_PANEL_H):diffuse(color("0,0,0,0.92")) end,
        RegPanelCommand = function(self, a) self:visible(a.p ~= nil and a.p.step == "done") end,
    })
    -- 残り秒数(段階ごと)
    local lastSec
    Add(LoadFont("Common Normal") .. {
        InitCommand = function(self) self:y(REG_SUBTIMER_Y):zoom(0.7):diffuse(Color.White) end,
        RegPanelCommand = function(self, a) self:visible(a.p ~= nil and a.p.step == "done") end,
        RegTickCommand = function(self, a)
            local p = a.p
            if not p then return end
            if not TimerOn() then
                if lastSec ~= "" then lastSec = "" self:settext("") end
                return
            end
            local limit = ({ guide = REG_GUIDE_SECONDS, name = REG_NAME_SECONDS, area = REG_AREA_SECONDS, done = REG_DONE_SECONDS })[p.step] or 0
            local v = math.max(0, math.ceil(limit - p.t))
            if v ~= lastSec then lastSec = v self:settext(tostring(v)) end
        end,
    })
    -- 名前入力
    Add(LoadActor(THEME:GetPathB("", "_DDRRegisterNameView.lua"), {
        lang = Lang(), timerOn = TimerOn, seconds = REG_NAME_SECONDS,
    }) .. {Name = "NameEntryView"})
    -- 所属エリア
    Add(LoadActor(THEME:GetPathB("", "_DDRRegisterAreaView.lua"), {
        lang = Lang(), timerOn = TimerOn, seconds = REG_AREA_SECONDS,
    }) .. {Name = "AreaView"})
    -- 黄色い注意ポップの閉じる演出を、名前盤面より手前で最後まで描く。
    Add(NameGuideView())
    -- 取得完了
    t[#t + 1] = LoadFont("Common Normal") .. {
        InitCommand = function(self)
            self:y(REG_DONE_TEXT_Y):zoom(0.5):wrapwidthpixels((REG_LOGIN_PANEL_W - 30) / 0.5):diffuse(Color.White)
        end,
        RegPanelCommand = function(self, a)
            local p = a.p
            self:visible(p ~= nil and p.step == "done")
            if not (p and p.step == "done") then return end
            local e = p.areas and p.areas[p.area]
            self:settext(Text("登録が完了しました。（仮の文面）", "Registration complete. (placeholder)", "등록이 완료되었습니다. (임시 문구)")
                .. "\n\nDANCER NAME: " .. FinalName(p)
                .. "\n" .. Text("エリア", "AREA", "지역") .. ": " .. (e and AreaNameOf(e.entry) or "-")
                .. "\n\n" .. Text("決定ボタンでゲームを開始します。", "Press Start to begin.", "결정 버튼으로 게임을 시작합니다."))
        end,
    }
    return t
end

-- ===== 表示(管理画面・名前入力画面の両方に同じものを描く) =====
local function ConsentAlpha(c, pn)
    if not c or c.player ~= pn or not c.cardId then return 1 end
    _G.DDR_REGISTER_CONSENT_FADE = _G.DDR_REGISTER_CONSENT_FADE or {}
    local now = type(GetTimeSinceStart) == "function" and GetTimeSinceStart() or 0
    local fade = _G.DDR_REGISTER_CONSENT_FADE[pn]
    if not fade or fade.cardId ~= c.cardId then
        fade = {cardId = c.cardId, started = now}
        _G.DDR_REGISTER_CONSENT_FADE[pn] = fade
    end
    return math.min(1, math.max(0, (now - fade.started) / REG_CONSENT_FADE_SECONDS))
end
local function Panel(pn)
    local t = Def.ActorFrame {
        InitCommand = function(self) self:xy(REG_PANEL_X[pn], REG_PANEL_Y) end,
        RegUpdateCommand = function(self, p)
            -- 相手がログイン完了済み(ウインドウを閉じている)なら何も出さない。
            local c = p.context
            self:visible(c ~= nil and GAMESTATE:IsHumanPlayer(pn)
                and (c.player == pn or (not c.keepLogin and not c.otherDone)))
            self:diffusealpha(ConsentAlpha(c, pn))
        end,
    }
    local function Add(actor) if actor then t[#t + 1] = actor end end
    -- 枠
    Add(OptionalSprite("panel") or Def.Quad {
        InitCommand = function(self) self:y(REG_PANEL_BACK_Y):zoomto(REG_PANEL_W, REG_PANEL_H):diffuse(Color.Black) end,
    })
    -- 同意(登録する側)
    local consent = Def.ActorFrame {
        RegUpdateCommand = function(self, p)
            local c = p.context
            self:visible(c ~= nil and c.player == pn)   -- +CREATE NEW PROFILE は廃止(2026-10-17)。最初から同意
        end,
    }
    local function AddC(actor) if actor then consent[#consent + 1] = actor end end
    AddC(OptionalSprite("consentBody", { InitCommand = function(self) self:y(REG_BODY_Y):zoom(REG_ART_ZOOM) end })
        or LoadFont("Common Normal") .. {
            InitCommand = function(self)
                self:y(REG_BODY_Y):zoom(0.5):wrapwidthpixels((REG_PANEL_W - 30) / 0.5):diffuse(Color.White)
                self:settext(Text(
                    "【同意事項（仮の文面）】\n名前などの入力で、不適切な言葉や\n他のプレーヤーを傷つける言葉は使わないでください。\n守られない場合は名前の変更や\nデータの削除を行うことがあります。\n\n上記内容に同意いただけますか？",
                    "[Agreement (placeholder)]\nDo not enter offensive words or words\nthat hurt other players.\nNames may be changed or data removed\nif this is not followed.\n\nDo you agree to the above?",
                    "[동의 사항 (임시 문구)]\n이름 등에 부적절한 말이나\n다른 플레이어를 해치는 말을 쓰지 마세요.\n지켜지지 않으면 이름 변경이나\n데이터 삭제를 할 수 있습니다.\n\n위 내용에 동의하십니까?"))
            end,
        })
    for _, choice in ipairs({ { key = "yes", dx = -REG_CHOICE_DX }, { key = "no", dx = REG_CHOICE_DX } }) do
        local focused
        local frame = Def.ActorFrame {
            InitCommand = function(self) self:xy(choice.dx, REG_CHOICE_Y) end,
            RegUpdateCommand = function(self, p)
                local selected = p.context ~= nil and p.context.cursor == choice.key
                local a, b = self:GetChild("On"), self:GetChild("Off")
                if a then
                    a:visible(selected == true)
                    if focused ~= selected then a:playcommand(selected and "GainFocus" or "LoseFocus") end
                end
                if b then b:visible(not selected) end
                focused = selected
            end,
        }
        local back = OptionalSprite(choice.key .. "FocusBack")
        local label = OptionalSprite(choice.key .. "FocusLabel", {
            Name = "Label", InitCommand = function(self) self:zoom(REG_CHOICE_LABEL_ZOOM) end,
        })
        local colour = OptionalSprite("focusColor", {
            Name = "Color",
            InitCommand = function(self) self:blend("BlendMode_Add") end,
            GainFocusCommand = function(self)
                self:finishtweening():diffusealpha(1):diffuseshift()
                    :effectcolor1(color("1,1,1,0.75")):effectcolor2(color("1,1,1,0.5")):effectperiod(REG_CHOICE_PULSE_PERIOD)
            end,
            LoseFocusCommand = function(self) self:finishtweening():stopeffect():diffusealpha(0.5) end,
        })
        local line = OptionalSprite("focusLine", {
            Name = "Line",
            InitCommand = function(self) self:visible(false):zoomx(0.97):zoomy(0.9) end,
            GainFocusCommand = function(self) self:visible(true):queuecommand("Animate") end,
            AnimateCommand = function(self)
                self:finishtweening():linear(REG_CHOICE_LINE_SECONDS):zoom(1)
                    :linear(REG_CHOICE_LINE_SECONDS):zoomx(0.97):zoomy(0.9)
                    :linear(REG_CHOICE_LINE_SECONDS):zoom(1)
                    :linear(REG_CHOICE_LINE_SECONDS):zoomx(0.97):zoomy(0.9)
                    :sleep(REG_CHOICE_LINE_WAIT):queuecommand("Animate")
            end,
            LoseFocusCommand = function(self) self:stoptweening():stopeffect():visible(false) end,
        })
        if back and label and colour and line then
            -- 非選択も選択中と同じ独立文字を同倍率で使用。撮影文字への差替えをしない。
            frame[#frame + 1] = Def.ActorFrame {
                Name = "Off", InitCommand = function(self) self:zoom(REG_ART_ZOOM) end,
                OptionalSprite(choice.key .. "FocusBack"),
                OptionalSprite(choice.key .. "FocusLabel", {
                    Name = "Label", InitCommand = function(self) self:zoom(REG_CHOICE_LABEL_ZOOM) end,
                }),
            }
            frame[#frame + 1] = Def.ActorFrame {
                Name = "On", InitCommand = function(self) self:zoom(REG_ART_ZOOM) end,
                back, colour, line, label,
            }
        else
            frame[#frame + 1] = Def.Quad {
                Name = "Off",
                InitCommand = function(self) self:zoomto(REG_CHOICE_W, REG_CHOICE_H):diffuse(color("0.25,0.25,0.25,1")) end,
            }
            frame[#frame + 1] = Def.Quad {
                Name = "On",
                InitCommand = function(self) self:zoomto(REG_CHOICE_W, REG_CHOICE_H):diffuse(color("0.1,0.7,0.2,1")) end,
            }
            frame[#frame + 1] = LoadFont("Common Normal") .. {
                InitCommand = function(self)
                    self:zoom(0.6):diffuse(Color.White)
                    self:settext(choice.key == "yes" and Text("はい", "YES", "예") or Text("いいえ", "NO", "아니요"))
                end,
            }
        end
        consent[#consent + 1] = frame
    end
    local timer = Def.ActorFrame {
        Name = "ConsentTimer",
        InitCommand = function(self) self:xy(REG_TIMER_FRAME_X, REG_TIMER_FRAME_Y) end,
        RegUpdateCommand = function(self, p)
            local context = p.context
            if not context then return end
            local shown = TimerOn()
            self:visible(shown)
            local left = context.phase == "consent" and REG_CONSENT_SECONDS - (context.elapsed or 0) or REG_CONSENT_SECONDS
            MenuTimerSetVisualTime(self, shown and left or nil)
        end,
        MenuTimerVisual(),
    }
    AddC(timer)
    AddC(LoadActor(THEME:GetPathB("", "_DDRRegisterTypography"), {screen="consent", lang=Lang()}) .. {
        InitCommand = function(self) self:y(REG_HELP_Y) end,
    })
    -- 決定で確定できないプレイヤーへの案内(「はい」にカーソルがある間。NoPane と同じ矢印の部品。仮の表示)
    local shownHint
    local hintFrame = Def.ActorFrame {
        InitCommand = function(self) self:y(REG_CONFIRM_HINT_Y):visible(false) end,
        RegUpdateCommand = function(self, p)
            local c = p.context
            local needsDown = c and c.phase == "consent" and c.itemKey == "Down" and not c.entryOpen
            local h = needsDown and {kind="down", label="MenuDown"} or (c and c.cursor == "yes" and c.confirmHint)
            -- Keep fallback input intact; a live helper accepts any mapped Start.
            if h and c.entryReady and type(_G.B2LCanNativeConfirm)=="function" and _G.B2LCanNativeConfirm() then h=nil end
            self:visible(h ~= nil and h ~= false)
            if not h or shownHint == h.kind .. tostring(h.label) then return end
            shownHint = h.kind .. tostring(h.label)
            local arrow, label, rest = self:GetChild("Arrow"), self:GetChild("Label"), self:GetChild("Rest")
            if h.kind == "up" or h.kind == "down" then
                local upAngle = (SHORTCUT_HINT_ARROWS and SHORTCUT_HINT_ARROWS.MenuUp) or 90
                arrow:visible(true):x(REG_HINT_ARROW_X):rotationz(h.kind == "down" and upAngle+180 or upAngle)
                rest:settext(h.kind == "down" and Text("で「はい」", " : YES", "로 예 선택")
                    or Text("で決定", " : OK", "로 결정"))
                label:visible(false)
                rest:x(REG_HINT_REST_UP_X)
            else
                arrow:visible(false)
                label:visible(true):settext(h.label)
                local w = label:GetZoomedWidth()
                if type(w) ~= "number" then w = 0 end
                label:x(-4 - w / 2)   -- キー名の右端を -4、続けて「で決定」
                rest:x(0):settext(Text("で決定", " : OK", "로 결정"))
            end
        end,
    }
    hintFrame[#hintFrame + 1] = Def.Sprite {
        Name = "Arrow",
        Texture = DDRCompatAssetPath("/Appearance/Themes/_fallback/Fonts/_game chars 16px 4x2.png"),
        InitCommand = function(self)
            self:animate(false):setstate(2):setsize(REG_HINT_ICON_SIZE, REG_HINT_ICON_SIZE)
                :rotationz((SHORTCUT_HINT_ARROWS and SHORTCUT_HINT_ARROWS.MenuUp) or 90)
        end,
    }
    hintFrame[#hintFrame + 1] = LoadFont("Common Normal") .. {
        Name = "Label",
        InitCommand = function(self) self:zoom(REG_HINT_TEXT_ZOOM):diffuse(color("1,1,0,1")):strokecolor(color("0,0,0,1")) end,
    }
    hintFrame[#hintFrame + 1] = LoadFont("Common Normal") .. {
        Name = "Rest",
        InitCommand = function(self)
            self:halign(0):zoom(REG_HINT_TEXT_ZOOM):diffuse(Color.White):settext(Text("で決定", " : OK", "로 결정"))
        end,
    }
    consent[#consent + 1] = hintFrame
    -- 待機中に「はい」へ合わせようとしたとき(本体を相手が使用中)
    local waitBusyShown
    consent[#consent + 1] = LoadActor(THEME:GetPathB("", "_Connecting"), {zoom = REG_CONNECT_ZOOM, hold = true}) .. {
        Name = "ConsentWaitConnecting",
        RegUpdateCommand = function(self, p)
            local shown = p.context ~= nil and p.context.waitBusy == true
            -- Keep this local window hidden even if an ancestor plays a
            -- recursive ConnectPlay for the other player's login animation.
            self:visible(shown)
            if shown ~= waitBusyShown then
                waitBusyShown = shown
                self:playcommand(shown and "ConnectPlay" or "ConnectAbort")
            end
        end,
    }
    t[#t + 1] = consent
    -- [+CREATE NEW PROFILE](登録する側。上キーで作成、右で戻る)
    local item = Def.ActorFrame {
        RegUpdateCommand = function(self, p)
            local c = p.context
            self:visible(false)   -- 廃止した +CREATE NEW PROFILE(部品だけ残す)
        end,
    }
    item[#item + 1] = OptionalSprite("newEntry") or Def.ActorFrame {
        LoadFont("Common Normal") .. {
            InitCommand = function(self) self:y(-30):zoom(0.8):diffuse(Color.White):settext("+CREATE NEW PROFILE") end,
        },
        LoadFont("Common Normal") .. {
            InitCommand = function(self) self:y(10):zoom(0.6):diffuse(Color.White) end,
            -- 作成の後は本体が最終行から始まるため「下」で作成する(→ manager の opening)。
            RegUpdateCommand = function(self, p)
                local down = p.context and p.context.itemKey == "Down"
                self:settext(down and Text("下キーで作成", "Press DOWN to create", "아래 키로 생성")
                    or Text("上キーで作成", "Press UP to create", "위 키로 생성"))
            end,
        },
        LoadFont("Common Normal") .. {
            InitCommand = function(self)
                self:y(REG_HELP_Y):zoom(0.45):diffuse(Color.White):settext(Text("右で戻ります。", "Right: back", "오른쪽: 돌아가기"))
            end,
        },
    }
    local lastItemLeft
    item[#item + 1] = LoadFont("Common Normal") .. {
        InitCommand = function(self) self:y(REG_TIMER_Y):zoom(0.8):diffuse(Color.White) end,
        RegUpdateCommand = function(self, p)
            local c = p.context
            if not c then return end
            if not TimerOn() then
                if lastItemLeft ~= "" then lastItemLeft = "" self:settext("") end
                return
            end
            local login = LoginLeft(c.player)
            local left = login and math.max(0, math.ceil(login))
                or (c.phase == "item" and math.max(0, math.ceil(REG_ITEM_SECONDS - (c.elapsed or 0))) or REG_ITEM_SECONDS)
            if lastItemLeft ~= left then lastItemLeft = left self:settext(tostring(left)) end
        end,
    }
    t[#t + 1] = item
    -- 相手側の「通信中」
    local busy = Def.ActorFrame {
        RegUpdateCommand = function(self, p) self:visible(p.context ~= nil and p.context.player ~= pn) end,
    }
    busy[#busy + 1] = OptionalSprite("busy") or LoadFont("Common Normal") .. {
        InitCommand = function(self) self:zoom(0.8):diffuse(Color.White):settext(Text("通信中", "CONNECTING", "통신 중")) end,
    }
    t[#t + 1] = busy
    -- 全子部品への表示コマンドが済んだ最後に、疑似パス側の通信中を引き渡す。
    t[#t + 1] = Def.Actor {
        RegUpdateCommand = function(self, a)
            local c, top = a.context, SCREENMAN:GetTopScreen()
            if not c or c.player ~= pn or c.phase ~= "consent" or not GAMESTATE:IsHumanPlayer(pn) then return end
            if not top or top:IsTransitioning() then return end
            if mode ~= "login" and top:GetName() ~= (mode == "entry" and ENTRY or MANAGER) then return end
            if ConsentAlpha(c, pn) < 1 then return end
            _G.DDR_REGISTER_CONSENT_SHOWN = _G.DDR_REGISTER_CONSENT_SHOWN or {}
            if not _G.DDR_REGISTER_CONSENT_SHOWN[pn] then
                _G.DDR_REGISTER_CONSENT_SHOWN[pn] = true
                Log("consent presentation ready player=" .. tostring(pn))
                if MESSAGEMAN then MESSAGEMAN:Broadcast("DDRRegisterConsentPresented", {Player = pn}) end
            end
        end,
    }
    return t
end
-- ===== login: ログイン画面の入口(未決定側の MenuLeft)と第2段階のパネル =====
if mode == "login" then
    local owner, request, elapsed, entryInput = nil, nil, 0, nil
    local requestElapsed = nil   -- 待機から開くとき、同意を見ていた秒数を引き継ぐ
    local requestCard = nil      -- 未登録のカードから始めた登録のカード ID(作成されたら結び付ける)
    local active, boundTop = false, nil
    -- 登録パネル(名前・エリア)の途中経過は、相手が [+CREATE NEW PROFILE] で画面を切り替えても残す。
    -- 新しくログイン画面に来たとき(登録画面からの戻りでないとき)だけ空にする。
    local returningHere = _G[KEY] ~= nil
    if not returningHere or type(_G.DDR_REGISTER_PANELS) ~= "table" then _G.DDR_REGISTER_PANELS = {} end
    if not returningHere then _G.DDR_REGISTER_RETURNING = nil end -- 戻り以外で残っていたら消す
    local panels, timerHeld, drawn = _G.DDR_REGISTER_PANELS, false, {}
    -- 本体の作成(管理画面・同意)を相手が使っている間に [+CREATE NEW PROFILE] へ入った人。
    -- 「通信中」で待たせ、本体が空いたら自動で管理画面へ切り替える(上キーは受け付けない。2026-10-17 ユーザー指定)。
    local waiting, waitShown, viewSources = {}, {}, {}
    -- ログイン画面の上部のタイマーに、登録中の本人の残りを出す間(作成画面・「通信中」の待機)。
    -- 同意・名前入力は独自の秒数があるので出さない(→ ScreenSelectProfile overlay.lua の PlayerTimers)。
    -- 作成画面の廃止で、登録中は同意(独自の秒数)から始まるため上部には出さない(2026-10-17)。
    _G.DDR_REGISTER_SHOW_LOGIN_TIMER = nil
    _G.DDR_REGISTER_SUSPEND = {}
    if not returningHere then _G.DDR_REGISTER_CONSENT_SHOWN = {} end
    if not returningHere then _G.DDR_REGISTER_CONSENT_FADE = {} end
    if not returningHere then _G.DDR_REGISTER_RETURN_RIGHT = {} end
    for pn, p in pairs(panels) do _G.DDR_REGISTER_SUSPEND[pn], p.dirty = true, true end
    local function Select(top, id, pn)
        local index = PROFILEMAN:GetLocalProfileIndexFromID(id)
        if not index or index < 0 then return false end
        local ok = top:SetProfileIndex(pn, index + 1)
        if ok and cfg.refresh then cfg.refresh(owner:GetParent()) end
        Log("select player=" .. tostring(pn) .. " id=" .. id .. " ok=" .. tostring(ok))
        return ok
    end
    local function OpenPanel(pn, id)
        local areaLang = Lang() -- 開始時に選択したテーマ言語を登録中は固定する。
        local areas, start = AreaFlat(areaLang), 1
        panels[pn] = { pn = pn, id = id, step = "guide", t = 0, name = "", row = 1, col = 1, dirty = true,
            areas = areas, area = start, areaLang = areaLang }
        _G.DDR_REGISTER_SUSPEND[pn] = true
        Log("name guide opened player=" .. tostring(pn) .. " id=" .. id
            .. " areaLang=" .. areaLang .. " areaCount=" .. tostring(areas and #areas or 0))
    end
    local function ClosePanel(pn, why)
        local p = panels[pn]
        if not p then return end
        panels[pn] = nil
        DDRSideSound.Play('Profile','Start',pn)
        _G.DDR_REGISTER_SUSPEND[pn] = nil
        if cfg.refresh then cfg.refresh(owner:GetParent()) end
        Log("name panel closed player=" .. tostring(pn) .. " why=" .. tostring(why))
    end
    local function RestoreRightSelection(context, top)
        if not context.returnRight or context.oldIndex == nil then return end
        local before = top:GetProfileIndex(context.player)
        if before ~= context.oldIndex then top:SetProfileIndex(context.player, context.oldIndex) end
        if cfg.refresh then cfg.refresh(owner:GetParent()) end
        Log("right return selection player=" .. tostring(context.player) .. " before=" .. tostring(before)
            .. " target=" .. tostring(context.oldIndex))
    end
    local function Complete(p, root, why)
        ClearPending(p)
        ClosePanel(p.pn, "complete")
        -- 既存の通信中・情報表示・20秒確認へ直結。決定音は呼出元で再生済み。
        local ok = cfg.decide and cfg.decide(root:GetParent(), p.pn, true)
        Log("completion " .. tostring(why) .. "; login decide called=" .. tostring(ok == true) .. " player=" .. tostring(p.pn))
    end
    -- 名前 -> エリア -> 既存ログイン。独自の仮完了・追加20秒は挟まない。
    local function Advance(p, root)
        local why = p.finish
        if p.step == "name" and p.name:gsub("%s+", "") == "" then
            p.name, p.autoNameHold, p.autoNameReason, p.finish, p.dirty = REG_CREATE_NAME, 0, why, nil, true
            RegisterSound("profile",p.pn)
            Log("empty name timeout -> KONAMI hold player=" .. tostring(p.pn))
            return
        end
        p.t, p.dirty = 0, true
        if p.step == "name" then
            if why == "timeout" then RegisterSound("decide",p.pn) end
            SaveName(p)
            if p.areas then
                p.step, p.finish = "area", nil
                RegisterSound("profile",p.pn)
                Log("name step done -> area player=" .. tostring(p.pn) .. " reason=" .. tostring(why))
            else Complete(p, root, why) end
        elseif p.step == "area" then
            RegisterSound("decide",p.pn)
            SaveArea(p)
            Log("area step done player=" .. tostring(p.pn) .. " reason=" .. tostring(why))
            Complete(p, root, why)
        elseif p.step == "done" then
            RegisterSound("decide",p.pn)
            Complete(p, root, why) -- 旧パネルがメモリに残っていた場合だけの互換経路
        end
    end
    local function Capture(top, pn)
        if cfg.captureFor then return cfg.captureFor(top, pn) end
        return cfg.capture and cfg.capture(top)
    end
    local function StartWaiting(pn, cardId)
        _G.DDR_REGISTER_CONSENT_FADE = _G.DDR_REGISTER_CONSENT_FADE or {}
        _G.DDR_REGISTER_CONSENT_FADE[pn] = nil
        _G.DDR_REGISTER_CONSENT_SHOWN = _G.DDR_REGISTER_CONSENT_SHOWN or {}
        _G.DDR_REGISTER_CONSENT_SHOWN[pn] = nil
        waiting[pn] = { t = 0, retry = 0, cardId = cardId, presented = false }
        _G.DDR_REGISTER_SUSPEND[pn] = true -- ログインのタイマー・決定を止める(名前パネル中と同じ扱い)
        if cfg.hideReader and owner then cfg.hideReader(owner:GetParent(), pn) end
        Log("wait: consent shown on login layer until native is free player=" .. tostring(pn)
            .. (cardId and (" card=" .. cardId) or ""))
    end
    local function StopWaiting(pn, why)
        if not waiting[pn] then return end
        waiting[pn] = nil
        if not (_G[KEY] and _G[KEY].player == pn) and not panels[pn] then _G.DDR_REGISTER_SUSPEND[pn] = nil end
        if why ~= "begin" and cfg.refresh and owner then cfg.refresh(owner:GetParent()) end
        Log("wait end player=" .. tostring(pn) .. " why=" .. tostring(why))
    end
    -- Opening consent only prepares the native screens. It does not reserve
    -- registration against the peer until somebody first moves onto YES.
    local function HandoffUnclaimedConsent(top, context, pn)
        local w = waiting[pn]
        if not w or not context or context.phase ~= "consent" or context.cursor ~= nil
            or context.startPending or context.okHandled or context.player == pn then return false end
        local selection = Capture(top, pn)
        if not selection or selection.player ~= pn then
            Log("consent ownership handoff refused: capture player=" .. tostring(pn))
            return false
        end
        local previous, previousCard, previousElapsed = context.player, context.cardId, context.elapsed or 0
        local cardId, elapsedForPlayer = w.cardId, w.t
        local fade = _G.DDR_REGISTER_CONSENT_FADE and _G.DDR_REGISTER_CONSENT_FADE[previous]
        local shown = _G.DDR_REGISTER_CONSENT_SHOWN and _G.DDR_REGISTER_CONSENT_SHOWN[previous]
        context.player, context.cardId = pn, cardId
        context.snapshot, context.oldIndex = selection.snapshot, top:GetProfileIndex(pn)
        context.elapsed, context.startElapsed = elapsedForPlayer, elapsedForPlayer
        context.confirmHint, context.otherDone = ConfirmHint(pn), false
        for _, e in ipairs(selection.snapshot or {}) do
            if e.player ~= pn and e.decided and e.decided.done then context.otherDone = true end
        end
        StopWaiting(pn, "first YES takes ownership")
        StartWaiting(previous, previousCard)
        waiting[previous].t, waiting[previous].presented = previousElapsed, true
        _G.DDR_REGISTER_CONSENT_FADE[previous] = fade
        _G.DDR_REGISTER_CONSENT_SHOWN[previous] = shown
        _G.DDR_REGISTER_SUSPEND[pn] = true
        Log("consent ownership transferred before first cursor: " .. tostring(previous) .. " -> " .. tostring(pn))
        return true
    end
    local function Begin(top, pn, startElapsed, cardId)
        if _G[KEY] and _G[KEY].phase ~= "returned" then return end
        if not _G[GUARD] then Log("entry refused: guard missing") return end
        local defaultIDsBefore
        if PROFILEMAN:GetNumLocalProfiles() < 2 then
            defaultIDsBefore = CaptureDefaultIDs()
            if not defaultIDsBefore then Log("entry refused: cannot protect default profile IDs") return end
            Log("first/second profile registration allowed with default IDs protected")
        end
        local selection = Capture(top, pn)
        if not selection or selection.player ~= pn then Log("entry refused: capture") return end
        _G.DDR_REGISTER_CONSENT_SHOWN = _G.DDR_REGISTER_CONSENT_SHOWN or {}
        -- A waiting card already owns its visible consent and fade clock.
        -- Preserve that presentation when acquiring the native creator.
        if startElapsed == nil then _G.DDR_REGISTER_CONSENT_SHOWN[pn] = nil end
        Log("consent native handoff player=" .. tostring(pn)
            .. " reusePresentation=" .. tostring(startElapsed ~= nil)
            .. " shown=" .. tostring(_G.DDR_REGISTER_CONSENT_SHOWN[pn] == true))
        _G[KEY] = { phase = "opening", player = pn, before = ProfileSet(), snapshot = selection.snapshot,
            keepLogin = cfg.keepLogin == true, loginScreen = top,
            oldIndex = top:GetProfileIndex(pn), elapsed = 0, otherDone = false, startElapsed = startElapsed,
            defaultIDsBefore = defaultIDsBefore,
            confirmHint = ConfirmHint(pn), cardId = cardId,
            -- 戻った後のログイン画面の「前の画面」(時間切れの Cancel 先)。直前の画面が登録画面になるのを防ぐ。
            prevScreen = type(top.GetPrevScreenName) == "function" and top:GetPrevScreenName() or nil }
        for _, e in ipairs(selection.snapshot or {}) do
            if e.player ~= pn and e.decided and e.decided.done then _G[KEY].otherDone = true end
        end
        Log("begin player=" .. tostring(pn) .. " profiles=" .. PROFILEMAN:GetNumLocalProfiles() .. " prevScreen=" .. tostring(_G[KEY].prevScreen))
        local hint = _G[KEY].confirmHint
        local devs = {}
        for d in pairs(hint and hint.devices or {}) do devs[#devs + 1] = d end
        Log("confirm hint player=" .. tostring(pn) .. " " .. (hint and (hint.kind .. " " .. table.concat(devs, ",")
            .. (hint.fallback and " (fallback)" or "")) or "none (Start can confirm)"))
        -- IMPORTANT: 本体の管理画面の左右で行が動くのは 1P の入力だけ(2026-10-17 実機で確定)。
        --   2P の左は、主プレイヤーにしても相手を離脱させても動かない。上下は全員分の行を動かすので 2P も上で準備できる。
        --   → 2P は同意で「上」を1回押す必要がある(主プレイヤーの入れ替え・相手の離脱は効果が無く撤回)。
        local timer = top:GetChild("Timer")
        if timer then timer:pause() end
        if cfg.keepLogin then
            _G.DDR_REGISTER_SUSPEND[pn] = true
            if cfg.hideReader and owner then cfg.hideReader(owner:GetParent(), pn) end
            Log("stack push manager; login retained player=" .. tostring(pn))
            -- 本体は管理画面の BeginScreen で、前回ログインした人(既定ID)の行に P1/P2 の名札を足す。名札の行は
            -- 選択肢が2つになり、左で行が動かない。積む一瞬だけ既定IDを空にして、同じ呼び出しの中で必ず戻す。
            -- (AddNewScreenToTop は BeginScreen まで同期で済ませて戻る。exe 0x258400。メモリ上の値だけで、
            --  この間にファイルへ書かれることは無い。失敗しても pcall の後で必ず戻す)
            local saved = {}
            for _, key in ipairs(REG_DEFAULT_ID_PREFS) do
                local ok, v = pcall(function() return PREFSMAN:GetPreference(key) end)
                if ok and type(v) == "string" and v ~= "" then
                    saved[key] = v
                    pcall(function() PREFSMAN:SetPreference(key, "") end)
                end
            end
            local pushed, err = pcall(function() SCREENMAN:AddNewScreenToTop(MANAGER, "SM_None") end)
            for key, v in pairs(saved) do
                pcall(function() PREFSMAN:SetPreference(key, v) end)
            end
            if next(saved) then Log("default profile IDs hidden during manager push and restored") end
            if not pushed then Log("manager push failed: " .. tostring(err)) end
        else
            SCREENMAN:SetNewScreen(MANAGER)
        end
    end
    -- 画面のタイマー(誰も決定していない間のもの)は、登録中は止めて隠す。再開(秒数)はログイン画面の
    -- プレイヤーごとのタイマーが受け持つ(DDR_REGISTER_SUSPEND の人は裏で減らし、戻ったら本人の残り・最低5秒。案A)。
    local function HoldScreenTimer(top, hold)
        local timer = top:GetChild("Timer")
        if not timer then return end
        if hold then
            if not timerHeld then timerHeld = true timer:visible(false) end
            pcall(function() timer:pause() end)
        elseif timerHeld then
            timerHeld = false
            -- IMPORTANT: メニュータイマーOFFでは再開しない。OFFでも本体のタイマーは子として残っており、
            --   start()すると数え始めて時間切れの遷移まで走る(Scripts/05 MenuTimer.lua の MenuTimerEnabled と同じ事故)。
            if type(MenuTimerEnabled) == "function" and not MenuTimerEnabled() then
                Log("screen timer not resumed; MenuTimer is OFF")
            elseif cfg.ownsScreenTimer and cfg.ownsScreenTimer() then
                -- 20 秒で上書きしない。ログイン画面が本人の残り(最低 5 秒)で再開する(2026-10-17 案A)。
                Log("screen timer left to login player timers")
            elseif not (cfg.anyDecided and cfg.anyDecided()) then
                pcall(function() timer:SetSeconds(20) end)
                pcall(function() timer:start() end)
                timer:visible(true)
                Log("screen timer resumed at 20")
            end
        end
    end
    local t = Def.ActorFrame {
        Name = "DDRRegisterLogin",
        InitCommand = function(self)
            owner, request, elapsed = self, nil, 0
            active, boundTop, entryInput = true, nil, nil
            -- 登録の画面から戻ってきたときは、ログイン画面の入力ロック(lockinput,3)を外し、入口の3秒待ちも省く。
            local returning = _G[KEY] ~= nil
            if returning then elapsed = REG_ENTRY_LOCK_SECONDS end
            local unlocked = not returning
            Log("login init; returning=" .. tostring(returning) .. "; hook pending in update")
            -- IMPORTANT: SetUpdateFunction は ActorFrame のメソッド(Def.Actor では nil)。
            self:SetUpdateFunction(function(s, dt)
                if not active then return end
                elapsed = elapsed + dt
                local current = SCREENMAN:GetTopScreen()
                local context = _G[KEY]
                local covered = context and context.keepLogin and context.loginScreen == boundTop
                    and current and (current:GetName() == MANAGER or current:GetName() == ENTRY)
                local top = covered and boundTop or current
                if not top or top:GetName() ~= LOGIN then return end
                -- finishtweening は queuecommand も破棄する。本体 Actor::FinishTweening /
                -- StopTweening を確認済み。入力受付の設置を演出の予約キューに置かない。
                if not entryInput then s:playcommand("Hook") end
                if boundTop ~= top then return end
                if context and context.keepLogin and context.phase == "closing" and current == boundTop then
                    RestoreRightSelection(context, top)
                    context.phase = "returned"
                    Log("stack returned; same login instance=true")
                end
                -- 戻りの演出を省く: 入場の切り替え中も含め、戻ってすぐの間は画面全体の動きを最後まで進める。
                if _G.DDR_REGISTER_RETURNING then pcall(function() top:finishtweening() end) end
                if top:IsTransitioning() then return end
                if not unlocked then
                    unlocked = true
                    pcall(function() top:lockinput(0) end)
                    Log("input lock released after returning from registration")
                end
                -- 戻りの演出を省く: 戻ってすぐの間、画面全体の動き(登場アニメーション)を最後まで進める。
                if _G.DDR_REGISTER_RETURNING then
                    pcall(function() top:finishtweening() end)
                    if elapsed >= REG_ENTRY_LOCK_SECONDS + REG_RETURN_SKIP_SECONDS then
                        _G.DDR_REGISTER_RETURNING = nil
                        Log("return animation skip finished")
                    end
                end
                if context and context.phase == "returned" and elapsed >= REG_ENTRY_LOCK_SECONDS + REG_RETURN_DELAY then
                    _G[KEY] = nil
                    if context.prevScreen and context.prevScreen ~= "" and type(top.SetPrevScreenName) == "function" then
                        top:SetPrevScreenName(context.prevScreen)
                    end
                    local restored = true
                    -- 元画面を保持した場合、相手は処理中も操作している。古いsnapshotへ巻き戻さない。
                    if not context.keepLogin and context.snapshot and cfg.restore then restored = cfg.restore(context.snapshot, owner:GetParent()) end
                    if context.keepLogin then _G.DDR_REGISTER_SUSPEND[context.player] = nil end
                    if not restored then
                        Log("restore failed; login state may need manual selection")
                    elseif context.createdID then
                        -- 未登録のカードから始めた登録: 作成されたプロフィールにカードを結び付ける(→ Scripts/07 Card.lua)
                        if context.cardId and type(CardLink) == "function" then CardLink(context.cardId, context.createdID) end
                        if Select(top, context.createdID, context.player) then OpenPanel(context.player, context.createdID) end
                    else
                        RestoreRightSelection(context, top)
                        if not context.snapshot and context.oldIndex then top:SetProfileIndex(context.player, context.oldIndex) end
                        if cfg.refresh then cfg.refresh(owner:GetParent()) end
                        -- 同意で「いいえ」/時間切れ: e-amusement pass を使わない(ゲスト)で決定する(本家と同じ)。
                        if context.guestOnReturn and top:GetProfileIndex(context.player) == 0 then
                            local ok = cfg.decide and cfg.decide(owner:GetParent(), context.player)
                            Log("consent declined -> guest decide called=" .. tostring(ok == true) .. " player=" .. tostring(context.player))
                        end
                    end
                    Log("returned: " .. tostring(context.result))
                end
                -- 「通信中」で待っている人: 本体の作成が終わり(戻りの処理まで済み)、ログイン画面が最前面に戻ったら開く。
                for _, pn in ipairs({ PLAYER_1, PLAYER_2 }) do
                    local w = waiting[pn]
                    if w then
                        w.t = w.t + dt
                        RegisterTimerTick(w, "consent", w.t, TimerOn() and not w.busy)
                        if not GAMESTATE:IsHumanPlayer(pn) then StopWaiting(pn, "unjoined")
                        elseif TimerOn() and w.t >= REG_CONSENT_SECONDS then
                            -- 同意の時間切れと同じ: e-amusement pass を使わない(ゲスト)で決定する
                            StopWaiting(pn, "consent timeout")
                            local ok = cfg.decide and cfg.decide(owner:GetParent(), pn)
                            Log("waiting consent timeout -> guest decide called=" .. tostring(ok == true) .. " player=" .. tostring(pn))
                        elseif not covered and not _G[KEY] and not request and current == top and w.t >= w.retry then
                            local selection, why = Capture(top, pn)
                            if selection and selection.player == pn then
                                StopWaiting(pn, "begin")
                                request, requestElapsed, requestCard = pn, w.t, w.cardId
                            elseif why then
                                w.retry = w.t + 0.5 -- 相手の通信中などの数秒は待ち続ける
                            else
                                StopWaiting(pn, "capture refused")
                            end
                        end
                    end
                end
                if request and not covered then
                    local pn = request
                    request = nil
                    Begin(top, pn, requestElapsed, requestCard)
                    requestElapsed, requestCard = nil, nil
                end
                for _, pn in ipairs({ PLAYER_1, PLAYER_2 }) do
                    local p = panels[pn]
                    if p then
                        if not GAMESTATE:IsHumanPlayer(pn) then ClosePanel(pn, "unjoined")
                        else
                            p.t = p.t + dt
                            local timed = TimerOn()
                            RegisterTimerTick(p, p.step, p.t, timed and p.autoNameHold == nil)
                            if p.step == "guideClosing" then
                                if p.t >= REG_GUIDE_OUT_SECONDS then
                                    p.step, p.t, p.dirty = "name", 0, true
                                    Log("name guide closed -> name entry player=" .. tostring(pn))
                                end
                            elseif p.autoNameHold ~= nil then
                                p.autoNameHold = p.autoNameHold + dt
                                if p.autoNameHold >= REG_AUTO_NAME_HOLD then
                                    p.finish, p.autoNameHold, p.autoNameReason = p.autoNameReason, nil, nil
                                end
                            elseif not timed then
                                -- 時間切れなし(案内の最初の決定ロックは p.t で続けて数える)
                            elseif p.step == "guide" and p.t >= REG_GUIDE_SECONDS then
                                p.step, p.t, p.dirty = "guideClosing", 0, true
                                RegisterSound("decide",pn)
                                Log("name guide timeout -> closing player=" .. tostring(pn))
                            elseif p.step == "name" and p.t >= REG_NAME_SECONDS and not p.finish then
                                p.finish = "timeout"
                            elseif p.step == "area" and p.t >= REG_AREA_SECONDS and not p.finish then
                                p.finish = "timeout"   -- 最後にカーソルが当たっているエリアで確定
                            elseif p.step == "done" and p.t >= REG_DONE_SECONDS and not p.finish then
                                p.finish = "timeout"
                            end
                            if p.finish then Advance(p, s) end
                        end
                    end
                end
                -- 閉じたフレームで再開できるよう、処理後の状態で判定する。
                HoldScreenTimer(top, next(panels) ~= nil or next(waiting) ~= nil
                    or (context and context.keepLogin and context.phase ~= "returned"))
                -- Refresh after Begin: the same login-layer panel presents
                -- waiting AND native-owned consent, without replacing its actor.
                context = _G[KEY]
                for _, pn in ipairs({ PLAYER_1, PLAYER_2 }) do
                    local w = waiting[pn]
                    local owned = context and context.keepLogin and context.loginScreen == boundTop
                        and context.player == pn and context.phase ~= "returned"
                    local shown = w ~= nil or owned == true
                    local wp = s:GetChild("RegWait" .. ToEnumShortString(pn))
                    if waitShown[pn] ~= shown then
                        if wp then wp:visible(shown) end
                        waitShown[pn] = shown
                    end
                    -- 待機中も同意を見せる(管理画面の上と同じ部品。カーソル無し、押したら「通信中」)
                    if wp and (w or owned) then
                        local view = owned and context or { player = pn, phase = "consent", keepLogin = true,
                            elapsed = w.t, waitBusy = w.busy == true, cardId = w.cardId }
                        wp:playcommand("RegUpdate", { context = view })
                        if w then w.presented = true end
                        local source = owned and "native" or "waiting"
                        if viewSources[pn] ~= source then
                            viewSources[pn] = source
                            Log("consent persistent panel player=" .. tostring(pn) .. " source=" .. source)
                        end
                    elseif wp then viewSources[pn] = nil end
                    local panel = s:GetChild("RegPanel" .. ToEnumShortString(pn))
                    local p = panels[pn]
                    if panel then
                        -- 状態が変わったときだけ描き直す(開いた/閉じた/カーソル・文字が変わった)。
                        if drawn[pn] ~= p or (p and p.dirty) then
                            panel:playcommand("RegPanel", { p = p })
                            drawn[pn] = p
                            if p then p.dirty = false end
                        end
                        if p then panel:playcommand("RegTick", { p = p }) end
                    end
                end
            end)
        end,
        HookCommand = function(self)
            if not active or entryInput then return end
            local top = SCREENMAN:GetTopScreen()
            if not top or top:GetName() ~= LOGIN then return end
            boundTop = top
            if cfg.bindScreen then cfg.bindScreen(top) end
            entryInput = function(event)
                local current = SCREENMAN:GetTopScreen()
                local context = _G[KEY]
                local covered = context and context.keepLogin and context.loginScreen == top
                    and current and (current:GetName() == MANAGER or current:GetName() == ENTRY)
                if not active or (current ~= top and not covered) then
                    return false
                end
                -- 作成所有者の実キーだけをnativeへ渡す。相手の入力は下のログインが扱う。
                if covered and event.PlayerNumber == context.player then return false end
                local pn, b = event.PlayerNumber, event.GameButton
                if not b or b == "" then b = event.button end
                local first = event.type == "InputEventType_FirstPress"
                -- LOGINの入場ロック中にも、未参加側のStartだけは既存Code処理へ渡す。
                -- この1押しは参加にだけ使い、本体へ再送してゲスト決定まで進めない。
                if current == top and first and (b == "Start" or b == "Center") and (pn == PLAYER_1 or pn == PLAYER_2)
                    and not GAMESTATE:IsHumanPlayer(pn) and cfg.peerInput then
                    if cfg.canJoin and not cfg.canJoin() then
                        if type(CardRouteTrace) == "function" then CardRouteTrace("login-start-exit-ignored", event) end
                        return true
                    end
                    cfg.peerInput(owner:GetParent(), event)
                    if type(CardRouteTrace) == "function" then CardRouteTrace("login-start-join", event) end
                    return true
                end
                -- 「通信中」で待っている人の入力はすべてここで受ける。右・戻るで一覧へ戻る。上下・決定は受け付けない。
                -- 同意は見えているが本体は相手が使用中。最初の1押し(左/下)は「通信中」を出して待たせる
                -- (本体の行を動かすには空いた後の実キーが要る)。カーソル無しなので右でも一覧へ戻る。
                if pn and waiting[pn] then
                    if first and (b == "Back" or b == "MenuRight" or b == "Right") then
                        if b ~= "Back" then ArmReturnRight(pn, event) end
                        StopWaiting(pn, "back")
                    elseif first and waiting[pn].presented
                        and (b == "MenuLeft" or b == "Left" or b == "MenuDown" or b == "Down") then
                        if covered and HandoffUnclaimedConsent(top, context, pn) then
                            -- Continue through the system-layer guard using the
                            -- same physical input, now owned by this player.
                            return false
                        end
                        waiting[pn].busy = true
                        Log("waiting YES requested; connecting shown player=" .. tostring(pn) .. " button=" .. tostring(b))
                    end
                    return true
                end
                -- 本体の作成を相手が使用中(重ねた画面がある / 戻りの処理中)に入口を押した: 「通信中」で待たせる。
                if pn and first and (b == "MenuLeft" or b == "Left") and _G[KEY] and _G[KEY].player ~= pn
                    and not panels[pn] and REG_ENABLED and not request and not top:IsTransitioning()
                    and elapsed >= REG_ENTRY_LOCK_SECONDS and not (cfg.canStart and not cfg.canStart())
                    and GAMESTATE:IsHumanPlayer(pn) and top:GetProfileIndex(pn) == 0 then
                    local selection = Capture(top, pn)
                    if selection and selection.player == pn then
                        StartWaiting(pn)
                        return true
                    end
                end
                -- パネル中の人の入力はすべてここで受ける(ログイン画面の決定・一覧移動へ流さない)。
                local p = event.PlayerNumber and panels[event.PlayerNumber]
                if p then
                    if not top:IsTransitioning() then PanelInput(p, event) end
                    return true
                end
                if cfg.guestConfirmInput and cfg.guestConfirmInput(owner:GetParent(), event) then return true end
                -- 通常LOGINの決定も共通入口で一度だけ配送する。未参加は上で参加だけ、
                -- 登録パネルは上で本人へ配送済み。本体Codeの重複はLOGIN側で無視する。
                if current == top and (b == "Start" or b == "Center") and cfg.peerInput then
                    if first and not top:IsTransitioning() and elapsed >= REG_ENTRY_LOCK_SECONDS
                        and not (cfg.canDecide and not cfg.canDecide(pn)) then
                        cfg.peerInput(owner:GetParent(), event)
                        if type(CardRouteTrace) == "function" then CardRouteTrace("login-start-dispatched", event) end
                    end
                    return true -- Repeat/Releaseからのゲスト決定・確認連打も禁止。
                end
                if covered then
                    if type(CardRouteTrace) == "function" then CardRouteTrace("registration-covered-peer", event) end
                    if cfg.peerInput then cfg.peerInput(owner:GetParent(), event) end
                    return true
                end
                if not REG_ENABLED or request or top:IsTransitioning() then return false end
                if (b ~= "MenuLeft" and b ~= "Left") or not first then return false end
                if elapsed < REG_ENTRY_LOCK_SECONDS or (cfg.canStart and not cfg.canStart()) then return false end
                if _G[KEY] and _G[KEY].phase ~= "returned" then return false end
                -- [+CREATE NEW PROFILE] へ移れるのは「未決定側が一覧の左端(番号0)にいて、相手がいればログイン済み」のときだけ。
                -- それ以外は false を返して従来どおりプロフィール一覧の移動に使わせる。
                -- 上キーを本体に受け取らせるため、この時点で見えない管理画面へ切り替え、その上にパネルを描く。
                if top:GetProfileIndex(pn) ~= 0 then return false end
                local selection = Capture(top, pn)
                if not selection or selection.player ~= pn then return false end
                request = pn
                Log("entry accepted; create item player=" .. tostring(pn))
                return true
            end
            _G.DDR_REGISTER_ENTRY_INPUT = entryInput
            -- 未登録のカード(疑似カードのキー / タイトル等から持ち越し)から、同意画面で新規登録を始める。
            -- ログイン画面側(CardRegister)が対象のプレイヤーを参加させ、ゲスト枠(番号 0)に合わせてから呼ぶ。
            -- 本体が空いていればすぐ、使用中なら空くまで、同意画面(カーソル無し)を出す(待機と同じ経路)。
            _G.DDR_REGISTER_START_FROM_CARD = function(pn, cardId)
                if not active or not REG_ENABLED or not GAMESTATE:IsHumanPlayer(pn) then return false end
                if panels[pn] or waiting[pn] or (_G[KEY] and _G[KEY].player == pn and _G[KEY].phase ~= "returned") then
                    Log("card registration refused: player busy player=" .. tostring(pn))
                    return false
                end
                if top:GetProfileIndex(pn) ~= 0 then
                    Log("card registration refused: not on the guest slot player=" .. tostring(pn))
                    return false
                end
                StartWaiting(pn, cardId)
                return true
            end
            Log("ready: left of the guest slot opens the consent; enabled=" .. tostring(REG_ENABLED))
        end,
        PlayerJoinedMessageCommand = function(self, params)
        end,
        OffCommand = function()
            active = false
            local owns = entryInput ~= nil and _G.DDR_REGISTER_ENTRY_INPUT == entryInput
            Log("login off; receiverOwned=" .. tostring(owns) .. " sameTop=" .. tostring(boundTop == SCREENMAN:GetTopScreen()))
            if owns then
                _G.DDR_REGISTER_ENTRY_INPUT = nil
                _G.DDR_REGISTER_START_FROM_CARD = nil
                _G.DDR_REGISTER_SUSPEND = {}
            end
            -- 「通信中」の待ちは画面と一緒に捨てる(戻りの画面で勝手に作成へ進めない)。
            for pn in pairs(waiting) do waiting[pn] = nil end
            -- パネルは _G.DDR_REGISTER_PANELS に残す(登録画面への切り替えでも続ける)。次の新規訪問で空にする。
            -- 古い画面の遅い Off で、新しい画面の入力・タイマー停止状態を消さない。
        end,
    }
    t[#t + 1] = NamePanel(PLAYER_1)
    t[#t + 1] = NamePanel(PLAYER_2)
    -- 本体を相手が使用中の間の同意(管理画面の上の同意と同じ部品・位置。仮の表示)
    for _, pn in ipairs({ PLAYER_1, PLAYER_2 }) do
        local w = Def.ActorFrame {
            Name = "RegWait" .. ToEnumShortString(pn),
            InitCommand = function(self) self:draworder(REG_LOGIN_DRAWORDER):visible(false) end,
        }
        w[#w + 1] = Panel(pn)
        t[#t + 1] = w
    end
    return t
end

local function Display(withBackground)
    local retained = _G[KEY] and _G[KEY].keepLogin
    local root = Def.ActorFrame {
        InitCommand = function(self)
            self:draworder(99999)
            self:SetUpdateFunction(function(s)
                local context = _G[KEY]
                -- IMPORTANT: 戻り("returned")の後も消さない。ログイン画面の読み込み中に下の画面が透けて見えるため。
                local top = SCREENMAN:GetTopScreen()
                s:visible(context ~= nil and (not retained or (top and top:GetName() == (mode == "entry" and ENTRY or MANAGER))))
                if context then s:playcommand("RegUpdate", { context = context }) end
            end)
        end,
    }
    if withBackground and not retained then
        local bg = ImagePath("background")
        root[#root + 1] = bg ~= "" and Def.Sprite { Texture = bg, InitCommand = function(self) self:Center() end }
            or Def.Quad { InitCommand = function(self) self:Center():zoomto(SCREEN_WIDTH, SCREEN_HEIGHT):diffuse(Color.Black) end }
        if bg == "" then root[#root + 1] = LoadActor(THEME:GetPathB("ScreenSelectStyle", "background")) end
    end
    -- ログイン画面のフレーム(BG01 外枠 / BG02 内側)を同じ位置・倍率で、登場の動きなしに描く。
    -- 位置と倍率は ScreenSelectProfile overlay.lua の P1Frame / P2Frame(cx∓214, cy+9, zoom 0.667)、BG02 は y-10 / zoomy 1.1。
    -- 見出し(upper + PLAYER 1/2、y-175)・下部バー(bottom、y+224)・「ボタンでゲームを開始します」(y+273)も、
    -- ログイン画面の登場演出が終わった後の位置で描く(UPPER_FRAME_Y=-62 / UPPER_ICON_Y=-117 と同じ)。
    if not retained then
    for _, pn in ipairs({ PLAYER_1, PLAYER_2 }) do
        root[#root + 1] = Def.ActorFrame {
            InitCommand = function(self) self:xy(REG_LOGIN_PANEL_X[pn], REG_LOGIN_PANEL_Y):zoom(0.667) end,
            RegUpdateCommand = function(self, p)
                local c = p.context
                self:visible(GAMESTATE:IsHumanPlayer(pn) and c ~= nil and (c.player == pn or not c.otherDone))
            end,
            LoadActor(THEME:GetPathG("", "ScreenSelectProfile/BG01")) .. { InitCommand = function(s) s:shadowlength(0) end },
            LoadActor(THEME:GetPathG("", "ScreenSelectProfile/BG02")) .. { InitCommand = function(s) s:y(-10):zoomy(1.1) end },
            Def.ActorFrame {
                InitCommand = function(s) s:y(-175) end,
                LoadActor(THEME:GetPathG("", "ScreenSelectProfile/" .. Model() .. "upper")) .. { InitCommand = function(s) s:valign(1):y(-62) end },
                LoadActor(THEME:GetPathG("", "ScreenSelectProfile/" .. (pn == PLAYER_1 and "P1" or "P2"))) .. { InitCommand = function(s) s:y(-117) end },
            },
            Def.ActorFrame {
                InitCommand = function(s) s:y(224) end,
                LoadActor(THEME:GetPathG("", "ScreenSelectProfile/" .. Model() .. "bottom")) .. { InitCommand = function(s) s:valign(0):y(-6) end },
            },
            LoadActor(THEME:GetPathG("", "ScreenSelectProfile/" .. Model() .. Language() .. "gamestart")) .. { InitCommand = function(s) s:y(273) end },
        }
    end
    end
    if not retained then
        root[#root + 1] = Panel(PLAYER_1)
        root[#root + 1] = Panel(PLAYER_2)
    end
    return root
end

-- ===== entry: 名前入力画面(本体の確定用)の上 =====
if mode == "entry" then
    return Display(true)
end

-- ===== manager: 管理画面の上。状態遷移の本体 =====
local function Finish(context, result)
    -- The 0.5 setter changes only the editor's current ID, not a profile. On a
    -- cancelled attempt restore it, unless another operation has changed it.
    -- Successful native creation keeps the newly-created ID as before.
    if context.editIDBeforePreparation ~= nil and not context.createdID then
        local ok, err = pcall(function()
            if (GAMESTATE:GetEditLocalProfileID() or "") == "" then
                GAMESTATE:SetEditLocalProfileID(context.editIDBeforePreparation)
                if GAMESTATE:GetEditLocalProfileID() ~= context.editIDBeforePreparation then
                    error("editor ID restore readback mismatch")
                end
                Log("editor ID restored after cancelled preparation")
            else
                Log("editor ID changed externally; preserving current value")
            end
        end)
        if not ok then Log("editor ID restore failed: " .. tostring(err)) end
    end
    if not RestoreDefaultIDs(context) then
        result = "STOP: default profile IDs could not be restored; " .. result
    end
    context.result, context.phase = result, "returned"
    if context.keepLogin then
        context.phase = "closing"
        Log(result .. "; closing stacked screens")
        return
    end
    -- 戻り中の印。値は登録した人(ログイン画面はこの人のキーを戻り直後だけ無視する)。
    _G.DDR_REGISTER_RETURNING = context.player
    Log(result)
    -- 積んだ画面ごと置き換える。本体の作成通知を送る経路はここを通らない。
    SCREENMAN:SetNewScreen(LOGIN)
end
local function LoadEntry(top, context)
    local ok, err = pcall(function()
        top:Load {
            SendOnPop = context.keepLogin and "SM_None" or "SM_BackFromEnterNameForNew",
            Question = "", InitialAnswer = REG_CREATE_NAME, MaxInputLength = 8,
            -- A guarded printable confirmation must not trigger the native
            -- Invalid sound. Accept one character, then normalize only the
            -- newly-created profile in FindCreated before presenting it.
            ValidateAppend = function(before, append)
                -- The native timer visits both joined players. After OnOK the
                -- hidden keyboard is rearmed off DONE; its second visit is silent.
                if context.okHandled then return true end
                if context.startPending and before == REG_CREATE_NAME
                    and type(append) == "string" and #append == 1 and not context.nativeConfirmAnswer then
                    context.appendSeen = true
                    context.nativeConfirmAnswer = before .. append
                    return true
                end
                return false
            end,
            Validate = function(answer)
                local ok = context.startPending == true and (answer == REG_CREATE_NAME or answer == context.nativeConfirmAnswer) and context.cursor == "yes"
                    and (GAMESTATE:GetEditLocalProfileID() or "") == "" and SameProfiles(context)
                if not ok then Log("validate refused") end
                return ok, ""
            end,
            OnOK = function(answer)
                -- 2人参加では本体の時間切れ処理が参加者ごとに確定を呼ぶ。反映は1回だけ。
                context.okCount = (context.okCount or 0) + 1
                if context.okHandled then Log("duplicate OnOK ignored count=" .. context.okCount) return end
                context.okHandled = true
                context.phase, context.waitStart = "submitted", context.elapsed
                -- Load resets the native visual keyboard off DONE, so the
                -- second human-player timer visit cannot call End/play Start
                -- again. It also restores the placeholder before native End
                -- stores its final answer. No joined-player state is changed.
                local rearmed, rearmError = LoadEntry(top, context)
                if not rearmed then Log("native entry rearm failed: " .. tostring(rearmError)) end
                if rearmed then Log("native confirmation rearmed; repeated timer End suppressed") end
                Log("consent accepted; native creation requested name=" .. tostring(answer))
            end,
            OnCancel = function()
                if context.phase == "consent" then context.cancel = "native-cancel" end
            end,
        }
    end)
    if not ok then return false, err end
    for _, childName in ipairs({ "Question", "Answer" }) do
        local child = top:GetChild(childName)
        if child then child:visible(false) end
    end
    return true
end
local t = Display(true)
-- IMPORTANT: SetUpdateFunction は ActorFrame のメソッド(Def.Actor では nil)。
t[#t + 1] = Def.ActorFrame {
    InitCommand = function(self)
        self:SetUpdateFunction(function(_, dt)
            local context, top = _G[KEY], SCREENMAN:GetTopScreen()
            if not context then
                if top and top:GetName() == MANAGER and not top:IsTransitioning() then
                    -- 登録中でないのにこの画面に来た(ログイン画面の Cancel 先が残っていた等)。タイトルへ逃がす。
                    local title = Branch and type(Branch.TitleMenu) == "function" and Branch.TitleMenu() or LOGIN
                    Log("no registration context; leaving to " .. tostring(title))
                    SCREENMAN:SetNewScreen(title)
                end
                return
            end
            if context.phase == "returned" then return end
            local name = top and top:GetName() or ""
            if context.keepLogin and context.phase == "closing" then
                if (name == ENTRY or name == MANAGER) and context.popTarget ~= top and not top:IsTransitioning() then
                    -- 戻り通知は積む時点で SM_None。Load の再実行では stack の通知を変更できない。
                    context.popTarget = top
                    Log("stack pop requested screen=" .. name)
                    top:PostScreenMessage("SM_GoToPrevScreen", 0)
                end
                return
            end
            if name ~= MANAGER and name ~= ENTRY then Finish(context, "STOP: unexpected screen " .. name) return end
            local container = name == MANAGER and top:GetChild("Container")
            if container then container:visible(false) end
            if top:IsTransitioning() then return end
            context.elapsed = (context.elapsed or 0) + dt
            RegisterTimerTick(context, context.phase == "consent" and "consent" or nil,
                context.elapsed, TimerOn() and not context.startPending)
            if context.phase == "opening" then
                if name ~= MANAGER then return end
                local row, id = top:GetCurrentRowIndex(context.player), GAMESTATE:GetEditLocalProfileID() or ""
                context.nativeStartRow, context.nativeStartID = row, id
                Log("manager opened row=" .. tostring(row) .. " editID=" .. id .. " player=" .. tostring(context.player)
                    .. " master=" .. tostring(GAMESTATE:GetMasterPlayerNumber()) .. " P1 row=" .. tostring(top:GetCurrentRowIndex(PLAYER_1))
                    .. " P2 row=" .. tostring(top:GetCurrentRowIndex(PLAYER_2)))
                -- 通常は行1(既存プロフィール)。前回の登録を「上/左」の後に取り消して戻ると、本体は行0・編集ID空のまま
                -- 再開する(2026-10-17 実機)。その場合は行移動が済んでいるものとして扱い、本体へは何も通さない。
                local prepared = row == 0 and id == ""
                local last = type(top.GetNumRows) == "function" and top:GetNumRows() - 1 or -1
                -- 0.5 exposes SetEditLocalProfileID (0.4.19 does not). The
                -- native SM_BackFromEnterNameForNew handler requires an empty
                -- edit ID, but never reads the selected row in its creation
                -- branch. Prepare that state directly, with a checked readback.
                -- Never send navigation/Start events or create a profile here.
                if type(GAMESTATE.SetEditLocalProfileID) == "function" then
                    if not SameProfiles(context) then Finish(context, "STOP: profile list changed before preparation") return end
                    context.editIDBeforePreparation = id
                    local ok, value = pcall(function()
                        GAMESTATE:SetEditLocalProfileID("")
                        return GAMESTATE:GetEditLocalProfileID()
                    end)
                    if not ok or value ~= "" then
                        Finish(context, "STOP: editor ID preparation failed; " .. tostring(value)) return
                    end
                    context.directCreate, prepared = true, true
                    Log("native creation prepared via SetEditLocalProfileID; row=" .. tostring(row)
                        .. " unchanged; consent keys=Left/Down player=" .. tostring(context.player))
                end
                -- 通常は行1から始まり「上」で行0。作成の後は本体の編集IDが新しいプロフィール(最終行)になり、
                -- 最終行から始まる。そこから行0へは「下」1回(折り返し)でしか届かない(2026-10-17 実機)。
                if prepared then context.itemKey = "any"
                elseif row == 1 and id ~= "" then context.itemKey = "Up"
                elseif row == last and row > 1 and id ~= "" then context.itemKey = "Down"
                end
                if not _G[GUARD] or not context.itemKey then
                    Finish(context, "STOP: unexpected native manager state row=" .. tostring(row) .. " last=" .. tostring(last)) return
                end
                -- itemKey: 同意の最初の1押しで本体へ通す向き(Up=左 / Down=下 / any=既に行0)。
                local choices = "?"
                pcall(function() choices = tostring(top:GetOptionRow(row):GetNumChoices()) end)
                Log("consent preparation key=" .. tostring(context.itemKey) .. " row=" .. tostring(row)
                    .. " choices=" .. choices .. " (Left is optional on single-choice P1 rows)")
                if prepared then
                    context.rowMoved, context.rowMoveButton = true, context.directCreate and "edit-id-api" or "already-row-0"
                end
                -- +CREATE NEW PROFILE の画面は廃止(2026-10-17)。待機中に同意を見ていた時間は同意の制限時間に含める。
                context.phase, context.elapsed = "consent", context.startElapsed or 0
                return
            end
            if context.phase == "item" then
                if context.cancel then Finish(context, "CANCEL: " .. context.cancel .. "; no profile created") return end
                local login = LoginLeft(context.player)
                if login then
                    -- ログインの残りが尽きた: 一覧へ戻し、ログイン側の時間切れ(ゲスト / タイトル)に任せる
                    if login <= 0 and not context.itemDone then
                        Finish(context, "CANCEL: create item login timeout; no profile created") return
                    end
                elseif TimerOn() and context.elapsed >= REG_ITEM_SECONDS and not context.itemDone then
                    Finish(context, "CANCEL: create item timeout; no profile created") return
                end
                if context.itemDone then
                    context.phase, context.elapsed = "consent", 0
                    Log("create item -> consent player=" .. tostring(context.player))
                end
                return
            end
            if context.phase == "consent" then
                if context.cancel then
                    context.guestOnReturn = context.cancel == "no"
                    Finish(context, "CANCEL: " .. context.cancel .. "; no profile created") return
                end
                if TimerOn() and context.elapsed >= REG_CONSENT_SECONDS and not context.startPending then
                    context.guestOnReturn = true
                    Finish(context, "CANCEL: consent timeout; no profile created") return
                end
                if name == MANAGER and context.rowMoved and not context.entryOpen then
                    local row, id = top:GetCurrentRowIndex(context.player), GAMESTATE:GetEditLocalProfileID() or ""
                    if not SameProfiles(context) then Finish(context, "STOP: profile list changed") return end
                    if id ~= "" or (not context.directCreate and row ~= 0) then
                        if context.directCreate then
                            Finish(context, "STOP: editor ID changed after native creation preparation") return
                        end
                        local knownRow = false
                        if type(row) == "number" and row >= 1 and row <= PROFILEMAN:GetNumLocalProfiles() then
                            local ok, expected = pcall(function() return PROFILEMAN:GetLocalProfileIDFromIndex(row - 1) end)
                            knownRow = ok and expected == id and context.before[id] ~= nil
                        end
                        if (row == context.nativeStartRow and id == context.nativeStartID) or knownRow then
                            context.rowMoveCheckStart = context.rowMoveCheckStart or context.elapsed
                            if context.elapsed - context.rowMoveCheckStart < REG_ROW_MOVE_WAIT_SECONDS then return end
                            local choices = "?"
                            pcall(function() choices = tostring(top:GetOptionRow(row):GetNumChoices()) end)
                            context.rowMoved, context.rowMoveRetry = false, true
                            Log("native row pending; consent retained; retry Up/Left player=" .. tostring(context.player)
                                .. " row=" .. tostring(row) .. " choices=" .. choices .. " via=" .. tostring(context.rowMoveButton))
                            return
                        end
                        Finish(context, "STOP: row move via " .. tostring(context.rowMoveButton) .. " gave row=" .. tostring(row) .. " editID=" .. id) return
                    end
                    Log("row check via " .. tostring(context.rowMoveButton) .. ": P1 row=" .. tostring(top:GetCurrentRowIndex(PLAYER_1))
                        .. " P2 row=" .. tostring(top:GetCurrentRowIndex(PLAYER_2)) .. " editID=" .. id)
                    context.entryOpen = true
                    Log("native creation ready via " .. tostring(context.rowMoveButton) .. "; opening hidden entry")
                    SCREENMAN:AddNewScreenToTop(ENTRY, context.keepLogin and "SM_None" or "SM_BackFromEnterNameForNew")
                    return
                end
                if name == ENTRY and context.entryOpen and not context.entryReady then
                    if type(top.Load) ~= "function" then Finish(context, "STOP: entry Load unavailable") return end
                    local ok, err = LoadEntry(top, context)
                    if not ok then Finish(context, "STOP: entry Load failed: " .. tostring(err)) return end
                    context.entryReady = true
                    Log("hidden entry ready; InitialAnswer=" .. REG_CREATE_NAME)
                    return
                end
                if name == ENTRY and context.startPending and not context.commitSent then
                    if type(DDRCompatSMFamily)=="function" and DDRCompatSMFamily() then
                        -- Plain ScreenTextEntry commits via the actual Enter input.
                        -- Its timer notification has no valid FirstPress and cannot commit.
                        if context.elapsed - (context.startTime or 0) >= REG_PRINTABLE_WAIT then
                            context.startPending = false
                            Log("native Enter did not commit; accepting retry")
                        end
                    elseif context.appendSeen then
                        -- 本体は文字キーでカーソルを DONE へ移している。時間切れ処理で DONE を押した扱いにする。
                        context.commitSent = true
                        Log("native entry primed; posting SM_MenuTimer once")
                        top:PostScreenMessage("SM_MenuTimer", 0)
                    elseif context.elapsed - (context.startTime or 0) >= REG_PRINTABLE_WAIT then
                        context.startPending = false
                        Log("confirm did not reach native entry; waiting for another press")
                    end
                end
                return
            end
            if context.phase == "submitted" then
                if name ~= MANAGER then return end
                if context.keepLogin and not context.creationNotified then
                    -- OnOK の中ではまだ本体の last answer が確定していない。
                    -- native End が完了して管理画面に戻った後だけ、作成を一度通知する。
                    if not context.okHandled or not SameProfiles(context)
                        or (GAMESTATE:GetEditLocalProfileID() or "") ~= "" then
                        Finish(context, "STOP: unsafe creation notification") return
                    end
                    context.creationNotified, context.waitStart = true, context.elapsed
                    Log("native entry returned; posting creation notification once")
                    top:PostScreenMessage("SM_BackFromEnterNameForNew", 0)
                    return
                end
                local id, reason = FindCreated(context)
                if id then
                    context.createdID = id
                    local data = type(LoadDDRProfileDataByProfileID) == "function" and LoadDDRProfileDataByProfileID(id)
                    local marked = false
                    local loginSide = context.player == PLAYER_2 and "P2" or "P1"
                    if type(data) == "table" and type(SaveDDRProfileDataByProfileID) == "function" then
                        if type(DDRNewProfileDefaults) == "function" then
                            DDRNewProfileDefaults(data)
                        else Log("ERROR: new-profile defaults helper missing") end
                        data.RegistrationPending = true
                        data.LoginSide = loginSide -- SYSTEM値ではなく、実際に新規登録した側を初回だけ保存。
                        marked = SaveDDRProfileDataByProfileID(id, data) == true
                        if type(DDRTraceNewProfileDefaults) == "function" then
                            DDRTraceNewProfileDefaults(LoadDDRProfileDataByProfileID(id), "creation-readback:" .. id)
                        end
                    end
                    Finish(context, "PASS: created id=" .. id .. " name=" .. REG_CREATE_NAME .. " pendingMarked=" .. tostring(marked) .. " loginSide=" .. loginSide)
                elseif reason or context.elapsed - (context.waitStart or 0) >= REG_CREATE_WAIT_SECONDS then
                    Finish(context, "STOP: " .. (reason or "native creation did not return a new profile"))
                end
            end
        end)
    end,
}
return t
