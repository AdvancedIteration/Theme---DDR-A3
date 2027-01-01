-- =============================================================
-- 選曲ホイールのカスタム項目(カテゴリ / COURSE MODE / 段位認定)の見た目
-- 置き場所: Graphics\MusicWheelItem Custom NormalPart.lua
--
-- 本家 DDR A3 と同じく、左右に振り分けた「段違い」のボタンとして描く。
-- 絵はエンジンの ModeMenu が使っている Graphics\MusicWheelItem Sort ColorPart\
-- の normal / selected / high / line をそのまま流用する(サイズと配置の数値も同じ)。
--
-- 項目の順番は Scripts\04 DanSelect.lua の CATEGORY_ITEMS で決まる。
-- 左右の振り分けは「何番目のカスタム項目か」で決める。ホイールの生 index で
-- 判定すると、フォルダや曲の数によって左右が入れ替わってしまうため。
--
-- 実機ログで確認済みの事実:
--   * Set の params は Color / DrawIndex / HasFocus / Index / Label /
--     Song / Text / Type の 8 個。項目名は params.Label に入る
--     (params.Text は曲項目のときフォルダ名が入る)。
--   * この Set は項目の種別に関係なく全 NormalPart に届く。
--     曲の項目でもこのファイルの Set が走る(描画はされない)。
-- =============================================================

-- 見た目の数値は Graphics/MusicWheelItem/CategoryStyle.lua に集約している。
-- コース/段位画面(BGAnimations/_CourseWheel.lua)も同じ値を読むので、
-- 片方だけ古くなることがない。読めなかったときのために既定値も持たせる。
local CategoryStyleChunk = loadfile(THEME:GetPathG("","MusicWheelItem/CategoryStyle.lua"))
local CS = (CategoryStyleChunk and CategoryStyleChunk()) or {}

local COLUMN_X     = CS.COLUMN_X      or 235
local BUTTON_Y     = CS.BUTTON_Y      or -8
local BUTTON_ZOOM  = CS.BUTTON_ZOOM   or 1.65
local HIGH_ZOOM    = CS.HIGH_ZOOM     or 1.62
local HIGH_Y       = CS.HIGH_Y        or -8
local TEXT_ZOOM    = CS.TEXT_ZOOM     or 1.5
local LOGO_W       = CS.LOGO_W        or 546
local LOGO_Y       = CS.LOGO_Y        or -8

local TEXT_MAXWIDTH= CS.TEXT_MAXWIDTH or 240
local CURSOR_X     = CS.CURSOR_X      or 271
local CURSOR_ZOOM  = CS.CURSOR_ZOOM   or 1.53
local CURSOR_MAG   = CS.CURSOR_MAG    or 22
local CURSOR_PERIOD= CS.CURSOR_PERIOD or 0.8
local FONT         = (CS.DisplayFont and CS.DisplayFont()) or CS.FONT or "MusicWheelItem GroupNames"

local function SortPart(name)
	return THEME:GetPathG("", "MusicWheelItem Sort ColorPart/" .. Model() .. name)
end

-- 3列グリッドの行揃え。詳細は Graphics/MusicWheelItem/GridPad.lua
local GridPadChunk = loadfile(THEME:GetPathG("","MusicWheelItem/GridPad.lua"))
local GridPad = GridPadChunk and GridPadChunk() or {
	Offset = function() return 0, 0 end,
	Note = function() end,
	CustomIndex = function() return nil end,
	Apply = function(actor, params, tag, addX, addY) actor:xy(addX or 0, addY or 0) end,
}

-- 「いま開いているカテゴリ」の判定。CategoryStyle.lua に本体がある
-- (読めなかったときは常に false = 従来の見た目に落ちる)。
local function IsOpenCategory(text)
	if type(CS.IsOpenLabel) ~= "function" then return false end
	local ok, v = pcall(function() return CS.IsOpenLabel(text) end)
	return ok and v or false
end

-- 表示名は params.Label に入る。念のため他のキーも見る。
local function CustomItemText(params)
	if type(params) == "table" then
		for _, k in ipairs({ "Label", "Text", "DisplayName", "Name", "Title" }) do
			local v = params[k]
			if type(v) == "string" and v ~= "" then return v end
		end
	end
	return ""
end

-- IMPORTANT: このブロックは **CustomItemText の後ろ**に置く。
--   Lua のローカルは宣言より前に作ったクロージャからは見えず、**グローバル扱いで nil** になる
--   (2026-09-20 にスタブで捕まえた。実機では pcall に飲まれて「ロゴが出ない」だけになる)。
-- 文字の代わりにロゴを出すカテゴリ(CategoryStyle.lua の LOGO_OF)。
-- IMPORTANT: **ロゴ 1 枚につきスプライトを 1 つ作る**(項目のアクターは使い回されるので、
--   1 つのスプライトに読み直させると別の項目の絵が残る)。表示名で出し入れするだけにする。
local LOGOS = {}   -- { { label = 表示名, path = パス }, ... }
if type(CS.LOGO_OF) == "table" and type(CS.LogoPath) == "function" then
	for name in pairs(CS.LOGO_OF) do
		local ok, path = pcall(function() return CS.LogoPath(name) end)
		if ok and path then
			LOGOS[#LOGOS + 1] = { label = CS.Label(name), path = path }
		end
	end
end

-- 定義ツリーに差し込むロゴのスプライト群。Def.ActorFrame の子として 1 枚ずつ並べる
local function LogoSprites()
	-- IMPORTANT: 出し入れは **`SetMessageCommand`**(ブロードキャスト)で行う。
	--   `SetCommand`(playcommand)は**入れ子の ActorFrame の子に降りない**ことがあるが、
	--   メッセージは入れ子に関係なく届く(同じファイルの "selected" スプライトが実績)。
	local f = Def.ActorFrame{};
	for _, g in ipairs(LOGOS) do
		f[#f + 1] = Def.Sprite{
			Texture = g.path,
			InitCommand = function(s)
				s:y(LOGO_Y):visible(false)
				local w = s:GetWidth();
				if w and w > 0 then s:zoom(LOGO_W / w) end
			end,
			SetMessageCommand = function(self, params)
				-- IMPORTANT: 引数なしの Set が別経路から飛んでくる(既知)。Index が無ければ触らない
				if params == nil or params.Index == nil then return end
				self:visible(CustomItemText(params) == g.label);
			end,
		};
	end
	return f;
end

-- この表示名はロゴを出すか
local function HasLogo(text)
	for _, g in ipairs(LOGOS) do
		if g.label == text then return true end
	end
	return false
end

-- IMPORTANT: 位置は「外側の枠」ではなく内側の ActorFrame に持たせる。
-- エンジンが NormalPart 本体(外側)の位置を書き戻す可能性があるため、
-- 参考実装(XX--STARLiGHT の Song NormalPart)と同じく 1 枚かぶせる。
return Def.ActorFrame {
	Def.ActorFrame {
		SetMessageCommand=function(self,params)
			-- Index を持たない Set が来ることがある。そのまま進めると位置を 0 に戻してしまう。
			if params.Index == nil then
				return
			end
			local k = GridPad.CustomIndex(params.Index);
			local side = (k ~= nil and k % 2 == 1) and 1 or -1;
			GridPad.Apply(self, params, "Custom", side * COLUMN_X, 0);
		end,
		Def.ActorFrame{
			Name="Button",
			InitCommand=function(s) s:y(BUTTON_Y):zoom(BUTTON_ZOOM) end,
			Def.Sprite{
				Texture=SortPart("normal"),
			};
			Def.Sprite{
				Texture=SortPart("selected"),
				-- カーソルが乗っているとき **と、いま開いているカテゴリ**に色を付ける
				-- (Gold なら水色 / White なら黄色 = selected の絵そのもの)。
				-- 光りもの(Highlights)とカーソル矢印はフォーカス時だけなので、
				-- 「開いているだけ」と「カーソルが乗っている」は見分けが付く。
				SetMessageCommand=function(s,params)
					if params.Index == nil then return end
					local on = params.HasFocus or IsOpenCategory(CustomItemText(params))
					s:zoom(on and 1 or 0)
				end,
			};
		};
		Def.ActorFrame{
			Name="Highlights",
			InitCommand=function(s) s:zoom(HIGH_ZOOM):y(HIGH_Y) end,
			SetMessageCommand=function(self,params)
				if params.Index ~= nil then self:visible(params.HasFocus) end
			end,
			Def.Sprite{
				Texture=SortPart("high"),
				InitCommand=function(s)
					s:diffuseramp():effectcolor1(color("1,1,1,0.2")):effectcolor2(color("1,1,1,1")):effectperiod(0.5)
				end,
			};
			Def.ActorFrame{
				InitCommand=function(s)
					s:diffuseramp():effectcolor1(color("1,1,1,0")):effectcolor2(color("1,1,1,1")):effectperiod(0.5)
				end,
				Def.Sprite{
					Texture=SortPart("line"),
					InitCommand=function(s) s:thump(1):effectmagnitude(1.1,1,0):effectperiod(0.5) end,
				};
			};
		};
		LoadFont(FONT)..{
			InitCommand=function(s) s:zoom(TEXT_ZOOM):maxwidth(TEXT_MAXWIDTH) end,
			SetCommand=function(self,params)
				self:stoptweening();
				local text = CustomItemText(params);
				-- ロゴを出すカテゴリ(DDR SELECTION)では文字を出さない
				if HasLogo(text) then self:settext("") return end
				-- 表示だけゲーム開始後に選んだ言語に(2026-09-23。Scripts/04 LangStr.lua)。
				-- IMPORTANT: 判定(HasLogo / IsOpenCategory)はエンジンの言語の文字のまま行う
				local shown = text
				if type(ThemeLStrShown) == "function" then
					local ok, v = pcall(ThemeLStrShown, "MusicWheel", text)
					if ok and type(v) == "string" then shown = v end
				end
				self:zoom(CS.DisplayTextZoom()):settext(shown);
				-- 背景が色付き(フォーカス中 / 開いているカテゴリ)のときは黒文字
				local on = params.HasFocus or IsOpenCategory(text);
				self:diffuse(on and Color("Black") or Color("White"));
			end,
		};
		-- 文字の代わりのロゴ(2026-09-20 ユーザー指定)。**ボタンより少し大きく描いてはみ出させる**
		-- (SM のアクターは親でクリップされないので、そのままはみ出す)。
		-- 大きさ・位置は CategoryStyle.lua の LOGO_W / LOGO_Y。
		LogoSprites();
		Def.Sprite{ Texture=THEME:GetPathG("","_shared/"..Model().."cursor"),
			InitCommand=function(s) s:x(-CURSOR_X):zoom(CURSOR_ZOOM) end,
			SetCommand=function(s,p) s:bounce():effectmagnitude(CURSOR_MAG,0,0):effectperiod(CURSOR_PERIOD)
				if p.Index ~= nil then
					s:visible(p.HasFocus);
				end
			end,
			StartSelectingStepsMessageCommand=function(s) s:diffusealpha(0) end,
		};
		Def.Sprite{ Texture=THEME:GetPathG("","_shared/"..Model().."cursor"),
			InitCommand=function(s) s:x(CURSOR_X):zoom(CURSOR_ZOOM):rotationy(180) end,
			SetCommand=function(s,p) s:bounce():effectmagnitude(-CURSOR_MAG,0,0):effectperiod(CURSOR_PERIOD)
				if p.Index ~= nil then
					s:visible(p.HasFocus);
				end
			end,
			StartSelectingStepsMessageCommand=function(s) s:diffusealpha(0) end,
		};
	};
};
