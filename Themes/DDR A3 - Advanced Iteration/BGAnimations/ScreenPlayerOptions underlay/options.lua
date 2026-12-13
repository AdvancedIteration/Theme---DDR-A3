local args = {...};
local pn = args[1];

local function p(text)
    return text:gsub("%%", ToEnumShortString(pn));
end

-- ASSIST : 相手プレイヤーの左右入力でも引き直したいコマンド名を作る。
-- ゲージ行は OneChoiceForAllPlayers = true なので、片方の操作で両者のロック状態が変わる。
-- p() は自分の pn しか埋めないため、これが無いと VERSUS で「枠だけ赤・値は素のまま」になる。
local function q(text)
    return text:gsub("%%", (pn == PLAYER_1) and "P2" or "P1");
end

local function base_x()
    if pn == PLAYER_1 then
        return SCREEN_CENTER_X-215;
    elseif pn == PLAYER_2 then
        return SCREEN_CENTER_X+215;
    else
        error("Pass a valid player number, dingus.",2)
    end
end

local screen = SCREENMAN:GetTopScreen();

-- DAN_MODE : 段位で変更できない行を示す色。
-- 行名が "Dan" で終わる行(CutDan / FreezeDan / JumpDan / GaugeDan)が対象。
local LOCKED_COLOR = color("#FC0000")

-- ASSIST : アシスト系オプション(CUT / FREEZE / JUMP)が既定値でないときの値の文字色。
-- 上 ASSIST_COLOR_TOP → 下 ASSIST_COLOR_BOTTOM の 2 色グラデーション。
-- IMPORTANT: diffuse が下端・diffusetopedge が上端。逆に書くと上下が入れ替わる。
local ASSIST_COLOR_TOP    = color("#EFC6F3")
local ASSIST_COLOR_BOTTOM = color("#F257EF")

-- ASSIST : 対象の行名 → フレアゲージ選択中に強制する選択肢(0 始まり)。
-- 定義の本体は Scripts/03 OptionRow.lua(見張り側の default.lua と共有するため)。
-- metrics.ini [ScreenOptionsMaster] は Cut,1=Off / Freeze,1=On / Jump,1=On なので、
-- 要求される強制値(カット OFF / フリーズ ON / 同時踏み ON)はいずれも index 0。
-- 同時に「index 0 = アシスト無し」でもあるため、既定でない = アシストが掛かっている。
-- 段位用の CutDan / FreezeDan / JumpDan は選択肢が 1 つなので対象外(既存のロック判定が拾う)。
local ASSIST_FORCED_CHOICE = FLARE_FORCED_ASSIST_CHOICE or { Cut = 0, Freeze = 0, Jump = 0 }

-- DDR SELECTION : 1st-5th フォルダの強制オプション(→ Scripts/07 DDRSelection.lua)。
-- IMPORTANT: **行の選択値は 1 つも触らない。描く文字だけを差し替える。**
--   触っていない行(= 画面に入ったときの値のまま)だけ強制値を描くので、
--   ・何も動かさなければ以前のオプションがそのままエクスポートされる(本家どおり)
--   ・動かした行はその値が見えて、そのまま次の曲へ引き継がれる(本家どおり)
--   ・どちらにしてもプレーは強制値(実効値は Scripts/04 Other.lua と ModsLevel_Song)
local DDRSEL_FORCED = {}
if type(DDRSelectionOptionLock) == "function" then
	local ok, on = pcall(DDRSelectionOptionLock)
	if ok and on and type(DDRSELECTION_FORCED_CHOICE) == "table" then
		DDRSEL_FORCED = DDRSELECTION_FORCED_CHOICE
	end
end
-- 画面に入ったときの値。**画面ごとにリセットが要る**ので underlay/default.lua で捨てている。
if type(DDRSELECTION_OPT_BASE) ~= "table" then DDRSELECTION_OPT_BASE = {} end
-- 2026-09-22 ユーザー指定: 固定(赤ロック)はやめ、**画面上は変更できるがプレーでは無効**(本家 wiki どおり)。
-- 強制値に見せるのは underlay/default.lua が画面に入った瞬間に**フォーカスを強制値へ移す**ことで行う
-- (選択値は触らない = 触らなければ以前の値がエクスポートされる)。ここでは文字を差し替えない。
local function DDRSelForced(name, choice)
	return nil
end


-- 枠(描画する行)の数。metrics.ini の LineNames と一致させる必要がある。
-- 通常の [ScreenPlayerOptions] は LineNames=OptionNumber() なので、同じ戻り値を
-- 分割して数を合わせる(CONSTANT 有効時は「矢印の表示時間」が入って 13 行になる)。
-- 中身は行名ではなく Line のキー名だが、使うのは個数だけ(行名は実行時に
-- GetOptionName で画面から取る)。
-- [ScreenPlayerOptionsR](Extra ステージ用)だけは LineNames が固定なので手書きのまま。
local rownames
if GAMESTATE:IsExtraStage() or GAMESTATE:IsExtraStage2() then
	-- metrics.ini の [ScreenPlayerOptionsR] (11項目) と対応。使うのは**個数だけ**。
	-- (8 番目は実際には list,Cut。以前 "Remove" と書かれていたので実体に合わせた)
	rownames = { "Speed", "Accel", "Appearance", "Turn", "Hide", "Scroll", "NoteSkins", "Cut", "Freeze", "Jump", "Gauge" }
else
	rownames = split(",", OptionNumber())
end

-- CONSTANT TIME 行が参照する CONSTANT 行(Off / On)の index(0 始まり)。
-- IMPORTANT: MakeRow の引数名が rownames で外側の一覧を隠すため、行の中からは
-- 一覧を走査できない(文字列に対して走査して空振りした実績あり)。ここで先に求める。
-- B-8 : DANCESTAGE / CHARACTER 行のプレビュー画像(2026-09-14)。
-- 出るのは OPTION SET = ALL かつ 背景が DanceStages のとき。
--
-- IMPORTANT: **説明欄(exp.png 446x138)の中に出す**(2026-09-14 ユーザー指定)。
-- この 2 行は説明文が空(metrics の `DanceStageExplanation` / `CharactersExplanation` が
-- false なので `setting()` が "" を入れる)ため、説明欄を丸ごと使える。
-- IMPORTANT: **画像そのものは加工しない。** 余白は Lua の `crop*` で落とす
-- (PLAYER SETTING の Card.png と同じ作法。→ docs/game-setting.md)。
-- 説明欄の文字。日本語は単語の区切りが無いので、折り返し幅が狭いと
-- **文中で唯一の半角スペース(先頭の英単語の直後)で割れる**(BPM / CONSTANT の後ろで
-- 改行されていた)。1 文がまるごと収まる幅にして、改行は ja.ini 側の \n(「。」の位置)で決める。
-- IMPORTANT: EXP_WRAP は **最長の 1 文(510)より広く**すること。狭めると再び英単語の後ろで割れる。
-- IMPORTANT: EXP_MAXWIDTH は EXP_WRAP より広くすること。逆にすると横だけ潰れる。
-- 実測: exp.png の内側は 358x130。EXP_WRAP x EXP_ZOOM = 344.5 で収まる。
local EXP_WRAP     = 530   -- 折り返し幅(フォントの単位)
local EXP_ZOOM     = 0.65  -- 説明欄の文字の大きさ
local EXP_MAXWIDTH = 560   -- 保険の上限(EXP_WRAP より広く)
-- 自動の折り返しをしない説明(公式の改行位置のまま。長い行は全体を縮めて欄に収める)。キーは行名+番号
local EXP_NOWRAP = { Gauge1 = true }   -- FLOATING

-- ログイン前の言語選択(ScreenSelectLanguage)はテーマの UserPref を書くだけで、
-- エンジンの言語(Save/Preferences.ini の Language)は変わらない。THEME:GetString は
-- エンジンの言語しか見ないため、English を選んでも文字が日本語のままになっていた。
-- IMPORTANT: エンジンの言語を Lua から切り替える API は無い(THEME:SetTheme は
-- 「現在の言語」をそのまま渡し直すだけ。exe で確認済み)。唯一の経路はエンジンの
-- ScreenSelectLanguage クラスで、画面クラスごと差し替える話になる。
-- そこで **この画面だけ ini を自前で読んで**言語に追従させる。→ docs/game-setting.md
local LANG_INI  = { ["jp_"]="ja", ["en_"]="en", ["kor_"]="ko" }
local LangCache = {}   -- ini 名 -> { セクション -> { キー -> 値 } } / 読めなければ false
local LangCur          -- この訪問で使う ini 名。根の InitCommand で捨てる

local function LangLoad(name)
	if LangCache[name] ~= nil then return LangCache[name] end
	local raw
	pcall(function()
		local f = RageFileUtil:CreateRageFile()
		if f:Open(THEME:GetCurrentThemeDirectory().."Languages/"..name..".ini", 1) then
			raw = f:Read() f:Close()
		end
		f:destroy()
	end)
	local t = false
	if type(raw) == "string" and raw ~= "" then
		t = {}
		local sec
		-- IMPORTANT: キーは空白やタブの字下げを含み、値の中に " = " が入ることもある
		-- (→ CLAUDE.md)。最初の = で切り、キーの前後だけ削る。
		for line in raw:gmatch("[^"..string.char(13)..string.char(10).."]+") do
			local s = line:match("^%s*%[(.+)%]%s*$")
			if s then
				sec = s
				t[sec] = t[sec] or {}
			elseif sec then
				local k, v = line:match("^%s*(.-)%s*=(.*)$")
				-- 値の中の改行はリテラルの \n 2 文字。エンジンと同じく実改行に直す。
				if k and k ~= "" then t[sec][k] = (v:gsub(string.char(92).."n", string.char(10))) end
			end
		end
	else
		Trace("[Options] Languages/"..name..".ini が読めません。エンジンの言語で出します")
	end
	LangCache[name] = t
	return t
end

-- 言語に追従する文字列。選んだ言語 -> 英語 -> エンジンの言語 の順に落ちる。
local function LStr(section, key)
	if LangCur == nil then LangCur = LANG_INI[Language()] or "en" end
	if LangCur ~= THEME:GetCurLanguage() then
		for _, name in ipairs({ LangCur, "en" }) do
			local t = LangLoad(name)
			if t and t[section] and t[section][key] ~= nil then return t[section][key] end
		end
	end
	return THEME:GetString(section, key)
end


local PREVIEW_FIT_W   = 300     -- 説明欄に収める最大の幅(exp.png は 446)
local PREVIEW_FIT_H   = 120     -- 同 高さ(exp.png は 138)
local PREVIEW_Y       = 0       -- 説明欄の中心からの上下

-- 行ごとの設定。**この表にある行だけプレビューを出す**。
--   crop    … 0〜1 の割合。描画矩形そのものを削る(画像は加工しない)
--   maxzoom … 拡大の上限。小さい画像を引き伸ばしてぼかさないため
--
--   DanceStage    … **上端の曲線を落とし、そのぶん下を広げる**(2026-09-14 ユーザー指定)。
--     IMPORTANT: 曲線が終わって全幅になるのは **825x925 のカードで y=40**
--     (`DanceStages/*/Card.png` 56 枚とも同じ)。共有素材 `stages_{default,random}.png`
--     は 824x924 で y=39。**どちらも収まるよう 0.045 で切る**(924 x 0.045 = 41.6px)。
--     見える高さは変えない(t を増やしたぶん b を減らす。0.045 + 0.295 = 0.34)。
--   Characters    … PLAYER SETTING の Card.png と同じ値(CARD_CROP_SCALE = 0.775 / 上下は上寄り)
--   ArrowTypePlay … `Player Option SampleImages/NoteSkins/<大文字名>_option.png`(92x92。X だけ 94x94)。
--     正方形で余白が無いので**削らない**。**等倍を上限**にする(引き伸ばすとぼける)
local PREVIEW_ROWS = {
	DanceStage    = { crop = { l = 0,           r = 0,           t = 0.045, b = 0.295 } },
	Characters    = { crop = { l = (1-0.775)/2, r = (1-0.775)/2, t = 0.085, b = 1 - 0.775 - 0.085 } },
	ArrowTypePlay = { crop = { l = 0,           r = 0,           t = 0,     b = 0     }, maxzoom = 1 },
}

local CONSTANT_ROW_INDEX = nil
for i, key in ipairs(rownames) do
	if key == "Constant" then
		CONSTANT_ROW_INDEX = i - 1
		break
	end
end

local function GetOptionName(screen, idx)
    return screen:GetOptionRow(idx-1):GetName();
end

local exitIndex = #rownames

-- ASSIST : 行名 → エンジンの行 index(0 始まり)。
-- IMPORTANT: 上の rownames に入っているのは metrics の **Line キー名**であって行名ではない
-- (ゲージ行のキーは "Risky" だが行名は "Gauge")。行名で引くときは実行時に走査すること。
-- 画面が用意できてから 1 回だけ走査してキャッシュする。
-- IMPORTANT: **キャッシュしない**。BGAnimation の定義は画面訪問ごとに読み直されないことがあり、
-- ScreenPlayerOptions(Gauge / Cut …)と ScreenPlayerOptionsDan(GaugeDan / CutDan …)で
-- 行構成が違うため、持ち越すと別の行を指す。呼ばれるのは左右キーとフォーカス移動のときだけで、
-- しかも呼ぶのはアシスト 3 行だけなので、毎回走査しても実質ゼロコスト。
local function RowIndexByName(sc, want)
	for i = 0, #rownames - 1 do
		local ok, n = pcall(function() return sc:GetOptionRow(i):GetName() end)
		if not ok or type(n) ~= "string" then return nil end
		if n == want then return i end
	end
	return nil
end

-- ASSIST : ゲージ行のフォーカスがフレア(FLARE Ⅰ〜EX)か。
-- 段位は行名が GaugeDan なので nil になり、常に false = ロックしない。
local function FlareGaugeFocused(sc)
	if not sc then return false end
	local gi = RowIndexByName(sc, "Gauge")
	if gi == nil then return false end
	if type(IsFlareGaugeChoice) ~= "function" then return false end
	local ok, c = pcall(function() return sc:GetOptionRow(gi):GetChoiceInRowWithFocus(pn) end)
	return ok and IsFlareGaugeChoice(c)
end

-- CONSTANT : APPEARANCE 行のフォーカスが HIDDEN / SUDDEN / STEALTH か(2026-10-28。APPEARANCE が優先)。
-- この間は CONSTANT 行を OFF、表示時間の行と一緒に赤ロックで描く(フォーカスは触らない =
-- 外せば元の値に戻る)。動かさない側は ScreenPlayerOptions underlay/default.lua の見張り。
local function AppearanceBlocksConstant(sc)
	if type(CSpeedActive)=="function" and CSpeedActive(pn,sc) then return true end
	if not sc then return false end
	if type(CONSTANT_BLOCKING_APPEARANCE) ~= "table" or type(AppearancePlusChoices) ~= "function" then return false end
	if CONSTANT_ROW_INDEX == nil then return false end
	local ai = RowIndexByName(sc, "AppearancePlus")
	if ai == nil then return false end
	local ok, c = pcall(function() return sc:GetOptionRow(ai):GetChoiceInRowWithFocus(pn) end)
	if not ok or type(c) ~= "number" then return false end
	return CONSTANT_BLOCKING_APPEARANCE[AppearancePlusChoices()[c + 1]] == true
end

-- IMPORTANT: **local にすること。** このファイルは P1 / P2 で 2 回読まれる(pn が違う)。
-- グローバルだと後から読まれた P2 の定義で上書きされ、P1 の説明文が P2 のカーソルを見ていた
-- (2026-10-01 実機: VERSUS で 1P の説明文が 2P を動かしたときだけ変わる)。
local function setting(self,screen)
	local screen = SCREENMAN:GetTopScreen();
	local index = screen:GetCurrentRowIndex(pn);
	local row = screen:GetOptionRow(index);
	local name = row:GetName();
	local choice = row:GetChoiceInRowWithFocus(pn);
	-- ASSIST : フレアで固定中の行は、値と同じ強制値の説明を出す。
	-- IMPORTANT: ロック中でも**裏ではフォーカスが動く**(上書きしているのは値の表示だけ)。
	-- ここを素のフォーカスのまま使うと、実際には選べない選択肢の説明が出てしまう。
	-- 値を描く側(下の ChoiceToText の手前)と同じ判定にすること。片方だけ直すと食い違う。
	if ASSIST_FORCED_CHOICE[name] ~= nil and FlareGaugeFocused(screen) then
		choice = ASSIST_FORCED_CHOICE[name]
	end
	if name == "Constant" and AppearanceBlocksConstant(screen) then choice = 0 end
	local dsf = DDRSelForced(name, choice)
	if dsf ~= nil then choice = dsf end
	if name=="Characters" and DanceStageNoneFocused(screen,pn) then choice=#GetAllCharacterNames()-1 end
	-- プレビュー画像を出す行(PREVIEW_ROWS)は説明欄をその絵に使うので、説明文は出さない。
	-- IMPORTANT: **metrics の `<行名>Explanation` を false にして消してはいけない。**
	-- あのメトリックは `ChoiceToText` が「選択肢の文字を出すか」の判定にも使っており、
	-- false にすると**値の文字ごと消える**(2026-09-14 に ARROW TYPE で踏んだ)。
	if PREVIEW_ROWS[name] then
		local key
		if name=="DanceStage" and GetAllDanceStagesNames()[choice+1]=="NONE" then key="DanceStageNone" end
		if name=="Characters" and GetAllCharacterNames()[choice+1]=="None" then key="CharacterNone" end
		self:wrapwidthpixels(EXP_WRAP):zoom(EXP_ZOOM):maxwidth(EXP_MAXWIDTH)
		self:settext(key and LStr("OptionItemExplanations",key) or "");
		return;
	end
	-- CONSTANT の表示時間は選択肢が 291 個あるので、選択肢ごとではなく行で 1 つの説明にする。
	if name == "ConstantMs" then
		self:settext(LStr("OptionItemExplanations","ConstantMsAny"));
	elseif THEME:GetMetric( "ScreenOptionsMaster",name.."Explanation" ) then
		-- APPEARANCE は OPTION SET で選択肢を間引くので対訳の番号を読み替える(→ Scripts/03 OptionRow.lua)
		if type(OptionItemIndex) == "function" then choice = OptionItemIndex(name, choice) end
		local key = name..tostring(choice)
		self:settext(LStr("OptionItemExplanations",key));
		-- 公式の改行位置どおりに出す説明(自動の折り返しをせず、いちばん長い行が欄に収まるよう全体を縮める)
		if EXP_NOWRAP[key] then
			self:wrapwidthpixels(4000):maxwidth(0):zoom(EXP_ZOOM)
			local w = self:GetWidth()
			if w and w > EXP_WRAP then self:zoom(EXP_ZOOM * EXP_WRAP / w) end
		else
			self:wrapwidthpixels(EXP_WRAP):zoom(EXP_ZOOM):maxwidth(EXP_MAXWIDTH)
		end
	else self:settext("");
	end;
end;

-- IMPORTANT: 第 1 引数の名前が外側の rownames(一覧)を隠す。この中の rownames は行 1 つ分の文字列。
local function MakeRow(rownames, idx)
     --the first row begins with focus
     local hasFocus = idx == 1;
     local function IsExitRow()
         return idx == exitIndex;
     end

     -- 変更できない行かどうか。行名は画面が用意できてからでないと取れないため、
     -- 取れない間は nil を返し、呼び出し側で queuecommand して待つ
     -- (このファイルの既存の作法と同じ)。
     local function IsLockedRow()
         local sc = SCREENMAN:GetTopScreen();
         if not sc then return nil end
         local ok, name = pcall(function() return GetOptionName(sc, idx) end);
         if not ok or type(name) ~= "string" then return false end
         if name:sub(-3) == "Dan" then return true end
         if name=="Characters" and DanceStageNoneFocused(sc,pn) then return true end
         -- CONSTANT TIME は CONSTANT 行のフォーカスが OFF(0)の間だけロック(本家 DDR WORLD と同じ見た目)。
         -- 値を動かさない側は ScreenPlayerOptions underlay/default.lua(毎フレームの見張り)。
         if name == "ConstantMs" and CONSTANT_ROW_INDEX then
             if AppearanceBlocksConstant(sc) then return true end
             local okC, c = pcall(function() return sc:GetOptionRow(CONSTANT_ROW_INDEX):GetChoiceInRowWithFocus(pn) end)
             return okC and c == 0
         end
         -- CONSTANT : APPEARANCE が HIDDEN / SUDDEN / STEALTH の間は CONSTANT 行も固定(OFF で描く)
         if name == "Constant" and AppearanceBlocksConstant(sc) then return true end
         -- ASSIST : フレアゲージ選択中はアシスト 3 行を固定
         -- (カット OFF / フリーズ ON / 同時踏み ON)。値を動かさない側は
         -- ScreenPlayerOptions underlay/default.lua(毎フレームの見張り)。
         if ASSIST_FORCED_CHOICE[name] ~= nil and FlareGaugeFocused(sc) then return true end
         -- DDR SELECTION : 1st-5th の強制オプション(「矢印の表示時間」も CONSTANT OFF に合わせて固定)
         return false
     end
     -- END_STOP : この行でその向きへまだ動かせるか(端なら false)。
     -- 取れないときは true(= 従来どおり両方出す)に倒す。
     local function CanMoveInRow(dir)
         if IsLockedRow() then return false end
         local sc = SCREENMAN:GetTopScreen()
         if not sc then return true end
         local okAll, c, num = pcall(function()
             local row = sc:GetOptionRow(idx-1)
             return row:GetChoiceInRowWithFocus(pn), row:GetNumChoices()
         end)
         if not okAll or type(c) ~= "number" or type(num) ~= "number" then return true end
         if dir < 0 then return c > 0 end
         return c < num - 1
     end
	return Def.ActorFrame{
		Name="Row"..idx;
		OnCommand=function(self)
			self:playcommand(hasFocus and "GainFocus" or "LoseFocus");
		end;
		ChangeRowMessageCommand=function(self,param)
            if param.PlayerNumber ~= pn then return end
			if param.RowIndex+1 == idx then
                if not hasFocus then
                    hasFocus = true;
				    self:stoptweening();
				    self:queuecommand("GainFocus");
                end;
			elseif hasFocus then
                hasFocus = false;
				self:queuecommand("LoseFocus");
			end;
		end;
		--LINE LEFT
		LoadActor("base")..{
			GainFocusCommand=function(s) 
				if IsLockedRow() then
					s:diffuse(LOCKED_COLOR)
				elseif GetCurrentModel() == "Gold" then
					s:diffuse(color("#84ffff"))
				else
					s:diffuse(color("#ffee00"))
				end
			end,
			LoseFocusCommand=cmd(diffuse,color("0,0,0,1"));
			-- ASSIST : ロック状態が変わったら塗り直す。bsln / 値テキストと歩調を揃えないと
			-- 「下線だけ赤・枠は通常色」という半端な見た目になる。
			-- フォーカスしている行だけ(LoseFocus 中の行を赤くしないため)。
			[p"MenuLeft%MessageCommand"]=function(s) if hasFocus then s:playcommand("GainFocus") end end,
			[p"MenuRight%MessageCommand"]=function(s) if hasFocus then s:playcommand("GainFocus") end end,
			[q"MenuLeft%MessageCommand"]=function(s) if hasFocus then s:playcommand("GainFocus") end end,
			[q"MenuRight%MessageCommand"]=function(s) if hasFocus then s:playcommand("GainFocus") end end,
		};
		Def.Quad{
			InitCommand=cmd(setsize,4,15;diffuse,color("0,0,0,1");xy,-132,0);
			GainFocusCommand=cmd(diffuse,color("0,0,0,1"));
			LoseFocusCommand=function(self)
				if GetCurrentModel() == "Gold" then
					self:diffuse(color("#8b000e"));
				else
					self:diffuse(color("#00d8ff"));
				end;
			end;
		};
		--LINE OPTIONS
		LoadActor("type.png")..{
			InitCommand=cmd(diffuse,color("0,0,0,1");x,64;setsize,142,30);
		};
		LoadActor("type line.png")..{
			InitCommand=function(s)
				if GetCurrentModel() == "Gold" then
					s:diffuse(color("#dac42e"))
				else
					s:diffuse(color("#00ffde"))
				end
				s:x(64):setsize(142,30)
			end,
		};
		LoadActor("bsln")..{
			-- 固定行はフォーカスの有無によらず赤のままにする。
			OnCommand=function(s) s:queuecommand("LockColor") end,
			LockColorCommand=function(s)
				local locked = IsLockedRow()
				if locked == nil then s:queuecommand("LockColor") return end
				if locked then s:diffuse(LOCKED_COLOR) else s:diffuse(color("1,1,1,1")) end
			end,
			-- CONSTANT 行を動かすと CONSTANT TIME のロック状態が変わるので、左右のたびに引き直す
			[p"MenuLeft%MessageCommand"]=function(s) s:queuecommand("LockColor") end,
			[p"MenuRight%MessageCommand"]=function(s) s:queuecommand("LockColor") end,
			-- ASSIST : ゲージ行は両者共通なので、相手の左右でもロック状態が変わる
			[q"MenuLeft%MessageCommand"]=function(s) s:queuecommand("LockColor") end,
			[q"MenuRight%MessageCommand"]=function(s) s:queuecommand("LockColor") end,
		};
		LoadFont("_avenirnext lt pro bold Bold 20px")..{
			-- 日本語の行名は全角 1 文字 = 20 なので最長の 9 文字(タイミング別カット)で 180。
			-- IMPORTANT: maxwidth を 180 未満にするとそこだけ**横だけ潰れて**大きさが不揃いになる。
			-- zoom とセットで動かすこと(180 x 0.625 = 112.5 で従来の占有幅と同じ)。→ docs/game-setting.md
			InitCommand=cmd(x,-122;uppercase,true;halign,0;zoom,0.625;maxwidth,180);
			OnCommand=function(s) s:queuecommand("Set") end,
			SetCommand=function(self)
                local screen = SCREENMAN:GetTopScreen();
                if screen then
                     self:settext(LStr("OptionTitles",GetOptionName(screen, idx)));
                 else
                     --okay my theory here is if the top screen isn't ready
                     --yet for some reason we should keep trying until it is.
                     --is that right? -tertu
                     self:queuecommand("Set");
                end;
			end;
			-- 固定行は背景が赤になるので、黒文字だと読みにくい。白のままにする。
			GainFocusCommand=function(s)
				if IsLockedRow() then s:diffuse(color("1,1,1,1")) else s:diffuse(color("0,0,0,1")) end
			end,
			LoseFocusCommand=cmd(diffuse,color("1,1,1,1"));
			-- ASSIST : 枠(base)と同じ理由で塗り直す
			[p"MenuLeft%MessageCommand"]=function(s) if hasFocus then s:playcommand("GainFocus") end end,
			[p"MenuRight%MessageCommand"]=function(s) if hasFocus then s:playcommand("GainFocus") end end,
			[q"MenuLeft%MessageCommand"]=function(s) if hasFocus then s:playcommand("GainFocus") end end,
			[q"MenuRight%MessageCommand"]=function(s) if hasFocus then s:playcommand("GainFocus") end end,
		};
		--SPEED DISPLAY
		Def.ActorFrame{
			Condition=SpeedDisplay();
			Name="Row Name";
				OnCommand=function(s) s:queuecommand("Set") end,
				SetCommand=function(self)
					if not IsExitRow() then
						local screen = SCREENMAN:GetTopScreen();
						local song = GAMESTATE:GetCurrentSong()
						if screen then
							if GetOptionName(screen,idx) == "Speed" then
								if song then
									self:visible(true)
									self:y(-39)
								end
							end
						else
							self:queuecommand("Set");
						end;
					end;
				end;
				GainFocusCommand=function(s) s:finishtweening()
					local screen = SCREENMAN:GetTopScreen();
						local song = GAMESTATE:GetCurrentSong()
					if GetOptionName(screen,idx) == "Speed" then
						s:diffusealpha(1)
					else
						s:diffusealpha(0)
					end
				end,
				LoseFocusCommand=function(s) s:finishtweening():diffusealpha(0) end,
				[p"MenuLeft%MessageCommand"]=function(s) s:playcommand("Set") end,
				[p"MenuRight%MessageCommand"]=function(s) s:playcommand("Set") end,
			LoadActor("base")..{ InitCommand=function(s) s:diffuse(color("0,0,0,1")):visible(SpeedDisplay()) end, };
			LoadActor("bsln")..{ InitCommand=function(s) s:visible(SpeedDisplay()) end, };
			LoadActor("type line")..{ 
				InitCommand=function(s) s:x(64):setsize(142,30):visible(SpeedDisplay())
					if GetCurrentModel() == "Gold" then
						s:diffuse(color("#dac42e"))
					else
						s:diffuse(color("#00d8ff"))
					end
				end, 
			};
			LoadFont("_avenirnext lt pro bold Bold 20px")..{
				InitCommand=function(s) s:visible(SpeedDisplay()):settext("CURRENT BPM"):x(-67):zoom(0.78):maxwidth(150) end,
			};
			Def.Quad{
				InitCommand=function(s) s:setsize(4,15):xy(-132,0):visible(SpeedDisplay())
					if GetCurrentModel() == "Gold" then
						s:diffuse(color("#8b000e"));
					else
						s:diffuse(color("#00d8ff"));
					end;
				end;
			};
		};
		LoadFont("_avenirnext lt pro bold Bold 20px")..{
			Name="Row Name";
            Text="";
			Condition=SpeedDisplay();
			OnCommand=function(s) s:queuecommand("Set") end,
			SetCommand=function(self)
                if not IsExitRow() then
					local screen = SCREENMAN:GetTopScreen();
					local song = GAMESTATE:GetCurrentSong()
                    if screen then
                        if GetOptionName(screen,idx) == "Speed" then
							if song then
								local speedmult = screen:GetOptionRow(0):GetChoiceInRowWithFocus(pn)
								local speedstring = LStr("OptionItemNames","Speed"..speedmult)
                                local cvalue=speedstring:match("[Cc](%d+)")
                                if cvalue then text="C"..cvalue
                                elseif song:IsDisplayBpmRandom() or song:IsDisplayBpmSecret() then text="?"
                                else
                                    text=OptionChartBPMText(song,GAMESTATE:GetCurrentSteps(pn),tonumber((speedstring:gsub("x",""))))
                                end
								self:settext(text);
								self:xy(65,-39)
								self:zoom(0.9):maxwidth(155)
							end
						end
                    else
                        --okay my theory here is if the top screen isn't ready
                        --yet for some reason we should keep trying until it is.
                        --is that right? -tertu
                        self:queuecommand("Set");
                    end;
                end;
			end;
			GainFocusCommand=function(s) s:finishtweening():diffusealpha(1) end,
			LoseFocusCommand=function(s) s:finishtweening():diffusealpha(0) end,
			[p"MenuLeft%MessageCommand"]=function(s) s:playcommand("Set") end,
			[p"MenuRight%MessageCommand"]=function(s) s:playcommand("Set") end,
		};
		--SPEED DISPLAY
		
		LoadFont("_avenirnext lt pro bold Bold 20px")..{
			InitCommand=cmd(x,64;uppercase,true;zoom,0.8;maxwidth,150);
			OnCommand=cmd(queuecommand,"Set");
			SetCommand=function(self)
				local screen = SCREENMAN:GetTopScreen();
				if screen then
					local name = GetOptionName(screen, idx);
                    local choice = screen:GetOptionRow(idx-1):GetChoiceInRowWithFocus(pn);
                    -- ASSIST : フレアで固定中は強制値を描く(ConstantMs のロック中と同じ作法)。
                    -- フォーカスそのものは触らないので、フレアを外せば元の値に戻る。
                    local assistLocked = false
                    if ASSIST_FORCED_CHOICE[name] ~= nil and FlareGaugeFocused(screen) then
                        choice = ASSIST_FORCED_CHOICE[name]
                        assistLocked = true
                    end
                    -- CONSTANT : APPEARANCE ロック中は OFF を白文字で描く(アシストの固定と同じ見た目)
                    if name == "Constant" and AppearanceBlocksConstant(screen) then
                        choice = 0
                        assistLocked = true
                    end
                    local dsf2 = DDRSelForced(name, choice)
                    if name=="Characters" and DanceStageNoneFocused(screen,pn) then choice=#GetAllCharacterNames()-1 end
                    if dsf2 ~= nil then choice = dsf2 end
                    local function ChoiceToText(choice)
                        if THEME:GetMetric("ScreenOptionsMaster",name.."Explanation") then
                            -- APPEARANCE は OPTION SET で選択肢を間引くので対訳の番号を読み替える
                            if type(OptionItemIndex) == "function" then choice = OptionItemIndex(name, choice) end
                            return LStr("OptionItemNames",name..tostring(choice))
                        else
                            return ""
                        end
                    end
					if name ~= "NoteSkins" and name ~= "DanceStage" and name ~= "Characters" and name ~= "VisualDelaySeconds" and name ~= "ConstantMs" then
						--normal option, handle default choice coloring.
                        local ChoiceText = ChoiceToText(choice)
                        --for most options, 0 is the default choice, for Speed it is 3.
						-- DAN_MODE : 段位のゲージ値は金のグラデーションにする。
						-- 既定選択肢(index 0)なので、放っておくと他と同じ緑になる。
						if name == "GaugeDan" then
							self:diffuse(color("#FFFFEA")):diffusetopedge(color("#DFD877"));
						elseif assistLocked then
							-- ASSIST : フレアで固定中。枠が赤くなるので文字は白にする。
							-- 強制値は既定選択肢なので、放っておくと下の緑判定に当たってしまう。
							self:diffuse(color("1,1,1,1"));
						elseif ChoiceText and ChoiceText == ChoiceToText(name == "Speed" and 3 or 0) then
							self:diffuse(color("#06ff06")):diffusetopedge(color("#74ff74"));
						else
							-- ゲージ行は既定(NORMAL)以外をすべて赤にする。
							-- FLARE も LIFE4 / RISKY と同じ扱い。
							if name == "Gauge" or ChoiceText == "LIFE4" or ChoiceText == "RISKY" then
								self:diffuse(color("#ff0606")):diffusetopedge(color("#ff7474"));
							elseif ASSIST_FORCED_CHOICE[name] ~= nil then
								-- ASSIST : アシスト系(CUT / FREEZE / JUMP)が既定値でない
								-- = アシストが掛かっている。桃のグラデーションにする。
								self:diffuse(ASSIST_COLOR_BOTTOM):diffusetopedge(ASSIST_COLOR_TOP);
							else
								self:diffuse(color("1,1,1,1"));
							end
						end;
                        self:settext(ChoiceText);
					elseif name == "NoteSkins" then
						self:settext(NOTESKIN:GetNoteSkinNames()[choice+1])
					elseif name == "DanceStage" then
						local DanceStagesNames = GetAllDanceStagesNames()
						if choice == 0 then
							self:settext("DEFAULT"):diffuse(color("#06ff06")):diffusetopedge(color("#74ff74"))
						elseif choice == 1 then
							self:settext("RANDOM"):diffuse(color("1,1,1,1"))
						else		
							self:settext(DanceStagesNames[choice+1]):diffuse(color("1,1,1,1"))
						end
					elseif name == "Characters" then
						if GetUserPref("OptionRowGameplayBackground")=='DanceStages' then
							local chars = GetAllCharacterNames()
							if choice == 0 then
								self:settext("Random"):diffuse(color("#06ff06")):diffusetopedge(color("#74ff74"))
							else
								self:settext(chars[choice+1]=="None" and "NONE" or chars[choice+1]):diffuse(color("1,1,1,1"))
							end;
						elseif GetUserPref("OptionRowGameplayBackground")=='SNCharacters' then
							if choice == 0 then
								self:settext("OFF"):diffuse(color("#06ff06")):diffusetopedge(color("#74ff74"))
							else
								self:settext(Characters.GetAllCharacterNames()[choice]):diffuse(color("1,1,1,1"))
							end;
						end
					elseif name == "ConstantMs" then
						-- CONSTANT の表示時間。CONSTANT 行のフォーカスが OFF の間はロック(赤枠・白文字。
						-- 行数は固定で消せないため)。ON のとき既定値は緑、それ以外は白。
						local ms = ConstantMsFromIndex(choice + 1)
						local active = false
						if CONSTANT_ROW_INDEX then
							-- CONSTANT 行のフォーカスが ON(1)のときだけ効く
							local constChoice = screen:GetOptionRow(CONSTANT_ROW_INDEX):GetChoiceInRowWithFocus(pn)
							active = (constChoice == 1) and not AppearanceBlocksConstant(screen)
						end
						if not active then
							-- ロック中: エンジンが一瞬動かした値を見せず、見張り(underlay/default.lua)が固定した値を描く
							local stable = (type(CONSTANT_MS_FOCUS) == "table") and CONSTANT_MS_FOCUS[pn] or nil
							if type(stable) == "number" then ms = ConstantMsFromIndex(stable + 1) end
						end
						self:settext(ms .. "ms")
						if not active then
							-- ロック中(CONSTANT が OFF)。枠が赤くなるので文字は白
							self:diffuse(color("1,1,1,1"))
						elseif ms == CONSTANT_MS_DEFAULT then
							self:diffuse(color("#06ff06")):diffusetopedge(color("#74ff74"))
						else
							self:diffuse(color("1,1,1,1"))
						end
					elseif name == "VisualDelaySeconds" then
						if choice == 0 then
							self:settext("-5"):diffuse(color("1,1,1,1"))
						elseif choice == 1 then
							self:settext("-4"):diffuse(color("1,1,1,1"))
						elseif choice == 2 then
							self:settext("-3"):diffuse(color("1,1,1,1"))
						elseif choice == 3 then
							self:settext("-2"):diffuse(color("1,1,1,1"))
						elseif choice == 4 then
							self:settext("-1"):diffuse(color("1,1,1,1"))
						elseif choice == 5 then
							self:settext("±0"):diffuse(color("#06ff06")):diffusetopedge(color("#74ff74"))
						elseif choice == 6 then
							self:settext("+1"):diffuse(color("1,1,1,1"))
						elseif choice == 7 then
							self:settext("+2"):diffuse(color("1,1,1,1"))
						elseif choice == 8 then
							self:settext("+3"):diffuse(color("1,1,1,1"))
						elseif choice == 9 then
							self:settext("+4"):diffuse(color("1,1,1,1"))
						elseif choice == 10 then
							self:settext("+5"):diffuse(color("1,1,1,1"))
						end
					else
						self:settext("")
					end;
				end;
			end;
			[p"MenuLeft%MessageCommand"]=function(s) s:queuecommand("Set") end,
	        [p"MenuRight%MessageCommand"]=function(s) s:queuecommand("Set") end,
			-- ASSIST : ゲージ行は OneChoiceForAllPlayers なので、相手の左右でも
			-- 自分のアシスト 3 行の表示(強制値かどうか)が変わる
			[q"MenuLeft%MessageCommand"]=function(s) s:queuecommand("Set") end,
			[q"MenuRight%MessageCommand"]=function(s) s:queuecommand("Set") end,
			-- DAN_MODE : 固定行で左右を押したときの「行き止まり」表現。
			-- 動きは Legacy の InvalidCommand と同値(1/60 秒刻みで左右に振る)。
			-- 送出は default.lua のブザー処理と同じ場所。
			LockedRowInvalidMessageCommand=function(s, param)
				if param.PlayerNumber ~= pn then return end
				if param.RowIndex + 1 ~= idx then return end
				s:stoptweening()
				s:linear(1/60):addx(-5):linear(1/60):addx(10):linear(1/60):addx(-10)
				s:linear(1/60):addx(10):linear(1/60):addx(-5)
				s:queuecommand("Set")   -- 戻された値で描き直す
			end,
		};
		-- END_STOP : 行き止まり方式(metrics の WrapValueInRow=false)に合わせ、
		-- **動かせる方向のカーソルだけ**出す(2026-09-18 ユーザー指定)。
		-- 選択肢が 1 つしかない行(段位の固定行 / Exit)は両方とも出ない。
		LoadActor(THEME:GetPathG("","_shared/"..Model().."cursor"))..{
			InitCommand=cmd(zoom,0.75;x,-20;diffusealpha,1;bounce;effectmagnitude,3,0,0;effectperiod,1);
			GainFocusCommand=function(s) s:playcommand("EndStop") end,
			LoseFocusCommand=function(s) s:visible(false) end,
			EndStopCommand=function(s) s:visible(hasFocus and CanMoveInRow(-1)) end,
			[p"MenuLeft%MessageCommand"]=function(s) s:queuecommand("EndStop") end,
			[p"MenuRight%MessageCommand"]=function(s) s:queuecommand("EndStop") end,
			[q"MenuLeft%MessageCommand"]=function(s) s:queuecommand("EndStop") end,
			[q"MenuRight%MessageCommand"]=function(s) s:queuecommand("EndStop") end,
		};
		LoadActor(THEME:GetPathG("","_shared/"..Model().."cursor"))..{
			InitCommand=cmd(zoom,0.75;x,146;diffusealpha,1;zoomx,-0.75;bounce;effectmagnitude,-3,0,0;effectperiod,1);
			GainFocusCommand=function(s) s:playcommand("EndStop") end,
			LoseFocusCommand=function(s) s:visible(false) end,
			EndStopCommand=function(s) s:visible(hasFocus and CanMoveInRow(1)) end,
			[p"MenuLeft%MessageCommand"]=function(s) s:queuecommand("EndStop") end,
			[p"MenuRight%MessageCommand"]=function(s) s:queuecommand("EndStop") end,
			[q"MenuLeft%MessageCommand"]=function(s) s:queuecommand("EndStop") end,
			[q"MenuRight%MessageCommand"]=function(s) s:queuecommand("EndStop") end,
		};
	};
end;

local RowList = {};
for i=1,#rownames do
	RowList[#RowList+1] = MakeRow(rownames[i],i)
end;

local displayRoot, notifiedRow
local t = Def.ActorFrame{
	InitCommand=function(s) displayRoot = s; s:x(base_x()) LangCur = nil end,
	ChangeRowMessageCommand=function(_, param)
		if param and param.PlayerNumber == pn then notifiedRow = param.RowIndex end
	end,
	OnCommand=cmd(diffusealpha,1;sleep,0.05;diffusealpha,0;sleep,0.05;diffusealpha,1;sleep,0.05;diffusealpha,0;sleep,0.05;diffusealpha,1;sleep,0.05;diffusealpha,0;sleep,0.05;linear,0.05;diffusealpha,1);
	OffCommand=cmd(diffusealpha,1;sleep,0.05;diffusealpha,0;sleep,0.05;diffusealpha,1;sleep,0.05;diffusealpha,0;sleep,0.05;diffusealpha,1;sleep,0.05;diffusealpha,0;sleep,0.05);

	Def.ActorScroller{
		Name="ListScroller";
		SecondsPerItem=0.1;
		NumItemsToDraw=30;
		InitCommand=cmd(y,SCREEN_CENTER_Y-26);
		TransformFunction=function(self,offsetFromCenter,itemIndex,numItems)
			self:y( offsetFromCenter * 40 );
		end;
		children = RowList;
        ChangeRowMessageCommand=function(s,param)
            local screen = SCREENMAN:GetTopScreen{};
			if param.PlayerNumber == pn then
				s:SetDestinationItem(screen:GetCurrentRowIndex(param.PlayerNumber))
            end
		end
	};
	Def.ActorFrame{
		InitCommand=function(s) s:y(_screen.cy-150) end,
		LoadActor(Model().."header");
		LoadActor(Language().."text");
	};
	Def.ActorFrame{
		InitCommand=cmd(y,SCREEN_CENTER_Y+215);
		LoadActor("exp.png");
		-- B-8 : DANCESTAGE / CHARACTER のプレビュー(上の PREVIEW_* を参照)。
		-- IMPORTANT: **行フレームの中に置かない。** 行と一緒に上下してしまう。
		-- 説明欄の子にすれば位置が固定される。
		Def.Sprite{
			Name="RowPreview";
			InitCommand=function(s) s:visible(false) end,
			BeginCommand=function(s) s:queuecommand("Set") end,
			[p"MenuLeft%MessageCommand"]=function(s) s:playcommand("Set") end,
			[p"MenuRight%MessageCommand"]=function(s) s:playcommand("Set") end,
			ChangeRowMessageCommand=function(s,param)
				if param.PlayerNumber == pn then s:playcommand("Set") end
			end;
			SetCommand=function(s)
				local screen = SCREENMAN:GetTopScreen();
				if not screen then s:queuecommand("Set") return end
				local ok, row = pcall(function() return screen:GetOptionRow(screen:GetCurrentRowIndex(pn)) end)
				if not ok or not row then s:visible(false) return end
				local name = row:GetName()
				local def = PREVIEW_ROWS[name]
				if def == nil then s:visible(false) return end
				local crop = def.crop
				local choice = row:GetChoiceInRowWithFocus(pn)
				local path = nil

				if name == "DanceStage" then
					local list = GetAllDanceStagesNames()
					if choice == 0 then
						path = THEME:GetPathG("","_shared/stages_default")
					elseif choice == 1 then
						path = THEME:GetPathG("","_shared/stages_random")
					else
						-- IMPORTANT: Card.png を持たないステージがある。**存在を確かめてから読む**
						-- (無いパスを読むと起動が止まる)。
						local card = "/DanceStages/" .. tostring(list[choice+1]) .. "/Card.png"
						local okE, exists = pcall(function() return FILEMAN:DoesFileExist(card) end)
						if okE and exists then path = card end
					end
				elseif name == "ArrowTypePlay" then
					-- ARROW TYPE。`ARROW_TYPES`(Scripts/04 Other.lua)の並びと 1 対 1。
					-- IMPORTANT: **optional で引く**(第 3 引数 true)。無い名前を非 optional で
					-- 引くと起動が止まる。前方一致は `<名前>_option` で 1 件に絞れる
					-- (`NORMAL.png` は `NORMAL_option` の前方一致に当たらない)。
					local e = ARROW_TYPES and ARROW_TYPES[choice+1]
					if e then
						local f = "Player Option SampleImages/NoteSkins/" .. string.upper(e.name) .. "_option"
						local okP, got = pcall(function() return THEME:GetPathG("", f, true) end)
						if okP and got ~= nil and got ~= "" then path = got end
					end
				else
					-- CHARACTER。Random / None と Card.png の無いキャラは出さない。
					local names = GetAllCharacterNames()
					local n = names and names[choice+1]
					if DanceStageNoneFocused(screen,pn) then n="None" end
					if type(n) == "string" and n ~= "Random" and n ~= "None" then
						local card = DDRCharacterMotions.Card(n)
						if card then path = card end
					end
				end

				if path == nil or path == "" then s:visible(false) return end

				-- IMPORTANT: スプライトは 2 行で共用。前の行の crop / zoom を毎回戻す。
				s:visible(true):Load(path)
					:cropleft(0):cropright(0):croptop(0):cropbottom(0):zoom(1)
				local texW, texH = 825, 925
				pcall(function() texW, texH = s:GetWidth(), s:GetHeight() end)
				local visW = texW * (1 - crop.l - crop.r)
				local visH = texH * (1 - crop.t - crop.b)
				if visW <= 0 or visH <= 0 then s:visible(false) return end
				local z = math.min(PREVIEW_FIT_W / visW, PREVIEW_FIT_H / visH)
				if def.maxzoom and z > def.maxzoom then z = def.maxzoom end
				-- 上下を非対称に削ると残った帯の中心が原点からずれる(→ docs/game-setting.md)。
				local shift = (crop.t - crop.b) / 2 * texH * z
				s:cropleft(crop.l):cropright(crop.r):croptop(crop.t):cropbottom(crop.b)
					:zoom(z):xy(0, PREVIEW_Y - shift)
			end;
		};
		-- Read native state after input. Repair only this panel's display commands;
		-- never synthesize input messages or change/export native selections here.
		Def.ActorFrame{
		InitCommand=function(self)
			local lastKey, traced, owner = nil, 0, nil
			self:SetUpdateFunction(function()
				local sc = SCREENMAN:GetTopScreen()
				if not sc or not displayRoot then return end
				local name = sc:GetName()
				if name ~= "ScreenPlayerOptions" and name ~= "ScreenPlayerOptionsDan" and name ~= "ScreenPlayerOptionsR" then return end
				if not owner then owner = sc end
				if sc ~= owner then return end
				local ok, idx, state = pcall(function()
					local rowIndex = sc:GetCurrentRowIndex(pn)
					local choices = {}
					for i = 0, sc:GetNumRows() - 1 do
						choices[#choices+1] = tostring(sc:GetOptionRow(i):GetChoiceInRowWithFocus(pn))
					end
					return rowIndex, tostring(rowIndex) .. ":" .. table.concat(choices, ",")
				end)
				if ok and state ~= lastKey then
					lastKey = state
					displayRoot:playcommand("CompatRow", { PlayerNumber = pn, RowIndex = idx })
					displayRoot:playcommand("CompatValue")
					if traced < 40 then
						traced = traced + 1
						local list = displayRoot:GetChild("ListScroller")
						local dest = "?"
						if list then pcall(function() dest = tostring(list:GetDestinationItem()) end) end
						Trace("[OptionsSync] pn=" .. tostring(pn) .. " native=" .. state
							.. " notifiedRow=" .. tostring(notifiedRow) .. " destination=" .. dest)
					end
				end
			end)
		end,
		LoadFont("_avenirnext lt pro bold Bold 20px")..{
	    Name="Exp",
	    InitCommand=function(s) s:wrapwidthpixels(EXP_WRAP):zoom(EXP_ZOOM):maxwidth(EXP_MAXWIDTH) end,
		BeginCommand=function(s) s:queuecommand("Set") end,
	    SetCommand=function(self)
	      local screen = SCREENMAN:GetTopScreen();
	      if screen then
	        setting(self,screen);
	      end;
	    end;
	    [p"MenuLeft%MessageCommand"]=function(s) s:playcommand("Set") end,
	    [p"MenuRight%MessageCommand"]=function(s) s:playcommand("Set") end,
	    ChangeRowMessageCommand=function(s,param)
            if param.PlayerNumber == pn then s:playcommand "Set"; end;
        end;
	  };
		};
	};
};

-- Alias only existing display handlers in this definition tree. playcommand
-- propagates to descendants, without broadcasting to input/option-save handlers.
local function BindDisplaySync(node)
	if type(node) ~= "table" then return end
	if node.ChangeRowMessageCommand then node.CompatRowCommand = node.ChangeRowMessageCommand end
	node.CompatValueCommand = node[p"MenuLeft%MessageCommand"] or node[q"MenuLeft%MessageCommand"]
	for _, child in ipairs(node) do BindDisplaySync(child) end
	if type(node.children) == "table" then
		for _, child in ipairs(node.children) do BindDisplaySync(child) end
	end
end
BindDisplaySync(t)
return t;
