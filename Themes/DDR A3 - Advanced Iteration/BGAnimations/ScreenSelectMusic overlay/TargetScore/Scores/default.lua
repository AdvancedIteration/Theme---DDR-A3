-- TARGET_SCORE : ターゲットスコア枠(→ docs/rival-target.md)
--
-- 「行 = 描画スロット」「項目 = データ」に分けてある。
--   項目  : Scripts/06 TargetScore.lua の CollectTargetEntries(pn, 曲/コース, 譜面/Trail)。
--           自分 / 筐体内 1〜3 位 / RIVAL 1〜3 をスコアの高い順に並べた配列。
--   スロット: 7 個固定(SLOT_COUNT)。曲や難易度が変わるたびに項目を作り直し、
--           スロット i に entries[i] を流し込む(Fill)。余ったスロットは隠す。
--           行を動かすのではなく中身を入れ替えるので、トゥイーンの後始末が要らない。
--   カーソル: 行番号ではなく **項目の識別子**(self / machine:N / rival:<ID> / off)を持つ。
--           曲が変わって並びが変わっても、同じ項目を追いかける。
--
-- 背景は画像ではなく Def.Quad(ラベルが行ごとに違い、言語 3 × テーマ色 2 で画像だと 30 枚超になるため)。
-- ラベル箱の色は自己ベストとの比較(高い = 赤 / 同点 = 緑 / 低い・記録なし = 青)。自分の行だけ金(WHITE は白)。
-- 旧画像 {gold|blue}_{jp|en|kor}_score.png は使わなくなった(枠 {gold|blue}_frame.png は使う)。
--
-- env(消費側との約束。→ docs/rival-target.md「カーソルとターゲット切替」):
--   TargetIndex_<Pn> : 表示上の行番号(1..7)。OFF / 該当行なしは 0。消費側は「0 かどうか」だけを見る
--   TargetKey_<Pn>   : 項目の識別子(self / machine:1 / rival:00000001 / off)
--   TargetScore_ / TargetName_ / TargetGrade_ : 従来どおり(0 / "" / "" で無効)
--
-- 保存: Save/PaneControl/<GUID>_TargetIndex.txt に識別子の文字列。
--   旧内容(数字)は 1 → self / 2〜4 → machine:1〜3 / 0 → off に読み替える。

local pn = ...
local pnStr = ToEnumShortString(pn)

-- ============================================================
-- 調整値(単位は「内側フレーム」座標 = 画面の 0.6 倍。旧 4 行の画像を実測して決めた)
-- ============================================================
local SLOT_COUNT   = 7        -- 自分 1 + 筐体内 3 + RIVAL 最大 3
local ROW_PITCH    = 23.22    -- 行の間隔(旧 4 行は 27。7 行を枠の傾斜が始まる前に収めるため 24 → 21)
local ROW_Y0       = 62.22    -- 1 行目の中心 y(旧 1 行目と同じ。枠の黒い領域は内側 y 46〜226)
local BAR_H        = 18       -- バーの高さ(旧 23)
local BAR_X0       = -133.78  -- バー左端(旧画像の実測は -141。枠の黒い領域は内側 x -150〜169。少し内側へ寄せた)
local BAR_X1       = 151.78   -- バー右端(旧画像の実測は 157)
local LABEL_W      = 86       -- ラベル箱の幅(筐体内 / RIVAL はこの幅だけ塗る)
local LABEL_X      = BAR_X0 + 4   -- ラベル文字の左端
local LABEL_ZOOM   = 1.0      -- ラベルフォントを実寸(非doubleres cell20/EM14)に作り直したので 1:1 表示(縮小ぼけ無し)。2026-09-06
local LABEL_MAXW   = (LABEL_W - 8) / LABEL_ZOOM
local LABEL_Y      = -1.67    -- 項目名を 1.5px(=1.67単位)上(2026-09-06)
-- ラベルは画像化した(Graphics/TargetScoreLabel/label_*、白マスク)。フォントは使わない(2026-09-08)。
-- 白画像を diffuse で行ごとに黒(自分)/ 白(他)へ着色する。
local LABEL_IMG_ZOOM = 0.95   -- 80x20 画像の表示倍率(枠内寸に合わせる。実機で微調整)
local LABEL_IMG_Y    = 0      -- 画像は縦中央済みなので基本 0(実機で微調整)
local NAME_X       = -45.56  -- 名前の左端(旧と同じ。ラベル箱の右 +6)
local NAME_Y       = -0.67   -- 旧 1 から 1.5px(=1.67単位)上(2026-09-06)
local SCORE_Y      = -7.56   -- 旧 -7 から 0.5px(=0.56単位)上(2026-09-06)
local NAME_MAXW    = 120
local SCORE_X      = 137.78   -- スコア(RollingNumbers)の x。halign 0.85(旧と同じ)
local P2_DX        = -18      -- 2P 側は旧レイアウトどおり全体を少し左へ(旧: 名前 -65 / スコア 125 / カーソル -9)
local CURSOR_PAD_X = 5        -- カーソル(黄枠 target_cursor.png 308x30、周囲 2px は透明)をバーよりどれだけ広く描くか
local CURSOR_PAD_Y = 4
local CURSOR_TWEEN = 0.12
local DEDUPE_MACHINE = false  -- 自分 / RIVAL と同じ筐体内の記録を飛ばすか(本家は飛ばさない。2026-10-29 本家どおりへ)
                              -- IMPORTANT: ScreenStageInformation decorations/ScoreDisplay/default.lua の同名定数と揃える

-- 背景色(旧画像の実測)
local COLOR_SELF_TOP_GOLD    = color("#D9B302")   -- 金の縦グラデーション(上)
local COLOR_SELF_BOTTOM_GOLD = color("#A0570E")   -- 〃(下)
local COLOR_SELF_TOP_BLUE    = color("#FFFFFF")   -- WHITE モデルの自分行(上)
local COLOR_SELF_BOTTOM_BLUE = color("#C6CFED")   -- 〃(下)
-- 自分以外の行のラベル箱は **自己ベストとの比較**で色が決まる(本家。種別ではない。2026-09-06 ユーザー確認)
local COLOR_HIGHER           = color("#D42027")   -- 自己ベストより高い(赤)
local COLOR_EQUAL            = color("#1FA146")   -- 同点(緑)
local COLOR_LOWER            = color("#003ACB")   -- 自己ベストより低い(青。旧画像の実測値)
local COLOR_BOX_ALPHA        = 0.96
local COLOR_TEXT_SELF        = Color.Black
local COLOR_TEXT_OTHER       = Color.White


-- 項目の種別 → ラベル画像パス(Graphics/TargetScoreLabel/label_*)。白マスクなので色は diffuse で付ける。
-- hiscore / machine は言語別(jp / en。kor は en にフォールバック)。rival は言語共通。
local labelPaths = {} -- Resolved path strings only; no additional textures.
local function LabelTexturePath(e, language)
    local lang = ((language or Language()) == "jp_") and "jp" or "en"
    local name
    if e.kind == "self" then name = "label_hiscore_" .. lang
    elseif e.kind == "machine" then name = "label_machine" .. (e.slot or 1) .. "_" .. lang
    elseif e.kind == "rival" then name = "label_rival" .. (e.slot or 1)
    -- SKILL ATTACK の 全国 1 位 / エリア 1 位(→ docs/skill-attack.md)。jp の全国は既存の label_world_jp
    elseif e.kind == "national" then name = (lang == "jp") and "label_world_jp" or "label_national_en"
    elseif e.kind == "area" then name = "label_area_" .. lang
    else return nil end
    if labelPaths[name] == nil then labelPaths[name] = THEME:GetPathG("", "TargetScoreLabel/" .. name) end
    return labelPaths[name]
end
local NAME_FONT  = "_geo 9 20px"
-- 枠の下段の案内文(2026-09-30)。枠 frame.png の下の段は画像 y 244..262 = 画面 y 22 + 253 x 0.846
local HINT_FONT  = "_avenirnext lt pro bold Bold 20px"
local HINT_Y     = 22 + 253 * 0.846
local HINT_DX    = 0
local HINT_BINDING_DY = 0 -- same frame centre as arcade mode; font actors use valign(0.5)
local HINT_ZOOM  = 0.6
local HINT_MAXW  = 260
local HINT_COLOR = color("#FFFFFF")

-- ============================================================
-- 状態(ファイル外側の local は画面訪問をまたいで残るので InitCommand で戻す)
-- ============================================================
local rowStart = 1
local entries = {}           -- 直近の CollectTargetEntries の結果(表示順)
local lastProcessTime = 0

-- ---- 識別子の保存 ------------------------------------------
local function LegacyIndexToKey(n)
    if n == 1 then return "self" end
    if n == 2 or n == 3 or n == 4 then return "machine:" .. (n - 1) end
    return "off"
end

local function LoadTargetKey(PlayerUID)
    local file = RageFileUtil:CreateRageFile()
    local key = "off"
    if file:Open("Save/PaneControl/" .. PlayerUID .. "_TargetIndex.txt", 1) then
        local data = file:Read()
        file:Close()
        data = tostring(data or ""):gsub("^%s+", ""):gsub("%s+$", "")
        if tonumber(data) then
            key = LegacyIndexToKey(tonumber(data))
        elseif data ~= "" then
            key = data
        end
    end
    file:destroy()
    return key
end

local function SaveTargetKey(PlayerUID, key)
    local file = RageFileUtil:CreateRageFile()
    if file:Open("Save/PaneControl/" .. PlayerUID .. "_TargetIndex.txt", 2) then
        file:Write(tostring(key))
        file:Close()
    end
    file:destroy()
end

local function PlayerGUID()
    if not GAMESTATE:IsHumanPlayer(pn) then return nil end
    local ok, guid = pcall(function()
        local profile = PROFILEMAN:GetProfile(pn)
        return profile and profile:GetGUID() or nil
    end)
    return ok and guid or nil
end

local function PlayTargetMoveSound()
    local soundPath = nil
    pcall(function() soundPath = THEME:GetPathS("Profile", "Move") end)
    if not soundPath then
        pcall(function() soundPath = THEME:GetPathS("Common", "value") end)
    end
    if soundPath then
        pcall(function() SOUND:PlayOnce(soundPath) end)
    end
end

-- ---- 項目 ----------------------------------------------------
local function CurrentSongAndSteps()
    -- コース画面のカテゴリ行(GAMESTATE には前のコースが残る)は「曲なし」扱い → 既定の一覧
    if TARGET_CATEGORY_FOCUSED then return nil, nil end
    if GAMESTATE:IsCourseMode() then
        return GAMESTATE:GetCurrentCourse(), GAMESTATE:GetCurrentTrail(pn)
    end
    return GAMESTATE:GetCurrentSong(), GAMESTATE:GetCurrentSteps(pn)
end

local function Rebuild()
    entries = {}
    if type(CollectTargetEntries) ~= "function" then return end
    -- 曲が無いとき(ソートボタン上)も呼ぶ。記録なしの既定の一覧(自分 → RIVAL → 筐体内 1 位)が返る
    local so, st = CurrentSongAndSteps()
    local ok, result = pcall(CollectTargetEntries, pn, so, st, { dedupe = DEDUPE_MACHINE })
    if ok and type(result) == "table" then entries = result end
end

-- 識別子 → 表示上の行番号(無ければ nil)
local function RowOfKey(key)
    for i, e in ipairs(entries) do
        if e.key == key then return i end
    end
    return nil
end

-- 現在の識別子から env を組み直す。
--
-- IMPORTANT: **記録が無い行を指していてもカーソルは外さない**(2026-09-06 ユーザー要望)。
--   RIVAL をターゲットにしたまま曲を送ると、その人の記録が無い曲を通っただけで
--   ターゲットが外れてしまうため。行そのものは枠に出ている(記録なしの行は末尾に並ぶ)ので、
--   TargetIndex_ にはその行番号を入れ、**TargetScore_ だけ 0** にする。
--   消費側の約束:
--     SONG INFORMATION(ScoreDisplay)… TargetIndex_ > 0 で名前・所属エリアを出し、
--       スコアは 0 と表示。グレードと FC リングはスコア/記録が無いので出ない
--     プレイ中のゴースト(ScreenGameplay decorations/default.lua)… TargetScore_ == 0 で隠れる
--   識別子が枠に無い(off / ライバルを外した)ときだけ「無効」にする。
local function SyncEnv()
    local key = getenv("TargetKey_" .. pnStr) or "off"
    local row = RowOfKey(key)
    local e = row and entries[row] or nil
    if e then
        setenv("TargetIndex_" .. pnStr, row)
        setenv("TargetScore_" .. pnStr, e.score)   -- 記録なしは 0(ゴーストはこれで消える)
        setenv("TargetName_" .. pnStr, string.upper(e.name or ""))
        setenv("TargetGrade_" .. pnStr, e.grade or "Grade_Tier01")
    else
        setenv("TargetIndex_" .. pnStr, 0)
        setenv("TargetScore_" .. pnStr, 0)
        setenv("TargetName_" .. pnStr, "")
        setenv("TargetGrade_" .. pnStr, "")
    end
end

-- テンキー 0(TargetUp、dir = 1): 画面に見えている順(上 → 下)→ OFF → 先頭。
-- TargetDown(dir = -1)は逆順。
local function AdvanceTargetKey(s, dir)
    dir = dir or 1
    -- 間引きはプレイヤーごとのグローバル(画面が作り直されて古い実体が残っても、1 回の押下で 2 つ進まない)
    TARGET_ADVANCE_TIME = TARGET_ADVANCE_TIME or {}
    local curTime = GetTimeSinceStart()
    if curTime - (TARGET_ADVANCE_TIME[pnStr] or -1) < 0.15 then return end
    TARGET_ADVANCE_TIME[pnStr] = curTime
    lastProcessTime = curTime

    -- IMPORTANT: **枠に出ている行はすべて巡回する**(記録の無い行も飛ばさない。2026-09-06)。
    -- 記録が無くてもカーソルを保持する作りにしたので、飛ばすと
    -- 「記録の無い曲では RIVAL を選べない / その行で押すと先頭に飛ぶ」ことになる。
    local sequence = {}
    for _, e in ipairs(entries) do
        sequence[#sequence + 1] = e.key
    end
    sequence[#sequence + 1] = "off"

    local cur = getenv("TargetKey_" .. pnStr) or "off"
    local pos = nil
    for i, k in ipairs(sequence) do
        if k == cur then pos = i break end
    end
    local nextPos
    if pos == nil then
        nextPos = (dir >= 0) and 1 or #sequence
    else
        nextPos = pos + dir
        if nextPos > #sequence then nextPos = 1 end
        if nextPos < 1 then nextPos = #sequence end
    end
    local nextKey = sequence[nextPos]

    setenv("TargetKey_" .. pnStr, nextKey)
    local guid = PlayerGUID()
    if guid then SaveTargetKey(guid, nextKey) end

    SyncEnv()
    PlayTargetMoveSound()
    s:playcommand("FillVisibleRows")
    s:playcommand("UpdateCursor")
end

-- ============================================================
-- 描画スロット
-- ============================================================
local function P2Shift(x)
    return (pn == PLAYER_1) and x or (x + P2_DX)
end

local function Slot(i)
    return Def.ActorFrame {
        Name = "Slot" .. i,
        InitCommand = function(s)
            s:y(ROW_Y0 + (i - 1) * ROW_PITCH):visible(false)
        end,
        -- params.entry が nil なら隠す
        FillCommand = function(s, params)
            local e = params and params.entry or nil
            s:visible(e ~= nil)
            if not e then s.targetRowKnown=nil;return end
            local mine=params and params.selfScore or 0
            local model=params and params.model or Model()
            local language=params and params.language or Language()
            -- These are exactly the values consumed by FillRow. The score list
            -- itself is still rebuilt on every request, including fresh records.
            if s.targetRowKnown and s.targetRowKind==e.kind and s.targetRowSlot==e.slot
                and s.targetRowName==e.name and s.targetRowScore==e.score
                and s.targetRowKey==e.key and s.targetRowArea==e.area
                and s.targetRowMine==mine and s.targetRowModel==model and s.targetRowLanguage==language then return end
            s:playcommand("FillRow", { entry=e, selfScore=mine, model=model, language=language })
            s.targetRowKnown=true
            s.targetRowKey,s.targetRowArea=e.key,e.area
            s.targetRowKind,s.targetRowSlot,s.targetRowName,s.targetRowScore=e.kind,e.slot,e.name,e.score
            s.targetRowMine,s.targetRowModel,s.targetRowLanguage=mine,model,language
        end,

        -- 背景。自分 = バー全幅の縦グラデーション / 筐体内・RIVAL = ラベル箱だけの単色
        Def.Quad {
            Name = "Bar",
            InitCommand = function(s) s:halign(0):x(P2Shift(BAR_X0)):zoomto(LABEL_W, BAR_H) end,
            FillRowCommand = function(s, params)
                local e = params.entry
                if not e then return end
                if e.kind == "self" then
                    s:zoomto(BAR_X1 - BAR_X0, BAR_H)
                    local top, bottom = COLOR_SELF_TOP_GOLD, COLOR_SELF_BOTTOM_GOLD
                    if string.find(tostring(params.model or Model()), "blue", 1, true) then top, bottom = COLOR_SELF_TOP_BLUE, COLOR_SELF_BOTTOM_BLUE end
                    s:diffuse(bottom):diffusetopedge(top)
                else
                    s:zoomto(LABEL_W, BAR_H)
                    -- 自己ベストとの比較。記録なしは 0 点として比べる(自分も無ければ同点 = 緑。本家の既定表示)
                    local mine = params.selfScore or 0
                    local c = COLOR_LOWER
                    if e.score > mine then c = COLOR_HIGHER
                    elseif e.score == mine then c = COLOR_EQUAL end
                    s:diffuse(c):diffusealpha(COLOR_BOX_ALPHA)
                end
            end,
        },
        -- ラベル(ハイスコア / 筐体内 N 位 / RIVAL N)
        Def.Sprite {
            Name = "Label",
            InitCommand = function(s)
                s:halign(0):xy(P2Shift(LABEL_X), LABEL_IMG_Y):zoom(LABEL_IMG_ZOOM)
            end,
            FillRowCommand = function(s, params)
                local e = params.entry
                if not e then s:visible(false) return end
                local path = LabelTexturePath(e,params.language)
                if not path or path == "" then s:visible(false) return end
                if s.targetLabelPath~=path then s:Load(path);s.targetLabelPath=path end
                s:visible(true):zoom(LABEL_IMG_ZOOM)
                s:diffuse(e.kind == "self" and COLOR_TEXT_SELF or COLOR_TEXT_OTHER)
            end,
        },
        Def.BitmapText {
            Name="RankingArea", Font="_arial black 20px",
            InitCommand=function(s) s:halign(0):xy(P2Shift(LABEL_X),NAME_Y):zoom(0.58):maxwidth(LABEL_MAXW) end,
            FillRowCommand=function(s,p)
                local e=p.entry
                s:visible(false)
            end,
        },
        -- 名前
        Def.BitmapText {
            Name = "PlayerName",
            Font = NAME_FONT,
            InitCommand = function(s)
                s:halign(0):xy(P2Shift(NAME_X), NAME_Y):maxwidth(NAME_MAXW)
            end,
            FillRowCommand = function(s, params)
                local e = params.entry
                if not e then return end
                s:settext(string.upper(e.name or ""))
                s:diffuse(e.kind == "self" and COLOR_TEXT_SELF or COLOR_TEXT_OTHER)
            end,
        },
        -- スコア(記録なしは隠す)
        Def.RollingNumbers {
            Name = "Score",
            File = THEME:GetPathF("_geo 95", "20px"),
            InitCommand = function(s)
                s:xy(P2Shift(SCORE_X), SCORE_Y):halign(0.85)
                s:Load("RollingNumbersSongData")
            end,
            FillRowCommand = function(s, params)
                local e = params.entry
                if not e then return end
                if e.score > 0 then
                    s:visible(true)
                    s:diffuse(e.kind == "self" and COLOR_TEXT_SELF or COLOR_TEXT_OTHER)
                    s:targetnumber(e.score)
                else
                    s:visible(false)
                    s:targetnumber(0)
                end
            end,
        },
    }
end

-- ============================================================
-- 入力(SHORTCUT : Scripts/05 Shortcut.lua の TargetUp / TargetDown)
-- ============================================================
local ownerActor = nil
local inputScreen = nil
local SHORT = nil
local targetPressed = {}

local myInputGen = 0

local function TargetInputCallback(event)
    if SELECTION_LAYOUT_BUSY or SCREENMAN:GetTopScreen() ~= inputScreen then return end
    local player = event.PlayerNumber
    if player and GAMESTATE:IsCourseMode() and not GAMESTATE:IsHumanPlayer(player) then return end
    if type(ShortcutUpdatePressed) == "function" then ShortcutUpdatePressed(targetPressed, event)
    elseif event.GameButton and event.GameButton ~= "" then targetPressed[event.GameButton] = event.type ~= "InputEventType_Release" and true or nil end
    if event.type ~= "InputEventType_FirstPress" or SHORT == nil or ownerActor == nil then return end
    -- 最新の実体だけが受ける(作り直された画面の古い実体が残っても二重に動かない)
    if TARGET_INPUT_GEN == nil or TARGET_INPUT_GEN[pnStr] ~= myInputGen then return end
    local up = ShortcutMatch(SHORT.TargetUp, pn, event, targetPressed, false)
    local down = (not up) and ShortcutMatch(SHORT.TargetDown, pn, event, targetPressed, false)
    if not up and not down then return end
    -- ターゲットの切り替えはターゲットスコアパネルが出ているときだけ(2026-09-30 ユーザー指定)
    if not ShortcutScoresPaneOpen(pn) then return end
    if up then AdvanceTargetKey(ownerActor, 1) else AdvanceTargetKey(ownerActor, -1) end
end

-- ============================================================
-- 本体
-- ============================================================
-- IMPORTANT: カーソルは**スロットより後**に足す(後に足したものが上に描かれる)。
-- 初版はカーソルを先に置いていたため、不透明な Quad のバーに隠れて見えなかった(2026-09-06 実機)。
-- 旧版は背景が画像で、行のフレームより前に描かれていたので問題にならなかった。
-- 位置と表示は外側の枠、点滅は中の Sprite が受け持つ(2026-10-30)。
-- 曲・コースを移動するたびに UpdateCursor が来るので、点滅を同じ Actor に置くと周期が毎回やり直しになっていた。
-- 点滅は起動時に 1 回始めたら止めない(隠れている間も回り続け、移動中も周期を保つ)。
local cursor = Def.ActorFrame {
        Name = "TargetCursor",
        InitCommand = function(s)
            s:xy(P2Shift((BAR_X0 + BAR_X1) / 2), ROW_Y0):visible(false)
        end,
        UpdateCursorCommand = function(s)
            local row = (getenv("TargetIndex_" .. pnStr) or 0)-rowStart+1
            if row > 0 and row <= SLOT_COUNT then
                s:visible(true):stoptweening()
                s:linear(CURSOR_TWEEN):y(ROW_Y0 + (row - 1) * ROW_PITCH)
            else
                s:stoptweening():visible(false)
            end
        end,
        Def.Sprite {
            Texture = "target_cursor.png",
            InitCommand = function(s)
                s:zoomto(BAR_X1 - BAR_X0 + CURSOR_PAD_X * 2, BAR_H + CURSOR_PAD_Y * 2)
                s:queuecommand("Pulse")
            end,
            PulseCommand = function(s)
                s:finishtweening()
                    :diffusealpha(1.0)
                    :decelerate(0.45)
                    :diffusealpha(0.35)
                    :sleep(0.2)
                    :queuecommand("Pulse")
            end,
            -- 外側の UpdateCursor が子へ伝わっても点滅をやり直さないよう、受け口は置かない
        },
}

local rows = Def.ActorFrame {
    InitCommand = function(s) s:xy(pn == PLAYER_1 and -20 or 20, 18):zoom(0.9) end,
}
for i = 1, SLOT_COUNT do
    rows[#rows + 1] = Slot(i)
end
rows[#rows + 1] = cursor

return Def.ActorFrame {
    InitCommand = function(s)
        entries = {}
        lastProcessTime = 0
        -- PLAYER_NAME : 保険。本来は ScreenSelectStyle in.lua が当てている。
        if type(ApplySessionHighScoreName) == "function" then ApplySessionHighScoreName("SelectMusic") end
        if getenv("TargetKey_" .. pnStr) == nil then
            local key = "off"
            local guid = PlayerGUID()
            if guid then key = LoadTargetKey(guid) end
            setenv("TargetKey_" .. pnStr, key)
            setenv("TargetIndex_" .. pnStr, 0)
            setenv("TargetScore_" .. pnStr, 0)
            setenv("TargetName_" .. pnStr, "")
            setenv("TargetGrade_" .. pnStr, "")
        end
    end,
    -- Controlled song/course moves batch; other changes remain synchronous.
    RequestRebuildRowsCommand = function(s)
        if DDR_SELECT_FOCUS_BATCH or DDR_COURSE_FOCUS_BATCH then
            s.targetRowsPending=true
            s.targetRowsRequests=(s.targetRowsRequests or 0)+1
        else s:playcommand("RebuildRows") end
    end,
    LevelSortFocusChangedMessageCommand = function(s)
        if s.targetRowsPending then s:playcommand("RebuildRows") end
    end,
    CourseFocusChangedMessageCommand = function(s)
        if s.targetRowsPending then s:playcommand("RebuildRows") end
    end,
    CurrentSongChangedMessageCommand = function(s) s:playcommand("RequestRebuildRows") end,
    ["CurrentSteps" .. pnStr .. "ChangedMessageCommand"] = function(s) s:playcommand("RequestRebuildRows") end,
    -- コース/段位画面の難易度変更は CurrentTrail<Pn>Changed しか飛ばない(_CourseWheel.lua ApplyDiffTrail)。
    -- 旧版はこれを受けておらず、難易度を変えても前の Trail の記録が残っていた(2026-09-06 レビューで判明)。
    ["CurrentTrail" .. pnStr .. "ChangedMessageCommand"] = function(s) s:playcommand("RequestRebuildRows") end,
    -- 項目を作り直してスロットに流し、env とカーソルを合わせる
    RebuildRowsCommand = function(s)
        s.targetRowsPending=nil;s.targetRowsRequests=nil
        Rebuild()
        SyncEnv()
        s:playcommand("FillVisibleRows")
        s:playcommand("UpdateCursor")
    end,
    FillVisibleRowsCommand=function(s)
        local active=getenv("TargetIndex_"..pnStr) or 0
        if active==0 then rowStart=1
        elseif active < rowStart then rowStart=active
        elseif active >= rowStart+SLOT_COUNT then rowStart=active-SLOT_COUNT+1 end
        rowStart=math.min(rowStart,math.max(1,#entries-SLOT_COUNT+1))
        local selfScore = 0
        for _, e in ipairs(entries) do
            if e.kind == "self" then selfScore = e.score break end
        end
        local model,language=Model(),Language()
        for i = 1, SLOT_COUNT do
            local slot = s:GetChild("Rows"):GetChild("Slot" .. i)
            if slot then slot:playcommand("Fill", { entry=entries[rowStart+i-1], selfScore=selfScore, model=model, language=language }) end
        end
        SyncEnv()
        s:playcommand("UpdateCursor")
    end,

    OnCommand = function(s)
        ownerActor = s
        SHORT = ShortcutTable(pn)
        targetPressed = {}
        TARGET_INPUT_GEN = TARGET_INPUT_GEN or {}
        TARGET_INPUT_GEN[pnStr] = (TARGET_INPUT_GEN[pnStr] or 0) + 1
        myInputGen = TARGET_INPUT_GEN[pnStr]
        s:playcommand("RebuildRows")
        local topScreen = SCREENMAN:GetTopScreen()
        if topScreen then
            if inputScreen then inputScreen:RemoveInputCallback(TargetInputCallback) end
            inputScreen = topScreen
            topScreen:RemoveInputCallback(TargetInputCallback)
            topScreen:AddInputCallback(TargetInputCallback)
        end
    end,
    OffCommand = function(s)
        if inputScreen then
            inputScreen:RemoveInputCallback(TargetInputCallback)
            inputScreen = nil
        end
        ownerActor = nil
        targetPressed = {}
    end,
    SelectionTargetMoveMessageCommand = function(s, params)
        if SELECTION_LAYOUT_BUSY or SCREENMAN:GetTopScreen() ~= inputScreen then return end
        if params.PlayerNumber ~= pn or not ShortcutScoresPaneOpen(pn) then return end
        if TARGET_INPUT_GEN and TARGET_INPUT_GEN[pnStr] ~= myInputGen then return end
        AdvanceTargetKey(s, params.Direction)
    end,
    CodeMessageCommand = function(s, params)
        if SELECTION_LAYOUT_BUSY or SCREENMAN:GetTopScreen() ~= inputScreen then return end
        if params.PlayerNumber == pn and params.Name == "TargetToggle" then
            if TARGET_INPUT_GEN and TARGET_INPUT_GEN[pnStr] ~= myInputGen then return end
            if not ShortcutScoresPaneOpen(pn) then return end
            AdvanceTargetKey(s, 1)
        end
    end,

    -- [UI Layer] 枠(テーマカラー別)
    Def.Sprite {
        Texture = Model() .. "frame",
        InitCommand = function(s) s:valign(0):xy(pn == PLAYER_1 and -11 or 10, 22):zoom(0.846) end
    },
    -- 枠の一番下の段に「テンキー 0/00 でターゲットを変更」(Legacy にあった案内。対訳 [TargetScore] ChangeHint)
    Def.ActorFrame {
        InitCommand = function(s)
            s:xy((pn == PLAYER_1 and -11 or 10) + HINT_DX, HINT_Y + (ShortcutHintMode()=="Binding" and HINT_BINDING_DY or 0))
        end,
        OnCommand = function(s)
            local txt, keys = ShortcutTargetHint(pn)
            local plain, key, before, after = s:GetChild("Plain"), s:GetChild("Keys"), s:GetChild("Before"), s:GetChild("After")
            plain:visible(not keys):settext(txt or "")
            key:visible(keys~=nil); before:visible(keys~=nil); after:visible(keys~=nil)
            if not keys then return end
            local start, finish = txt:find(keys,1,true)
            before:settext(txt:sub(1,start-1)); key:settext(keys); after:settext(txt:sub(finish+1))
            local bw, kw, aw = before:GetWidth(), key:GetWidth(), after:GetWidth()
            local width = bw+kw+aw
            local zoom = math.min(HINT_ZOOM, HINT_MAXW/math.max(1,width))
            before:zoom(zoom):x(-width*zoom/2)
            key:zoom(zoom):x((-width/2+bw)*zoom)
            after:zoom(zoom):x((-width/2+bw+kw)*zoom)
        end,
        Def.BitmapText {
            Name="Plain",
            Font=ShortcutHintMode()=="Binding" and ShortcutHintFont() or HINT_FONT,
            InitCommand=function(s) s:zoom(HINT_ZOOM):maxwidth(HINT_MAXW/HINT_ZOOM):diffuse(HINT_COLOR) end,
        },
        Def.BitmapText {
            Name="Before", Font=ShortcutHintFont(),
            InitCommand=function(s) s:halign(0):valign(0.5):diffuse(HINT_COLOR) end,
        },
        Def.BitmapText {
            Name="Keys", Font=ShortcutHintFont(),
            InitCommand=function(s) s:halign(0):valign(0.5):diffuse(color("1,1,0,1")):strokecolor(color("0,0,0,1")) end,
        },
        Def.BitmapText {
            Name="After", Font=ShortcutHintFont(),
            InitCommand=function(s) s:halign(0):valign(0.5):diffuse(HINT_COLOR) end,
        },
    },

    rows .. { Name = "Rows" },
}
