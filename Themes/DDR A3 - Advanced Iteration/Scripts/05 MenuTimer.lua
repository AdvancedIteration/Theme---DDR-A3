-- =============================================================
-- メニュータイマー(選曲 / コース / 段位で共通の部品)。2026-09-23
--
-- exe と実機ログで確定した事実(→ docs/menu-timer.md):
--   ・画面のタイマーは MenuTimer アクターで、ScreenWithMenuElements::Init が "Timer" という名前の
--     子として足している。**screen:GetChild("Timer") で取れ、GetSeconds / SetSeconds / start / stop が
--     Lua に公開されている**(docs/course-wheel.md の「残り秒数は読めない」は誤りだった)。
--   ・MenuTimer は 0 になると Stop してから **SM_MenuTimer を最前面の画面へ**投げる
--     (ScreenManager::PostMessageToTopScreen)。オプションや ↔ のポップアップが積まれていると
--     そちらへ届き、オプションだけが閉じて(SM_BeginFadingOut = 保存される)下の画面は 00 で止まる。
--   ・選曲画面(ScreenSelectMusic)は SM_MenuTimer を受けると MenuStart(プレイヤー無し)を呼び、
--     ホイール上なら曲を決めて難易度パネルへ、難易度パネルなら確定してプレイへ進む。
--     難易度パネルへ移るとき **残りが 10 秒未満なら TwoPartTimerSeconds に置き直す**
--     (MenuStart+0x1218。テーマ未定義だと _fallback の 30)。
--   ・コース / 段位(ScreenWithMenuElements)は SM_MenuTimer で MenuStart を呼ぶだけで
--     Screen::MenuStart は何もしない = 時間切れの処理は元からテーマの見張り。
--
-- この部品がすること:
--   MenuTimerSeconds / MenuTimerSet … タイマーの読み書き(画面を省略すると最前面)
--   MenuTimerOptionsBonus          … オプションを開くとき、残り MENUTIMER_BONUS_WINDOW 秒以内なら
--                                    1 訪問 1 回だけ +MENUTIMER_BONUS_SECONDS
--   MenuTimerAdjustForDiff         … 難易度パネルへ移るとき、残りが MENUTIMER_DIFF_THRESHOLD 未満なら
--                                    MENUTIMER_DIFF_SECONDS に(コース系。選曲画面はエンジンが同じことをする)
--   MenuTimerPostExpired           … ポップアップの下で 00 になったあと、SM_MenuTimer を画面へ投げ直す(選曲画面)
--   MenuTimerDiffSeconds           … metrics [ScreenSelectMusic] TwoPartTimerSeconds が読む
-- 消費側は type(関数) == "function" で存在を確かめてから呼ぶ(Scripts が古いときは従来どおり)。
-- =============================================================

MENUTIMER_ENABLE         = true   -- false で全部従来どおり(切り分けの第一手)
MENUTIMER_DIFF_SECONDS   = 20     -- 難易度パネルへ移るとき、残りが DIFF_THRESHOLD 未満ならこの秒数に
MENUTIMER_DIFF_THRESHOLD = 10     -- 選曲画面はエンジン固定の 10(exe で確定)。コース系はこの値を使う
MENUTIMER_BONUS_SECONDS  = 10     -- 残り BONUS_WINDOW 以内にオプションを開いたときの加算(1 訪問 1 回)
MENUTIMER_BONUS_WINDOW   = 10
MENUTIMER_REFIRE_DELAY   = 0.3    -- ポップアップが閉じてから SM_MenuTimer を投げ直すまでの待ち
MENUTIMER_CARRY_WINDOW   = 6.0    -- 選曲 ⇔ コース ⇔ 段位 を行き来したとき、この秒数以内に着いた画面へ残り秒数を引き継ぐ
MENUTIMER_TRACE          = true   -- [MenuTimer] のログ

-- 1 訪問(1 曲の選曲)の状態。各画面が InitCommand で MenuTimerBeginVisit を呼んで作り直す。
MENUTIMER_VISIT = { tag = nil, bonusUsed = false }

local function T(msg)
	if MENUTIMER_TRACE then Trace("[MenuTimer] " .. tostring(msg)) end
end

-- metrics [ScreenSelectMusic] TwoPartTimerSeconds が読む
function MenuTimerDiffSeconds()
	return MENUTIMER_DIFF_SECONDS
end

-- ポップアップ(この画面の上に積まれる画面)の名前か
function MenuTimerIsPopupName(name)
	if type(name) ~= "string" then return false end
	return name:sub(1, 19) == "ScreenPlayerOptions" or name == "ScreenSortList"
end

-- 画面のタイマー(MenuTimer アクター)。screen を省略すると最前面。
-- IMPORTANT: ポップアップ中は最前面が別の画面なので、下の画面を見るときは Screen を渡すこと。
function MenuTimerActor(screen)
	local ok, timer = pcall(function()
		local s = screen or SCREENMAN:GetTopScreen()
		if not s then return nil end
		return s:GetChild("Timer")
	end)
	if not ok or not timer then return nil end
	local ok2, has = pcall(function() return timer.GetSeconds ~= nil and timer.SetSeconds ~= nil end)
	if not ok2 or not has then return nil end
	return timer
end

-- 残り秒数。読めなければ nil。
function MenuTimerSeconds(screen)
	local timer = MenuTimerActor(screen)
	if not timer then return nil end
	local ok, v = pcall(function() return timer:GetSeconds() end)
	if ok and type(v) == "number" then return v end
	return nil
end

-- 残り秒数を置き直して数え始める。
-- IMPORTANT: 必ず整数に切り上げてから書く(2026-09-23 実機「開きなおすと赤くならない」の原因)。
--   MenuTimer::SetSeconds は Text1 / Text2 へ "On" を流し、テーマの Text*OnCommand は
--   stopeffect → 1 秒周期の queuecommand,"On" ループ = **毎秒 stopeffect が走る**。
--   一方エンジンが Warning<N>Command(diffuseshift = 赤)を流すのは「残り秒数が整数をまたいだ瞬間」。
--   小数(例 11.95)を書くと、赤が付く瞬間(整数をまたぐ)の 0.05 秒後に stopeffect が来て
--   赤がほとんど見えなくなる。整数を書けば起動時と同じ位相(またぐ瞬間 = stopeffect の直後)になる。
-- IMPORTANT: メニュータイマーの設定が OFF なら何もしない(2026-10-03 本番)。
--   OFF でもエンジンのタイマーは画面の子として存在し(表示されないだけ)、ここで start() すると
--   見えないまま数え始めて 5 秒前の警告音 → 時間切れの自動決定まで走った(スタイル切替の引き継ぎで発生)。
function MenuTimerEnabled()
	local ok, v = pcall(function() return PREFSMAN:GetPreference("MenuTimer") end)
	if ok and v == false then return false end
	return true
end

function MenuTimerSet(sec, screen, why)
	if not MenuTimerEnabled() then
		T(string.format("SetSeconds %.1f (%s) 見送り: メニュータイマーが OFF", sec, tostring(why)))
		return false
	end
	sec = math.ceil(sec)
	local timer = MenuTimerActor(screen)
	if not timer then
		T(string.format("SetSeconds %.1f (%s) 失敗: タイマーが取れない", sec, tostring(why)))
		return false
	end
	local ok, err = pcall(function() timer:SetSeconds(sec); timer:start() end)
	T(string.format("SetSeconds %.1f (%s) ok=%s %s", sec, tostring(why), tostring(ok), tostring(err or "")))
	return ok
end

-- 画面の入場ごとに呼ぶ(+10 の「1 訪問 1 回」を数え直す)
function MenuTimerBeginVisit(tag)
	MENUTIMER_VISIT = { tag = tag, bonusUsed = false }
	T("visit " .. tostring(tag))
end

-- オプションを開く直前に呼ぶ(ポップアップを積む前 = 最前面がまだその画面のうちに)。
-- 残りが BONUS_WINDOW 以内で、この訪問でまだ足していなければ +BONUS_SECONDS。
function MenuTimerOptionsBonus(where, screen)
	if not MENUTIMER_ENABLE then return false end
	local sec = MenuTimerSeconds(screen)
	if sec == nil then
		T("bonus: タイマーが読めない (" .. tostring(where) .. ")")
		return false
	end
	if sec <= 0 or sec > MENUTIMER_BONUS_WINDOW then
		T(string.format("bonus: 対象外 残り=%.1f (%s)", sec, tostring(where)))
		return false
	end
	if MENUTIMER_VISIT.bonusUsed then
		T(string.format("bonus: この訪問では足し済み 残り=%.1f (%s)", sec, tostring(where)))
		return false
	end
	MENUTIMER_VISIT.bonusUsed = true
	return MenuTimerSet(sec + MENUTIMER_BONUS_SECONDS, screen, "bonus " .. tostring(where))
end

-- 難易度パネルへ移った直後に呼ぶ(コース系)。残りが DIFF_THRESHOLD 未満なら DIFF_SECONDS に。
-- 選曲画面は呼ばない(エンジンが同じことを TwoPartTimerSeconds でやる)。
function MenuTimerAdjustForDiff(screen, where)
	if not MENUTIMER_ENABLE then return false end
	local sec = MenuTimerSeconds(screen)
	if sec == nil then return false end
	if sec >= MENUTIMER_DIFF_THRESHOLD then
		T(string.format("diff: 残り %.1f はそのまま (%s)", sec, tostring(where)))
		return false
	end
	return MenuTimerSet(MENUTIMER_DIFF_SECONDS, screen, "diff " .. tostring(where))
end

-- ---------------- 画面をまたぐ引き継ぎ(選曲 ⇔ コース ⇔ 段位) ----------------
-- 各画面の見張りが 0.1 秒ごとに MenuTimerRecord で「いまの残り秒数と +10 の使用済み」を控え、
-- 次の画面の見張りが OnCommand で MenuTimerCarryIn を呼ぶ。控えが MENUTIMER_CARRY_WINDOW 秒以内なら
-- 残り秒数を置き直し、+10 の使用済みも引き継ぐ(= 行き来しても 1 回だけ)。
-- プレイして戻ってきたときは控えが古い(曲の長さぶん経っている)ので引き継がない = 新しい訪問。
-- IMPORTANT: 遷移先を名指しで渡す作りにしない。経路が 7 つ以上あり(カテゴリボタン / ↔ ポップアップ /
--   コース ⇔ 段位の SetNewScreen / スタイル切替の作り直し)、1 つ漏らすと「その経路だけリセット」になる。
MENUTIMER_LAST = nil   -- { tag, sec, bonusUsed, t }

-- IMPORTANT: 画面が退場中(IsTransitioning)は控えない(2026-09-23 実機)。エンジンの StartTransitioningScreen は
--   MenuTimer::Stop を呼び、Stop は **残りを 0 に書き換える**(rva 0x3bf480: 1 秒以上残っていれば SetSeconds(0))。
--   そのまま控えると「00 だった」と誤認して引き継がず、行き先で 30 から数え直し = ↔ ポップアップ経由で延命できた。
function MenuTimerRecord(screen, tag)
	if not MENUTIMER_ENABLE then return end
	local transitioning = false
	pcall(function() transitioning = screen:IsTransitioning() end)
	if transitioning then return end
	local sec = MenuTimerSeconds(screen)
	if sec == nil then return end
	MENUTIMER_LAST = { tag = tag, sec = sec, bonusUsed = MENUTIMER_VISIT.bonusUsed, t = GetTimeSinceStart() }
end

-- 画面の OnCommand(MenuTimerBeginVisit の後)で呼ぶ。引き継いだら true。
function MenuTimerCarryIn(screen, tag)
	local L = MENUTIMER_LAST
	MENUTIMER_LAST = nil
	if not MENUTIMER_ENABLE or L == nil then return false end
	local age = GetTimeSinceStart() - (L.t or 0)
	if age > MENUTIMER_CARRY_WINDOW then
		T(string.format("carry: %s の控えは %.1f 秒前なので引き継がない (%s)", tostring(L.tag), age, tostring(tag)))
		return false
	end
	if L.sec <= 0 then
		T(string.format("carry: %s は 00 だったので引き継がない (%s)", tostring(L.tag), tostring(tag)))
		return false
	end
	MENUTIMER_VISIT.bonusUsed = L.bonusUsed and true or false
	T(string.format("carry: %s -> %s 残り=%.1f bonusUsed=%s", tostring(L.tag), tostring(tag), L.sec, tostring(MENUTIMER_VISIT.bonusUsed)))
	return MenuTimerSet(L.sec, screen, "carry " .. tostring(L.tag) .. " -> " .. tostring(tag))
end

-- ポップアップの下で 00 になったあと、その画面へ SM_MenuTimer を投げ直す(選曲画面)。
-- エンジンの通常の時間切れ処理(曲決定 → 難易度パネル / 確定 → プレイ)がそのまま走る。
function MenuTimerPostExpired(screen, where)
	if not MENUTIMER_ENABLE then return false end
	local ok, err = pcall(function() screen:PostScreenMessage("SM_MenuTimer", 0) end)
	T(string.format("SM_MenuTimer を投げ直す (%s) ok=%s %s", tostring(where), tostring(ok), tostring(err or "")))
	return ok
end

-- The native timer initially resolves its fixed font name. Select the current
-- model's font directly when its digit actors start, and on model changes.
local timerNumberFont
local timerDigitFonts = setmetatable({}, { __mode = "k" })
local pendingTimerDigits = setmetatable({}, { __mode = "k" })
function MenuTimerSetNumberModel(model)
	timerNumberFont = model == "White" and "BlueTimerNumbers" or "GoldTimerNumbers"
end

function MenuTimerNumberFont()
	if not timerNumberFont then
		MenuTimerSetNumberModel(Model() == "blue_" and "White" or "Gold")
	end
	return timerNumberFont
end

function MenuTimerHasVisualDigits(timer)
	local frame=timer and timer:GetChild("Frame")
	if not frame or type(frame.GetChild)~="function" then return false end
	local face=frame:GetChild("ClockFace") or frame
	return face:GetChild("Tens")~=nil and face:GetChild("Ones")~=nil
end

function MenuTimerApplyNumberFont(digit, host)
	local font = MenuTimerNumberFont()
	if type(digit.LoadFromFont) ~= "function" then
		digit:visible(false)
		local screen=SCREENMAN:GetTopScreen()
		local timer=MenuTimerActor(screen)
		-- The shared ClockFace already draws both digits, including their animation.
		-- A font proxy would put a second number on top of it.
		if MenuTimerHasVisualDigits(timer) then
			pendingTimerDigits[digit]=nil
			return
		end
		local child=timer and timer:GetChild(digit:GetName())
		if not host or not screen or not child or not (child==digit or tostring(child)==tostring(digit)) then
			pendingTimerDigits[digit]=true
			return
		end
		-- MenuTimer owns embedded native digits and does not delete added children.
		-- A Lua ActorFrame owns the mirror; native MenuTimer/Screen own embedded children.
		pendingTimerDigits[digit]=nil
		host.timerMirrors=host.timerMirrors or {}
		local mirrorKey=tostring(timer)..":"..digit:GetName()
		if host.timerMirrors[mirrorKey] then return end
		DDR_TIMER_DIGIT_PENDING,DDR_TIMER_OWNER_PENDING=digit,timer
		local ok,err=pcall(function() host:AddChildFromPath(THEME:GetPathB("", "_CompatTimerDigit")) end)
		DDR_TIMER_DIGIT_PENDING,DDR_TIMER_OWNER_PENDING=nil,nil
		if not ok then error(err) end
		host.timerMirrors[mirrorKey]=true
		digit:visible(false)
		timerDigitFonts[digit] = "compat-proxy"
		Trace("[EngineCompat] MenuTimer model-font proxy=" .. digit:GetName())
		return
	end
	if timerDigitFonts[digit] ~= font then
		digit:LoadFromFont(THEME:GetPathF("", font))
		timerDigitFonts[digit] = font
		Trace("[MenuTimer] number font=" .. font)
	end
end

function MenuTimerPumpFonts(host)
	local owner=MenuTimerActor()
	local visual=MenuTimerHasVisualDigits(owner)
	if host.timerOwner~=owner or (visual and not host.timerVisual) then
		host:RemoveAllChildren()
		host.timerMirrors={}
		host.timerOwner=owner
	end
	host.timerVisual=visual
	for digit in pairs(pendingTimerDigits) do
		local ok=pcall(MenuTimerApplyNumberFont,digit,host)
		if not ok then pendingTimerDigits[digit]=nil end
	end
end
