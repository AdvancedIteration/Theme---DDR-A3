-- 通信中(Connecting)のウィンドウ。ログイン画面とログアウト画面で使う汎用部品(2026-09-18 ユーザー指定)。
--
-- 使い方:
--   LoadActor(THEME:GetPathB("", "_Connecting"), {
--       x = 0, y = 12, zoom = 1,               -- 親フレームの中の位置
--       onReveal = function() ... end,          -- ⑤ 他の情報をフェードインさせる合図
--       onVerify = function() ... end,          -- ⑦ 「確認しました。」が出る瞬間(音を鳴らす等)
--       noVerify = true,                        -- 「確認しました。」を出さない(onVerify / onDone は呼ぶ)
--       hold = true,                            -- 自動終了せずConnectAbortまで通信中を表示(登録待機用)
--       onDone   = function() ... end,          -- ⑦ 「確認しました。」が退場し終えた
--   })..{ Name = "Connecting" }
--   actor:playcommand("ConnectPlay")   -- 開始(途中からでも頭から)
--   actor:playcommand("ConnectAbort")  -- 中断(即座に消す。コールバックは呼ばない)
--   actor:playcommand("ConnectClose")  -- 縦に閉じる(コールバックは呼ばない)
--
-- 流れ(本家の参考画像「通信中」= 検証/Login/参考画像通信中.png):
--   ① ウィンドウがプロファイルのフレーム類と同じ縦の開き方で出る(IN_SEC)
--   ② 同時にアイコン + 「通信中」+ 下の行に「しばらくお待ちください。」(白・1 サイズ小さい)
--   ③ アイコンの 4 つの ■ を light が反時計回りに 1 つずつ移る(LIGHT_STEP 秒ごと)
--   ④ 文字の輪郭に沿う緑の発光を左→右へ(BRIGHT_STEP 秒間隔、1拍休止)
--   ⑤ REVEAL_AT 秒後に onReveal(呼び出し側が REVEAL_SEC でフェードイン)
--   ⑥ フェードインが終わったらウィンドウが退場(OUT_SEC)
--   ⑦ すぐにウィンドウが出て「確認しました。」(onVerify)→ VERIFY_HOLD 秒 → 退場 → onDone
-- IMPORTANT: 繰り返しアニメーション(③④)はタイミング次第で 1 周しきらないことがある(ユーザー了承)。
-- IMPORTANT: 状態はこのファイルの local。LoadActor ごとにチャンクが実行されるので呼び出しごとに独立する。
-- IMPORTANT: 素材の座標は参考画像(1280x720)の実測。1280 基準の画像をそのまま親のローカル(= 853 基準 x 1/0.667)に置くと等倍になる。
-- 言語: 日本語 / 韓国語は「通 信 中」「통 신 중」を 1 文字ずつ並べる。英語は「Connecting...」。
--   韓国語の字形は Common default 経由の _korean 24px(Noto Sans Mono CJK KR Regular)に落ちる(太字ではない)。

local opts = ... or {}

-- ===== 調整値 =====
local IN_SEC       = opts.inSeconds or 0.1
local OUT_SEC      = opts.outSeconds or 0.1
local REVEAL_AT    = 0.6    -- ウィンドウが出てから onReveal まで
local REVEAL_SEC   = 0.3    -- 呼び出し側のフェードイン時間(この後に ⑥)
local VERIFY_HOLD  = 0.8
local LIGHT_STEP   = 1 / 6
local BRIGHT_STEP  = 1 / 3
local BRIGHT_PAUSE = 1 / 3 -- reference: three glyph pulses, then one empty beat
local BRIGHT_ATTACK = 2 / 30
local BRIGHT_HOLD   = 2 / 30
local BRIGHT_DECAY  = 5 / 30

-- 2026-09-19: 最初の位置(上寄り)に戻した。本家は下の行に「しばらくお待ちください。」があるため(ユーザー確認)。
--   参考画像の実測: ウィンドウ中心 y 384 / 「通信中」y 367(-17)/「しばらく…」y 404(+20)
local ICON_X, ICON_Y = -62, -17
local LIGHT_D        = 7             -- baseicon(30x30)の ■ の中心は ±7
local TEXT_Y         = -18
local CHAR_PITCH     = 29            -- 「通 信 中」の文字間(中心どうし)
local TEXT_CX        = 20            -- 3 文字の中心
-- 2026-09-18: 2 段小さく(ユーザー指定。旧 1.45 / 1.25)。_helveticaneuelt w1g 75 bd 24px の漢字は 21px
local TEXT_ZOOM_JP   = 1.19
local TEXT_ZOOM_EN   = 1.0
-- 2 行目「しばらくお待ちください。」: 白・1 サイズ小さい(2026-09-19 ユーザー指定)
local WAIT_Y         = 20
local WAIT_ZOOM_JP   = 1.0
local WAIT_ZOOM_EN   = 0.85
local WAIT_MAXW      = 400           -- ウィンドウ 440 の内側(ズーム後の幅)
local TEXT_COLOR     = color("#39FF3A")
local VERIFY_COLOR   = color("#FFFFFF")
local WAIT_COLOR     = color("#FFFFFF")
local STROKE_COLOR   = color("#0A2A0A")
local FONT           = "_helveticaneuelt w1g 75 bd 24px"
local IMG            = "_shared/connecting/"

-- 文言(言語ごと)。韓国語は 2026-09-19 に追加(英語へのフォールバックをやめた)
local TEXTS = {
    jp  = { chars = { "通", "信", "中" }, wait = "しばらくお待ちください。", verify = "確認しました。" },
    kor = { chars = { "통", "신", "중" }, wait = "잠시만 기다려 주십시오.",  verify = "확인되었습니다." },
    en  = { en = "Connecting...",         wait = "Please wait a moment.",    verify = "Verified." },
}
local function LangKey()
    local l = (type(Language) == "function") and Language() or "jp_"
    if l == "kor_" then return "kor" end
    if l == "en_" then return "en" end
    return "jp"
end
local LANG = opts.language or LangKey() -- 常駐する登録用前面レイヤーだけ表示時に言語別部品を選ぶ。
local TX = TEXTS[LANG]
-- 3 文字を 1 文字ずつ並べる言語か(日本語・韓国語)
local function UsesChars() return TX.chars ~= nil end

-- 英語は「Connecting...」が長くアイコンと重なるので、アイコンを左へ寄せ文字を左ぞろえにする
-- (2026-09-18 ユーザー指摘)。bright は文字の上を 3 か所。
local EN_ICON_X   = -100
local EN_TEXT_X   = -76     -- 文字の左端
local EN_BRIGHT_X = { -40, 10, 60 }
if not UsesChars() then ICON_X = EN_ICON_X end
local function BrightX(i)   -- i = 0..2
    if UsesChars() then return TEXT_CX + (i - 1) * CHAR_PITCH end
    return EN_BRIGHT_X[i + 1]
end

-- 反時計回り(画面は y が下向き): 右上 → 左上 → 左下 → 右下
local LIGHT_POS = { {-LIGHT_D,-LIGHT_D}, {-LIGHT_D,LIGHT_D}, {LIGHT_D,LIGHT_D}, {LIGHT_D,-LIGHT_D} }

local running, t = false, 0
local lastLight = -1
local refs = {}

-- Reference video: the glyph itself blooms green (no rectangular light over it).
-- 30 fps: approximately ten frames per character and forty frames per cycle.
local function UpdateBright()
    local phase = t % (BRIGHT_STEP * 3 + BRIGHT_PAUSE)
    local bi = phase < BRIGHT_STEP * 3 and math.floor(phase / BRIGHT_STEP) or -1
    local alpha = 0
    if bi >= 0 then
        local age = phase - bi * BRIGHT_STEP
        if age < BRIGHT_ATTACK then alpha = age / BRIGHT_ATTACK
        elseif age < BRIGHT_ATTACK + BRIGHT_HOLD then alpha = 1
        elseif age < BRIGHT_ATTACK + BRIGHT_HOLD + BRIGHT_DECAY then
            alpha = 1 - (age - BRIGHT_ATTACK - BRIGHT_HOLD) / BRIGHT_DECAY
        end
    end
    alpha = alpha * alpha * (3 - 2 * alpha)
    for i=1,3 do
        local a = bi == i-1 and alpha or 0
        if refs['halo'..i] then refs['halo'..i]:diffusealpha(a) end
        if refs['c'..i] then refs['c'..i]:glow({0.05,1,0.05,a*.72}) end
    end
end

local function Styled(s, col)
    s:diffuse(col):strokecolor(STROKE_COLOR):shadowlength(2):shadowcolor(color("0,0,0,0.8"))
end

local function SetPhase(verify)
    if refs.icon then refs.icon:visible(not verify) end
    if refs.light then refs.light:visible(not verify) end
    for i=1,3 do if refs["halo"..i] then refs["halo"..i]:visible(not verify) end end
    for i = 1, 3 do if refs["c"..i] then refs["c"..i]:visible(not verify and UsesChars()) end end
    if refs.en then refs.en:visible(not verify and not UsesChars()) end
    if refs.wait then refs.wait:visible(not verify) end
    if refs.verify then refs.verify:visible(verify) end
end

local root = Def.ActorFrame {
    InitCommand = function(s)
        s:xy(opts.x or 0, opts.y or 0):zoom(opts.zoom or 1):zoomy(0):visible(false)
        if opts.draworder then s:draworder(opts.draworder) end
        running, t, lastLight = false, 0, -1
        s:SetUpdateFunction(function(self, dt)
            if not running then return end
            t = t + (dt or 0)
            local li = math.floor(t / LIGHT_STEP) % 4
            if li ~= lastLight and refs.light then
                lastLight = li
                local p = LIGHT_POS[li + 1]
                refs.light:xy(ICON_X + p[1], ICON_Y + p[2])
            end
            UpdateBright()
        end)
    end,
    ConnectPlayCommand = function(s)
        s:stoptweening():visible(true):zoomy(0)
        running, t, lastLight = true, 0, -1
        SetPhase(false)
        UpdateBright()
        s:linear(IN_SEC):zoomy(opts.zoom or 1)
        if not opts.hold then s:sleep(REVEAL_AT):queuecommand("ConnectReveal") end
    end,
    ConnectRevealCommand = function(s)
        if type(opts.onReveal) == "function" then pcall(opts.onReveal) end
        s:sleep(REVEAL_SEC):linear(OUT_SEC):zoomy(0):queuecommand("ConnectVerify")
    end,
    ConnectVerifyCommand = function(s)
        running = false
        if type(opts.onVerify) == "function" then pcall(opts.onVerify) end
        -- opts.noVerify: 「確認しました。」を出さずに終える(ログイン画面。2026-09-20 ユーザー指定)
        if opts.noVerify then
            s:queuecommand("ConnectDone")
            return
        end
        SetPhase(true)
        s:linear(IN_SEC):zoomy(opts.zoom or 1):sleep(opts.verifyHold or VERIFY_HOLD):linear(OUT_SEC):zoomy(0):queuecommand("ConnectDone")
    end,
    ConnectDoneCommand = function(s)
        s:visible(false)
        if type(opts.onDone) == "function" then pcall(opts.onDone) end
    end,
    ConnectAbortCommand = function(s)
        running = false
        s:stoptweening():zoomy(0):visible(false)
    end,
    ConnectCloseCommand = function(s)
        s:stoptweening():linear(OUT_SEC):zoomy(0):queuecommand("ConnectClosed")
    end,
    ConnectClosedCommand = function(s)
        running = false
        s:visible(false)
    end,

    Def.Sprite { Texture = THEME:GetPathG("", IMG .. "window.png") },
    Def.Sprite {
        Texture = THEME:GetPathG("", IMG .. "baseicon.png"),
        InitCommand = function(s) refs.icon = s; s:xy(ICON_X, ICON_Y) end,
    },
    Def.Sprite {
        Texture = THEME:GetPathG("", IMG .. "light.png"),
        InitCommand = function(s) refs.light = s; s:xy(ICON_X + LIGHT_D, ICON_Y - LIGHT_D) end,
    },
}

-- 「通 信 中」/「통 신 중」は 1 文字ずつ(bright の位置と揃えるため)
local chars = TX.chars or { "", "", "" }
for i = 1, 3 do
    root[#root + 1] = Def.BitmapText {
        Font = FONT, Text = chars[i],
        InitCommand = function(s)
            refs["c"..i] = s
            s:xy(TEXT_CX + (i - 2) * CHAR_PITCH, TEXT_Y):zoom(TEXT_ZOOM_JP)
            Styled(s, TEXT_COLOR)
        end,
    }
end
root[#root + 1] = Def.BitmapText {
    Font = FONT, Text = TEXTS.en.en,
    InitCommand = function(s)
        refs.en = s
        s:halign(0):xy(EN_TEXT_X, TEXT_Y):zoom(TEXT_ZOOM_EN):maxwidth(260 / TEXT_ZOOM_EN)
        Styled(s, TEXT_COLOR)
    end,
}
-- 2 行目「しばらくお待ちください。」(ウィンドウの中央ぞろえ)
root[#root + 1] = Def.BitmapText {
    Font = FONT, Text = TX.wait,
    InitCommand = function(s)
        refs.wait = s
        local z = UsesChars() and WAIT_ZOOM_JP or WAIT_ZOOM_EN
        s:xy(0, WAIT_Y):zoom(z):maxwidth(WAIT_MAXW / z)
        Styled(s, WAIT_COLOR)
    end,
}
-- Glyph-shaped green bloom. Offset low-opacity copies soften the outline;
-- unlike bright.png this never paints a solid rectangle across the letters.
for i=1,3 do
    local index=i
    local halo=Def.ActorFrame {
        InitCommand=function(s) refs['halo'..index]=s; s:diffusealpha(0) end,
    }
    -- Soft concentric falloff: a bright core plus a wide, faint green aura.
    -- Keep the timing unchanged; only the bloom radius and intensity change.
    local offsets={{0,0,.30}}
    for _,ring in ipairs({{2,8,.065},{4.5,12,.028},{7.5,16,.012}}) do
        for j=0,ring[2]-1 do
            local angle=j*2*math.pi/ring[2]
            offsets[#offsets+1]={math.cos(angle)*ring[1],math.sin(angle)*ring[1],ring[3]}
        end
    end
    for _,offset in ipairs(offsets) do
        local dx,dy,opacity=offset[1],offset[2],offset[3]
        halo[#halo+1]=Def.BitmapText {
            Font=FONT, Text=UsesChars() and chars[index] or TEXTS.en.en,
            InitCommand=function(s)
                s:blend('BlendMode_Add'):diffuse({.02,1,.02,opacity}):shadowlength(0)
                if UsesChars() then
                    s:xy(BrightX(index-1)+dx,TEXT_Y+dy):zoom(TEXT_ZOOM_JP)
                else
                    s:halign(0):xy(EN_TEXT_X+dx,TEXT_Y+dy):zoom(TEXT_ZOOM_EN):maxwidth(260/TEXT_ZOOM_EN)
                        :cropleft((index-1)/3):cropright((3-index)/3)
                end
            end,
        }
    end
    root[#root+1]=halo
end
root[#root + 1] = Def.BitmapText {
    Font = FONT,
    InitCommand = function(s)
        refs.verify = s
        s:settext(opts.verifyText or TX.verify):zoom(TEXT_ZOOM_EN):maxwidth(WAIT_MAXW / TEXT_ZOOM_EN):visible(false)
        Styled(s, VERIFY_COLOR)
    end,
}

return root
