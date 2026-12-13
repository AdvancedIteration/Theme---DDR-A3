-- 所属エリアの文字幅の上限。**エリア名が長いと隣の項目や枠にはみ出す**ため
-- (2026-09-06 実機で "District of Columbia" がプロファイル名に重なった)。
-- maxwidth はアクター自身の単位(ズーム前)なので、画面上の幅は maxwidth x zoom になる。
-- IMPORTANT: max_dimension_use_zoom(true) を付けてはいけない。上限にズームが二重に掛かり
-- (実測: maxwidth 300 / zoom 0.5 で zoomedwidth が 129 ではなく 75)、実効上限が 1/4 になる(2026-09-06)。
-- 収まりが悪ければここだけ動かす。
local AREA_TEXT_MAXWIDTH_EN = 200   -- zoom 0.5 のとき 画面上 100 px(220 から両側 5px 詰めた)。ここを触って調整する
local AREA_TEXT_MAXWIDTH_JP = 172   -- zoomx 0.57 のとき 画面上 98 px。ここを触って調整する

-- 登録用のnative画面が重なっても、一覧・タイマー・決定は保持したLOGINを操作する。
local retainedLoginScreen
local function LoginScreen()
    local top = SCREENMAN:GetTopScreen()
    if top and top:GetName() == "ScreenSelectProfile" then return top end
    local c = _G.DDR_REGISTER
    if c and c.keepLogin and c.loginScreen == retainedLoginScreen and top
        and (top:GetName() == "ScreenDDRRegister" or top:GetName() == "ScreenDDRRegisterEntry") then
        return retainedLoginScreen
    end
    return nil
end

-- 幅と倍率は**文字列の中身**で決める(テーマの言語ではない)。日本語表示でも米国の州は英語名で
-- 出るため、言語で分けると英語の州名に _JP 側の狭い幅が当たっていた(2026-09-06 実機)。
local function ApplyAreaTextLayout(s, text)
    local wide = type(AreaTextIsWide) == "function" and AreaTextIsWide(text)
    if wide then
        s:maxwidth(AREA_TEXT_MAXWIDTH_JP):zoomx(0.57):zoomy(0.57)
    else
        s:maxwidth(AREA_TEXT_MAXWIDTH_EN):zoom(0.5)
    end
end

-- upper 枠の中に出す P1/P2 画像と BPL バナーの縦位置(枠の下端基準の Top フレーム内)。
-- upper 画像を 452x97 に差し替えたのに合わせて 10px 上げた(旧 -93)。
-- IMPORTANT: 2026-09-13 に upper ごと **10px 上げた**（旧 -103 / -48）。
--   上下させるときは **UPPER_ICON_Y と UPPER_FRAME_Y を同じ量だけ動かす**
--   （黒枠の中央にバナーが来る関係を保つため）。
local UPPER_ICON_Y = -117
-- upper 画像（452x97）の**下端**の y。valign(1) なのでここが基準になる。
-- IMPORTANT: 画像の黒枠は画像上端から y13..72（中心 42.5）。
--   **BPL バッジ（UPPER_ICON_Y）がその黒枠の中央に来る**ように
--   UPPER_FRAME_Y = UPPER_ICON_Y + 54.5 で決めている（2026-09-13 ユーザー指定）。
--   旧値は -29。**ログインとログアウトで必ず同じ値にすること。**
local UPPER_FRAME_Y = -62

-- BPL バナー両端のフェード幅(元画像の px)。ScreenEvaluation decorations と同じ 10。
-- BPL バナーの倍率。旧値 0.667 の **0.85 倍**（2026-09-13 ユーザー指定）。
local UPPER_BPL_ZOOM = 0.667 * 0.85
local UPPER_BPL_FADE_PX = 10

-- ============================================================
-- ゲストモード + e-amusement pass 画面([A])+ 通信中(2026-09-18。→ docs/card-login.md 末尾)
--
-- IMPORTANT: **インデックス 0 = ゲスト枠**(2026-09-18 ユーザー確定)。`MemoryCards=0` を続ける前提。
--   入場時は 0([A] 画面)から始まり、左右キーでプロファイル(1..N)と行き来する。
-- IMPORTANT: **`Finish()` は番号 0 を含むと必ず false を返す**(exe で確定。番号 0 はカードの状態が
--   Ready でなければ弾く)。ゲストを含むときは `LoginFinish()` が
--   DefaultLocalProfileIDPn を書いて `GAMESTATE:LoadProfiles()` → `StartTransitioningScreen`。
-- ============================================================
local GUEST_ENABLE        = true   -- false で従来(番号 1 から / ゲスト無し / 決定で即通信なし)
local LOGIN_CONFIRM_AGAIN = true   -- 通信 / 「使用しません」の後にもう一度決定で進む(本家「■でゲームを開始」)
local LOGIN_TRACE         = true   -- [Guest] / [Login] のログ

-- [A] 画面(カードリーダー一式)の位置・大きさは BGAnimations/_PassReader.lua(ログアウト画面と共用)。
-- 出現の時刻(画面に入ってから)。① 0.3 秒でフレームが出た後
local PASS_T_READER    = 0.3
-- 「使用しません」
local NOTUSED_BOX      = { w = 390, h = 430, y = -20, alpha = 0.85 }
local NOTUSED_TEXT_XY  = { -175, -215 }
local NOTUSED_ZOOM     = 1.0
local NOTUSED_COLOR    = color("#9C9C9C")
-- 通信中のウィンドウ(フレームのローカル)と、⑤ で出す情報のフェードイン
local CONNECT_XY       = { 0, 12 }
local INFO_FADE_SEC    = 0.3
-- GOLDEN LEAGUE のアナウンスは**付加情報のフェードインが終わってから 1 秒後**(2026-09-18 ユーザー指定)
local LEAGUE_AFTER_INFO = 1.0
-- タイトル等からカードで来たとき、画面に入ってから決定(通信中)を始めるまで(フレームの出現 0.3 秒を待つ)
local CARD_ARRIVE_DELAY = 0.4
local PENDING_CONSENT_HOLD = 0 -- 同意のフェードイン完了と同時に通信中を閉じる（追加保持なし）。
-- メニュータイマーの時間切れ(2026-09-24 ユーザー指定)。エンジンに任せると SM_MenuTimer -> Finish() が
--   失敗して「00」が繰り返される(exe で確定: ScreenSelectProfile::HandleScreenMessage は Finish を呼ぶだけ)。
--   そこで 0 になる直前にタイマーを pause し(エンジンは SM_MenuTimer を出さない)、こちらで処理する:
--   誰も決定していない -> Cancel()(_Screen cancel を鳴らしてタイトルへ)
--   誰かが決定済み     -> 未決定の側を「使用しません」にして Profile Start -> TIMEOUT_GUEST_HOLD 秒後に次の画面へ
local TIMEOUT_ENABLE     = true
local TIMEOUT_EPS        = 0.1    -- 残りがこの秒数以下になったら時間切れとみなす
local TIMEOUT_GUEST_HOLD = 1.0    -- 「使用しません」を見せてから次の画面へ進むまで
-- プレイヤーごとのタイマー(2026-09-24 ユーザー指定。本家準拠):
--   ① 誰も決定していない間は画面のタイマー(エンジン。cx+330 / TOP+30)
--   ② 1 人でも決定したら画面のタイマーは止めて隠し、参加者それぞれにタイマーを出す
--      (P2 は①と同じ位置 / P1 は自分のフレームの右上 = cx-98)。決定した人は 20 秒から。未決定の人は画面のタイマーの残りから
--   ③ 完了(done)した人のタイマーは隠す。1 人が完了してもう 1 人が残ったら、残った人は残り秒数に関わらず 20 秒に戻す
--   00 になったら: 決定済み -> 強制的に完了(アナウンスを閉じ Profile Start)/ 未決定 -> 「使用しません」
--   決定後は取消不可。登録の同意前など、未決定のまま戻った側の残秒は維持する。
local PT_ENABLE   = true
local PT_SECONDS  = 20      -- 決定したとき / 相手が完了して残ったときの秒数
-- true: 画面共通のタイマー(①)を使わず、最初から参加しているプレイサイドごとに自分のタイマーを出す
-- (2026-10-17 ユーザー指定。1 人プレイなら 1P 側だけ)。false で従来の ① -> ② の切り替えに戻る。
local PT_SPLIT_ALWAYS = true
-- 新規登録の作成画面・同意画面・待機の間も本人のタイマーは裏で減らし、戻ったら本人の残りから再開する
-- (2026-10-17 ユーザー指定 案A)。最低秒数の保証は無し(出入りで延ばせないように。同日 案1)。
-- 作成画面はこの残りを表示し、0 でログインの時間切れと同じ扱い(→ _DDRRegister.lua の LoginLeft)。
local PT_X        = 316     -- 画面中央からの横位置(P2 は +、P1 は -)。[ScreenSelectProfile] TimerOnCommand と同じ
-- P1 はフレームの右上(P2 のタイマーがフレームに対して居る位置を、P1 のフレームへ平行移動)。
-- フレームの中心は P1Frame / P2Frame の x(cx∓214)。
local PT_FRAME_X  = 214
local PT_Y        = 37      -- SCREEN_TOP から
local PT_BEEP     = 5       -- tick を鳴らし始める秒数([MenuTimer] WarningBeepStart と同じ)

-- プレイヤーごとの決定の状態(下の GOLDEN LEAGUE の節で使う)。nil = まだ決定していない。
-- 値があればゲスト/通信中/確認待ちも確定済み。Backや後からのパスで取消・差替えしない。
--   { id, mode = "open"|"result"|nil, shown, open, done, guest, connecting }
-- IMPORTANT: ファイルスコープの local なので `LeagueGateP1` の InitCommand で必ず {} に戻す。
--   UpdateInternal3 から参照するので**ここ(上)で宣言する**(下で宣言するとグローバル扱いになる)。
local Decided = {}
local RegistrationViewSuppressed -- defined after CardTarget; read-only presentation predicate
local PendingCardFor -- 保留列を受付順に仮割当して、各側のreaderを最初から抑制する表示専用の参照。
local LoginTimedOut = false   -- 時間切れの処理を始めたら以後の入力を受けない
local CardLoginExiting = false -- IsTransitioningだけでは入場/退出を区別できないため、退出開始を明示する。
-- VERSUS で先に全部済ませた(done)プレイヤーのフレームを、1 人プレイの退場と同じ動き(OffCommand)で先に消す
-- (2026-09-24 ユーザー指定)。音は変えない。消したフレームは UpdateInternal3 で触らない。
local FrameHidden = {}
-- プロファイルの付加情報(スター / 段位 / リーグ / データロード)を出してよいか。通信中の ⑤ で true。
local LoginInfoShown = {}
-- [A] 画面の表示状態(同じ状態で出し直さないため)と、出現アニメーションを 1 訪問 1 回にするため
local PassState = {}
local PassAnimated = {}
local CardJoining = {} -- synchronous join notification must not replay frame entrance

local function LoginTrace(msg) if LOGIN_TRACE then Trace("[Login] " .. msg) end end

-- 診断用: ログインの状態はこのファイルのlocalなので、常駐側の観測へ補足する。
local function CardLoginRouteTrace(stage, event, detail)
    if not CARD_ROUTE_TRACE or type(CardRouteTrace) ~= "function" then return end
    local states = { "loginTimedOut=" .. tostring(LoginTimedOut) }
    for _, pn in ipairs({ PLAYER_1, PLAYER_2 }) do
        local d = Decided[pn]
        states[#states+1] = tostring(pn) .. "Decision=" .. (d and ("guest:" .. tostring(d.guest == true)
            .. ",connecting:" .. tostring(d.connecting == true) .. ",shown:" .. tostring(d.shown == true)
            .. ",open:" .. tostring(d.open == true) .. ",done:" .. tostring(d.done == true)) or "none")
    end
    if detail then states[#states+1] = detail end
    CardRouteTrace(stage, event, table.concat(states, " "))
end

-- 付加情報のアクター(IsJoinFrame では常に 0)に足すコマンド
local function InfoCommands(tbl, Player, IsJoinFrame)
    tbl.LoginInfoShowMessageCommand = function(s, p)
        if IsJoinFrame or not p or p.Player ~= Player then return end
        s:stoptweening():linear(INFO_FADE_SEC):diffusealpha(1)
    end
    tbl.LoginInfoHideMessageCommand = function(s, p)
        if IsJoinFrame or not p or p.Player ~= Player then return end
        s:stoptweening():diffusealpha(0)
    end
    return tbl
end
-- 付加情報の OnCommand で目指す alpha
local function InfoAlpha(Player, IsJoinFrame)
    if IsJoinFrame then return 0 end
    if GUEST_ENABLE and not LoginInfoShown[Player] then return 0 end
    return 1
end

local ProfileInfoCache = {}
setmetatable(ProfileInfoCache, {__index =
function(table, ind)
    local out = {}
    local prof = PROFILEMAN:GetLocalProfileFromIndex(ind-1)
    if prof then
        out.DisplayName = prof:GetDisplayName()
        out.UserTable = prof:GetUserTable()
    else
        out.DisplayName = ""
        out.UserTable = {}
    end
    rawset(table, ind, out)
    return out
end
})

local function GetDanFileName(danStr)
    if not danStr or danStr == "" then return nil end
    local str = string.lower(tostring(danStr))
    local map = {
        ["1dan"] = "Dan01", ["dan01"] = "Dan01", ["01"] = "Dan01", ["1"] = "Dan01",
        ["2dan"] = "Dan02", ["dan02"] = "Dan02", ["02"] = "Dan02", ["2"] = "Dan02",
        ["3dan"] = "Dan03", ["dan03"] = "Dan03", ["03"] = "Dan03", ["3"] = "Dan03",
        ["4dan"] = "Dan04", ["dan04"] = "Dan04", ["04"] = "Dan04", ["4"] = "Dan04",
        ["5dan"] = "Dan05", ["dan05"] = "Dan05", ["05"] = "Dan05", ["5"] = "Dan05",
        ["6dan"] = "Dan06", ["dan06"] = "Dan06", ["06"] = "Dan06", ["6"] = "Dan06",
        ["7dan"] = "Dan07", ["dan07"] = "Dan07", ["07"] = "Dan07", ["7"] = "Dan07",
        ["8dan"] = "Dan08", ["dan08"] = "Dan08", ["08"] = "Dan08", ["8"] = "Dan08",
        ["9dan"] = "Dan09", ["dan09"] = "Dan09", ["09"] = "Dan09", ["9"] = "Dan09",
        ["10dan"] = "Dan10", ["dan10"] = "Dan10", ["10"] = "Dan10",
        ["kaiden"] = "Dan11", ["dan11"] = "Dan11", ["11"] = "Dan11"
    }
    return map[str]
end

local function GetDanLanguageDir()
    local lang = type(GetCurrentLanguage) == "function" and GetCurrentLanguage() or (type(Language) == "function" and Language() or "Japanese")
    if lang == "English" or lang == "en" then
        return "English"
    elseif lang == "Korean" or lang == "kor" then
        return "Korean"
    else
        return "Japanese"
    end
end

local function GetLeaguePrefix(leagueStr)
    if not leagueStr or leagueStr == "" then return nil end
    local str = string.lower(tostring(leagueStr))
    if str == "gold" or str == "gld" or str == "1" then
        return "gld_"
    elseif str == "silver" or str == "slv" or str == "2" then
        return "slv_"
    elseif str == "bronze" or str == "brn" or str == "3" then
        return "brn_"
    end
    return nil
end

function LoadCard(cColor,cColor2,Player,IsJoinFrame)
    local lastBpl = "0"   -- 最後に受け取った BPL(決定後に出すため)
    -- upper の PLAYER 1/2 画像 <-> BPL バッジ。決定前(LoginInfoShown が立つ前)は常に PLAYER。
    -- IMPORTANT: 2026-09-18 に playcommand("SetBPLImageMessage") で呼び直す形で出なかったので、直接呼ぶ関数にした。
    local function ApplyBPL(s, bpl, fade, why)
        local bplStr = bpl or ""
        local revealed = (not GUEST_ENABLE) or LoginInfoShown[Player]
        if not revealed then bplStr = "" end
        local hasCustom = false
        local imgPath = ""
        if bplStr ~= "" and bplStr ~= "0" then
            imgPath = THEME:GetPathG("","BPL/" .. bplStr .. ".png", true)
            if imgPath and imgPath ~= "" and FILEMAN and FILEMAN:DoesFileExist(imgPath) then
                s:Load(imgPath)
                s:y(UPPER_ICON_Y):zoom(UPPER_BPL_ZOOM)
                -- リザルト画面の BPL と同じ両端フェード(画像幅に対して 10px 相当)
                local w = s:GetWidth()
                if w and w > 0 then s:fadeleft(UPPER_BPL_FADE_PX / w):faderight(UPPER_BPL_FADE_PX / w) end
                hasCustom = true
            end
        end
        if not hasCustom then
            if Player == PLAYER_1 then
                s:Load(THEME:GetPathG("","ScreenSelectProfile/P1"))
            else
                s:Load(THEME:GetPathG("","ScreenSelectProfile/P2"))
            end
            s:y(UPPER_ICON_Y):zoom(1):fadeleft(0):faderight(0)
        end
        s:visible(true):stoptweening()
        if fade and hasCustom then
            s:diffusealpha(0):linear(INFO_FADE_SEC):diffusealpha(1)
        else
            s:diffusealpha(1)
        end
        if why ~= "Set" or revealed then
            LoginTrace(string.format("[LoginBPL] %s pn=%s join=%s bpl='%s' revealed=%s path='%s' custom=%s",
                tostring(why), tostring(Player), tostring(IsJoinFrame), tostring(bpl), tostring(revealed),
                tostring(imgPath), tostring(hasCustom)))
        end
    end
    local t = Def.ActorFrame {
        LoadActor( THEME:GetPathG("","ScreenSelectProfile/BG01") ) .. {
            InitCommand=function(s) s:shadowlength(0):zoomy(0) end,
            OnCommand=function(s) s:linear(0.3):zoomy(1) end,
            OffCommand=function(s)
                local slp if IsJoinFrame then slp = 0.1 else slp = 0.3 end
                s:sleep(slp):linear(0.1):zoomy(0)
            end,
        },
        LoadActor( THEME:GetPathG("","ScreenSelectProfile/BG02") ) .. {
            InitCommand=function(s) s:y(-10):zoomy(0) end,
            -- [A](reader)を出している間は BG02(内側の半透明の黒)を出さない(2026-09-20 ユーザー指定。
            --   旧: BG01 を消していたが撤回。BG01 は出す)
            LoginPassVisibleMessageCommand=function(s, p)
                if not IsJoinFrame or not p or p.Player ~= Player then return end
                s:visible(not p.show)
            end,
            OnCommand=function(s) s:linear(0.3):zoomy(1.1) end,
            OffCommand=function(s)
                local slp if IsJoinFrame then slp = 0.1 else slp = 0.3 end
                s:sleep(slp):linear(0.1):zoomy(0)
            end,
        },
        LoadActor( THEME:GetPathG("","ScreenSelectProfile/"..Language().."dataload") )..InfoCommands({
            InitCommand=function(s) s:diffusealpha(0):y(-165) end,
            OnCommand=function(s)
                local difu = InfoAlpha(Player, IsJoinFrame)
                s:sleep(0.7):linear(0.1):diffusealpha(difu):zoom(1.1):linear(0.1):zoom(1)
            end,
            OffCommand=function(s) s:diffusealpha(0) end,
        }, Player, IsJoinFrame),
        LoadActor(THEME:GetPathG("","_shared/stars"), Player)..InfoCommands({
            InitCommand=function(s) s:diffusealpha(0):zoom(0.75):y(-17) end,
            OnCommand=function(s)
                local difu = InfoAlpha(Player, IsJoinFrame)
                s:sleep(0.7):linear(0.1):diffusealpha(difu):zoom(1.1):linear(0.1):zoom(1)
            end,
            OffCommand=function(s) s:diffusealpha(0) end,
        }, Player, IsJoinFrame),
        LoadActor( THEME:GetPathG("","ScreenSelectProfile/"..Model().."profile") )..{
            InitCommand=function(s) s:diffusealpha(0):y(-76) end,
            OnCommand=function(s)
                local difu if IsJoinFrame then difu = 0 else difu = 1 end
                s:sleep(0.7):linear(0.1):diffusealpha(difu):zoom(1.1):linear(0.1):zoom(1)
            end,
            OffCommand=function(s) s:diffusealpha(0) end,
        },
        Def.BitmapText {
            Font = "_hgpgothice-italic 32px",
            InitCommand=function(s) s:diffusealpha(0):x(125) end,
            OnCommand=function(s)
                local difu if IsJoinFrame then difu = 0 else difu = 1 end
                ApplyAreaTextLayout(s, s:GetText())
                s:y(-86):sleep(0.7):linear(0.1):diffusealpha(difu)
            end,
            OffCommand=function(s) s:diffusealpha(0) end,
            SetRegionTextMessageCommand=function(s, params)
                if params and params.Player == Player then
                    if params.Text and params.Text ~= "" then
                        s:settext(params.Text)
                        ApplyAreaTextLayout(s, params.Text)
                        s:visible(true)
                    else
                        s:visible(false)
                    end
                end
            end,
        },
        LoadActor( THEME:GetPathG("","ScreenSelectProfile/"..Model()..Language().."dan") )..InfoCommands({
            InitCommand=function(s) s:diffusealpha(0):y(50) end,
            OnCommand=function(s)
                local difu = InfoAlpha(Player, IsJoinFrame)
                s:sleep(0.7):linear(0.1):diffusealpha(difu):zoom(1.1):linear(0.1):zoom(1)
            end,
            OffCommand=function(s) s:diffusealpha(0) end,
        }, Player, IsJoinFrame),
        -- Single Dan Sprite
        LoadActor(THEME:GetPathB("", "_DanBadge.lua"), InfoCommands({
            Name = "SingleDanSprite",
            InitCommand = function(s)
                s:diffusealpha(0):xy(-56, 60):visible(false)
            end,
            OnCommand = function(s)
                local difu = InfoAlpha(Player, IsJoinFrame)
                s:sleep(0.7):linear(0.1):diffusealpha(difu):zoom(1.1):linear(0.1):zoom(1)
            end,
            OffCommand = function(s)
                s:diffusealpha(0)
            end,
            SetProfileDataMessageCommand = function(s, params)
                if params and params.Player == Player then
                    if params.IsSelected then
                        local danFile = GetDanFileName(params.SingleDan)
                        local langDir = GetDanLanguageDir()
                        local path = ""
                        if danFile then
                            path = THEME:GetPathG("", "ScreenSelectProfile/Dan/" .. langDir .. "/" .. danFile, true)
                        end
                        if path ~= "" then
                            s:playcommand("SetDan", { Path = path, DanFile = danFile, Language = langDir }):zoom(1)
                        else
                            s:playcommand("SetDan", { Path = THEME:GetPathG("", "ScreenSelectProfile/icon_none") }):zoom(1)
                        end
                        s:visible(true):diffusealpha(InfoAlpha(Player, false))
                    else
                        s:visible(false)
                    end
                end
            end
        }, Player, IsJoinFrame)),
        -- Double Dan Sprite
        LoadActor(THEME:GetPathB("", "_DanBadge.lua"), InfoCommands({
            Name = "DoubleDanSprite",
            InitCommand = function(s)
                s:diffusealpha(0):xy(136, 60):visible(false)
            end,
            OnCommand = function(s)
                local difu = InfoAlpha(Player, IsJoinFrame)
                s:sleep(0.7):linear(0.1):diffusealpha(difu):zoom(1.1):linear(0.1):zoom(1)
            end,
            OffCommand = function(s)
                s:diffusealpha(0)
            end,
            SetProfileDataMessageCommand = function(s, params)
                if params and params.Player == Player then
                    if params.IsSelected then
                        local danFile = GetDanFileName(params.DoubleDan)
                        local langDir = GetDanLanguageDir()
                        local path = ""
                        if danFile then
                            path = THEME:GetPathG("", "ScreenSelectProfile/Dan/" .. langDir .. "/" .. danFile, true)
                        end
                        if path ~= "" then
                            s:playcommand("SetDan", { Path = path, DanFile = danFile, Language = langDir }):zoom(1)
                        else
                            s:playcommand("SetDan", { Path = THEME:GetPathG("", "ScreenSelectProfile/icon_none") }):zoom(1)
                        end
                        s:visible(true):diffusealpha(InfoAlpha(Player, false))
                    else
                        s:visible(false)
                    end
                end
            end
        }, Player, IsJoinFrame)),
        LoadActor( THEME:GetPathG("","ScreenSelectProfile/"..Model().."league") )..InfoCommands({
            InitCommand=function(s) s:diffusealpha(0):y(154) end,
            OnCommand=function(s)
                local difu = InfoAlpha(Player, IsJoinFrame)
                s:sleep(0.7):linear(0.1):diffusealpha(difu):zoom(1.1):linear(0.1):zoom(1)
            end,
            OffCommand=function(s) s:diffusealpha(0) end,
        }, Player, IsJoinFrame),
        -- League Icon
        Def.Sprite(InfoCommands({
            Name = "LeagueIcon",
            InitCommand = function(s)
                s:diffusealpha(0):y(154):visible(false)
            end,
            OnCommand = function(s)
                local difu = InfoAlpha(Player, IsJoinFrame)
                s:sleep(0.7):linear(0.1):diffusealpha(difu)
            end,
            OffCommand = function(s)
                s:diffusealpha(0)
            end,
            SetProfileDataMessageCommand = function(s, params)
                if params and params.Player == Player then
                    if params.IsSelected then
                        -- Commit image geometry now; the info fade may cancel pending tweens.
                        s:stoptweening()
                        local prefix = GetLeaguePrefix(params.League)
                        local path = ""
                        if prefix then
                            path = THEME:GetPathG("", "ScreenSelectProfile/" .. prefix .. "icon", true)
                        end
                        if path ~= "" then
                            s:Load(path):zoom(0.3):x(43)
                        else
                            s:Load(THEME:GetPathG("", "ScreenSelectProfile/icon_none")):zoom(1):x(98)
                        end
                        s:visible(true):diffusealpha(InfoAlpha(Player, false))
                    else
                        s:visible(false)
                    end
                end
            end
        }, Player, IsJoinFrame)),
        -- League Sort Banner
        Def.Sprite(InfoCommands({
            Name = "LeagueSort",
            InitCommand = function(s)
                s:diffusealpha(0):zoom(0.667):x(120):y(154):visible(false)
            end,
            OnCommand = function(s)
                local difu = InfoAlpha(Player, IsJoinFrame)
                s:sleep(0.7):linear(0.1):diffusealpha(difu)
            end,
            OffCommand = function(s)
                s:diffusealpha(0)
            end,
            SetProfileDataMessageCommand = function(s, params)
                if params and params.Player == Player then
                    if params.IsSelected then
                        local prefix = GetLeaguePrefix(params.League)
                        local path = ""
                        if prefix then
                            path = THEME:GetPathG("", "ScreenSelectProfile/" .. prefix .. "sort", true)
                        end
                        if path ~= "" then
                            s:Load(path)
                            s:visible(true):diffusealpha(InfoAlpha(Player, false))
                        else
                            s:visible(false)
                        end
                    else
                        s:visible(false)
                    end
                end
            end
        }, Player, IsJoinFrame)),
        Def.ActorFrame{
            Name="Topper",
            OnCommand=cmd(y,0;linear,0.3;y,-175;),
            OffCommand=function(s)
                if IsJoinFrame then
                    s:sleep(0.1):linear(0.1):y(0):sleep(0):diffusealpha(0)
                else
                    s:sleep(0.3):linear(0.1):y(0):sleep(0):diffusealpha(0)
                end
            end,
            LoadActor(THEME:GetPathG("","ScreenSelectProfile/"..Model().."upper"))..{
                -- upper 画像は 452x97。
                -- IMPORTANT: **縦に引き伸ばさない(zoomy は 1)**。2026-09-13 にユーザーが
                --   「縦に引き伸ばされてレイアウトが崩れている」と指摘して直した。
                --   旧値 1.36(= 132/97)は旧画像 452x60 時代の表示高さに合わせるためのもので、
                --   452x97 に差し替えた時点で**本来の比率を壊す値**になっていた。
                --   valign(1) + y(-29) なので下端の位置は変わらない。ログアウト画面も同じ値にすること。
                InitCommand=function(s) s:valign(1):y(UPPER_FRAME_Y):zoomx(1):zoomy(1) end,
            },
            Def.Sprite{
                InitCommand=function(s)
                    s:y(UPPER_ICON_Y):zoom(1):fadeleft(0):faderight(0)
                    if Player == PLAYER_1 then
                        s:Load(THEME:GetPathG("","ScreenSelectProfile/P1"))
                    else
                        s:Load(THEME:GetPathG("","ScreenSelectProfile/P2"))
                    end
                end,
                -- IMPORTANT: BPL バッジは**決定後、スター数等と一緒に**出す(2026-09-18 ユーザー指定)。
                --   それまでは PLAYER 1 / 2 の画像。最後に受け取った BPL を覚えておき、
                --   LoginInfoShow で差し替えてフェードイン、LoginInfoHide で PLAYER に戻す。
                LoginInfoShowMessageCommand=function(s, p)
                    if IsJoinFrame or not p or p.Player ~= Player then return end
                    ApplyBPL(s, lastBpl, true, "InfoShow")
                end,
                LoginInfoHideMessageCommand=function(s, p)
                    if IsJoinFrame or not p or p.Player ~= Player then return end
                    ApplyBPL(s, lastBpl, false, "InfoHide")
                end,
                SetBPLImageMessageCommand=function(s, params)
                    if params and params.Player == Player then
                        lastBpl = params.BPL and tostring(params.BPL) or ""
                        ApplyBPL(s, lastBpl, false, "Set")
                    end
                end,
            },
        },
        Def.ActorFrame{
            Name="Bottom",
            OnCommand=function(s) s:linear(0.3):y(224) end,
            OffCommand=function(s)
                if IsJoinFrame then
                    s:sleep(0.1):linear(0.1):y(0):sleep(0):diffusealpha(0)
                else
                    s:sleep(0.3):linear(0.1):y(0):sleep(0):diffusealpha(0)
                end
            end,
            LoadActor(THEME:GetPathG("","ScreenSelectProfile/"..Model().."bottom"))..{
                InitCommand=function(s) s:valign(0):y(-6) end,
            },
        },
    }

    return t
end

-- タイトルからの未登録カードは、受付情報の消費後も同意の描画完了まで通信中を維持。
local function PendingRegistrationConnecting(Player)
    local shown, active, awaitingConsent = false, false, false
    local clock, releaseAt = 0, nil
    return Def.ActorFrame {
        Name = "PendingRegistration",
        InitCommand = function(self)
            shown, active, awaitingConsent = false, false, false
            clock, releaseAt = 0, nil
            self:SetUpdateFunction(function(s, dt)
                if active then clock = clock + (dt or 0); s:playcommand("PendingSync") end
            end)
        end,
        OnCommand = function(self) active = true; self:playcommand("PendingSync") end,
        PendingSyncCommand = function(self)
            local pending
            if PendingCardFor then pending = PendingCardFor(Player) else pending = CARD_PENDING end
            local requested = pending ~= nil and pending.cardId ~= nil and not pending.index
                and RegistrationViewSuppressed and RegistrationViewSuppressed(Player) or false
            if requested then awaitingConsent = true end
            local ready = _G.DDR_REGISTER_CONSENT_SHOWN
            local context = _G.DDR_REGISTER
            local panels = _G.DDR_REGISTER_PANELS
            local stopped = not requested and (not RegistrationViewSuppressed(Player)
                or (panels and panels[Player] ~= nil)
                or (context and context.player == Player and context.phase ~= "opening" and context.phase ~= "consent" and context.phase ~= "item"))
            if stopped then awaitingConsent, releaseAt = false, nil
            elseif awaitingConsent and ready and ready[Player] then
                releaseAt = releaseAt or clock + PENDING_CONSENT_HOLD
                if clock >= releaseAt then awaitingConsent = false end
            end
            local visible = awaitingConsent
            if visible == shown then return end
            shown = visible
            local window = self:GetChild("Window")
            if window then window:playcommand(visible and "ConnectPlay" or "ConnectAbort") end
        end,
        DDRRegisterConsentPresentedMessageCommand = function(self, p)
            if not p or p.Player ~= Player or not awaitingConsent then return end
            releaseAt = releaseAt or clock + PENDING_CONSENT_HOLD
            self:playcommand("PendingSync")
        end,
        OffCommand = function(self)
            shown, active, awaitingConsent = false, false, false
            releaseAt = nil
            local window = self:GetChild("Window")
            if window then window:playcommand("ConnectAbort") end
        end,
        -- 時間制御はこの画面に残し、描画だけSystemLayer（_DDRRegister guard）で行う。
        Def.Actor {
            Name = "Window",
            ConnectPlayCommand = function(self)
                _G.DDR_REGISTER_PENDING_CONNECTING = _G.DDR_REGISTER_PENDING_CONNECTING or {}
                _G.DDR_REGISTER_PENDING_CONNECTING[Player] = {owner = self}
                MESSAGEMAN:Broadcast("DDRRegisterPendingLayerChanged")
            end,
            ConnectAbortCommand = function(self)
                local requests = _G.DDR_REGISTER_PENDING_CONNECTING
                if requests and requests[Player] and requests[Player].owner == self then
                    requests[Player] = nil
                    MESSAGEMAN:Broadcast("DDRRegisterPendingLayerChanged")
                end
            end,
        },
    }
end

-- The notice remains fully open for 2.5 seconds, then finishes closing.
local PASELI_NOTICE_DURATION = 0.175 + 2.5 + 0.1
local function PaseliNoticeRemaining(pn)
    local d = Decided[pn]
    return d and math.max(0, (d.paseliNoticeUntil or 0) - GetTimeSinceStart()) or 0
end

local function LoginPaseliNotice(Player)
    return LoadActor(THEME:GetPathB("", "_LoginPaseliNotice.lua"), Player)
end

local function LoginConnecting(Player)
    return LoadActor(THEME:GetPathB("", "_Connecting"), {
        x = SCREEN_CENTER_X + (Player == PLAYER_1 and -214 or 214) + CONNECT_XY[1] * 0.667,
        y = SCREEN_CENTER_Y + 9 + CONNECT_XY[2] * 0.667, zoom = 0.667, draworder = 300,
        onReveal = function()
            LoginInfoShown[Player] = true
            MESSAGEMAN:Broadcast("LoginInfoShow", { Player = Player })
            MESSAGEMAN:Broadcast("LoginInfoRevealed", { Player = Player })
        end,
        onVerify = function()
            local top=LoginScreen()
            local index=top and top:GetProfileIndex(Player) or 0
            if index>0 then DDRPayProfileSeen(Player,PROFILEMAN:GetLocalProfileIDFromIndex(index-1)) end
            MESSAGEMAN:Broadcast("ProfileStartSound",{Player=Player})
        end,
        onDone = function()
            -- _Connecting calls this after the Verified frame has completely closed.
            if GAMESTATE:GetCoinMode() == "CoinMode_Pay" and Decided[Player] and not Decided[Player].guest then
                Decided[Player].paseliNoticeUntil = GetTimeSinceStart() + PASELI_NOTICE_DURATION
                MESSAGEMAN:Broadcast("LoginPaseliNotice", { Player = Player })
            end
            MESSAGEMAN:Broadcast("LoginConnectDone", { Player = Player })
        end,
    })..{ Name = "Connecting" .. ToEnumShortString(Player) }
end

function LoadPlayerStuff(Player)
    local t = {}
    local pn = (Player == PLAYER_1) and 1 or 2

    t[#t+1] = Def.ActorFrame {
        Name = 'JoinFrame',
        LoadCard(Color('Outline'),color('0,0,0,0'),Player,true),

        LoadActor( THEME:GetPathG("","ScreenSelectProfile/"..Model().."press") ) .. {
            Name = 'Press',
            InitCommand=cmd(zoomy,0;diffuseshift;effectcolor1,Color('White');effectcolor2,color("#A5A6A5")),
            OnCommand=cmd(x,0;y,-15;sleep,0.5;linear,0.1;zoomx,1;zoomy,1),
            OffCommand=function(s) s:linear(0.1):zoomy(0):diffusealpha(0) end,
        },
    }

    t[#t+1] = Def.ActorFrame {
        Name = 'BigFrame',
        LoadCard(PlayerColor(),color('1,1,1,1'),Player,false),
    }
    t[#t+1] = Def.ActorFrame {
        Name = 'SmallFrame',
        InitCommand=cmd(y,5),
    }
    t[#t+1] = Def.ActorScroller{
        Name = 'Scroller',
        NumItemsToDraw=1,
        OnCommand=cmd(draworder,1000;y,5;SetFastCatchup,true;SetMask,0,29;SetSecondsPerItem,0.15),
        TransformFunction=function(self, offset, itemIndex, numItems)
            local focus = scale(math.abs(offset),0,2,1,0)
            self:visible(false)
            self:y(math.floor( offset*20 ))
        end,
    }

    t[#t+1] = Def.ActorFrame {
        Name = "EffectFrame",
    }

    -- ===== [A] e-amusement pass をかざしてください(番号 0 = ゲスト枠にカーソルがある間)=====
    -- 部品はログアウト画面と共用(BGAnimations/_PassReader.lua。2026-09-19)。PassShow { animate } / PassHide。
    t[#t+1] = LoadActor(THEME:GetPathB("", "_PassReader"), {
        pn = pn, waiting = true, readerDelay = PASS_T_READER, whiteLayout = true,
        suppressed = function() return RegistrationViewSuppressed and RegistrationViewSuppressed(Player) or false end,
    })..{ Name = "PassRead" }

    t[#t+1] = PendingRegistrationConnecting(Player)

    -- ===== ゲストで決定したとき:「e-amusement pass を使用しません。」(退場アニメーション無しで即座に)=====
    t[#t+1] = Def.ActorFrame {
        Name = "NotUsed",
        InitCommand = function(s) s:visible(false) end,
        -- 画面を出るときはゲスト枠のフレーム(JoinFrame = sleep 0.1)と同じ動きで閉じる(2026-09-18 ユーザー指摘)
        OffCommand = function(s) s:sleep(0.1):linear(0.1):zoomy(0) end,
        Def.Quad {
            InitCommand = function(s)
                s:zoomto(NOTUSED_BOX.w, NOTUSED_BOX.h):y(NOTUSED_BOX.y)
                    :diffuse(color("0,0,0,1")):diffusealpha(NOTUSED_BOX.alpha)
            end,
        },
        Def.BitmapText {
            Font = (type(Language) == "function" and Language() == "kor_") and "_lcyl korean mixed 20px" or "_helveticaneuelt w1g 75 bd 24px",
            InitCommand = function(s)
                s:halign(0):valign(0):xy(NOTUSED_TEXT_XY[1], NOTUSED_TEXT_XY[2]):zoom(NOTUSED_ZOOM)
                    :diffuse(NOTUSED_COLOR):wrapwidthpixels((NOTUSED_BOX.w - 40) / NOTUSED_ZOOM)
                local l = Language()
                s:settext((l == "jp_") and "e-amusement pass を使用しません。"
                    or (l == "kor_") and "e-amusement pass를\n사용하지 않습니다."
                    or "e-amusement pass\nnot used.")
            end,
        },
    }

    -- 下部の案内。通信中・案内の開き始めは空欄、案内の受付後は gameskip、それ以外は gamestart。
    -- IMPORTANT: SetUpdateFunction は ActorFrame のメソッド。Sprite に付けると
    -- "attempt to call a nil value" で切り替えが動かない(2026-10-28 に修正)。親で見張って子の画像を差し替える。
    t[#t+1] = Def.ActorFrame{
        Name = "FrameInstWord",
        InitCommand=function(self)
            self:xy(0,273):zoom(1)
            local last
            self:SetUpdateFunction(function(f)
                local a = f:GetChild("Word")
                if not a then return end
                local d = Decided[Player]
                local notice = d and d.mode
                -- 案内を閉じている間(0.1 秒)は gameskip のまま(空欄を挟むと途切れて見える。2026-10-28 ユーザー指摘)
                local registering = _G.DDR_REGISTER_SUSPEND and _G.DDR_REGISTER_SUSPEND[Player]
                local blocked = registering or d and (d.connecting or (notice and not d.closing and not d.shown)
                    or (notice and d.open and GetTimeSinceStart() < (d.readyAt or math.huge)))
                local state = blocked and 'blank'
                    or (notice and (d.open or d.closing) and 'gameskip' or 'gamestart')
                if state == last then return end
                last = state
                if state == 'blank' then a:visible(false)
                else
                    a:Load(THEME:GetPathG('', 'ScreenSelectProfile/' .. Model() .. Language() .. state))
                    a:visible(true)
                end
            end)
        end,
        OnCommand=cmd(diffusealpha,0;sleep,0.8;linear,0.3;diffusealpha,1),
        OffCommand=function(self)
            (cmd(stoptweening;linear,0.05;;diffusealpha,0))(self)
        end,
        LoadActor( THEME:GetPathG("","ScreenSelectProfile/"..Model()..Language().."gamestart") )..{
            Name = "Word",
        },
    }

    t[#t+1] = LoadFont("ProfileText 24px") .. {
        Name = 'SelectedProfileText',
        InitCommand=function(self)
            (cmd(uppercase,true;xy,-175,-83;halign,0;zoomy,0.7;diffusealpha,0;maxwidth,245))(self)
        end,
        OnCommand=cmd(sleep,0.7;linear,0.2;diffusealpha,1),
        OffCommand=function(self)
            self:diffusealpha(0)
        end,
    }

    t[#t+1] = LoadFont("ProfileText 24px") .. {
        Name = 'selectPlayerUID',
        InitCommand=cmd(uppercase,true;xy,-175,-54;halign,0;zoomx,1.25;zoomy,0.7;diffusealpha,0),
        OnCommand=function(s) s:sleep(0.7):linear(0.2):diffusealpha(1) end,
        OffCommand=function(self)
            self:diffusealpha(0)
        end,
    }

    return t
end

function UpdateInternal3(self, Player)
    if FrameHidden[Player] then return end
    local pn = (Player == PLAYER_1) and 1 or 2
    local frame = self:GetChild(string.format('P%uFrame', pn))
    if not frame then return end

    local scroller = frame:GetChild('Scroller')
    local seltext = frame:GetChild('SelectedProfileText')
    local joinframe = frame:GetChild('JoinFrame')
    local smallframe = frame:GetChild('SmallFrame')
    local bigframe = frame:GetChild('BigFrame')
    local selectPlayerUID = frame:GetChild('selectPlayerUID')
    local passread = frame:GetChild('PassRead')
    local notused = frame:GetChild('NotUsed')
    local press = joinframe and joinframe:GetChild('Press')
    local selPlayerUID

    -- [A] 画面の出し入れ。状態が変わったときだけ(毎回出し直すと出現アニメーションがやり直しになる)
    local function SetPass(want)
        if not passread then return end
        local cur = PassState[Player] or false
        if cur == want then return end
        PassState[Player] = want
        MESSAGEMAN:Broadcast("LoginPassVisible", { Player = Player, show = want })
        if want then
            local animate = not PassAnimated[Player]
            PassAnimated[Player] = true
            passread:playcommand('PassShow', { animate = animate })
        else
            passread:playcommand('PassHide')
        end
    end
    if press then press:visible(true) end
    local d = Decided[Player]
    if notused then notused:visible(d ~= nil and d.guest == true) end

    if GAMESTATE:IsHumanPlayer(Player) then
        frame:visible(true)
        local topScreenG = LoginScreen()
        local indG = topScreenG and topScreenG:GetProfileIndex(Player) or -1
        if GUEST_ENABLE and indG <= 0 then
            -- ゲスト枠(番号 0)。フレームだけ(JoinFrame から PRESS を抜いたもの)+ [A] 画面
            if indG < 0 then
                if topScreenG and topScreenG:SetProfileIndex(Player, 0) then
                    LoginTrace(string.format("pn=%s 番号 %d -> 0(ゲスト枠から開始)", tostring(Player), indG))
                end
            end
            MESSAGEMAN:Broadcast("SetBPLImage", { Player = Player, BPL = "0" })
            MESSAGEMAN:Broadcast("SetRegionText", { Player = Player, Text = "" })
            MESSAGEMAN:Broadcast("SetProfileData", { Player = Player, IsSelected = false, Star = 0, League = "", SingleDan = "", DoubleDan = "" })
            if joinframe then joinframe:visible(true) end
            if press then press:visible(false) end
            if bigframe then bigframe:visible(false) end
            if smallframe then smallframe:visible(false) end
            if scroller then scroller:visible(false) end
            if seltext then seltext:visible(false) end
            if selectPlayerUID then selectPlayerUID:visible(false) end
            SetPass(not (d and d.guest))
            return
        end
        SetPass(false)
        if MEMCARDMAN:GetCardState(Player) == 'MemoryCardState_none' then
            if joinframe then joinframe:visible(false) end
            if smallframe then smallframe:visible(true) end
            if bigframe then bigframe:visible(false) end
            if seltext then seltext:visible(true) end
            if scroller then scroller:visible(true) end
            if selectPlayerUID then selectPlayerUID:visible(true) end

            local topScreen = LoginScreen()
            local ind = topScreen and topScreen:GetProfileIndex(Player) or -1

            if ind > 0 then
                local profile = PROFILEMAN:GetLocalProfileFromIndex(ind-1)

                if bigframe then bigframe:visible(true) end
                if scroller then scroller:SetDestinationItem(ind-1) end
                if seltext and ProfileInfoCache[ind] then
                    seltext:settext(ProfileInfoCache[ind].DisplayName or "")
                end

                if profile and selectPlayerUID then
                    selPlayerUID = profile:GetGUID() or ""
                    selectPlayerUID:settext(string.upper(string.sub(selPlayerUID,1,4).."-"..string.sub(selPlayerUID,5,8)))
                end

                local profileID = PROFILEMAN:GetLocalProfileIDFromIndex(ind-1)
                
                local bplVal = "0"
                local areaID = 0
                local starVal = 0
                local leagueVal = ""
                local sDanVal = ""
                local dDanVal = ""

                if profileID and profileID ~= "" and type(LoadDDRProfileDataByProfileID) == "function" then
                    local pData = LoadDDRProfileDataByProfileID(profileID)
                    if pData then
                        if pData.BPL then bplVal = tostring(pData.BPL) end
                        -- エリアはキー文字列。tonumber すると nil になるので生のまま渡す
                        if pData.Area then areaID = pData.Area end
                        if pData.Star then starVal = tonumber(pData.Star) or 0 end
                        if pData.League then leagueVal = tostring(pData.League) end
                        if pData.SingleDan then sDanVal = tostring(pData.SingleDan) end
                        if pData.DoubleDan then dDanVal = tostring(pData.DoubleDan) end
                    end
                end

                MESSAGEMAN:Broadcast("SetBPLImage", { Player = Player, BPL = bplVal })

                local regionText = ""
                -- IMPORTANT: 狭い場所なので**略称**(GetAreaShortName)を使う。
                -- フルネーム(最長 "District of Columbia" = 20 文字)は maxwidth で潰すと
                -- 実機で判読不能だった(2026-09-06)。一覧と選択パネルはフルネームのまま。
                if type(GetAreaShortName) == "function" then
                    regionText = GetAreaShortName(areaID) or ""
                end
                MESSAGEMAN:Broadcast("SetRegionText", { Player = Player, Text = regionText })
                MESSAGEMAN:Broadcast("SetProfileData", {
                    Player = Player,
                    IsSelected = true,
                    Star = starVal,
                    League = leagueVal,
                    SingleDan = sDanVal,
                    DoubleDan = dDanVal
                })

            else
                MESSAGEMAN:Broadcast("SetBPLImage", { Player = Player, BPL = "0" })
                MESSAGEMAN:Broadcast("SetRegionText", { Player = Player, Text = "" })
                MESSAGEMAN:Broadcast("SetProfileData", { Player = Player, IsSelected = false, Star = 0, League = "", SingleDan = "", DoubleDan = "" })
                
                if topScreen and topScreen:SetProfileIndex(Player, 1) then
                    if bigframe then bigframe:visible(false) end
                    if scroller then scroller:SetDestinationItem(0) end
                    self:queuecommand('UpdateInternal2')
                else
                    if joinframe then joinframe:visible(false) end
                    if smallframe then smallframe:visible(false) end
                    if bigframe then bigframe:visible(false) end
                    if scroller then scroller:visible(false) end
                    if seltext then seltext:settext('No profile') end
                    if selectPlayerUID then selectPlayerUID:settext('------------') end
                end
            end
        else
            MESSAGEMAN:Broadcast("SetBPLImage", { Player = Player, BPL = "0" })
            MESSAGEMAN:Broadcast("SetRegionText", { Player = Player, Text = "" })
            MESSAGEMAN:Broadcast("SetProfileData", { Player = Player, IsSelected = false, Star = 0, League = "", SingleDan = "", DoubleDan = "" })
            
            if smallframe then smallframe:visible(false) end
            if scroller then scroller:visible(false) end
            if seltext then seltext:settext('CARD') end
            local topScreen = LoginScreen()
            if topScreen then topScreen:SetProfileIndex(Player, 0) end
        end
    else
        SetPass(false)
        -- 抜けたら次に参加したとき(PRESS ■ BUTTON から)出現アニメーションと音をやり直す
        PassAnimated[Player] = nil
        MESSAGEMAN:Broadcast("SetBPLImage", { Player = Player, BPL = "0" })
        MESSAGEMAN:Broadcast("SetRegionText", { Player = Player, Text = "" })
        MESSAGEMAN:Broadcast("SetProfileData", { Player = Player, IsSelected = false, Star = 0, League = "", SingleDan = "", DoubleDan = "" })

        if joinframe then joinframe:visible(true) end
        if scroller then scroller:visible(false) end
        if seltext then seltext:visible(false) end
        if selectPlayerUID then selectPlayerUID:visible(false) end
        if smallframe then smallframe:visible(false) end
        if bigframe then bigframe:visible(false) end
    end
end

local screen = Var("LoadingScreen")


-- ============================================================
-- GOLDEN LEAGUE のパネル(段階 4b)+ プレイヤー別の決定(2026-09-17)。→ docs/golden-league.md
--
-- IMPORTANT: **決定はプレイヤーごとに独立**(2026-09-17 ユーザー指定)。
--   元テーマ(`_fallback`)は「誰かが Start を押した瞬間に `Finish()`」で、画面ごと終わって
--   **両方のプロファイルが確定**していた。VERSUS で片方の決定がもう片方を巻き込むのはそれ。
--   ここでは決定したプレイヤーだけをロックし(カーソルは動かない)、そのプレイヤーの
--   パネルだけを出す。**`Finish()` は参加している全員が決定を終えたときだけ**呼ぶ。
--   決定後の Back は既存の一方向ログイン制御に従う。
--
-- 1 人の流れ(本家の流れ。2026-09-13 にユーザーが実機で確認):
--   ① プロファイルを決定 -> すぐに GOLDEN LEAGUE のアナウンス(`LEAGUE_PANEL_DELAY` 後に中央から展開)
--   ② 展開後1秒は入力を止め、決定キーまたはタイマー切れで閉じる。
--      結果発表なら閉じ終えてから次期の開催案内を出し、本人のタイマーへPT_SECONDSを加算する。
--   ③ **さらに決定で次の画面へ**(= 全員が ③ まで来たら Finish)
--   タイマーOFF時は決定待ち。タイマーON時は既存のプレイヤー別カウントを使用する。
-- 開催していない / ゲスト / Scripts が古い ときはパネルを出さず ① で決定完了とする。
--
-- IMPORTANT: パネルを出すかどうかは **決定した瞬間に判定する**。
-- IMPORTANT: **待ちの最中に来た決定キーは待ちを飛ばしてその場で出す**(パネルが出ないまま
--   先へ進まないように。2026-09-13 の実機ログ `表示できません ids=false`)。
local LEAGUE_PANEL_DELAY = 0.5   -- 決定からパネルが出るまで
-- 次期案内への遷移と入力制限を実機で確認するためのログ。
local LEAGUE_GATE_TRACE = true
local LEAGUE_MIN_DISPLAY = 1.0
local LEAGUE_OPEN_SECONDS = 0.15
-- プレイヤーごとの決定の状態。nil = まだ決定していない。
--   { id, mode = "open"|"result"|nil, shown, open, done }
--   mode nil = 出すパネルが無い(決定した時点で done)。
-- IMPORTANT: 宣言はファイル冒頭(UpdateInternal3 から参照するため)。

-- そのプレイヤーの「出せるパネル」を調べる。無ければ nil。
-- IMPORTANT: **ここで精算も走らせる**(段階 4c)。日数の期間が過ぎていれば、
--   「開催中」ではなく**結果発表**を出さなければならないため。
--   `LeagueSettleForProfileID` は期間が終わっていなければ何もしないので安全。
local function LeaguePanelCollectFor(pn)
    local topScreen = LoginScreen()
    if not topScreen then return nil end
    if type(LeaguePanelData) ~= "function" then return nil end
    local ind = topScreen:GetProfileIndex(pn)
    if not ind or ind <= 0 then return nil end
    local id = PROFILEMAN:GetLocalProfileIDFromIndex(ind - 1)
    if type(LeagueSettleForProfileID) == "function" then
        pcall(LeagueSettleForProfileID, id)
    end
    local mode
    if type(LeagueResultData) == "function" then
        local ok, r = pcall(LeagueResultData, id)
        if ok and type(r) == "table" then mode = "result" end
    end
    if not mode then
        local ok, d = pcall(LeaguePanelData, id)
        if ok and type(d) == "table" then mode = "open" end
    end
    if LEAGUE_GATE_TRACE then
        Trace(string.format("[LeagueGate] 集計 pn=%s ind=%s id=%s mode=%s",
            tostring(pn), tostring(ind), tostring(id), tostring(mode)))
    end
    local pages = {}
    if type(ContentNotices)=='table' then
        local ok, value = pcall(ContentNotices.Pages,id)
        if ok and type(value)=='table' then pages=value
        elseif not ok then Trace('[ContentNotice] collect failed: '..tostring(value)) end
    end
    if #pages>0 then return {id=id,mode='content',nextMode=mode,pages=pages,pageIndex=1} end
    if not mode then return nil end
    return { id = id, mode = mode }
end

local function AllDecided()
    if _G.DDR_REGISTER and _G.DDR_REGISTER.keepLogin then return false end
    for _, pn in ipairs({ PLAYER_1, PLAYER_2 }) do
        if GAMESTATE:IsHumanPlayer(pn) then
            if _G.DDR_REGISTER_SUSPEND and _G.DDR_REGISTER_SUSPEND[pn] then return false end
            if not (Decided[pn] and Decided[pn].done) or Decided[pn].closing then return false end
        end
    end
    return true
end

-- 全員の決定が済んだら次の画面へ。
-- IMPORTANT: **番号 0(ゲスト)を含むと `Finish()` は必ず false**(exe で確定)。そのときは
--   Finish がやっていることを Lua で代わりに行う: DefaultLocalProfileID を書いて LoadProfiles ->
--   StartTransitioningScreen。ゲストの ID は "" = プロファイルを読まない(IsPersistentProfile false)。
local function HideDoneFrames(root)
    if AllDecided() then return end   -- 全員済めば画面ごと退場するので従来どおり
    for _, pn in ipairs({ PLAYER_1, PLAYER_2 }) do
        local d = Decided[pn]
        if GAMESTATE:IsHumanPlayer(pn) and d and d.done and not d.closing and not FrameHidden[pn] then
            local frame = root and root:GetChild('P' .. ((pn == PLAYER_1) and 1 or 2) .. 'Frame')
            if frame then
                FrameHidden[pn] = true
                DDRSideSound.Play('Profile','Start',pn)
                frame:playcommand('Off')
                -- カード画面(_PassReader)は Off で消えない。消したフレームは UpdateInternal3 が触らないので、
                -- ゲスト枠のまま時間切れで完了した人のカード画面だけが残っていた(2026-10-17 実機)。ここで隠す。
                local pass = frame:GetChild('PassRead')
                if pass and PassState[pn] then
                    PassState[pn] = false
                    pass:playcommand('PassHide')
                end
                LoginTrace("pn=" .. tostring(pn) .. " 完了。相手待ちの間フレームを先に消します")
            end
        end
    end
end

local function LeaguePanelFinish()
    CardLoginRouteTrace("login-finish-attempt")
    if _G.DDR_REGISTER and _G.DDR_REGISTER.keepLogin then return end
    local waitingForClose=false
    for _,pn in ipairs({PLAYER_1,PLAYER_2}) do
        local d=Decided[pn]
        if GAMESTATE:IsHumanPlayer(pn) and d and d.closing then d.finishAfterClose=true waitingForClose=true end
    end
    if waitingForClose then return end
    local topScreen = LoginScreen()
    if not topScreen then return end
    CardLoginExiting = true
    if DDRAdditionalLogin.Active() then
        DDRAdditionalLogin.Finish(topScreen)
        Decided={}
        return
    end
    DDRAdditionalLogin.BeforeStyle()
    local guest = false
    for _, pn in ipairs({ PLAYER_1, PLAYER_2 }) do
        if GAMESTATE:IsHumanPlayer(pn) and topScreen:GetProfileIndex(pn) == 0 then guest = true end
    end
    if not guest then
        local ok = topScreen:Finish()
        LoginTrace("Finish() -> " .. tostring(ok))
        if ok then
            CardLoginRouteTrace("login-finish-native")
            Decided = {} return
        end
        -- 2026-09-24: 相手が番号 0(ゲスト枠)のまま離脱すると Finish が false を返し、画面が止まった(実機ログ)。
        --   エンジンは離脱した側の番号 0 を見て弾くらしい。下の Lua の経路(参加者だけを見る)で代わりに進める
        LoginTrace("Finish() が失敗したので Lua の経路で進めます")
    end
    local ok, err = pcall(function()
        for _, pn in ipairs({ PLAYER_1, PLAYER_2 }) do
            if GAMESTATE:IsHumanPlayer(pn) then
                local ind = topScreen:GetProfileIndex(pn)
                local id = (ind > 0) and PROFILEMAN:GetLocalProfileIDFromIndex(ind - 1) or ""
                PREFSMAN:SetPreference("DefaultLocalProfileID" .. ToEnumShortString(pn), id)
                LoginTrace(string.format("ゲストを含む決定 pn=%s 番号=%d id='%s'", tostring(pn), ind, tostring(id)))
            end
        end
        GAMESTATE:LoadProfiles(true)
        for _, pn in ipairs({ PLAYER_1, PLAYER_2 }) do
            if GAMESTATE:IsHumanPlayer(pn) then
                LoginTrace(string.format("LoadProfiles 後 pn=%s persistent=%s", tostring(pn),
                    tostring(PROFILEMAN:IsPersistentProfile(pn))))
            end
        end
    end)
    if not ok then Trace("[Login] ゲストの決定で例外: " .. tostring(err)) end
    Decided = {}
    CardLoginRouteTrace("login-finish-lua")
    topScreen:StartTransitioningScreen("SM_GoToNextScreen")
end

local function GateName(pn) return 'LeagueGate' .. ToEnumShortString(pn) end

-- プロファイルで決定: 通信中 -> 情報のフェードイン -> 確認しました。
--   パネル(GOLDEN LEAGUE)は通信が終わってから(LoginConnectDone)。Start とカードで共用。
local function BeginProfileConnect(root, pn)
    DDRPayProfileSeen(pn,nil)
    local topScreen = LoginScreen()
    local ind = topScreen and topScreen:GetProfileIndex(pn) or -1
    local d = LeaguePanelCollectFor(pn) or {}
    d.shown, d.open, d.done, d.connecting = false, false, false, true
    Decided[pn] = d
    local frame = root:GetChild('P' .. ((pn == PLAYER_1) and 1 or 2) .. 'Frame')
    local c = root:GetChild('Connecting' .. ToEnumShortString(pn))
    LoginTrace(string.format("pn=%s プロファイル %d で決定 -> 通信中 (部品=%s mode=%s)",
        tostring(pn), ind, tostring(c ~= nil), tostring(d.mode)))
    if c then
        c:playcommand('ConnectPlay')
    else
        d.connecting = false
        d.done = (d.mode == nil)
    end
end

-- カードをかざした(疑似カードのキー / タイトル等から持ち越したカード)。→ Scripts/07 Card.lua
-- 誰に当てるか: プロフィールの基本側 -> SYSTEMの基本側。希望側が使用中なら反対側。
-- 明示参加済みの人を離脱させたり、確定/登録中の人を差し替えたりしない。
--   そのプロファイルを相手が既に選んでいる / 決定済みなら受け付けない。
-- IMPORTANT: ここでは Finish しない。以降は Start で決定したときとまったく同じ流れ。
-- 未決定の参加者と未参加側を候補にする。手動のプロフィール選択/Start参加の側は移動しない。
-- 新規登録の画面・パネル・待機中の人(DDR_REGISTER_SUSPEND)には当てない(2026-10-18)。
local function CardTarget(excluded, profileId, readerSide)
    local susp = type(_G.DDR_REGISTER_SUSPEND) == "table" and _G.DDR_REGISTER_SUSPEND or {}
    if type(CardPreferredPlayer) == "function" then
        local preferred = CardPreferredPlayer(profileId, readerSide)
        local other = preferred == PLAYER_1 and PLAYER_2 or PLAYER_1
        for _, pn in ipairs({ preferred, other }) do
            if not Decided[pn] and not susp[pn] and not (excluded and excluded[pn]) then return pn end
        end
        return nil
    end
    -- Scripts未再読込時だけの互換経路。通常は上の共通設定を必ず使う。
    for _, pn in ipairs({ PLAYER_1, PLAYER_2 }) do
        if GAMESTATE:IsHumanPlayer(pn) and not Decided[pn] and not susp[pn] and not (excluded and excluded[pn]) then return pn end
    end
    for _, pn in ipairs({ PLAYER_1, PLAYER_2 }) do
        if not GAMESTATE:IsHumanPlayer(pn) and not Decided[pn] and not susp[pn] and not (excluded and excluded[pn]) then return pn end
    end
    return nil
end
PendingCardFor = function(pn)
    local entries = type(CardPendingEntries) == "function" and CardPendingEntries() or (CARD_PENDING and {CARD_PENDING} or {})
    local claimed = {}
    for _, pending in ipairs(entries) do
        local target = CardTarget(claimed, pending.profileId, pending.readerSide)
        if not target then return nil end
        claimed[target] = true
        if target == pn then return pending end
    end
    return nil
end
RegistrationViewSuppressed = function(pn)
    local suspended = _G.DDR_REGISTER_SUSPEND
    if suspended and suspended[pn] then return true end
    -- Before CardPending runs, suppress the destination side's reader on its very first PassShow.
    local pending = PendingCardFor(pn)
    return pending ~= nil and pending.cardId ~= nil
end
-- 未参加の側をカードで参加させる(音を出さない)。参加できたら true
local function CardJoin(topScreen, target)
    if GAMESTATE:IsHumanPlayer(target) then return true end
    -- IMPORTANT: SetProfileIndex(pn, -1) はエンジンの参加処理で**決定音が鳴る**ので、
    --   カードでは GAMESTATE:JoinPlayer で音を出さずに参加させる(失敗したときだけ従来の経路)。
    CardJoining[target] = true
    if GAMESTATE:GetCoinMode() == "CoinMode_Pay" then
        local joined = DDRPayJoin(target)
        CardJoining[target] = nil
        if not joined then return false end
        PassAnimated[target] = true
        return true
    end
    pcall(function() GAMESTATE:JoinPlayer(target) end)
    local okJoin = GAMESTATE:IsHumanPlayer(target)
    if not okJoin then
        local ok, value = pcall(function() return topScreen:SetProfileIndex(target, -1) end)
        okJoin = ok and value
    end
    CardJoining[target] = nil
    LoginTrace(string.format("カード: %s を参加させます ok=%s", tostring(target), tostring(okJoin)))
    if not GAMESTATE:IsHumanPlayer(target) then return false end
    -- 途中参加は reader の出現アニメーションを出さない(すぐプロファイルに切り替わるため)
    PassAnimated[target] = true
    return true
end
local function CardApply(root, index, fromPreGame, readerSide)
    CardLoginRouteTrace("login-apply", nil, "index=" .. tostring(index) .. " fromPreGame=" .. tostring(fromPreGame))
    local topScreen = LoginScreen()
    if not topScreen or not GUEST_ENABLE then return end
    if LoginTimedOut then return end
    local profileId = PROFILEMAN:GetLocalProfileIDFromIndex(index - 1)
    local target = CardTarget(nil, profileId, readerSide)
    CardLoginRouteTrace("login-target-profile", nil, "index=" .. tostring(index) .. " id=" .. tostring(profileId) .. " target=" .. tostring(target))
    if not target then
        LoginTrace("カード: 全員決定済み(または登録中)なので受け付けません")
        return
    end
    local other = (target == PLAYER_1) and PLAYER_2 or PLAYER_1
    if GAMESTATE:IsHumanPlayer(other) and topScreen:GetProfileIndex(other) == index then
        LoginTrace(string.format("カード: プロファイル %d は %s が使用中なので受け付けません", index, tostring(other)))
        return
    end
    if not fromPreGame then MESSAGEMAN:Broadcast("LoginCardTouched",{Player=target}) end
    if not CardJoin(topScreen, target) then return end
    local ok = topScreen:SetProfileIndex(target, index)
    LoginTrace(string.format("カード: %s -> プロファイル %d ok=%s", tostring(target), index, tostring(ok)))
    if not ok then return end
    UpdateInternal3(root, target)
    BeginProfileConnect(root, target)
end
-- 未登録のカード: 対象のプレイヤーをゲスト枠(番号 0)に合わせ、同意画面から新規登録を始める。
-- 作成されたプロフィールにカードを結び付けるのは登録側(→ BGAnimations/_DDRRegister.lua / Scripts/07 Card.lua)。
local function CardRegister(root, cardId, fromPreGame, readerSide)
    CardLoginRouteTrace("login-register", nil, "card=" .. tostring(cardId) .. " fromPreGame=" .. tostring(fromPreGame))
    local topScreen = LoginScreen()
    if not topScreen or not GUEST_ENABLE or LoginTimedOut then return end
    local start = _G.DDR_REGISTER_START_FROM_CARD
    if type(start) ~= "function" then
        LoginTrace("カード: 未登録 " .. tostring(cardId) .. " ですが新規登録の入口がありません")
        return
    end
    local target = CardTarget(nil, nil, readerSide)
    CardLoginRouteTrace("login-target-registration", nil, "card=" .. tostring(cardId) .. " target=" .. tostring(target))
    if not target then
        LoginTrace("カード: 未登録 " .. tostring(cardId) .. " / 全員決定済み(または登録中)なので受け付けません")
        return
    end
    if not fromPreGame then MESSAGEMAN:Broadcast("LoginCardTouched",{Player=target}) end
    if not CardJoin(topScreen, target) then return end
    if topScreen:GetProfileIndex(target) ~= 0 and not topScreen:SetProfileIndex(target, 0) then return end
    local ok = start(target, cardId)
    if ok then
        UpdateInternal3(root, target) -- 待機開始(suspend)後に描くためreaderを一瞬再表示しない。
    end
    LoginTrace(string.format("カード: 未登録 %s -> %s を新規登録へ ok=%s", tostring(cardId), tostring(target), tostring(ok)))
end

-- Each player's result -> next-season notice is serialized through one gate.
local function LoginLeagueGate(pn)
    return Def.Actor{
        Name = GateName(pn),
        InitCommand = function(self)
            if pn == PLAYER_1 then
                Decided, FrameHidden = {}, {}
                LoginTimedOut = false
                LoginInfoShown, PassState, PassAnimated = {}, {}, {}
                DDRAdditionalLogin.Seed(Decided,FrameHidden,LoginInfoShown,PassAnimated)
            end
        end,
        LeagueGateStartCommand = function(self, p)
            self:stoptweening():sleep(p and p.delay or LEAGUE_PANEL_DELAY):queuecommand('LeagueGateShow')
        end,
        LeagueGateShowCommand = function(self)
            local d = Decided[pn]
            if not d or not d.mode or d.shown or d.done or d.closing then return end
            self:stoptweening()
            if d.mode=='content' then
                local panel=self:GetParent():GetChild('ContentNotice'..ToEnumShortString(pn))
                if not panel then return end
                panel:playcommand('ContentShow',{page=d.pages[d.pageIndex],index=d.pageIndex,total=#d.pages})
                d.shown,d.open,d.closing=true,true,false
                d.readyAt=GetTimeSinceStart() -- no mandatory display interval
                if not d.contentTimerStarted then d.contentTimerStarted=true d.contentTimerReset=1 end
                MESSAGEMAN:Broadcast('LoginNotice',{Player=pn})
                Trace('[ContentNotice] show pn='..tostring(pn)..' page='..d.pageIndex..'/'..#d.pages)
                self:sleep(5):queuecommand('ContentAutoAdvance')
                return
            end
            local name = d.mode == 'result' and 'LeagueResult' or 'LeaguePanel'
            local panel = self:GetParent():GetChild(name .. ToEnumShortString(pn))
            if not panel then return end
            panel:playcommand('LeagueShow', {id = d.id})
            d.shown, d.open, d.closing = true, true, false
            d.readyAt = GetTimeSinceStart() + LEAGUE_OPEN_SECONDS + LEAGUE_MIN_DISPLAY
            Trace('[LeagueGate] show pn=' .. tostring(pn) .. ' mode=' .. tostring(d.mode) .. ' minimum=' .. LEAGUE_MIN_DISPLAY)
            MESSAGEMAN:Broadcast('LoginNotice',{Player=pn})
        end,
        ContentAutoAdvanceCommand=function(self)
            local d=Decided[pn]
            if d and d.mode=='content' and d.open then self:playcommand('LeagueGateClose') end
        end,
        LeagueGateCloseCommand = function(self)
            local d = Decided[pn]
            if not d or d.closing then return end
            self:stoptweening()
            local root = self:GetParent()
            d.open,d.closing=false,true
            DDRSideSound.Play('Profile','Start',pn)
            d.closeToken=(d.closeToken or 0)+1
            local token=d.closeToken
            local function closed()
                if Decided[pn]==d and d.closing and d.closeToken==token then self:queuecommand('LeagueGateClosed') end
            end
            if d.mode=='content' then
                local panel=root:GetChild('ContentNotice'..ToEnumShortString(pn))
                ContentNotices.Consume(d.id,d.pages[d.pageIndex])
                if panel then panel:playcommand('ContentClose',{onClosed=closed}) else closed() end
                return
            end
            -- 次に開く開催案内まで閉じると、残ったLeagueHideが再表示後に実行される。
            local name = d.mode == 'result' and 'LeagueResult' or 'LeaguePanel'
            local panel = root:GetChild(name .. ToEnumShortString(pn))
            if panel then panel:playcommand('LeagueClose',{onClosed=closed}) else closed() end
        end,
        LeagueGateClosedCommand = function(self)
            local d = Decided[pn]
            if not d or not d.closing then return end
            d.closing = false
            if d.done then
                local root=self:GetParent()
                HideDoneFrames(root)
                if d.finishAfterClose and AllDecided() then LoginTimedOut=true root:queuecommand('LoginTimeoutGo') end
                return
            end
            if d.mode=='content' then
                if d.done then return end
                d.pageIndex=d.pageIndex+1
                d.shown,d.open=false,false
                if d.pageIndex<=#d.pages then self:playcommand('LeagueGateShow')
                else
                    d.mode=d.nextMode
                    if d.mode then self:playcommand('LeagueGateShow') end
                end
                return
            end
            if d.done or d.mode ~= 'result' then return end
            local ok, nextData = false, nil
            if type(LeaguePanelData) == 'function' then ok, nextData = pcall(LeaguePanelData, d.id) end
            if not ok or type(nextData) ~= 'table' then
                Trace('[LeagueGate] next-season unavailable id=' .. tostring(d.id) .. ' ok=' .. tostring(ok))
                return
            end
            d.mode, d.shown, d.open = 'open', false, false
            d.noticeBonus = (d.noticeBonus or 0) + PT_SECONDS
            Trace('[LeagueGate] next-season pn=' .. tostring(pn) .. ' timerBonus=' .. PT_SECONDS)
            self:playcommand('LeagueGateShow')
        end,
    }
end

local t = Def.ActorFrame {
    StorageDevicesChangedMessageCommand=function(self, params)
        self:queuecommand('UpdateInternal2')
    end,

    CodeMessageCommand = function(self, params)
        if not params then return end
        if LoginTimedOut or CardLoginExiting then return end
        local topScreen = LoginScreen()
        if not topScreen then return end
        local pn = params.PlayerNumber
        if pn ~= PLAYER_1 and pn ~= PLAYER_2 then return end
        if DDRAdditionalLogin.IgnoreCode(pn) then return end
        if params.Name=='Back' and DDRAdditionalLogin.Active() and pn==DDRAdditionalLogin.Target() then
            LoginTimedOut,CardLoginExiting=true,true
            DDRAdditionalLogin.Cancel(topScreen,pn)
            return
        end
        local returnRight = _G.DDR_REGISTER_RETURN_RIGHT
        if pn and returnRight and returnRight[pn]
            and (params.Name == 'Down' or params.Name == 'Down2') then
            Trace("[DDRRegister] right return navigation code consumed player=" .. tostring(pn))
            return
        end
        -- 新規登録(→ _DDRRegister.lua): 登録画面から戻った直後の本人と、名前・エリアのパネル中の人のキーは無視する。
        --   同意の決定キーが作り直したこの画面にも「決定」として届き、裏でログインまで進んでいた(2026-10-17 実機)。
        --   パネル側の完了処理からの決定(params.ddrRegister)だけ通す。
        if pn and not params.ddrRegister and (_G.DDR_REGISTER_RETURNING == pn
            or (type(_G.DDR_REGISTER_SUSPEND) == "table" and _G.DDR_REGISTER_SUSPEND[pn])) then
            Trace("[DDRRegister] login code ignored: " .. tostring(params.Name) .. " player=" .. tostring(pn))
            return
        end
        -- 共通常駐受付がある場合、決定は実キーのFirstPressから一度だけ配送する。
        -- SystemLayerが消費した後にも本体Codeが届く実機経路があるため、そちらは再実行しない。
        -- 登録完了/登録取消後の新しい確認は、それぞれの既存の明示通知を通す。
        if (params.Name == 'Start' or params.Name == 'Center') and not params.loginInput
            and not params.ddrRegister and not params.freshGuestConfirm
            and _G.DDR_REGISTER_GUARD and type(_G.DDR_REGISTER_ENTRY_INPUT) == "function" then
            CardLoginRouteTrace("login-native-start-ignored", nil, "player=" .. tostring(pn))
            return
        end
        local gate = pn and self:GetChild(GateName(pn)) or nil
        local notice = pn and Decided[pn]
        if (params.Name == 'Start' or params.Name == 'Center') and PaseliNoticeRemaining(pn) > 0 then return end
        if (params.Name == 'Start' or params.Name == 'Center') and notice and notice.mode
            and (notice.closing or (notice.open and GetTimeSinceStart() < (notice.readyAt or math.huge))) then
            return -- no sound or state change during the mandatory display interval
        end

        if params.Name == 'Start' or params.Name == 'Center' then
            -- 登録取消の決定が復帰後にCodeとして再通知されても、確認画面を閉じない。
            if Decided[pn] and Decided[pn].freshGuestConfirm and not params.freshGuestConfirm then
                Trace("[DDRRegister] stale guest confirmation ignored player=" .. tostring(pn))
                return
            end
            if LEAGUE_GATE_TRACE then
                Trace(string.format("[LeagueGate] 決定キー pn=%s human=%s decided=%s",
                    tostring(pn), tostring(GAMESTATE:IsHumanPlayer(pn)), tostring(Decided[pn] ~= nil)))
            end
            -- SetProfileIndex(-1) emits an unpanned engine start sound.
            -- Join silently, then play exactly one cue on the incoming side.
            if not GAMESTATE:IsHumanPlayer(pn) then
                local joined
                if GAMESTATE:GetCoinMode() == 'CoinMode_Pay' then joined = DDRPayJoin(pn)
                else
                    local ok = pcall(function() GAMESTATE:JoinPlayer(pn) end)
                    joined = ok and GAMESTATE:IsHumanPlayer(pn)
                end
                if joined then
                    CardStartJoinSound(pn)
                    Trace('[StartJoin] login joined without native start sound player=' .. tostring(pn))
                end
                return
            end
            -- IMPORTANT: プロファイルで決定した瞬間は Profile Start ではなく Login epass を鳴らす
            --   (2026-09-19 ユーザー指定。Profile Start は「確認しました。」と同時)。
            --   ゲストで決定(「使用しません」)は従来どおり Profile Start。
            local profileDecide = GUEST_ENABLE and GAMESTATE:IsHumanPlayer(pn) and not Decided[pn]
                and topScreen:GetProfileIndex(pn) > 0
            if profileDecide then
                local other = pn == PLAYER_1 and PLAYER_2 or PLAYER_1
                if Decided[other] and GAMESTATE:IsHumanPlayer(other)
                    and topScreen:GetProfileIndex(other) == topScreen:GetProfileIndex(pn) then
                    LoginTrace("手動選択: 相手がログイン済みのプロフィールなので決定を拒否 player=" .. tostring(pn))
                    SCREENMAN:PlayInvalidSound()
                    return
                end
            end
            -- 2026-09-23(ユーザー指定): 準備完了で相手を待っている間(done)と通信中は、決定キーを押しても音を出さない。
            --   VERSUS で片方が読み込み中 / 選択中のとき、先に済ませた側が押すたびに Profile Start が鳴っていた
            local standby = GAMESTATE:IsHumanPlayer(pn) and Decided[pn] ~= nil
                and (Decided[pn].done or Decided[pn].connecting)
            if standby then
                -- 音なし
            elseif profileDecide then
                MESSAGEMAN:Broadcast("StartButton", { Player=pn, noProfileSound = true, noStartSound = params.ddrRegisterDecisionSound == true })
                -- 新規登録の完了はカードを再度かざした操作ではない。最初のカード受付時だけ鳴らす。
                if not params.ddrRegister then MESSAGEMAN:Broadcast("LoginCardTouched",{Player=pn}) end
            else
                MESSAGEMAN:Broadcast("StartButton",{Player=pn})
            end
            local d = Decided[pn]
            local frame = self:GetChild('P' .. ((pn == PLAYER_1) and 1 or 2) .. 'Frame')
            if not d then
                local ind = topScreen:GetProfileIndex(pn)
                if GUEST_ENABLE and ind == 0 then
                    -- ① ゲストで決定: [A] を即座に消して「使用しません」
                    d = { guest = true, shown = false, open = false, done = not LOGIN_CONFIRM_AGAIN }
                    d.freshGuestConfirm = params.ddrRegister == true and LOGIN_CONFIRM_AGAIN
                    Decided[pn] = d
                    LoginTrace("pn=" .. tostring(pn) .. " ゲストで決定")
                    self:queuecommand('UpdateInternal2')
                elseif GUEST_ENABLE then
                    BeginProfileConnect(self, pn)
                else
                    -- 従来: パネルがあれば待ちを始め、無ければその場で決定完了
                    d = LeaguePanelCollectFor(pn) or {}
                    d.shown, d.open, d.done = false, false, (d.mode == nil)
                    Decided[pn] = d
                    if d.mode and gate then gate:playcommand("LeagueGateStart") end
                end
            elseif d.done then
                -- 決定済み。相手待ち(下の AllDecided で進む)
            elseif d.connecting then
                return                                                -- 通信中は受け付けない
            elseif d.mode and not d.shown then
                if gate then gate:playcommand("LeagueGateShow") end   -- 待ちを飛ばして今すぐ出す
            elseif d.mode and d.open then
                if gate then gate:playcommand("LeagueGateClose") end  -- ② アナウンスを閉じる
            else
                Trace("[DDRRegister] login confirmation completed player=" .. tostring(pn)
                    .. " guest=" .. tostring(d.guest) .. " code=" .. tostring(params.Name)
                    .. " registration=" .. tostring(params.ddrRegister))
                d.done = true                                         -- ③ 次の画面へ(全員が済めば)
            end
            HideDoneFrames(self)
            if AllDecided() then LeaguePanelFinish() end
            return
        end

        -- 決定済みのプレイヤーはカーソルを動かさない
        if Decided[pn] and (params.Name == 'Up' or params.Name == 'Up2' or params.Name == 'DownLeft'
            or params.Name == 'Down' or params.Name == 'Down2' or params.Name == 'DownRight') then
            return
        end
        if params.Name == 'Up' or params.Name == 'Up2' or params.Name == 'DownLeft' then
            if GAMESTATE:IsHumanPlayer(pn) then
                local ind = topScreen:GetProfileIndex(pn)
                if ind > (GUEST_ENABLE and 0 or 1) then
                    if topScreen:SetProfileIndex(pn, ind - 1 ) then
                        MESSAGEMAN:Broadcast("DirectionButton",{Player=pn})
                        self:queuecommand('UpdateInternal2')
                    end
                end
            end
        end
        if params.Name == 'Down' or params.Name == 'Down2' or params.Name == 'DownRight' then
            if GAMESTATE:IsHumanPlayer(pn) then
                local ind = topScreen:GetProfileIndex(pn)
                if ind >= (GUEST_ENABLE and 0 or 1) then
                    if topScreen:SetProfileIndex(pn, ind + 1 ) then
                        MESSAGEMAN:Broadcast("DirectionButton",{Player=pn})
                        self:queuecommand('UpdateInternal2')
                    end
                end
            end
        end
        if params.Name == 'Back' then
            -- 最初の決定から一方向。表示の確認(done)は取消の境界にしない。
            -- やり直しは全員のログインを終え、プレイスタイル選択からタイトルへ戻る。
            if Decided[pn] then
                CardLoginRouteTrace("login-back-locked", nil, "player=" .. tostring(pn))
                return
            end
            if GAMESTATE:GetNumPlayersEnabled() == 0 then
                CardLoginExiting = true
                topScreen:Cancel()
            elseif GAMESTATE:IsHumanPlayer(pn) then
                MESSAGEMAN:Broadcast("BackButton",{Player=pn})
                topScreen:SetProfileIndex(pn, -2)
            end
        end
    end,


    -- メニュータイマーの時間切れ(LoginTimerWatch から)
    LoginTimeoutCommand = function(self)
        local noticeLeft = math.max(PaseliNoticeRemaining(PLAYER_1), PaseliNoticeRemaining(PLAYER_2))
        if noticeLeft > 0 then self:sleep(noticeLeft + 0.01):queuecommand('LoginTimeout'); return end
        local topScreen = LoginScreen()
        if not topScreen then return end
        if DDRAdditionalLogin.Active() then
            LoginTimedOut,CardLoginExiting=true,true
            DDRAdditionalLogin.Timeout(topScreen)
            return
        end
        local anyDecided, undecided = false, {}
        local closingPlayers={}
        for _,side in ipairs({PLAYER_1,PLAYER_2})do
            if GAMESTATE:IsHumanPlayer(side) and not FrameHidden[side] then closingPlayers[#closingPlayers+1]=side end
        end
        for _, pn in ipairs({ PLAYER_1, PLAYER_2 }) do
            if GAMESTATE:IsHumanPlayer(pn) then
                if Decided[pn] then anyDecided = true else undecided[#undecided + 1] = pn end
            end
        end
        if not anyDecided then
            local visible={}
            for _,side in ipairs({PLAYER_1,PLAYER_2})do if not FrameHidden[side] then visible[#visible+1]=side end end
            DDRSideSound.cancelSides={Players=visible}
            LoginTrace("時間切れ: 誰も決定していないのでタイトルへ戻ります")
            topScreen:Cancel()   -- 遷移の Screen cancel が _Screen cancel を鳴らす
            return
        end
        for _, pn in ipairs(undecided) do
            local ok = topScreen:SetProfileIndex(pn, 0)
            Decided[pn] = { guest = true, shown = false, open = false, done = true }
            LoginTrace(string.format("時間切れ: pn=%s を「使用しません」に ok=%s", tostring(pn), tostring(ok)))
        end
        for _, pn in ipairs({ PLAYER_1, PLAYER_2 }) do
            local d = Decided[pn]
            if d and GAMESTATE:IsHumanPlayer(pn) then
                d.done = true
                local gate = self:GetChild(GateName(pn))
                -- パネルを閉じ、待ち中のパネルも出さない(GateClose が積んだ待ちを捨てる)
                if d.mode and gate then gate:playcommand("LeagueGateClose") end
            end
        end
        self:queuecommand('UpdateInternal2')
        -- 時間切れで次へ進むときは必ず Profile Start(GOLDEN LEAGUE のアナウンスが開いたまま等も。2026-09-24 ユーザー指定)
        MESSAGEMAN:Broadcast("ProfileStartSound",{Players=closingPlayers})
        self:sleep(#undecided > 0 and TIMEOUT_GUEST_HOLD or 0):queuecommand('LoginTimeoutGo')
    end,
    LoginTimeoutGoCommand = function(self)
        LoginTrace("時間切れ: 次の画面へ")
        LeaguePanelFinish()
    end,

    PlayerJoinedMessageCommand=function(self, params)
        self:queuecommand('UpdateInternal2')
    end,

    -- 付加情報のフェードインが始まった。終わって LEAGUE_AFTER_INFO 秒後にパネル(あれば)
    LoginInfoRevealedMessageCommand=function(self, params)
        local pn = params and params.Player
        local d = pn and Decided[pn]
        if not d or not d.mode then return end
        -- PAY notices are scheduled after verification, before any league/content panel.
        if GAMESTATE:GetCoinMode() == "CoinMode_Pay" and not d.guest then return end
        local gate = self:GetChild(GateName(pn))
        if gate then gate:playcommand("LeagueGateStart", { delay = INFO_FADE_SEC + LEAGUE_AFTER_INFO }) end
    end,

    -- 通信中の ⑦ が終わった。パネルがあれば出す。無ければもう一度の決定を待つ
    LoginConnectDoneMessageCommand=function(self, params)
        local pn = params and params.Player
        local d = pn and Decided[pn]
        if not d or not d.connecting then return end
        d.connecting = false
        LoginTrace("pn=" .. tostring(pn) .. " 通信完了 mode=" .. tostring(d.mode))
        if d.mode then
            if PaseliNoticeRemaining(pn) > 0 then
                local gate = self:GetChild(GateName(pn))
                if gate then gate:playcommand("LeagueGateStart", { delay = PaseliNoticeRemaining(pn) }) end
            end -- Non-PAY panels were already scheduled by LoginInfoRevealed.
        elseif not LOGIN_CONFIRM_AGAIN then
            d.done = true
            HideDoneFrames(self)
            if AllDecided() then LeaguePanelFinish() end
        end
    end,

    PlayerUnjoinedMessageCommand=function(self, params)
        self:queuecommand('UpdateInternal2')
        -- 2026-09-24: 相手が離脱して、残った全員が完了済みなら先へ進む(進まずに画面に取り残されていた)
        local anyHuman = false
        for _, pn in ipairs({ PLAYER_1, PLAYER_2 }) do
            if GAMESTATE:IsHumanPlayer(pn) then anyHuman = true end
        end
        if anyHuman and not LoginTimedOut and AllDecided() then
            LoginTrace("離脱: 残った全員が完了済みなので次の画面へ")
            LoginTimedOut = true
            LeaguePanelFinish()
        end
    end,

    OnCommand=function(self, params)
        if type(ContentNotices)=='table' then
            local ok,err=pcall(ContentNotices.Scan)
            if not ok then Trace('[ContentNotice] scan failed: '..tostring(err)) end
        end
        -- 新規登録の画面から戻ったときは、カード読み取りの案内を出現アニメーション無しで出す(→ _DDRRegister.lua)。
        if _G.DDR_REGISTER_RETURNING then PassAnimated[PLAYER_1], PassAnimated[PLAYER_2] = true, true end
        self:SortByDrawOrder()
        DDRAdditionalLogin.Attach(LoginScreen(),self)
        self:queuecommand('UpdateInternal2')
    end,

    UpdateInternal2Command=function(self)
        UpdateInternal3(self, PLAYER_1)
        UpdateInternal3(self, PLAYER_2)
    end,

    children = {
        LoginPaseliNotice(PLAYER_1),
        LoginPaseliNotice(PLAYER_2),
        LoginConnecting(PLAYER_1),
        LoginConnecting(PLAYER_2),
        Def.ActorFrame {
            Name = 'P1Frame',
            InitCommand=cmd(x,SCREEN_CENTER_X-214;y,SCREEN_CENTER_Y+9;zoom,0.667),
            OffCommand=function(self)
                if not GAMESTATE:IsHumanPlayer(PLAYER_1) and not FrameHidden[PLAYER_1] and self:GetVisible() then
                    self:sleep(0.1):queuecommand('UnusedSideCloseSound')
                end
            end,
            UnusedSideCloseSoundCommand=function() DDRSideSound.Play('Profile','Start',PLAYER_1) end,
            PlayerJoinedMessageCommand=function(self,param)
                if param and param.Player == PLAYER_1 then
                    if CardJoining[PLAYER_1] then
                        self:stoptweening():zoom(0.667)
                        Trace("[DDRRegister] card join frame settled player=" .. tostring(PLAYER_1))
                        return
                    end
                    (cmd(zoomx,0.667;zoomy,0.15;linear,0.175;zoomy,0.667;))(self)
                end
            end,
            children = LoadPlayerStuff(PLAYER_1),
        },
        Def.ActorFrame {
            Name = 'P2Frame',
            InitCommand=cmd(x,SCREEN_CENTER_X+214;y,SCREEN_CENTER_Y+9;zoom,0.667),
            OffCommand=function(self)
                if not GAMESTATE:IsHumanPlayer(PLAYER_2) and not FrameHidden[PLAYER_2] and self:GetVisible() then
                    self:sleep(0.1):queuecommand('UnusedSideCloseSound')
                end
            end,
            UnusedSideCloseSoundCommand=function() DDRSideSound.Play('Profile','Start',PLAYER_2) end,
            PlayerJoinedMessageCommand=function(self,param)
                if param and param.Player == PLAYER_2 then
                    if CardJoining[PLAYER_2] then
                        self:stoptweening():zoom(0.667)
                        Trace("[DDRRegister] card join frame settled player=" .. tostring(PLAYER_2))
                        return
                    end
                    (cmd(zoomx,0.667;zoomy,0.15;linear,0.175;zoomy,0.667;))(self)
                end
            end,
            children = LoadPlayerStuff(PLAYER_2),
        },
        Def.Actor{
            StartButtonMessageCommand=function(s, p)
                if not (p and p.noStartSound) then DDRSideSound.Play("Common","start",p) end
            end,
        },
        Def.Actor{
            StartButtonMessageCommand=function(s, p)
                if p and p.noProfileSound then return end
                DDRSideSound.Play("Profile","Start",p)
            end,
            ProfileStartSoundMessageCommand=function(s,p) DDRSideSound.Play("Profile","Start",p) end,
        },
        Def.Actor{
            BackButtonMessageCommand=function(s,p) DDRSideSound.Play("Common","cancel",p) end,
        },
        Def.Actor{
            DirectionButtonMessageCommand=function(s,p) DDRSideSound.Play("Profile","Move",p) end,
        },
        -- P1/P2 の画像(reader)の出現音。2P の途中参加 / 取り消して再参加でも鳴る
        Def.Actor{
            PassReaderSoundMessageCommand=function(s,p) DDRSideSound.Play("","Profile Load",p) end,
        },
        -- GOLDEN LEAGUE のアナウンスを出したとき(2026-09-18 ユーザー指定。ログアウトのアドバンスボーダー突破も同じ音)
        Def.Actor {

            LoginNoticeMessageCommand = function(s,p) DDRSideSound.Play("Login","notice",p) end,
        },
        -- カードをかざしたとき / プロファイルで決定したとき(2026-09-19)に Broadcast("LoginCardTouched",{Player=pn})
        Def.Actor {

            LoginCardTouchedMessageCommand = function(s,p) DDRSideSound.Play("Login","epass",p) end,
        },
        -- カードの受け口(ログイン画面)+ タイトル等から持ち越したカード。→ Scripts/07 Card.lua
        -- IMPORTANT: 入場 3 秒は lockinput で入力コールバックが呼ばれない(exe で確定)。持ち越しは入力を使わないので影響なし。
        Def.ActorFrame {
            Name = 'CardReceiver',
            OnCommand = function(self)
                local root = self:GetParent()
                CardLoginExiting = false
                if self.cardScreen and self.cardInput then
                    pcall(function() self.cardScreen:RemoveInputCallback(self.cardInput) end)
                end
                if _G.DDR_LOGIN_COVERED_CARD_INPUT == self.coveredCardInput then _G.DDR_LOGIN_COVERED_CARD_INPUT = nil end
                self.cardScreen, self.cardInput, self.coveredCardInput = nil, nil, nil
                if type(CardIndexFromEvent) == "function" then
                    local bound = LoginScreen()
                    local function receive(event)
                        if LoginScreen() ~= bound then return false end
                        CardLoginRouteTrace("login-input", event)
                        if CardLoginExiting or LoginTimedOut then
                            -- 退出後はlookup/参加/音を行わず、有効なパスキーだけ下の画面へ流さない。
                            if type(CardIDFromEvent) == "function" and CardIDFromEvent(event) then
                                CardLoginRouteTrace("login-card-exit-ignored", event)
                                return true
                            end
                            return false
                        end
                        if type(CardFromEvent) == "function" then
                            local card = CardFromEvent(event)
                            if not card then return false end
                            -- 入場直後に既存保留がある場合は先着順を維持する（既存.4秒の消費を延長しない）。
                            if CARD_PENDING and type(CardQueuePending) == "function" then
                                CardQueuePending(card, "ScreenSelectProfile")
                                return true
                            end
                            if card.index then CardApply(root, card.index, false, card.readerSide)
                            else CardRegister(root, card.cardId, false, card.readerSide) end
                            return true
                        end
                        local idx = CardIndexFromEvent(event)
                        if not idx then return false end
                        CardApply(root, idx, false)
                        return true
                    end
                    local ok, err = pcall(function()
                        bound:AddInputCallback(receive)
                    end)
                    if ok then
                        self.cardScreen, self.cardInput = bound, receive
                        self.coveredCardInput = function(event)
                            local current = SCREENMAN:GetTopScreen()
                            if not current or LoginScreen() ~= bound then return false end
                            local name = current:GetName()
                            if current ~= bound and name ~= "ScreenDDRRegister" and name ~= "ScreenDDRRegisterEntry" then return false end
                            return receive(event)
                        end
                        _G.DDR_LOGIN_COVERED_CARD_INPUT = self.coveredCardInput
                    end
                    LoginTrace("カードの受け口 ok=" .. tostring(ok) .. (ok and "" or (" " .. tostring(err))))
                end
                if CARD_PENDING then self:sleep(CARD_ARRIVE_DELAY):queuecommand('CardPending') end
            end,
            OffCommand = function(self)
                if self.cardScreen and self.cardInput then
                    pcall(function() self.cardScreen:RemoveInputCallback(self.cardInput) end)
                end
                if _G.DDR_LOGIN_COVERED_CARD_INPUT == self.coveredCardInput then _G.DDR_LOGIN_COVERED_CARD_INPUT = nil end
                self.cardScreen, self.cardInput, self.coveredCardInput = nil, nil, nil
            end,
            CardPendingCommand = function(self)
                CardLoginRouteTrace("login-pending-drain")
                local p
                if type(CardPopPending) == "function" then p = CardPopPending()
                else p, CARD_PENDING = CARD_PENDING, nil end
                if p and p.missing then
                    LoginTrace("タイトル等から持ち越したプロフィールが見つからないので破棄")
                elseif p and p.index then
                    LoginTrace("タイトル等から持ち越したカード プロファイル " .. tostring(p.index))
                    CardApply(self:GetParent(), p.index, true, p.readerSide)
                elseif p and p.cardId then
                    LoginTrace("タイトル等から持ち越した未登録のカード " .. tostring(p.cardId))
                    CardRegister(self:GetParent(), p.cardId, true, p.readerSide)
                end
                if CARD_PENDING then self:queuecommand('CardPending') end
            end,
        },


        -- ===== メニュータイマーの時間切れ(2026-09-24)=====
        -- IMPORTANT: 「残りが自然に減って EPS 以下になった」ときだけ動く。決定で遷移が始まると
        --   エンジンの MenuTimer::Stop が残りを 0 に書き換える(1 秒以上残っていれば)ので、
        --   その飛びを時間切れと取り違えないよう、前のフレームとの差が小さいことも見る。
        Def.ActorFrame {
            Name = 'LoginTimerWatch',
            InitCommand = function(self)
                local last = nil
                self:SetUpdateFunction(function(s)
                    if not TIMEOUT_ENABLE or LoginTimedOut then return end
                    local top = LoginScreen()
                    if not top or top:GetName() ~= "ScreenSelectProfile" then return end
                    local timer = top:GetChild("Timer")
                    if not timer then return end
                    local ok, sec = pcall(function() return timer:GetSeconds() end)
                    if not ok or type(sec) ~= "number" then return end
                    local prev = last
                    last = sec
                    if sec > TIMEOUT_EPS or not prev or prev <= TIMEOUT_EPS or (prev - sec) > 0.5 then return end
                    local trans = false
                    pcall(function() trans = top:IsTransitioning() end)
                    if trans then return end
                    pcall(function() timer:pause() end)
                    LoginTimedOut = true
                    s:GetParent():playcommand('LoginTimeout')
                end)
            end,
        },


        -- ===== プレイヤーごとのタイマー(2026-09-24)=====
        -- 表示は共通の MenuTimerVisual。各プレイヤーの残り時間を個別に渡す。
        Def.ActorFrame {
            Name = 'PlayerTimers',
            InitCommand = function(self)
                local mode = false
                local st = {}
                -- 新規登録の画面(→ _DDRRegister.lua)が、登録中の本人のログインの残り秒数を読む口。
                -- 裏で減らしている間だけ値を返す(それ以外は nil = 登録側の既定の秒数を使う)。
                _G.DDR_LOGIN_TIMER_LEFT = function(pn)
                    local t = st[pn]
                    if mode and t and t.susp and t.resume and PREFSMAN:GetPreference("MenuTimer") then return t.sec end
                    return nil
                end
                local function Timer() local top = LoginScreen(); return top and top:GetChild("Timer") end
                local function Actor(pn) return self:GetParent():GetChild('PT' .. ToEnumShortString(pn)) end
                local function Show(pn, sec)
                    local a = Actor(pn)
                    st[pn].sec, st[pn].shown, st[pn].shownInt = sec, true, nil
                    if a then a:stoptweening():zoom(1):diffusealpha(1) end
                end
                local function Hide(pn)
                    local a = Actor(pn)
                    if st[pn] then st[pn].shown = false end
                    if a then a:stoptweening():linear(0.25):zoom(0.9):diffusealpha(0) end
                end
                local function Draw(pn)
                    local a = Actor(pn); local t = st[pn]
                    local v = math.min(99, math.ceil(math.max(0, t.sec)))
                    if a then MenuTimerSetVisualTime(a, t.sec) end
                    if v == t.shownInt then return end
                    local first = (t.shownInt == nil)
                    t.shownInt = v
                    if not first and v >= 1 and v <= PT_BEEP then
                        local tick = self:GetChild('PTTick')
                        DDRSideSound.Play('MenuTimer','tick',pn)
                    end
                end
                local function Expire(pn)
                    local noticeLeft = PaseliNoticeRemaining(pn)
                    if noticeLeft > 0 then st[pn].sec = noticeLeft + 0.1; return end
                    Trace("[DDRRegister] player timer expired player=" .. tostring(pn)
                        .. " seconds=" .. tostring(st[pn] and st[pn].sec)
                        .. " decided=" .. tostring(Decided[pn] ~= nil))
                    local root = self:GetParent()
                    local top = LoginScreen()
                    if DDRAdditionalLogin.Active() and pn==DDRAdditionalLogin.Target() then
                        LoginTimedOut,CardLoginExiting=true,true
                        DDRAdditionalLogin.Timeout(top,pn)
                        return
                    end
                    local d = Decided[pn]
                    if d and d.mode and (d.open or d.closing) then
                        local gate = root:GetChild(GateName(pn))
                        if gate and not d.closing then
                            if GetTimeSinceStart() < (d.readyAt or 0) then
                                st[pn].sec = d.readyAt - GetTimeSinceStart()
                            else
                                if d.mode ~= 'result' then d.done = true end
                                if d.done then d.finishAfterClose=true end
                                gate:playcommand('LeagueGateClose')
                                Trace('[LeagueGate] timeout pn=' .. tostring(pn) .. ' mode=' .. tostring(d.mode))
                                if d.done then Hide(pn); HideDoneFrames(root) end
                                if AllDecided() then LoginTimedOut = true; root:queuecommand('LoginTimeoutGo') end
                            end
                        end
                        return
                    end
                    Hide(pn)
                    if d then
                        d.done = true
                        local gate = root:GetChild(GateName(pn))
                        if d.mode and gate then
                            d.finishAfterClose = true
                            gate:playcommand("LeagueGateClose")
                        end
                        LoginTrace("タイマー: pn=" .. tostring(pn) .. " 00 -> 強制的に完了")
                    else
                        local other = false
                        for _, q in ipairs({ PLAYER_1, PLAYER_2 }) do
                            if q ~= pn and GAMESTATE:IsHumanPlayer(q) and (Decided[q]
                                or (_G.DDR_REGISTER_SUSPEND and _G.DDR_REGISTER_SUSPEND[q])) then other = true end
                        end
                        if not other then
                            LoginTrace("タイマー: 誰も決定していないのでタイトルへ戻ります")
                            LoginTimedOut = true
                            top:Cancel()
                            return
                        end
                        local ok = top:SetProfileIndex(pn, 0)
                        -- 手動でゲストを選んだときと同じく「使用しません」を出して決定待ちにする(2026-10-17 ユーザー指定)。
                        -- 下の「決定した」で 20 秒が付き、決定キーで閉じる / 00 で強制的に完了。
                        Decided[pn] = { guest = true, shown = false, open = false, done = not LOGIN_CONFIRM_AGAIN }
                        LoginTrace(string.format("タイマー: pn=%s 00 -> 「使用しません」(決定待ち) ok=%s", tostring(pn), tostring(ok)))
                        root:queuecommand('UpdateInternal2')
                    end
                    MESSAGEMAN:Broadcast("ProfileStartSound",{Player=pn})
                    if AllDecided() then
                        LoginTimedOut = true
                        root:sleep(d and 0 or TIMEOUT_GUEST_HOLD):queuecommand('LoginTimeoutGo')
                    else
                        HideDoneFrames(root)
                    end
                end
                self:SetUpdateFunction(function(s, dt)
                    if not PT_ENABLE or LoginTimedOut then return end
                    if not PREFSMAN:GetPreference("MenuTimer") then return end
                    local top = LoginScreen()
                    if not top or top:GetName() ~= "ScreenSelectProfile" then return end
                    local trans = false
                    pcall(function() trans = top:IsTransitioning() end)
                    if PT_SPLIT_ALWAYS and not mode then
                        -- 共通のタイマーは出さない(登場中も)。プレイサイドごとのタイマーへ切り替えるまで隠し続ける
                        local tm = Timer()
                        if tm then tm:visible(false) end
                    end
                    if trans then return end
                    local timer = Timer()
                    local anyDec = PT_SPLIT_ALWAYS
                    for _, pn in ipairs({ PLAYER_1, PLAYER_2 }) do
                        if GAMESTATE:IsHumanPlayer(pn) and (Decided[pn]
                            or (_G.DDR_REGISTER_SUSPEND and _G.DDR_REGISTER_SUSPEND[pn])) then anyDec = true end
                    end
                    if not mode and anyDec then
                        -- ① -> ②: 画面のタイマーを止めて隠す
                        mode = true
                        local rem = PT_SECONDS
                        if timer then
                            pcall(function() rem = timer:GetSeconds() end)
                            pcall(function() timer:pause() end)
                            timer:visible(false)
                        end
                        for _, pn in ipairs({ PLAYER_1, PLAYER_2 }) do
                            st[pn] = { joined = GAMESTATE:IsHumanPlayer(pn), dec = false, done = false, sec = 0 }
                            if st[pn].joined then Show(pn, rem) end
                        end
                        LoginTrace(string.format("タイマー: プレイヤーごとへ(画面の残り %.1f)", rem))
                    elseif mode and not anyDec and not PT_SPLIT_ALWAYS then
                        -- ② -> ①: 全員が取り消した。残りを画面のタイマーへ書き戻す
                        mode = false
                        local rem, back = 0, false
                        for _, pn in ipairs({ PLAYER_1, PLAYER_2 }) do
                            local t = st[pn]
                            -- 登録から戻った人は、裏で減らしていた本人の残りを使う(隠れていても数える)
                            if t and t.susp and t.resume then back = true end
                            if t and (t.shown or (t.susp and t.resume)) then rem = math.max(rem, t.sec) end
                            Hide(pn)
                        end
                        if back and rem <= 0 then
                            -- 登録中にログインの残りが尽きていた: 画面のタイマーの時間切れと同じ処理へ
                            LoginTrace("タイマー: 登録から戻った時点で残り 0 -> 時間切れ")
                            LoginTimedOut = true
                            self:GetParent():playcommand('LoginTimeout')
                            return
                        end
                        if rem <= 0 then rem = PT_SECONDS end
                        if timer then
                            timer:visible(true)
                            pcall(function() timer:SetSeconds(math.ceil(rem)) end)
                            pcall(function() timer:start() end)
                        end
                        LoginTrace(string.format("タイマー: 画面のタイマーへ戻します(残り %d)", math.ceil(rem)))
                        return
                    end
                    if not mode then return end
                    for _, pn in ipairs({ PLAYER_1, PLAYER_2 }) do
                        local t = st[pn]
                        local joined = GAMESTATE:IsHumanPlayer(pn)
                        local d = joined and Decided[pn] or nil
                        local dec, done = (d ~= nil), (d ~= nil and d.done == true)
                        if not joined then
                            if t.joined then Hide(pn) end
                            t.joined, t.dec, t.done = false, false, false
                        else
                            if not t.joined then Show(pn, PT_SECONDS) end                        -- 途中参加
                            if dec and not t.dec and not done then Show(pn, PT_SECONDS) end      -- 決定した
                            if not dec and t.dec then Show(pn, t.sec > 0 and t.sec or PT_SECONDS) end -- 取り消した
                            if done and not t.done then
                                Hide(pn)
                                -- 残った相手は残り秒数に関わらず 20 秒に戻す
                                for _, q in ipairs({ PLAYER_1, PLAYER_2 }) do
                                    local dq = Decided[q]
                                    if q ~= pn and GAMESTATE:IsHumanPlayer(q) and not (dq and dq.done)
                                        and (st[q].shown or (st[q].susp and st[q].resume)) then
                                        st[q].sec = PT_SECONDS
                                        LoginTrace("タイマー: " .. tostring(pn) .. " 完了 -> 残った " .. tostring(q) .. " を 20 秒に")
                                    end
                                end
                            end
                            if d then
                                if d.contentTimerReset and d.contentTimerReset~=(t.contentTimerReset or 0) then
                                    t.sec=PT_SECONDS t.shownInt=nil t.contentTimerReset=d.contentTimerReset
                                end
                                local bonus = d.noticeBonus or 0
                                local added = bonus - (t.noticeBonus or 0)
                                if added > 0 and not done then
                                    t.sec = math.max(0, t.sec) + added
                                    t.shownInt = nil
                                end
                                t.noticeBonus = bonus
                            else t.noticeBonus = 0 end
                            t.joined, t.dec, t.done = true, dec, done
                        end
                    end
                    -- 新規登録の画面・パネル中の人は、ログインのタイマーを隠す(→ BGAnimations/_DDRRegister.lua)。
                    -- 裏では減らし続け(時間切れにはしない)、決定せずに戻ったら本人の残りから再開(0 以下ならすぐ時間切れ)。
                    -- 登録を終えて決定したときは従来どおり「決定した」の 20 秒(2026-10-17 案A)。
                    local susp = _G.DDR_REGISTER_SUSPEND
                    for _, pn in ipairs({ PLAYER_1, PLAYER_2 }) do
                        local t = st[pn]
                        local s2 = susp and susp[pn] == true
                        if s2 and not t.susp then
                            t.susp, t.resume, t.peek = true, t.shown, false
                            if t.shown then Hide(pn) end
                        elseif not s2 and t.susp then
                            t.susp, t.peek = false, false
                            if t.resume then
                                local back = Decided[pn] and PT_SECONDS or t.sec -- 0 以下ならこの後すぐ時間切れ
                                Show(pn, back)
                                LoginTrace(string.format("タイマー: pn=%s 登録から戻る -> 残り %.1f", tostring(pn), back))
                            end
                        end
                    end
                    for _, pn in ipairs({ PLAYER_1, PLAYER_2 }) do
                        local t = st[pn]
                        if not t.shown and t.susp and t.resume then
                            t.sec = t.sec - dt   -- 登録中は裏で減らす(時間切れにはしない。作成画面側が 0 で戻す)
                            -- 作成画面・「通信中」の待機の間だけ、上部のタイマーに本人の残りを出す(同意・名前入力中は隠す)
                            local f = _G.DDR_REGISTER_SHOW_LOGIN_TIMER
                            local peek = type(f) == "function" and f(pn) == true
                            if peek ~= (t.peek == true) then
                                t.peek = peek
                                local a = Actor(pn)
                                LoginTrace(string.format("タイマー: pn=%s 作成画面の上部表示 %s 残り %.1f", tostring(pn), tostring(peek), t.sec))
                                if peek then
                                    t.shownInt = nil
                                    if a then a:stoptweening():zoom(1):diffusealpha(1) end
                                elseif a then
                                    a:stoptweening():linear(0.25):zoom(0.9):diffusealpha(0)
                                end
                            end
                            if peek then Draw(pn) end
                        end
                        if t.shown then
                            t.sec = t.sec - dt
                            Draw(pn)
                            if t.sec <= 0 then
                                Expire(pn)
                                if LoginTimedOut then return end
                            end
                        end
                    end
                end)
            end,
        },
        -- 各プレイヤーのタイマー(両側とも各フレームの右上)
        Def.ActorFrame {
            Name = 'PTP1',
            InitCommand = function(s) s:xy(SCREEN_CENTER_X - PT_FRAME_X * 2 + PT_X, SCREEN_TOP + PT_Y):draworder(999):diffusealpha(0) end,
            OffCommand = function(s) s:stoptweening():linear(0.25):zoom(0.9):diffusealpha(0) end,
            MenuTimerVisual(),
        },
        Def.ActorFrame {
            Name = 'PTP2',
            InitCommand = function(s) s:xy(SCREEN_CENTER_X + PT_X, SCREEN_TOP + PT_Y):draworder(999):diffusealpha(0) end,
            OffCommand = function(s) s:stoptweening():linear(0.25):zoom(0.9):diffusealpha(0) end,
            MenuTimerVisual(),
        },

        -- ===== GOLDEN LEAGUE のパネル(段階 4b)=====
        -- ゲートは**プレイヤーごとに 1 つ**(待ちとパネルの出し入れが独立するため)。
        -- IMPORTANT: 位置と zoom は P1Frame / P2Frame と**同じ値**にすること
        --   (パネルはプロファイルのフレーム内に収まる大きさで作ってある)。
        LoginLeagueGate(PLAYER_1),
        LoginLeagueGate(PLAYER_2),
        LoadActor(THEME:GetPathB('', '_ContentNotice.lua'),PLAYER_1,
            {x=SCREEN_CENTER_X-214,y=SCREEN_CENTER_Y+9,zoom=.667,draworder=210}),
        LoadActor(THEME:GetPathB('', '_ContentNotice.lua'),PLAYER_2,
            {x=SCREEN_CENTER_X+214,y=SCREEN_CENTER_Y+9,zoom=.667,draworder=210}),
        -- IMPORTANT: **InitCommand を `..{}` で付けてはいけない**(`..` は上書きで、
        --   パネル側の初期化が丸ごと死ぬ)。位置・大きさ・描画順は引数で渡す。
        LoadActor(THEME:GetPathB("", "_LeaguePanel"), PLAYER_1,
            { x = SCREEN_CENTER_X - 214, y = SCREEN_CENTER_Y + 9, zoom = 0.667, draworder = 200 })..{
            Name = 'LeaguePanelP1',
        },
        LoadActor(THEME:GetPathB("", "_LeaguePanel"), PLAYER_2,
            { x = SCREEN_CENTER_X + 214, y = SCREEN_CENTER_Y + 9, zoom = 0.667, draworder = 200 })..{
            Name = 'LeaguePanelP2',
        },
        -- 結果発表(段階 4c)。**日数の期間が過ぎた後の最初のログイン**で、
        -- 「開催中」の代わりにこちらを出す。
        LoadActor(THEME:GetPathB("", "_LeagueResultPanel"), PLAYER_1,
            { x = SCREEN_CENTER_X - 214, y = SCREEN_CENTER_Y + 9, zoom = 0.667, draworder = 200 })..{
            Name = 'LeagueResultP1',
        },
        LoadActor(THEME:GetPathB("", "_LeagueResultPanel"), PLAYER_2,
            { x = SCREEN_CENTER_X + 214, y = SCREEN_CENTER_Y + 9, zoom = 0.667, draworder = 200 })..{
            Name = 'LeagueResultP2',
        },

    }
}

-- Temporary F8 test. In VERSUS only the undecided side is changed; the other
-- side must have completed login (including any league panel) before capture.
local profileCreateCfg = {
    keepLogin = true,
    hideReader = function(root, pn)
        local frame = root and root:GetChild(pn == PLAYER_1 and "P1Frame" or "P2Frame")
        local reader = frame and frame:GetChild("PassRead")
        if reader then reader:visible(false) end -- same-frame suppression before the native screen is stacked
    end,
    bindScreen = function(screen) retainedLoginScreen = screen end,
    -- 重なった画面ではnativeのCodeMessageが下へ届かないので、実イベントから既存の操作へ渡す。
    -- 二人目の新規作成要求はこの段階では開始しない。通常一覧・既存ログイン・途中参加を検証する。
    peerInput = function(root, event)
        local pn = event.PlayerNumber
        if not pn or (event.type ~= "InputEventType_FirstPress" and event.type ~= "InputEventType_Repeat") then return end
        local first = event.type == "InputEventType_FirstPress"
        local b = event.GameButton
        if not b or b == "" then b = event.button end
        local codes = { MenuLeft = "Up2", Left = "Up", MenuRight = "Down", Right = "Down2",
            Start = "Start", Center = "Center", Back = "Back", DownLeft = "DownLeft", DownRight = "DownRight" }
        local name = codes[b]
        if not name or (not first and b ~= "MenuLeft" and b ~= "Left" and b ~= "MenuRight" and b ~= "Right") then return end
        Trace("[DDRRegister] stack peer input player=" .. tostring(pn) .. " code=" .. name)
        t.CodeMessageCommand(root, {Name = name, PlayerNumber = pn, loginInput = true})
    end,
    canStart = function()
        return not LoginTimedOut and not CardLoginExiting and not CARD_PENDING and not CARD_BUSY
    end,
    canJoin = function()
        return not LoginTimedOut and not CardLoginExiting
    end,
    canDecide = function(pn)
        -- 自分宛てのパスがまだ保留中なら、その到着前にゲスト決定しない。
        return not LoginTimedOut and not CardLoginExiting and not PendingCardFor(pn)
    end,
    capture = function(top)
        local players = GAMESTATE:GetHumanPlayers()
        local target, completed = nil, 0
        if #players < 1 or #players > 2 then return nil end
        local snapshot = {}
        for _, pn in ipairs(players) do
            local d = Decided[pn]
            local index = top:GetProfileIndex(pn)
            if d then
                if not d.done or d.connecting or d.open or d.guest or index <= 0 then
                    return nil, "Finish the other player's profile login before pressing F7/F8."
                end
                completed = completed + 1
            else
                if target then return nil, "In VERSUS, complete one player's login first." end
                target = pn
            end
            local copy
            if d then copy = {} for key, value in pairs(d) do copy[key] = value end end
            snapshot[#snapshot + 1] = {
                player = pn, id = index > 0 and PROFILEMAN:GetLocalProfileIDFromIndex(index - 1) or "",
                decided = copy, infoShown = LoginInfoShown[pn] == true,
            }
        end
        if not target or (#players == 2 and completed ~= 1) then return nil end
        for _, entry in ipairs(snapshot) do
            Trace("[DDRRegister] capture player=" .. tostring(entry.player) .. " id=" .. entry.id
                .. " done=" .. tostring(entry.decided and entry.decided.done == true))
        end
        return { player = target, testName = #players == 2 and "TESTREG2" or "TESTREG", snapshot = snapshot }
    end,
    restore = function(snapshot, root)
        local top = LoginScreen()
        local players = GAMESTATE:GetHumanPlayers()
        if #players ~= #snapshot then
            -- 新規登録の画面にいる間に相手が参加/離脱することがある。残っている人だけ戻す(2026-10-17)。
            Trace("[DDRRegister] restore: joined-player count changed; restoring players still joined")
        end
        local kept = {}
        for _, entry in ipairs(snapshot) do
            if GAMESTATE:IsHumanPlayer(entry.player) then kept[#kept + 1] = entry end
        end
        snapshot = kept
        local indices = {}
        for _, entry in ipairs(snapshot) do
            local pn, index = entry.player, 0
            if entry.id ~= "" then
                index = PROFILEMAN:GetLocalProfileIndexFromID(entry.id)
                if not index or index < 0 then return false end
                index = index + 1
            end
            indices[pn] = index
        end
        -- Release temporary default selections before restoring by stable ID.
        for _, entry in ipairs(snapshot) do
            if not top:SetProfileIndex(entry.player, 0) then return false end
        end
        for _, entry in ipairs(snapshot) do
            local pn = entry.player
            if not top:SetProfileIndex(pn, indices[pn]) then return false end
            Decided[pn], LoginInfoShown[pn], FrameHidden[pn] = entry.decided, entry.infoShown, false
            if entry.decided and entry.decided.additionalRetained then
                FrameHidden[pn]=true
                DDRAdditionalLogin.HideRetained(root)
            end
            if entry.decided then
                Trace("[DDRRegister] restore peer player=" .. tostring(pn) .. " id=" .. entry.id
                    .. " done=" .. tostring(entry.decided.done == true))
            end
        end
        for key in pairs(ProfileInfoCache) do ProfileInfoCache[key] = nil end
        for _, entry in ipairs(snapshot) do
            UpdateInternal3(root, entry.player)
            if entry.infoShown then MESSAGEMAN:Broadcast("LoginInfoShow", { Player = entry.player }) end
        end
        HideDoneFrames(root)
        return true
    end,
    -- 新規登録(→ _DDRRegister.lua)の入口用。相手の状態は問わない(選択中・ゲスト・完了・登録パネル中)。
    -- 対象は未決定で一覧の左端(番号0)にいる人。相手の通常ログインは登録の占有と扱わない。
    captureFor = function(top, pn)
        if not GAMESTATE:IsHumanPlayer(pn) or Decided[pn] or top:GetProfileIndex(pn) ~= 0 then return nil end
        local snapshot = {}
        for _, q in ipairs(GAMESTATE:GetHumanPlayers()) do
            local d = Decided[q]
            -- Existing login/league presentation does not own the native profile
            -- creator. The registration controller serializes only registrations.
            local index = top:GetProfileIndex(q)
            local copy
            if d then copy = {} for key, value in pairs(d) do copy[key] = value end end
            snapshot[#snapshot + 1] = {
                player = q, id = index > 0 and PROFILEMAN:GetLocalProfileIDFromIndex(index - 1) or "",
                decided = copy, infoShown = LoginInfoShown[q] == true,
            }
            Trace("[DDRRegister] capture player=" .. tostring(q) .. " index=" .. tostring(index)
                .. " decided=" .. tostring(d ~= nil) .. " done=" .. tostring(d and d.done == true) .. " guest=" .. tostring(d and d.guest == true))
        end
        return { player = pn, snapshot = snapshot }
    end,
    -- 新規登録の完了後、ログインの決定(決定キーを押したのと同じ処理)を行う。
    -- IMPORTANT: 親アクターへの playcommand("CodeMessage") は届かなかった(2026-10-17 実機)。定義の関数を直接呼ぶ。
    guestConfirmInput = function(root, event)
        local pn, b = event.PlayerNumber, event.GameButton
        local d = pn and Decided[pn]
        if not d or not d.freshGuestConfirm or d.done or (b ~= "Start" and b ~= "Center") then return false end
        if event.type == "InputEventType_FirstPress" then
            Trace("[DDRRegister] fresh guest confirmation player=" .. tostring(pn))
            t.CodeMessageCommand(root, { Name = "Start", PlayerNumber = pn, freshGuestConfirm = true })
        end
        return true -- Repeat/Releaseは確認に使わず、native Codeへの流入も止める。
    end,
    decide = function(root, pn, decisionSoundPlayed)
        local f = t.CodeMessageCommand
        if type(f) ~= "function" or not root then return false end
        f(root, { Name = "Start", PlayerNumber = pn, ddrRegister = true, ddrRegisterDecisionSound = decisionSoundPlayed == true })
        return true
    end,
    -- 誰かが決定済みか(新規登録のパネルを閉じたとき、画面のタイマーを戻すかどうかに使う)。
    -- 画面のタイマーの再開はログイン画面のプレイヤーごとのタイマー(登録から戻った人の残り)が受け持つ。
    ownsScreenTimer = function() return PT_ENABLE end,
    anyDecided = function()
        for _, pn in ipairs(GAMESTATE:GetHumanPlayers()) do if Decided[pn] then return true end end
        return false
    end,
    refresh = function(root)
        for key in pairs(ProfileInfoCache) do ProfileInfoCache[key] = nil end
        UpdateInternal3(root, PLAYER_1)
        UpdateInternal3(root, PLAYER_2)
    end,
}
-- Keep the completed side hidden, including after registration restores its snapshot.
t.children[#t.children+1]=Def.ActorFrame {
    OnCommand=function(a)
        local root=a:GetParent()
        a:SetUpdateFunction(function() DDRAdditionalLogin.HideRetained(root) end)
    end,
    OffCommand=function(a) a:SetUpdateFunction(nil) end,
}
-- 検証用の入口(F4〜F9。_ProfileCreateTest.lua)は 2026-10-18 に撤去(退避/regist-test-20261018/)。
-- 本番の新規登録の入口(未決定側の MenuLeft)。相手側の保持・復元は上のテストと同じ処理を使う。
t.children[#t.children + 1] = LoadActor(THEME:GetPathB("", "_DDRRegister.lua"), "login", profileCreateCfg)

return t
