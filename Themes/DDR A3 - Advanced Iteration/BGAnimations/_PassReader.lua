-- e-amusement pass のカードリーダー一式(reader_p1/p2 + passhere + ▶ + eamucircle + ghostpass)。
-- ログイン画面の [A](かざしてください)とログアウト画面(ゲームが終了しました)で共用する(2026-09-19)。
--
-- 使い方:
--   LoadActor(THEME:GetPathB("", "_PassReader"), {
--       pn = 1,                 -- 1 / 2(reader_p1 / p2)
--       waiting = true,         -- 上の「e-amusement pass をお持ちの方は…」画像を出すか(ログインだけ)
--       readerDelay = 0.3,      -- PassShow { animate = true } から reader が開き始めるまで
--   })..{ Name = "PassRead" }
--   actor:playcommand("PassShow", { animate = true|false })
--   actor:playcommand("PassHide")
-- reader が開き始める瞬間に MESSAGEMAN:Broadcast("PassReaderSound") を送る(Profile Load の音は受け手が鳴らす)。
--
-- 出現の順(2026-09-18 ユーザー指定):
--   ① reader(0.1 秒、フレーム類と同じ縦の開き)→ ② 説明文(フェード 0.2)
--   → ③ passhere / eamucircle(50% から広がる)/ ▶ / ghostpass(フェード 0.1)
--   ④ ▶ は 7px を往復し続ける ⑤ ghostpass は透明度 50%〜100% を繰り返す
-- 座標はフレームのローカル(= 画面 px / 0.667。参考画像英語の実測)。ログアウトの本家画面(2026-09-19)も
--   reader・円の位置はログインと同じ(±5px)だったので共通の値を使う。
-- IMPORTANT: 説明文の画像は <言語>_waiting.png。**韓国語は kor_waiting.png があればそれ、無ければ en_**。
--   前方一致: `Login/kor_waiting` は `jp_` / `en_` と衝突しない。

local opts = ... or {}

local PASS_ZOOM        = 0.667
local PASS_READER_XY   = { -2, -73 }
local PASS_WAIT_XY     = { -185, -219 }   -- 左上基準
local PASS_WAIT_ZOOM   = 0.65
local PASS_HERE_XY     = { -1, -87 }
local PASS_ARROW_XY    = { 68, -87 }
local PASS_CIRCLE_XY   = { 124, -60 }
local PASS_CIRCLE_ZOOM = 0.62
local PASS_GHOST_XY    = { 124, -60 }
local PASS_SEC_READER  = 0.1
local PASS_SEC_WAIT    = 0.2
local PASS_SEC_ITEMS   = 0.1
local PASS_ARROW_PX    = 7      -- ▶ の往復幅(画面 px)
local PASS_ARROW_PERIOD = 0.8 / 1.5   -- 2026-09-20: 1.5 倍の速さに(ユーザー指定。旧 0.8)
local PASS_GHOST_MIN   = 0.5
local PASS_GHOST_PERIOD = 1.6

local P = "ScreenSelectProfile/Login/"
local pn = opts.pn or 1
-- Login and logout callers opt into the WHITE cabinet layout.
local white = opts.whiteLayout == true and Model() == "blue_"
local side = pn == 1 and 1 or -1
if white then
    PASS_READER_XY = { -5 * side, -77 }
    PASS_WAIT_XY = { -171, -215 }
    PASS_HERE_XY = { -97 * side, -42.333333 }
    PASS_ARROW_XY = { -24 * side, -42.333333 }
    PASS_CIRCLE_XY = { 23 * side, -14.333333 }
    PASS_CIRCLE_ZOOM = 0.445
    PASS_GHOST_XY = { 23 * side, -14.333333 }
end
local useWaiting = opts.waiting ~= false
local requestedVisible = false
local function Suppressed()
    return type(opts.suppressed) == "function" and opts.suppressed() == true
end

local function WaitingPath()
    local l = (type(Language) == "function") and Language() or "jp_"
    if l == "kor_" then
        local k = THEME:GetPathG("", P .. "kor_waiting.png", true)
        if k and k ~= "" then return k end
    end
    return THEME:GetPathG("", P .. ((l == "jp_") and "jp_" or "en_") .. "waiting.png")
end

local function Item(delay, s, animate, finalFn)
    s:stoptweening()
    if animate then
        s:diffusealpha(0):sleep(delay)
        finalFn(s)
    else
        s:diffusealpha(1)
    end
end

local tReader = opts.readerDelay or 0.3
local tWait   = tReader + PASS_SEC_READER
-- 説明文を出さないときは reader の直後に ③
local tItems  = useWaiting and (tWait + PASS_SEC_WAIT) or tWait

local t = Def.ActorFrame {
    InitCommand = function(s)
        requestedVisible = false
        s:visible(false)
        if type(opts.suppressed) == "function" then
            s:SetUpdateFunction(function(self) self:visible(requestedVisible and not Suppressed()) end)
        end
    end,
    PassShowCommand = function(s) requestedVisible = true; s:visible(not Suppressed()) end,
    PassHideCommand = function(s) requestedVisible = false; s:stoptweening():visible(false) end,
    Def.Sprite {
        Texture = THEME:GetPathG("", P .. (white and "blue_reader.png" or ("reader_" .. ((pn == 1) and "p1" or "p2") .. ".png"))),
        InitCommand = function(s) s:xy(PASS_READER_XY[1], PASS_READER_XY[2]):zoom(PASS_ZOOM)
            if white then s:zoomx(-PASS_ZOOM * side) end
        end,
        PassSoundCommand = function(s) if not Suppressed() then MESSAGEMAN:Broadcast('PassReaderSound',{Player=pn}) end end,
        PassShowCommand = function(s, p)
            s:stoptweening()
            if p and p.animate then
                -- Profile Load は P1/P2 の画像(reader)の出現音(2026-09-18 ユーザー指定)
                s:zoomy(0):sleep(tReader):queuecommand('PassSound'):linear(PASS_SEC_READER):zoomy(PASS_ZOOM)
            else
                s:zoomy(PASS_ZOOM)
            end
        end,
    },
    Def.Sprite {
        Texture = WaitingPath(),
        Condition = useWaiting,
        InitCommand = function(s)
            s:halign(0):valign(0):xy(PASS_WAIT_XY[1], PASS_WAIT_XY[2]):zoom(PASS_WAIT_ZOOM)
        end,
        PassShowCommand = function(s, p)
            Item(tWait, s, p and p.animate, function(a) a:linear(PASS_SEC_WAIT):diffusealpha(1) end)
        end,
    },
    Def.Sprite {
        Texture = THEME:GetPathG("", P .. "passhere.png"),
        InitCommand = function(s) s:xy(PASS_HERE_XY[1], PASS_HERE_XY[2]):zoom(PASS_ZOOM) end,
        PassShowCommand = function(s, p)
            Item(tItems, s, p and p.animate, function(a) a:linear(PASS_SEC_ITEMS):diffusealpha(1) end)
        end,
    },
    Def.Sprite {
        Texture = THEME:GetPathG("", P .. "eamucircle.png"),
        InitCommand = function(s) s:xy(PASS_CIRCLE_XY[1], PASS_CIRCLE_XY[2]):zoom(PASS_CIRCLE_ZOOM) end,
        PassShowCommand = function(s, p)
            if p and p.animate then s:zoom(PASS_CIRCLE_ZOOM * 0.5) end
            Item(tItems, s, p and p.animate, function(a)
                a:linear(PASS_SEC_ITEMS):diffusealpha(1):zoom(PASS_CIRCLE_ZOOM)
            end)
            if not (p and p.animate) then s:zoom(PASS_CIRCLE_ZOOM) end
        end,
    },
    -- ④ ▶ の往復は内側の枠で(外側の tween と effect を分ける)
    Def.ActorFrame {
        InitCommand = function(s) s:xy(PASS_ARROW_XY[1], PASS_ARROW_XY[2]) end,
        Def.Sprite {
            Texture = THEME:GetPathG("", P .. "arrow.png"),
            InitCommand = function(s)
                -- bob は ±magnitude。7px 間 = 画面 ±3.5px = ローカル ±3.5/0.667
                s:zoom(PASS_ZOOM):zoomx(PASS_ZOOM * (white and side or 1)):bob():effectmagnitude(PASS_ARROW_PX / 2 / 0.667, 0, 0)
                    :effectperiod(PASS_ARROW_PERIOD)
            end,
            PassShowCommand = function(s, p)
                Item(tItems, s, p and p.animate, function(a) a:linear(PASS_SEC_ITEMS):diffusealpha(1) end)
            end,
        },
    },
    -- ⑤ ghostpass: フェードインは外側、透明度の往復は内側(diffuseshift)
    Def.ActorFrame {
        InitCommand = function(s) s:xy(PASS_GHOST_XY[1], PASS_GHOST_XY[2]) end,
        PassShowCommand = function(s, p)
            Item(tItems, s, p and p.animate, function(a) a:linear(PASS_SEC_ITEMS):diffusealpha(1) end)
        end,
        Def.Sprite {
            Texture = THEME:GetPathG("", P .. "ghostpass.png"),
            InitCommand = function(s)
                s:zoom(PASS_ZOOM):diffuseshift():effectperiod(PASS_GHOST_PERIOD)
                    :effectcolor1(color("1,1,1,1")):effectcolor2(color("1,1,1," .. PASS_GHOST_MIN))
            end,
        },
    },
}

if useWaiting then
    t[#t+1] = Def.BitmapText {
        Font = Language() == "kor_" and "Korean/_ddrkorean mixed 20px" or "_helveticaneuelt w1g 75 bd 24px",
        InitCommand = function(s)
            local l = Language()
            -- Anchor beneath the cabinet image, with the same gap in either color.
            local bottom=PASS_READER_XY[2] + (white and 443 or 444)*PASS_ZOOM/2
            local sizeOffset = -2 -- two sizes smaller; "one size up" changes this to -1.
            local z=(l == "kor_" and 1.05 or 0.9) + sizeOffset/(l == "kor_" and 20 or 24)
            s:halign(0):valign(0):xy(-185,bottom+12):zoom(z):maxwidth(370/z)
                :diffuse(color("#FFFFFF")):strokecolor(color("#000000")):shadowlength(1)
            s:settext(l == "jp_" and "e-AMUSEMENT PASSを\n使用すると、スコア等の情報を\n記録することができます。"
                or l == "kor_" and "e-amusement pass를 사용하면\n스코어 등의 플레이 데이터를\n저장할 수 있습니다."
                or "Using an e-amusement pass\nallows you to save score-related\ninformation.")
        end,
        PassShowCommand = function(s,p)
            Item(tWait,s,p and p.animate,function(a) a:linear(PASS_SEC_WAIT):diffusealpha(1) end)
        end,
    }
end

return t
