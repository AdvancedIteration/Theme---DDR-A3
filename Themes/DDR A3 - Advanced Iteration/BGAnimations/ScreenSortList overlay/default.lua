-- IMPORTANT: このファイルが評価される時点の GetTopScreen() は
-- **ポップアップを開いた側の画面**(まだ積まれていない)。
-- 選曲画面なら MusicWheel が取れ、コース/段位画面では nil になる。
-- その差でソートの当て方を分ける。
local host     = SCREENMAN:GetTopScreen()
local hostName = (host and host:GetName()) or ""
local timeoutClosing = false
local TIMEOUT_POLL_SECONDS = 0.05
local TIMEOUT_EPS = 0.001

-- CATEGORY : 中身も表示名も、ホイールに並ぶカテゴリと同じものにする。
-- 定義は Scripts/04 DanSelect.lua の CATEGORY_ITEMS(ここで二重管理しない)。
-- コース / 段位認定 は表示条件があるので CanSelectCategory を通す
-- (段位はテーマカラーが Gold のときだけ出る)。
local mw = host and host:GetChild("MusicWheel")   -- コース/段位画面では nil

-- CATEGORY : **いま開いているカテゴリも出す**(2026-09-10。本家で確認したユーザー指定)。
-- 以前(2026-09-05 の A 案)は選曲画面から開いたときだけ隠していたが撤回した。
-- 本家は全部出し、開いているものを選ぶと**現在の状態でそのソートを開き直す**
-- (レベルソート中に難易度を変えてからもう一度レベルソートを選ぶと、
--  変更後の難易度でレベル別に組み直される)。決定時の分岐は下の Start 側。
-- 「縦一列に重なる」不具合は ApplyCategorySort の「組み直されなかったら一覧を
-- 呼ぶ前の順序へ戻す」で塞いであり、さらに**ソートが同じときはそもそも呼ばない**。
local sortorders = {}
local pickupVisible = false
if type(CATEGORY_ITEMS) == "table" then
	for _, name in ipairs(CATEGORY_ITEMS) do
		if type(CanSelectCategory) ~= "function" or CanSelectCategory(name) then
            if name == "CatPickup" then pickupVisible = true else sortorders[#sortorders+1] = name end
        end
	end
end
-- 今いる画面の項目(コース表示中の「コースから選ぶ」)も出す(2026-10-30 ユーザー指摘)。
-- 曲のソートと同じく、誤って開いたときは同じ項目を選んで閉じられるようにする。
-- 選んでも開き直さず閉じるだけ(下の Start)。旧「今いる画面への項目は出さない」は撤回。
local selfItem = nil
for _, name in ipairs({ "Course", "Dan" }) do
	local self_ = (CATEGORY_SCREENS and CATEGORY_SCREENS[name]) == hostName
		or (hostName == "ScreenSelectLevel" and SELECTION_COURSE_ACTIVE == name)
	if self_ then selfItem = name end
	if self_ or type(CanSelectCategory) ~= "function" or CanSelectCategory(name) then
		sortorders[#sortorders+1] = name
	end
end
if pickupVisible then sortorders[#sortorders+1] = "CatPickup" end
local curIndex = 1;

-- ---------------- 枠の位置・大きさ(Legacy 準拠。固定) ----------------
-- IMPORTANT: **項目数に合わせて枠を縮める作りは 2026-09-09 に撤回した**(ユーザー判断)。
-- 本家もポップアップの下側は空いているので、**Legacy と同じ固定レイアウトに戻す**。
-- 値は DDR A3 Legacy/BGAnimations/ScreenSortList overlay/default.lua の実測:
--   bg y=48 / zoomy 1(534px のまま)  上枠 y=-195  下枠 y=289  項目 y=(offset*32)-170
--   ルートは zoom 0.667 で xy(cx, cy-25)
local ITEM_FIRST_Y = -170   -- 1 番目の項目の y(TransformFunction と一致必須)
local ITEM_STEP_Y  = 32     -- 項目 1 つあたりの送り
local BG_Y         = 48     -- 背景の y
local TOP_Y        = -195   -- 上枠
local BOTTOM_Y     = 289    -- 下枠
-- this handles user input
local function input(event, param)
	if timeoutClosing then return true end
	if not event.PlayerNumber or not event.button then
		return false
	end

	if event.type ~= "InputEventType_Release" then
		local overlay = SCREENMAN:GetTopScreen():GetChild("Overlay")
		if event.GameButton == "Start" then
			local name = sortorders[curIndex]

			-- 決定音は**全項目**で鳴らす(2026-09-10 ユーザー指定。コース / 段位認定も含む。
			-- 遷移側の並び替え音とは別の音なので重ねてよい)。
			-- IMPORTANT: この画面の ActorSound(start_sound)は、直後に画面を閉じると
			-- 鳴り切らずに消える(実機 2026-09-10)。画面に縛られない SOUND:PlayOnce で鳴らす。
			SOUND:PlayOnce(THEME:GetPathS("common", "start"))
			-- 今いるコース表示と同じ項目は、一覧を作り直さず閉じるだけ
			if name ~= nil and name == selfItem then
				Trace("[SortList] 今いるコース表示と同じ項目(" .. name .. ")なので閉じるだけ")
				SCREENMAN:GetTopScreen():StartTransitioningScreen("SM_GoToNextScreen")
				return false
			end
			-- 自前の新ソートは下の画面に一覧差し替えを依頼するだけ。
			-- ポップアップが閉じるまで、CUSTOM_SONG_CATEGORY等の表示状態を先に変えない。
			local live = (name == "CatGenre" and GENRE_SORT_ENABLE) or (name == "CatBpm" and BPM_SORT_ENABLE)
				or (name == "CatVersion" and VERSION_SORT_ENABLE) or (name == "CatTitle" and TITLE_SORT_ENABLE)
				or (name == "CatSelection" and SELECTION_SORT_ENABLE) or (name == "CatPickup" and PICKUP_SORT_ENABLE)
				or (RANK_SORT_ENABLE and type(RankSortPlayer) == "function" and RankSortPlayer(name))
				or (name == "CatLevel" and type(LevelSortAllUse) == "function" and LevelSortAllUse())
				or (SELECTION_COURSE_ENABLE and (name == "Course" or name == "Dan"))
			if hostName == "ScreenSelectLevel" and LEVEL_SORT_LIVE == true and live then
				LEVEL_SORT_CHANGE = name
				Trace("[SortList] 画面内ソートを予約 -> " .. name)
				SCREENMAN:GetTopScreen():StartTransitioningScreen("SM_GoToNextScreen")
				return false
			end

			-- コース / 段位認定 は並び替えではなく画面遷移。
			--
			-- IMPORTANT: ここで SCREENMAN:SetNewScreen() を呼んではいけない。
			-- このポップアップは**選曲画面の上に積まれた画面**で、SetNewScreen が
			-- 差し替えるのは一番上だけ。下の選曲画面が残ったままになる
			-- (実機ログで確認: コース画面へ移っても ScreenSelectMusic が再ロード
			--  されず、キャンセル時も画面ロードが起きない)。
			-- その結果、
			--   ・コース画面の後ろに選曲画面が透けて見える
			--   ・コース画面で Cancel() すると PrevScreen ではなく下の選曲画面へ戻る
			-- という 2 つの症状が出ていた。
			--
			-- そこで行き先だけグローバルに積んでポップアップを閉じ、
			-- 遷移は下の選曲画面(decorations/InputHandler.lua)にやってもらう。
			local screen = CATEGORY_SCREENS and CATEGORY_SCREENS[name]
			if RANK_SORT_ENABLE and type(RankSortPlayer) == "function" and RankSortPlayer(name) then
				if hostName == "ScreenSelectLevel" and CUSTOM_SONG_CATEGORY == name then
					LEVEL_SORT_RESORT = true
				else
					CUSTOM_SONG_CATEGORY = name
					SetPendingCategory(name)
					PENDING_COURSE_SCREEN = "ScreenSelectLevel"
				end
				SCREENMAN:GetTopScreen():StartTransitioningScreen("SM_GoToNextScreen")
				return false
			end
			if (name == "CatGenre" and GENRE_SORT_ENABLE) or (name == "CatBpm" and BPM_SORT_ENABLE) or (name == "CatVersion" and VERSION_SORT_ENABLE) or (name == "CatTitle" and TITLE_SORT_ENABLE) or (name == "CatSelection" and SELECTION_SORT_ENABLE) or (name == "CatPickup" and PICKUP_SORT_ENABLE) then
				if hostName == "ScreenSelectLevel" and CUSTOM_SONG_CATEGORY == name then
					LEVEL_SORT_RESORT = true
				else
					CUSTOM_SONG_CATEGORY = name
					SetPendingCategory(name)
					PENDING_COURSE_SCREEN = "ScreenSelectLevel"
				end
				SCREENMAN:GetTopScreen():StartTransitioningScreen("SM_GoToNextScreen")
				return false
			end
			-- LEVEL_SORT_ALL : 新レベルソートが有効なら「レベルから選ぶ」は自前ホイールの画面(→ Scripts/07 LevelSortAll.lua)。
			-- その画面の上で開いたときは何もしない(同じソート)。
			if name == "CatLevel" and type(LevelSortAllUse) == "function" and LevelSortAllUse() then
				if hostName == "ScreenSelectLevel" and CUSTOM_SONG_CATEGORY == "CatLevel" then
					Trace("[SortList] 新レベルソートの上で同じソート。選択中の譜面のレベルで並べ直す")
					LEVEL_SORT_RESORT = true
					SCREENMAN:GetTopScreen():StartTransitioningScreen("SM_GoToNextScreen")
					return false
				end
				screen = "ScreenSelectLevel"
				CUSTOM_SONG_CATEGORY = "CatLevel"
				-- 行き先の in トランジションが「並び替え」と分かるように(swoosh / ドアを出さない)
				if type(SetPendingCategory) == "function" then SetPendingCategory("CatLevel") end
			end
			if screen then
				PENDING_COURSE_SCREEN = screen
				Trace("[SortList] pending screen -> " .. tostring(screen))
				SCREENMAN:GetTopScreen():StartTransitioningScreen("SM_GoToNextScreen")
				return false
			end

			-- 並び替え。
			-- 選曲画面(mw あり)はその場でホイールへ当てる。
			-- コース/段位画面(mw なし)はホイールが無いので当てられない。
			-- ホイールのカテゴリボタンと同じく、行き先を積んで選曲画面へ渡す。
			if mw then
				-- レベルは選択中の難易度に合わせる。判定は CategorySortOrder に集約(Scripts/04 DanSelect.lua)
				-- 並び替えとボタンの並べ直しは ApplyCategorySort に集約(ホイールのカテゴリボタンと同じ経路)。
				-- IMPORTANT: **いま開いているカテゴリでも、行き先のソートが今と違えば開き直す**
				-- (レベルソートで難易度を変えた場合。SortOrder 自体が EasyMeter → ChallengeMeter
				--  のように変わるので ChangeSort が成功する)。**同じソートなら何もしない**
				-- (エンジンは同じソートへの ChangeSort を無視し、しかも GAMESTATE のソートだけ
				--  書き換えるので呼んではいけない → docs/category.md)。決定音だけ鳴って閉じる。
				local sort = CategorySortOrder(name)
				local cur  = tostring(GAMESTATE:GetSortOrder())
				if sort ~= nil and tostring(sort) == cur then
					Trace("[SortList] 同じソート(" .. cur .. ")なので開き直さない")
				elseif sort ~= nil then
					ApplyCategorySort(mw, name, sort)
				end
			elseif type(SetPendingCategory) == "function" then
				SetPendingCategory(name)
				PENDING_COURSE_SCREEN = "ScreenSelectMusic"
				Trace("[SortList] pending sort -> " .. tostring(name) .. " (via ScreenSelectMusic)")
			else
				Trace("[SortList] SetPendingCategory が無い。Scripts が古い(要再起動)")
			end
			SCREENMAN:GetTopScreen():StartTransitioningScreen("SM_GoToNextScreen")
		elseif event.GameButton == "Back" then
			SCREENMAN:GetTopScreen():StartTransitioningScreen("SM_GoToNextScreen")
		elseif event.GameButton == "MenuRight" then
			if curIndex >= #sortorders then
				curIndex = 1
			else
				curIndex = curIndex+1
			end
			overlay:GetChild("change_sound"):play()
		-- CATEGORY : 上下も **1 つずつ**動かす(2026-09-09 ユーザー指定)。
		-- 項目は左右段違いに並ぶので、1 つずつ動かすと**列を交互にまたいで昇降**する
		-- = 選曲画面のホイールと同じ動き。
		-- IMPORTANT: Legacy はここが **±2** で「左列のみ / 右列のみ」を上下していた。
		-- 戻さないこと(左右の ±1 と合わせて 4 方向すべて 1 つずつ)。
		elseif event.GameButton == "MenuUp" then
			if curIndex == 1 then
				curIndex = #sortorders
			else
				curIndex = curIndex - 1
			end
			overlay:GetChild("change_sound"):play()
		elseif event.GameButton == "MenuDown" then
			if curIndex >= #sortorders then
				curIndex = 1
			else
				curIndex = curIndex + 1
			end
			overlay:GetChild("change_sound"):play()
		elseif event.GameButton == "MenuLeft" then
			if curIndex == 1 then
				curIndex = #sortorders
			else
				curIndex = curIndex-1
			end
			overlay:GetChild("change_sound"):play()
		end
		MESSAGEMAN:Broadcast("MoveScroller");
	end

	return false
end

-- CATEGORY : 文字の代わりのロゴ(CategoryStyle.lua の LOGO_OF)。
-- ホイール / コース側と同じ定義を使うので、素材も大きさも 1 か所で決まる。
local CategoryStyleChunk = loadfile(THEME:GetPathG("", "MusicWheelItem/CategoryStyle.lua"))
local CSL = CategoryStyleChunk and CategoryStyleChunk()
local POPUP_LOGO_W = (CSL and CSL.POPUP_LOGO_W) or 187
local function CatLogo(name)
	if not (CSL and type(CSL.LogoPath) == "function") then return nil end
	local ok, v = pcall(function() return CSL.LogoPath(name) end)
	if ok then return v end
	return nil
end

local function MakeItem(sortorders, idx)
	return Def.ActorFrame{
		Name="Item"..idx;
		BeginCommand=function(s) s:playcommand(idx == curIndex and "GainFocus" or "LoseFocus") end,
		OnCommand=function(s)
			if idx%2==0 then
				s:addx(200):diffusealpha(0):sleep(idx/12):decelerate(0.2):diffusealpha(1):addx(-200)
			else
				s:addx(-200):diffusealpha(0):sleep(idx/12):decelerate(0.2):diffusealpha(1):addx(200)
			end
		end,
		OffCommand=function(s)
			if idx%2==0 then
				s:accelerate(0.1):addx(200):diffusealpha(0)
			else
				s:accelerate(0.1):addx(-200):diffusealpha(0)
			end
		end,
		MoveScrollerMessageCommand=function(self,param)
			if curIndex == idx then
				self:playcommand("GainFocus")
			else
				self:playcommand("LoseFocus")
			end
		end;
		Def.ActorFrame{
			InitCommand=function(s) 
				if idx%2 == 0 then s:zoomx(-1):zoomy(-1) else
					return
				end
			end,
			LoadActor("TAB");
			LoadActor("Insert")..{
				InitCommand=function(s) s:diffuse(Color.Black) end,
				GainFocusCommand=function(s) s:finishtweening():diffuseshift():effectcolor1(Color.White):effectcolor2(Alpha(Color.White,0.2)):effectperiod(0.75) end,
				LoseFocusCommand=function(s) s:finishtweening():stopeffect():diffuse(Color.Black) end,
			},
		};
		Def.ActorFrame{
			InitCommand=function(s) 
				if idx%2 == 0 then s:zoomx(-1) else
					return
				end
			end,
			GainFocusCommand=function(s) s:finishtweening():visible(true) end,
			LoseFocusCommand=function(s) s:finishtweening():visible(false) end,
			LoadActor(THEME:GetPathG("","_shared/"..Model().."cursor"))..{
				InitCommand=function(s) s:x(-90)
					s:bounce():effectperiod(1):effectmagnitude(-10,0,0):effectoffset(0.5):zoom(0.75)
				end,
			},
			LoadActor(THEME:GetPathG("","_shared/"..Model().."cursor"))..{
				InitCommand=function(s) s:x(90):zoomx(-0.75):zoomy(0.75)
					s:bounce():effectperiod(1):effectmagnitude(10,0,0):effectoffset(0.5)
				end,
			},
		},
		-- 文字の代わりにロゴを出すカテゴリ(DDR SELECTION)は画像に差し替える(2026-09-20 ユーザー指定)。
		-- **ここは項目の内部名(sortorders)が組み立て時に分かる**ので、最初からどちらかを選べる。
		CatLogo(sortorders) and Def.Sprite{
			Name="SortLogo";
			Texture=CatLogo(sortorders);
			InitCommand=function(s)
				-- ボタン(TAB.png 176px)より少し大きく = はみ出す。縦は比率を保つ
				local w = s:GetWidth()
				if w and w > 0 then s:zoom(POPUP_LOGO_W / w) end
			end,
		} or Def.BitmapText{
			Name="SortText";
			Font=(type(Language) == "function" and Language() == "kor_") and "_lcyl korean mixed 20px" or "_arial black 20px";
			InitCommand=function(s)
				-- 表示名もホイールのカテゴリと同じ対訳を使う
				local DisplayName = THEME:GetString("MusicWheel", "CustomItem" .. sortorders .. "Text")
				-- 2026-09-23: ゲーム開始後に選んだ言語に追従(Scripts/04 LangStr.lua)
				if type(ThemeLStr) == "function" then
					local ok, v = pcall(ThemeLStr, "MusicWheel", "CustomItem" .. sortorders .. "Text")
					if ok and type(v) == "string" and v ~= "" then DisplayName = v end
				end
				s:settext(DisplayName):wrapwidthpixels(200):zoom(0.75)
			end,
		}
	}
end

local ItemList = {};
for i=1,#sortorders do
	ItemList[#ItemList+1] = MakeItem(sortorders[i],i)
end;

local t = Def.ActorFrame{
	InitCommand=function(s) s:zoom(0.667):xy(_screen.cx, _screen.cy - 25):queuecommand("Capture") end,
	CaptureCommand=function(s) 
		SCREENMAN:GetTopScreen():AddInputCallback(input)
	end,
	LoadActor("bg")..{
		OnCommand=function(s) s:xy(-6,BG_Y):zoomy(0):decelerate(0.2):zoomy(1) end,
	},
	Def.ActorFrame{
		OnCommand=function(s) s:x(-6):valign(1):y(0):decelerate(0.2):y(TOP_Y) end,
		-- upper 画像は 452x97 に差し替えたので、このポップアップは改修前の 452x60(sortupper)を使う
		LoadActor(THEME:GetPathG("","ScreenSelectProfile/"..Model().."sortupper"))..{
			InitCommand=function(s) s:valign(1):zoom(0.89):y(2) end,
		},
		LoadActor(Language().."title")..{
			InitCommand=function(s) s:y(-25) end,
		}
	};
	LoadActor(THEME:GetPathG("ScreenSelectStyle","Icon/"..Model().."bottom"))..{
		InitCommand=function(s) s:zoom(0.85) end,
 		OnCommand=function(s) s:x(-6):valign(0):y(0):decelerate(0.2):y(BOTTOM_Y) end,
	},
	Def.ActorScroller{
		SecondsPerItem=0;
		NumItemsToDraw=20;
		TransformFunction=function(self,offsetFromCenter,itemIndex,numItems)
			self:y((offsetFromCenter * ITEM_STEP_Y) + ITEM_FIRST_Y);
			self:draworder( math.abs(offsetFromCenter)*10 );
			if itemIndex%2==0 then
			  self:x(-84)
			else
			  self:x(78)
			end;
		end,
		children=ItemList;
	}
};
t[#t+1] = LoadActor( THEME:GetPathS("", "_MusicWheel change") )..{ Name="change_sound", SupportPan = false }
t[#t+1] = LoadActor( THEME:GetPathS("", "player mine") )..{ Name="change_invalid", SupportPan = false }
t[#t+1] = LoadActor( THEME:GetPathS("common", "start") )..{ Name="start_sound", SupportPan = false }

t[#t+1] = Def.Sound {
	File=THEME:GetPathS("","_swoosh in"),
	OnCommand=function(s) s:play() end,
};

-- 試聴はScreenSystemLayerの専用ActorSoundが持つため、popupからの再生Pulseは不要。

-- 背後の画面はpopup中に更新が止まる場合があるため、popup側で00を監視する。
-- SM_MenuTimerの投げ直し／新しいソートの選択は行わず、通常の閉じ方でhostへ戻す。
t[#t+1] = Def.Actor{
	Name = "SortListTimeoutWatch",
	OnCommand = function(s)
		local enabled = false
		pcall(function() enabled = PREFSMAN:GetPreference("MenuTimer") end)
		if not enabled or MENUTIMER_ENABLE == false or type(MenuTimerSeconds) ~= "function" or not host then return end
		s.popup = SCREENMAN:GetTopScreen()
		if not s.popup or s.popup:GetName() ~= "ScreenSortList" then return end
		s:queuecommand("PollTimeout")
	end,
	PollTimeoutCommand = function(s)
		if timeoutClosing then return end
		local top = SCREENMAN:GetTopScreen()
		if top == s.popup then
			local transitioning = false
			pcall(function() transitioning = top:IsTransitioning() end)
			if transitioning then return end -- 手動決定／Backの閉じ処理に割り込まない。
			local sec = MenuTimerSeconds(host)
			if sec ~= nil and sec <= TIMEOUT_EPS then
				timeoutClosing = true
				LEVEL_SORT_CHANGE, LEVEL_SORT_RESORT, PENDING_COURSE_SCREEN = nil, false, nil
				Trace("[SortList] 時間切れ: ソートを変更せず閉じて自動決定へ")
				top:StartTransitioningScreen("SM_GoToNextScreen")
				return
			end
		end
		s:sleep(TIMEOUT_POLL_SECONDS):queuecommand("PollTimeout")
	end,
	OffCommand = function(s) s:stoptweening() end,
}

return t
