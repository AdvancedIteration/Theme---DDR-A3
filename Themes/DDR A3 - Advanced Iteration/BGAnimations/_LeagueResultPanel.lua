-- GOLDEN LEAGUE : 結果発表のパネル(段階 4c)。→ docs/golden-league.md
--
-- 期間が終わったときに **1 回だけ**出す。出す場所は**ログイン画面(`ScreenSelectProfile`)だけ**
-- (2026-09-17 ユーザー指定。ログアウト画面での発表はやめた。あちらは精算だけ走らせ、
--   結果は `LeagueResultPending` に残って次のログインで出る)。
-- 「開催中」のパネルの代わりに出す(決定キーで閉じる流れも同じ)。
--
-- IMPORTANT: **アイコンだけ少し遅れて出る**(2026-09-13 ユーザー指定)。`ICON_DELAY`。
-- IMPORTANT: **降格のときはクラスアイコンを敷かない**(ユーザー指定)。
-- IMPORTANT: **1 回しか出さない**保証は `LeagueResultConsume(id)`。**出した側が必ず呼ぶ**
--   (このファイルは `LeagueShow` の中で呼んでいる)。
--
-- 呼び方(位置・大きさ・描画順は**引数**で渡す。`..{ InitCommand = }` で上書きしない):
--   LoadActor(THEME:GetPathB("", "_LeagueResultPanel"), pn,
--             { x = .., y = .., zoom = 0.667, draworder = 200 })
--   panel:playcommand("LeagueShow", { id = <プロファイル ID> })

local pn, opts = ...
opts = opts or {}

-- === 調整値(frame.png ローカル px。`scratchpad/mock_glresult.py` で追い込む)=====
-- IMPORTANT: 参考 `参考画像結果発表.png` は**パネルそのもの**(634x703)なので
--   **テンプレートマッチで確定**: frame は ref(10,12) に x1.5 で置かれている。
--   `local = (ref_px - (10,12)) / 1.5`。上の見出し・期間・累計は
--   「開催中」のパネルと同じ位置にそろえてある。
local FRAME_W, FRAME_H = 408, 455
local OPEN_SEC   = opts.opensec or 0.15     -- Central expansion, slightly slower than closing (2026-11-17).
local OFF_SLEEP  = 0.3                     -- 退場: プロファイルのフレーム(BG01/BG02)と同じ
local OFF_SEC    = 0.1
local ICON_DELAY = opts.icondelay or 1.5   -- **アイコンだけ遅れて出る**(2026-09-17 ユーザー指定で 1.5 秒。旧 2.0)
local ICON_SEC   = 0.18                    -- アイコンが出るときの秒数

local TAB_X, TAB_Y   = 11, 6
local TAB_ZOOM       = 0.8
local TITLE_Y        = 56
local RULE_Y, RULE_H = 74, 2
local PERIOD_LABEL_Y = 99
local PERIOD_Y       = 121
local HEAD_Y         = 180                 -- 「結果発表」の見出し(GLresult)
local HEAD_W         = 344
local RANK_Y         = 282                 -- 昇格 / 残留 / 降格(2026-09-13 に 10px 上へ)
local RANK_ZOOM      = 0.5                 -- 3素材とも520x240へ統一。本家の文字サイズを素材に反映。
local ICON_H         = 188                 -- 背景のクラスアイコン(旧 145 の 1.3 倍)
local ICON_POP       = 1.15                -- 出るときに少し大きいところから縮む
local CLASS_Y        = 382                 -- クラスの行
local CLASS_LABEL_X  = 90                  -- 「クラス」の左端
local CLASS_SORT_X   = 187                 -- sort 画像の左端(2026-09-13 に 20px 右へ)
local CLASS_SORT_W   = 132                 -- sort 画像(旧 165 の 80%)
-- 所属なしへ落ちたとき、クラス欄を**元のクラス -> icon_none** へ切り替える(2026-09-13 ユーザー指定)
local CLASS_SWAP_DELAY = 1.0               -- 切り替えまでの待ち
local CLASS_SWAP_SEC   = 0.25              -- クロスフェードの秒数
local TOTAL_Y        = 425
local TOTAL_MAXW     = 340

local FONT         = (type(Language) == "function" and Language() == "kor_") and "Korean/_ddrkorean mixed 20px" or "_helveticaneuelt w1g 75 bd 24px"
local FONT_THIN    = (type(Language) == "function" and Language() == "kor_") and "Korean/_ddrkorean mixed 20px" or "_notosans medium 20px"
local TITLE_ZOOM   = 24 / 21
local TEXT_ZOOM    = 15 / 21
local DATE_ZOOM    = 15 / 17
local CLASS_ZOOM   = 22 / 21
local TOTAL_ZOOM   = 18 / 21
local COL_GOLD   = color("#F3D521")
local COL_WHITE  = color("#FFFFFF")

-- 言語まわりは共有モジュール(`_LeagueText.lua`)。**言い回しを 2 か所に書かない**。
local TXT, LP, PeriodStr
do
	local chunk = loadfile(THEME:GetPathB("", "_LeagueText"))
	local ok, m = pcall(chunk)
	if not ok or type(m) ~= "table" then
		m = { LP = "jp_", TXT = {}, PeriodStr = function() return "" end }
	end
	TXT, LP, PeriodStr = m.TXT, m.LP, m.PeriodStr
	PeriodStr = PeriodStr or function() return "" end
	-- IMPORTANT: **共有モジュールが読めなくても落ちない**ようにする。
	--   TXT のキーが 1 つでも nil だと `string.format` が落ち、パネルが中身ごと出なくなる。
	TXT = TXT or {}
	TXT.title  = TXT.title  or "第%s回 GOLDEN LEAGUE A3"
	TXT.period = TXT.period or "開催期間"
	TXT.adv    = TXT.adv    or "アドバンスボーダー"
	TXT.rate   = TXT.rate   or "レート"
	TXT.class  = TXT.class  or "クラス"
	TXT.total  = TXT.total  or "累計 LEAGUE SCORE %d"
	TXT.days   = TXT.days   or "残り %d 日"
	TXT.songs  = TXT.songs  or "あと %d 曲"
	TXT.dash   = TXT.dash   or " ～ "
	TXT.week   = TXT.week   or { "日", "月", "火", "水", "木", "金", "土" }
	TXT.ord    = TXT.ord    or function(n) return tostring(n) end
	LP = LP or "jp_"
end

local G = "GoldenLeague/"
local PROF = "ScreenSelectProfile/"

local function LX(x) return x - FRAME_W / 2 end
local function LY(y) return y - FRAME_H / 2 end

local function Img(file)
	local p = THEME:GetPathG("", file, true)
	if p and p ~= "" then return p end
	return nil
end

-- クラス(0..3)-> `Graphics/ScreenSelectProfile/` の接頭辞。所属なしは nil。
-- IMPORTANT: **背景の丸いアイコン(`**_icon.png` 202x202)は降格では敷かない**(ユーザー指定)。
--   所属なしにも丸いアイコンは無い。
-- IMPORTANT: **`icon_none.png` は 152x48 で、丸いアイコンではなく `**_sort` と同じ
--   「クラス名の板」**。so 所属なしのクラス欄はこれを出す。
local function ClassPrefix(rank)
	if rank == 3 then return "gld_" end
	if rank == 2 then return "slv_" end
	if rank == 1 then return "brn_" end
	return nil
end

local RANK_IMAGE = { up = "rankup.png", stay = "rankstay.png", down = "rankdown.png" }

local panel = Def.ActorFrame{
	InitCommand=function(s)
		s:visible(false)
		s:xy(opts.x or 0, opts.y or 0)
		s:zoom(opts.zoom or 1)
		if opts.draworder then s:draworder(opts.draworder) end
	end,
	-- まだ出していない結果があれば出す。**出した時点で消化する**(= 1 回しか出ない)。
	LeagueShowCommand=function(s, params)
		local id = params and params.id
		if type(LeagueResultData) ~= "function" then
 return
		end
		local ok, d = pcall(LeagueResultData, id)
		if not ok or type(d) ~= "table" then
			return
		end
		if type(LeagueResultConsume) == "function" then pcall(LeagueResultConsume, id) end
		s.noticeOnClosed=nil
		s:GetChild("Page"):stoptweening():zoomy(1)
		s:stoptweening():visible(true)
		s:zoomy(0):linear(OPEN_SEC):zoomy(opts.zoom or 1)
		s:playcommand("LeagueFill", { d = d })
	end,
	LeagueCloseCommand=function(s,p)
		s.noticeOnClosed=p and p.onClosed
		s:stoptweening()
		if p and p.keepFrame then
			s:GetChild("Page"):stoptweening():linear(OFF_SEC):zoomy(0)
			s:sleep(OFF_SEC)
		else
			s:linear(OFF_SEC):zoomy(0)
		end
		s:queuecommand("LeagueHide")
	end,
	LeagueHideCommand=function(s)
		s:stoptweening():visible(false)
		local done=s.noticeOnClosed s.noticeOnClosed=nil
		if done then done() end
	end,
	OffCommand=function(s)
		s:stoptweening():sleep(OFF_SLEEP):linear(OFF_SEC):zoomy(0)
	end,
}

local function Sprite(file, init)
	local p = Img(file)
	if not p then return Def.Actor{} end
	return LoadActor(p)..{ InitCommand = init }
end

-- フレーム
panel[#panel+1] = Sprite(G .. "frame.png", function(s) s:zoomto(FRAME_W, FRAME_H) end)

-- 左上のタブ(結果発表 / Result)
do
	local p = Img(G .. LP .. "tabresult.png")
	if p then
		panel[#panel+1] = LoadActor(p)..{
			InitCommand=function(s) s:halign(0):valign(0):zoom(TAB_ZOOM):xy(LX(TAB_X), LY(TAB_Y)) end,
		}
	end
end

local t = Def.ActorFrame{ Name="Page" }
-- 見出し / 罫線 / 開催期間
t[#t+1] = Def.BitmapText{ Font = FONT, Name = "Title",
	InitCommand=function(s)
		s:xy(0, LY(TITLE_Y)):zoom(TITLE_ZOOM):diffuse(COL_GOLD)
		s:maxwidth((FRAME_W - 24) / TITLE_ZOOM)
	end,
	LeagueFillCommand=function(s, p)
		s:settext(string.format(TXT.title, TXT.ord(math.floor(p.d.seasonNo or 1))))
	end,
}
t[#t+1] = Def.Quad{
	InitCommand=function(s) s:xy(0, LY(RULE_Y)):zoomto(358, RULE_H):diffuse(COL_GOLD) end,
}
t[#t+1] = Def.BitmapText{ Font = FONT,
	InitCommand=function(s) s:xy(0, LY(PERIOD_LABEL_Y)):zoom(TEXT_ZOOM):diffuse(COL_WHITE):settext(TXT.period) end,
}
t[#t+1] = Def.BitmapText{ Font = FONT_THIN, Name = "Period",
	InitCommand=function(s)
		s:xy(0, LY(PERIOD_Y)):zoom(DATE_ZOOM):diffuse(COL_WHITE)
		s:maxwidth((FRAME_W - 24) / DATE_ZOOM)
	end,
	LeagueFillCommand=function(s, p) s:settext(PeriodStr(p.d)) end,
}

-- 「結果発表」の見出し(画像)
do
	local p = Img(G .. LP .. "GLresult.png")
	if p then
		t[#t+1] = LoadActor(p)..{
			InitCommand=function(s)
				s:xy(0, LY(HEAD_Y))
				s:zoomto(HEAD_W, HEAD_W * s:GetHeight() / s:GetWidth())
			end,
		}
	end
end

-- 背景のクラスアイコン。**降格では出さない** / **少し遅れて出る**
t[#t+1] = Def.Sprite{
	Name = "ClassIcon",
	InitCommand=function(s) s:xy(0, LY(RANK_Y)):visible(false) end,
	LeagueFillCommand=function(s, p)
		local pre = (p.d.outcome ~= "down") and ClassPrefix(p.d.rank) or nil
		if not pre then s:visible(false) return end
		local path = THEME:GetPathG("", PROF .. pre .. "icon.png", true)
		if not path or path == "" then
			s:visible(false) return
		end
		s:Load(path)
		local w = ICON_H * s:GetWidth() / s:GetHeight()
		s:zoomto(w, ICON_H)
		-- IMPORTANT: **`zoom` は触らない**(`zoomto` と混ぜると比率が崩れる)。
		--   少し大きいところから縮めつつフェードインする。
		s:visible(true):diffusealpha(0)
		s:zoomto(w * ICON_POP, ICON_H * ICON_POP)
		s:sleep(ICON_DELAY):linear(ICON_SEC):diffusealpha(1):zoomto(w, ICON_H)
	end,
}

-- 昇格 / 残留 / 降格
t[#t+1] = Def.Sprite{
	Name = "RankImage",
	InitCommand=function(s) s:xy(0, LY(RANK_Y)):visible(false) end,
	LeagueFillCommand=function(s, p)
		local file = RANK_IMAGE[tostring(p.d.outcome)] or RANK_IMAGE.stay
		-- Keep Japanese originals; localized result sprites share their 520x240 canvas.
		local localized = (LP == "en_" or LP == "kor_") and (LP .. file) or nil
		if localized then
			local candidate = THEME:GetPathG("", G .. localized, true)
			if candidate and candidate ~= "" then file = localized end
		end
		-- IMPORTANT: `GoldenLeague/rank` は前方一致で曖昧(rankup / rankstay / rankdown)。
		--   **必ずフルネームで引く**。
		local path = THEME:GetPathG("", G .. file, true)
		if not path or path == "" then
			s:visible(false) return
		end
		s:Load(path)
		s:zoom(RANK_ZOOM):visible(true)
	end,
}

-- クラスの行(ラベル + `**sort` の画像)
t[#t+1] = Def.BitmapText{ Font = FONT,
	InitCommand=function(s)
		s:halign(0):xy(LX(CLASS_LABEL_X), LY(CLASS_Y)):zoom(CLASS_ZOOM):diffuse(COL_WHITE)
		s:settext(TXT.class)
	end,
}
-- IMPORTANT: `icon_none.png`(152x48)は **`**_sort` と同じ「クラス名の板」**。
--   所属なしのクラス欄はこれ。丸いアイコンではない。
-- IMPORTANT: **所属なしへ落ちたときは、まず「元のクラス」を出して
--   `CLASS_SWAP_DELAY` 秒後に `icon_none` へクロスフェードする**(2026-09-13 ユーザー指定)。
--   元のクラスは `LeagueResultPrevRank`(精算前のクラス)から取る。
local function ClassPlate(name, which)
	return Def.Sprite{
		Name = name,
		InitCommand=function(s) s:halign(0):xy(LX(CLASS_SORT_X), LY(CLASS_Y)):visible(false) end,
		LeagueFillCommand=function(s, p)
			local rank, prev = p.d.rank, (p.d.prevRank or p.d.rank)
			local file, swap
			if which == "now" then
				-- 所属なし: 最初に出すのは**元のクラス**(あれば)。無ければ何も出さない
				if rank > 0 then
					file = ClassPrefix(rank) and (ClassPrefix(rank) .. "sort.png") or nil
				elseif ClassPrefix(prev) then
					file = ClassPrefix(prev) .. "sort.png"
					swap = "out"   -- 1 秒後に消える
				end
			else
				-- icon_none。所属なしのときだけ出す
				if rank > 0 then file = nil
				else
					file = "icon_none.png"
					if ClassPrefix(prev) then swap = "in" end   -- 1 秒後に現れる
				end
			end
			if not file then s:visible(false) return end
			local path = THEME:GetPathG("", PROF .. file, true)
			if not path or path == "" then
				s:visible(false) return
			end
			s:Load(path)
			s:zoomto(CLASS_SORT_W, CLASS_SORT_W * s:GetHeight() / s:GetWidth()):visible(true)
			if swap == "out" then
				s:diffusealpha(1):sleep(CLASS_SWAP_DELAY):linear(CLASS_SWAP_SEC):diffusealpha(0)
			elseif swap == "in" then
				s:diffusealpha(0):sleep(CLASS_SWAP_DELAY):linear(CLASS_SWAP_SEC):diffusealpha(1)
			else
				s:diffusealpha(1)
			end
		end,
	}
end
t[#t+1] = ClassPlate("ClassSort", "now")
t[#t+1] = ClassPlate("ClassNone", "none")
-- 画像がどちらも出せなかったときの保険(文字)
t[#t+1] = Def.BitmapText{ Font = FONT, Name = "ClassText",
	InitCommand=function(s)
		s:halign(0):xy(LX(CLASS_SORT_X), LY(CLASS_Y)):zoom(CLASS_ZOOM):diffuse(COL_WHITE):visible(false)
	end,
	LeagueFillCommand=function(s, p)
		local rank, prev = p.d.rank, (p.d.prevRank or p.d.rank)
		if ClassPrefix(rank) or rank == 0 then s:visible(false) return end
		s:settext(p.d.className or "---"):visible(true)
	end,
}

-- 累計
t[#t+1] = Def.BitmapText{ Font = FONT, Name = "Total",
	InitCommand=function(s)
		s:xy(0, LY(TOTAL_Y)):zoom(TOTAL_ZOOM):diffuse(COL_WHITE)
		s:maxwidth(TOTAL_MAXW / TOTAL_ZOOM)
	end,
	LeagueFillCommand=function(s, p) s:settext(string.format(TXT.total, p.d.score or 0)) end,
}

panel[#panel+1] = t
return panel
