function ThemeManager:GetAbsolutePath(sPath, optional)
	local sFinPath = self:GetCurrentThemeDirectory().."/"..sPath
	if not optional then
		assert(FILEMAN:DoesFileExist(sFinPath), "the theme element "..sPath.." is missing")
	end
	return sFinPath
end

function GetJacketPath(item, fallback) 
	if item:HasJacket() then
		return item:GetJacketPath()
	elseif item:HasBackground() then
		return item:GetBackgroundPath()
	elseif item:HasBanner() then
		return item:GetBannerPath()
	else
		return fallback or THEME:GetPathG("Common","fallback jacket")
	end
end

function Sprite:_LoadSCJacket(...)
	return self:Load(GetJacketPath(...))
end

function SameDiffSteps(song, pn)
    if song then
		local diff = GAMESTATE:GetCurrentSteps(pn):GetDifficulty();
		local st = GAMESTATE:GetCurrentStyle():GetStepsType();
		return song:GetOneSteps(st, diff);
	end;
end;

function ReadOrCreateAppearancePlusValueForPlayer(PlayerUID, MyValue)
	local AppearancePlusFile = RageFileUtil:CreateRageFile()
	if AppearancePlusFile:Open("Save/AppearancePlus/"..PlayerUID..".txt",1) then 
		local str = AppearancePlusFile:Read();
		MyValue =str;
	else
		AppearancePlusFile:Open("Save/AppearancePlus/"..PlayerUID..".txt",2);
		AppearancePlusFile:Write("Visible");
		MyValue="Visible";
	end
	AppearancePlusFile:Close();
	return MyValue;
end

function SaveAppearancePlusValueForPlayer( PlayerUID, MyValue)
	local AppearancePlusFile2 = RageFileUtil:CreateRageFile();
	AppearancePlusFile2:Open("Save/AppearancePlus/"..PlayerUID..".txt",2);
	AppearancePlusFile2:Write(tostring(MyValue));
	AppearancePlusFile2:Close();
end

function ScreenGameplay_P1X()
	local st = GAMESTATE:GetCurrentStyle():GetStepsType();
	if st == "StepsType_Dance_Solo" then
		return SCREEN_CENTER_X;
	elseif st == "StepsType_Dance_Couple" then
		return WideScale(SCREEN_CENTER_X-180,SCREEN_CENTER_X-160);
	else
		return WideScale(SCREEN_CENTER_X-180,SCREEN_CENTER_X-240);
	end
end
function ScreenGameplay_P2X()
	local st = GAMESTATE:GetCurrentStyle():GetStepsType();
	if st == "StepsType_Dance_Solo" then
		return SCREEN_CENTER_X;
	elseif st == "StepsType_Dance_Couple" then
		return WideScale(SCREEN_CENTER_X+180,SCREEN_CENTER_X+160);
	else
		return WideScale(SCREEN_CENTER_X+180,SCREEN_CENTER_X+240);
	end
end

function RegionFile()
	if FILEMAN:DoesFileExist("/Themes/Region.lua") then
		return "/Themes/Region.lua"
	else
		return THEME:GetPathB("","_none")
	end
end

function GetSongName(item)
	if item:GetDisplayFullTitle() == "OurMemories" then
		return "#OurMemories"
	else
		return item:GetDisplayFullTitle()
	end
end

function GetArtistName(item)
	if item:GetDisplayArtist() == "Unknown artist" then 
		return ""
	elseif item:GetDisplayFullTitle() == "The legend of MAX" or item:GetDisplayFullTitle() == "The legend of MAX(X-Special)" then
		return "ZZ"
	else
		return item:GetDisplayArtist()
	end
end

--Conditionals

function ComboUnderField()
	if ReadPrefFromFile("OptionRowComboUnderField") ~= nil then
		if GetUserPref("OptionRowComboUnderField") == 'false' then
			return false
		else
			return true
		end
	else
		return true
	end
end

-- ガイドラインの共通設定(SYSTEM SETTING の行は撤去済み。ゲストのプレイ前オプションが書く)。
-- 戻り値は "Off" / "Center" / "Border"。旧形式の 'true' / 'false' / "On" / "Off" も読む
-- (旧 ON = 今の CENTER)。無ければ CENTER(ゲストの既定 = 従来の ON)。
function GuideLineCommonMode()
	if ReadPrefFromFile("OptionRowGuideLines") == nil then return "Center" end
	local raw = string.lower(tostring(GetUserPref("OptionRowGuideLines")))
	if raw == "false" or raw == "off" then return "Off" end
	if raw == "border" then return "Border" end
	return "Center"
end

-- 旧来の真偽値の口(ON = OFF 以外)。
-- 2026-10-01: 以前は 'false' だけを OFF としていたため、プレイ前オプションが書く "Off" が ON に読まれていた。
function GuideLines()
	return GuideLineCommonMode() ~= "Off"
end

function UseStaticBackground()
	if ReadPrefFromFile("OptionRowGameplayBackground") ~= nil then
		if GetUserPref("OptionRowGameplayBackground")=='DanceStages' then
			return false
		else
			return true
		end
	else
		return true
	end
end

local function GetFastSlowForPlayer(pn)
	local pData = LoadDDRProfileData(pn)
	local val = pData and pData.Option and pData.Option.FastSlow
	if val ~= nil then
		return val == true
	end
	if ReadPrefFromFile("OptionRowFastSlow") ~= nil then
		return GetUserPref("OptionRowFastSlow") ~= 'Off'
	end
	return true
end

-- プレイヤー指定時は本人の設定だけを使う。引数なしは従来の共通判定との互換用。
function ShowFastSlow(pn)
	if pn ~= nil then
		return GetFastSlowForPlayer(pn)
	end
	for pn in ivalues(GAMESTATE:GetHumanPlayers()) do
		if GetFastSlowForPlayer(pn) then
			return true
		end
	end
	return false
end

function SpeedDisplay()
	if ReadPrefFromFile("OptionRowSpeedDisplay") ~= nil then
		if GetUserPref("OptionRowSpeedDisplay")=='On' then
			return true
		else
			return false
		end
	else
		return false
	end
end

function ShowCutIns()
	if GetUserPref("OptionRowCutIns")=='On' then
		return true
	else
		return false
	end
end

local grooveRadarMode
function GrooveRadarMode()
 if grooveRadarMode == nil then
  local value = GetUserPref("OptionRowGrooveRadar")
  grooveRadarMode = (value == "Off" or value == "Engine") and "Engine"
   or (value == "Legacy" and "Legacy" or "Wiki")
 end
 return grooveRadarMode
end

function SetGrooveRadarMode(value)
 if value ~= "Wiki" and value ~= "Legacy" and value ~= "Engine" then return false end
 if WritePrefToFile("OptionRowGrooveRadar", value) == false then return false end
 grooveRadarMode = value
 return true
end

function OfficialGrooveRadar()
 return GrooveRadarMode() ~= "Engine"
end

function IsEXScore()
	if GetUserPref("OptionRowEXScore") == 'On' then
		if GAMESTATE:IsDemonstration() then
			return false
		else
			return true
		end
	else
		return false
	end
end

function IsGoldenLeague()
	if (GoldenLeague() == "Bronze" or GoldenLeague() == "Silver" or GoldenLeague() == "Gold") and GetCurrentModel() == "Gold" then
		return true
	else
		return false
	end
end

function ShowBPMDisplay()
	if GetUserPref("OptionRowBPM")=='BPM' then
		if GAMESTATE:IsDemonstration() then
			return false
		else
			return true
		end
	else
		return false
	end
end

--Conditionals

--Screens

function IsTitleMenu()
	local curScreen = Var "LoadingScreen"
	return curScreen == "ScreenTitleMenu"
end

function IsTitleJoin()
	local curScreen = Var "LoadingScreen"
	return curScreen == "ScreenTitleJoin"
end

function IsHowToPlay()
	local curScreen = Var "LoadingScreen"
	return curScreen == "ScreenHowToPlay"
end

function IsLogo()
	local curScreen = Var "LoadingScreen"
	return curScreen == "ScreenLogo"
end

-- コンパクトなメニュー用レイアウトを使う画面か。
-- 用途は BGAnimations/ScreenOptionsServiceChild underlay/default.lua の
-- パネル寸法の出し分けだけ(呼び出し元はそこの 2 箇所のみ)。
-- 行数の少ないメニュー画面は小さいパネル(500x400)、
-- 設定項目が並ぶ画面は大きいパネル(720x430)になる。
function IsOptionService()
	local curScreen = Var "LoadingScreen"
	return curScreen == "ScreenOptionsService" or (curScreen and curScreen:match("^ScreenOperator")~=nil)
	    or curScreen == "ScreenGameSettingMenu"
end

function IsOptionManageProfiles()
	local curScreen = Var "LoadingScreen"
	return curScreen == "ScreenOptionsManageProfiles"
end

function IsCustomOptions()
	local curScreen = Var "LoadingScreen"
	return curScreen == "ScreenCustomOptions"
end

--Screens

--OutFox Fixes

function IsReverse(pn)
	return GAMESTATE:GetPlayerState(pn):GetPlayerOptions('ModsLevel_Current'):Reverse() == 1
end

--OutFox Fixes

--Theme Stuff

-- Attract artwork always follows the machine language, without changing
-- the language saved for an individual game session.
function SystemLanguage()
    local lang=tostring(THEME:GetCurLanguage() or "en"):lower():sub(1,2)
    return lang=="ja" and "jp_" or lang=="ko" and "kor_" or "en_"
end

function Language()
	if GetUserPref("OptionRowLanguage")=='jp' then
		return "jp_"
	elseif GetUserPref("OptionRowLanguage")=='en' then
		return "en_"
	elseif GetUserPref("OptionRowLanguage")=='kor' then
		return "kor_"
	else
		return "en_"
	end
end

function GetCurrentLanguage()
	if Language() == "jp_" then
		return "Japanese"
	elseif Language() == "en_" then
		return "English"
	elseif Language() == "kor_" then
		return "Korean"
	else
		return "English"
	end
end

function Model()
	if ReadPrefFromFile("OptionRowModel") ~= nil then
		if GetUserPref("OptionRowModel")=='Gold' then
			return "gold_"
		elseif GetUserPref("OptionRowModel")=='White' then
			return "blue_"
		else
			return "gold_"
		end
	else
		return "gold_"
	end
end

function GetCurrentModel()
	if Model() == "gold_" then
		return "Gold"
	elseif Model() == "blue_" then
		return "Blue"
	else
		return "Gold"
	end
end

function League()
	if ReadPrefFromFile("OptionRowGoldenLeague") ~= nil then
		if GetUserPref("OptionRowGoldenLeague")=='Bronze' then
			return "brn_" 
		elseif GetUserPref("OptionRowGoldenLeague")=='Silver' then
			return "slv_"
		elseif GetUserPref("OptionRowGoldenLeague")=='Gold' then
			return "gld_"
		end
	end
end

function GoldenLeague()
	if League() == "brn_" then
		return "Bronze"
	elseif League() == "slv_" then
		return "Silver"
	elseif League() == "gld_" then
		return "Gold"
	end
end


--Theme Stuff

--Player Options

-- ARROW TYPE(ArrowType)・DanceStage(SelectStage)・Characters の項目を削除した。
-- 元々の6分岐は、OptionRowGameplayBackground(Background/DanceStages/SNCharacters)に
-- 応じた SelectStage / Characters の出し分けと、NTOption による ArrowType の
-- 有無だけが違いだったため、3項目を除いた結果すべて同一内容となり分岐が不要になった。
-- なお、この関数はオプション画面の「項目リスト」を決めるだけであり、
-- DanceStages/SNCharacters の背景表示機能そのものは別処理のため従来通り動作する。
function OptionNumber()
	-- DAN_MODE : 段位は Cut / Freeze / Jump を固定するため、
	-- 選択肢が 1 つだけの専用行(metrics.ini [ScreenOptionsMaster] の *Dan)に差し替える。
	-- CONSTANT : 有効なら APPEARANCE の直下に「CONSTANT」(Constant)と「矢印の表示時間」(ConstantMs)を挟む。
	-- 行数は画面生成時に固定される(選択に応じて増減できない)ので、ここで決めた一覧が
	-- そのまま行数になる。ScreenPlayerOptions underlay/options.lua の rownames は
	-- この戻り値から作るようにしたので、行を足すときはここだけ直せばよい。
	--
	-- IMPORTANT: **ゲージ行(キー名 Risky / 行名 Gauge)は必ず最後にすること。**
	-- フレア選択時のアシスト強制は「エクスポート順の最後」であることを利用して
	-- ゲージ行の SaveSelections で 3 行ぶんを組み立て直している(→ docs/dan-options.md)。
	-- ここを動かすと黙って壊れる。
	-- OPTION SET(SYSTEM SETTING。A3 / GRANDPRIX / ALL)で 3 通りに変わる。
	--   A3        … 本家 A3 に準拠
	--   GRANDPRIX … + CONSTANT(APPEARANCE の直下に 2 行)
	--   ALL       … + 本家では e-AMUSEMENT サイトでの事前設定が要る項目
	--                (矢印オブジェ / スクリーンフィルター / ガイドライン)
	-- 定義は Scripts/03 OptionRow.lua の OptionSetPref / IsConstantOptionEnabled /
	-- IsFullOptionEnabled。
	local constant = IsConstantOptionEnabled() and ",Constant,ConstantMs" or ""
	-- IMPORTANT: フル項目は **Jump の後・Visual の前**に入れる。
	-- ゲージ行(Risky)を末尾から動かしてはいけないため(下の IMPORTANT を参照)。
	local full = ""
	if IsFullOptionEnabled() then
		full = ",ArrowTypePlay,ScreenFilterPlay,GuideLinesPlay"
		-- キャラクターは背景が DanceStages のときだけ意味を持つ
		-- (ScreenPlayerOptions underlay/options.lua の "Characters" の描画分岐も
		--  DanceStages を見ており、それ以外だと値が空で描かれる)。
		if GetUserPref("OptionRowGameplayBackground") == "DanceStages" then
			-- B-8 : ダンスステージの選択(プレビュー画像付き)。**ALL のときだけ**。
			-- IMPORTANT: **本家 A3 のプレイ前オプションにこの項目は無い。**
			-- ALL は「本家準拠を度外視した全部入り」という位置付けなので出す(2026-09-14 ユーザー判断)。
			-- 行名は "DanceStage"(metrics のキーは SelectStage)。値の描画と
			-- プレビューは ScreenPlayerOptions underlay/options.lua。
			full = full .. ",SelectStage,CharacterPlay"
		end
	end
	if type(IsDanCourse) == "function" and IsDanCourse() then
		-- Keep chart restrictions, but allow the same visual/background rows in ALL.
		return "Speed,Accel,Appearance" .. constant .. ",TurnDan,Hide,Scroll,NoteSkins,CutDan,FreezeDan,JumpDan" .. full .. ",Visual,Risky"
	end
	return "Speed,Accel,Appearance" .. constant .. ",Turn,Hide,Scroll,NoteSkins,Cut,Freeze,Jump" .. full .. ",Visual,Risky"
end

function CharactersOption()
	if GetUserPref("OptionRowGameplayBackground")=='DanceStages' then
		return "lua,SelectCharacter()"
	elseif GetUserPref("OptionRowGameplayBackground")=='SNCharacters' then
		return "lua,OptionRowCharacters()"
	end
end

-- 矢印オブジェの選択肢と、対応するノートスキンの接頭辞。
-- IMPORTANT: 並びは OptionRowArrowObjectProfile() の Choices と一致させること
-- (保存値は 0 始まりのインデックス)。プレビュー表示
-- (BGAnimations/ScreenGameSettingDetail overlay.lua)もこの表を読む。
ARROW_TYPES = {
	{ name = "Normal",  prefix = "SCH-NORMAL-"  },
	{ name = "Classic", prefix = "SCH-CLASSIC-" },
	{ name = "Cyber",   prefix = "SCH-CYBER-"   },
	{ name = "X",       prefix = "SCH-X-"       },
	{ name = "Medium",  prefix = "SCH-MEDIUM-"  },
	{ name = "Small",   prefix = "SCH-SMALL-"   },
	{ name = "Dot",     prefix = "SCH-DOT-"     },
}

-- 保存値(名前または 0 始まりのインデックス)からノートスキンの接頭辞を引く。
function ArrowTypePrefix(v)
	if type(v) == "number" then
		local e = ARROW_TYPES[v + 1]
		return e and e.prefix or ARROW_TYPES[1].prefix
	end
	for _, e in ipairs(ARROW_TYPES) do
		if e.name == v then return e.prefix end
	end
	return ARROW_TYPES[1].prefix
end

-- GUEST : ゲストのプレイ前オプション(セッションの間だけ。→ Scripts/07 Card.lua の GuestOptGet)。
-- ゲストなら true と値。07 Card.lua が読まれていない / ゲストでなければ false。
local function GuestValue(pn, key)
	if type(GuestOptGet) ~= "function" then return false end
	return GuestOptGet(pn, key)
end

function GetNoteSkinType(pn, stored)
	-- DDR SELECTION 1st-5th のオプション制限(→ Scripts/07 DDRSelection.lua)
	if not stored and type(DDRSelectionOptionLock) == "function" and DDRSelectionOptionLock() then return ArrowTypePrefix(1) end
	local isGuest, gv = GuestValue(pn, "ArrowType")
	if isGuest then return ArrowTypePrefix(gv) end
	local pData = LoadDDRProfileData(pn)
	local Type = pData and pData.Option and pData.Option.ArrowType
	if Type == nil then
		Type = ReadPrefFromFile("OptionRowArrowType"..ToEnumShortString(pn));
	end
	return ArrowTypePrefix(Type)
end

-- 矢印の色(プレイ前オプションの NoteSkins 行 = OptionRowArrowColor。NTOption が On のとき)。
-- 2026-10-04: プロファイルごとに分けた(ユーザー指定)。値は "Rainbow" / "Note" / "Vivid" / "Flat" / "SMNote"。
--   1. ゲスト … セッションの間だけ(初期値 Rainbow)
--   2. プロファイルの Option.ArrowColor
--   3. 無ければ従来の 1P / 2P 共通の設定(OptionRowArrowColorP1 / P2)= 今までの見た目のまま
-- IMPORTANT: defaultDDRProfileData に ArrowColor を**置かない**(置くと 3 に落ちず、既存プロファイルの色が変わる)。
function ArrowColorReadPref(pn)
	local isGuest, gv = GuestValue(pn, "ArrowColor")
	if isGuest then return gv end
	local pData = LoadDDRProfileData(pn)
	local v = pData and pData.Option and pData.Option.ArrowColor
	if type(v) == "string" and v ~= "" then return v end
	return ReadPrefFromFile("OptionRowArrowColor"..ToEnumShortString(pn))
end

function GetArrowColor(pn, stored)
	-- DDR SELECTION 1st-5th のオプション制限(→ Scripts/07 DDRSelection.lua)
	if not stored and type(DDRSelectionOptionLock) == "function" and DDRSelectionOptionLock() then return "FLAT" end
	local Color = ArrowColorReadPref(pn)
		if Color == "Rainbow" 			then return "RAINBOW"
	elseif Color == "Note" 				then return "NOTE"
	elseif Color == "Vivid" 			then return "VIVID"
	elseif Color == "Flat" 				then return "FLAT"
	elseif Color == "SMNote" 			then return "SMNOTE"
	else									 return "RAINBOW"
	end
end

-- Validate availability in the current game before asking the engine to load it.
-- A valid alternative skin is kept, including when NTOption is Off.
function ValidatedNoteSkinName(requested, pn)
	local function Exists(name)
		if type(name) ~= "string" or name == "" then return false end
		if not NOTESKIN or type(NOTESKIN.DoesNoteSkinExist) ~= "function" then return nil end
		local ok, value = pcall(function() return NOTESKIN:DoesNoteSkinExist(name) end)
		if not ok then return nil end
		return value == true
	end
	local exists = Exists(requested)
	if exists == true or (exists == nil and type(requested) == "string" and requested ~= "") then return requested end
	local fallback = "default"
	local ok, value = pcall(function() return THEME:GetMetric("Common", "DefaultNoteSkinName") end)
	if ok and type(value) == "string" and value ~= "" and Exists(value) == true then fallback = value end
	Trace("[NoteSkinCompat] unavailable player=" .. tostring(pn) .. " requested=" .. tostring(requested)
		.. " -> " .. fallback .. " fallbackExists=" .. tostring(Exists(fallback)))
	return fallback
end

function GetPlayerNoteSkin(pn)
	-- Preferred is the next-song setting. The 1st skin is applied separately
	-- to Song/Current; using effective readers here leaks FLAT into Preferred.
	local wanted = GetNoteSkinType(pn, true)..GetArrowColor(pn, true)
	GAMESTATE:GetPlayerState(pn):GetPlayerOptions('ModsLevel_Preferred'):NoteSkin(ValidatedNoteSkinName(wanted, pn))
end

function ValidatePlayerNoteSkin(pn, where)
	local mode = GetUserPref("NTOption")
	if mode == "On" then GetPlayerNoteSkin(pn) end
	local ps = GAMESTATE:GetPlayerState(pn)
	local values = {}
	for _, level in ipairs({"ModsLevel_Preferred", "ModsLevel_Stage", "ModsLevel_Song", "ModsLevel_Current"}) do
		local po = ps:GetPlayerOptions(level)
		local name = po:NoteSkin()
		-- Empty inherited layers must remain inherited; only concrete names are checked.
		if type(name) == "string" and name ~= "" then
			local valid = ValidatedNoteSkinName(name, pn)
			if valid ~= name then po:NoteSkin(valid); name = valid end
		end
		values[#values+1] = level .. "=" .. tostring(name)
	end
	Trace("[NoteSkinCompat] " .. tostring(where) .. " player=" .. tostring(pn)
		.. " NTOption=" .. tostring(mode) .. " " .. table.concat(values, " "))
end

function NoteSkinOption()
	if GetUserPref("NTOption")=='On' then
		return "lua,OptionRowArrowColor()"
	else
		return "list,NoteSkins"
	end
end

--Player Options

--

function CustomOptions()
	if GetUserPref("OptionRowGameplayBackground")=='DanceStages' then
		return "Theme,Player,Stages"
	else
		return "Theme,Player"
	end
end

function OptionsPlayerStuff()
	if GetUserPref("NTOption")=='On' then
		return "1,2,3,4,5,6,7,8,9,10"
	else
		return "2,3,4,5,6,7,8,9,10"
	end
end

function ClearedToLoad()
	-- コースモードでは GAMESTATE:GetCurrentSong() が nil を返す場面があり、
	-- そのまま呼ぶとエラーで呼び出し元ごと処理が止まってしまう。
	-- 課題曲の取得は GetSong()(コース対応済み)を優先し、両方nilなら既定値を返す。
	local song = GetSong() or GAMESTATE:GetCurrentSong()
	if not song then return "CLEARED" end
	local title = song:GetDisplayFullTitle()
	if title == "Tohoku EVOLVED" or title == "COVID" or title == "Outbreak" then 
		return "PRAY"
	elseif title == "Lesson by DJ" or title == "LET'S CHECK YOUR LEVEL!" or (type(IsLCYLSong) == "function" and IsLCYLSong(song)) then
		return "ENJOY"
	else
		return "CLEARED"
	end
end

GUEST_FILTER_DEFAULT = "Dark"   -- ゲストプレイ時のスクリーンフィルターの初期値
GUEST_SCREEN_FILTER = GUEST_SCREEN_FILTER or {}
function FilterReadPref(pn, stored) 
	-- DDR SELECTION 1st-5th のオプション制限(→ Scripts/07 DDRSelection.lua)
	if not stored and type(DDRSelectionOptionLock) == "function" and DDRSelectionOptionLock() then return "Off" end
	-- ゲストは初期値 GUEST_FILTER_DEFAULT(Dark)。オプション画面で変えたらそのセッションだけ GUEST_SCREEN_FILTER[pn]。
	-- (LoadDDRProfileData はゲストにも既定値 0 = Off を返すので、ここで先に分ける)
	if type(IsGuestPlayer) == "function" and IsGuestPlayer(pn) then
		return (GUEST_SCREEN_FILTER and GUEST_SCREEN_FILTER[pn]) or GUEST_FILTER_DEFAULT
	end
	local pData = LoadDDRProfileData(pn)
	local val = pData and pData.Option and pData.Option.ScreenFilter
	if val ~= nil then
		local names = {[0]="Off",[1]="Dark",[2]="Darker",[3]="Darkest"}
		return names[val] or "Off"
	end
	return ReadPrefFromFile("OptionRowScreenFilter"..ToEnumShortString(pn));
end

-- ガイドライン(エンジンの NoteField ビートバー)の表示。FilterReadPref と同じ優先順位。
--   1. プロファイルの Option.Guidelines(GAME SETTING → PLAYER SETTING)
--   2. 無ければ共通設定 GuideLines()(SYSTEM SETTING / ゲスト用)
-- 消費は BGAnimations/ScreenGameplay decorations/Guideline/default.lua。
-- metrics [NoteField] ShowBeatBars は 1 個の値しか持てないので、プレイヤーごとの
-- 出し分けはそちらで NoteField:set_beat_bars() を呼んで行う。
-- IMPORTANT: 「未設定」を nil で表すため、Scripts/02 DDRProfileData.lua の
-- defaultDDRProfileData に Option.Guidelines を**置いていない**。既定値を置くと
-- DeepMergeTable が必ず 0 を埋めてフォールバックが死ぬ(2026-09-04 に実データで確認)。
-- 2026-10-01: OFF / BORDER / CENTER の 3 択にした。プロファイルの値は
--   0 = OFF / 1 = CENTER(旧 ON。既存のプロファイルはそのまま CENTER になる)/ 2 = BORDER。
GUIDELINE_MODE_OF_VALUE = { [0] = "Off", [1] = "Center", [2] = "Border" }
GUIDELINE_VALUE_OF_MODE = { Off = 0, Center = 1, Border = 2 }

-- "Off" / "Center" / "Border"
function GuidelineModeReadPref(pn)
	-- DDR SELECTION 1st-5th のオプション制限(→ Scripts/07 DDRSelection.lua)
	if type(DDRSelectionOptionLock) == "function" and DDRSelectionOptionLock() then return "Off" end
	local isGuest, gv = GuestValue(pn, "Guidelines")
	if isGuest then return gv or "Center" end
	local pData = LoadDDRProfileData(pn)
	local val = pData and pData.Option and pData.Option.Guidelines
	if val ~= nil then return GUIDELINE_MODE_OF_VALUE[tonumber(val) or 0] or "Off" end
	return GuideLineCommonMode()
end

-- 旧来の真偽値の口(OFF 以外なら true)。
function GuidelineReadPref(pn)
	return GuidelineModeReadPref(pn) ~= "Off"
end

-- metrics.ini [NoteField] ShowBeatBars から呼ばれる。
-- 2026-10-01: **常に false**。線はプレイヤーごとに Guideline/default.lua が出す
--   (CENTER = エンジンの線を NoteField:set_beat_bars(true) で / BORDER = テーマが自前で描く)。
-- exe で確定(NoteField::DrawPrimitives rva 0x3684ca〜): 線を描く条件は
--   「編集中 or set_beat_bars のフラグ(+0x4da)or このメトリック or …」の **OR**。
--   だから set_beat_bars(false) では消せず(2026-09-09 の実機の症状)、
--   メトリックを false にしておけば set_beat_bars(true) でプレイヤー別に出せる。
-- IMPORTANT: ここを true にすると BORDER / OFF の人にもエンジンの線(CENTER)が出る。
function GuidelineMetric()
	return false
end
-- 判定表示優先度(PLAYER SETTING の JudgePriority)。0 = Judge(判定が手前)/ 1 = Arrow(矢印が手前)。
-- 戻り値は「判定をフィールドの下に描くか」= Arrow なら true。
-- 無ければ SYSTEM SETTING 共通の ComboUnderField() に落とす(GuidelineReadPref と同じ作法)。
function JudgePriorityReadPref(pn)
	local pData = LoadDDRProfileData(pn)
	local val = pData and pData.Option and pData.Option.JudgePriority
	if val ~= nil then return tonumber(val) == 1 end
	return ComboUnderField()
end

-- metrics.ini [Player] TapJudgmentsUnderField / HoldJudgmentsUnderField から呼ばれる。
-- IMPORTANT: **このメトリックは値を 1 つしか持てない**(プレイヤー別サフィックスは
-- _fallback にも exe にも無い)。ShowBeatBars と同じ制約だが、あちらと違って
-- **NoteField 側に Lua の setter が無い**(exe に set_judgments_under_field 等の
-- 文字列が 1 つも無いことを 2026-09-09 にバイナリで確認)。よってプレイヤー別にはできない。
-- VERSUS で食い違う場合は **マスタープレイヤーの設定に従う**
-- (コース画面の Lv 表示がマスター基準なのと同じ扱い)。
-- IMPORTANT: コンボは「判定表示」ではないので**ここに乗せない**。
-- ComboUnderField=ComboUnderField() のまま共通設定に従う。
function JudgmentsUnderFieldMetric()
	local ok, val = pcall(function()
		local pn = GAMESTATE:GetMasterPlayerNumber()
		if pn == nil or not GAMESTATE:IsHumanPlayer(pn) then return ComboUnderField() end
		return JudgePriorityReadPref(pn)
	end)
	if not ok then return ComboUnderField() end
	return val and true or false
end
-- CONSTANT の矢印の表示時間(ms)。プロファイルの Option.ConstantMs を読み、
-- 無ければ既定値。範囲外や刻みに合わない値は ConstantMsClamp で丸める。
-- 呼び出し元: OptionRowConstantMs()(オプション行)/ ScreenGameplay の毎フレーム処理。
function ConstantMsReadPref(pn)
	-- 非 GALAXY の Encore Extra は強制(→ Scripts/07 Galaxy.lua の EncoreConstantForced)
	if type(EncoreConstantForced) == "function" and EncoreConstantForced() then
		return ConstantMsClamp(ENCORE_CONSTANT_MS or 1000)
	end
	local isGuest, gv = GuestValue(pn, "ConstantMs")
	if isGuest then return ConstantMsClamp(gv) end
	local pData = LoadDDRProfileData(pn)
	local val = pData and pData.Option and pData.Option.ConstantMs
	return ConstantMsClamp(val)
end

-- CONSTANT の ON/OFF(プロファイルの Option.Constant)。本家 DDR WORLD の「コンスタント」行に相当。
-- 呼び出し元: OptionRowConstant() / Speed-Appearance(初期適用)/ ScreenGameplay decorations/Constant(毎フレーム)。
function ConstantReadPref(pn, stored)
	if type(CSpeedActive)=="function" and CSpeedActive(pn) then return false end
	-- DDR SELECTION 1st-5th のオプション制限(→ Scripts/07 DDRSelection.lua)
	if not stored and type(DDRSelectionOptionLock) == "function" and DDRSelectionOptionLock() then return false end
	-- 非 GALAXY の Encore Extra は強制 ON(→ Scripts/07 Galaxy.lua の EncoreConstantForced)
	if type(EncoreConstantForced) == "function" and EncoreConstantForced() then return true end
	local isGuest, gv = GuestValue(pn, "Constant")
	if isGuest then return gv == true end
	local pData = LoadDDRProfileData(pn)
	return (pData and pData.Option and pData.Option.Constant) == true
end

-- APPEARANCE が CONSTANT と同時に効かない値(HIDDEN / SUDDEN / STEALTH)の間は CONSTANT を使わない
-- (2026-10-28 ユーザー指定。APPEARANCE が優先)。オプション画面では CONSTANT 行と表示時間を
-- OFF の赤ロックで見せ、保存値は触らない(外れたら元の ON / OFF に戻る。アシスト 3 行と同じ作法)。
-- レーンカバー(Hidden+ / Sudden+)は CONSTANT と両立するので含めない。
-- 非 GALAXY の Encore Extra の強制 CONSTANT はこちらより優先(従来どおり Hidden / Stealth を外す)。
CONSTANT_BLOCKING_APPEARANCE = { Hidden = true, Sudden = true, Stealth = true }
function ConstantBlockedByAppearance(pn)
	if type(EncoreConstantForced) == "function" and EncoreConstantForced() then return false end
	local prof = PROFILEMAN:GetProfile(pn)
	if not prof then return false end
	local v = ReadOrCreateAppearancePlusValueForPlayer(prof:GetGUID(), "Visible")
	return CONSTANT_BLOCKING_APPEARANCE[v] == true
end

-- 使用キャラクター。FilterReadPref と同じ優先順位:
--   1. プロファイルの Option.Character(PLAYER SETTING で設定)
--   2. 無ければ共通設定 SelectCharacter<pn>(SYSTEM SETTING = ゲスト用の既定)
-- 値は "Random" またはキャラクターのフォルダ名。
-- プロファイルに入っている名前のフォルダが消えていたら "Random" に倒す
-- (存在しない名前で GAMESTATE:SetCharacter するとハードエラーになるため)。
--
-- 読み出しは必ずここを通すこと。直接 GetUserPref("SelectCharacter"..pn) を
-- 読むとプロファイル設定が効かない。呼び出し元:
--   BGAnimations\ScreenGameplay background\DanceStages\Characters.lua / default.lua
--   Scripts\07 DanceStages.lua の ResolveCharacterName / WhichRead / Character
function CharacterReadPref(pn)
	local pData = LoadDDRProfileData(pn)
	local val = pData and pData.Option and pData.Option.Character
	-- ゲストはセッションの間だけ(初期値 Random。→ Scripts/07 Card.lua)
	local isGuest, gv = GuestValue(pn, "Character")
	if isGuest then val = gv end
	if type(val) == "string" and val ~= "" then
		if val == "Random" or val == "None" then return val end
		if FILEMAN:DoesFileExist("/Characters/" .. val .. "/character.ini") then
			return val
		end
		Trace("[Character] プロファイルのキャラクター '" .. val .. "' が見つからないため Random にします")
		return "Random"
	end
	-- IMPORTANT: キーは "SelectCharacter"..pn(pn は PlayerNumber_P1 そのもの)。
	-- 共通設定側の行がそう保存しているので、短縮名にすると別キーになり読めない。
	return GetUserPref("SelectCharacter" .. pn)
end

function StreamingMode()
	if GetUserPref("OptionRowStreamMode")=='On' then
		return true
	end
end

function StreamingSound(item)
	if GetUserPref("OptionRowStreamMode")=='On' then
		return THEME:GetPathS("","_silent")
	else
		return item
	end 
end

function JudgmentZoom()
	if GetUserPref("OptionRowJudgementAnimation")=='Simple' then
		return 0.34
	else
		return 0.37
	end
end

function JudgmentYP()
	if GetUserPref("OptionRowJudgementAnimation")=='Simple' then
		return 0
	else
		return 2
	end
end

function JudgmentYM()
	if GetUserPref("OptionRowJudgementAnimation")=='Simple' then
		return 0
	else
		return -2
	end
end

function ComboAnim()
	if GetUserPref("OptionRowJudgementAnimation")=='Simple' then
		return 1
	else
		return 1.28
	end
end

-- 起動時(ScreenClear background.lua)に選曲画面のエンジン BGM の redir を書く。
-- IMPORTANT: 2026-09-10 から常に _silent。選曲画面の BGM はテーマ側の ActorSound
-- (BGAnimations/ScreenSelectMusic decorations/SelectBGM/default.lua)が鳴らし、
-- STREAM MODE(旧: ここで _silent に切り替えていた)もそちらが Scripts/07 Galaxy.lua の
-- SelectMusicBGMPath() 経由で見る。理由(エンジンの Lua 音源が使えない / 二重に鳴る)は
-- SelectBGM/default.lua 冒頭。section / sort / random / roulette / course music の redir は
-- すべて "ScreenSelectMusic music" を指しているので、ここだけ書けば全部が無音になる。
function SelectMusicBGM()
	local Music = THEME:GetAbsolutePath("Sounds/ScreenSelectMusic music (loop).redir")
	local file = RageFileUtil.CreateRageFile()
	file:Open(Music,2)
	file:Write("_silent")
	file:Close()
	file:destroy()
end

function BackgroundInit()
	if GetCurrentModel() == "Blue" then
		return THEME:GetPathG("","_doors/init_green")
	else
		return THEME:GetPathG("","_doors/init_purple")
	end
end

function BackgroundEntry()
	if GetCurrentModel() == "Blue" then
		return THEME:GetPathG("","_doors/background_green")
	else
		return THEME:GetPathG("","_doors/background_purple")
	end
end

function BackgroundCleared()
	if GetCurrentModel() == "Blue" then
		return THEME:GetPathG("","_doors/cleared_green")
	else
		return THEME:GetPathG("","_doors/cleared_blue")
	end
end


GoldenLeagueSong = {
	--A20
	["Avenger"] = "league"; 								--1st 
	["New Era"] = "league";									--2nd
	["Give Me"] = "league";									--3rd
	["Ace out"] = "league"; 								--4th
	["The World Ends Now"] = "league";						--5th
	["Rampage Hero"] = "league";							--6th
	["ALPACORE"] = "league";								--7th
	["Starlight in the Snow"] = "league";					--8th
	["Glitch Angel"] = "league";							--9th
	["Golden Arrow"] = "league";							--10th
	["CyberConnect"] = "league";							--11th
	--A20 PLUS
	["DIGITALIZER"] = "league";								--1st
	["Draw the Savage"] = "league";							--2nd
	["MUTEKI BUFFALO"] = "league";							--3rd
	["Going Hypersonic"] = "league";						--4th
	["Lightspeed"] = "league";								--5th
	["Run The Show"] = "league";							--6th
	["Yuni's Nocturnal Days"] = "league";					--7th
	["Good Looking"] = "league";							--8th
	["Step This Way"] = "league";							--9th
	["Come Back To Me"] = "league";							--10th
	["actualization of self (weaponized)"] = "league";		--11th
	["Better Than Me"] = "league";							--12th
	["DDR TAGMIX -LAST DanceR-"] = "league";				--13th
	["THIS IS MY LAST RESORT"] = "league";					--14th
	--A3
	["STAY GOLD"] = "league";								--1st
	["Teleportation"] = "league";							--2nd
	["Environ [De-SYNC] (feat. lythe)"] = "league";			--3rd
	["Let Me Know"] = "league";								--4th
	["Let Me Show You"] = "league";							--5th
	["Go To The Oasis"] = "league";							--6th
	["TAKE ME HIGHER"] = "league";							--7th
	["Lose Your Sense"] = "league";							--8th
	["Sector"] = "league";									--9th
	["Ability"] = "league";									--10th
};

function AttackPerfectFullCombo()
	if GAMESTATE:IsExtraStage2() then
		return "TapNoteScore_W2"
	else
		return "TapNoteScore_W4"
	end
end

function JudgmentTransformCommand( self, params )
	local x = 0
	local y = -76
	if params.bReverse then y = 67 end
	self:x( x )
	self:y( y )
end

function ComboTransformCommand( self, params )
	local x = 0
	local y = 38
	if params.bReverse then y = -23 end
	self:x( x )
	self:y( y )
end

function SongMeterDisplayX(pn)
	if Center1Player() then
		return SCREEN_CENTER_X
	else
		return pn == PLAYER_1 and SCREEN_LEFT+16 or SCREEN_RIGHT-16
	end
end

function SongMeterDisplayY(pn)
	return Center1Player() and SCREEN_TOP+50 or SCREEN_CENTER_Y
end

function SongMeterDisplayCommand(pn)
	if Center1Player() then
		return cmd(draworder,50;zoom,0;y,SCREEN_TOP-24;sleep,1.5;decelerate,0.5;zoom,1;y,SCREEN_TOP+50)
	else
		local xAdd = (pn == PLAYER_1) and -24 or 24
		return cmd(draworder,5;rotationz,-90;zoom,0;addx,xAdd;sleep,1.5;decelerate,0.5;zoom,1;addx,xAdd*-1)
	end
end

function IsPlayingWorkout()
	return GAMESTATE:GetEnv("Workout") == "1"
end
	
function WorkoutResetStageStats()
	STATSMAN:Reset()
end

function WorkoutGetProfileGoalType( pn )
	return PROFILEMAN:GetProfile(pn):GetGoalType()
end

function WorkoutGetStageCalories( pn )
	return STATSMAN:GetCurStageStats():GetPlayerStageStats(pn):GetCaloriesBurned()
end

function WorkoutGetTotalCalories( pn )
	return STATSMAN:GetAccumStageStats():GetPlayerStageStats(pn):GetCaloriesBurned()
end

function WorkoutGetTotalSeconds( pn )
	return STATSMAN:GetAccumStageStats():GetGameplaySeconds()
end

function WorkoutGetGoalCalories( pn )
	return PROFILEMAN:GetProfile(pn):GetGoalCalories()
end

function WorkoutGetGoalSeconds( pn )
	return PROFILEMAN:GetProfile(pn):GetGoalSeconds()
end

function WorkoutGetPercentCompleteCalories( pn )
	return WorkoutGetTotalCalories(pn) / WorkoutGetGoalCalories(pn)
end

function WorkoutGetPercentCompleteSeconds( pn )
	return WorkoutGetTotalSeconds(pn) / WorkoutGetGoalSeconds(pn)
end

local numbered_stages= {
	Stage_1st= true,
	Stage_2nd= true,
	Stage_3rd= true,
	Stage_4th= true,
	Stage_5th= true,
	Stage_6th= true,
	Stage_Next= true,
}

function thified_curstage_index(on_eval)
    if not GAMESTATE:IsCourseMode() and type(DDRStageResultRole)=="function" and type(DDRStageNextRole)=="function" then
        local role
        if on_eval then role=DDRStageResultRole()
        elseif type(DDRStagePlayingRole)=="function" then role=DDRStagePlayingRole() end
        -- Gameplay text initializes while StageInformation is still the top screen.
        -- Its recorded start role is authoritative even before Gameplay is pushed.
        if role then
            if Trace then Trace("[DDRStageDisplay] source=start-record role="..tostring(role).." evaluation="..tostring(on_eval)) end
            return ToEnumShortString(role)
        end
        return ToEnumShortString(DDRStageNextRole(true))
    end
	local cur_stage= GAMESTATE:GetCurrentStage()
	local adjust= 1
	-- hack: ScreenEvaluation shows the current stage, but it needs to show
	-- the last stage instead.  Adjust the amount.
	if on_eval then
		adjust= 0
	end
	if numbered_stages[cur_stage] then
		return FormatNumberAndSuffix(GAMESTATE:GetCurrentStageIndex() + adjust)
	else
		return ToEnumShortString(cur_stage)
	end
end

--Loads the file at path and runs it in the specified environment,
--or an empty one if no environment is provided. Catches any errors that occur.
--Returns false if the called function failed, true and anything else the function returned if it worked
function dofile_safer(path, env)
    env = env or {}
    if not FILEMAN:DoesFileExist(path) then
        --the file doesn't exist
        return false
    end
    local handle = RageFileUtil.CreateRageFile()
    handle:Open(path, 1)
    local code = loadstring(handle:Read(), path)
    handle:Close()
    handle:destroy()
    if not code then
        --an error occurred while compiling the file
        return false
    end
    setfenv(code, env)
    return pcall(code)
end
