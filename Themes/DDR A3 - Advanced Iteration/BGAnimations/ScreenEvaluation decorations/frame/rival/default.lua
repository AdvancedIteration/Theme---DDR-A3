-- TARGET_SCORE : リザルトの比較パネル(3 つ目のタブ)。→ docs/rival-target.md「5」
--
-- 選曲画面の TARGET SCORE 枠(ScreenSelectMusic overlay/TargetScore/Scores/default.lua)と同じ作り。
--   項目  : Scripts/06 TargetScore.lua の CollectTargetEntries(自分 / 筐体内 1〜3 位 / RIVAL 1〜3)に
--           **今回のプレイ**を差し込む(旧 GetEvalRivalData と同じ: 自分 = max(自己ベスト, 今回)、
--           筐体内に今回の記録が無ければ順位に割り込ませる)。
--   スロット: 7 個固定。スコアの高い順に流し込む。余りは隠す。
--
-- 見た目(本家のリザルト画面。2026-09-06 ユーザー確認):
--   * ラベル(ハイスコア / 筐体内 N 位 / RIVAL N)は選曲画面と同じ文字。
--   * 自分の行のラベル箱は**金ではなく白**(黒文字)。他は自己ベストとの比較で 高い = 赤 / 同点 = 緑 / 低い = 青。
--   * 名前からスコアまで、ラベル箱より**暗い同系色のバー**が伸びる(自分は暗い灰色)。名前・スコアは白。
--
-- 旧画像 jp_HIGH.png / en_HIGH.png / kor_HIGH.png(焼き込みラベル)は使わなくなった。BASE.png(枠)は使う。
-- 座標はこのフレームの座標(BASE.png 458x256 が中心 0,0)。旧 4 行は行 y -109 / -75 / -41 / -7(ピッチ 34)、
-- 名前 +8 = バー中心、スコアは行 y(= バー中心 -8)。

local pn = ...
local pnStr = ToEnumShortString(pn)

-- ============================================================
-- 調整値
-- ============================================================
local SLOT_COUNT   = 7
local ROW_PITCH    = 30        -- 行の間隔(旧 4 行は 34。7 行を BASE の黒い領域 -124〜124 に収めるため)
local ROW_Y0       = -101      -- 1 行目のバー中心 y(旧 1 行目と同じ)
local BAR_H        = 23        -- バーの高さ(旧画像と同じ)
local BAR_X0       = -150      -- バー左端(旧画像 x 79 → 中心基準で -150)
local BAR_X1       = 148       -- バー右端(旧画像 x 377)
local LABEL_W      = 86        -- ラベル箱の幅
local LABEL_X      = BAR_X0 + 4
local LABEL_ZOOM   = 1.0      -- ラベルフォントを実寸(非doubleres cell20/EM14)に作り直したので 1:1 表示(縮小ぼけ無し)。2026-09-06
local LABEL_MAXW   = (LABEL_W - 8) / LABEL_ZOOM
local LABEL_Y      = -1.5      -- 項目名をバー中心から 1.5px 上(2026-09-06)
-- ラベルは画像化した(Graphics/TargetScoreLabel/label_*、白マスク)。フォントは使わない(2026-09-08)。
local LABEL_IMG_ZOOM = 1.0    -- 80x20 画像の表示倍率(この枠は 1 単位 = 1px。実機で微調整)
local LABEL_IMG_Y    = 0      -- 画像は縦中央済み(実機で微調整)
local NAME_X       = -59       -- 旧 -50 から 9px 左(2026-09-11 ユーザー指定。6px → さらに 3px)。P2 は P2_DX ぶん左
local NAME_Y       = -0.5      -- バー中心から 0.5px 上(2026-09-30 に旧 -1.5 から 1px 下げた)
local NAME_MAXW    = 120
local SCORE_X      = 134       -- 旧 132 から 2px 右(2026-09-11 ユーザー指定)
local SCORE_Y      = -8.5      -- 旧 -8 から 0.5px 上(2026-09-06)
local P2_DX        = -15       -- 旧: 名前 -65 / スコア 117
local MACHINE_ROWS = 3
local DEDUPE_MACHINE = false   -- リザルトは本家どおり重複を飛ばさない(自分の記録が 筐体内 1 位 にも並ぶ)

local COLOR_SELF_BOX      = color("#FFFFFF")   -- 自分のラベル箱(白。Legacy jp_score のハイスコア箱と同じ)
-- 自分(ハイスコア)行の名前〜スコアのバー。GOLD/WHITE に関わらず Legacy jp_score.png の
-- ハイスコア欄の色(白 → 薄青の縦グラデ。実測 上 #FFFFFF / 下 #C6CFED)。比較色は当てない。
local COLOR_SELF_BAR_TOP    = color("#FFFFFF")
local COLOR_SELF_BAR_BOTTOM = color("#C6CFED")
local COLOR_SELF_BAR   = COLOR_SELF_BAR_TOP -- 後方互換(未使用)
local COLOR_TEXT_SELF_ROW = color("#000000")  -- ハイスコア行の名前・スコアは黒(明るいバーの上なので。Legacy と同じ)
local COLOR_HIGHER     = color("#FF0000")   -- 自己ベストより高い(赤)。ラベル箱の色
local COLOR_EQUAL      = color("#12B901")   -- 同点(緑)。ラベル箱の色
local COLOR_LOWER      = color("#043CFB")   -- 自己ベストより低い(青)。ラベル箱の色
-- 名前〜スコアのバーの色。ラベル箱とは別色(すべてユーザー指定 2026-09-06)。
local COLOR_HIGHER_BAR = color("#971313")   -- 赤のバー
local COLOR_EQUAL_BAR  = color("#118e11")   -- 緑のバー(2026-09-11: 半透明で薄く見えたので濃い緑へ。旧 #3FAE60)
local COLOR_LOWER_BAR  = color("#13159e")   -- 青のバー
local BAR_DARKEN       = 0.45               -- (未使用。後方互換で残置)
local BOX_ALPHA        = 0.96
-- 名前〜スコアのバーだけ半透明にする(2026-09-11 ユーザー指定。ラベル箱は不透明のまま)。
-- 透けるぶん色が沈むので、バーの RGB に BAR_BRIGHTEN を掛けて見た目を寄せる(1.0 で無補正。実機で追い込む)。
-- 自分の行(白 → 薄青)は白より明るくできないので補正なし。
local BAR_ALPHA        = 0.70
local BAR_BRIGHTEN     = 1.35
local BAR_BRIGHTEN_EQUAL = 1.0   -- 緑だけ補正なし(2026-09-11。1.35 だと薄く見えた)
-- ターゲットカーソル(選曲画面の TARGET SCORE 枠と同じ黄枠・同じ点滅)。この画面では動かさない。
local CURSOR_ENABLE    = true
local CURSOR_PAD_X     = 5
local CURSOR_PAD_Y     = 4
local CURSOR_PATH      = THEME:GetPathB("ScreenSelectMusic", "overlay/TargetScore/Scores/target_cursor")
local COLOR_TEXT_SELF_LABEL = Color.Black   -- 白い箱の上の「ハイスコア」
local COLOR_TEXT_OTHER      = Color.White   -- それ以外の文字(名前・スコア・他のラベル)


-- 項目の種別 → ラベル画像パス(Graphics/TargetScoreLabel/label_*)。白マスクなので色は diffuse で付ける。
local function LabelTexturePath(e)
    local lang = (Language() == "jp_") and "jp" or "en"
    local name
    if e.kind == "self" then name = "label_hiscore_" .. lang
    elseif e.kind == "machine" then name = "label_machine" .. (e.slot or 1) .. "_" .. lang
    elseif e.kind == "rival" then name = "label_rival" .. (e.slot or 1)
    -- SKILL ATTACK の 全国 1 位 / エリア 1 位(→ docs/skill-attack.md)。jp の全国は既存の label_world_jp
    elseif e.kind == "national" then name = (lang == "jp") and "label_world_jp" or "label_national_en"
    elseif e.kind == "area" then name = "label_area_" .. lang
    else return nil end
    return THEME:GetPathG("", "TargetScoreLabel/" .. name)
end
local NAME_FONT  = "_geo 9 20px"

local function Darken(c, k)
    return { (c[1] or 1) * k, (c[2] or 1) * k, (c[3] or 1) * k, c[4] or 1 }
end
local function Brighten(c, k)
    return { math.min(1, (c[1] or 1) * k), math.min(1, (c[2] or 1) * k), math.min(1, (c[3] or 1) * k), c[4] or 1 }
end

local function P2Shift(x)
    return (pn == PLAYER_1) and x or (x + P2_DX)
end

-- ============================================================
-- 項目(今回のプレイを差し込む)
-- ============================================================
local function CurrentPlayScore(player)
    local v = 0
    pcall(function()
        local pss = STATSMAN:GetCurStageStats():GetPlayerStageStats(player or pn)
        v = pss and pss:GetScore() or 0
    end)
    return tonumber(v) or 0
end

local function MyName(player)
    if type(SessionPlayerName) == "function" then return SessionPlayerName(player or pn) or "" end
    return ""
end

local function SameName(a, b)
    return string.upper(tostring(a or "")) == string.upper(tostring(b or ""))
end

local function BuildEntries()
    if type(CollectTargetEntries) ~= "function" then return {}, 0 end
    local so, st
    if GAMESTATE:IsCourseMode() then
        so, st = GAMESTATE:GetCurrentCourse(), GAMESTATE:GetCurrentTrail(pn)
    else
        so, st = GAMESTATE:GetCurrentSong(), GAMESTATE:GetCurrentSteps(pn)
    end
    local ok, base = pcall(CollectTargetEntries, pn, so, st, { dedupe = DEDUPE_MACHINE })
    if not ok or type(base) ~= "table" then return {}, 0 end

    local cur = CurrentPlayScore()
    local myName = MyName()

    -- ターゲット(選曲画面で選んだ項目)。self / rival は識別子で、筐体内は順位が付け直されるので
    -- 記録オブジェクト(hs)で後から探す。
    local targetKey = getenv("TargetKey_" .. pnStr) or "off"
    local targetHs = nil
    if type(targetKey) == "string" and string.find(targetKey, "^machine:") then
        for _, e in ipairs(base) do
            if e.key == targetKey then targetHs = e.hs end
        end
    end

    local selfEntry, rivals, machines = nil, {}, {}
    for _, e in ipairs(base) do
        if e.kind == "self" then selfEntry = e
        elseif e.kind == "rival" then rivals[#rivals + 1] = e
        -- SKILL ATTACK の 全国 / エリア は RIVAL と同じ扱い(順位を付け直さない。識別子で追える)
        elseif e.kind == "national" or e.kind == "area" then rivals[#rivals + 1] = e
        elseif e.kind == "machine" and e.score > 0 then machines[#machines + 1] = e
        end
    end

    -- 自分 = max(自己ベスト, 今回)。エンジンは記録を保存してから結果画面に来るので普通は一致する。
    if selfEntry and cur > selfEntry.score then selfEntry.score = cur end
    if selfEntry and (selfEntry.name == nil or selfEntry.name == "") then selfEntry.name = myName end

    -- Both viewers see all current plays on this exact Steps/Trail, even when
    -- AutoPlay prevented native saving. These are display-only entries.
    for _, player in ipairs(GAMESTATE:GetEnabledPlayers()) do
        local chart
        pcall(function()
            chart = GAMESTATE:IsCourseMode() and GAMESTATE:GetCurrentTrail(player) or GAMESTATE:GetCurrentSteps(player)
        end)
        if player == pn or (st ~= nil and chart == st) then
            local score, name = CurrentPlayScore(player), MyName(player)
            if score > 0 then
                local exists = false
                for _, m in ipairs(machines) do
                    if m.score == score and (m.name == "" or SameName(m.name, name)) then exists = true break end
                end
                if not exists then
                    machines[#machines + 1] = { kind = "machine", key = "current:" .. ToEnumShortString(player), label = "", name = name,
                                                score = score, grade = "Grade_Tier01", hs = nil, isCurrent = true }
                end
            end
        end
    end
    table.sort(machines, function(a, b)
        if a.score ~= b.score then return a.score > b.score end
        if a.isCurrent ~= b.isCurrent then return a.isCurrent == true end
        return (a.order or 0) < (b.order or 0)
    end)
    local entries = {}
    if selfEntry then entries[#entries + 1] = selfEntry end
    for _, r in ipairs(rivals) do entries[#entries + 1] = r end
    for i, m in ipairs(machines) do
        if i > MACHINE_ROWS then break end
        m.key = "machine:" .. i
        m.slot = i
        m.label = (type(TargetLabel) == "function") and TargetLabel("machine", i) or ("MACHINE #" .. i)
        m.order = nil   -- 順位を付け直したので生成順も振り直す
        entries[#entries + 1] = m
    end
    if #machines == 0 then
        entries[#entries + 1] = { kind = "machine", key = "machine:1", slot = 1, name = "", score = 0,
                                  label = (type(TargetLabel) == "function") and TargetLabel("machine", 1) or "MACHINE #1" }
    end
    if type(SortTargetEntries) == "function" then SortTargetEntries(entries) end
    local targetRow = nil
    for i, e in ipairs(entries) do
        if targetHs ~= nil then
            if e.hs ~= nil and e.hs == targetHs then targetRow = i break end
        elseif e.key == targetKey then
            targetRow = i break
        end
    end
    return entries, (selfEntry and selfEntry.score or 0), targetRow
end

-- ============================================================
-- 描画スロット
-- ============================================================
local function Slot(i)
    return Def.ActorFrame {
        Name = "Slot" .. i,
        InitCommand = function(s) s:y(ROW_Y0 + (i - 1) * ROW_PITCH):visible(false) end,
        FillCommand = function(s, params)
            local e = params and params.entry or nil
            s:visible(e ~= nil)
            s:playcommand("FillRow", { entry = e, selfScore = params and params.selfScore or 0 })
        end,

        -- 名前〜スコアのバー(全幅・暗い色)
        Def.Quad {
            Name = "Bar",
            InitCommand = function(s) s:halign(0):x(P2Shift(BAR_X0)):zoomto(BAR_X1 - BAR_X0, BAR_H) end,
            FillRowCommand = function(s, params)
                local e = params.entry
                if not e then return end
                if e.kind == "self" then
                    -- ハイスコア行は Legacy jp_score の白→薄青グラデ。比較色は当てない
                    s:diffuse(COLOR_SELF_BAR_BOTTOM):diffusealpha(BAR_ALPHA)
                    s:diffusetopedge(COLOR_SELF_BAR_TOP)
                    s:diffusebottomedge(COLOR_SELF_BAR_BOTTOM)
                else
                    local mine = params.selfScore or 0
                    local bar = COLOR_LOWER_BAR
                    local k = BAR_BRIGHTEN
                    if e.score > mine then bar = COLOR_HIGHER_BAR elseif e.score == mine then bar = COLOR_EQUAL_BAR; k = BAR_BRIGHTEN_EQUAL end
                    s:diffuse(Brighten(bar, k)):diffusealpha(BAR_ALPHA)
                end
            end,
        },
        -- ラベル箱
        Def.Quad {
            Name = "Box",
            InitCommand = function(s) s:halign(0):x(P2Shift(BAR_X0)):zoomto(LABEL_W, BAR_H) end,
            FillRowCommand = function(s, params)
                local e = params.entry
                if not e then return end
                if e.kind == "self" then
                    -- ハイスコア行はラベル箱もバーと同じグラデにして 1 本に連ねる(白い箱にしない)
                    s:diffuse(COLOR_SELF_BAR_BOTTOM):diffusealpha(BOX_ALPHA)
                    s:diffusetopedge(COLOR_SELF_BAR_TOP)
                    s:diffusebottomedge(COLOR_SELF_BAR_BOTTOM)
                else
                    local mine = params.selfScore or 0
                    local box = COLOR_LOWER
                    if e.score > mine then box = COLOR_HIGHER elseif e.score == mine then box = COLOR_EQUAL end
                    s:diffuse(box):diffusealpha(BOX_ALPHA)
                end
            end,
        },
        Def.Sprite {
            Name = "Label",
            InitCommand = function(s) s:halign(0):xy(P2Shift(LABEL_X), LABEL_IMG_Y):zoom(LABEL_IMG_ZOOM) end,
            FillRowCommand = function(s, params)
                local e = params.entry
                if not e then s:visible(false) return end
                local path = LabelTexturePath(e)
                if not path or path == "" then s:visible(false) return end
                s:visible(true):Load(path):zoom(LABEL_IMG_ZOOM)
                s:diffuse(e.kind == "self" and COLOR_TEXT_SELF_LABEL or COLOR_TEXT_OTHER)
            end,
        },
        Def.BitmapText {
            Name = "PlayerName",
            Font = NAME_FONT,
            InitCommand = function(s) s:halign(0):xy(P2Shift(NAME_X), NAME_Y):maxwidth(NAME_MAXW):diffuse(COLOR_TEXT_OTHER) end,
            FillRowCommand = function(s, params)
                local e = params.entry
                if not e then return end
                s:settext(string.upper(e.name or ""))
                s:diffuse(e.kind == "self" and COLOR_TEXT_SELF_ROW or COLOR_TEXT_OTHER)
            end,
        },
        Def.RollingNumbers {
            Name = "Score",
            File = THEME:GetPathF("_geo 95", "20px"),
            InitCommand = function(s)
                s:xy(P2Shift(SCORE_X), SCORE_Y):halign(0.85):diffuse(COLOR_TEXT_OTHER)
                s:Load("RollingNumbersSongData")
            end,
            FillRowCommand = function(s, params)
                local e = params.entry
                if not e then return end
                s:diffuse(e.kind == "self" and COLOR_TEXT_SELF_ROW or COLOR_TEXT_OTHER)
                if e.score > 0 then
                    s:visible(true):targetnumber(e.score)
                else
                    s:visible(false):targetnumber(0)
                end
            end,
        },
    }
end

-- ============================================================
-- 本体
-- ============================================================
local t = Def.ActorFrame {
    RebuildRowsCommand = function(s)
        local entries, selfScore, targetRow = BuildEntries()
        for i = 1, SLOT_COUNT do
            local slot = s:GetChild("Slot" .. i)
            if slot then slot:playcommand("Fill", { entry = entries[i], selfScore = selfScore }) end
        end
        local c = s:GetChild("TargetCursor")
        if c then c:playcommand("PlaceCursor", { row = targetRow }) end
    end,
    OnCommand = function(s) s:playcommand("RebuildRows") end,
    CurrentSongChangedMessageCommand = function(s) s:playcommand("RebuildRows") end,
    ["CurrentSteps" .. pnStr .. "ChangedMessageCommand"] = function(s) s:playcommand("RebuildRows") end,

    Def.Sprite { Texture = "BASE" },
}
for i = 1, SLOT_COUNT do
    t[#t + 1] = Slot(i)
end

-- ターゲットカーソル(2026-09-11 ユーザー指定)。選曲画面の TARGET SCORE 枠と同じ黄枠・同じ点滅で、
-- ターゲットの行に置くだけ(この画面では動かさない)。
-- IMPORTANT: スロットより後に足す(後に足したものが上。不透明な Quad に隠れないため。選曲画面で踏んだ)。
-- IMPORTANT: 画像は選曲画面のフォルダのものを共用(THEME:GetPathB はサブフォルダを含めて解決できる)。
if CURSOR_ENABLE and CURSOR_PATH and CURSOR_PATH ~= "" then
    t[#t + 1] = Def.Sprite {
        Name = "TargetCursor",
        Texture = CURSOR_PATH,
        InitCommand = function(s)
            s:xy(P2Shift((BAR_X0 + BAR_X1) / 2), ROW_Y0):visible(false)
            s:zoomto(BAR_X1 - BAR_X0 + CURSOR_PAD_X * 2, BAR_H + CURSOR_PAD_Y * 2)
        end,
        PulseCommand = function(s)
            s:finishtweening()
                :diffusealpha(1.0)
                :decelerate(0.45)
                :diffusealpha(0.35)
                :sleep(0.2)
                :queuecommand("Pulse")
        end,
        PlaceCursorCommand = function(s, params)
            local row = params and params.row or nil
            if row and row >= 1 and row <= SLOT_COUNT then
                s:stoptweening():visible(true):y(ROW_Y0 + (row - 1) * ROW_PITCH)
                s:queuecommand("Pulse")
            else
                s:stoptweening():visible(false)
            end
        end,
    }
end
return t
