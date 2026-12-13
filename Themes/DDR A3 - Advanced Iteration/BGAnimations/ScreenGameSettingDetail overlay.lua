-- PLAYER SETTING の画面まわり。役割は 2 つ。
--   1. フォーカス中の行と選択肢に応じたガイド画像の表示
--   2. プロファイル切替の検知と画面の作り直し
--
-- =============================================================
-- IMPORTANT: 1P/2P の帯が 2 本重なって見える件は**対応できない**。
-- (2026-09-03 に実機ログで確定。同じ調査を繰り返さないこと)
--
-- 二重に見えるのは _fallback がわざとずらして描いているため:
--   [OptionsUnderlineP1] (-4,+10) / [OptionsUnderlineP2] (+4,+12)
--   [OptionsCursorP1]    (-2,-2)  / [OptionsCursorP2]    (+2,+2)
--
-- 潰せない理由:
--   * Lua から片方だけ隠せない。OptionRow は ActorFrame 派生だが、
--     GetChildren() で見えるのは**無名の子が 1 つだけ**で、それは Actor
--     ですらなく(GetX が失敗)、さらに子を持たない。
--   * metrics の [OptionsUnderlineP2] / [OptionsCursorP2] は**全オプション画面で
--     共有**。潰すと VERSUS の ScreenPlayerOptions で P1/P2 が見分けられなくなる。
--   * 行のメトリクスグループの ShowUnderlines / ShowCursors は両プレイヤー分が
--     消えるだけで、二重表示の解消にはならない。
--
-- この画面は OneChoiceForAllPlayers=true で両者が必ず同じ選択肢を指すため、
-- 二重に見えても動作上の支障は無い(実機で確認済み)。見た目は据え置き。
-- =============================================================

-- =============================================================
-- ポップアップ(確認 / 名前 / エリア / ライバル)の効果音。移動 = Profile Move / 決定 = Common start
-- =============================================================
local POPUP_SOUND_ENABLE = true
local POPUP_MOVE_BUTTONS = { MenuLeft=true, Left=true, MenuRight=true, Right=true,
	MenuUp=true, Up=true, MenuDown=true, Down=true, Select=true }
local function PopupSound(b)
	if not POPUP_SOUND_ENABLE then return end
	local name
	if POPUP_MOVE_BUTTONS[b] then name = "Profile Move"
	elseif b == "Start" or b == "Center" then name = "Common start" end
	if not name then return end
	local path = THEME:GetPathS("", name, true)
	if path and path ~= "" then SOUND:PlayOnce(path) end
end

-- パネルを Back(ESC)で閉じるときの効果音(2026-10-04)
local PANEL_EXIT_SOUND = "_Screen cancel"
function PanelExitSound()
	if not POPUP_SOUND_ENABLE then return end
	local path = THEME:GetPathS("", PANEL_EXIT_SOUND, true)
	if path and path ~= "" then SOUND:PlayOnce(path) end
end

-- =============================================================
-- ガイド画像
--
-- IMPORTANT: 矢印オブジェは **NOTESKIN:LoadActorForNoteSkin を使わない**。
-- この画面はスタイル未確定で "No current noteskin set!" になり読めなかった
-- (実機ログで確認)。プレイヤーを 7 番目の引数で渡す形も試したが解決せず。
-- **用意した静止画を出す方式に一本化**した。
--
-- 行を増やすときは IMAGE_ROWS に 1 つ足すだけでよい。
-- =============================================================

local PREVIEW_X = SCREEN_CENTER_X + 235   -- 横位置(全行共通)

-- 選択肢の index(0 始まり)-> ガイド画像のファイル名。
-- IMPORTANT: **拡張子まで書く**。THEME:GetPathG は前方一致なので、拡張子を省くと
-- FILTER の "DARK" が DARKER.png / DARKEST.png にも当たって曖昧一致になり、
-- **起動を止めるダイアログ**になる(同型の事故が stream/danger であった)。
-- optional 形(第 3 引数 true)は「無いとき」の保護で、曖昧一致は防げない。
local FILTER_FILES = { "OFF.png", "DARK.png", "DARKER.png", "DARKEST.png" }
local JUDGE_FILES  = { "JUDGE.png", "ARROW.png" }   -- Choices が {Judge, Arrow} の順
local TIMING_FILES = { "OFF.png", "ON.png" }
local BORDER_FILES = { "OFF.png", "BORDER.png", "CENTER.png" }   -- Choices が {Off, Border, Center} の順

-- row    : OptionRow の Name
-- folder : Graphics/ からのフォルダ
-- file   : 選択肢の index(0 始まり)-> ファイル名。nil を返すと出さない
-- text   : ファイル名の代わりに文字で出したいとき(BPL の NONE など)
-- y/w/h  : 表示位置と最大サイズ
local IMAGE_ROWS = {
	{
		row = "BPL", folder = "BPL",
		y = SCREEN_CENTER_Y, w = 150, h = 60,
		file = function(i)
			local names = BPL_NAMES_CACHE
			local n = names and names[i + 1]
			if n == nil or n == "NONE" then return nil end
			return n
		end,
		text = function(i)
			local names = BPL_NAMES_CACHE
			local n = names and names[i + 1]
			if n == "NONE" then return "NONE" end
			return nil
		end,
	},
	{
		-- 名前の行(ProfileName)でもキャラクターを出す。
		-- ユーザー要望「名前を選択した時点でキャラクタープレビューを表示」。
		-- 選択肢(現在の名前 / 変更)とは関係なく、**プロファイルに保存されている
		-- キャラクター**を出す。CharacterProfile 行と同じ crop / 大きさ。
		row = "ProfileName",
		y = SCREEN_CENTER_Y, w = 139,
		crop = { l = (1 - 0.775) / 2, r = (1 - 0.775) / 2, t = 0.085, b = 1 - 0.775 - 0.085 },
		path = function(i)
			local d = LoadGameSettingProfileData()
			local n = d and d.Option and d.Option.Character
			if type(n) ~= "string" or n == "" or n == "Random" or n == "None" then return nil end
			local path = DDRCharacterMotions.Card(n)
			if not path then return nil end
			local ok, exists = pcall(function() return FILEMAN:DoesFileExist(path) end)
			if ok and exists then return path end
			return nil
		end,
		text = function(i)
			local d = LoadGameSettingProfileData()
			local n = d and d.Option and d.Option.Character
			if n == nil or n == "Random" then return "RANDOM" end
			return nil
		end,
	},
	{
		-- キャラクターの Card.png。テーマの外(/Characters/<名前>/Card.png)なので
		-- folder ではなく path で絶対パスを返す。
		-- IMPORTANT: Card.png は**編集しない**(ファイル自体の加工は支障がある)。
		-- 余白が大きいので **テーマ側で** crop してトリミングする。
		--   CARD_CROP_SCALE = 0.775 … 上下左右とも 77.5% を残す
		--   上下は中央よりやや上を残す(top < bottom)
		-- 横幅は矢印プレビューと同じ 139 を上限にし、縦は比率に任せる。
		row = "CharacterProfile",
		y = SCREEN_CENTER_Y, w = 139,
		crop = { l = (1 - 0.775) / 2, r = (1 - 0.775) / 2, t = 0.085, b = 1 - 0.775 - 0.085 },
		path = function(i)
			local names = CHARACTER_NAMES_CACHE
			local n = names and names[i + 1]
			if n == nil or n == "Random" or n == "None" then return nil end
			local path = DDRCharacterMotions.Card(n)
			if not path then return nil end
			local ok, exists = pcall(function() return FILEMAN:DoesFileExist(path) end)
			if ok and exists then return path end
			return nil
		end,
		text = function(i)
			local names = CHARACTER_NAMES_CACHE
			local n = names and names[i + 1]
			if n == "Random" then return "RANDOM" end
			return nil
		end,
	},
	{
		row = "ArrowObject", folder = "Player Option SampleImages/NoteSkins",
		-- 画像は 232x146。等倍だと選択肢の行に被るので 60% にして、
		-- 位置は BPL と揃える(縦は画面中央)。
		y = SCREEN_CENTER_Y, w = 139, h = 88,
		-- ファイル名は選択肢名の大文字(NORMAL / CLASSIC / ...)。
		-- 対応表は Scripts/04 Other.lua の ARROW_TYPES。
		file = function(i)
			local e = ARROW_TYPES and ARROW_TYPES[i + 1]
			-- IMPORTANT: 拡張子まで付ける。B-8 で同フォルダに <名前>_option.png を足したので、
			-- 拡張子を省いた CLASSIC は CLASSIC.png と CLASSIC_option.png の両方に前方一致して
			-- 曖昧一致で起動が止まる(2026-09-15 実機クラッシュ)。
			return e and (string.upper(e.name) .. ".png") or nil
		end,
	},
	{
		-- フィルター濃度(Scripts/03 OptionRow.lua の OptionRowScreenFilterProfile)。
		-- 画像は 232x145。ArrowObject(232x146)と同じ枠に fit させれば大きさが揃う。
		row = "ScreenFilterDetail", folder = "Player Option SampleImages/FILTER",
		y = SCREEN_CENTER_Y, w = 139, h = 88,
		file = function(i) return FILTER_FILES[i + 1] end,
	},
	{
		-- 判定表示の優先度(OptionRowJudgePriority)。Choices は {Judge, Arrow} なので
		-- index 0 が JUDGE.png。取り違えても矢印画像なので目視で気づきにくい。
		row = "JudgePriority", folder = "Player Option SampleImages/JUDGE",
		y = SCREEN_CENTER_Y, w = 139, h = 88,
		file = function(i) return JUDGE_FILES[i + 1] end,
	},
	{
		-- タイミング判定表示(OptionRowFastSlowProfile。関数名と違い Name は FastSlowDetail)。
		row = "FastSlowDetail", folder = "Player Option SampleImages/TIMING",
		y = SCREEN_CENTER_Y, w = 139, h = 88,
		file = function(i) return TIMING_FILES[i + 1] end,
	},
	{
		-- ガイドライン(OptionRowGuideLineProfile)。OFF / BORDER / CENTER の 3 択(2026-10-01)。
		row = "GuideLinesDetail", folder = "Player Option SampleImages/BORDER",
		y = SCREEN_CENTER_Y, w = 139, h = 88,
		file = function(i) return BORDER_FILES[i + 1] end,
	},
}

-- =============================================================
-- リセットの確認ダイアログ
--
-- IMPORTANT: 「画面を出ようとしたとき」に確認を出すことはできない。
--   * Back はテーマの入力コールバックに**1 件も届かない**
--   * Start は届くが return true でエンジンの処理を止められない
--   (どちらも docs/select-music.md に実機確認済みとして記録がある)
-- そのため **「リセット」を選んだ瞬間**に確認する。
--
-- 行(Scripts/03 OptionRow.lua)は何も消さない。ここで YES を選んだときだけ
-- ResetGameSettingStar() / ResetGameSettingDan() を呼ぶ(fail-closed)。
-- =============================================================
local CONFIRM_W, CONFIRM_H = 430, 150   -- パネルの大きさ
local CONFIRM_ROWS = {
	ClearStar      = "獲得したスターは初期化されます",
	ClearDanSingle = "獲得した SINGLE の段位は初期化されます",
	ClearDanDouble = "獲得した DOUBLE の段位は初期化されます",
	FlareRecord    = "これまでのフレアクリア記録はすべて消去されます",
	LeagueReset    = "GOLDEN LEAGUE のポイントとクラスは初期化されます",
}
local CONFIRM_RESET = {
	ClearStar      = function() return ResetGameSettingStar()       end,
	ClearDanSingle = function() return ResetGameSettingDanSingle()  end,
	ClearDanDouble = function() return ResetGameSettingDanDouble()  end,
	FlareRecord    = function() return ResetGameSettingFlareClears() end,
	LeagueReset    = function() return ResetGameSettingLeague()       end,
}
-- ダイアログを出す選択肢の index(0 始まり)。行ごとに違うので表で持つ。
-- IMPORTANT: **どの行でも「リセット」は末尾の選択肢**でなければならない。
-- 途中に置くと通り抜けられなくなる(→ docs/shortcut.md)。
local CONFIRM_AT = {
	ClearStar      = 1,   -- { 現在 N 個, リセット }
	ClearDanSingle = 1,
	ClearDanDouble = 1,
	FlareRecord    = 2,   -- { On, Off, リセット }
	LeagueReset    = 1,   -- { 現在 SILVER / 214,300, リセット }
}

-- 名前の変更パネルを開く選択肢。{ 現在の名前, 変更 } の 2 番目。
local NAME_ROW    = "ProfileName"
local NAME_ROW_AT = 1

-- 所属エリアの選択パネルを開く選択肢。{ 現在のエリア, 変更 } の 2 番目。
local AREA_ROW    = "Area"
local AREA_ROW_AT = 1

local POLL_SECONDS = 0.20   -- プロファイル切替の監視間隔
local SCREEN_NAME  = "ScreenGameSettingDetail"

-- IMPORTANT: GetAllBPLNames() は毎回フォルダを列挙し、しかも Trace を出す。
-- 選択肢を変えるたびに呼ぶとログが膨らむので 1 回だけ取って使い回す。
BPL_NAMES_CACHE = GetAllBPLNames()
CHARACTER_NAMES_CACHE = (type(GetAllCharacterNames) == "function") and GetAllCharacterNames() or {}

-- 画面を作ったときの編集対象。これと違う値が安定したら作り直す。
local builtWith = GetGameSettingProfileID()
local pending   = nil

-- 行名から定義を引く
local function RowDef(name)
	for _, d in ipairs(IMAGE_ROWS) do
		if d.row == name then return d end
	end
	return nil
end

-- アクター参照はこの関数の中に閉じる
-- (ファイル外側の local に置くと定義の使い回しで混ざる)。
local function PreviewFrame()
	local sprite, label
	local lastKey = nil   -- 直前に出したもの。同じなら触らない

	local function Hide()
		if sprite then sprite:visible(false) end
		if label  then label:visible(false) end
	end

	local function Show(def, choice)
		local t = def.text and def.text(choice) or nil
		if t then
			if sprite then sprite:visible(false) end
			if label then label:xy(PREVIEW_X, def.y):settext(t):visible(true) end
			return
		end

	local path = nil
		if def.path then
			path = def.path(choice)
		else
			local name = def.file and def.file(choice) or nil
			if not name then Hide() return end
			-- IMPORTANT: optional 形(第 3 引数 true)で引く。
			-- 存在しない名前を非 optional で引くと**起動を止めるダイアログ**になる。
			local ok, p = pcall(function()
				return THEME:GetPathG("", def.folder .. "/" .. name, true)
			end)
			if ok then path = p end
		end
		if path == nil or path == "" then Hide() return end

		if label then label:visible(false) end
		if not sprite then return end

		-- IMPORTANT: スプライトは全行で共用。前の行の crop / zoom が残らないよう毎回戻す。
		sprite:visible(true):Load(path)
			:cropleft(0):cropright(0):croptop(0):cropbottom(0):zoom(1)

		if def.crop then
			-- crop は描画する矩形そのものを削る(テクスチャをずらすのではない)ので、
			-- 削ったぶん実寸が小さくなる。残る幅が def.w になるよう zoom を決める。
			local c = def.crop
			local texW, texH = 825, 925
			pcall(function() texW, texH = sprite:GetWidth(), sprite:GetHeight() end)
			local visW = texW * (1 - c.l - c.r)
			local z = def.w / visW
			-- 上下を非対称に削ると、残った帯の中心がアクター原点からずれる。
			-- (t < b なら上寄りに残る = 帯の中心は原点より上)。中心が def.y に来るよう補正。
			local shift = (c.t - c.b) / 2 * texH * z
			sprite:cropleft(c.l):cropright(c.r):croptop(c.t):cropbottom(c.b)
				:zoom(z):xy(PREVIEW_X, def.y - shift)
		else
			-- IMPORTANT: scaletofit は**位置も設定する**。親座標での矩形を渡すこと。
			-- 中心基準の相対矩形を渡すと (0,0) = 画面左上へ飛ぶ(実機で確認)。
			sprite:scaletofit(PREVIEW_X - def.w/2, def.y - def.h/2,
			                  PREVIEW_X + def.w/2, def.y + def.h/2)
		end
	end

	-- フォーカス中の行と選択肢から出すものを決める。毎フレーム呼ばれる。
	local function Update()
		local screen = SCREENMAN:GetTopScreen()
		if not screen then return end
		local pn = GAMESTATE:GetMasterPlayerNumber()

		local ok, idx = pcall(function() return screen:GetCurrentRowIndex(pn) end)
		if not ok or idx == nil then return end
		local ok2, row = pcall(function() return screen:GetOptionRow(idx) end)
		if not ok2 or row == nil then return end
		local ok3, name = pcall(function() return row:GetName() end)
		if not ok3 then return end
		local ok4, choice = pcall(function() return row:GetChoiceInRowWithFocus(pn) end)
		if not ok4 or choice == nil then return end

		local key = tostring(name) .. ":" .. tostring(choice)
		if key == lastKey then return end
		lastKey = key

		local def = RowDef(name)
		if def then Show(def, choice) else Hide() end
	end

	return Def.ActorFrame{
		InitCommand = function(s)
			lastKey = nil
			s:SetUpdateFunction(function() Update() end)
		end,
		Def.Sprite{
			InitCommand = function(s) sprite = s; s:visible(false) end,
		},
		Def.BitmapText{
			Font = "Common Normal",
			InitCommand = function(s) label = s; s:zoom(0.6):visible(false) end,
		},
	}
end

-- 確認ダイアログ。表示中は入力をテーマ側へ回して自前で処理する。
local function ConfirmFrame()
	local panel, msg, yes, no
	local active   = false
	local rowName  = nil   -- どの行から開いたか
	local answer   = false -- true = YES にカーソル
	local added    = false -- AddInputCallback 済みか
	local rebuild  = false -- 次フレームで画面を作り直す

	local function Paint()
		if yes then yes:diffuse(answer and color("1,1,0,1") or color("0.5,0.5,0.5,1")) end
		if no  then no:diffuse(answer and color("0.5,0.5,0.5,1") or color("1,1,0,1")) end
	end

	local function SetVisible(v)
		for _, a in pairs({ panel, msg, yes, no }) do a:visible(v) end
	end

	local function Redirect(on)
		for _, pn in ipairs(GAMESTATE:GetHumanPlayers()) do
			pcall(function() SCREENMAN:set_input_redirected(pn, on) end)
		end
	end

	local function Close()
		active = false
		SetVisible(false)
		Redirect(false)
	end

	local function Decide()
		local name = rowName
		local go   = answer
		Close()
		if go and name and CONFIRM_RESET[name] then
			local ok = pcall(CONFIRM_RESET[name])
			if not ok then Trace("[GameSetting] リセットに失敗しました: " .. tostring(name)) end
		end
		-- IMPORTANT: YES / NO のどちらでも**画面を作り直す**。
		-- NO のとき SetChoiceInRowWithFocus() でフォーカスだけ戻しても、
		-- **アンダーラインは「選択値」を指しているので リセット 側に残る**
		-- (実機で確認)。選択値を設定する API は Lua に公開されていないため、
		-- 作り直して LoadSelections から引き直すのが確実。
		--
		-- IMPORTANT: **ここで SetNewScreen を呼んではいけない。**
		-- Decide() は入力コールバックの中 = エンジンが入力を配っている最中に
		-- 走るため、その場で画面を壊すと操作不能になる(実機で確認)。
		-- フラグだけ立てて、次フレームの更新関数から作り直す。
		rebuild = true
	end

	local function Open(name)
		rowName = name
		answer  = false          -- 既定は NO。危ない方を初期選択にしない
		active  = true
		local G = (type(GSText) == "function") and GSText or function(k, f) return f end
		if msg then msg:settext(G("Confirm" .. tostring(name), CONFIRM_ROWS[name] or G("ConfirmDefault", "初期化されます")) .. "\n" .. G("ConfirmAsk", "よろしいですか?")) end
		Paint()
		SetVisible(true)
		Redirect(true)
	end

	local function OnInput(event)
		if not active then return false end
		if event.type ~= "InputEventType_FirstPress" then return true end
		local b = event.GameButton
		PopupSound(b)
		if b == "MenuLeft" or b == "Left" or b == "MenuRight" or b == "Right" then
			answer = not answer
			Paint()
		elseif b == "Start" or b == "Center" then
			Decide()
		elseif b == "Back" then
			answer = false
			PanelExitSound()
			Decide()
		end
		return true
	end

	-- 行と選択肢を見て、「リセット」が選ばれた瞬間に開く。
	local function Watch()
		if rebuild then
			rebuild = false
			Redirect(false)   -- 念のためもう一度戻してから
			SCREENMAN:SetNewScreen(SCREEN_NAME)
			return
		end
		if active then return end
		local screen = SCREENMAN:GetTopScreen()
		if not screen then return end
		if not added then
			if pcall(function() screen:AddInputCallback(OnInput) end) then added = true end
		end
		local pn = GAMESTATE:GetMasterPlayerNumber()
		local ok, idx = pcall(function() return screen:GetCurrentRowIndex(pn) end)
		if not ok or idx == nil then return end
		local ok2, row = pcall(function() return screen:GetOptionRow(idx) end)
		if not ok2 or row == nil then return end
		local ok3, name = pcall(function() return row:GetName() end)
		if not ok3 or CONFIRM_ROWS[name] == nil then return end
		local ok4, choice = pcall(function() return row:GetChoiceInRowWithFocus(pn) end)
		if not ok4 then return end
		if choice == CONFIRM_AT[name] then Open(name) end
	end

	return Def.ActorFrame{
		InitCommand = function(s)
			s:draworder(200)
			active, added, rebuild = false, false, false
			-- IMPORTANT: 保険。前の画面でリダイレクトが残っていると
			-- **入力がどこにも届かず操作不能に見える**。入るたびに必ず戻す。
			Redirect(false)
			s:SetUpdateFunction(function() Watch() end)
		end,
		-- 保険。何かの拍子にダイアログを開いたまま画面を抜けても、
		-- 入力リダイレクトを戻さないと以後どの画面も操作できなくなる。
		OffCommand = function(s) Redirect(false) end,
		Def.Quad{
			InitCommand = function(s)
				panel = s
				s:xy(SCREEN_CENTER_X, SCREEN_CENTER_Y):setsize(CONFIRM_W, CONFIRM_H)
					:diffuse(color("0,0,0,0.88")):visible(false)
			end,
		},
		Def.BitmapText{
			Font = "Common Normal",
			InitCommand = function(s)
				msg = s
				s:xy(SCREEN_CENTER_X, SCREEN_CENTER_Y - 30):zoom(0.6)
					:wrapwidthpixels(CONFIRM_W / 0.6 - 40):visible(false)
			end,
		},
		Def.BitmapText{
			Font = "Common Normal", Text = "YES",
			InitCommand = function(s)
				yes = s
				s:xy(SCREEN_CENTER_X - 70, SCREEN_CENTER_Y + 35):zoom(0.7):visible(false)
			end,
		},
		Def.BitmapText{
			Font = "Common Normal", Text = "NO",
			InitCommand = function(s)
				no = s
				s:xy(SCREEN_CENTER_X + 70, SCREEN_CENTER_Y + 35):zoom(0.7):visible(false)
			end,
		},
	}
end

-- =============================================================
-- 名前入力パネル(PLAYER SETTING の「名前」行)
--
-- IMPORTANT: **エンジンの ScreenTextEntry は Lua から使えない。**
-- Docs/Luadoc/Lua.xml の ScreenTextEntry は関数を 1 つも公開しておらず、
-- SM5 系テーマが使う SetTextEntrySettings は OutFox.exe に文字列すら無い
-- (2026-09-06 にバイナリで確認)。そのため自前で作ってある。
--
-- 作法は SHORTCUT SETTING の取り込みダイアログ / リセット確認ダイアログと同じ。
--   * set_input_redirected で入力を占有する
--   * 閉じたら**次フレームの更新関数から**画面を作り直す
--     (入力コールバックの中で SetNewScreen を呼ぶと操作不能になる。実績あり)
--   * InitCommand と OffCommand で必ずリダイレクトを戻す(保険)
-- =============================================================
-- ---- 入力パネルの文字セル(本家の見た目に寄せる。2026-10-04)--------------
-- 1 文字ずつ青緑の枠 + 黄色の太字。カーソルの位置は桃色の背景がゆっくり点滅。
-- 名前 / 体重 / RIVAL の SA CODE の 3 つのパネルで共用。配置(列数・セルの間隔)は各パネルの定数のまま。
local KEY_FONT          = "_arial black 28px"
local KEY_TEXT          = color("#FFE400")
local KEY_BORDER        = color("#2A9AA8")
local KEY_BG            = color("#2A2A2A")   -- 2026-10-04: ダークグレー(旧 #061820)
local KEY_CURSOR        = color("#E83CC8")
local KEY_CURSOR_LOW    = 0.35   -- 点滅の暗い側の濃さ
local KEY_CURSOR_PERIOD = 1.2    -- 点滅の周期(秒)
local KEY_GAP           = 3      -- 隣のセルとの隙間(px)
local KEY_BORDER_W      = 1.5      -- 枠の太さ(px)
local KEY_ZOOM_1        = 0.8    -- 1 文字のセルの文字の大きさ
local KEY_OP_TEXT       = color("#FFFFFF")   -- 操作セル(空白 / 戻る / 決定 / CLEAR …)の文字は白
local KEY_ZOOM_N        = 0.42   -- 操作セル(DEL / OK など)の文字の大きさ

local function KeyCell(label, x, y, cw, ch, register, textColor)
	local w, h = cw - KEY_GAP, ch - KEY_GAP
	local z = (#label > 1) and KEY_ZOOM_N or KEY_ZOOM_1
	return Def.ActorFrame{
		InitCommand = function(s) s:xy(x, y):visible(false); register(s) end,
		Def.Quad{ InitCommand = function(s) s:setsize(w, h):diffuse(KEY_BORDER) end },
		Def.Quad{ InitCommand = function(s) s:setsize(w - KEY_BORDER_W*2, h - KEY_BORDER_W*2):diffuse(KEY_BG) end },
		Def.Quad{
			Name = "Cursor",
			InitCommand = function(s)
				local c = KEY_CURSOR
				s:setsize(w - KEY_BORDER_W*2, h - KEY_BORDER_W*2):diffuse(c)
					:diffuseshift():effectcolor1(c):effectcolor2({ c[1], c[2], c[3], KEY_CURSOR_LOW })
					:effectperiod(KEY_CURSOR_PERIOD):visible(false)
			end,
		},
		Def.BitmapText{
			Font = KEY_FONT, Text = label,
			InitCommand = function(s)
				s:zoom(z):diffuse(textColor or KEY_TEXT):maxwidth((w - 6) / z)   -- 縁取りなし(2026-10-04 ユーザー指定)
			end,
		},
	}
end

local function KeyFocus(a, on)
	local c = a and a:GetChild("Cursor")
	if c then c:visible(on and true or false) end
end

local NAME_MAX     = 8       -- 本家 DDR のダンサーネームと同じ 8 文字
local NAME_COLS    = 10      -- グリッドの列数
local NAME_CELL_W  = 27      -- 2026-10-04: 文字の横幅ぎりぎり(旧 40)
local NAME_CELL_H  = 30
local NAME_PANEL_W = 460
local NAME_PANEL_H = 290
-- 承認済み登録UIと同じ倍率、設定画面の中央配置（1920x1080案の上端233px）。
local NAME_VIEW_Y = (560.25 - 540 - 8) / 2.25
local NAME_VIEW_SECONDS = 99 -- 表示ヘルパー用。PLAYER SETTINGにはタイマーを出さない。

-- 文字の配列(2026-10-04 に本家の DANCER NAME 登録画面に合わせた)。
-- 使える文字も本家どおり: A-Z / 0-9 / ? ! $ & - . / 空白(旧: . - _ も可。_ は廃止)。
--   1 行 10 マス。3 行目の後ろ 4 マスは空き(選べない)。5 行目は ? ! $ & - . 空白 戻る 決定(決定は 2 マス)。
-- 各項目 = { key, 列(0 始まり), 行(0 始まり), 幅(マス数) }。key は 1 文字 / "SPACE" / "DEL" / "OK" / ""(空き)。
local NAME_ROWS = 5
local NAME_LAYOUT = {}
do
	local function line(str, row)
		for i = 1, #str do NAME_LAYOUT[#NAME_LAYOUT+1] = { str:sub(i, i), i - 1, row, 1 } end
	end
	line("ABCDEFGHIJ", 0)
	line("KLMNOPQRST", 1)
	line("UVWXYZ", 2)
	for c = 6, 9 do NAME_LAYOUT[#NAME_LAYOUT+1] = { "", c, 2, 1 } end
	line("0123456789", 3)
	line("?!$&-.", 4)
	NAME_LAYOUT[#NAME_LAYOUT+1] = { "SPACE", 6, 4, 1 }
	NAME_LAYOUT[#NAME_LAYOUT+1] = { "DEL",   7, 4, 1 }
	NAME_LAYOUT[#NAME_LAYOUT+1] = { "OK",    8, 4, 2 }
end
-- 操作セルの表示(日本語は本家の文言。他の言語は英語)
-- 操作セルの表示。Languages の [GameSettingText] Key<key>(ja / en / ko)。無ければ英語。
local KEY_LABEL_FALLBACK = { SPACE = "SPACE", DEL = "BACK", OK = "OK", CLEAR = "CLEAR", WDEL = "DEL" }
local function NameKeyLabel(key)
	local fb = KEY_LABEL_FALLBACK[key] or key
	if type(GSText) == "function" then return GSText("Key" .. key, fb) end
	return fb
end
-- 互換: 旧コードが参照していた一覧(選べる項目の key の並び)
local NAME_CHARS = {}
for _, e in ipairs(NAME_LAYOUT) do if e[1] ~= "" then NAME_CHARS[#NAME_CHARS+1] = e[1] end end

-- 左右: 選べる項目を並び順に 1 つずつ(端で反対側へ)
local function LayoutStep(lay, i, d)
	local n = #lay
	repeat i = ((i - 1 + d) % n) + 1 until lay[i][1] ~= ""
	return i
end
-- 上下: 同じ列を覆う項目へ。空きの行は飛ばす(端で反対側へ)
local function LayoutVert(lay, rows, i, d)
	local col, row = lay[i][2], lay[i][3]
	for _ = 1, rows do
		row = (row + d) % rows
		for j, e in ipairs(lay) do
			if e[3] == row and col >= e[2] and col < e[2] + e[4] and e[1] ~= "" then return j end
		end
	end
	return i
end
local function NameStep(i, d) return LayoutStep(NAME_LAYOUT, i, d) end
local function NameVert(i, d) return LayoutVert(NAME_LAYOUT, NAME_ROWS, i, d) end

local function NameEntryFrame()
	local view = nil
	local active  = false
	local cursor  = 1
	local text    = ""
	local added   = false
	local rebuild = false
	local elapsed = 0
	local function NameSound(element)
		if not POPUP_SOUND_ENABLE then return end
		local path = THEME:GetPathS("", element, true)
		if path and path ~= "" then SOUND:PlayOnce(path) end
	end

	local function Paint()
		if not view then return end
		local key = NAME_LAYOUT[cursor]
		local p = active and {step="name", name=text, row=key[3]+1, col=key[2]+1, t=elapsed} or nil
		view:playcommand("RegPanel", {p=p})
		view:playcommand("RegTick", {p=p})
	end

	local function SetVisible(v)
		if view then view:visible(v) end
	end

	local function Redirect(on)
		for _, pn in ipairs(GAMESTATE:GetHumanPlayers()) do
			pcall(function() SCREENMAN:set_input_redirected(pn, on) end)
		end
	end

	local function Close(save)
		active = false
		SetVisible(false)
		Redirect(false)
		if save then
			if type(SetProfileDisplayName) == "function" then
				pcall(function() SetProfileDisplayName(text) end)
			end
		end
		-- YES / NO どちらでも作り直す。行の選択肢(現在の名前)を引き直すため。
		rebuild = true
	end

	local function Put(ch)
		if #text < NAME_MAX then text = text .. ch; NameSound("DDRRegister name_enter") end
	end

	local function OnInput(event)
		if not active then return false end
		if event.type ~= "InputEventType_FirstPress" then return true end
		local b = event.GameButton
		if POPUP_MOVE_BUTTONS[b] then PopupSound(b) end
		if b == "MenuLeft" or b == "Left" then
			cursor = NameStep(cursor, -1)
		elseif b == "MenuRight" or b == "Right" then
			cursor = NameStep(cursor, 1)
		elseif b == "MenuUp" or b == "Up" then
			cursor = NameVert(cursor, -1)
		elseif b == "MenuDown" or b == "Down" then
			cursor = NameVert(cursor, 1)
		elseif b == "Start" or b == "Center" then
			local ch = NAME_LAYOUT[cursor][1]
			if ch == "OK" then
				if text:gsub("%s+", "") ~= "" then NameSound("Common start"); Close(true) end
			elseif ch == "CANCEL" then
				Close(false)
			elseif ch == "DEL" then
				text = text:sub(1, -2)
				NameSound("DDRRegister name_back")
			elseif ch == "SPACE" then
				Put(" ")
			else
				Put(ch)
			end
		elseif b == "Back" then
			-- 2026-10-04: 保存せずに閉じる(所属エリア / 体重と同じ。1 文字消すのは「戻る」のマス)+ 退出の効果音
			PanelExitSound()
			Close(false)
		end
		Paint()
		return true
	end

	local function Open()
		text   = (type(ProfileDisplayName) == "function") and (ProfileDisplayName() or "") or ""
		if #text > NAME_MAX then text = text:sub(1, NAME_MAX) end
		cursor = 1
		elapsed = 0
		active = true
		Paint()
		SetVisible(true)
		Redirect(true)
	end

	-- 「変更」にフォーカスが乗った瞬間に開く(リセット行と同じ作法)。
	local function Watch()
		if rebuild then
			rebuild = false
			Redirect(false)
			SCREENMAN:SetNewScreen(SCREEN_NAME)
			return
		end
		if active then return end
		local screen = SCREENMAN:GetTopScreen()
		if not screen then return end
		if not added then
			if pcall(function() screen:AddInputCallback(OnInput) end) then added = true end
		end
		local pn = GAMESTATE:GetMasterPlayerNumber()
		local ok, idx = pcall(function() return screen:GetCurrentRowIndex(pn) end)
		if not ok or idx == nil then return end
		local ok2, row = pcall(function() return screen:GetOptionRow(idx) end)
		if not ok2 or row == nil then return end
		local ok3, name = pcall(function() return row:GetName() end)
		if not ok3 or name ~= NAME_ROW then return end
		local ok4, choice = pcall(function() return row:GetChoiceInRowWithFocus(pn) end)
		if not ok4 then return end
		if choice == NAME_ROW_AT then Open() end
	end

	local t = Def.ActorFrame{
		InitCommand = function(s)
			s:draworder(210)
			active, added, rebuild = false, false, false
			Redirect(false)
			s:SetUpdateFunction(function(_, dt)
				Watch()
				if active then elapsed = elapsed + dt; Paint() end
			end)
		end,
		OffCommand = function(s) Redirect(false) end,
		Def.ActorFrame{
			Name = "RenamePanel",
			InitCommand = function(s)
				s:xy(SCREEN_CENTER_X, SCREEN_CENTER_Y + NAME_VIEW_Y)
				view = s:GetChild("NameEntryView")
				SetVisible(false)
			end,
			LoadActor(THEME:GetPathB("", "_DDRRegisterNameView.lua"), {
				lang = THEME:GetCurLanguage(), rename = true,
				timerOn = function() return false end, seconds = NAME_VIEW_SECONDS,
			}) .. {Name = "NameEntryView"},
		},
	}
	return t
end

-- =============================================================
-- 体重の入力パネル。承認済みダイヤル案（案内文字はすべて単色）。
-- 現在の体重は読み出さず000から開始。入力中は3桁を表示し、060は60kgとして保存。
-- 左右で3桁/未設定/決定を選択、上下で数字変更。桁の上での決定も保存する。
local WEIGHT_ROW = "Weight"
local WEIGHT_ROW_AT = 1
local WEIGHT_VIEW_ZOOM = 1 / 2.25
local WEIGHT_PANEL_W, WEIGHT_PANEL_H = 380, 494
local WEIGHT_DIGIT_W, WEIGHT_DIGIT_H = 54, 68
local WEIGHT_DIGIT_X = {-81, -19, 43}
local WEIGHT_DIGIT_Y, WEIGHT_ARROW_DY = -57, 60
local WEIGHT_ARROW_W, WEIGHT_ARROW_H = 20, 14
local WEIGHT_DIGIT_MAX = {2, 9, 9}
local WEIGHT_SUBTITLE_Y = -203
local WEIGHT_LABEL_Y, WEIGHT_UNIT_X = -157, 95
local WEIGHT_RANGE_Y, WEIGHT_ACTION_Y = 50, 101
local WEIGHT_HELP_Y, WEIGHT_CANCEL_Y, WEIGHT_ERROR_Y = 159, 185, 214
local WEIGHT_ACTIONS = {{x=-57.5,w=175},{x=90,w=108}}
local WEIGHT_TEXT_FONT = "_helveticaneuelt w1g 75 bd 24px"

local function WeightEntryFrame()
	local view, errorText
	local digitText, digitFocus, arrows, actionFocus = {}, {}, {}, {}
	local active, added, rebuild = false, false, false
	local cursor, digits = 2, {0, 0, 0}
	local function WText(key, fallback)
		if type(GSText) == "function" then return GSText(key, fallback) end
		return fallback
	end
	local function Value() return digits[1]*100 + digits[2]*10 + digits[3] end
	local function InRange()
		return Value() >= (WEIGHT_KG_MIN or 20) and Value() <= (WEIGHT_KG_MAX or 200)
	end
	local function Paint()
		local valid = InRange()
		for i=1,3 do
			if digitText[i] then
				digitText[i]:settext(tostring(digits[i]))
					:diffuse(not valid and color("#FF4040") or (cursor==i and Color.White or KEY_TEXT))
			end
			if digitFocus[i] then digitFocus[i]:visible(cursor==i) end
			for _,a in ipairs(arrows[i] or {}) do a:visible(cursor==i) end
		end
		for i,a in ipairs(actionFocus) do a:visible(cursor==i+3) end
	end
	local function Redirect(on)
		for _,pn in ipairs(GAMESTATE:GetHumanPlayers()) do
			pcall(function() SCREENMAN:set_input_redirected(pn,on) end)
		end
	end
	local function Close(kg)
		if kg~=nil then
			local ok, saved = pcall(function()
				return type(SetProfileWeightKg)=="function" and SetProfileWeightKg(kg)
			end)
			if not ok or saved~=true then
				if errorText then errorText:settext(WText("WeightDialSaveError","保存できませんでした。もう一度お試しください。")):visible(true) end
				Trace("[WeightDial] save failed")
				return
			end
		end
		active=false
		if view then view:visible(false) end
		Redirect(false)
		digits={0,0,0}
		rebuild=true
		-- Do not log the entered value (same privacy policy as SetProfileWeightKg).
		Trace(kg==nil and "[WeightDial] cancel" or (kg==0 and "[WeightDial] unset" or "[WeightDial] saved"))
	end
	local function OnInput(event)
		if not active then return false end
		if event.type~="InputEventType_FirstPress" and event.type~="InputEventType_Repeat" then return true end
		local b=event.GameButton
		if b==nil or b=="" then b=event.button end
		local repeatPress=event.type=="InputEventType_Repeat"
		local edited=false
		if b=="MenuLeft" or b=="Left" or b=="MenuRight" or b=="Right" then
			if repeatPress then return true end
			cursor=((cursor-1 + ((b=="MenuLeft" or b=="Left") and -1 or 1))%5)+1
			edited=true
			PopupSound(b)
		elseif b=="MenuUp" or b=="Up" or b=="MenuDown" or b=="Down" then
			if cursor<=3 then
				local step=(b=="MenuUp" or b=="Up") and 1 or -1
				digits[cursor]=(digits[cursor]+step)%(WEIGHT_DIGIT_MAX[cursor]+1)
				edited=true
				PopupSound(b)
			end
		elseif b=="Start" or b=="Center" then
			if repeatPress then return true end
			if cursor==4 then PopupSound(b);Close(0)
			elseif InRange() then PopupSound(b);Close(Value())
			else
				if errorText then
					errorText:settext(string.format(WText("WeightDialError","%d～%d kgの範囲で入力してください。"),WEIGHT_KG_MIN or 20,WEIGHT_KG_MAX or 200)):visible(true)
				end
				Trace("[WeightDial] range rejected")
			end
		elseif b=="Back" then
			if repeatPress then return true end
			PanelExitSound();Close(nil)
		end
		if errorText and edited then errorText:visible(false) end
		Paint()
		return true
	end
	local function Open()
		digits,cursor,active={0,0,0},2,true
		if errorText then errorText:visible(false) end
		Paint()
		if view then view:visible(true) end
		Redirect(true)
		Trace("[WeightDial] open")
	end
	local function Watch()
		if rebuild then
			rebuild=false;Redirect(false);SCREENMAN:SetNewScreen(SCREEN_NAME);return
		end
		if active then return end
		local screen=SCREENMAN:GetTopScreen()
		if not screen or screen:GetName()~=SCREEN_NAME then return end
		if not added then
			if pcall(function() screen:AddInputCallback(OnInput) end) then added=true end
		end
		local ok,name,choice=pcall(function()
			local pn=GAMESTATE:GetMasterPlayerNumber()
			local row=screen:GetOptionRow(screen:GetCurrentRowIndex(pn))
			return row:GetName(),row:GetChoiceInRowWithFocus(pn)
		end)
		if ok and name==WEIGHT_ROW and choice==WEIGHT_ROW_AT then Open() end
	end
	local function Label(text,x,y,zoom,left)
		return Def.BitmapText{
			Font=WEIGHT_TEXT_FONT,Text=text,
			InitCommand=function(s)
				s:xy(x,y):zoom(zoom):diffuse(Color.White):shadowlength(0)
					:maxwidth((WEIGHT_PANEL_W-32)/zoom)
				if left then s:halign(0) end
			end,
		}
	end
	local board=Def.ActorFrame{
		Name="WeightDialView",
		InitCommand=function(s)
			view=s;s:xy(SCREEN_CENTER_X,SCREEN_CENTER_Y):zoom(WEIGHT_VIEW_ZOOM):visible(false)
		end,
		Def.Quad{InitCommand=function(s) s:setsize(WEIGHT_PANEL_W,WEIGHT_PANEL_H):diffuse(Color.Black) end},
		Label(WText("WeightDialPrompt","体重を入力してください。"),-174,WEIGHT_SUBTITLE_Y,1,true),
		Label("WEIGHT",0,WEIGHT_LABEL_Y,0.75),
		Label("kg",WEIGHT_UNIT_X,WEIGHT_DIGIT_Y,1),
		Label(string.format("%d～%d kg",WEIGHT_KG_MIN or 20,WEIGHT_KG_MAX or 200),0,WEIGHT_RANGE_Y,14/24),
		Label(WText("WeightDialHelp","◀▶ 桁・ボタンを選択　▲▼ 数値変更"),-145,WEIGHT_HELP_Y,16/24,true),
		Label(WText("WeightDialCancel","■ で決定　ESC で取り消し"),-145,WEIGHT_CANCEL_Y,16/24,true),
		Def.BitmapText{
			Font=WEIGHT_TEXT_FONT,
			InitCommand=function(s) errorText=s;s:y(WEIGHT_ERROR_Y):zoom(14/24):wrapwidthpixels(348/(14/24)):diffuse(color("#FF4040")):visible(false) end,
		},
	}
	for i=1,3 do
		local index=i
		arrows[index]={}
		board[#board+1]=Def.ActorFrame{
			InitCommand=function(s) s:xy(WEIGHT_DIGIT_X[index],WEIGHT_DIGIT_Y) end,
			Def.Quad{InitCommand=function(s) s:setsize(WEIGHT_DIGIT_W,WEIGHT_DIGIT_H):diffuse(KEY_BORDER) end},
			Def.Quad{InitCommand=function(s) s:setsize(WEIGHT_DIGIT_W-4,WEIGHT_DIGIT_H-4):diffuse(KEY_BG) end},
			Def.Quad{InitCommand=function(s) digitFocus[index]=s;s:setsize(WEIGHT_DIGIT_W-4,WEIGHT_DIGIT_H-4):diffuse(KEY_CURSOR):visible(false) end},
			Def.BitmapText{Font=KEY_FONT,Text="0",InitCommand=function(s) digitText[index]=s;s:zoom(48/28):diffuse(KEY_TEXT):shadowlength(0) end},
		}
		for _,direction in ipairs({-1,1}) do
			local sign=direction
			board[#board+1]=Def.ActorMultiVertex{
				InitCommand=function(s)
					arrows[index][#arrows[index]+1]=s
					s:SetDrawState{Mode="DrawMode_Triangles"}
					s:SetVertices({
						{{-WEIGHT_ARROW_W/2,-sign*WEIGHT_ARROW_H/2,0},Color.White},
						{{ WEIGHT_ARROW_W/2,-sign*WEIGHT_ARROW_H/2,0},Color.White},
						{{0,sign*WEIGHT_ARROW_H/2,0},Color.White},
					})
					s:xy(WEIGHT_DIGIT_X[index],WEIGHT_DIGIT_Y+sign*WEIGHT_ARROW_DY):visible(false)
				end,
			}
		end
	end
	for i,a in ipairs(WEIGHT_ACTIONS) do
		local index=i
		local action=a
		local label=i==1 and WText("WeightDialUnset","未設定に戻す") or WText("KeyOK","決定")
		board[#board+1]=Def.ActorFrame{
			InitCommand=function(s) s:xy(action.x,WEIGHT_ACTION_Y) end,
			Def.Quad{InitCommand=function(s) s:setsize(action.w,45):diffuse(KEY_BORDER) end},
			Def.Quad{InitCommand=function(s) s:setsize(action.w-4,41):diffuse(Color.Black) end},
			Def.Quad{InitCommand=function(s) actionFocus[index]=s;s:setsize(action.w-4,41):diffuse(KEY_CURSOR):visible(false) end},
			Def.BitmapText{Font=WEIGHT_TEXT_FONT,Text=label,InitCommand=function(s) s:zoom(19/24):maxwidth((action.w-12)/(19/24)):diffuse(Color.White):shadowlength(0) end},
		}
	end
	return Def.ActorFrame{
		Name="WeightEntry",
		InitCommand=function(s)
			s:draworder(210);active,added,rebuild=false,false,false
			Redirect(false);s:SetUpdateFunction(function() Watch() end)
		end,
		OffCommand=function(s) active=false;Redirect(false) end,
		board,
	}
end


-- =============================================================
-- 所属エリアの選択パネル
--
-- IMPORTANT: **1 行の選択肢として全部並べない。** 項目は 113 個(未設定 +
-- 国・地域 14 + 47 都道府県 + 米国 51)あり、1 次元リストでは目的地まで
-- 最悪 100 回以上の左右操作になる。ここはタブ + 2 次元グリッドで数回に収める。
--
-- 構造(カーソルは row 0 = タブ行 / row 1.. = 項目)
--   タブ行 : 国・地域 / 日本の都道府県 / アメリカの州(左右で移動、乗るだけで切替)
--   項目   : AREA_COLS 列で折り返し
-- 上へ抜けるとタブ行、タブ行から下へ戻ると項目の先頭。方向キー 4 つと Start / Back だけで
-- 完結させるため、タブを「グリッドの 0 行目」として扱っている。
--
-- 表示名はテーマの言語(SYSTEM SETTING の OptionRowLanguage)に追従する。
-- **選べる範囲は言語で絞らない**(日本語表示でも米国の州を選べる)。→ docs/game-setting.md
-- 定義は Scripts/02 ThemePrefs.lua の AREA_GROUPS / AREA_LIST。
-- =============================================================
local AREA_COLS     = 5
-- 2026-10-04: 実際にエリアを表示するフォント(ログイン / ログアウト / SONG INFORMATION と同じ)。
-- この画面は略称にせず正式名称のまま(収まらなければ maxwidth で横に縮む)。
local AREA_FONT      = "_hgpgothice-italic 32px"
local AREA_FONT_ZOOM = 0.42
local AREA_CELL_W   = 116
local AREA_CELL_H   = 20      -- 2026-10-04: 26 -> 20(米国の州 11 行が枠に収まるように)
local AREA_HL_DY     = 3       -- 緑の背景を下へずらす量(このフォントは字が下寄りなので、字の中心に合わせる)
local AREA_PANEL_W  = 610
local AREA_PANEL_H  = 380
local AREA_TAB_W    = 150

local function AreaEntryFrame()
	local areaHL = nil
	local panel, title, hint, tabs, cells = nil, nil, nil, {}, {}
	local active   = false
	local gi       = 1        -- 選択中のグループ(1..#AREA_GROUPS)
	local cur      = 0        -- 0 = タブ行 / 1.. = 項目の index
	local added    = false
	local rebuild  = false

	local function Items() return AREA_LIST[AREA_GROUPS[gi].key] end

	local function Paint()
		for i, a in ipairs(tabs) do
			a:settext(AreaNameOf(AREA_GROUPS[i]))
			a:diffuse((cur == 0 and i == gi) and color("1,1,0,1")
				or (i == gi and color("1,1,1,1") or color("0.55,0.55,0.55,1")))
		end
		local list = Items()
		-- 選択中の項目は緑の背景(本家。2026-10-04)。文字の色とフォントは従来どおり
		if areaHL then
			local a = cells[cur]
			if cur > 0 and list[cur] and a then
				areaHL:visible(true):xy(a:GetX(), a:GetY() + AREA_HL_DY)
			else
				areaHL:visible(false)
			end
		end
		for i, a in ipairs(cells) do
			local e = list[i]
			if e then
				a:visible(true):settext(AreaNameOf(e))
					:diffuse(i == cur and color("1,1,1,1") or color("0.8,0.8,0.8,1"))   -- 選択中は白(緑の背景の上)
			else
				a:visible(false)
			end
		end
	end

	local function SetVisible(v)
		if panel then panel:visible(v) end
		if title then title:visible(v) end
		if hint  then hint:visible(v) end
		for _, a in ipairs(tabs)  do a:visible(v) end
		for _, a in ipairs(cells) do a:visible(v) end
		if areaHL then areaHL:visible(false) end
		if v then Paint() end   -- 空の項目を隠し、緑の背景を選択中の項目に置く
	end

	local function Redirect(on)
		for _, pn in ipairs(GAMESTATE:GetHumanPlayers()) do
			pcall(function() SCREENMAN:set_input_redirected(pn, on) end)
		end
	end

	local function Close(save)
		active = false
		SetVisible(false)
		Redirect(false)
		if save and cur >= 1 then
			local e = Items()[cur]
			if e and type(SetGameSettingArea) == "function" then
				pcall(function() SetGameSettingArea(e.key) end)
			end
		end
		rebuild = true
	end

	-- グループを 1 つ進める。項目の位置は新しいグループの範囲へ収める。
	local function NextGroup()
		gi = gi + 1
		if gi > #AREA_GROUPS then gi = 1 end
		local n = #Items()
		if cur > n then cur = n end
	end

	local function OnInput(event)
		if not active then return false end
		if event.type ~= "InputEventType_FirstPress" then return true end
		local b = event.GameButton
		PopupSound(b)
		local n = #Items()
		-- IMPORTANT: **Select(/)はどこからでもグループを切り替える。**
		-- タブ行は「上へ抜ける」で行けるが、長いグループ(米国 51 件)の末尾からだと
		-- 上を 10 回押すことになる(スタブ検証で判明)。1 押しの経路を必ず用意する。
		if b == "Select" then
			NextGroup()
			Paint()
			return true
		end
		if cur == 0 then
			-- タブ行
			if b == "MenuLeft" or b == "Left" then
				gi = gi - 1; if gi < 1 then gi = #AREA_GROUPS end
			elseif b == "MenuRight" or b == "Right" then
				gi = gi + 1; if gi > #AREA_GROUPS then gi = 1 end
			elseif b == "MenuDown" or b == "Down" or b == "Start" or b == "Center" then
				cur = 1
			elseif b == "MenuUp" or b == "Up" then
				cur = n            -- 上へ行くと末尾へ回る
			elseif b == "Back" then
				PanelExitSound()
				Close(false)
			end
		else
			if b == "MenuLeft" or b == "Left" then
				cur = cur - 1; if cur < 1 then cur = n end
			elseif b == "MenuRight" or b == "Right" then
				cur = cur + 1; if cur > n then cur = 1 end
			elseif b == "MenuUp" or b == "Up" then
				if cur <= AREA_COLS then cur = 0 else cur = cur - AREA_COLS end
			elseif b == "MenuDown" or b == "Down" then
				cur = cur + AREA_COLS
				if cur > n then cur = 0 end
			elseif b == "Start" or b == "Center" then
				Close(true)
			elseif b == "Back" then
				PanelExitSound()
				Close(false)
			end
		end
		Paint()
		return true
	end

	local function Open()
		-- 現在のエリアがあるグループを開き、そこにカーソルを置く
		local key = (type(CurrentAreaKey) == "function") and CurrentAreaKey() or ""
		gi, cur = 1, 1
		for g = 1, #AREA_GROUPS do
			for i, e in ipairs(AREA_LIST[AREA_GROUPS[g].key]) do
				if e.key == key then gi, cur = g, i break end
			end
		end
		active = true
		Paint()
		SetVisible(true)
		Redirect(true)
	end

	local function Watch()
		if rebuild then
			rebuild = false
			Redirect(false)
			SCREENMAN:SetNewScreen(SCREEN_NAME)
			return
		end
		if active then return end
		local screen = SCREENMAN:GetTopScreen()
		if not screen then return end
		if not added then
			if pcall(function() screen:AddInputCallback(OnInput) end) then added = true end
		end
		local pn = GAMESTATE:GetMasterPlayerNumber()
		local ok, idx = pcall(function() return screen:GetCurrentRowIndex(pn) end)
		if not ok or idx == nil then return end
		local ok2, row = pcall(function() return screen:GetOptionRow(idx) end)
		if not ok2 or row == nil then return end
		local ok3, name = pcall(function() return row:GetName() end)
		if not ok3 or name ~= AREA_ROW then return end
		local ok4, choice = pcall(function() return row:GetChoiceInRowWithFocus(pn) end)
		if not ok4 then return end
		if choice == AREA_ROW_AT then Open() end
	end

	local t = Def.ActorFrame{
		InitCommand = function(s)
			s:draworder(210)
			active, added, rebuild = false, false, false
			Redirect(false)
			s:SetUpdateFunction(function() Watch() end)
		end,
		OffCommand = function(s) Redirect(false) end,
		Def.Quad{
			InitCommand = function(s)
				panel = s
				s:xy(SCREEN_CENTER_X, SCREEN_CENTER_Y):setsize(AREA_PANEL_W, AREA_PANEL_H)
					:diffuse(color("0,0,0,0.9")):visible(false)
			end,
		},
		Def.BitmapText{
			Font = "Common Normal", Text = "AREA",
			InitCommand = function(s)
				title = s
				s:xy(SCREEN_CENTER_X, SCREEN_CENTER_Y - AREA_PANEL_H/2 + 18):zoom(0.55):visible(false)
			end,
		},
		Def.BitmapText{
			Font = "Common Normal", Text = "SELECT : GROUP      START : OK      BACK : CANCEL",
			InitCommand = function(s)
				hint = s
				s:xy(SCREEN_CENTER_X, SCREEN_CENTER_Y + AREA_PANEL_H/2 - 14)
					:zoom(0.4):diffuse(color("0.7,0.7,0.7,1")):visible(false)
			end,
		},
	}

	-- タブ行
	local tabY = SCREEN_CENTER_Y - AREA_PANEL_H/2 + 46
	for i = 1, 3 do
		t[#t+1] = Def.BitmapText{
			Font = "Common Normal",   -- 見出しは元のフォント(2026-10-04 ユーザー指定)
			InitCommand = function(s)
				tabs[i] = s
				s:xy(SCREEN_CENTER_X + (i - 2) * AREA_TAB_W, tabY)
					:zoom(0.5):maxwidth(AREA_TAB_W / 0.5 - 12):visible(false)
			end,
		}
	end

	-- 項目セル。いちばん多いグループ(米国 51)ぶん用意して使い回す。
	local maxItems = 0
	for _, g in ipairs(AREA_GROUPS) do
		local n = #AREA_LIST[g.key]
		if n > maxItems then maxItems = n end
	end
	local gridTop = tabY + 30
	-- 選択中の緑の背景(セルより先に足す = 文字の下に描く)
	t[#t+1] = Def.Quad{
		InitCommand = function(s)
			areaHL = s
			s:setsize(AREA_CELL_W - 6, AREA_CELL_H - 2):diffuse(color("#12B83A"))
				:diffusetopedge(color("#58E070")):visible(false)
		end,
	}
	for i = 1, maxItems do
		local col  = (i - 1) % AREA_COLS
		local rowN = math.floor((i - 1) / AREA_COLS)
		t[#t+1] = Def.BitmapText{
			Font = AREA_FONT,
			InitCommand = function(s)
				cells[i] = s
				s:xy(SCREEN_CENTER_X - (AREA_COLS - 1) * AREA_CELL_W / 2 + col * AREA_CELL_W,
				     gridTop + rowN * AREA_CELL_H)
					:zoom(AREA_FONT_ZOOM):maxwidth(AREA_CELL_W / AREA_FONT_ZOOM - 10):visible(false)
			end,
		}
	end
	return t
end

-- =============================================================
-- ライバル(PLAYER SETTING の Rival1〜3)の登録パネル
--
-- 1 つのパネルで完結させる:
--   list モード … NONE / 編集対象以外のローカルプロファイル / 「SA CODE ▶」を上下キーで選ぶ
--   code モード … 「SA CODE ▶」を選んだときだけ。数字専用の入力(名前入力パネルと同じ作り。
--                  DEL / CANCEL / OK の 3 操作セル。OK で保存、CANCEL/Back(空)で list へ戻る)
-- 保存は SetGameSettingRival(slot, value)。行(Scripts/03 OptionRow.lua の OptionRowRival)の
-- 「現在の値」は RivalDisplayText が sa_dancers.lua から名前を引くので、
-- **保存して画面を作り直すだけで登録した名前がその場で確認できる**(別の確認 UI は用意していない)。
-- → docs/skill-attack.md「RIVAL に SA の個人を登録」(2026-09-18)
-- =============================================================
local RIVAL_ROW_AT    = 1      -- { 現在の値, 変更 } の 2 番目(ProfileName/Area と同じ)
local RIVAL_PANEL_W   = 420
local RIVAL_PANEL_H   = 300
local RIVAL_ROW_H     = 21
local RIVAL_LIST_ROWS = 9      -- 一覧の同時表示行数。超える分はカーソル追従でスクロール
local RIVAL_CODE_MAX  = 10     -- DDR-CODE の入力桁数の上限(本家は 8 桁。余裕を見て 10)
local RIVAL_CODE_COLS = 5
local RIVAL_CODE_CELL_W, RIVAL_CODE_CELL_H = 62, 30

-- SA CODE の入力に使うセル。数字 10 + 操作セル 3(NameEntryFrame と同じ作法)。
local RIVAL_CODE_CHARS = { "0","1","2","3","4","5","6","7","8","9","DEL","CANCEL","OK" }

-- 行名 "Rival1".."Rival3" → スロット番号(1..3)。それ以外は nil。
local function RivalSlotFromRowName(name)
	if type(name) ~= "string" then return nil end
	local n = name:match("^Rival([123])$")
	return n and tonumber(n) or nil
end

local function RivalEntryFrame()
	local panel, title, hint, codeValue = nil, nil, nil, nil
	local listCells, codeCells = {}, {}
	local active       = false
	local mode         = "list"   -- "list" | "code"
	local editingSlot  = 1
	local items        = {}       -- list モードの項目。{kind="none"} / {kind="profile", id, name} / {kind="sacode"}
	local cur          = 1        -- list モードのカーソル(items の index、1 始まり)
	local scroll       = 0        -- list モードのスクロール量(先頭に隠れている行数)
	local codeCursor   = 1        -- code モードのカーソル(RIVAL_CODE_CHARS の index)
	local codeText     = ""
	local existingCode = nil      -- 開いた時点で既に登録されていた SA コード(あれば)。code モードの初期値
	local added        = false
	local rebuild      = false

	local function BuildItems()
		items = { { kind = "none" } }
		local selfID = GetGameSettingProfileID()
		for _, e in ipairs(GameSettingProfileList()) do
			if e.id ~= selfID then
				items[#items + 1] = { kind = "profile", id = e.id, name = e.name }
			end
		end
		-- SKILL ATTACK は本体の言語が日本語のときだけ(→ Scripts/07 SkillAttack.lua)
        if type(SkillAttackRivalCandidates)=="function" then
            for _,r in ipairs(SkillAttackRivalCandidates()) do
                items[#items+1]={kind="sa",code=r.code,name=r.name,area=r.area}
            end
        end
	end

	local function ItemText(it)
		if it.kind == "none" then return "NONE" end
		if it.kind == "profile" then return it.name end
        if it.kind == "sa" then return "SA: " .. it.name .. " (" .. it.code .. ")" end
		-- IMPORTANT: 記号は ASCII の ">" にする(未検証のグリフでフォントの取りこぼしを避ける)。
		return "SA CODE >"
	end

	local function PaintList()
		local maxScroll = math.max(0, #items - RIVAL_LIST_ROWS)
		-- カーソルが常に窓の中に入るよう追従させる
		if cur - 1 < scroll then scroll = cur - 1 end
		if cur - 1 >= scroll + RIVAL_LIST_ROWS then scroll = cur - RIVAL_LIST_ROWS end
		if scroll > maxScroll then scroll = maxScroll end
		if scroll < 0 then scroll = 0 end
		for i, a in ipairs(listCells) do
			local it = items[i + scroll]
			if it then
				a:visible(true):settext(ItemText(it))
					:diffuse((i + scroll) == cur and color("1,1,0,1") or color("0.8,0.8,0.8,1"))
			else
				a:visible(false)
			end
		end
	end

	local function PaintCode()
		if codeValue then codeValue:visible(true):settext(codeText ~= "" and codeText or "_") end
		for i, a in ipairs(codeCells) do
			a:visible(true); KeyFocus(a, i == codeCursor)
		end
	end

	local function Paint()
		if title then title:settext("RIVAL " .. tostring(editingSlot) .. (mode == "code" and " : SA CODE" or "")) end
		if hint then
			hint:settext(mode == "list"
				and "UP/DOWN : MOVE   START : SELECT   BACK : CANCEL"
				or  "START : ENTER   BACK : DELETE / CANCEL")
		end
		if mode == "list" then
			for _, a in ipairs(codeCells) do a:visible(false) end
			if codeValue then codeValue:visible(false) end
			PaintList()
		else
			for _, a in ipairs(listCells) do a:visible(false) end
			PaintCode()
		end
	end

	local function SetVisible(v)
		if panel then panel:visible(v) end
		if title then title:visible(v) end
		if hint  then hint:visible(v) end
		if v then
			Paint()
		else
			for _, a in ipairs(listCells) do a:visible(false) end
			for _, a in ipairs(codeCells) do a:visible(false) end
			if codeValue then codeValue:visible(false) end
		end
	end

	local function Redirect(on)
		for _, pn in ipairs(GAMESTATE:GetHumanPlayers()) do
			pcall(function() SCREENMAN:set_input_redirected(pn, on) end)
		end
	end

	-- YES(保存)/ NO(何もしない)のどちらでも、画面を作り直して行の表示を引き直す。
	-- IMPORTANT: ここで SetNewScreen を呼んではいけない(入力コールバックの中で画面を壊すと
	-- 操作不能になる。リセット行・名前入力パネルと同じ理由)。フラグだけ立てて次フレームで作り直す。
	local function Close()
		active = false
		SetVisible(false)
		Redirect(false)
		rebuild = true
	end

	local function SaveAndClose(value)
		if type(SetGameSettingRival) == "function" then
			pcall(function() SetGameSettingRival(editingSlot, value) end)
		end
		Close()
	end

	local function EnterCodeMode()
		mode = "code"
		-- 既に SA コードが登録済みなら、そこから直せるよう桁を復元しておく
		codeText = existingCode or ""
		codeCursor = 1
		Paint()
	end

	local function BackToList()
		mode = "list"
		Paint()
	end

	local function OnInputList(b)
		local n = #items
		if n == 0 then return end
		if b == "MenuUp" or b == "Up" then
			cur = cur - 1; if cur < 1 then cur = n end
		elseif b == "MenuDown" or b == "Down" then
			cur = cur + 1; if cur > n then cur = 1 end
		elseif b == "Start" or b == "Center" then
			local it = items[cur]
			if it then
				if it.kind == "none" then SaveAndClose("")
				elseif it.kind == "profile" then SaveAndClose(it.id)
				elseif it.kind == "sa" then SaveAndClose("SA:" .. it.code) end
			end
		elseif b == "Back" then
			PanelExitSound()
			Close()   -- 保存せず閉じる(何も変えない)
		end
	end

	local function OnInputCode(b)
		local n = #RIVAL_CODE_CHARS
		if b == "MenuLeft" or b == "Left" then
			codeCursor = codeCursor - 1; if codeCursor < 1 then codeCursor = n end
		elseif b == "MenuRight" or b == "Right" then
			codeCursor = codeCursor + 1; if codeCursor > n then codeCursor = 1 end
		elseif b == "MenuUp" or b == "Up" then
			codeCursor = codeCursor - RIVAL_CODE_COLS; if codeCursor < 1 then codeCursor = codeCursor + n end
		elseif b == "MenuDown" or b == "Down" then
			codeCursor = codeCursor + RIVAL_CODE_COLS; if codeCursor > n then codeCursor = codeCursor - n end
		elseif b == "Start" or b == "Center" then
			local ch = RIVAL_CODE_CHARS[codeCursor]
			if ch == "OK" then
				if codeText ~= "" then SaveAndClose("SA:" .. codeText) end
			elseif ch == "CANCEL" then
				BackToList()
			elseif ch == "DEL" then
				codeText = codeText:sub(1, -2)
			else
				if #codeText < RIVAL_CODE_MAX then codeText = codeText .. ch end
			end
		elseif b == "Back" then
			-- 1 桁消す。空なら一覧へ戻る(名前入力パネルと同じ「空なら閉じる」の代わりに、
			-- ここでは 1 段階だけ戻す。パネル全体を閉じたいときは一覧側で Back)。
			if codeText == "" then BackToList() else codeText = codeText:sub(1, -2) end
		end
	end

	local function OnInput(event)
		if not active then return false end
		if event.type ~= "InputEventType_FirstPress" then return true end
		local b = event.GameButton
		PopupSound(b)
		if mode == "list" then OnInputList(b) else OnInputCode(b) end
		Paint()
		return true
	end

	local function Open(slot)
		editingSlot = slot
		BuildItems()
		mode = "list"
		cur = 1
		local v = (type(CurrentRivalValue) == "function") and CurrentRivalValue(slot) or ""
		existingCode = nil
		if v ~= "" then
			local code = v:match("^SA:(%d+)$")
			existingCode = code
			for i, it in ipairs(items) do
				if code and it.kind == "sa" and it.code==code then cur = i break end
				if (not code) and it.kind == "profile" and it.id == v then cur = i break end
			end
		end
		scroll = 0
		active = true
		SetVisible(true)
		Redirect(true)
	end

	-- 「変更」にフォーカスが乗った瞬間に開く(ProfileName/Area と同じ作法)。
	local function Watch()
		if rebuild then
			rebuild = false
			Redirect(false)
			SCREENMAN:SetNewScreen(SCREEN_NAME)
			return
		end
		if active then return end
		local screen = SCREENMAN:GetTopScreen()
		if not screen then return end
		if not added then
			if pcall(function() screen:AddInputCallback(OnInput) end) then added = true end
		end
		local pn = GAMESTATE:GetMasterPlayerNumber()
		local ok, idx = pcall(function() return screen:GetCurrentRowIndex(pn) end)
		if not ok or idx == nil then return end
		local ok2, row = pcall(function() return screen:GetOptionRow(idx) end)
		if not ok2 or row == nil then return end
		local ok3, name = pcall(function() return row:GetName() end)
		if not ok3 then return end
		local slot = RivalSlotFromRowName(name)
		if not slot then return end
		local ok4, choice = pcall(function() return row:GetChoiceInRowWithFocus(pn) end)
		if not ok4 then return end
		if choice == RIVAL_ROW_AT then Open(slot) end
	end

	local t = Def.ActorFrame{
		InitCommand = function(s)
			s:draworder(220)
			active, added, rebuild = false, false, false
			mode = "list"
			Redirect(false)
			s:SetUpdateFunction(function() Watch() end)
		end,
		OffCommand = function(s) Redirect(false) end,
		Def.Quad{
			InitCommand = function(s)
				panel = s
				s:xy(SCREEN_CENTER_X, SCREEN_CENTER_Y):setsize(RIVAL_PANEL_W, RIVAL_PANEL_H)
					:diffuse(color("0,0,0,0.9")):visible(false)
			end,
		},
		Def.BitmapText{
			Font = "Common Normal", Text = "RIVAL",
			InitCommand = function(s)
				title = s
				s:xy(SCREEN_CENTER_X, SCREEN_CENTER_Y - RIVAL_PANEL_H/2 + 18):zoom(0.55):visible(false)
			end,
		},
		Def.BitmapText{
			Font = "Common Normal",
			InitCommand = function(s)
				hint = s
				s:xy(SCREEN_CENTER_X, SCREEN_CENTER_Y + RIVAL_PANEL_H/2 - 14)
					:zoom(0.4):diffuse(color("0.7,0.7,0.7,1")):visible(false)
			end,
		},
		-- code モードの入力値の表示
		Def.BitmapText{
			Font = "Common Normal",
			InitCommand = function(s)
				codeValue = s
				s:xy(SCREEN_CENTER_X, SCREEN_CENTER_Y - RIVAL_PANEL_H/2 + 55):zoom(0.9):visible(false)
			end,
		},
	}

	-- list モードの行(RIVAL_LIST_ROWS 個。使い回して足りなければ隠す)
	local listTop = SCREEN_CENTER_Y - RIVAL_PANEL_H/2 + 60
	for i = 1, RIVAL_LIST_ROWS do
		t[#t+1] = Def.BitmapText{
			Font = "Common Normal",
			InitCommand = function(s)
				listCells[i] = s
				s:xy(SCREEN_CENTER_X, listTop + (i - 1) * RIVAL_ROW_H)
					:zoom(0.5):maxwidth(RIVAL_PANEL_W / 0.5 - 30):visible(false)
			end,
		}
	end

	-- code モードの数字グリッド(NameEntryFrame と同じ作法)
	local codeGridTop = SCREEN_CENTER_Y - RIVAL_PANEL_H/2 + 100
	for i, ch in ipairs(RIVAL_CODE_CHARS) do
		local col = (i - 1) % RIVAL_CODE_COLS
		local rowN = math.floor((i - 1) / RIVAL_CODE_COLS)
		t[#t+1] = KeyCell(ch,
			SCREEN_CENTER_X - (RIVAL_CODE_COLS - 1) * RIVAL_CODE_CELL_W / 2 + col * RIVAL_CODE_CELL_W,
			codeGridTop + rowN * RIVAL_CODE_CELL_H, RIVAL_CODE_CELL_W, RIVAL_CODE_CELL_H,
			function(s) codeCells[i] = s end)
	end

	return t
end

return Def.ActorFrame{
    LoadActor(THEME:GetPathB("","_PaseliCharge.lua")),
	PreviewFrame(),
	ConfirmFrame(),
	LoadActor(THEME:GetPathB("", "_ProfileLoginBinding.lua")),
	NameEntryFrame(),
	WeightEntryFrame(),
	AreaEntryFrame(),
	RivalEntryFrame(),

	-- 1 行目の OptionRowGameSettingProfile() は編集対象を変えるだけで、
	-- 下の行は並び直らない。ScreenOptions は画面を作るときに一度だけ
	-- 全行の値を読むため。ここが変化を見張り、**画面ごと作り直す**。
	-- 選曲画面/コースホイールのプレイスタイル切替と同じ手法。
	--
	-- IMPORTANT: リセットは OnCommand ではなく InitCommand に置く。
	-- BGAnimation の定義は画面訪問ごとに読み直されないことがあり、
	-- OnCommand は複数回発火する。
	InitCommand = function(s)
		builtWith = GetGameSettingProfileID()
		pending   = nil
		s:queuecommand("Watch")
	end,
	WatchCommand = function(s)
		local cur = GetGameSettingProfileID()
		if cur ~= builtWith then
			-- IMPORTANT: 左右を押すたびに ExportOnChange で SaveSelections が走る。
			-- 変わった瞬間に作り直すと連打のたびに再構築されるので、
			-- **同じ値を 2 回続けて観測してから**作り直す。
			if pending == cur then
				Trace(string.format("[GameSetting] プロファイル切替 %s -> %s : 画面を作り直します",
					tostring(builtWith), tostring(cur)))
				SCREENMAN:SetNewScreen(SCREEN_NAME)
				return
			end
			pending = cur
		else
			pending = nil
		end
		s:sleep(POLL_SECONDS):queuecommand("Watch")
	end,
}
