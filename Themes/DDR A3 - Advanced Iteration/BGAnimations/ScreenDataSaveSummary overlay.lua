-- 所属エリアの文字幅の上限。**エリア名が長いと隣の項目や枠にはみ出す**ため
-- (2026-09-06 実機で "District of Columbia" がプロファイル名に重なった)。
-- maxwidth はアクター自身の単位(ズーム前)なので、画面上の幅は maxwidth x zoom になる。
-- IMPORTANT: max_dimension_use_zoom(true) を付けてはいけない。上限にズームが二重に掛かり
-- (実測: maxwidth 300 / zoom 0.5 で zoomedwidth が 129 ではなく 75)、実効上限が 1/4 になる(2026-09-06)。
-- 収まりが悪ければここだけ動かす。
local AREA_TEXT_MAXWIDTH_EN = 200   -- zoom 0.5 のとき 画面上 100 px(220 から両側 5px 詰めた)。ここを触って調整する
local AREA_TEXT_MAXWIDTH_JP = 172   -- zoomx 0.57 のとき 画面上 98 px。ここを触って調整する

-- 幅と倍率は**文字列の中身**で決める(テーマの言語ではない)。日本語表示でも米国の州は英語名で
-- 出るため、言語で分けると英語の州名に _JP 側の狭い幅が当たっていた(2026-09-06 実機)。
local function ApplyAreaTextLayout(s, text)
    if type(AreaTextIsWide) == "function" and AreaTextIsWide(text) then
        s:maxwidth(AREA_TEXT_MAXWIDTH_JP):zoomx(0.57):zoomy(0.57)
    else
        s:maxwidth(AREA_TEXT_MAXWIDTH_EN):zoom(0.5)
    end
end

-- upper 枠の中に出す P1/P2 画像と BPL バナーの縦位置とフェード幅。
-- ScreenSelectProfile overlay.lua の UPPER_ICON_Y / UPPER_BPL_FADE_PX と同じ値にすること。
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

local UPPER_BPL_FADE_PX = 10
-- BPL バナーの倍率。ログイン画面(ScreenSelectProfile overlay.lua)の UPPER_BPL_ZOOM と同じ値にすること
local UPPER_BPL_ZOOM = 0.667 * 0.85
local ProfileInfoCache = {}

-- ============================================================
-- ログアウト: 通信中と情報表示 → 従来のピンク色保存完了表示 → 達成通知（あれば5秒）
-- → プロファイル情報（決定/10秒）→ ゲーム終了の案内（決定/10秒）。達成通知は最初1秒決定不可。
-- 保存完了までは決定とメニュータイマーで飛ばさない。ゲストは従来の案内から10秒。
-- AllowStartToSkip=falseで本体の一括スキップを抑止し、プレイヤー別に進行する。
-- ============================================================
local LOGOUT_FLOW       = true
local LOGOUT_TRACE      = false
local CONNECT_XY        = { 0, 12 }      -- ログイン画面と同じ(フレームのローカル)
local INFO_FADE_SEC     = 0.3
local INFO_OUT_SEC      = 0.1            -- ④ で情報を消す速さ
local END_READER_DELAY  = 0.1            -- ④ 決定から reader が開き始めるまで
local END_TEXT_DELAY    = 0.25           -- ④ 決定から文字がフェードインし始めるまで
local END_TEXT_FADE     = 0.2
-- 文字の位置(フレームのローカル = 1280 基準 px。本家スクリーンショットの実測)
local END_TITLE_Y       = 101
local END_NOTE_Y1       = 139
local END_NOTE_Y2       = 163
local END_TITLE_ZOOM    = 0.9            -- _helveticaneuelt w1g 75 bd 24px の漢字 21px
local END_NOTE_ZOOM     = 0.8
local END_MAXW          = 380            -- ズーム後の幅(フレームの内側)
local END_TEXTS = {
    jp  = { title = "ゲームが終了しました。", note1 = "e-amusement pass の置き忘れに", note2 = "ご注意ください。" },
    en  = { title = "The game is over.",      note1 = "Please don't forget",          note2 = "your e-amusement pass." },
    kor = { title = "게임이 종료되었습니다.",  note1 = "e-amusement pass를",           note2 = "잊지 않도록 주의해 주십시오." },
}
local function EndLang()
    local l = (type(Language) == "function") and Language() or "jp_"
    if l == "kor_" then return "kor" end
    if l == "en_" then return "en" end
    return "jp"
end
local LEAGUE_OPEN_SECONDS = 0.1
local LEAGUE_MIN_DISPLAY = 1.0
local LEAGUE_DISPLAY_SECONDS = 5.0
local LEAGUE_CLOSE_SECONDS = 0.1
-- ============================================================
-- ゲストの枠と、プレイヤーごとに閉じる流れ(2026-09-27 ユーザー指定)。
--   ゲスト: 情報(名前・コード等)も通信中も出さず、e-amusement pass の案内(本家の画面)。決定で枠を閉じる。
--   プロファイルあり: 従来どおり(通信中 -> 情報 -> 決定 -> ゲーム終了の表示 -> 決定)。最後の決定で**自分の枠だけ**閉じる。
--   操作できる段階ごとに各プレイヤーを10秒計測。時間切れは本人だけ1段進める。
--   全員が閉じたら次の画面へ。
-- ============================================================
local LOGOUT_REMAIN_SECONDS = 10
local TIMER_X = { [PLAYER_1] = SCREEN_CENTER_X - 112, [PLAYER_2] = SCREEN_CENTER_X + 316 }
-- ゲストの案内(フレームのローカル = 1280 基準。本家スクリーンショットの実測)
local GUEST_BOX        = { x = -3, y = -81, w = 389, h = 296 }   -- 不透明の黒
local GUEST_CARD       = { x = -2, y = -78, w = 200 }
local GUEST_TEXT_X     = -188                                    -- 左ぞろえ
local GUEST_TEXT_Y     = { 88, 111, 134 }
local GUEST_TEXT_ZOOM  = 0.8
local GUEST_IN_DELAY   = 0.3                                     -- 枠が開ききってから
local GUEST_IN_FADE    = 0.2
local GUEST_TEXTS = {
    jp  = { "e-amusement pass を", "使用するとスコアなどの情報を", "記録することができます。" },
    en  = { "Using an e-amusement pass", "allows you to save score-related", "information." },
    kor = { "e-amusement pass를", "사용하면 스코어 등의 정보를", "기록할 수 있습니다." },
}

-- プレイヤー別: connect / save / advance / advanceclosing / info / end / guest / closed。訪問ごとに初期化。
local Phase = {}
local GuestP = {}
local Leaving = false
local ConnectPending = {}
-- アドバンスボーダー突破のパネルを出している人(2026-10-11: 決定 1 回目はパネルだけ閉じる)
local AdvanceOpen = {}
local function AdvanceInputBlocked(pn)
    local d = AdvanceOpen[pn]
    return d and GetTimeSinceStart() < d.readyAt
end
local BplPath = {}
local ProfileStartPlayed = {}
local function LogoutTrace(msg) if LOGOUT_TRACE then Trace("[Logout] " .. msg) end end

-- 情報(名前・スター・段位等)のアクターに足すコマンド。LOGOUT_FLOW なら OnCommand のフェードインをやめ、
--   LogoutInfoShow でフェードイン / LogoutInfoHide でフェードアウトする。
local function Info(tbl, Player, zoomTo)
    local onCmd = tbl.OnCommand
    tbl.OnCommand = function(s)
        if LOGOUT_FLOW then return end
        if onCmd then onCmd(s) end
    end
    tbl.LogoutInfoShowMessageCommand = function(s, p)
        if not p or p.Player ~= Player then return end
        -- 旧 OnCommand の最終 zoom(0.75 -> 1)を当てる。無いと小さいまま(2026-09-20 ユーザー指摘)
        if zoomTo then s:zoom(zoomTo) end
        s:stoptweening():linear(INFO_FADE_SEC):diffusealpha(1)
    end
    tbl.LogoutInfoHideMessageCommand = function(s, p)
        if not p or p.Player ~= Player then return end
        s:stoptweening():linear(INFO_OUT_SEC):diffusealpha(0)
    end
    return tbl
end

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

function LoadPlayerStuff(Player)
    local t = {}
    local pn = (Player == PLAYER_1) and 1 or 2
    local strpn = tostring(pn)

    t[#t+1] = Def.ActorFrame {
        OffCommand=cmd(linear,0.1;zoomy,0),
        LoadActor( THEME:GetPathG("","ScreenSelectProfile/BG01") ) .. {
            InitCommand=function(self)
                (cmd(shadowlength,0;zoomy,0))(self)
            end,
            OnCommand=cmd(linear,0.3;zoomy,1)
        },
        LoadActor( THEME:GetPathG("","ScreenSelectProfile/BG02") ) .. {
            InitCommand=function(self)
                (cmd(y,-10;zoomy,0))(self)
            end,
            OnCommand=function(s)
                -- ゲストの案内は不透明の黒を自前で敷くので、内側の半透明の黒は出さない(2026-09-27 ユーザー指定)
                if GuestP[Player] then s:visible(false) end
                s:linear(0.3):zoomy(1.1)
            end,
            -- カードリーダー一式を出すとき(④)は BG02(内側の半透明の黒)を出さない(2026-09-20 ユーザー指定)
            LogoutEndShowMessageCommand=function(s, p)
                if p and p.Player ~= Player then return end
                s:visible(false)
            end,
        }
    }
    t[#t+1] = LoadActor( THEME:GetPathG("","ScreenSelectProfile/"..Language().."datasave") )..Info({
        InitCommand=cmd(diffusealpha,0;zoom,0.75;y,-165),
        OnCommand=function(self)
            self:sleep(0.7):linear(0.1):diffusealpha(1):zoom(1.1):linear(0.1):zoom(1)
        end,
        OffCommand=function(self)
            self:diffusealpha(0)
        end,
        -- 「プレーデータを保存しました。」は通信中アニメーションが終わってから(2026-09-20 ユーザー指定)。
        --   Info() の LogoutInfoShow より後ろのキーで上書きされないよう、下で差し替える
    }, Player, 1)
    do
        local ds = t[#t]
        ds.LogoutInfoShowMessageCommand = nil
        ds.LogoutConnectDoneMessageCommand = function(s, p)
            if not p or p.Player ~= Player then return end
            s:stoptweening():zoom(1):linear(INFO_FADE_SEC):diffusealpha(1):queuecommand("LogoutSavedShown")
        end
        ds.LogoutSavedShownCommand = function(s)
            MESSAGEMAN:Broadcast("LogoutSavedShown", { Player = Player })
        end
    end
    t[#t+1] = LoadActor( THEME:GetPathG("","_shared/stars"), Player)..Info({
        InitCommand=function(s) s:diffusealpha(0):zoom(0.75):y(-17) end,
        OnCommand=function(s) s:sleep(0.7):linear(0.1):diffusealpha(1):zoom(1.1):linear(0.1):zoom(1) end,
        OffCommand=function(s) s:diffusealpha(0) end
    }, Player, 1)
    t[#t+1] = LoadActor( THEME:GetPathG("","ScreenSelectProfile/"..Model().."profile") )..Info({
        InitCommand=function(s) s:diffusealpha(0):y(-76) end,
        OnCommand=function(s) s:sleep(0.7):linear(0.1):diffusealpha(1):zoom(1.1):linear(0.1):zoom(1) end,
        OffCommand=function(s) s:diffusealpha(0) end
    }, Player)

    t[#t+1] = Def.BitmapText(Info({
        Font = "_hgpgothice-italic 32px",
        Name = "RegionText",
        InitCommand=function(s) s:diffusealpha(0):xy(125, -86) end,
        OnCommand=function(s)
            ApplyAreaTextLayout(s, s:GetText())
            s:y(-86):sleep(0.7):linear(0.1):diffusealpha(1)
        end,
        OffCommand=function(s) s:diffusealpha(0) end
    }, Player))

    t[#t+1] = LoadActor( THEME:GetPathG("","ScreenSelectProfile/"..Model()..Language().."dan") )..Info({
        InitCommand=function(s) s:diffusealpha(0):y(50) end,
        OnCommand=function(s) s:sleep(0.7):linear(0.1):diffusealpha(1):zoom(1.1):linear(0.1):zoom(1) end,
        OffCommand=function(s) s:diffusealpha(0) end
    }, Player)

    t[#t+1] = LoadActor(THEME:GetPathB("", "_DanBadge.lua"), Info({
            Name = "SingleDanSprite",
        InitCommand = function(s) s:diffusealpha(0):xy(-56, 60) end,
        OnCommand = function(s) s:sleep(0.7):linear(0.1):diffusealpha(1):zoom(1.1):linear(0.1):zoom(1) end,
        OffCommand = function(s) s:diffusealpha(0) end
    }, Player))

    t[#t+1] = LoadActor(THEME:GetPathB("", "_DanBadge.lua"), Info({
            Name = "DoubleDanSprite",
        InitCommand = function(s) s:diffusealpha(0):xy(136, 60) end,
        OnCommand = function(s) s:sleep(0.7):linear(0.1):diffusealpha(1):zoom(1.1):linear(0.1):zoom(1) end,
        OffCommand = function(s) s:diffusealpha(0) end
    }, Player))

    t[#t+1] = LoadActor( THEME:GetPathG("","ScreenSelectProfile/"..Model().."league") )..Info({
        InitCommand=cmd(diffusealpha,0;y,154),
        OnCommand=function(s) s:sleep(0.7):linear(0.1):diffusealpha(1):zoom(1.1):linear(0.1):zoom(1) end,
        OffCommand=function(s) s:diffusealpha(0) end
    }, Player)

    t[#t+1] = Def.Sprite(Info({
        Name = "LeagueIcon",
        InitCommand = function(s) s:diffusealpha(0):y(154) end,
        OnCommand = function(s) s:sleep(0.7):linear(0.1):diffusealpha(1) end,
        OffCommand = function(s) s:diffusealpha(0) end
    }, Player))

    t[#t+1] = Def.Sprite(Info({
        Name = "LeagueSort",
        InitCommand = function(s) s:diffusealpha(0):zoom(0.667):x(120):y(154) end,
        OnCommand = function(s) s:sleep(0.7):linear(0.1):diffusealpha(1) end,
        OffCommand = function(s) s:diffusealpha(0) end
    }, Player))

    t[#t+1] = Def.ActorFrame{
        Name="Topper",
        OnCommand=cmd(y,0;linear,0.3;y,-175),
        OffCommand=function(self) self:linear(0.1):y(0):sleep(0):diffusealpha(0) end,
        LoadActor(THEME:GetPathG("","ScreenSelectProfile/"..Model().."upper"))..{
            -- upper 画像は 452x97。
            -- IMPORTANT: **縦に引き伸ばさない(zoomy は 1)**。旧値 1.36 は比率を壊していた。
            --   ScreenSelectProfile overlay と必ず同じ値にすること。
            InitCommand=function(s) s:valign(1):y(UPPER_FRAME_Y):zoomx(1):zoomy(1) end
        },
        Def.Sprite{
            Name="HeaderIcon",
            InitCommand=function(s)
                s:y(UPPER_ICON_Y):zoom(1)
                if Player == PLAYER_1 then
                    s:Load(THEME:GetPathG("","ScreenSelectProfile/P1"))
                else
                    s:Load(THEME:GetPathG("","ScreenSelectProfile/P2"))
                end
            end,
            -- BPL バッジは情報と一緒にフェードイン、④ で PLAYER に戻す(本家のスクリーンショットは PLAYER 1)
            LogoutInfoShowMessageCommand=function(s, p)
                if not p or p.Player ~= Player then return end
                if BplPath[Player] then
                    s:Load(BplPath[Player]):y(UPPER_ICON_Y):zoom(UPPER_BPL_ZOOM)
                    local w = s:GetWidth()
                    if w and w > 0 then s:fadeleft(UPPER_BPL_FADE_PX / w):faderight(UPPER_BPL_FADE_PX / w) end
                    s:stoptweening():diffusealpha(0):linear(INFO_FADE_SEC):diffusealpha(1)
                end
            end,
            LogoutInfoHideMessageCommand=function(s, p)
                if not p or p.Player ~= Player then return end
                s:Load(THEME:GetPathG("","ScreenSelectProfile/" .. ((Player == PLAYER_1) and "P1" or "P2")))
                s:stoptweening():y(UPPER_ICON_Y):zoom(1):fadeleft(0):faderight(0):diffusealpha(1)
            end,
        }
    }

    t[#t+1] = Def.ActorFrame{
        Name="Bottom",
        OnCommand=cmd(y,0;linear,0.3;y,224),
        OffCommand=function(self) self:linear(0.1):y(0):sleep(0):diffusealpha(0) end,
        LoadActor(THEME:GetPathG("","ScreenSelectProfile/"..Model().."bottom"))..{
            InitCommand=function(s) s:valign(0):y(-6) end
        }
    }

    t[#t+1] = Def.ActorFrame {
        Name = 'SmallFrame',
        InitCommand=cmd(y,96)
    }

    t[#t+1] = LoadActor(THEME:GetPathG("", "ScreenSelectProfile/"..Model()..Language().."gameskip"))..{
        Name = "FrameInstWord",
        InitCommand=cmd(x,8;y,273;zoom,1),
        OffCommand=function(self) self:stoptweening():linear(0.05):diffusealpha(0) end,
    }

    t[#t+1] = LoadFont("ProfileText 24px") .. Info({
        Name = 'SelectedProfileText',
        InitCommand=function(self)
            (cmd(uppercase,true;xy,-175,-83;halign,0;zoomy,0.7;diffusealpha,0;maxwidth,250))(self)
        end,
        OnCommand=cmd(sleep,0.7;linear,0.2;diffusealpha,1),
        OffCommand=function(self)
            self:diffusealpha(0)
        end
    }, Player)

    t[#t+1] = LoadFont("ProfileText 24px") .. Info({
        Name = 'selectPlayerUID',
        -- LOGOUT_FLOW では OnCommand の拡大を通らないので、最終の大きさ(1.25 / 0.8)を最初から入れる
        InitCommand=function(self)
            (cmd(uppercase,true;xy,-175,-54;halign,0;zoomy,0.7;diffusealpha,0))(self)
            if LOGOUT_FLOW then self:zoomx(1.25):zoomy(0.8) end
        end,
        OnCommand=function(self)
            self:sleep(0.7):linear(0.1):diffusealpha(1):zoomx(1.5):zoomy(1.2):linear(0.1):zoomx(1.25):zoomy(0.8)
        end,
        OffCommand=function(self)
            self:diffusealpha(0)
        end
    }, Player)

    if LOGOUT_FLOW then
        -- ① 通信中(ログイン画面と共用の部品)。情報より後に足す = 上に描く
        t[#t+1] = LoadActor(THEME:GetPathB("", "_Connecting"), {
            x = CONNECT_XY[1], y = CONNECT_XY[2], zoom = 1,
            -- 保存完了は従来のピンク文字で表示する。
            noVerify = true,
            onReveal = function()
                MESSAGEMAN:Broadcast("LogoutInfoShow", { Player = Player })
            end,
            onVerify = function()
                -- 2 人いても 1 回だけ鳴らす
                if not ProfileStartPlayed[Player] then
                    ProfileStartPlayed[Player] = true
                    MESSAGEMAN:Broadcast("ProfileStartSound",{Player=Player})
                end
            end,
            onDone = function()
                MESSAGEMAN:Broadcast("LogoutConnectDone", { Player = Player })
            end,
        })..{
            Name = "Connecting",
            OnCommand = function(s)
                if GuestP[Player] then return end   -- ゲストは通信中を出さない
                s:playcommand("ConnectPlay")
            end,
        }

        -- ④ カードリーダー一式(説明文の画像は無し)
        t[#t+1] = LoadActor(THEME:GetPathB("", "_PassReader"), {
            pn = pn, waiting = false, readerDelay = END_READER_DELAY, whiteLayout = true,
        })..{
            Name = "PassRead",
            OffCommand = function(s) s:stoptweening():linear(0.1):zoomy(0) end,
            LogoutEndShowMessageCommand = function(s, p)
                if p and p.Player ~= Player then return end
                s:playcommand("PassShow", { animate = true })
            end,
        }

        -- ④ 「ゲームが終了しました。」「e-amusement pass の置き忘れに / ご注意ください。」
        local tx = END_TEXTS[EndLang()]
        local function EndText(text, y, zoom)
            return Def.BitmapText {
                Font = (type(Language) == "function" and Language() == "kor_") and "Korean/_ddrkorean mixed 20px" or "_helveticaneuelt w1g 75 bd 24px",
                Text = text,
                InitCommand = function(s)
                    s:y(y):zoom(zoom):maxwidth(END_MAXW / zoom):diffuse(color("#FFFFFF"))
                        :shadowlength(2):shadowcolor(color("0,0,0,0.8"))
                end,
            }
        end
        t[#t+1] = Def.ActorFrame {
            Name = "EndText",
            InitCommand = function(s) s:diffusealpha(0) end,
            -- 画面を出るときはプロファイルのフレーム(linear 0.1 で zoomy 0)と同時に消す(2026-09-20 ユーザー指摘)
            OffCommand = function(s) s:stoptweening():linear(0.1):zoomy(0) end,
            LogoutEndShowMessageCommand = function(s, p)
                if p and p.Player ~= Player then return end
                s:stoptweening():diffusealpha(0):sleep(END_TEXT_DELAY):linear(END_TEXT_FADE):diffusealpha(1)
            end,
            EndText(tx.title, END_TITLE_Y, END_TITLE_ZOOM),
            EndText(tx.note1, END_NOTE_Y1, END_NOTE_ZOOM),
            EndText(tx.note2, END_NOTE_Y2, END_NOTE_ZOOM),
        }

        -- ゲストの案内(本家: e-amusement pass の絵 + 説明 3 行。下の「■ボタンでスキップします。」は既存の FrameInstWord)
        local gtx = GUEST_TEXTS[EndLang()]
        local guest = Def.ActorFrame {
            Name = "GuestPanel",
            InitCommand = function(s) s:diffusealpha(0) end,
            OnCommand = function(s)
                if not GuestP[Player] then return end
                s:stoptweening():sleep(GUEST_IN_DELAY):linear(GUEST_IN_FADE):diffusealpha(1)
            end,
            -- 枠と同時・同じ動きで消す
            OffCommand = function(s) s:stoptweening():linear(0.1):zoomy(0) end,
            Def.Quad {
                InitCommand = function(s)
                    s:xy(GUEST_BOX.x, GUEST_BOX.y):zoomto(GUEST_BOX.w, GUEST_BOX.h):diffuse(color("#000000"))
                end,
            },
            Def.Sprite {
                Texture = THEME:GetPathG("", "ScreenSelectProfile/Login/guestcard.png"),
                InitCommand = function(s)
                    s:xy(GUEST_CARD.x, GUEST_CARD.y)
                    local w = s:GetWidth()
                    if w and w > 0 then s:zoom(GUEST_CARD.w / w) end
                end,
            },
        }
        for i, line in ipairs(gtx) do
            guest[#guest + 1] = Def.BitmapText {
                Font = (type(Language) == "function" and Language() == "kor_") and "Korean/_ddrkorean mixed 20px" or "_helveticaneuelt w1g 75 bd 24px",
                Text = line,
                InitCommand = function(s)
                    s:halign(0):xy(GUEST_TEXT_X, GUEST_TEXT_Y[i]):zoom(GUEST_TEXT_ZOOM)
                        :maxwidth(END_MAXW / GUEST_TEXT_ZOOM):diffuse(color("#FFFFFF"))
                        :shadowlength(2):shadowcolor(color("0,0,0,0.8"))
                end,
            }
        end
        t[#t+1] = guest
    end

    return t
end

function UpdateInternal(self, Player)
    local pn = (Player == PLAYER_1) and 1 or 2
    local seltext = self:GetChild('SelectedProfileText')
    local selectPlayerUID = self:GetChild('selectPlayerUID')
    local regionTextActor = self:GetChild('RegionText')
    local topper = self:GetChild('Topper')
    local headerIcon = topper and topper:GetChild('HeaderIcon')
    local singleDanSprite = self:GetChild('SingleDanSprite')
    local doubleDanSprite = self:GetChild('DoubleDanSprite')
    local leagueIcon = self:GetChild('LeagueIcon')
    local leagueSort = self:GetChild('LeagueSort')

    local profile = PROFILEMAN:GetProfile(Player)
    
    if profile then
        local selPlayerUID = profile:GetGUID()
        if selectPlayerUID and selPlayerUID then
            selectPlayerUID:settext(string.upper(string.sub(selPlayerUID,1,4).."-"..string.sub(selPlayerUID,5,8)))
        end
        if seltext then
            seltext:settext(profile:GetDisplayName())
        end

        local pData = nil
        local profileID = nil
        local numProfiles = PROFILEMAN:GetNumLocalProfiles()
        for i = 0, numProfiles - 1 do
            local id = PROFILEMAN:GetLocalProfileIDFromIndex(i)
            local pObj = PROFILEMAN:GetLocalProfileFromIndex(i)
            if pObj and profile:GetGUID() == pObj:GetGUID() then
                profileID = id
                break
            end
        end

        if profileID and type(LoadDDRProfileDataByProfileID) == "function" then
            pData = LoadDDRProfileDataByProfileID(profileID)
        elseif type(LoadDDRProfileData) == "function" then
            pData = LoadDDRProfileData(Player)
        end

        local bplVal = "0"
        local areaID = 0
        local leagueVal = ""
        local sDanVal = ""
        local dDanVal = ""

        if pData then
            if pData.BPL then bplVal = tostring(pData.BPL) end
            -- エリアはキー文字列。tonumber すると nil になるので生のまま渡す(→ docs/game-setting.md)
            if pData.Area then areaID = pData.Area end
            if pData.League then leagueVal = tostring(pData.League) end
            if pData.SingleDan then sDanVal = tostring(pData.SingleDan) end
            if pData.DoubleDan then dDanVal = tostring(pData.DoubleDan) end
        end

        local regionText = ""
        -- IMPORTANT: 狭い場所なので**略称**を使う(→ ScreenSelectProfile overlay.lua と同じ理由)
        if type(GetAreaShortName) == "function" then
            regionText = GetAreaShortName(areaID) or ""
        end

        if regionTextActor then
            if regionText ~= "" then
                regionTextActor:settext(regionText)
                ApplyAreaTextLayout(regionTextActor, regionText)
                regionTextActor:visible(true)
            else
                regionTextActor:visible(false)
            end
        end

        BplPath[Player] = nil
        do
            local imgPath = THEME:GetPathG("","BPL/" .. bplVal .. ".png", true)
            if bplVal ~= "" and bplVal ~= "0" and imgPath and imgPath ~= "" and FILEMAN and FILEMAN:DoesFileExist(imgPath) then
                BplPath[Player] = imgPath
            end
        end
        if headerIcon and not LOGOUT_FLOW then
            local imgPath = THEME:GetPathG("","BPL/" .. bplVal .. ".png", true)
            if bplVal ~= "" and bplVal ~= "0" and imgPath and FILEMAN and FILEMAN:DoesFileExist(imgPath) then
                headerIcon:Load(imgPath)
                headerIcon:y(UPPER_ICON_Y):zoom(UPPER_BPL_ZOOM)
                -- ログイン画面と同じ両端フェード(画像幅に対して 10px 相当)
                local w = headerIcon:GetWidth()
                if w and w > 0 then headerIcon:fadeleft(UPPER_BPL_FADE_PX / w):faderight(UPPER_BPL_FADE_PX / w) end
            else
                if Player == PLAYER_1 then
                    headerIcon:Load(THEME:GetPathG("","ScreenSelectProfile/P1"))
                else
                    headerIcon:Load(THEME:GetPathG("","ScreenSelectProfile/P2"))
                end
                headerIcon:y(UPPER_ICON_Y):zoom(1):fadeleft(0):faderight(0)
            end
            headerIcon:visible(true)
        end

        if singleDanSprite then
            local danFile = GetDanFileName(sDanVal)
            local langDir = GetDanLanguageDir()
            local path = ""
            if danFile then
                path = THEME:GetPathG("", "ScreenSelectProfile/Dan/" .. langDir .. "/" .. danFile, true)
            end
            if path ~= "" then
                singleDanSprite:playcommand("SetDan", { Path = path, DanFile = danFile, Language = langDir }):zoom(1)
            else
                singleDanSprite:playcommand("SetDan", { Path = THEME:GetPathG("", "ScreenSelectProfile/icon_none") }):zoom(1)
            end
            singleDanSprite:visible(true)
        end

        if doubleDanSprite then
            local danFile = GetDanFileName(dDanVal)
            local langDir = GetDanLanguageDir()
            local path = ""
            if danFile then
                path = THEME:GetPathG("", "ScreenSelectProfile/Dan/" .. langDir .. "/" .. danFile, true)
            end
            if path ~= "" then
                doubleDanSprite:playcommand("SetDan", { Path = path, DanFile = danFile, Language = langDir }):zoom(1)
            else
                doubleDanSprite:playcommand("SetDan", { Path = THEME:GetPathG("", "ScreenSelectProfile/icon_none") }):zoom(1)
            end
            doubleDanSprite:visible(true)
        end

        if leagueIcon then
            local prefix = GetLeaguePrefix(leagueVal)
            local path = ""
            if prefix then
                path = THEME:GetPathG("", "ScreenSelectProfile/" .. prefix .. "icon", true)
            end
            if path ~= "" then
                leagueIcon:Load(path):zoom(0.3):x(43)
            else
                leagueIcon:Load(THEME:GetPathG("", "ScreenSelectProfile/icon_none")):zoom(1):x(98)
            end
            leagueIcon:visible(true)
        end

        if leagueSort then
            local prefix = GetLeaguePrefix(leagueVal)
            local path = ""
            if prefix then
                path = THEME:GetPathG("", "ScreenSelectProfile/" .. prefix .. "sort", true)
            end
            if path ~= "" then
                leagueSort:Load(path)
                leagueSort:visible(true)
            else
                leagueSort:visible(false)
            end
        end
    end
end

local function EnabledPlayers()
    local out = {}
    for _, pn in ipairs({ PLAYER_1, PLAYER_2 }) do
        if GAMESTATE:IsPlayerEnabled(pn) then out[#out + 1] = pn end
    end
    return out
end

local function OpenPlayers()
    local out = {}
    for _, pn in ipairs(EnabledPlayers()) do
        if Phase[pn] and Phase[pn] ~= "closed" then out[#out + 1] = pn end
    end
    return out
end

-- 達成通知の後も情報は残し、決定または10秒経過を待つ。
local function GoInfo(root, pn)
    Phase[pn] = "info"
    AdvanceOpen[pn] = nil
    LogoutTrace(ToEnumShortString(pn) .. " -> プロファイル情報の確認")
end

-- ④ 情報を消してカードリーダー一式 +「ゲームが終了しました。」(そのプレイヤーだけ)
local function GoEnd(root, pn)
    DDRSideSound.Play('Profile','Start',pn)
    Phase[pn] = "end"
    AdvanceOpen[pn] = nil
    MESSAGEMAN:Broadcast("LogoutInfoHide", { Player = pn })
    local panel = root:GetChild('LeagueAdvance' .. ToEnumShortString(pn))
    if panel then panel:playcommand('LeagueClose') end
    MESSAGEMAN:Broadcast("LogoutEndShow", { Player = pn })
    LogoutTrace(ToEnumShortString(pn) .. " -> ゲーム終了の表示")
end

-- そのプレイヤーの枠を閉じる。全員閉じたら次の画面へ
local function ClosePlayer(root, pn, why)
    DDRSideSound.Play('Profile','Start',pn)
    Phase[pn] = "closed"
    local frame = root:GetChild(ToEnumShortString(pn) .. 'Frame')
    if frame then frame:playcommand('Off') end
    local panel = root:GetChild('LeagueAdvance' .. ToEnumShortString(pn))
    if panel then panel:playcommand('LeagueClose') end
    LogoutTrace(ToEnumShortString(pn) .. " の枠を閉じる(" .. why .. ")")
    if #OpenPlayers() == 0 then
        if Leaving then return end
        Leaving = true
        LogoutTrace("全員閉じた -> 次の画面へ")
        local top = SCREENMAN:GetTopScreen()
        if top then top:StartTransitioningScreen("SM_GoToNextScreen") end
    end
end

local function CloseAdvance(root, pn, why)
    local d = AdvanceOpen[pn]
    if not d or d.closingAt then return end
    d.closingAt = GetTimeSinceStart() + LEAGUE_CLOSE_SECONDS
    DDRSideSound.Play('Profile','Start',pn)
    Phase[pn] = "advanceclosing"
    local panel = root:GetChild('LeagueAdvance' .. ToEnumShortString(pn))
    if panel then panel:playcommand('LeagueClose') end
    LogoutTrace(ToEnumShortString(pn) .. " ボーダー達成を閉じる(" .. why .. ")")
end

local function SavedNoticeDone(root, pn)
    -- 突破を先に判定してから精算。結果発表は次回ログインへ残す。
    local crossed
    if type(LeagueAdvanceCrossed) == "function" then
        local ok, d = pcall(LeagueAdvanceCrossed, pn)
        if ok and type(d) == "table" then crossed = d end
    end
    if type(LeagueProfileIDForPlayer) == "function" and type(LeagueSettleForProfileID) == "function" then
        local ok, id = pcall(LeagueProfileIDForPlayer, pn)
        if ok and id and id ~= "" then pcall(LeagueSettleForProfileID, id) end
    end
    local panel = root:GetChild('LeagueAdvance' .. ToEnumShortString(pn))
    if crossed and panel then
        local fullyOpenAt = GetTimeSinceStart() + LEAGUE_OPEN_SECONDS
        Phase[pn] = "advance"
        AdvanceOpen[pn] = { readyAt = fullyOpenAt + LEAGUE_MIN_DISPLAY,
            autoCloseAt = fullyOpenAt + LEAGUE_DISPLAY_SECONDS }
        panel:playcommand('LeagueShow', { d = crossed })
        MESSAGEMAN:Broadcast("LoginNotice",{Player=pn})
        LogoutTrace(ToEnumShortString(pn) .. " ボーダー達成表示 minimum=" .. LEAGUE_MIN_DISPLAY .. " auto=" .. LEAGUE_DISPLAY_SECONDS)
    else
        GoInfo(root, pn)
    end
end

local x = Def.ActorFrame{
    InitCommand = function(self)
        ConnectPending, BplPath, Phase, GuestP, AdvanceOpen = {}, {}, {}, {}, {}
        ProfileStartPlayed = {}
        Leaving = false
        for _, pn in ipairs(EnabledPlayers()) do
            GuestP[pn] = LOGOUT_FLOW and type(IsGuestPlayer) == "function" and IsGuestPlayer(pn) or false
            if GuestP[pn] then
                Phase[pn] = "guest"
            else
                Phase[pn] = LOGOUT_FLOW and "connect" or "info"
                ConnectPending[pn] = true
            end
            LogoutTrace(ToEnumShortString(pn) .. " phase=" .. Phase[pn])
        end
    end,
    -- IMPORTANT: この画面(ScreenSplash)には Code メッセージが来ない(2026-09-19 実機: 通信完了後に Start が
    --   1 度も届かず操作不能)。旧来の Start はエンジンの AllowStartToSkip が処理していただけ。
    --   → 子の LogoutInput が AddInputCallback で Start を拾って LogoutStart を呼ぶ。
    -- 2026-09-27: 押したプレイヤーの枠だけを進める(params.pn)。
    LogoutStartCommand = function(self, params)
        local top = SCREENMAN:GetTopScreen()
        if not top or Leaving then return end
        if not LOGOUT_FLOW then
            -- 従来: エンジン(AllowStartToSkip)が進める
            MESSAGEMAN:Broadcast("StartButton",{Player=params and params.pn})
            return
        end
        local pn = params and params.pn
        if not pn then pn = OpenPlayers()[1] end
        if not pn or not Phase[pn] or Phase[pn] == "closed" then return end
        local ph = Phase[pn]
        if AdvanceInputBlocked(pn) then return end
        if ph == "advance" then
            MESSAGEMAN:Broadcast("StartButton",{Player=pn})
            CloseAdvance(self, pn, "決定")
        elseif ph == "info" then
            MESSAGEMAN:Broadcast("StartButton",{Player=pn})
            GoEnd(self, pn)
        elseif ph == "end" or ph == "guest" then
            MESSAGEMAN:Broadcast("StartButton",{Player=pn})
            ClosePlayer(self, pn, "決定")
        end
        -- "connect"(通信中)は受け付けない
    end,
    LogoutTimeoutCommand = function(self, params)
        if Leaving then return end
        local pn = params.pn
        local ph = Phase[pn]
        LogoutTrace(ToEnumShortString(pn) .. " タイマー時間切れ phase=" .. tostring(ph))
        if ph == "info" then
            GoEnd(self, pn)
        elseif ph == "guest" or ph == "end" then
            ClosePlayer(self, pn, "時間切れ")
        end
    end,
    LogoutConnectDoneMessageCommand = function(self, params)
        local pn = params and params.Player
        if pn then ConnectPending[pn] = nil end
        if pn and Phase[pn] == "connect" then
            Phase[pn] = "save"
            LogoutTrace(ToEnumShortString(pn) .. " ピンク色の保存完了表示開始")
        end
    end,
    LogoutSavedShownMessageCommand = function(self, params)
        local pn = params and params.Player
        if pn and Phase[pn] == "save" then
            LogoutTrace(ToEnumShortString(pn) .. " ピンク色の保存完了表示終了")
            SavedNoticeDone(self, pn)
        end
    end,

}
-- Start の受け口(Code メッセージが来ない画面なので入力コールバックで拾う)
x[#x+1] = Def.ActorFrame {
    Name = 'LogoutInput',
    OnCommand = function(self)
        if not LOGOUT_FLOW then return end
        local root = self:GetParent()
        local ok, err = pcall(function()
            SCREENMAN:GetTopScreen():AddInputCallback(function(event)
                if not event or event.type ~= "InputEventType_FirstPress" then return end
                if event.GameButton == "Start" or event.button == "Center" then
                    root:playcommand("LogoutStart", { pn = event.PlayerNumber })
                end
            end)
        end)
        LogoutTrace("入力の受け口 ok=" .. tostring(ok) .. (ok and "" or (" " .. tostring(err))))
    end,
}
-- ログインと同じフレームと数字。各側の段階が変わったときだけ持ち時間を設定する。
local function LogoutTimer(pn)
    return Def.ActorFrame {
        Name = "LogoutTimer" .. ToEnumShortString(pn),
        InitCommand = function(s) s:xy(TIMER_X[pn], SCREEN_TOP + 37):draworder(999):visible(false) end,
        OnCommand = function(s)
            if not LOGOUT_FLOW or not PREFSMAN:GetPreference("MenuTimer") then return end
            local root = s:GetParent()
            local phase, deadline, shown
            s:SetUpdateFunction(function()
                local current = Phase[pn]
                if Leaving or (current ~= "info" and current ~= "end" and current ~= "guest") then
                    if phase then s:visible(false) end
                    phase, deadline, shown = nil, nil, nil
                    return
                end
                local now = GetTimeSinceStart()
                if current ~= phase then
                    phase, deadline, shown = current, now + LOGOUT_REMAIN_SECONDS, nil
                    s:visible(true)
                    LogoutTrace(ToEnumShortString(pn) .. " タイマー開始 phase=" .. current)
                end
                local remaining = math.max(0, deadline - now)
                MenuTimerSetVisualTime(s, remaining)
                local seconds = math.ceil(remaining)
                if shown ~= seconds then
                    shown = seconds
                    if seconds >= 1 and seconds <= 5 then DDRSideSound.Play("MenuTimer","tick",pn) end
                end
                if seconds == 0 then
                    s:visible(false)
                    root:playcommand("LogoutTimeout", { pn = pn })
                end
            end)
        end,
        OffCommand = function(s) s:visible(false) end,
        MenuTimerVisual(),
    }
end

for _, pn in ipairs(EnabledPlayers()) do x[#x+1] = LogoutTimer(pn) end

-- 通信中の退場と同時に Profile Start。
x[#x+1] = Def.Actor {

    ProfileStartSoundMessageCommand = function(s,p) DDRSideSound.Play("Profile","Start",p) end,
}
-- 決定の音(従来はエンジンの決定音に任せていた。Start をテーマで握るので自分で鳴らす)
x[#x+1] = Def.Actor {

    StartButtonMessageCommand = function(s,p) if LOGOUT_FLOW then DDRSideSound.Play("Common","start",p) end end,
}
-- カードリーダー一式の出現音(ログイン画面と同じ Profile Load。2026-09-19 ユーザー指定)
x[#x+1] = Def.Actor {

    PassReaderSoundMessageCommand = function(s,p) DDRSideSound.Play("","Profile Load",p) end,
}

if GAMESTATE:IsPlayerEnabled(PLAYER_1) then
    x[#x+1] = Def.ActorFrame {
        Name = 'P1Frame',
        InitCommand=cmd(x,SCREEN_CENTER_X-214;y,SCREEN_CENTER_Y+9;zoom,0.667),
        OnCommand=function(self)
            UpdateInternal(self, PLAYER_1)
        end,
        OffCommand=cmd(),
        children = LoadPlayerStuff(PLAYER_1)
    }
end

if GAMESTATE:IsPlayerEnabled(PLAYER_2) then
    x[#x+1] = Def.ActorFrame {
        Name = 'P2Frame',
        InitCommand=cmd(x,SCREEN_CENTER_X+214;y,SCREEN_CENTER_Y+9;zoom,0.667),
        OnCommand=function(self)
            UpdateInternal(self, PLAYER_2)
        end,
        OffCommand=cmd(),
        children = LoadPlayerStuff(PLAYER_2)
    }
end

-- 保存通知の完了から各プレイヤー独立で表示。最低1秒、完全表示5秒で自動退場。
x[#x+1] = Def.Actor{

    LoginNoticeMessageCommand = function(s,p) DDRSideSound.Play("Login","notice",p) end,
}
x[#x+1] = Def.ActorFrame{
    Name = 'LeagueAdvanceGate',
    InitCommand = function(self)
        self:SetUpdateFunction(function()
            if Leaving then return end
            local root = self:GetParent()
            local now = GetTimeSinceStart()
            for _, pn in ipairs(EnabledPlayers()) do
                local d = AdvanceOpen[pn]
                if d then
                    if d.closingAt then
                        if now >= d.closingAt then GoInfo(root, pn) end
                    elseif now >= d.autoCloseAt then
                        CloseAdvance(root, pn, "5秒経過")
                    end
                end
            end
        end)
    end,
}

-- IMPORTANT: 位置と zoom は **P1Frame / P2Frame と同じ値**にすること
--   (パネルはプロファイルのフレームと丸ごと入れ替わる大きさで作ってある)。
-- IMPORTANT: **InitCommand を `..{}` で付けてはいけない**(`..` は上書きで、
--   パネル側の初期化が丸ごと死ぬ)。位置・大きさ・描画順は引数で渡す。
x[#x+1] = LoadActor(THEME:GetPathB("", "_LeagueAdvancePanel"), PLAYER_1,
    { x = SCREEN_CENTER_X - 214, y = SCREEN_CENTER_Y + 9, zoom = 0.667, draworder = 200, opensec = LEAGUE_OPEN_SECONDS })..{
    Name = 'LeagueAdvanceP1',
}
x[#x+1] = LoadActor(THEME:GetPathB("", "_LeagueAdvancePanel"), PLAYER_2,
    { x = SCREEN_CENTER_X + 214, y = SCREEN_CENTER_Y + 9, zoom = 0.667, draworder = 200, opensec = LEAGUE_OPEN_SECONDS })..{
    Name = 'LeagueAdvanceP2',
}

return x
