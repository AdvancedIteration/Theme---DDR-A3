-- カード(e-amusement pass)の受け口。→ docs/card-login.md
--
-- 2026-09-18: リーダーが手元に無いので **キーを 1 つ押す = そのプロファイルのカードをかざした** とみなす
-- 疑似カード(CARD_SIM_*)から始める。本物のリーダー(HID キーボード型の打鍵)はこの後の段階で
-- 同じ CardTouch 系の関数へつなぐ。
--
-- 受け付ける場所:
--   ① ゲーム開始前の画面(タイトル / デモ等。CARD_PRE_GAME_SCREENS)
--      → epass の音と同時に白へフェード → ログイン画面へ。着いたら CARD_PENDING を
--        ログイン画面が拾い、そのプロファイルで決定(通信中)まで進める
--   ② ログイン画面(ScreenSelectProfile overlay.lua の CardApply)
--   ③ 言語選択中/タイトルの白切替中はSystemLayerで最大2件を受付順に保留。CARD_PENDINGは列の先頭。
--
-- IMPORTANT: Scripts/ なので変更したら再起動。消費側は type(...) == "function" で確かめてから呼ぶ。

CARD_SIM_ENABLE = true
-- キー(DeviceButton_ の後ろ)-> ローカルプロファイルの番号(1 始まり = GetLocalProfileFromIndex(i-1))
-- IMPORTANT: テンキー(KP *)は 2P の操作に割り当て済みなので使わない。英字は b / n 等の未割当のものだけ。
CARD_SIM_KEYS = { b = 1, n = 2 }

CARD_PRE_GAME_SCREENS = {
	ScreenTitleMenu = true, ScreenTitleJoin = true,
	ScreenWarning = true, ScreenCompany = true, ScreenLogo = true,
	ScreenHowToPlay = true, ScreenDemonstration = true,
}
CARD_WHITE_SEC  = 2.0    -- 白へフェードする時間(_ScreenCover に sec で渡す。2026-09-18 ユーザー指定 1.0 -> 2.0)
CARD_PASS_CLOSE_SEC = 0.25 -- パス受付後の速いドア閉じ。
CARD_PASS_SOUND_SECONDS = 64845 / 44100 -- Login epass.oggの総サンプル数/周波数。
CARD_PASS_AFTER_SOUND = 0.5
CARD_LOGIN_SCREEN = "ScreenSelectProfile"
CARD_NEXT_SCREEN  = "ScreenSelectLanguage"   -- 白の後に移る画面(本家どおり言語選択から)
CARD_TRACE = true
CARD_ROUTE_TRACE = true  -- 常時受付の第1段階: 入力経路の観測だけ。判定・参加・保存は変更しない。
CARD_PENDING_MAX = 2    -- ログイン前に引き継ぐパスは左右2人分。満杯/重複は音も遷移も追加しない。
CARD_LANGUAGE_CANCELLED = false -- 言語画面から戻る場合は、退出中に新しい参加/パスを受け付けない。

CARD_PENDING = nil       -- 保留列の先頭（既存の表示側から参照する読み取り用の窓）
CARD_PENDING_QUEUE = {}  -- { cardId, profileId, index, source } を受付順に保持。選択時は安定IDでindexを引き直す。
CARD_BUSY    = false     -- タイトル等からの遷移中

function CardTrace(s) if CARD_TRACE then Trace("[Card] " .. tostring(s)) end end

-- 基本プレイサイド。未設定/不正値はSYSTEMへ、SYSTEMも未設定なら1Pへ。
-- 既存プロフィールの未設定を保つため、読取時の補完保存やdefaultDDRProfileDataへの追加はしない。
function CardNormalizeLoginSide(value)
	if value == "P1" or value == "P2" then return value end
	return nil
end

function CardDefaultLoginSide()
	local value = type(ReadPrefFromFile) == "function" and ReadPrefFromFile("CardLoginDefaultSide") or nil
	return CardNormalizeLoginSide(value) or "P1"
end

function CardProfileLoginSide(profileId)
	if not profileId or profileId == "" or type(LoadDDRProfileDataByProfileID) ~= "function" then return nil end
	local data = LoadDDRProfileDataByProfileID(profileId)
	return type(data) == "table" and CardNormalizeLoginSide(data.LoginSide) or nil
end

function CardPreferredPlayer(profileId, readerSide)
	local side = CardNormalizeLoginSide(readerSide) or CardProfileLoginSide(profileId) or CardDefaultLoginSide()
	return side == "P2" and PLAYER_2 or PLAYER_1
end

-- 入力イベント -> プロファイル番号(疑似カード)。当たらなければ nil
function CardIndexFromEvent(event)
	if not CARD_SIM_ENABLE or not event or event.is_mouse then return nil end
	if event.type ~= "InputEventType_FirstPress" then return nil end
	local di = event.DeviceInput
	if not di or tostring(di.device) ~= "InputDevice_Key" then return nil end
	local key = string.match(tostring(di.button), "^DeviceButton_(.+)$")
	local idx = key and CARD_SIM_KEYS[key]
	if not idx then return nil end
	local n = PROFILEMAN:GetNumLocalProfiles()
	if idx > n then
		CardTrace(string.format("キー %s -> プロファイル %d は存在しません(%d 個)", key, idx, n))
		return nil
	end
	CardTrace(string.format("疑似カード キー=%s -> プロファイル %d", key, idx))
	return idx
end

-- ============================================================
-- カード ID とプロフィールの結び付け(2026-10-18 ユーザー承認の設計。→ docs/card-login.md 末尾)
-- 疑似カード: 本体のキー設定(Save/Keymaps.ini)とショートカット設定のどれにも使われていない A〜Z の
--   キー 1 つ = カード 1 枚("KEY:B" など)。本物のリーダーのカード番号も同じ「カード ID」で扱う予定。
-- 結び付けは各プロフィールのテーマ用データ(DDRProfileData.lua)の CardID。かざしたら全プロフィールから探す。
-- 結び付けが 1 件も無いときだけ、従来の割り当て(CARD_SIM_KEYS: B → 1 番、N → 2 番)を最初に登録する。
-- 未登録のカードはログイン画面で新規登録(同意画面から)へ回し、作成されたプロフィールに結び付ける。
-- ============================================================
CARD_ID_KEYS = true   -- false で従来(CARD_SIM_KEYS の固定割り当てだけ)に戻る

local function CardUsedKeys()
	local used = {}
	pcall(function()
		local raw, game = nil, "dance"
		pcall(function() game = GAMESTATE:GetCurrentGame():GetName() end)
		local f = RageFileUtil:CreateRageFile()
		if f:Open("Save/Keymaps.ini", 1) then raw = f:Read() f:Close() end
		f:destroy()
		local section
		for line in (raw or ""):gmatch("[^\r\n]+") do
			local name = line:match("^%s*%[(.-)%]%s*$")
			if name then section = name
			elseif section == game then
				local values = line:match("^%s*[12]_.-=(.*)$")
				for value in (values or ""):gmatch("[^:]+") do
					local key = value:match("^%s*Key_(.-)%s*$")
					if key then used[key:lower()] = true end
				end
			end
		end
	end)
	pcall(function()
		if type(ShortcutGet) ~= "function" or type(ShortcutParse) ~= "function" or type(SHORTCUT_ACTIONS) ~= "table" then return end
		for _, pn in ipairs({ PLAYER_1, PLAYER_2 }) do
			for _, action in ipairs(SHORTCUT_ACTIONS) do
				local parsed = ShortcutParse(ShortcutGet(action, pn))
				if parsed and parsed.kind == "DB" and parsed.device == "Key" then used[tostring(parsed.button):lower()] = true end
			end
		end
	end)
	return used
end

function CardUnavailableKeys() return CardUsedKeys() end

-- 入力イベント -> カード ID("KEY:B")。疑似カードのキーでなければ nil
function CardIDFromEvent(event)
	if event and event.type == "InputEventType_FirstPress" and type(event.B2LCardID) == "string"
		and (event.B2LReaderSide == "P1" or event.B2LReaderSide == "P2") then
		local technology, id = event.B2LCardID:match("^NFC:([%w]+):([A-F0-9]+)$")
		if technology == "FeliCa" and #id == 16 then return event.B2LCardID end
		if technology == "ISO14443A" and (#id == 8 or #id == 14 or #id == 20) then return event.B2LCardID end
		return nil
	end
	if not CARD_SIM_ENABLE or not event or event.is_mouse then return nil end
	if event.type ~= "InputEventType_FirstPress" then return nil end
	local di = event.DeviceInput
	if not di or tostring(di.device) ~= "InputDevice_Key" then return nil end
	local key = string.match(tostring(di.button), "^DeviceButton_(%a)$")
	if not key then return nil end
	key = key:lower()
	if not CARD_ID_KEYS then return CARD_SIM_KEYS[key] and ("KEY:" .. key:upper()) or nil end
	if CardUsedKeys()[key] then return nil end
	return "KEY:" .. key:upper()
end

-- 診断専用。CardLookupは初回にCardIDを保存するため、観測では呼ばない。
-- 常駐guardから呼んでも入力を消費せず、失敗しても既存の入力処理へ影響させない。
function CardRouteTrace(stage, event, detail)
	if not CARD_ROUTE_TRACE then return false end
	local ok, logged = pcall(function()
		local function read(object, method, ...)
			if not object or type(object[method]) ~= "function" then return "?" end
			local success, value = pcall(object[method], object, ...)
			if success then return tostring(value) end
			return "?"
		end
		local top = SCREENMAN:GetTopScreen()
		local name = read(top, "GetName")
		if not CARD_PRE_GAME_SCREENS[name] and name ~= "ScreenSelectLanguage" and name ~= "ScreenSelectProfile"
			and name ~= "ScreenDDRRegister" and name ~= "ScreenDDRRegisterEntry" then return false end
		local cardId
		if event then
			if event.type ~= "InputEventType_FirstPress" then return false end
			cardId = CardIDFromEvent(event)
			if not cardId and event.GameButton ~= "Start" then return false end
		end
		local context = _G.DDR_REGISTER
		local login = context and context.loginScreen or top
		local pending = CARD_PENDING
		local parts = { "stage=" .. tostring(stage), "top=" .. name, "transition=" .. read(top, "IsTransitioning"),
			"player=" .. tostring(event and event.PlayerNumber), "button=" .. tostring(event and event.GameButton),
			"key=" .. tostring(event and event.DeviceInput and event.DeviceInput.button), "card=" .. tostring(cardId),
			"busy=" .. tostring(CARD_BUSY), "pending=" .. tostring(pending and (pending.cardId or pending.index)),
			"nativeOwner=" .. tostring(context and context.player), "nativePhase=" .. tostring(context and context.phase) }
		for _, pn in ipairs({ PLAYER_1, PLAYER_2 }) do
			local panel = _G.DDR_REGISTER_PANELS and _G.DDR_REGISTER_PANELS[pn]
			local suspended = _G.DDR_REGISTER_SUSPEND and _G.DDR_REGISTER_SUSPEND[pn]
			parts[#parts+1] = tostring(pn) .. "{joined=" .. read(GAMESTATE, "IsSideJoined", pn)
				.. ",human=" .. read(GAMESTATE, "IsHumanPlayer", pn) .. ",index=" .. read(login, "GetProfileIndex", pn)
				.. ",suspended=" .. tostring(suspended == true) .. ",panel=" .. tostring(panel and panel.step) .. "}"
		end
		if detail then parts[#parts+1] = tostring(detail) end
		Trace("[LoginIngress] " .. table.concat(parts, " "))
		return true
	end)
	return ok and logged == true
end

local function CardSaveID(id, cardId)
	if type(LoadDDRProfileDataByProfileID) ~= "function" or type(SaveDDRProfileDataByProfileID) ~= "function" then return false end
	local data = LoadDDRProfileDataByProfileID(id)
	if type(data) ~= "table" then return false end
	data.CardID = cardId
	return SaveDDRProfileDataByProfileID(id, data) == true
end

-- カード ID -> ローカルプロフィールの番号(1 始まり)。未登録なら nil
function CardLookup(cardId)
	if not cardId or type(LoadDDRProfileDataByProfileID) ~= "function" then return nil end
	local n, any, found = PROFILEMAN:GetNumLocalProfiles(), false, nil
	for i = 1, n do
		local id = PROFILEMAN:GetLocalProfileIDFromIndex(i - 1)
		local data = LoadDDRProfileDataByProfileID(id)
		local c = type(data) == "table" and data.CardID or nil
		if data and data.LoginMethod then any = true end
		if type(ProfileLoginBinding) == "function" then local _, binding = ProfileLoginBinding(id, data); c = binding end
		if c and c ~= "" then
			any = true
			if c == cardId and not found then found = i end
		end
	end
	if found then return found end
	if not any then
		-- 結び付けが 1 件も無い: 従来の割り当てを登録してから探し直す(既存の B / N の動きを保つ)
		for key, idx in pairs(CARD_SIM_KEYS or {}) do
			if idx <= n then
				local id = PROFILEMAN:GetLocalProfileIDFromIndex(idx - 1)
				local ok = CardSaveID(id, "KEY:" .. key:upper())
				CardTrace(string.format("従来の割り当てを登録 KEY:%s -> %s ok=%s", key:upper(), id, tostring(ok)))
				if "KEY:" .. key:upper() == cardId then found = idx end
			end
		end
	end
	return found
end

-- Never steal an existing credential while registering or changing a profile.
function CardLink(cardId, profileId)
    if type(ProfileLoginSave) == "function" then
        local normalized, method = ProfileLoginNormalizeID(cardId)
        if not normalized then return false end
        return ProfileLoginSave(profileId, method, normalized)
    end
    return false
end

-- 入力イベント -> { cardId, index(登録済みなら番号) }。カードでなければ nil
function CardFromEvent(event)
	local cardId = CardIDFromEvent(event)
	if not cardId then return nil end
	local idx = CardLookup(cardId)
	CardTrace(string.format("疑似カード %s -> %s", cardId, idx and ("プロファイル " .. idx) or "未登録"))
	return { cardId = cardId, index = idx, readerSide = event.B2LReaderCount ~= 1 and event.B2LReaderSide or nil }
end

function CardIsPreGameScreen(name)
	return name ~= nil and CARD_PRE_GAME_SCREENS[name] == true
end

-- 表示側は読み取りだけ。旧形式の先頭だけを渡す消費側にも対応する。
function CardPendingEntries()
	if #CARD_PENDING_QUEUE > 0 then return CARD_PENDING_QUEUE end
	return CARD_PENDING and { CARD_PENDING } or {}
end

function CardClearPending(reason)
	if CARD_PENDING then CardTrace("保留パスを解除: " .. tostring(reason)) end
	CARD_PENDING_QUEUE, CARD_PENDING = {}, nil
end

function CardQueuePending(card, source)
	if #CARD_PENDING_QUEUE == 0 and CARD_PENDING then CARD_PENDING_QUEUE[1] = CARD_PENDING end
	local id = card.index and PROFILEMAN:GetLocalProfileIDFromIndex(card.index - 1) or nil
	for _, queued in ipairs(CARD_PENDING_QUEUE) do
		if queued.cardId == card.cardId or (id and queued.profileId == id) then
			CardTrace("保留パスの重複を無視: " .. tostring(card.cardId))
			return false
		end
	end
	if #CARD_PENDING_QUEUE >= CARD_PENDING_MAX then
		CardTrace("保留パスが満杯のため受け付けません: " .. tostring(card.cardId))
		return false
	end
	CARD_PENDING_QUEUE[#CARD_PENDING_QUEUE+1] = {cardId=card.cardId, profileId=id, index=card.index, source=source, readerSide=card.readerSide}
	CARD_PENDING = CARD_PENDING_QUEUE[1]
	local side=CardPreferredPlayer(id,card.readerSide)
	for i=1,#CARD_PENDING_QUEUE-1 do
		local prior=CARD_PENDING_QUEUE[i]
		if prior.audioPlayer==side then side=side==PLAYER_1 and PLAYER_2 or PLAYER_1 end
	end
	CARD_PENDING_QUEUE[#CARD_PENDING_QUEUE].audioPlayer=side
	DDRSideSound.Play("Login","epass",side)
	CardTrace("保留パスを受付: " .. tostring(card.cardId) .. " source=" .. tostring(source) .. " count=" .. #CARD_PENDING_QUEUE)
	CardRouteTrace("pending-enqueued", nil, "card=" .. tostring(card.cardId) .. " count=" .. #CARD_PENDING_QUEUE)
	return true
end

function CardPopPending()
	local pending
	if #CARD_PENDING_QUEUE > 0 then
		pending = table.remove(CARD_PENDING_QUEUE, 1)
		CARD_PENDING = CARD_PENDING_QUEUE[1]
	else
		pending, CARD_PENDING = CARD_PENDING, nil
	end
	if pending and pending.profileId then
		pending.index = nil
		for i = 1, PROFILEMAN:GetNumLocalProfiles() do
			if PROFILEMAN:GetLocalProfileIDFromIndex(i - 1) == pending.profileId then pending.index = i; break end
		end
		pending.missing = pending.index == nil
		if pending.missing then CardTrace("保留したプロフィールが見つからないので破棄: " .. tostring(pending.profileId)) end
	end
	return pending
end

-- ① ゲーム開始前の画面の入力コールバックから呼ぶ
function CardPreGameInput(event)
	if type(CardRouteTrace) == "function" then CardRouteTrace("pregame-input", event) end
	local card = CardFromEvent(event)
	if not card then return false end
	local idx = card.index
	local top = SCREENMAN:GetTopScreen()
	local name = top and top:GetName()
	if not CardIsPreGameScreen(name) then return false end
	if GAMESTATE:GetCoinMode() ~= "CoinMode_Home" and GAMESTATE:GetCoinMode() ~= "CoinMode_Pay" and not GAMESTATE:EnoughCreditsToJoin() then
		CardTrace("クレジットが足りないので受け付けません")
		return true
	end
	if not CardQueuePending(card, name) or CARD_BUSY then return true end
	-- Start may already have committed the title's normal transition while
	-- GetTopScreen still returns the outgoing title. Queue this pass for LOGIN;
	-- do not launch a second white cover or a delayed return to language select.
	if (name == "ScreenTitleMenu" or name == "ScreenTitleJoin") and top:IsTransitioning()
		and (GAMESTATE:IsSideJoined(PLAYER_1) or GAMESTATE:IsSideJoined(PLAYER_2)) then
		CardTrace("開始済みタイトルの退出中: パス保留のみ(白フェード再開なし)")
		CardRouteTrace("pregame-exit-pass-queued", event)
		return true
	end
	CARD_BUSY = true
	if type(CardRouteTrace) == "function" then CardRouteTrace("pregame-pending-set", event) end
	CardTrace(string.format("%s でカード -> ドア閉じでログイン画面へ(%s)", tostring(name),
		idx and ("プロファイル " .. idx) or ("未登録 " .. card.cardId .. " は新規登録へ")))
	MESSAGEMAN:Broadcast("ScreenCover", { op = "close", kind = "door", openOn = CARD_NEXT_SCREEN, sec = CARD_PASS_CLOSE_SEC, waitLanguageReady = true, silentClose = true })
	MESSAGEMAN:Broadcast("CardGoLogin")
	return true
end

-- SystemLayerから、画面のlockinputや言語選択の入力判定より先に受付。
-- LOGIN/nativeの受付は確認済みの既存経路を維持し、この段階ではログイン前だけを統合する。
function CardTransitionInput(event)
	local top = SCREENMAN:GetTopScreen()
	local name = top and top:GetName()
	if CardIsPreGameScreen(name) then return CardPreGameInput(event) end
	if name ~= "ScreenSelectLanguage" then return false end
	if CARD_LANGUAGE_CANCELLED then return CardIDFromEvent(event) ~= nil end
	local card = CardFromEvent(event)
	if not card then return false end
	CardQueuePending(card, name)
	return true
end

-- 言語決定後の画面切替中にも、反対側のStartは「参加」だけ受け付ける。
-- 入力は消費しない。言語の確定は従来の画面へ任せ、LOGINの決定へは持ち越さない。
local startJoinSoundAt={}
function CardStartJoinSound(pn)
    local now=GetTimeSinceStart()
    if startJoinSoundAt[pn] and now-startJoinSoundAt[pn]<0.1 then return end
    startJoinSoundAt[pn]=now
    DDRSideSound.Play("Common","start",pn)
end
-- Transition:GetTweenTimeLeft is zero until that transition actually starts.
function CardTitleOutgoing(top)
    if not top then return false end
    local name=top:GetName()
    if name~="ScreenTitleJoin" and name~="ScreenTitleMenu" then return false end
    local out=top:GetChild("Out")
    return out~=nil and out:GetTweenTimeLeft()>0
end
function CardLanguageJoinInput(event)
	if not event or event.type ~= "InputEventType_FirstPress" or event.GameButton ~= "Start" then return false end
	local pn = event.PlayerNumber
	if pn ~= PLAYER_1 and pn ~= PLAYER_2 then return false end
	local top = SCREENMAN:GetTopScreen()
    if not top then return false end
    local name=top:GetName()
    local transitioning=top:IsTransitioning()
    local language=name=="ScreenSelectLanguage"
    local titleOutgoing=CardTitleOutgoing(top)
    local entryTransition=(transitioning or titleOutgoing or CARD_BUSY) and ((CARD_PRE_GAME_SCREENS and CARD_PRE_GAME_SCREENS[name]) or name=="ScreenSelectProfile")
    if not language and not entryTransition then return false end
    -- Only add the missing side of an existing session; never begin a new one here.
    if not titleOutgoing and not GAMESTATE:IsSideJoined(PLAYER_1) and not GAMESTATE:IsSideJoined(PLAYER_2) then return false end
	if CARD_LANGUAGE_CANCELLED then return false end
	local ok, joined = pcall(function()
		if GAMESTATE:IsSideJoined(pn) then return false end
		if GAMESTATE:GetCoinMode() == "CoinMode_Pay" then return DDRPayJoin(pn) end
		GAMESTATE:JoinPlayer(pn)
		return GAMESTATE:IsSideJoined(pn)
	end)
	if ok and joined then
        CardStartJoinSound(pn)
        Trace("[StartJoin] accepted screen="..name.." transitioning="..tostring(transitioning).." player="..tostring(pn))
        return true
	elseif not ok then CardTrace("言語選択の途中参加に失敗: " .. tostring(joined)) end
	return false
end

-- ============================================================
-- ゲストモード(ログイン画面の番号 0 = e-amusement pass を使わない)の判定と制限。→ docs/card-login.md
-- ゲスト = 参加しているのにプロファイルが読み込まれていない(IsPersistentProfile が false)。
-- 自動で効くもの(追加コード無し): スターが保存されない -> Extra に進めない / 段位・フレア等は保存関数が黙って false。
-- ここで配線するもの:
--   ① 段位認定を選べない(CanSelectDan。1 人でもゲストなら。VERSUS はもともと段位不可)
--   ② 選曲画面を「ジャンルから選ぶ」で始める(全員ゲストのとき。セッションの最初の 1 回だけ)
--   ③ ログアウト画面(ScreenDataSaveSummary)を出さない(全員ゲストのとき。プロファイルの人がいれば出す)
-- IMPORTANT: マシン記録(筐体内 N 位)はエンジンが書くので止められない(既知 R-7)。
-- ============================================================
GUEST_SORT_CATEGORY = "CatGenre"
GUEST_SORT_APPLIED  = false     -- ScreenSelectStyle in.lua がセッション開始で false に戻す

function IsGuestPlayer(pn)
	if not GAMESTATE:IsHumanPlayer(pn) then return false end
	local ok, persistent = pcall(function() return PROFILEMAN:IsPersistentProfile(pn) end)
	return ok and persistent == false
end

function AnyGuestPlayer()
	for _, pn in ipairs({ PLAYER_1, PLAYER_2 }) do
		if IsGuestPlayer(pn) then return true end
	end
	return false
end

function AllGuestPlayers()
	local n = 0
	for _, pn in ipairs({ PLAYER_1, PLAYER_2 }) do
		if GAMESTATE:IsHumanPlayer(pn) then
			n = n + 1
			if not IsGuestPlayer(pn) then return false end
		end
	end
	return n > 0
end

-- ログアウト画面か、それを飛ばした先(記録名と筐体の保存を行う ScreenDataSaveSummaryEnd)
-- 2026-09-27: 本家どおりゲストでも必ずログアウト画面を出す(ゲストの枠は e-amusement pass の案内)。
--   LOGOUT_SKIP_ALL_GUEST = true で従来(全員ゲストなら出さない)に戻る。
LOGOUT_SKIP_ALL_GUEST = false
function LogoutScreenName()
	if LOGOUT_SKIP_ALL_GUEST and AllGuestPlayers() then
		CardTrace("全員ゲストなのでログアウト画面を出しません")
		return "ScreenDataSaveSummaryEnd"
	end
	return "ScreenDataSaveSummary"
end

-- ============================================================
-- GUEST : ゲストのプレイ前オプションは記憶しない(2026-10-04 ユーザー指定)
-- ============================================================
-- ゲストは毎回「新規のプレイヤー」。同じセッションの中(1st -> 2nd STAGE)では引き継ぎ、
-- 次のセッションでは初期値から始める。
--   エンジンの行(速度・BOOST・回転・ステップゾーン・スクロール・CUT・フリーズ・同時踏み・LIFE4/RISKY)は
--   タイトルの GameState::Reset -> UnjoinPlayer -> ResetPlayerOptions で毎回初期化される(exe で確認)ので触らない。
--   テーマの行はここ(GUEST_OPT)に持ち、ファイル / 共通設定には書かない。
-- 初期値は旧 SYSTEM SETTING で決めていたゲスト用の値(フィルター = DARK は 04 Other.lua の GUEST_FILTER_DEFAULT)。
GUEST_OPTION_DEFAULTS = {
	Guidelines = "Center",    -- "Off" / "Border" / "Center"(旧 ON = CENTER)
	ArrowType  = "Normal",    -- ARROW_TYPES の name
	ArrowColor = "Rainbow",   -- OptionRowArrowColor の Choices
	Character  = "Random",
	Constant   = false,
	ConstantMs = 1000,
}
GUEST_OPTION_ENABLE = true    -- false で従来どおり(共通設定に書く)
GUEST_OPT = GUEST_OPT or {}

-- ゲストなら true と値(未設定なら初期値)。ゲストでなければ false。
function GuestOptGet(pn, key)
	if not GUEST_OPTION_ENABLE or not IsGuestPlayer(pn) then return false end
	local t = GUEST_OPT[pn]
	if t ~= nil and t[key] ~= nil then return true, t[key] end
	return true, GUEST_OPTION_DEFAULTS[key]
end

-- ゲストならセッションの置き場に書いて true。ゲストでなければ false(呼び出し側が従来どおり保存する)。
function GuestOptSet(pn, key, value)
	if not GUEST_OPTION_ENABLE or not IsGuestPlayer(pn) then return false end
	GUEST_OPT[pn] = GUEST_OPT[pn] or {}
	GUEST_OPT[pn][key] = value
	return true
end

-- GUID ごとのファイル(Speed-Appearance / ターゲットのパネル)。ゲストの GUID は同じ側でゲストが続く間
-- 変わらない(UnloadProfile は本物のプロファイルを読んでいた側しか初期化しない。exe で確認)ので、
-- セッションの始めに**既にあるファイルだけ**初期値で上書きする(無いファイルは作らない = ゴミを増やさない)。
local GUEST_GUID_FILES = {
	{ "Save/AppearancePlus/%s.txt",          "Visible"    },
	{ "Save/AppearancePlusShow/%s.txt",      "Show"       },
	{ "Save/AppearancePlusCoverPos/%s.txt",  "0"          },
	{ "Save/PaneControl/%s_PlayerSide.txt",  "ClosePanes" },
	{ "Save/PaneControl/%s_AnotherSide.txt", "ClosePanesA" },
	{ "Save/PaneControl/%s_TargetIndex.txt", "off"        },
}

local function ResetGuestGuidFiles(pn)
	local ok, guid = pcall(function() return PROFILEMAN:GetProfile(pn):GetGUID() end)
	if not ok or type(guid) ~= "string" or guid == "" then return 0 end
	local n = 0
	for _, e in ipairs(GUEST_GUID_FILES) do
		local path = string.format(e[1], guid)
		if FILEMAN:DoesFileExist("/" .. path) then
			local f = RageFileUtil.CreateRageFile()
			if f:Open(path, 2) then
				f:Write(e[2])
				f:Close()
				n = n + 1
			end
			f:destroy()
		end
	end
	return n
end

-- 全員共通の設定(Preferences / UserPrefs)で、ゲストだけのセッションで変えられたら戻すもの。
-- 表示タイミング(VisualDelaySeconds)と DanceStage(1 つの値を全員で使う)。
-- 控えはメモリと Save/UserPrefs/<テーマ>/GuestSharedOriginal.cfg(終了 / 落ちた回の後始末)。
local GUEST_SHARED_MARKER = "GuestSharedOriginal"
GUEST_SHARED_SAVED = nil   -- { visual = 数値, stage = 文字列 }

local function WriteSharedMarker(t)
	local s = ""
	if t then s = string.format("%.6f|%s", t.visual or 0, tostring(t.stage or "")) end
	pcall(function() WritePrefToFile(GUEST_SHARED_MARKER, s) end)
end

function GuestSharedRestore(where)
	local t = GUEST_SHARED_SAVED
	if t == nil then return end
	if t.visual ~= nil then pcall(function() PREFSMAN:SetPreference("VisualDelaySeconds", t.visual) end) end
	if t.stage ~= nil and t.stage ~= "" then pcall(function() WritePrefToFile("SelectDanceStage", t.stage) end) end
	CardTrace(string.format("ゲストのセッションの共通設定を戻しました(%s)VisualDelaySeconds=%s DanceStage=%s",
		tostring(where), tostring(t.visual), tostring(t.stage)))
	GUEST_SHARED_SAVED = nil
	WriteSharedMarker(nil)
end

local function GuestSharedBegin()
	local v, st = nil, nil
	pcall(function() v = tonumber(PREFSMAN:GetPreference("VisualDelaySeconds")) end)
	pcall(function() st = GetUserPref("SelectDanceStage") end)
	GUEST_SHARED_SAVED = { visual = v, stage = st }
	WriteSharedMarker(GUEST_SHARED_SAVED)
end

-- セッションの開始(ScreenSelectStyle in.lua の子の InitCommand。プロファイルは読み込み済み)。
function GuestSessionBegin(where)
	-- 前のゲストのセッションで変えられた共通設定を先に戻す
	GuestSharedRestore(where)
	GUEST_OPT = {}
	if not GUEST_OPTION_ENABLE then return end
	local guests = {}
	for _, pn in ipairs({ PLAYER_1, PLAYER_2 }) do
		-- ゲージのフレアは pn の席ごとのグローバルなので、前のセッションの人の選択を持ち越さない
		if (not GAMESTATE:IsHumanPlayer(pn) or IsGuestPlayer(pn)) and type(GAUGE_FLARE_SEL) == "table" then
			GAUGE_FLARE_SEL[pn] = nil
		end
		if IsGuestPlayer(pn) then
			guests[#guests + 1] = ToEnumShortString(pn) .. "(files=" .. ResetGuestGuidFiles(pn) .. ")"
		end
	end
	if type(GaugeSyncFlareMode) == "function" then pcall(GaugeSyncFlareMode) end
	if AllGuestPlayers() then GuestSharedBegin() end
	if #guests > 0 then
		CardTrace("ゲストのオプションを初期値から始めます " .. table.concat(guests, " ")
			.. (AllGuestPlayers() and " / 共通設定を控えました" or ""))
	end
end

-- プレイ中に終了 / 落ちた回の後始末(Scripts はテーマ読み込み時に 1 回評価される)
do
	local s = nil
	pcall(function() s = ReadPrefFromFile(GUEST_SHARED_MARKER) end)
	if s == nil then
		WriteSharedMarker(nil)
	elseif s ~= "" then
		local v, st = string.match(s, "^([^|]*)|(.*)$")
		if v then
			GUEST_SHARED_SAVED = { visual = tonumber(v), stage = st }
			GuestSharedRestore("テーマ読み込み")
		end
	end
end
