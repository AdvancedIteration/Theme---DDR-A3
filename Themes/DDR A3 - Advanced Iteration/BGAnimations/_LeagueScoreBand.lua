-- GOLDEN LEAGUE : リザルトの「TOTAL LEAGUE SCORE」の帯。→ docs/golden-league.md
--
-- 各ステージのリザルト / トータルリザルト / コース系リザルトの
-- **プレイヤーネームの下**に出し、今期の累計を黄色い数字でカウントアップする。
--
-- IMPORTANT: 出すのは **今期の累計**。その回の獲得ぶんではない
--   (帯の文字が TOTAL LEAGUE SCORE。2026-09-13 ユーザー確定)。
--   カウントアップは「加算前の累計 → 加算後の累計」。
--
-- 呼び方(出現・退場のアニメーションは**呼ぶ側が OffCommand などで付ける**。
-- プレイヤーネームと同じ動きにすること):
--
--   LoadActor(THEME:GetPathB("", "_LeagueScoreBand"), pn, "stage", { x=.., y=.., right=false })
--       ..{ OffCommand = function(s) ... end }
--
--   scope = "stage"   … 各ステージのリザルト(直前の 1 曲ぶんを数え上げる)
--   scope = "summary" … トータルリザルト(そのセッションぶんを数え上げる)
--   right = true      … 帯を右端ぞろえにする(2P 側)
--   enterx            … 入場の開始 x(省略すると最初から x に置く)
--   entersec          … 入場にかける秒数(既定 0.25)
--   enterdelay        … 入場を遅らせる秒数(既定 0)。**プレイヤーネームの 0.15 秒後**に
--                       動き始めさせるため(2026-09-13 ユーザー指定)
--   draworder         … 描画順
--
-- IMPORTANT: **呼ぶ側が InitCommand / OnCommand を `..{}` で付けてはいけない。**
--   `..` は同じキーを**上書き**するので、この中の値の取得と入場が丸ごと消える。
--   位置・入場・描画順は上の引数で渡すこと。OffCommand は定義していないので付けてよい。

local pn, scope, opts = ...
opts = opts or {}
scope = scope or "stage"

-- === 調整値 =================================================================
local BAND_ZOOM  = opts.zoom or 0.45      -- 272x88 の画像 -> 122 x 40
-- 数字のフォント。**この帯専用の `Fonts/GLScore 24px`**(2026-09-13 に新設)。
--
-- IMPORTANT: 字形は `ProfileText 24px`(ユーザー指定)そのままで、**字間だけ詰めてある**。
--   元は `AdvanceExtraPixels=8` で字面(13)に対して送りが 21 = 8px も空く。
--   **横の字間を変える Lua API は無い**(`BitmapText` にあるのは `vertspacing` だけで
--   `horizspacing` は存在しない)ので、フォントを複製するしか手が無い。
-- IMPORTANT: **`ProfileText 24px.ini` を直接書き換えてはいけない。**
--   ログイン画面とログアウト画面のプロファイル名が同じフォントを使っている
--   (`ScreenSelectProfile overlay.lua` / `ScreenDataSaveSummary overlay.lua` の LoadFont)。
--   複製した `GLScore 24px` は数字と `,` `.` だけの 6x2 ページ(384x136)。
--   **作り直しは `Tools_glscorefont.py`**(インストール直下)。
--     python Tools_glscorefont.py --outline 0.5 --gap 2
--   `--outline` が「同じ色の縁取り」(= 字を太らせる量)、`--gap` が字間。どちらも論理 px。
--   IMPORTANT: **縁取りを足したぶん送りも自動で広がる**ので、字間は指定した値に保たれる。
--   手で ini を書き換えるとここが崩れるので、必ずツールから作ること。
-- IMPORTANT: 以前に試した `ScreenGameplay score` と `_geo 95 20px` はどちらも違う。戻さないこと。
local NUM_FONT   = THEME:GetPathF("GLScore", "24px")
-- 大きさは**黒枠に収まる**ように決めてある(2026-09-13 ユーザー指定「黒枠の中央に収まるように」)。
-- 画像の黒枠は y 45..82(38px)/ 幅 234px。zoom 0.45 を掛けて **高さ 17.1 / 幅 105 単位**。
-- 数字は字面 13.5x18(論理。縁取り 0.5px 込み)/ 送り 16 なので、0.65 で **1 桁 約 8.8 x 11.7 単位**。
-- 7 桁でも 73 単位で、黒枠(幅 105)にも 1P の右揃え位置(92.4)にも収まる。
local NUM_ZOOM_X = opts.numzoomx or 0.65
local NUM_ZOOM_Y = opts.numzoomy or 0.65
local NUM_COLOR  = color("#FEF900")       -- 本家と同じ黄色
local NUM_DY     = 28.6                   -- 帯の上端から数字の中心まで(**黒枠 y 45..82 の中心**)
local BAND_X    = opts.x or 0
local BAND_Y    = opts.y or 0
local RIGHT     = opts.right and true or false

-- IMPORTANT: 数字は**常に右揃え**(本家がそう。2026-09-13 ユーザー指定)。
--   置く位置は「**帯の右端から内側へ何単位か**」で持つ。
--   1P … **30**。帯の "TOTAL LEAGUE SCORE" の **"R" の中央の真下**(ユーザー指定)。
--        画像を走査した実測では R の字面は x=200..210 で中央 **205px**、
--        帯の幅 272px との差 67px に BAND_ZOOM 0.45 を掛けて 30.15 単位。
--   2P … **8**。こちらはユーザー確認済みなので触らない
--        (2P の帯は文字が右ぞろえで、R の中央は右端から 14 単位あたり。値が違うのは
--         左右対称の画像ではないため。揃えないこと)。
--   フレームの原点は 1P が帯の左端、2P が帯の右端(帯の halign が違う)。
local BAND_W     = 272                    -- 帯の画像の幅(px)
local NUM_INSET  = opts.numinset or (RIGHT and 8 or 30)
local NUM_X      = RIGHT and -NUM_INSET or (BAND_W * BAND_ZOOM - NUM_INSET)
local ENTER_X   = opts.enterx
local ENTER_SEC = opts.entersec or 0.25
local ENTER_DELAY = opts.enterdelay or 0
local DRAWORDER = opts.draworder


local t = Def.ActorFrame{
	InitCommand=function(s)
		s:xy(ENTER_X or BAND_X, BAND_Y)
		if DRAWORDER then s:draworder(DRAWORDER) end
		-- 出す値が無い(ゲスト / GOLDEN LEAGUE が Off / Scripts が古い)なら丸ごと隠す。
		if type(LeagueBandNumbers) ~= "function" then s:visible(false) return end
		local ok, from, to = pcall(LeagueBandNumbers, pn, scope)
		if not ok or type(from) ~= "number" then s:visible(false) return end
		s:visible(true)
		s:playcommand("LeagueFill", { from = from, to = to })
	end,
	OnCommand=function(s)
		-- IMPORTANT: プレイヤーネームのフレームより **ENTER_DELAY 秒だけ遅れて**動き出す。
		--   名前プレートには入場の tween が無い(画面の in トランジションで一緒に出る)ので、
		--   遅らせるのは「見え始める時刻」。
		if ENTER_DELAY > 0 then
			s:diffusealpha(0):sleep(ENTER_DELAY):diffusealpha(1)
		end
		if ENTER_X then s:linear(ENTER_SEC):x(BAND_X) end
	end,
}

-- IMPORTANT: 画像は **optional** で引く(第 3 引数 true)。存在しないパスを
--   LoadActor に渡すと**即ダイアログで止まる**ので、無ければ Def.Actor{} に落とす。
local bandPath = THEME:GetPathG("", "GoldenLeague/" .. (pn == PLAYER_2 and "P2_GLScore.png" or "P1_GLScore.png"), true)
if bandPath and bandPath ~= "" then
	t[#t+1] = LoadActor(bandPath)..{
		InitCommand=function(s)
			s:halign(RIGHT and 1 or 0):valign(0):zoom(BAND_ZOOM)
		end,
	}
else
	Trace("[LeagueBand] GoldenLeague/P*_GLScore.png が見つかりません")
	t[#t+1] = Def.Actor{}
end

-- IMPORTANT: RollingNumbers は「今の値」を直接置く API を持たない(Lua にあるのは
--   Load と targetnumber の 2 つだけ)。**先に一瞬で寄る設定で加算前の値へ飛ばし、
--   次のフレームで本来の設定に載せ替えて目標を渡す**。そうしないと毎回 0 から数え上がる。
t[#t+1] = Def.RollingNumbers{
	Name = "LeagueTotal",
	File = NUM_FONT,
	InitCommand=function(s)
		s:xy(NUM_X, NUM_DY)
		s:halign(1):valign(0.5)
		s:zoomx(NUM_ZOOM_X):zoomy(NUM_ZOOM_Y):diffuse(NUM_COLOR)
		s:Load("RollingNumbersLeagueSnap"):targetnumber(0)
	end,
	LeagueFillCommand=function(s, params)
		if not params then return end
		s:Load("RollingNumbersLeagueSnap"):targetnumber(params.from)
		s:queuecommand("LeagueGo")
		s.leagueTo = params.to
	end,
	LeagueGoCommand=function(s)
		s:Load("RollingNumbersLeague"):targetnumber(s.leagueTo or 0)
	end,
}

return t
