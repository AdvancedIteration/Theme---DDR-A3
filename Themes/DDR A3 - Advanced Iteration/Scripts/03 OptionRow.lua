-- APPEARANCE 行の選択肢(本家 DDR A3 の 7 択)。保存値(Save/AppearancePlus/<GUID>.txt)はこの文字列そのもの。
-- Load / Save は位置ではなく値で対応付ける(選択肢の増減に耐えるため)。
-- CONSTANT は本家 DDR WORLD では独立した行(OFF / ON)なので、ここには入れない(2026-09-04 に作り直し)。
-- 旧保存値 "Constant" は Visible として読む。
APPEARANCE_PLUS_VALUES = { "Visible", "Hidden", "Sudden", "Stealth", "Hidden+", "Sudden+", "Hidden+&Sudden+" }

-- GUEST : ゲストのプレイ前オプションはセッションの間だけ(2026-10-04。→ Scripts/07 Card.lua の GuestOptGet / GuestOptSet)。
-- IMPORTANT: ファイル冒頭に置くこと(Lua のローカルは宣言より前のクロージャから見えない)。
local function GuestGet(pn, key)
	if type(GuestOptGet) ~= "function" then return false end
	return GuestOptGet(pn, key)
end
local function GuestSet(pn, key, value)
	if type(GuestOptSet) ~= "function" then return false end
	return GuestOptSet(pn, key, value)
end

-- ---- オプションセット(A3 / GRANDPRIX / ALL)-----------------------
-- SYSTEM SETTING の "OPTION SET"(OptionRowOptionSet)で選ぶ。既定 A3。
--   A3        … DDR A3 に準拠したオプション項目だけ
--   GRANDPRIX … A3 + CONSTANT(本家 A3 に無い機能なので分けてある)
--   ALL       … GRANDPRIX + 本家では e-AMUSEMENT サイトでの事前設定が要る項目
--               (矢印オブジェ / スクリーンフィルター / ガイドライン)
-- 実際の行の並びは Scripts/04 Other.lua の OptionNumber() が組む。
-- 保存先は Save/UserPrefs/<テーマ名>/OptionSet.cfg(マシン共通)。
--
-- IMPORTANT: 旧設定 ConstantOption.cfg(Off / On)からの移行を持っている。
-- On だったら GRANDPRIX、Off だったら A3。移行は 1 回だけで、旧ファイルは消さない。
OPTION_SET_VALUES = { "A3", "GRANDPRIX", "ALL" }

function OptionSetPref()
	local v = ReadPrefFromFile("OptionSet")
	if v == nil then
		-- 旧 ConstantOption からの移行(無ければ A3)
		local old = ReadPrefFromFile("ConstantOption")
		v = (old == "On") and "GRANDPRIX" or "A3"
		WritePrefToFile("OptionSet", v)
		Trace("[OptionSet] 初期化しました: " .. v .. " (旧 ConstantOption=" .. tostring(old) .. ")")
	end
	for _, name in ipairs(OPTION_SET_VALUES) do
		if v == name then return v end
	end
	return "A3"
end

-- CONSTANT(BPM に関わらず矢印の表示時間を一定にする)の有効 / 無効。
-- GRANDPRIX と ALL で有効。false のとき「CONSTANT」行(OptionRowConstant)と
-- 「矢印の表示時間」行(OptionRowConstantMs)が OptionNumber() から外れる
-- (行数は画面生成時に決まるので空白行は出ない)。
function IsConstantOptionEnabled()
	return OptionSetPref() ~= "A3"
end

function IsFloatingFlareEnabled()
	return OptionSetPref() ~= "A3"
end

-- 本家では事前設定が要る項目(矢印オブジェ / フィルター / ガイドライン)を
-- プレイ前のオプション画面にも出すか。ALL のときだけ true。
function IsFullOptionEnabled()
	return OptionSetPref() == "ALL"
end

-- OPTION SET が A3 / GRANDPRIX のときは出さない選択肢(本家 A3 に無い。2026-09-11 ユーザー指定)。ALL では出す。
APPEARANCE_FULL_ONLY = { Hidden = true, Sudden = true }

-- APPEARANCE 行に並べる選択肢(APPEARANCE_PLUS_VALUES から OPTION SET に応じて間引く)。
function AppearancePlusChoices()
	local full = IsFullOptionEnabled()
	local list = {}
	for _, v in ipairs(APPEARANCE_PLUS_VALUES) do
		if full or not APPEARANCE_FULL_ONLY[v] then
			list[#list+1] = v
		end
	end
	return list
end

-- 選択肢 index(0 始まり)→ 対訳 [OptionItemNames] / [OptionItemExplanations] の番号。
-- 対訳は APPEARANCE_PLUS_VALUES の並び(AppearancePlus0..6)で固定なので、間引いた並びの index を
-- 元の並びの index に読み替える。AppearancePlus 以外の行はそのまま返す。
-- IMPORTANT: options.lua が値の文字と説明を引くときに必ずこれを通すこと。通さないと Hidden を抜いた
--   ぶん名前が 1 つずつずれる(Stealth の位置に「Hidden」と出る)。
function OptionItemIndex(rowName, choice)
	if rowName == "Gauge" and not IsFloatingFlareEnabled() and choice >= 1 then return choice + 1 end
	if rowName ~= "AppearancePlus" then return choice end
	local list = AppearancePlusChoices()
	local v = list[(tonumber(choice) or 0) + 1]
	if v == nil then return choice end
	for i, name in ipairs(APPEARANCE_PLUS_VALUES) do
		if name == v then return i - 1 end
	end
	return choice
end

-- 矢印の表示時間(ms)と選択肢インデックス(1 始まり)の相互変換。範囲外・刻み外は丸める。
function ConstantMsClamp(ms)
	ms = tonumber(ms) or CONSTANT_MS_DEFAULT
	ms = math.floor(ms / CONSTANT_MS_STEP + 0.5) * CONSTANT_MS_STEP
	if ms < CONSTANT_MS_MIN then ms = CONSTANT_MS_MIN end
	if ms > CONSTANT_MS_MAX then ms = CONSTANT_MS_MAX end
	return ms
end

function ConstantMsToIndex(ms)
	return (ConstantMsClamp(ms) - CONSTANT_MS_MIN) / CONSTANT_MS_STEP + 1
end

function ConstantMsFromIndex(i)
	return ConstantMsClamp(CONSTANT_MS_MIN + (i - 1) * CONSTANT_MS_STEP)
end

function OptionRowAppearancePlus()
	local values = AppearancePlusChoices()
	local t = {
		Name="AppearancePlus",
		LayoutType = "ShowAllInRow",
		SelectType = "SelectOne",
		OneChoiceForAllPlayers = false,
		ExportOnChange = false,
		Choices = values,
		LoadSelections = function(self, list, pn)
			local AppearancePlusValue = "Visible";
			local pf = PROFILEMAN:GetProfile(pn);
			local PlayerUID = "";

			if pf then
				PlayerUID = pf:GetGUID()
				AppearancePlusValue = ReadOrCreateAppearancePlusValueForPlayer(PlayerUID,AppearancePlusValue);
			else
				PlayerUID = "UnknownPlayerUID"
				AppearancePlusValue = "Visible";
			end

			if AppearancePlusValue == nil then
				SaveAppearancePlusValueForPlayer(PlayerUID,"Visible")
				AppearancePlusValue = "Visible"
			end

			-- 値で探す。見つからない(無効化された Constant が保存されている等)ときは Visible。
			local idx = 1
			for i, v in ipairs(values) do
				if v == AppearancePlusValue then
					idx = i
					break
				end
			end
			list[idx] = true
		end,
		SaveSelections = function(self, list, pn)
			local pName = ToEnumShortString(pn)
			local PlayerUID = "";
			local pf = PROFILEMAN:GetProfile(pn);

			if pf then
				PlayerUID = pf:GetGUID()
			else
				PlayerUID = "UnknownPlayerUID"
			end

			for i=1,#list do
				if list[i] == true then
					local val = values[i] or "Visible";
					setenv("AppearancePlus"..pName,val)
					SaveAppearancePlusValueForPlayer(PlayerUID,val)
					break;
				end
			end
		end,
	};
	setmetatable(t, t)
	return t
end

-- CONSTANT の ON/OFF(本家 DDR WORLD の「コンスタント」行)。APPEARANCE の直下、ms 行の上に出す。
-- 保存先はプロファイルの Option.Constant。ON のとき Speed-Appearance がエンジンの Sudden を土台に入れ、
-- ScreenGameplay decorations/Constant が SuddenOffset を毎フレーム動かす。
-- 選択肢の表示文字は Languages [OptionItemNames] の Constant0 / Constant1(OFF / ON)。
-- IMPORTANT: 行を保存する順は LineNames の順(Constant → ConstantMs)。ms 行の SaveSelections が
-- 参照できるよう、ここで保存した値を CONSTANT_SAVED_ON[pn] にも残す(ロック表現 F-2 用)。
CONSTANT_SAVED_ON = {}
function OptionRowConstant()
	local t = {
		Name = "Constant",
		LayoutType = "ShowAllInRow",
		SelectType = "SelectOne",
		OneChoiceForAllPlayers = false,
		ExportOnChange = false,
		Choices = { "OFF", "ON" },
		LoadSelections = function(self, list, pn)
			if ConstantReadPref(pn, true) then list[2] = true else list[1] = true end
		end,
		SaveSelections = function(self, list, pn)
			local on = (list[2] == true)
			-- APPEARANCE ロック中(HIDDEN / SUDDEN / STEALTH)は見張りがフォーカスを固定している。
			-- SelectOne 行は左右で「選択」も動くので、固定したフォーカス(0 = OFF / 1 = ON)を保存する
			-- (CONSTANT_MS_FOCUS と同じ作法。→ ScreenPlayerOptions underlay/default.lua)。
			local focus = (type(CONSTANT_ROW_FOCUS) == "table") and CONSTANT_ROW_FOCUS[pn] or nil
			if type(focus) == "number" then on = (focus == 1) end
			CONSTANT_SAVED_ON[pn] = on
			if GuestSet(pn, "Constant", on) then return end
			local data = LoadDDRProfileData(pn)
			if data then
				data.Option = data.Option or {}
				data.Option.Constant = on
				SaveDDRProfileData(pn, data)
			end
		end,
	}
	setmetatable(t, t)
	return t
end

-- 矢印の表示時間(CONSTANT 用)。DDR WORLD 準拠で 100〜3000ms を 10ms 刻み、既定 1000ms。
-- CONSTANT 行の直下に常に出す(行数は画面生成時に固定で、選択に応じて増減できないため)。
-- CONSTANT が OFF の間は options.lua が赤(ロック)で描き、値はプレイに影響しない。
-- 保存先はプロファイルの Option.ConstantMs(Scripts/02 DDRProfileData.lua)。
-- 選択肢が 291 個あるので [OptionItemNames] / [OptionItemExplanations] は置かず、
-- 値の文字は options.lua が ConstantMsFromIndex から作る。
function OptionRowConstantMs()
	local choices = {}
	for ms = CONSTANT_MS_MIN, CONSTANT_MS_MAX, CONSTANT_MS_STEP do
		choices[#choices+1] = ms .. "ms"
	end
	local t = {
		Name = "ConstantMs",
		LayoutType = "ShowOneInRow",
		SelectType = "SelectOne",
		OneChoiceForAllPlayers = false,
		ExportOnChange = false,
		Choices = choices,
		LoadSelections = function(self, list, pn)
			list[ConstantMsToIndex(ConstantMsReadPref(pn))] = true
		end,
		SaveSelections = function(self, list, pn)
			for i=1,#list do
				if list[i] == true then
					-- ゲストはセッションの間だけ(CONSTANT が OFF の間は保存しない = プロファイルと同じ)
					if type(GuestOptGet) == "function" and GuestOptGet(pn, "ConstantMs") then
						if type(CONSTANT_SAVED_ON) == "table" and CONSTANT_SAVED_ON[pn] == false then break end
						local focus = (type(CONSTANT_MS_FOCUS) == "table") and CONSTANT_MS_FOCUS[pn] or nil
						local idx = (type(focus) == "number") and (focus + 1) or i
						GuestSet(pn, "ConstantMs", ConstantMsFromIndex(idx))
						break
					end
					local data = LoadDDRProfileData(pn)
					if data then
						data.Option = data.Option or {}
						-- CONSTANT が OFF のときは保存しない(ロック中に左右を押しても値は変わらない)。
						-- 見張り(ScreenPlayerOptions underlay/default.lua)が固定したフォーカスがあればそれを使う
						-- (SelectOne 行は左右で「選択」も動くため、list は信用しない)。
						if type(CONSTANT_SAVED_ON) == "table" and CONSTANT_SAVED_ON[pn] == false then break end
						local focus = (type(CONSTANT_MS_FOCUS) == "table") and CONSTANT_MS_FOCUS[pn] or nil
						local idx = (type(focus) == "number") and (focus + 1) or i
						data.Option.ConstantMs = ConstantMsFromIndex(idx)
						SaveDDRProfileData(pn, data)
					end
					break
				end
			end
		end,
	};
	setmetatable(t, t)
	return t
end

function OptionRowFastSlow()
	local t = {
		Name = "FastSlow";
		LayoutType = "ShowAllInRow";
		SelectType = "SelectOne";
		OneChoiceForAllPlayers = true;
		ExportOnChange = true,
		Choices = {"Off", "On", };
		LoadSelections = function(self, list, pn)
			if ReadPrefFromFile("OptionRowFastSlow") ~= nil then
				if GetUserPref("OptionRowFastSlow")=='Off' then
					list[1] = true
				elseif GetUserPref("OptionRowFastSlow")=='On' then
					list[2] = true
				else
					list[2] = true
				end
			else
				WritePrefToFile("OptionRowFastSlow",'On');
				list[1] = true;
			end;
		end;
		SaveSelections = function(self, list, pn)
			if list[1] then
				WritePrefToFile("OptionRowFastSlow",'Off');
			elseif list[2] then
				WritePrefToFile("OptionRowFastSlow",'On');
			else
				WritePrefToFile("OptionRowFastSlow",'On');
			end;
		end;
	};
	setmetatable( t, t );
	return t;
end

function OptionRowLanguage()
	local t = {
		Name = "Language";
		LayoutType = "ShowAllInRow";
		SelectType = "SelectOne";
		OneChoiceForAllPlayers = true;
		ExportOnChange = true;
		Choices = {"jp", "en", "kor", };
		LoadSelections = function(self, list, pn)
			if ReadPrefFromFile("OptionRowLanguage") ~= nil then
				if GetUserPref("OptionRowLanguage")=='jp' then
					list[1] = true
				elseif GetUserPref("OptionRowLanguage")=='en' then
					list[2] = true
				elseif GetUserPref("OptionRowLanguage")=='kor' then
					list[3] = true
				else
					list[1] = true
				end
			else
				WritePrefToFile("OptionRowLanguage",'en');
				list[1] = true;
			end;
		end;
		SaveSelections = function(self, list, pn)
			if list[1] then
				WritePrefToFile("OptionRowLanguage",'jp');
			elseif list[2] then
				WritePrefToFile("OptionRowLanguage",'en');
			elseif list[3] then
				WritePrefToFile("OptionRowLanguage",'kor');
			else
				WritePrefToFile("OptionRowLanguage",'en');
			end;
		end;
	};
	setmetatable( t, t );
	return t;
end

function OptionRowComboUnderField()
	local t = {
		Name = "ComboUnderField";
		LayoutType = "ShowAllInRow";
		SelectType = "SelectOne";
		OneChoiceForAllPlayers = true;
		ExportOnChange = true;
		-- IMPORTANT: **PLAYER SETTING の JudgePriority と同じ並び・同じ言葉にそろえてある**
		-- (2026-09-09 ユーザー指定)。Judge = 判定が手前 / Arrow = 矢印が手前。
		-- 旧 "Background"(= 矢印が手前 / pref true)/ "Foreground"(= 判定が手前 / pref false)
		-- から**並びが入れ替わっている**ので、保存済みの pref との対応に注意。
		Choices = {"Judge", "Arrow", };
		LoadSelections = function(self, list, pn)
			-- pref true = 矢印が手前(= Arrow = 2 番目)。false = 判定が手前(= Judge = 1 番目)。
			if ReadPrefFromFile("OptionRowComboUnderField") ~= nil then
				if GetUserPref("OptionRowComboUnderField")=='true' then
					list[2] = true
				elseif GetUserPref("OptionRowComboUnderField")=='false'then
					list[1] = true
				else
					list[2] = true
				end
			else
				WritePrefToFile("OptionRowComboUnderField",true);
				list[2] = true;
			end;
		end;
		SaveSelections = function(self, list, pn)
			if list[1] then
				WritePrefToFile("OptionRowComboUnderField",false);
			elseif list[2] then
				WritePrefToFile("OptionRowComboUnderField",true);
			else
				WritePrefToFile("OptionRowComboUnderField",true);
			end;
			THEME:ReloadMetrics();
		end;
	};
	setmetatable( t, t );
	return t;
end

function OptionRowGuideLines()
	local t = {
		Name = "GuideLines";
		LayoutType = "ShowAllInRow";
		SelectType = "SelectOne";
		OneChoiceForAllPlayers = true;
		ExportOnChange = true;
		Choices = {"Off", "On", };
		LoadSelections = function(self, list, pn)
			if ReadPrefFromFile("OptionRowGuideLines") ~= nil then
				if GetUserPref("OptionRowGuideLines")=='true' then
					list[2] = true
				elseif GetUserPref("OptionRowGuideLines")=='false' then
					list[1] = true
				else
					list[2] = true
				end
			else
				WritePrefToFile("OptionRowGuideLines",true);
				list[2] = true;
			end;
		end;
		SaveSelections = function(self, list, pn)
			if list[2] then
				WritePrefToFile("OptionRowGuideLines",true);
			elseif list[1] then
				WritePrefToFile("OptionRowGuideLines",false);
			else
				WritePrefToFile("OptionRowGuideLines",true);
			end;
			THEME:ReloadMetrics();
		end;
	};
	setmetatable( t, t );
	return t;
end

-- === OptionRowScreenFilter & OptionRowGuideLines ===
-- スクリーンフィルター(**SYSTEM SETTING = マシン共通**)。
-- IMPORTANT: **2026-09-09 まで、この行はログイン中プロファイルを読み書きしていた**
--   (`LoadDDRProfileData` / `SaveDDRProfileData`)。SYSTEM SETTING はタイトルから入る
--   = **誰もログインしていない**ので、読みは既定の 0(Off)、書きは黙って false。
--   よって**何を選んでも Off に戻り、保存もされない**状態だった(ユーザー報告)。
--   → 共通設定 `OptionRowScreenFilter<Pn>` の UserPref を読み書きする形に直した。
--   これは `FilterReadPref`(Scripts/04 Other.lua)がプロファイル未設定のときに
--   読みに来る値と同じキー。**PLAYER SETTING 側は別の行**(`OptionRowScreenFilterProfile`)。
-- IMPORTANT: これは `OptionRowGuideLines()` が二重定義でプロファイル版に乗っ取られていた
--   のと**同じ種類の取り違え**(→ docs/game-setting.md)。行を足すときは
--   「SYSTEM = UserPref / PLAYER = プロファイル / プレイ前 = 両方」を必ず確かめること。
function OptionRowScreenFilter()
	local names = { "Off", "Dark", "Darker", "Darkest" }
	local t = {
		Name = "ScreenFilter",
		LayoutType = "ShowAllInRow",
		SelectType = "SelectOne",
		OneChoiceForAllPlayers = false,
		ExportOnChange = true,
		Choices = names,
		LoadSelections = function(self, list, pn)
			local up = GetUserPref("OptionRowScreenFilter" .. ToEnumShortString(pn))
			local idx
			for i, n in ipairs(names) do if n == up then idx = i break end end
			list[idx or 1] = true
		end,
		SaveSelections = function(self, list, pn)
			for i = 1, #names do
				if list[i] then
					WritePrefToFile("OptionRowScreenFilter" .. ToEnumShortString(pn), names[i])
					return
				end
			end
		end,
	}
	setmetatable(t, t)
	return t
end

-- ガイドライン(GAME SETTING → PLAYER SETTING。プロファイル別)。
--
-- IMPORTANT: ここは以前 OptionRowGuideLines() の **2 つ目の定義**だった。
-- Lua は後勝ちなので、SYSTEM SETTING の GUIDELINES 行(301 行の UserPref 版)が
-- こちらに乗っ取られ、しかも読み出し側の GuideLines()(Scripts/04 Other.lua)は
-- UserPref を見ていたため、**行を触っても何も起きない**状態だった(2026-09-04 に発見)。
-- 名前を分けて二重定義を解消してある。SYSTEM SETTING = マシン共通の既定値、
-- こちら = プロファイル別の上書き。読み出しは GuidelineReadPref(pn) に一本化。
--
-- 2026-10-01: 本家どおり OFF / BORDER / CENTER の 3 択。BORDER はテーマが自前で線を描く
-- (→ BGAnimations/ScreenGameplay decorations/Guideline/default.lua)。
-- 選択肢の並び(1 始まり)とプロファイルの値(0 OFF / 1 CENTER / 2 BORDER)は違うので、
-- 変換はこの 2 つの表だけで行う。プレイ前オプション(OptionRowGuideLinesPlay)と共用。
GUIDELINE_CHOICES = { "Off", "Border", "Center" }
GUIDELINE_CHOICE_MODE = { "Off", "Border", "Center" }   -- 選択肢 -> GuidelineModeReadPref の値

local function GuideChoiceOfMode(mode)
	for i, m in ipairs(GUIDELINE_CHOICE_MODE) do
		if m == mode then return i end
	end
	return 1
end

local function GuideChoiceOfValue(raw)
	if raw == nil then return GuideChoiceOfMode(GuideLineCommonMode()) end
	return GuideChoiceOfMode(GUIDELINE_MODE_OF_VALUE[tonumber(raw) or 0] or "Off")
end

local function GuideSelectedMode(list)
	for i = 1, #GUIDELINE_CHOICE_MODE do
		if list[i] then return GUIDELINE_CHOICE_MODE[i] end
	end
	return "Off"
end

function OptionRowGuideLineProfile()
    local t = {
        Name = "GuideLinesDetail",
        LayoutType = "ShowAllInRow",
        SelectType = "SelectOne",
        OneChoiceForAllPlayers = true,
        ExportOnChange = true,
        Choices = GUIDELINE_CHOICES,
        LoadSelections = function(self, list, pn)
            local pData = LoadGameSettingProfileData()
            local raw = pData and pData.Option and pData.Option.Guidelines
            -- 未設定(このプロファイルで一度も触っていない)なら、実際に効いている値
            -- = 共通設定を初期表示にする。GuidelineModeReadPref と同じ順序。
            list[GuideChoiceOfValue(raw)] = true
        end,
        SaveSelections = function(self, list, pn)
            local pData = LoadGameSettingProfileData()
            if not pData.Option then pData.Option = {} end
            pData.Option.Guidelines = GUIDELINE_VALUE_OF_MODE[GuideSelectedMode(list)] or 0
            SaveGameSettingProfileData(pData)
        end
    }
    setmetatable(t, t)
    return t
end

function OptionRowBPM()
	local t = {
		Name = "BPM";
		LayoutType = "ShowAllInRow";
		SelectType = "SelectOne";
		OneChoiceForAllPlayers = true;
		ExportOnChange = true;
		Choices = {"Name", "BPM", };
		LoadSelections = function(self, list, pn)
			if ReadPrefFromFile("OptionRowBPM") ~= nil then
				if GetUserPref("OptionRowBPM")=='Name' then
					list[1] = true
				elseif GetUserPref("OptionRowBPM")=='BPM' then
					list[2] = true
				else
					list[1] = true
				end
			else
				WritePrefToFile("OptionRowBPM",'Name');
				list[1] = true;
			end;
		end;
		SaveSelections = function(self, list, pn)
			if list[1] then
				WritePrefToFile("OptionRowBPM",'Name');
			elseif list[2] then
				WritePrefToFile("OptionRowBPM",'BPM');
			else
				WritePrefToFile("OptionRowBPM",'Name');
			end;
		end;
	};
	setmetatable( t, t );
	return t;
end

function OptionRowSpeedDisplay()
	local t = {
		Name = "SpeedDisplay";
		LayoutType = "ShowAllInRow";
		SelectType = "SelectOne";
		OneChoiceForAllPlayers = true;
		ExportOnChange = true;
		Choices = {"Off" ,"On" };
		LoadSelections = function(self, list, pn)
			if ReadPrefFromFile("OptionRowSpeedDisplay") ~= nil then
				if GetUserPref("OptionRowSpeedDisplay")=='Off' then
					list[1] = true
				elseif GetUserPref("OptionRowSpeedDisplay")=='On' then
					list[2] = true
				else
					list[1] = true
				end
			else
				WritePrefToFile("OptionRowSpeedDisplay",'Off');
				list[1] = true;
			end;
		end;
		SaveSelections = function(self, list, pn)
			if list[1] then
				WritePrefToFile("OptionRowSpeedDisplay",'Off');
			elseif list[2] then
				WritePrefToFile("OptionRowSpeedDisplay",'On');
			else
				WritePrefToFile("OptionRowSpeedDisplay",'Off');
			end;
		end;
	};
	setmetatable( t, t );
	return t;
end

function OptionRowGameplayBackground()
	local t = {
		Name = "GameplayBackground";
		LayoutType = "ShowAllInRow";
		SelectType = "SelectOne";
		OneChoiceForAllPlayers = true;
		ExportOnChange = false;
		Choices = {"Background", "DanceStages" };
		LoadSelections = function(self, list, pn)
			if ReadPrefFromFile("OptionRowGameplayBackground") ~= nil then
				if GetUserPref("OptionRowGameplayBackground")=='Background' then
					list[1] = true
				elseif GetUserPref("OptionRowGameplayBackground")=='DanceStages' then
					list[2] = true
				else
					list[1] = true
				end
			else
				WritePrefToFile("OptionRowGameplayBackground",'Background');
				list[1] = true;
			end;
		end;
		SaveSelections = function(self, list, pn)
			if list[1] then
				WritePrefToFile("OptionRowGameplayBackground",'Background');
			elseif list[2] then
				WritePrefToFile("OptionRowGameplayBackground",'DanceStages');
			else
				WritePrefToFile("OptionRowGameplayBackground",'Background');
			end;
			THEME:ReloadMetrics();
		end;
	};
	setmetatable( t, t );
	return t;
end

function OptionRowCutIns()
	local t = {
		Name = "CutIns";
		LayoutType = "ShowAllInRow";
		SelectType = "SelectOne";
		OneChoiceForAllPlayers = true;
		ExportOnChange = false;
		Choices = {"Off", "On", };
		LoadSelections = function(self, list, pn)
			if ReadPrefFromFile("OptionRowCutIns") ~= nil then
				if GetUserPref("OptionRowCutIns")=='Off' then
					list[1] = true
				elseif GetUserPref("OptionRowCutIns")=='On'then
					list[2] = true
				else
					list[1] = true
				end
			else
				WritePrefToFile("OptionRowCutIns",'Off');
				list[1] = true;
			end;
		end;
		SaveSelections = function(self, list, pn)
			if list[1] then
				WritePrefToFile("OptionRowCutIns",'Off');
			elseif list[2] then
				WritePrefToFile("OptionRowCutIns",'On');
			else
				WritePrefToFile("OptionRowCutIns",'Off');
			end;
		end;
	};
	setmetatable( t, t );
	return t;
end

-- Wiki掲載値・従来データ・本体計算を区別する。旧On/Offは読み取り時に移行。
function OptionRowGrooveRadar()
 local modes = {"Wiki", "Legacy", "Engine"}
 local t = {
  Name = "GrooveRadar";
  LayoutType = "ShowAllInRow";
  SelectType = "SelectOne";
  OneChoiceForAllPlayers = true;
  ExportOnChange = false;
  Choices = {"DDR Official (A3)", "DDR Groove Data", "OutFox"};
  LoadSelections = function(self, list, pn)
   local mode = GrooveRadarMode()
   for i, value in ipairs(modes) do list[i] = value == mode end
  end;
  SaveSelections = function(self, list, pn)
   for i, value in ipairs(modes) do
    if list[i] then SetGrooveRadarMode(value); return end
   end
  end;
 };
 setmetatable(t, t);
 return t;
end

-- レベル変換(旧 10 段階の譜面を 20 段階に換算して表示。→ docs/level-convert.md)。SYSTEM SETTING の行。既定 Off。
function OptionRowLevelConvert()
	local t = {
		Name = "LevelConvert";
		LayoutType = "ShowAllInRow";
		SelectType = "SelectOne";
		OneChoiceForAllPlayers = true;
		ExportOnChange = true;
		TranslateItems = false;
		Choices = {"OFF", (type(LevelConvertGroups) == "table") and LevelConvertGroups.Text("Setting", "設定") or "Setting"};
		LoadSelections = function(self, list, pn)
			if ReadPrefFromFile("OptionRowLevelConvert") ~= nil and GetUserPref("OptionRowLevelConvert") == 'On' then
				list[2] = true
			else
				list[1] = true
			end
		end;
		SaveSelections = function(self, list, pn)
			-- Setting is an ACTION. Merely focusing it never enables conversion.
			if not list[1] then return end
			WritePrefToFile("OptionRowLevelConvert", 'Off');
			if type(LevelConvertPrefChanged) == "function" then LevelConvertPrefChanged() end
			if type(LevelConvertNativeSettingChanged) == "function" then
				LevelConvertNativeSettingChanged(false)
			end
		end;
	};
	setmetatable( t, t );
	return t;
end

-- フリーズアローを離してから N.G. になるまでの時間(→ Scripts/07 HoldWindow.lua)。SYSTEM SETTING の行。
-- 2026-10-11: OFF(本家 0.25 秒)/ ON(任意の秒数)の 2 択。ON にカーソルを動かすと
--   ScreenGameSettingSystem overlay.lua がダイヤルのポップアップを開き、決定で HoldWindowSetSec が保存する。
--   閉じたら画面を作り直すので、この行の SaveSelections が書くのは OFF にしたときだけ(ON は保存済み)。
-- IMPORTANT: オペレーターメニュー(ScreenCustomOptions)には出さない(ポップアップを出せないため。CustomOptionsLineNames)。
function OptionRowHoldWindow()
	local on = (type(HoldWindowEnabled) == "function") and HoldWindowEnabled() or false
	local sec = (type(HoldWindowUserSec) == "function") and HoldWindowUserSec() or 0.4
	local t = {
		Name = "HoldWindow";
		LayoutType = "ShowAllInRow";
		SelectType = "SelectOne";
		OneChoiceForAllPlayers = true;
		ExportOnChange = false;
		Choices = { "OFF", on and string.format("ON (%.2f sec)", sec) or "ON" };
		LoadSelections = function(self, list, pn)
			list[on and 2 or 1] = true
		end;
		SaveSelections = function(self, list, pn)
			if list[1] and type(HoldWindowSetEnabled) == "function" then HoldWindowSetEnabled(false) end
		end;
	};
	setmetatable( t, t );
	return t;
end

-- SKILL ATTACK 連動(全国 1 位 / エリア 1 位。→ docs/skill-attack.md)。SYSTEM SETTING の行。
-- Off にしてもデータは消さない(ターゲットスコア枠に行を出さなくなるだけ)。既定 On。
-- IMPORTANT: 読む側(Scripts/07 SkillAttack.lua)は pref をセッション内でキャッシュするので、書いたら SkillAttackPrefsChanged() を呼ぶ。
function OptionRowSkillAttack()
	local t = {
		Name = "SkillAttack";
		LayoutType = "ShowAllInRow";
		SelectType = "SelectOne";
		OneChoiceForAllPlayers = true;
		ExportOnChange = false;
		Choices = {"Off", "On", };
		LoadSelections = function(self, list, pn)
			if ReadPrefFromFile("OptionRowSkillAttack") ~= nil then
				if GetUserPref("OptionRowSkillAttack")=='Off' then
					list[1] = true
				else
					list[2] = true
				end
			else
				WritePrefToFile("OptionRowSkillAttack",'On');
				list[2] = true;
			end;
		end;
		SaveSelections = function(self, list, pn)
			if list[1] then
				WritePrefToFile("OptionRowSkillAttack",'Off');
			else
				WritePrefToFile("OptionRowSkillAttack",'On');
			end;
			if type(SkillAttackPrefsChanged) == "function" then SkillAttackPrefsChanged() end
		end;
	};
	setmetatable( t, t );
	return t;
end

-- SKILL ATTACK のエリア 1 位に使うエリア(マシン共通で 1 つ。ユーザー判断 2026-09-16)。
-- 選択肢は AREA_LIST(Scripts/02 ThemePrefs.lua)の全項目(未設定 + 国・地域 + 都道府県 + 米国の州)。
-- 表示名はテーマの言語。保存値はエリアキー(JP-13 等 / "" = 未設定)。Tools_skillattack.bat はこの pref を読んで生成する。
-- IMPORTANT: 米国の州は SA に無い(「アメリカ」で 1 つ)ので、どの州を選んでも「アメリカ」の 1 位になる。
function OptionRowSkillAttackArea()
	local keys, names = {}, {}
	local lang = (type(Language) == "function") and Language() or "jp_"
	local function NameOf(e)
		if lang == "jp_" then return e.jp or e.en or e.key end
		if lang == "kor_" then return e.kor or e.en or e.jp or e.key end
		return e.en or e.jp or e.key
	end
	if type(AREA_GROUPS) == "table" and type(AREA_LIST) == "table" then
		for _, g in ipairs(AREA_GROUPS) do
			for _, e in ipairs(AREA_LIST[g.key] or {}) do
				keys[#keys + 1]  = e.key or ""
				names[#names + 1] = NameOf(e)
			end
		end
	end
	if #keys == 0 then keys, names = { "" }, { "Not Set" } end
	local t = {
		Name = "SkillAttackArea";
		LayoutType = "ShowOneInRow";
		SelectType = "SelectOne";
		OneChoiceForAllPlayers = true;
		ExportOnChange = false;
		Choices = names;
		LoadSelections = function(self, list, pn)
			local cur = ""
			if ReadPrefFromFile("SkillAttackArea") ~= nil then
				cur = GetUserPref("SkillAttackArea")
				if type(cur) ~= "string" then cur = "" end
			else
				WritePrefToFile("SkillAttackArea", "");
			end
			local idx = 1
			for i, k in ipairs(keys) do
				if k == cur then idx = i break end
			end
			list[idx] = true
		end;
		SaveSelections = function(self, list, pn)
			local sel = ""
			for i, k in ipairs(keys) do
				if list[i] then sel = k break end
			end
			WritePrefToFile("SkillAttackArea", sel);
			if type(SkillAttackPrefsChanged) == "function" then SkillAttackPrefsChanged() end
		end;
	};
	setmetatable( t, t );
	return t;
end

function OptionRowModel()
	local t = {
		Name = "Model";
		LayoutType = "ShowAllInRow";
		SelectType = "SelectOne";
		OneChoiceForAllPlayers = true;
		ExportOnChange = false;
		Choices = {"Gold", "White", };
		LoadSelections = function(self, list, pn)
			if ReadPrefFromFile("OptionRowModel") ~= nil then
				if GetUserPref("OptionRowModel")=='Gold' then
					list[1] = true
				elseif GetUserPref("OptionRowModel")=='White' then
					list[2] = true
				else
					list[1] = true
				end
			else
				WritePrefToFile("OptionRowModel",'Gold');
				list[1] = true;
			end;
		end;
		SaveSelections = function(self, list, pn)
			local model = list[2] and "White" or "Gold"
			if WritePrefToFile("OptionRowModel", model) then MenuTimerSetNumberModel(model) end
		end;
	};
	setmetatable( t, t );
	return t;
end

-- GOLDEN LEAGUE(SYSTEM SETTING)。Off / On(自動) / Bronze / Silver / Gold の 5 択。
-- → docs/golden-league.md
-- IMPORTANT: **"On" を OptionRowGoldenLeague.cfg に書いてはいけない。**
--   あの cfg は演出側 10 か所が読む値で、League() / GoldenLeague() は
--   Off / Bronze / Silver / Gold しか解さない。自動かどうかは別の cfg(LeagueAuto)に持つ。
--   On を選んだときは演出 pref を**触らない**。段階 3 の SyncLeaguePref() が
--   ログイン時に LeagueRank から書き戻す(SYSTEM SETTING は誰もログインしていないので
--   ここでクラスを決めることはできない)。
function OptionRowGoldenLeague()
	local PREFS = { [1] = 'Off', [3] = 'Bronze', [4] = 'Silver', [5] = 'Gold' }
	local t = {
		Name = "GoldenLeague";
		LayoutType = "ShowAllInRow";
		SelectType = "SelectOne";
		OneChoiceForAllPlayers = true;
		ExportOnChange = false;
		Choices = {"Off", "On", "Doors:Bronze", "Doors:Silver", "Doors:Gold" };
		LoadSelections = function(self, list, pn)
			if type(LeagueAutoPref) == "function" and LeagueAutoPref() then
				list[2] = true
				return
			end
			if ReadPrefFromFile("OptionRowGoldenLeague") == nil then
				WritePrefToFile("OptionRowGoldenLeague",'Off');
				list[1] = true;
				return
			end
			local cur = GetUserPref("OptionRowGoldenLeague")
			for i, v in pairs(PREFS) do
				if cur == v then list[i] = true return end
			end
			list[1] = true
		end;
		SaveSelections = function(self, list, pn)
			if list[2] then
				if type(SetLeagueAutoPref) == "function" then SetLeagueAutoPref(true) end
				return
			end
			if type(SetLeagueAutoPref) == "function" then SetLeagueAutoPref(false) end
			for i, v in pairs(PREFS) do
				if list[i] then WritePrefToFile("OptionRowGoldenLeague", v) return end
			end
			WritePrefToFile("OptionRowGoldenLeague",'Off');
		end;
	};
	setmetatable( t, t );
	return t;
end

-- LEAGUE PERIOD(SYSTEM SETTING)。1 期間の長さ。→ docs/golden-league.md
-- IMPORTANT: 日数ベース(1〜4 週)と曲数ベース(60〜240 曲)は**決まるものが別物**。
--   日数は「どれだけ遊んだか(量)」、曲数は「1 曲あたりどれだけ稼いだか(質)」になる。
--   曲数ベースは遊ばない間は期間が進まないので降格しない。
function OptionRowLeaguePeriod()
	local LABELS = {
		["1W"] = "1 WEEK", ["2W"] = "2 WEEKS", ["3W"] = "3 WEEKS", ["4W"] = "4 WEEKS",
		["60S"] = "60 SONGS", ["120S"] = "120 SONGS", ["240S"] = "240 SONGS",
	}
	local keys, names = {}, {}
	if type(LEAGUE_PERIODS) == "table" then
		for _, e in ipairs(LEAGUE_PERIODS) do
			keys[#keys + 1] = e.key
			names[#names + 1] = LABELS[e.key] or e.key
		end
	end
	if #keys == 0 then keys = { "2W" } names = { "2 WEEKS" } end
	local t = {
		Name = "LeaguePeriod";
		LayoutType = "ShowOneInRow";
		SelectType = "SelectOne";
		OneChoiceForAllPlayers = true;
		ExportOnChange = false;
		Choices = names;
		LoadSelections = function(self, list, pn)
			local cur = (type(LeaguePeriodKey) == "function") and LeaguePeriodKey() or "2W"
			for i, k in ipairs(keys) do
				if k == cur then list[i] = true return end
			end
			list[1] = true
		end;
		SaveSelections = function(self, list, pn)
			for i, k in ipairs(keys) do
				if list[i] then
					if type(SetLeaguePeriodKey) == "function" then SetLeaguePeriodKey(k) end
					return
				end
			end
		end;
	};
	setmetatable( t, t );
	return t;
end

function OptionRowStreamMode()
	local t = {
		Name = "StreamMode";
		LayoutType = "ShowAllInRow";
		SelectType = "SelectOne";
		OneChoiceForAllPlayers = true;
		ExportOnChange = true;
		Choices = {"Off", "On", };
		LoadSelections = function(self, list, pn)
			if ReadPrefFromFile("OptionRowStreamMode") ~= nil then
				if GetUserPref("OptionRowStreamMode")=='Off' then
					list[1] = true
				elseif GetUserPref("OptionRowStreamMode")=='On' then
					list[2] = true
				else
					list[1] = true
				end
			else
				WritePrefToFile("OptionRowStreamMode",'Off');
				list[1] = true;
			end;
		end;
		SaveSelections = function(self, list, pn)
			if list[1] then
				WritePrefToFile("OptionRowStreamMode",'Off');
			elseif list[2] then
				WritePrefToFile("OptionRowStreamMode",'On');
			else
				WritePrefToFile("OptionRowStreamMode",'Off');
			end;
			THEME:ReloadMetrics();
		end;
	};
	setmetatable( t, t );
	return t;
end

function OptionRowJudgementAnimation()
	local t = {
		Name = "JudgementAnimation";
		LayoutType = "ShowAllInRow";
		SelectType = "SelectOne";
		OneChoiceForAllPlayers = true;
		ExportOnChange = true;
		Choices = {"Normal", "Simple", };
		LoadSelections = function(self, list, pn)
			if ReadPrefFromFile("OptionRowJudgementAnimation") ~= nil then
				if GetUserPref("OptionRowJudgementAnimation")=='Normal' then
					list[1] = true
				elseif GetUserPref("OptionRowJudgementAnimation")=='Simple' then
					list[2] = true
				else
					list[1] = true
				end
			else
				WritePrefToFile("OptionRowJudgementAnimation",'Normal');
				list[1] = true;
			end;
		end;
		SaveSelections = function(self, list, pn)
			if list[1] then
				WritePrefToFile("OptionRowJudgementAnimation",'Normal');
			elseif list[2] then
				WritePrefToFile("OptionRowJudgementAnimation",'Simple');
			else
				WritePrefToFile("OptionRowJudgementAnimation",'Normal');
			end;
			THEME:ReloadMetrics();
		end;
	};
	setmetatable( t, t );
	return t;
end


function OptionRowArrowType()
 	local t = {
		Name = "ArrowType";
		LayoutType = "ShowAllInRow";
		SelectType = "SelectOne";
		OneChoiceForAllPlayers = false;
		ExportOnChange = true;
		Choices = {"Normal" ,"Classic", "Cyber", "X", "Medium", "Small", "Dot" };
		LoadSelections = function(self, list, pn)
		local pName = ToEnumShortString(pn)
			if ReadPrefFromFile("OptionRowArrowType"..pName) ~= nil then
				if GetUserPref("OptionRowArrowType"..pName)=='Normal' then
					list[1] = true
				elseif GetUserPref("OptionRowArrowType"..pName)=='Classic' then
					list[2] = true
				elseif GetUserPref("OptionRowArrowType"..pName)=='Cyber' then
					list[3] = true
				elseif GetUserPref("OptionRowArrowType"..pName)=='X' then
					list[4] = true
				elseif GetUserPref("OptionRowArrowType"..pName)=='Medium' then
					list[5] = true
				elseif GetUserPref("OptionRowArrowType"..pName)=='Small' then
					list[6] = true
				elseif GetUserPref("OptionRowArrowType"..pName)=='Dot' then
					list[7] = true
				else
					list[1] = true
				end
			else
				WritePrefToFile("OptionRowArrowType"..pName,'Normal');
				list[1] = true;
			end;
		end;
		SaveSelections = function(self, list, pn)
			local pName = ToEnumShortString(pn)
			if list[1] then
				WritePrefToFile("OptionRowArrowType"..pName,'Normal');
			elseif list[2] then
				WritePrefToFile("OptionRowArrowType"..pName,'Classic');
			elseif list[3] then
				WritePrefToFile("OptionRowArrowType"..pName,'Cyber');
			elseif list[4] then
				WritePrefToFile("OptionRowArrowType"..pName,'X');
			elseif list[5] then
				WritePrefToFile("OptionRowArrowType"..pName,'Medium');
			elseif list[6] then
				WritePrefToFile("OptionRowArrowType"..pName,'Small');
			elseif list[7] then
				WritePrefToFile("OptionRowArrowType"..pName,'Dot');
			else
				WritePrefToFile("OptionRowArrowType"..pName,'Normal');
			end;
		end;
	};
	setmetatable( t, t );
	return t;
end

function OptionRowArrowColor()
	-- 2026-10-04: プロファイルごと(Option.ArrowColor)/ ゲストはセッションの間だけ。
	-- 読み出しは ArrowColorReadPref(pn)(Scripts/04 Other.lua)。従来は 1P / 2P の共通設定だけだった。
	local names = { "Rainbow", "Note", "Vivid", "Flat", "SMNote" }
 	local t = {
		Name = "ArrowColor";
		LayoutType = "ShowAllInRow";
		SelectType = "SelectOne";
		OneChoiceForAllPlayers = false;
		ExportOnChange = true;
		Choices = names;
		LoadSelections = function(self, list, pn)
			local v = (type(ArrowColorReadPref) == "function") and ArrowColorReadPref(pn) or nil
			local idx = 1
			for i, n in ipairs(names) do if n == v then idx = i break end end
			list[idx] = true
		end;
		SaveSelections = function(self, list, pn)
			local sel = names[1]
			for i = 1, #names do if list[i] then sel = names[i] break end end
			if GuestSet(pn, "ArrowColor", sel) then return end
			if GAMESTATE:IsHumanPlayer(pn) and PROFILEMAN:IsPersistentProfile(pn) then
				local d = LoadDDRProfileData(pn)
				if type(d) == "table" then
					d.Option = d.Option or {}
					d.Option.ArrowColor = sel
					if SaveDDRProfileData(pn, d) then return end
				end
			end
			WritePrefToFile("OptionRowArrowColor"..ToEnumShortString(pn), sel)
		end;
	};
	setmetatable( t, t );
	return t;
end

function OptionRowNTOption()
	local t = {
		Name = "NTOption";
		LayoutType = "ShowAllInRow";
		SelectType = "SelectOne";
		OneChoiceForAllPlayers = true;
		ExportOnChange = true;
		Choices = {"Off", "On", };
		LoadSelections = function(self, list, pn)
			if ReadPrefFromFile("NTOption") ~= nil then
				if GetUserPref("NTOption")=='Off' then
					list[1] = true
				elseif GetUserPref("NTOption")=='On' then
					list[2] = true
				else
					list[1] = true
				end
			else
				WritePrefToFile("NTOption",'Off');
				list[1] = true;
			end;
		end;
		SaveSelections = function(self, list, pn)
			if list[1] then
				WritePrefToFile("NTOption",'Off');
			elseif list[2] then
				WritePrefToFile("NTOption",'On');
			else
				WritePrefToFile("NTOption",'Off');
			end;
			THEME:ReloadMetrics();
		end;
	};
	setmetatable( t, t );
	return t;
end

-- CONSTANT の ON/OFF(SYSTEM SETTING)。既定 Off。切り替えは次に開くオプション画面から効く
-- (行数は画面生成時に決まる)。プロファイルに Constant が保存されたまま Off にしても、
-- 選択は Visible に倒れ、プレイも Visible になる(Speed-Appearance / Constant/default.lua 側のガード)。
-- SYSTEM SETTING の OPTION SET(A3 / GRANDPRIX / ALL)。既定 A3。
-- 切り替えは次に開くオプション画面から効く(行数は画面生成時に決まるため)。
-- IMPORTANT: 旧 OptionRowConstantOption(Off / On)から置き換えた(2026-09-06)。
-- 旧設定の値は OptionSetPref() が 1 回だけ移行する。
function OptionRowOptionSet()
	local t = {
		Name = "OptionSet";
		LayoutType = "ShowAllInRow";
		SelectType = "SelectOne";
		OneChoiceForAllPlayers = true;
		ExportOnChange = true;
		Choices = { "A3", "GRANDPRIX", "ALL" };
		LoadSelections = function(self, list, pn)
			local cur = OptionSetPref()
			for i, name in ipairs(OPTION_SET_VALUES) do
				if name == cur then list[i] = true return end
			end
			list[1] = true
		end;
		SaveSelections = function(self, list, pn)
			for i, name in ipairs(OPTION_SET_VALUES) do
				if list[i] then WritePrefToFile("OptionSet", name) return end
			end
		end;
	};
	setmetatable( t, t );
	return t;
end

-- ---- EXTRA STAGE TYPE(NORMAL / GALAXY)------------------------------------
-- SYSTEM SETTING の行。GALAXY にすると DIY Extra / Encore Extra の選曲画面と
-- リザルト画面の BGM・背景が本家イベント BABY-LON'S GALAXY のものになる(Scripts/07 Galaxy.lua)。
-- 進出条件・ゲージ・解禁は変えない。保存先は Save/UserPrefs/<テーマ名>/ExtraStageType.cfg。
-- IMPORTANT: フォーカスで何かを起こす作りにしない(通り抜けられなくなる既知の罠)。
function OptionRowExtraStageType()
	local t = {
		Name = "ExtraStageType";
		LayoutType = "ShowAllInRow";
		SelectType = "SelectOne";
		OneChoiceForAllPlayers = true;
		ExportOnChange = false;
		Choices = { "NORMAL", "GALAXY" };
		LoadSelections = function(self, list, pn)
			local cur = (type(ExtraStageTypePref) == "function") and ExtraStageTypePref() or "NORMAL"
			for i, name in ipairs(EXTRA_STAGE_TYPE_VALUES or { "NORMAL", "GALAXY" }) do
				if name == cur then list[i] = true return end
			end
			list[1] = true
		end;
		SaveSelections = function(self, list, pn)
			for i, name in ipairs(EXTRA_STAGE_TYPE_VALUES or { "NORMAL", "GALAXY" }) do
				if list[i] then WritePrefToFile("ExtraStageType", name) return end
			end
		end;
	};
	setmetatable( t, t );
	return t;
end

-- SHORTCUT SETTING の行。1 行 = 1 操作 × 1 プレイヤー(→ docs/shortcut.md)。
-- 選択肢は { 現在の割り当て, CHANGE, RESET }。行そのものは何も保存しない(fail-closed)。
-- CHANGE / RESET にフォーカスが乗った瞬間を BGAnimations/ScreenGameSettingShortcut overlay.lua が
-- 見張り、取り込みダイアログ / 既定値へ戻す確認 を出してから画面を作り直す(リセット行と同じ作法)。
-- 行名は "Shortcut<操作><P1|P2>"。対訳([OptionTitles] / [OptionExplanations])もこの名前で引かれる。
-- IMPORTANT: metrics の lua 行は Lua 式をカンマで引数分割するため、引数は 1 つの文字列
-- "<操作>:<P1|P2>" で受ける(2 引数の呼び方は行が消える。実績 2026-09-03)。
function OptionRowShortcut(key, pnShortArg)
	local action, pnShort = key, pnShortArg
	if pnShort == nil then
		action, pnShort = string.match(tostring(key), "^(%a+):(P[12])$")
	end
	if not action then
		Trace("[Shortcut] OptionRowShortcut: bad key " .. tostring(key))
		action, pnShort = "StyleToggle", "P1"
	end
	local pn = (pnShort == "P2") and PLAYER_2 or PLAYER_1
	local t = {
		Name = "Shortcut" .. action .. pnShort,
		LayoutType = "ShowAllInRow",
		SelectType = "SelectOne",
		OneChoiceForAllPlayers = true,
		ExportOnChange = false,
		Choices = { ShortcutLabel(ShortcutGet(action, pn)), GSText("Change", "変更"), GSText("Reset", "リセット") },
		LoadSelections = function(self, list, p) list[1] = true end,
		SaveSelections = function(self, list, p) end,
	}
	setmetatable(t, t)
	return t
end

function OptionRowShortcutHintMode()
	return {
		Name="ShortcutHintMode", LayoutType="ShowAllInRow", SelectType="SelectOne",
		OneChoiceForAllPlayers=true, ExportOnChange=true,
		Choices={GSText("HintArcade", "本家表示"), GSText("HintBinding", "設定キー表示")},
		LoadSelections=function(self, list) list[ShortcutHintMode()=="Binding" and 2 or 1]=true end,
		SaveSelections=function(self, list) WritePrefToFile("ShortcutHintMode", list[2] and "Binding" or "Arcade") end,
	}
end

function OptionRowEXScore()
	local t = {
		Name = "EXScore";
		LayoutType = "ShowAllInRow";
		SelectType = "SelectOne";
		OneChoiceForAllPlayers = true;
		ExportOnChange = true;
		Choices = {"Off", "On", };
		LoadSelections = function(self, list, pn)
			if ReadPrefFromFile("OptionRowEXScore") ~= nil then
				if GetUserPref("OptionRowEXScore")=='Off' then
					list[1] = true
				elseif GetUserPref("OptionRowEXScore")=='On' then
					list[2] = true
				else
					list[1] = true
				end
			else
				WritePrefToFile("OptionRowEXScore",'Off');
				list[1] = true;
			end;
		end;
		SaveSelections = function(self, list, pn)
			if list[1] then
				WritePrefToFile("OptionRowEXScore",'Off');
			elseif list[2] then
				WritePrefToFile("OptionRowEXScore",'On');
			else
				WritePrefToFile("OptionRowEXScore",'Off');
			end;
		end;
	};
	setmetatable( t, t );
	return t;
end

-- ============================================================
-- ASSIST : フレアゲージ選択中はアシストオプションを固定する(本家 A3 と同じ制限)。
--
-- ゲージ行(OptionRowGauge)のフォーカス値は 0 始まりで
--   0 = NORMAL / 1〜10 = FLARE Ⅰ〜EX / 11 = LIFE4 / 12 = RISKY。
-- IMPORTANT: OptionRowGauge() 内の FLARE_FIRST(1 始まり)と対。片方だけ直さないこと。
--
-- 消費側は 3 つ:
--   BGAnimations/ScreenPlayerOptions underlay/options.lua      … 赤枠・白文字・強制値の表示
--   BGAnimations/ScreenPlayerOptions underlay/default.lua      … 左右の移動阻止・ブザー・震え
--   BGAnimations/ScreenGameplay decorations/default.lua        … 実効値の保険
-- ============================================================
-- FLOATING有りは1～11、A3はFLOATINGを除いた1～10がフレア枠。
FLARE_CHOICE_FIRST = 1
FLARE_CHOICE_LAST  = 11
function IsFlareGaugeChoice(choice)
	-- COURSE : コースはフレア不可なので、フレアの選択肢に合わせても
	-- アシスト 3 行を赤ロックしない(効かないものに合わせて操作を塞がない)。
	if GAMESTATE:IsCourseMode() then return false end
	local last = IsFloatingFlareEnabled() and FLARE_CHOICE_LAST or FLARE_CHOICE_LAST - 1
	return type(choice) == "number"
		and choice >= FLARE_CHOICE_FIRST and choice <= last
end

-- フレア選択時に強制するアシストオプション。
-- metrics.ini [ScreenOptionsMaster] の CutDefault / FreezeDefault / JumpDefault と同一文字列。
FLARE_FORCED_ASSIST_MODS = "no little,no dizzyholds,no noholds,no nojumps"   -- dizzyholds = CUT2 の目印(metrics の Cut 行)

-- 対象の行。**行を増減するときはここだけ直せばよい**(下の 2 つはここから作る)。
--   choice … 強制する選択肢(0 始まり)。Cut,1=Off / Freeze,1=On / Jump,1=On がいずれも index 0
--   mod    … モディファイア名。choice 0 側は "no " を付けた否定形になる
-- IMPORTANT: 行を足したら FLARE_FORCED_ASSIST_MODS の文字列も揃えること
-- (あちらは metrics の *Default と同一である必要があるため、あえて直書きしてある)。
local FLARE_ASSIST_ROWS = {
	-- CUT は 3 択(Off / CUT1 / CUT2)。CUT2 の目印は dizzyholds(metrics の Cut 行。2026-10-01)
	Cut    = { choice = 0, mod = "little", mods = { [0] = "no little,no dizzyholds", [1] = "little,no dizzyholds", [2] = "no little,dizzyholds" } },
	Freeze = { choice = 0, mod = "noholds" },
	Jump   = { choice = 0, mod = "nojumps" },
}

-- 行名 → 強制する選択肢。options.lua と underlay/default.lua が読む。
FLARE_FORCED_ASSIST_CHOICE = {}
for name, e in pairs(FLARE_ASSIST_ROWS) do
	FLARE_FORCED_ASSIST_CHOICE[name] = e.choice
end

-- IMPORTANT: Cut / Freeze / Jump は metrics の list 行で、エンジンは左右で
-- 「フォーカス」だけでなく「選択値」も動かす。ロック中に SetChoiceInRowWithFocus で
-- 戻せるのはフォーカスだけなので、**裏で選択値がずれる**(Lua に選択値の setter は無い)。
-- そのため画面に見えている値(= フォーカス)を毎フレーム公開しておき、
-- ゲージ行(エクスポート順の最後)で 3 行ぶんのモディファイアを組み立て直す。
-- CONSTANT_MS_FOCUS とまったく同じ作法。公開するのは
-- BGAnimations/ScreenPlayerOptions underlay/default.lua の見張り。
FLARE_ASSIST_FOCUS = {}

-- ============================================================
-- ゲージ選択はプレイヤー別。FlareMode は共有画面の演出用に最高レベルを残す。
-- ゲージ増減・描画・記録では FlareModeForPlayer(pn) を使う。
GAUGE_FLARE_LEVELS = {"1","2","3","4","5","6","7","8","9","EX"}
-- FLOATING FLARE(段階 4。2026-10-07): GAUGE_FLARE_SEL / プロファイルの FlareLevel では 11 で表す。
-- 共有画面の集約では EX より上。プレイヤー別の増減と色は Scripts/07 FloatingFlare.lua が受け持つ。
GAUGE_FLOATING_SEL = 11

-- pn -> フレアのレベル番号(1..10)。フレア以外を選んでいれば nil。
GAUGE_FLARE_SEL = {}

-- GAUGE_FLARE_SEL から共有画面用の FlareMode を決め直す。Load / Save の両方から呼ぶ。
function GaugeSyncFlareMode()
	local best = 0
	for _, pn in ipairs(GAMESTATE:GetHumanPlayers()) do
		local i = GAUGE_FLARE_SEL[pn]
		if i == GAUGE_FLOATING_SEL and not IsFloatingFlareEnabled() then
			GAUGE_FLARE_SEL[pn] = nil i = nil
		end
		if type(i) == "number" and i > best then best = i end
	end
	if best > 0 then
		FlareMode = GAUGE_FLARE_LEVELS[best] or "EX"   -- 11 = FLOATING
	else
		FlareMode = nil
	end
	return FlareMode
end

-- 実際にそのプレイヤーが選んだフレア。コース等で FlareMode が解除された回は無効。
function FlareModeForPlayer(pn)
	if FlareMode == nil or type(GAUGE_FLARE_SEL) ~= "table" then return nil end
	local i = GAUGE_FLARE_SEL[pn]
	if i == GAUGE_FLOATING_SEL then
		if IsFloatingFlareEnabled() then return "EX" end
		return nil
	end
	if type(i) == "number" then return GAUGE_FLARE_LEVELS[i] end
	return nil
end

-- プロファイル読込直後、オプション画面を開かなくても初回のゲージを有効にする。
function GaugeRestoreProfileSession()
	GAUGE_FLARE_SEL = {}
	for _, pn in ipairs(GAMESTATE:GetHumanPlayers()) do
		if not (type(IsGuestPlayer) == "function" and IsGuestPlayer(pn)) then
			local data = LoadDDRProfileData(pn)
			local level = data and tonumber(data.FlareLevel)
			if data and data.Flare == 1 and level and level >= 1 and level <= GAUGE_FLOATING_SEL
				and (level ~= GAUGE_FLOATING_SEL or IsFloatingFlareEnabled()) then
				GAUGE_FLARE_SEL[pn] = level
				GAMESTATE:ApplyPreferredModifiers(pn, "bar,failimmediate")
				Trace("[Gauge] ログイン初回フレア復元 " .. tostring(pn) .. " level=" .. level)
			end
		end
	end
	GaugeSyncFlareMode()
end

-- COURSE : コースはフレア不可(本家: 選べるが NORMAL に戻される)。
-- オプション画面を開かずにコースへ進むと、上のログイン復元やセッション中の選択が残って
-- フレアで遊べてしまった(2026-10-28 実機)。コースを決定してプレイへ進む時点で NORMAL に落とす。
-- オプションを開いた場合は Gauge 行の Load/Save が同じことをする(下の OptionRowGauge)。
-- FloatingFlare は FlareMode でなく GAUGE_FLARE_SEL を直接見るので、FlareMode だけ消すのでは足りない。
-- プロファイルの Flare / FlareLevel は書き換えない(単曲用の設定を壊さない)。段位は EnforceDanModifiers の担当。
function GaugeEnforceCourseNoFlare()
	if not GAMESTATE:IsCourseMode() then return end
	if type(IsDanCourse) == "function" and IsDanCourse() then return end
	for _, pn in ipairs(GAMESTATE:GetHumanPlayers()) do
		local level = GAUGE_FLARE_SEL[pn]
		if type(level) == "number" then
			GAUGE_FLARE_SEL[pn] = nil
			GAMESTATE:ApplyPreferredModifiers(pn, "bar,failimmediate")
			Trace("[Gauge] コースなのでフレアを NORMAL に落とします(決定時) pn=" .. tostring(pn) .. " level=" .. tostring(level))
		end
	end
	GaugeSyncFlareMode()
end

-- そのプレイヤー自身がフレアを選んでいるか(混在時に強制アシストを当てる相手を絞る)。
function IsFlarePlayer(pn)
	return FlareModeForPlayer(pn) ~= nil
end

-- 表示中のフォーカスから "no little,noholds,..." を組み立てる。見張りが動いていなければ nil。
function AssistModsFromFocus(pn)
	local t = (type(FLARE_ASSIST_FOCUS) == "table") and FLARE_ASSIST_FOCUS[pn] or nil
	if type(t) ~= "table" then return nil end
	local out = {}
	for name, e in pairs(FLARE_ASSIST_ROWS) do
		local c = t[name]
		if type(c) == "number" and e.mods and e.mods[c] then
			out[#out+1] = e.mods[c]
		elseif type(c) == "number" then
			out[#out+1] = (c == 0) and ("no " .. e.mod) or e.mod
		end
	end
	if #out == 0 then return nil end
	return table.concat(out, ",")
end

function OptionRowGauge()
	-- DAN_MODE : 段位はゲージが段位ゲージ(GRADE)で固定。
	-- 選択肢を 1 つだけにすると左右キーで動かす先が無くなり、値が固定される。
	-- 段位ゲージの実体は既存の Bar メーター(docs/dan-mode.md)なので
	-- 適用するモディファイアは NORMAL と同じ "bar,failimmediate"。
	-- 行名を "Gauge" と分けているのは表示のため。選択肢の文字は Choices ではなく
	-- Languages の [OptionItemNames] を 行名+インデックス で引いて決まる。
	-- "Gauge" のままだと index 0 が Gauge0=Normal に当たり NORMAL と表示される。
	if type(IsDanCourse) == "function" and IsDanCourse() then
		local t = {
			Name = "GaugeDan",
			LayoutType = "ShowAllInRow",
			SelectType = "SelectOne",
			OneChoiceForAllPlayers = true,
			ExportOnChange = true,
			Choices = { "GRADE" },
			LoadSelections = function(self, list, pn)
				list[1] = true
				GAUGE_FLARE_SEL[pn] = nil
				FlareMode = nil
			end,
			SaveSelections = function(self, list, pn)
				GAUGE_FLARE_SEL[pn] = nil
				FlareMode = nil
				GAMESTATE:ApplyPreferredModifiers(pn, "bar,failimmediate")
				-- プロファイルの Flare 設定は書き換えない。
				-- ここで 0 にすると、通常プレイ用に保存したフレア設定が消えてしまう。
			end,
		};
		setmetatable(t, t);
		return t;
	end

	-- DDR SELECTION の 1st-5th(段階 8。2026-09-17): 原典にバッテリーが無いので **NORMAL だけ**にする
	-- (本家の 1st-5th フォルダのオプション制限にも「ゲージ NORMAL」がある)。段位の GaugeDan と同じ「選択肢を 1 つにする」手。
	-- プロファイルの Flare / FlareLevel は書き換えない(単曲用の設定を壊さない)。
	if type(DDRSelectionGaugeNormalOnly) == "function" and DDRSelectionGaugeNormalOnly() then
		local t = {
			Name = "Gauge",
			LayoutType = "ShowAllInRow",
			SelectType = "SelectOne",
			OneChoiceForAllPlayers = false,
			ExportOnChange = true,
			Choices = { "NORMAL" },
			LoadSelections = function(self, list, pn)
				list[1] = true
				GAUGE_FLARE_SEL[pn] = nil
				GaugeSyncFlareMode()
			end,
			SaveSelections = function(self, list, pn)
				GAUGE_FLARE_SEL[pn] = nil
				GaugeSyncFlareMode()
				local mod = "bar,failimmediate"
				local assist = AssistModsFromFocus(pn)
				if assist then mod = assist .. "," .. mod end
				GAMESTATE:ApplyPreferredModifiers(pn, mod)
			end,
		};
		setmetatable(t, t);
		return t;
	end

	local flareLevels = GAUGE_FLARE_LEVELS

	-- A3は NORMAL → FLARE Ⅰ〜EX → LIFE4 → RISKY。他はNORMALの次にFLOATING。
	-- (0 始まりのフォーカス値での対応は下の FLARE_CHOICE_FIRST / LAST。片方だけ直さないこと)
	-- IMPORTANT: 選択肢の表示文字は Choices の文字列ではなく、
	-- Languages の [OptionItemNames] を Gauge<インデックス> で引いて決まる。
	-- ここの順番を変えたら ja.ini / en.ini の Gauge0〜Gauge12 も同じ順に直すこと。
	local floatingAllowed = IsFloatingFlareEnabled()
	local choices = { "NORMAL" }
	if floatingAllowed then choices[#choices+1] = "FLOATING" end
	for _, lvl in ipairs(flareLevels) do
		choices[#choices+1] = "FLARE " .. lvl
	end
	choices[#choices+1] = "LIFE4"
	choices[#choices+1] = "RISKY"

	-- listは1始まり。A3のFLARE Iは2番目、その他はFLOATING=2／FLARE I=3。
	-- Languagesの固定番号はOptionItemIndexで読み替え、プロフィールの1～11は維持する。
	local FLOATING_INDEX = floatingAllowed and 2 or nil
	local FLARE_FIRST = floatingAllowed and 3 or 2
	local LIFE4_INDEX = FLARE_FIRST + #flareLevels
	local RISKY_INDEX = LIFE4_INDEX + 1

	local t = {
		Name="Gauge",
		LayoutType = "ShowAllInRow",
		SelectType = "SelectOne",
		-- IMPORTANT: **false**。true にすると VERSUS で P1 と P2 が同じゲージに固定される
		-- (2026-09-14 にユーザー報告。LIFE4 と RISKY を選び分けられなかった)。
		-- ゲージ選択は個別。共有画面用の FlareMode も GaugeSyncFlareMode() で更新する。
		OneChoiceForAllPlayers = false,
		ExportOnChange = true,
		Choices = choices;
		LoadSelections = function(self, list, pn)
			local po = GAMESTATE:GetPlayerState(pn):GetPlayerOptionsArray("ModsLevel_Preferred")

			-- COURSE : コースモードはフレア不可(本家の仕様。2026-09-14 ユーザー指定)。
			-- 段位のように選択肢を固定して赤ロックするのではなく、**選べるが効かない**形にする。
			-- ここでプロファイルのフレア設定を無視するので、**開き直すと NORMAL に戻って見える**。
			local courseNoFlare = GAMESTATE:IsCourseMode()

			local data = LoadDDRProfileData(pn)
			-- GUEST : ゲストはプロファイルが無いので、このセッションで選んだフレア(GAUGE_FLARE_SEL)を出す。
			--   (LoadDDRProfileData の既定値 Flare = 0 だと、開き直すたびに NORMAL に戻ってフレアが外れていた)
			if type(IsGuestPlayer) == "function" and IsGuestPlayer(pn) then
				local sel = GAUGE_FLARE_SEL[pn]
				data = { Flare = (type(sel) == "number") and 1 or 0, FlareLevel = sel }
			end
			if (not courseNoFlare) and FLOATING_INDEX and IsFloatingFlareEnabled() and data and data.Flare == 1 and data.FlareLevel == GAUGE_FLOATING_SEL then
				list[FLOATING_INDEX] = true
				GAUGE_FLARE_SEL[pn] = GAUGE_FLOATING_SEL
			elseif (not courseNoFlare) and data and data.Flare == 1 and data.FlareLevel and flareLevels[data.FlareLevel] then
				list[FLARE_FIRST + data.FlareLevel - 1] = true
				GAUGE_FLARE_SEL[pn] = data.FlareLevel
			elseif table.search(po, "4Lives") then
				list[LIFE4_INDEX] = true
				GAUGE_FLARE_SEL[pn] = nil
			elseif table.search(po, "1Lives") then
				list[RISKY_INDEX] = true
				GAUGE_FLARE_SEL[pn] = nil
			else
				list[1] = true
				GAUGE_FLARE_SEL[pn] = nil
			end
			GaugeSyncFlareMode()
		end,
		SaveSelections = function(self, list, pn)
			local mod
			local rawChoice
			for i = 1, #choices do if list[i] then rawChoice = i - 1 break end end
			local flareIndex = nil
			for i, lvl in ipairs(flareLevels) do
				if list[FLARE_FIRST + i - 1] then
					flareIndex = i
					break
				end
			end
			if FLOATING_INDEX and list[FLOATING_INDEX] and IsFloatingFlareEnabled() then flareIndex = GAUGE_FLOATING_SEL end

			-- COURSE : フレアを選んでいても NORMAL として確定させる(上の LoadSelections と対)。
			-- プロファイルのフレア設定も書き換えない(単曲用の設定を壊さないため。段位と同じ)。
			local courseNoFlare = GAMESTATE:IsCourseMode()
			if courseNoFlare and flareIndex then
				Trace("[Gauge] コースなのでフレアは NORMAL に落とします pn=" .. tostring(pn))
				flareIndex = nil
			end

			if flareIndex then
				mod = "bar,failimmediate"
			elseif list[LIFE4_INDEX] then
				mod = "4 lives,battery,failimmediate"
			elseif list[RISKY_INDEX] then
				mod = "1 lives,battery,failimmediate"
			else
				mod = "bar,failimmediate"
			end
			GAUGE_FLARE_SEL[pn] = flareIndex
			GaugeSyncFlareMode()
			Trace("[Gauge] export pn=" .. tostring(pn) .. " set=" .. tostring(OptionSetPref())
				.. " choices=" .. tostring(#choices) .. " selected=" .. tostring(rawChoice)
				.. " flare=" .. tostring(flareIndex) .. " course=" .. tostring(courseNoFlare))

			-- ASSIST : アシスト 3 行(タイミング別カット / フリーズアロー / 同時踏み)を当て直す。
			-- **ゲージ行は LineNames の最後**(OptionNumber() の "Risky")= エクスポート順の最後なので、
			-- ここで当てれば 3 行が export した値を必ず上書きできる(段位の EnforceDanModifiers と同じ理屈)。
			--   フレア  … 禁止なので既定へ強制(本家 A3 と同じ制限)
			--   それ以外 … 画面に見えている値どおりに矯正する。ロック中にエンジンが裏で
			--              動かした「選択値」のずれを打ち消すため(→ FLARE_ASSIST_FOCUS)
			-- IMPORTANT: Scripts/04 Other.lua の OptionNumber() でゲージ行を最後から動かすと
			-- 黙って壊れる。並びを変えるときは両方を見ること。
			-- IMPORTANT: and-or の三項擬似構文にしない。FLARE_FORCED_ASSIST_MODS が
			-- 何かの拍子に nil になると、フレアなのに黙って「フォーカスどおり」へ落ちて
			-- 制限が外れる(検証中に実際に踏んだ)。
			local assist
			if flareIndex then
				assist = FLARE_FORCED_ASSIST_MODS
				if assist == nil then
					Trace("[Assist] FLARE_FORCED_ASSIST_MODS が未定義です。強制を当てられません")
				end
			else
				assist = AssistModsFromFocus(pn)
			end
			if assist then mod = assist .. "," .. mod end

			if not courseNoFlare then
				local data = LoadDDRProfileData(pn)
				if data then
					data.Flare = flareIndex and 1 or 0
					data.FlareLevel = flareIndex or 0
					SaveDDRProfileData(pn, data)
				end
			end

			if mod ~= "" then
				GAMESTATE:ApplyPreferredModifiers(pn, mod)
			end
		end,
	};
	setmetatable(t, t);
	return t;
end

-- ============================================================
-- ここから下、GAME SETTING(プロファイル別詳細設定画面)用に追加
-- ============================================================

-- PLAYER SETTING の 1 行目。編集対象のプロファイルを選ぶ。
--
-- IMPORTANT: この行を動かしただけでは下の行は並び直らない。
-- ScreenOptions は画面を作るときに一度だけ全行の値を読むため。
-- 切替の検知と画面の作り直しは
-- BGAnimations\ScreenGameSettingDetail overlay.lua が行う。
--
-- IMPORTANT: OneChoiceForAllPlayers = true。編集対象は 1 つなので、
-- 1P/2P で別々に選ばせない(2 人分のカーソルを出さないためでもある)。
function OptionRowGameSettingProfile()
	-- 一覧は行を作るときに 1 回だけ取る。画面ごと作り直されるので古くならない。
	local list = GameSettingProfileList()
	local choices = {}
	for _, e in ipairs(list) do choices[#choices + 1] = e.name end
	if #choices == 0 then choices[1] = "NO PROFILE" end

	local t = {
		Name = "GameSettingProfile",
		-- 名前が長くなり得るので 1 つずつ出す(Area / BPL と同じ)。
		LayoutType = "ShowOneInRow",
		SelectType = "SelectOne",
		OneChoiceForAllPlayers = true,
		ExportOnChange = true,
		Choices = choices,
		LoadSelections = function(self, sel, pn)
			local cur = GetGameSettingProfileID()
			local idx = 1
			for i, e in ipairs(list) do
				if e.id == cur then idx = i break end
			end
			sel[idx] = true
		end,
		SaveSelections = function(self, sel, pn)
			for i = 1, #sel do
				if sel[i] and list[i] then
					SetGameSettingProfileID(list[i].id)
					break
				end
			end
		end,
	}
	setmetatable(t, t)
	return t
end


-- ---- プロファイル名の変更(PLAYER SETTING の 2 行目)-------------
-- 選択肢は { 現在の名前, "変更" }。行そのものは何も保存しない(fail-closed)。
-- 「変更」にフォーカスが乗った瞬間を BGAnimations/ScreenGameSettingDetail overlay.lua が
-- 見張り、自前の名前入力パネルを開く。リセット行とまったく同じ作法。
--
-- IMPORTANT: **エンジンの ScreenTextEntry は Lua から使えない。**
-- Docs/Luadoc/Lua.xml の ScreenTextEntry は関数を 1 つも公開しておらず、
-- SM5 系テーマが使う SetTextEntrySettings は **OutFox.exe に文字列すら無い**
-- (2026-09-06 にバイナリで確認)。そのため自前パネルで作ってある。
function ProfileDisplayName(id)
	id = id or GetGameSettingProfileID()
	if not id then return "" end
	local ok, name = pcall(function()
		local pf = PROFILEMAN:GetLocalProfile(id)
		return pf and pf:GetDisplayName() or ""
	end)
	return (ok and type(name) == "string") and name or ""
end

-- 実処理。名前入力パネルの決定からだけ呼ばれる。
function SetProfileDisplayName(name)
	local id = GetGameSettingProfileID()
	if not id or type(name) ~= "string" then return false end
	name = name:gsub("%s+$", "")
	if name == "" then return false end
	local ok = pcall(function()
		local pf = PROFILEMAN:GetLocalProfile(id)
		if not pf then error("profile not found") end
		pf:SetDisplayName(name)
		PROFILEMAN:SaveLocalProfile(id)
	end)
	Trace("[GameSetting] プロファイル名を変更しました id=" .. tostring(id)
		.. " name=" .. tostring(name) .. " ok=" .. tostring(ok))
	return ok
end

function OptionRowProfileName()
	local cur = ProfileDisplayName()
	if cur == "" then cur = "NO PROFILE" end
	local t = {
		Name = "ProfileName",
		-- IMPORTANT: **ShowAllInRow**。ShowOneInRow だと「変更」にフォーカスが乗った
		-- 瞬間にパネルが開くため、**「変更」の文字が一度も描かれない**
		-- (2026-09-06 実機。所属エリアで「変更の項目が無い」と報告があった)。
		-- リセット行(MakeResetRow)と同じく両方出す。
		LayoutType = "ShowAllInRow",
		SelectType = "SelectOne",
		OneChoiceForAllPlayers = true,
		ExportOnChange = false,
		Choices = { cur, GSText("Change", "変更") },
		LoadSelections = function(self, list, pn) list[1] = true end,
		-- 何もしない。書き込むのは名前入力パネル側。
		SaveSelections = function(self, list, pn) end,
	}
	setmetatable(t, t)
	return t
end

-- ---- 基本プレイサイド(SYSTEM / PLAYER、2026-10-20)-----------------
function OptionRowCardLoginDefaultSide()
	local t = {
		Name = "CardLoginDefaultSide",
		LayoutType = "ShowAllInRow", SelectType = "SelectOne",
		OneChoiceForAllPlayers = true, ExportOnChange = true,
		Choices = { "1P", "2P" },
		LoadSelections = function(self, list, pn)
			local side = type(CardDefaultLoginSide) == "function" and CardDefaultLoginSide() or "P1"
			list[1], list[2] = side == "P1", side == "P2"
		end,
		SaveSelections = function(self, list, pn)
			if not list[1] and not list[2] then return end
			local side = list[1] and "P1" or "P2"
			if ReadPrefFromFile("CardLoginDefaultSide") == side then return end
			local ok = WritePrefToFile("CardLoginDefaultSide", side)
			Trace("[CardSide] SYSTEM saved side=" .. side .. " ok=" .. tostring(ok))
		end,
	}
	setmetatable(t, t)
	return t
end

function OptionRowProfileLoginSide()
	local t = {
		Name = "ProfileLoginSide",
		LayoutType = "ShowAllInRow", SelectType = "SelectOne",
		OneChoiceForAllPlayers = true, ExportOnChange = true,
		Choices = { GSText("LoginSideSystem", "SYSTEMに従う"), "1P", "2P" },
		LoadSelections = function(self, list, pn)
			local id = GetGameSettingProfileID()
			local side = type(CardProfileLoginSide) == "function" and CardProfileLoginSide(id) or nil
			list[1], list[2], list[3] = side == nil, side == "P1", side == "P2"
		end,
		SaveSelections = function(self, list, pn)
			local id = GetGameSettingProfileID()
			if not id or (not list[1] and not list[2] and not list[3]) then return end
			local side
			if not list[1] then side = list[2] and "P1" or "P2" end
			local data = LoadGameSettingProfileData()
			if data.LoginSide == side then return end
			data.LoginSide = side -- nil=SYSTEMに従う。未設定をP1/P2で埋めない。
			local ok = SaveGameSettingProfileData(data)
			Trace("[CardSide] PROFILE saved id=" .. tostring(id) .. " side=" .. tostring(side or "SYSTEM") .. " ok=" .. tostring(ok))
		end,
	}
	setmetatable(t, t)
	return t
end

-- ---- 体重(カロリー計算用。2026-10-04)--------------------------------
-- カロリーはエンジンが踏むたびに Editable.ini の WeightPounds から計算する(Player::Step)。
-- 0 のときエンジンは 120 ポンド(約 54kg)として計算する(Profile::GetCalculatedWeightPounds。exe で確認)。
-- IMPORTANT: 行には値を**出さない**(ユーザー指定。プロファイルを見ただけで体重が見えないように)。
--   入力パネルも現在の値を出さず、空から入力する。書き込むのは overlay の体重入力パネル。
WEIGHT_KG_MIN = 20
WEIGHT_KG_MAX = 200
WEIGHT_LB_PER_KG = 2.20462

function ProfileWeightPounds(id)
	id = id or GetGameSettingProfileID()
	if not id then return 0 end
	local ok, v = pcall(function()
		local pf = PROFILEMAN:GetLocalProfile(id)
		return pf and pf:GetWeightPounds() or 0
	end)
	return (ok and tonumber(v)) or 0
end

-- kg(整数)で受けてポンドで保存する。0 = 未設定(エンジンの既定 120 ポンド)。
function SetProfileWeightKg(kg)
	local id = GetGameSettingProfileID()
	kg = tonumber(kg)
	if not id or kg == nil then return false end
	local lb = 0
	if kg > 0 then
		if kg < WEIGHT_KG_MIN or kg > WEIGHT_KG_MAX then return false end
		lb = math.floor(kg * WEIGHT_LB_PER_KG + 0.5)
	end
	local ok = pcall(function()
		local pf = PROFILEMAN:GetLocalProfile(id)
		if not pf then error("profile not found") end
		pf:SetWeightPounds(lb)
		PROFILEMAN:SaveLocalProfile(id)
	end)
	-- IMPORTANT: ログにも値を書かない(設定したかどうかだけ)
	Trace("[GameSetting] 体重を" .. (lb > 0 and "設定" or "未設定に") .. "しました id=" .. tostring(id) .. " ok=" .. tostring(ok))
	return ok
end

function OptionRowWeight()
	local cur = (ProfileWeightPounds() > 0) and GSText("WeightSet", "設定済み") or GSText("WeightUnset", "未設定")
	local t = {
		Name = "Weight",
		LayoutType = "ShowAllInRow",   -- 「変更」の文字を出すため(ProfileName と同じ)
		SelectType = "SelectOne",
		OneChoiceForAllPlayers = true,
		ExportOnChange = false,
		Choices = { cur, GSText("Change", "変更") },
		LoadSelections = function(self, list, pn) list[1] = true end,
		SaveSelections = function(self, list, pn) end,
	}
	setmetatable(t, t)
	return t
end

-- ---- ALL(フルオプション)専用の行 --------------------------------
-- IMPORTANT: 既存の OptionRowArrowType / OptionRowScreenFilter /
-- OptionRowGuideLines は **SYSTEM SETTING 用で UserPref に書く**。
-- ところが実際にプレイで読まれるのは GetNoteSkinType / FilterReadPref /
-- GuidelineReadPref で、**プロファイルの値が UserPref より優先**される。
-- そのまま流用するとプロファイルのある人には効かないので、
-- **プレイ中のプロファイルへ書く版**をここに用意する。
-- プロファイルが無いプレイヤー(ゲスト)では従来どおり UserPref に落ちる。

local function PlayProfileGet(pn, key)
	local d = LoadDDRProfileData(pn)
	return d and d.Option and d.Option[key]
end

local function PlayProfileSet(pn, key, value)
	if GAMESTATE:IsHumanPlayer(pn) and PROFILEMAN:IsPersistentProfile(pn) then
		local d = LoadDDRProfileData(pn)
		if type(d) == "table" then
			if not d.Option then d.Option = {} end
			d.Option[key] = value
			SaveDDRProfileData(pn, d)
			return true
		end
	end
	return false
end

-- 矢印オブジェ。選択肢と並びは ARROW_TYPES(Scripts/04 Other.lua)に従う。
function OptionRowArrowTypePlay()
	local names = {}
	for _, e in ipairs(ARROW_TYPES) do names[#names+1] = e.name end
	local t = {
		Name = "ArrowTypePlay",
		LayoutType = "ShowAllInRow",
		SelectType = "SelectOne",
		OneChoiceForAllPlayers = false,
		ExportOnChange = true,
		Choices = names,
		LoadSelections = function(self, list, pn)
			local v = PlayProfileGet(pn, "ArrowType")
			local isGuest, gv = GuestGet(pn, "ArrowType")
			if isGuest then v = gv end
			local idx
			if type(v) == "number" then
				idx = v + 1
			elseif type(v) == "string" then
				for i, e in ipairs(ARROW_TYPES) do if e.name == v then idx = i break end end
			end
			if idx == nil then
				local up = GetUserPref("OptionRowArrowType" .. ToEnumShortString(pn))
				for i, e in ipairs(ARROW_TYPES) do if e.name == up then idx = i break end end
			end
			list[idx or 1] = true
		end,
		SaveSelections = function(self, list, pn)
			for i = 1, #names do
				if list[i] then
					if GuestSet(pn, "ArrowType", names[i]) then return end
					if not PlayProfileSet(pn, "ArrowType", i - 1) then
						WritePrefToFile("OptionRowArrowType" .. ToEnumShortString(pn), names[i])
					end
					return
				end
			end
		end,
	}
	setmetatable(t, t)
	return t
end

-- スクリーンフィルター。プロファイル側は 0〜3 の数値で持つ(FilterReadPref と同じ)。
function OptionRowScreenFilterPlay()
	local names = { "Off", "Dark", "Darker", "Darkest" }
	local t = {
		Name = "ScreenFilterPlay",
		LayoutType = "ShowAllInRow",
		SelectType = "SelectOne",
		OneChoiceForAllPlayers = false,
		ExportOnChange = true,
		Choices = names,
		LoadSelections = function(self, list, pn)
			local v = PlayProfileGet(pn, "ScreenFilter")
			local idx = (type(v) == "number") and (v + 1) or nil
			-- IMPORTANT: ゲストを先に見る。LoadDDRProfileData はゲストにも既定値(0 = Off)を返すので、
			--   後に回すと画面に Off と出て、閉じた瞬間に Off が保存されていた(2026-10-04 ユーザー報告の原因)。
			if type(IsGuestPlayer) == "function" and IsGuestPlayer(pn) then idx = nil end
			if idx == nil and type(IsGuestPlayer) == "function" and IsGuestPlayer(pn) and type(FilterReadPref) == "function" then
				local g = FilterReadPref(pn, true)
				for i, n in ipairs(names) do if n == g then idx = i break end end
			end
			if idx == nil then
				local up = GetUserPref("OptionRowScreenFilter" .. ToEnumShortString(pn))
				for i, n in ipairs(names) do if n == up then idx = i break end end
			end
			list[idx or 1] = true
		end,
		SaveSelections = function(self, list, pn)
			for i = 1, #names do
				if list[i] then
					if type(IsGuestPlayer) == "function" and IsGuestPlayer(pn) then
						GUEST_SCREEN_FILTER = GUEST_SCREEN_FILTER or {}
						GUEST_SCREEN_FILTER[pn] = names[i]
					elseif not PlayProfileSet(pn, "ScreenFilter", i - 1) then
						WritePrefToFile("OptionRowScreenFilter" .. ToEnumShortString(pn), names[i])
					end
					return
				end
			end
		end,
	}
	setmetatable(t, t)
	return t
end

-- ガイドライン(OFF / BORDER / CENTER)。並びと値の変換は OptionRowGuideLineProfile と共用。
-- プロファイルが無い(ゲスト)ときは共通設定に "Off" / "Border" / "Center" を書く。
function OptionRowGuideLinesPlay()
	local t = {
		Name = "GuideLinesPlay",
		LayoutType = "ShowAllInRow",
		SelectType = "SelectOne",
		OneChoiceForAllPlayers = false,
		ExportOnChange = true,
		Choices = GUIDELINE_CHOICES,
		LoadSelections = function(self, list, pn)
			local isGuest, gv = GuestGet(pn, "Guidelines")
			if isGuest then list[GuideChoiceOfMode(gv)] = true return end
			list[GuideChoiceOfValue(PlayProfileGet(pn, "Guidelines"))] = true
		end,
		SaveSelections = function(self, list, pn)
			local mode = GuideSelectedMode(list)
			if GuestSet(pn, "Guidelines", mode) then return end
			if not PlayProfileSet(pn, "Guidelines", GUIDELINE_VALUE_OF_MODE[mode] or 0) then
				WritePrefToFile("OptionRowGuideLines", mode)
			end
		end,
	}
	setmetatable(t, t)
	return t
end

-- 使用キャラクター(ALL のときだけプレイ前のオプション画面に出る)。
-- IMPORTANT: 行名は **"Characters"** にすること。
-- ScreenPlayerOptions underlay/options.lua は値の文字を [OptionItemNames] から引くが、
-- キャラクターは 141 体あって対訳を用意できない。options.lua には
-- **行名 "Characters" を除外して GetAllCharacterNames() から描く専用の分岐**が
-- 元々あるので、その名前に乗る(NoteSkins / DanceStage / ConstantMs と同じ扱い)。
-- metrics の [ScreenOptionsMaster] CharactersExplanation=false も既存。
--
-- 保存は他の ALL 行と同じで**プレイ中のプロファイル優先**。
-- 読み出しは CharacterReadPref(pn)(プロファイル → 共通設定)。
function OptionRowCharacterPlay()
	local names = (type(GetAllCharacterNames) == "function") and GetAllCharacterNames() or { "Random" }
	if #names == 0 then names = { "Random" } end
	local t = {
		Name = "Characters",
		LayoutType = "ShowOneInRow",
		SelectType = "SelectOne",
		OneChoiceForAllPlayers = false,
		ExportOnChange = true,
		Choices = names,
		LoadSelections = function(self, list, pn)
			local v = PlayProfileGet(pn, "Character")
			local isGuest, gv = GuestGet(pn, "Character")
			if isGuest then v = gv end
			local idx
			if type(v) == "string" then
				for i, n in ipairs(names) do if n == v then idx = i break end end
			end
			if idx == nil then
				local up = GetUserPref("SelectCharacter" .. pn)
				for i, n in ipairs(names) do if n == up then idx = i break end end
			end
			list[idx or 1] = true
		end,
		SaveSelections = function(self, list, pn)
			for i = 1, #names do
				if list[i] then
					if DanceStageNoneFocused(SCREENMAN:GetTopScreen(),pn) then return end
					if GuestSet(pn, "Character", names[i]) then return end
					if not PlayProfileSet(pn, "Character", names[i]) then
						WritePrefToFile("SelectCharacter" .. pn, names[i])
					end
					return
				end
			end
		end,
	}
	setmetatable(t, t)
	return t
end

function OptionRowArrowObjectProfile()
	local t = {
		Name = "ArrowObject",
		-- IMPORTANT: **ShowOneInRow**。ShowAllInRow だと 7 択が横に並び、
		-- 右端の "Dot" が右側のガイド画像に隠れて見えなくなる(2026-09-06 実機)。
		-- Area / BPL / CharacterProfile と同じ「1 つずつ出す」形にそろえる。
		LayoutType = "ShowOneInRow",
		SelectType = "SelectOne",
		OneChoiceForAllPlayers = true,
		ExportOnChange = true,
		Choices = {"Normal", "Classic", "Cyber", "X", "Medium", "Small", "Dot"},
		LoadSelections = function(self, list, pn)
			local pData = LoadGameSettingProfileData()
			local val = tonumber(pData and pData.Option and pData.Option.ArrowType) or 0
			val = math.max(0, math.min(6, val))
			for i = 1, #self.Choices do list[i] = (i - 1 == val) end
		end,
		SaveSelections = function(self, list, pn)
			local selVal = 0
			for i = 1, #list do if list[i] then selVal = i - 1 break end end
			local pData = LoadGameSettingProfileData()
			if not pData.Option then pData.Option = {} end
			pData.Option.ArrowType = selVal
			SaveGameSettingProfileData(pData)
		end
	}
	setmetatable(t, t)
	return t
end

function OptionRowScreenFilterProfile()
	local t = {
		Name = "ScreenFilterDetail",
		LayoutType = "ShowAllInRow",
		SelectType = "SelectOne",
		OneChoiceForAllPlayers = true,
		ExportOnChange = true,
		Choices = {"Off", "Dark", "Darker", "Darkest"},
		LoadSelections = function(self, list, pn)
			local pData = LoadGameSettingProfileData()
			local val = tonumber(pData and pData.Option and pData.Option.ScreenFilter) or 0
			val = math.max(0, math.min(3, val))
			for i = 1, #self.Choices do list[i] = (i - 1 == val) end
		end,
		SaveSelections = function(self, list, pn)
			local selVal = 0
			for i = 1, #list do if list[i] then selVal = i - 1 break end end
			local pData = LoadGameSettingProfileData()
			if not pData.Option then pData.Option = {} end
			pData.Option.ScreenFilter = selVal
			SaveGameSettingProfileData(pData)
		end
	}
	setmetatable(t, t)
	return t
end

function OptionRowJudgePriority()
	local t = {
		Name = "JudgePriority",
		LayoutType = "ShowAllInRow",
		SelectType = "SelectOne",
		OneChoiceForAllPlayers = true,
		ExportOnChange = true,
		Choices = {"Judge", "Arrow"},
		LoadSelections = function(self, list, pn)
			local pData = LoadGameSettingProfileData()
			local val = tonumber(pData and pData.Option and pData.Option.JudgePriority) or 0
			list[1] = (val == 0)
			list[2] = (val == 1)
		end,
		SaveSelections = function(self, list, pn)
			local selVal = list[2] and 1 or 0
			local pData = LoadGameSettingProfileData()
			if not pData.Option then pData.Option = {} end
			pData.Option.JudgePriority = selVal
			SaveGameSettingProfileData(pData)
		end
	}
	setmetatable(t, t)
	return t
end

function OptionRowFastSlowProfile()
	local t = {
		Name = "FastSlowDetail",
		LayoutType = "ShowAllInRow",
		SelectType = "SelectOne",
		OneChoiceForAllPlayers = true,
		ExportOnChange = true,
		Choices = {"Off", "On"},
		LoadSelections = function(self, list, pn)
			local pData = LoadGameSettingProfileData()
			local val = pData and pData.Option and pData.Option.FastSlow
			list[1] = (val ~= true)
			list[2] = (val == true)
		end,
		SaveSelections = function(self, list, pn)
			local pData = LoadGameSettingProfileData()
			if not pData.Option then pData.Option = {} end
			pData.Option.FastSlow = list[2] and true or false
			SaveGameSettingProfileData(pData)
		end
	}
	setmetatable(t, t)
	return t
end

-- フレアクリア記録の有効/無効。既定は ON。
-- OFF にしても既存の記録は消えない(書き込みを止めるだけ)。
-- 判定は Scripts/02 DDRProfileData.lua の IsFlareRecordEnabled()。
function OptionRowFlareRecord()
	local t = {
		Name = "FlareRecord",
		LayoutType = "ShowAllInRow",
		SelectType = "SelectOne",
		OneChoiceForAllPlayers = true,
		ExportOnChange = true,
		-- IMPORTANT: **「リセット」は必ず末尾**に置くこと。フォーカスが乗った瞬間に
		-- 確認ダイアログを出す作りなので、途中に置くと通り抜けられなくなる
		-- (SHORTCUT SETTING で 2 度踏んだ。→ docs/shortcut.md)。
		Choices = {"On", "Off", GSText("Reset", "リセット")},
		LoadSelections = function(self, list, pn)
			local pData = LoadGameSettingProfileData()
			local val = pData and pData.Option and pData.Option.FlareRecord
			-- 既定値が入る前の古いプロファイル(nil)は ON 扱い。
			list[1] = (val ~= false)
			list[2] = (val == false)
		end,
		SaveSelections = function(self, list, pn)
			-- IMPORTANT: 「リセット」にフォーカスがある状態で保存しない。
			-- ExportOnChange なので左右を押すたびにここへ来る。3 番目のときに
			-- 従来どおり `not list[2]` を書くと **Off が On に化ける**。
			if list[3] then return end
			local pData = LoadGameSettingProfileData()
			if not pData.Option then pData.Option = {} end
			pData.Option.FlareRecord = not list[2]
			SaveGameSettingProfileData(pData)
		end
	}
	setmetatable(t, t)
	return t
end

-- 使用キャラクター(プロファイル別)。
-- 選択肢は SYSTEM SETTING の SelectCharacter() と同じ GetAllCharacterNames()
-- (先頭が "Random"、以降はキャラクターのフォルダ名)。
-- 保存先は Option.Character。プレイ中の読み出しは CharacterReadPref(pn) で、
-- **プロファイル値が共通設定より優先**される(スクリーンフィルターと同じ)。
-- 141 体あるので Area / BPL と同じく 1 つずつ出す(ShowOneInRow)。
function OptionRowCharacterProfile()
	local names = (type(GetAllCharacterNames) == "function") and GetAllCharacterNames() or { "Random" }
	if #names == 0 then names = { "Random" } end
	local t = {
		Name = "CharacterProfile",
		LayoutType = "ShowOneInRow",
		SelectType = "SelectOne",
		OneChoiceForAllPlayers = true,
		ExportOnChange = true,
		Choices = names,
		LoadSelections = function(self, list, pn)
			local pData = LoadGameSettingProfileData()
			local cur = pData and pData.Option and pData.Option.Character
			local idx = 1
			for i, n in ipairs(names) do
				if n == cur then idx = i break end
			end
			list[idx] = true
		end,
		SaveSelections = function(self, list, pn)
			local sel = names[1]
			for i = 1, #list do
				if list[i] and names[i] then sel = names[i] break end
			end
			local pData = LoadGameSettingProfileData()
			if not pData.Option then pData.Option = {} end
			pData.Option.Character = sel
			SaveGameSettingProfileData(pData)
		end,
	}
	setmetatable(t, t)
	return t
end

-- ---- ライバル(PLAYER SETTING の Rival1〜3)--------------------------
-- ターゲットスコア枠の RIVAL 1〜3 に出す相手(→ docs/rival-target.md)。n = 1..3。
-- 選ぶ先は **NONE / 編集対象以外のローカルプロファイル / SKILL ATTACK の個人(DDR-CODE)** の 3 択
-- (→ docs/skill-attack.md「RIVAL に SA の個人を登録」。2026-09-18 に追加)。
-- 保存先は Option.Rival<n>(文字列。"" = NONE、8 桁ならローカルプロファイル ID、
-- **"SA:" + DDR-CODE なら SKILL ATTACK の個人**)。
-- IMPORTANT: **"SA:" の prefix が無いと、SA の DDR-CODE とローカルプロファイル ID(どちらも
-- 8 桁の数字)を区別できない。** 消費側(Scripts/06 TargetScore.lua の
-- RivalProfileIDs / RivalSkillAttackCodes)はこの prefix の有無だけで種別を判定する。
-- IMPORTANT: 選択肢が 1 次元リストに収まらない(ローカルプロファイル + DDR-CODE の自由入力)ため、
-- **ProfileName / Area と同じ「現在の値 / 変更」の 2 択にし、「変更」でパネルを開く**方式にした
-- (旧版の「ローカルプロファイルだけを 1 次元リストで直接選ぶ」方式は廃止)。
-- パネル本体は BGAnimations/ScreenGameSettingDetail overlay.lua の RivalEntryFrame。
function OptionRowRival(n)
	n = tonumber(n) or 1
	local cur = RivalDisplayText(n)
	local t = {
		Name = "Rival" .. n,
		-- IMPORTANT: ShowAllInRow。ShowOneInRow だと「変更」にフォーカスが乗った瞬間に
		-- パネルが開くため、「変更」の文字が一度も描かれない(→ ProfileName/Area と同じ理由)。
		LayoutType = "ShowAllInRow",
		SelectType = "SelectOne",
		OneChoiceForAllPlayers = true,
		ExportOnChange = false,
		Choices = { cur, GSText("Change", "変更") },
		LoadSelections = function(self, list, pn) list[1] = true end,
		-- 何もしない。書き込むのは Rival 登録パネル側(SetGameSettingRival)。
		SaveSelections = function(self, list, pn) end,
	}
	setmetatable(t, t)
	return t
end

-- Rival1〜3 の生値("00000001" のようなローカルプロファイル ID / "SA:12345678" / "" = NONE)。
function CurrentRivalValue(n)
	local pData = LoadGameSettingProfileData()
	local v = pData and pData.Option and pData.Option["Rival" .. tostring(n)]
	return (type(v) == "string") and v or ""
end

-- 行の「現在の値」に出す文字列。ローカルプロファイルは表示名、SA は sa_dancers.lua が
-- 引ければ名前、引けなければコードのまま(次に Tools_skillattack.bat を実行すれば名前になる)。
function RivalDisplayText(n)
	local v = CurrentRivalValue(n)
	if v == "" then return "NONE" end
	local code = v:match("^SA:(%d+)$")
	-- SKILL ATTACK は本体の言語が日本語のときだけ。それ以外は登録が残っていても NONE と見せる(値は消さない)
	if code and type(SkillAttackLangOK) == "function" and not SkillAttackLangOK() then return "NONE" end
	if code then
		local info = (type(SkillAttackDancerInfo) == "function") and SkillAttackDancerInfo(code) or nil
		if info and type(info.name) == "string" and info.name ~= "" then
			return "SA: " .. info.name
		end
		return "SA: " .. code .. GSText("Unconfirmed", "(未確認)")
	end
	local ok, name = pcall(function()
		local pf = PROFILEMAN:GetLocalProfile(v)
		return pf and pf:GetDisplayName() or nil
	end)
	if ok and type(name) == "string" and name ~= "" then return name end
	return "NONE"   -- 消えたプロファイル
end

-- 実処理。Rival 登録パネル(RivalEntryFrame)の決定からだけ呼ばれる。
-- value は "" / "00000001"(ローカルプロファイル ID)/ "SA:12345678"(SA の DDR-CODE)。
function SetGameSettingRival(n, value)
    local code=type(value)=="string" and value:match("^SA:(%d+)$")
    if code then
        local allowed=false
        if type(SkillAttackRivalCandidates)=="function" then
            for _,r in ipairs(SkillAttackRivalCandidates()) do if r.code==code then allowed=true break end end
        end
        if not allowed then return false end
    end
	local pData = LoadGameSettingProfileData()
	if not pData.Option then pData.Option = {} end
	pData.Option["Rival" .. tostring(n)] = value or ""
	SaveGameSettingProfileData(pData)
	Trace("[GameSetting] Rival" .. tostring(n) .. " -> " .. tostring(value))
	return true
end

-- ============================================================
-- 記録のリセット(スター / 段位)
--
-- IMPORTANT: 行そのものは**何も消さない**。実際のリセットは
-- BGAnimations\ScreenGameSettingDetail overlay.lua の確認ダイアログで
-- YES を選んだときに ResetGameSettingStar() /
-- ResetGameSettingDanSingle() / ResetGameSettingDanDouble() が呼ばれる。
-- 行に処理を持たせないことで、**確認を通らない限り消えない**(fail-closed)。
--
-- 1 つ目の選択肢に現在値を出しているのは、何を消すのかが分かるようにするため。
-- 選択肢の表示文字は [OptionItemNames] に定義が無ければ Choices の文字列が
-- そのまま出る(BPL / 所属エリアと同じ)。
-- ============================================================

-- 段位の表示名。DanRankValue()(Scripts/03 DanRecord.lua)の戻り値が添字。
-- GAME SETTING の画面の文言(本体の言語。[GameSettingText])。無ければ fallback(日本語)。
function GSText(key, fallback)
	local ok, s = pcall(function()
		if THEME:HasString("GameSettingText", key) then return THEME:GetString("GameSettingText", key) end
	end)
	if ok and type(s) == "string" and s ~= "" then return s end
	return fallback or key
end

local DAN_DISPLAY_JA = {
	"初段", "二段", "三段", "四段", "五段",
	"六段", "七段", "八段", "九段", "十段", "皆伝",
}

local function DanDisplay(v)
	local r = (type(DanRankValue) == "function") and DanRankValue(v) or 0
	if r == 0 then return GSText("DanNone", "なし") end
	return GSText("Dan" .. r, DAN_DISPLAY_JA[r] or tostring(v))
end

-- 実処理。確認ダイアログの YES からだけ呼ばれる。
function ResetGameSettingStar()
	local d = LoadGameSettingProfileData()
	if type(d) ~= "table" then return false end
	d.Star = 0
	SaveGameSettingProfileData(d)
	Trace("[GameSetting] スター獲得数をリセットしました")
	return true
end

-- 段位は SP / DP を別々にリセットする。片方だけ消したい場面があるため。
local function ResetDanField(field, label)
	local d = LoadGameSettingProfileData()
	if type(d) ~= "table" then return false end
	d[field] = 0
	SaveGameSettingProfileData(d)
	Trace("[GameSetting] " .. label .. " の段位をリセットしました")
	return true
end

function ResetGameSettingDanSingle() return ResetDanField("SingleDan", "SINGLE") end
function ResetGameSettingDanDouble() return ResetDanField("DoubleDan", "DOUBLE") end

-- フレアクリア記録の全消去。確認ダイアログの YES からだけ呼ばれる。
-- 保存先は Save/LocalProfiles/{ID}/DDRFlareClears.lua(→ docs/flare-gauge.md)。
-- IMPORTANT: 空テーブルを書くだけでは駄目。LoadFlareClearsByProfileID() は
-- 「専用ファイルが空なら旧 DDRProfileData.lua の FlareClears から移行する」ので、
-- 旧フィールドも一緒に空にしないと**次に読んだ時点で復活する**。
function ResetGameSettingFlareClears()
	local id = GetGameSettingProfileID()
	if not id then return false end

	local ok = SaveFlareClearsByProfileID(id, {})
	-- 旧データ(移行元)も空にする
	local d = LoadDDRProfileDataByProfileID(id)
	if type(d) == "table" and type(d.FlareClears) == "table" then
		d.FlareClears = {}
		SaveDDRProfileDataByProfileID(id, d)
	end
	-- 選曲画面のバッジが握っているキャッシュも捨てる
	FlareClearCache = {}
	Trace("[GameSetting] フレアクリア記録をリセットしました id=" .. tostring(id)
		.. " write=" .. tostring(ok))
	return true
end

-- GOLDEN LEAGUE のリセット(段階 2b)。→ docs/golden-league.md
--
-- IMPORTANT: **SYSTEM SETTING には置けない。** リーグのポイントとクラスは
--   プロファイル別なのに、SYSTEM SETTING はタイトルから入る = 誰もログインしていない。
--   読めば既定値、書けば黙って false になる(→ docs/game-setting.md)。
--   だから PLAYER SETTING(編集対象 = GAMESETTING_PROFILE_ID)に置く。
-- IMPORTANT: **基準値(LeagueBase)も一緒に消す。** そうしないと
--   「初回の実績で焼き付いた閾値」を捨てる手段が無くなる(R-5 の再校正の導線)。
-- IMPORTANT: バッジ(League)は**退避してあった手動値(LeagueManual)に戻す**。
--   自動モードが上書きする前の見た目に戻すため。
function ResetGameSettingLeague()
	local d = LoadGameSettingProfileData()
	if type(d) ~= "table" then return false end
	d.LeagueRank        = 0
	d.LeagueSeasonScore = 0
	d.LeagueSeasonSongs = 0
	d.LeaguePrevScore   = 0
	d.LeagueSeasonNo    = 1
	d.LeagueSeasonStart = nil   -- 次の加点で「今日」から張り直す
	d.LeagueBase        = nil   -- 基準値も捨てる(再校正)
	d.LeagueNewMeters   = nil
	-- まだ見せていない結果発表があれば捨てる
	d.LeagueResultPending = 0
	-- IMPORTANT: バッジ(League)は **0(所属なし)にする**。
	--   最初は「自動モードが上書きする前の手動値(LeagueManual)へ戻す」ようにしていたが、
	--   2026-09-14 の実機で**リセットしたのにログイン画面が GOLD のまま**になった
	--   (古い手動値が 1 = Gold だったため)。リセットは**消す**操作なので 0 が正しい。
	d.League = 0
	d.LeagueManual = nil
	SaveGameSettingProfileData(d)
	-- 演出 pref(マシン共通)も所属なしに合わせる。自動モードのときだけ。
	-- 手動固定はユーザーが選んだ見た目なので触らない(SyncLeaguePref の中で判定している)。
	if type(SyncLeaguePref) == "function" then pcall(SyncLeaguePref, 0) end
	Trace("[GameSetting] GOLDEN LEAGUE のポイントとクラスをリセットしました")
	return true
end

-- 表示専用の行を作る共通部分。
local function MakeResetRow(name, currentText)
	local t = {
		Name = name,
		LayoutType = "ShowAllInRow",
		SelectType = "SelectOne",
		OneChoiceForAllPlayers = true,
		ExportOnChange = false,
		Choices = { currentText, GSText("Reset", "リセット") },
		LoadSelections = function(self, list, pn)
			list[1] = true
		end,
		-- 何もしない。消すのは確認ダイアログ側。
		SaveSelections = function(self, list, pn) end,
	}
	setmetatable(t, t)
	return t
end

function OptionRowClearStar()
	local data = LoadGameSettingProfileData()
	local cur  = tonumber(data and data.Star) or 0
	return MakeResetRow("ClearStar", string.format(GSText("Current", "現在 %s"), string.format(GSText("StarCount", "%d 個"), tonumber(cur) or 0)))
end

function OptionRowClearDanSingle()
	local data = LoadGameSettingProfileData()
	return MakeResetRow("ClearDanSingle", string.format(GSText("Current", "現在 %s"), DanDisplay(data and data.SingleDan)))
end

function OptionRowClearDanDouble()
	local data = LoadGameSettingProfileData()
	return MakeResetRow("ClearDanDouble", string.format(GSText("Current", "現在 %s"), DanDisplay(data and data.DoubleDan)))
end

-- GOLDEN LEAGUE の現在値(クラス / 今期の累計)。行は何も消さない(確認ダイアログが消す)。
function OptionRowLeagueReset()
	local data = LoadGameSettingProfileData()
	local rank = math.floor(tonumber(data and data.LeagueRank) or 0)
	local name = GSText("LeagueNone", "所属なし")
	if type(LEAGUE_RANK_NAMES) == "table" and LEAGUE_RANK_NAMES[rank] and rank > 0 then
		name = string.upper(LEAGUE_RANK_NAMES[rank])
	end
	local score = math.floor(tonumber(data and data.LeagueSeasonScore) or 0)
	-- 3 桁区切り
	local str = tostring(score)
	while true do
		local n
		str, n = string.gsub(str, "^(-?%d+)(%d%d%d)", "%1,%2")
		if n == 0 then break end
	end
	return MakeResetRow("LeagueReset", string.format(GSText("Current", "現在 %s"), name .. " / " .. str))
end

function GetAllBPLNames()
	local names = {"NONE"}
	local ok, folder = pcall(function() return THEME:GetCurrentThemeDirectory() end)
	if not ok or not folder then
		Trace("[GetAllBPLNames] GetCurrentThemeDirectory failed: " .. tostring(folder))
		return names
	end
	folder = folder .. "Graphics/BPL/"
	Trace("[GetAllBPLNames] folder=" .. tostring(folder))
	local ok2, files = pcall(function() return FILEMAN:GetDirListing(folder, false, false) end)
	if not ok2 then
		Trace("[GetAllBPLNames] GetDirListing error: " .. tostring(files))
		return names
	end
	if files then
		Trace("[GetAllBPLNames] files found=" .. tostring(#files))
		table.sort(files)
		for _, f in ipairs(files) do
			if string.match(string.lower(f), "%.png$") then
				table.insert(names, (string.gsub(f, "%.png$", "")))
			end
		end
	else
		Trace("[GetAllBPLNames] files is nil")
	end
	return names
end

function OptionRowBPL()
	local choiceList = GetAllBPLNames()
	local t = {
		Name = "BPL",
		LayoutType = "ShowOneInRow",
		SelectType = "SelectOne",
		OneChoiceForAllPlayers = true,
		ExportOnChange = true,
		Choices = choiceList,
		LoadSelections = function(self, list, pn)
			local pData = LoadGameSettingProfileData()
			local val = pData and pData.BPL
			local valStr = (val == nil or val == 0 or val == "0") and "NONE" or tostring(val)
			local matched = false
			for i, name in ipairs(self.Choices) do
				list[i] = (name == valStr)
				if list[i] then matched = true end
			end
			if not matched then list[1] = true end
		end,
		SaveSelections = function(self, list, pn)
			local selName = "NONE"
			for i, v in ipairs(list) do if v then selName = self.Choices[i] break end end
			local pData = LoadGameSettingProfileData()
			pData.BPL = (selName == "NONE") and 0 or selName
			SaveGameSettingProfileData(pData)
		end
	}
	setmetatable(t, t)
	return t
end

function OptionRowLeague()
	local t = {
		Name = "League",
		LayoutType = "ShowAllInRow",
		SelectType = "SelectOne",
		OneChoiceForAllPlayers = true,
		ExportOnChange = true,
		Choices = {"NONE", "Gold", "Silver", "Bronze"},
		LoadSelections = function(self, list, pn)
			local pData = LoadGameSettingProfileData()
			local val = tonumber(pData and pData.League) or 0
			val = math.max(0, math.min(3, val))
			for i = 1, #self.Choices do list[i] = (i - 1 == val) end
		end,
		SaveSelections = function(self, list, pn)
			local selVal = 0
			for i = 1, #list do if list[i] then selVal = i - 1 break end end
			local pData = LoadGameSettingProfileData()
			pData.League = selVal
			SaveGameSettingProfileData(pData)
		end
	}
	setmetatable(t, t)
	return t
end

-- 所属エリア。選択肢は { 現在のエリア, 変更 } で、「変更」にフォーカスが乗った瞬間に
-- BGAnimations/ScreenGameSettingDetail overlay.lua の選択パネルが開く(名前行と同じ作法)。
--
-- IMPORTANT: **1 行の選択肢として全部並べない。** 項目は 113 個あり、
-- ShowOneInRow の 1 次元リストでは目的地まで最悪 100 回以上の左右操作になる。
-- パネルはグループのタブ(国・地域 / 日本の都道府県 / アメリカの州)+ 2 次元グリッド。
--
-- IMPORTANT: 保存値は**キー文字列**(Scripts/02 ThemePrefs.lua の AREA_LIST)。
-- 旧データ(0〜49 の数値)は MigrateAreaValue() が読み出し時に変換する。
function CurrentAreaKey()
	local pData = LoadGameSettingProfileData()
	return MigrateAreaValue(pData and pData.Area)
end

-- 実処理。選択パネルの決定からだけ呼ばれる。
function SetGameSettingArea(key)
	local pData = LoadGameSettingProfileData()
	if type(pData) ~= "table" then return false end
	pData.Area = key or ""
	SaveGameSettingProfileData(pData)
	Trace("[GameSetting] 所属エリアを設定しました: " .. tostring(key))
	return true
end

function OptionRowArea()
	local cur = GetAreaName(CurrentAreaKey())
	if cur == "" then cur = AreaNameOf(AREA_UNSET) end
	local t = {
		Name = "Area",
		-- IMPORTANT: **ShowAllInRow**。理由は OptionRowProfileName() と同じ。
		LayoutType = "ShowAllInRow",
		SelectType = "SelectOne",
		OneChoiceForAllPlayers = true,
		ExportOnChange = false,
		Choices = { cur, GSText("Change", "変更") },
		LoadSelections = function(self, list, pn) list[1] = true end,
		-- 何もしない。書き込むのは選択パネル側。
		SaveSelections = function(self, list, pn) end,
	}
	setmetatable(t, t)
	return t
end
