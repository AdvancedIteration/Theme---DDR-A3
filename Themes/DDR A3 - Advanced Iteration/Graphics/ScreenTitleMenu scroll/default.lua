-- タイトルメニューの項目(B-7。2026-09-14 に Legacy から移植)。
--
-- 旧実装は `Graphics/ScreenTitleMenu scroll.lua`(文字だけ・選択中の 1 つ以外は alpha 0)で、
-- 全項目が同じ位置に重なっていた。Legacy と同じ**横並びの画像ボタン**にする。
-- 旧ファイルは `退避/DDR A3 unused TitleScroll/` にある。
--
-- IMPORTANT: **同名のファイルとフォルダは衝突する**(`ScreenTitleMenu scroll.lua` と
-- `ScreenTitleMenu scroll/`)。フォルダの方が読まれるので、**旧ファイルは必ず退避すること**
-- (→ CLAUDE.md「注意事項」)。
--
-- IMPORTANT: **横の間隔は metrics の `ScrollerTransform`** が決める
-- (`[ScreenTitleMenu]`)。項目数で画面からはみ出さないよう clamp してある。
-- ここで決めるのは**ボタン 1 個の中身**だけ。

-- IMPORTANT: 位置と大きさは**実測で決めてある**(2026-09-14)。動かすときは下の 3 つを守る。
--   ロゴ  … `gold_logo.png` のインクは **y >= 375 に無い**(列ごとに走査して確認)
--   PASELI… `ArcadeDecorations` の `<言語>_paseli` が **y 418..464 / x 701..863**
--   EVENT MODE … `ScreenSystemLayer overlay.lua` の文字が **y 467.5..478**
-- いまの値だとボタンは **y 375..417** に入り、3 つとも avoid できている。
local BTN_X    = 0         -- OPTIONS の中心を画面中央に合わせる
local BTN_Y    = 187       -- Legacy と同じ上下位置。PASELI は上側へ移動
local BTN_ZOOM = 0.62      -- 素材 234x68 -> 145x42(旧 0.667 は縦 45 で PASELI に触れた)
local TXT_FONT = "_arial_black 18px"   -- 現行のタイトル用フォント(ASCII のみ。項目名は英字だけ)
-- 文字は 2 サイズ上げてある(2026-09-18 ユーザー指定。18px フォントの 2 段 = +4px 相当)。
-- IMPORTANT: **`maxwidth` はアクター自身の単位なので、画面上の幅は `maxwidth x zoom`**
-- (→ docs/game-setting.md)。zoom を上げたぶん maxwidth を下げて、
-- ボタン(234)からはみ出す上限を上げていない(170 x 1.16 = 197。旧 200 x 0.95 = 190)。
local TXT_ZOOM_ON  = 1.28   -- フォーカス時は未選択より2サイズ分大きく表示
local TXT_ZOOM_OFF = 1.10   -- 旧 0.90
local TXT_MAXWIDTH = 170   -- ボタン(234)の内側

return Def.ActorFrame{
	Def.ActorFrame{
		InitCommand=function(s) s:zoom(BTN_ZOOM):xy(_screen.cx + BTN_X, _screen.cy + BTN_Y) end,

		-- 台。常に出す
		Def.Sprite{
			Texture=Model().."base",
		};

		-- 選択中だけ光る層
		Def.Sprite{
			Texture=Model().."high",
			InitCommand=function(s)
				s:diffuseramp():effectcolor1(color("1,1,1,0.2")):effectcolor2(color("1,1,1,1")):effectperiod(0.5)
			end,
			GainFocusCommand=function(s) s:stoptweening():linear(0.09):zoom(1):diffusealpha(1) end,
			LoseFocusCommand=function(s) s:stoptweening():linear(0.09):zoom(0.9):diffusealpha(0) end,
		};

		-- 項目名。metrics の `Choice*` の `text,...` が入る
		Def.BitmapText{
			Font=TXT_FONT,
			InitCommand=function(s)
				s:settext(Var("GameCommand"):GetText()):uppercase(true):maxwidth(TXT_MAXWIDTH)
			end,
			GainFocusCommand=function(s) s:stoptweening():linear(0.09):zoom(TXT_ZOOM_ON):diffusealpha(1) end,
			LoseFocusCommand=function(s) s:stoptweening():linear(0.09):zoom(TXT_ZOOM_OFF):diffusealpha(1) end,
		};
	};
};
