-- ============================================================
-- STYLE_CHANGE : 選曲画面でのプレイスタイル切り替え
--   MenuDown + MenuRight → Single ↔ Double を交互に切替
--
-- 以前は MenuDown+MenuLeft を Single に割り当てていたが、
-- それは metrics の CodeOpenPanesA3(Scores)と衝突し、
-- パネル切替が Menu ボタンで効かない原因だった。
-- 1 つに集約して MenuLeft+MenuDown を解放している。
--   (versus時は無効)
--
-- STYLE_CHANGE_MODE で方式を切り替える:
--   "reload" … 選曲画面ごと作り直す。確実に動くが一瞬暗転する(A3another方式)
--   "live"   … 画面を維持したままStyleとMusicWheelだけ差し替える。
--              暗転しないが、エンジンが想定した使い方か未検証。
--              問題が出たら "reload" に書き換えるだけで戻せる。
-- ============================================================
-- 曲にカーソルが無いとき(フォルダ / カテゴリ)の難易度変更。
-- 曲の上ではエンジンの CodeDetector(フットパネルの 2 回押し)が ChangeSteps を呼ぶが、
-- 曲が無いと何も起きないので、ここで PreferredDifficulty を直接動かす。
-- IMPORTANT: **曲の上では何もしない。** エンジンと二重に動かさないため。
-- 作法(2 回押しの時間 / 同じ踏み込みの二重受信の捨て方 / 向き)は _CourseWheel.lua と同じ。
-- IMPORTANT: **false で確定(2026-09-18)。エンジンが既にやっている。**
-- 実機ログで判明: 曲が無くてもエンジンの CodeDetector がフットパネルの 2 回踏みを拾い、
-- PreferredDifficulty を 1 段動かす。そのあとこちらが「動いた後の値」からもう 1 段
-- 動かすので **1 回の 2 回踏みで 2 段進む**(ログ Beginner -> Medium -> Challenge)。
-- ゆっくり踏むとエンジンの窓(短い)だけ切れてこちらが 1 段動かすため 1 段になる、
-- という紛らわしい症状になっていた。
-- **エンジンの入力は Lua から止められない**(トップ画面はエンジンが先に処理し、
-- コールバックの戻り値は捨てられる)ので、こちらを黙らせるのが唯一の解。
-- 曲の上と同じ操作感(エンジンの 2 回踏み)になる。
local FOOT_DIFF_NO_SONG = false
local DIFF_ORDER = { "Difficulty_Beginner", "Difficulty_Easy", "Difficulty_Medium",
                     "Difficulty_Hard", "Difficulty_Challenge" }
local FOOT_DIFF_DIR    = { Up = -1, Down = 1 }   -- パネルの上が BEGINNER なので Up = 易しく
local FOOT_DIFF_TIME   = 0.8
local FOOT_DIFF_DEDUPE = 0.08
local footLast, footDev, footDevTime = {}, nil, 0

local function FootDiffNoSong(event, pn)
  if not FOOT_DIFF_NO_SONG or pn == nil then return false end
  if GAMESTATE:GetCurrentSong() ~= nil then return false end
  if ToEnumShortString(event.type) ~= "FirstPress" then return false end
  -- フットパネルは GameButton が空で届き、ゲームボタン名は event.button に入る
  local gb = event.GameButton
  if gb ~= nil and gb ~= "" then return false end
  local btn = event.button
  local dir = (type(btn) == "string") and FOOT_DIFF_DIR[btn] or nil
  if not dir then return false end

  local now = GetTimeSinceStart()
  local dev
  pcall(function() dev = tostring(event.DeviceInput.button) end)
  local key = dev or (tostring(pn) .. btn)
  if key == footDev and (now - footDevTime) < FOOT_DIFF_DEDUPE then return true end
  footDev, footDevTime = key, now

  footLast[pn] = footLast[pn] or {}
  if not (footLast[pn][btn] and (now - footLast[pn][btn]) <= FOOT_DIFF_TIME) then
    footLast[pn][btn] = now
    return true
  end
  footLast[pn][btn] = 0

  local cur = GAMESTATE:GetPreferredDifficulty(pn)
  local idx = 1
  for i, d in ipairs(DIFF_ORDER) do if d == cur then idx = i break end end
  local new = idx + dir
  if new < 1 then new = 1 elseif new > #DIFF_ORDER then new = #DIFF_ORDER end
  if DIFF_ORDER[new] ~= cur then
    GAMESTATE:SetPreferredDifficulty(pn, DIFF_ORDER[new])
    SOUND:PlayOnce(THEME:GetPathS("","_MusicWheel change"))
    Trace("[SelectMusic] 曲なしで難易度変更 " .. ToEnumShortString(pn) .. " -> " .. DIFF_ORDER[new])
  end
  return true
end

local STYLE_CHANGE_MODE = "reload"

-- 押されているボタンを覚えておく(同時押し判定用)
local pressed = {}
-- SHORTCUT : ショートカットの割り当て(Scripts/05 Shortcut.lua)。AddCommand で読み直す
local SHORTCUTS = nil
-- POPUP : ポップアップを積んだ後にホイールを止めるための参照。AddCommand で取る
-- (ポップアップが最前面のときは GetTopScreen() から辿れないため)。
local wheelRef = nil

-- ゲストの最初の選曲画面で開くジャンルのフォルダ(#GENRE の値。→ docs/genre-preset.md)
GUEST_OPEN_GENRE  = true
GUEST_GENRE_JA    = "J-POP"   -- 言語選択で日本語
GUEST_GENRE_OTHER = "洋楽"    -- それ以外(英語表示では POPULAR SONGS)
-- 2026-10-04: フォルダを開いて曲に乗せた後、エンジンへ SM_SongChanged を投げ直す(= AfterMusicChange)。
--   SelectSong はエンジンに曲の変更を知らせないので、難易度の切り替えに使う譜面の一覧が作られず、
--   カーソルを動かすまでフットパネルの 2 回踏みが効かなかった(exe で確定: rva 0x1bf7260 が
--   SM_SongChanged、ScreenSelectMusic::HandleScreenMessage が受けて AfterMusicChange を呼ぶ)。
--   AfterMusicChange が試聴も始めるので、自前の試聴は鳴らさない。false で従来どおり。
GUEST_FOLDER_NOTIFY = true

-- 時間切れのときカーソルが曲でなければ、こちらで曲を選ぶ(→ MenuTimerPoll)
MENUTIMER_PICK_SONG = true   -- false で従来(エンジンのランダム選曲 = 難易度パネルなし)
MENUTIMER_PICK_EPS  = 0.15   -- 残りがこの秒数以下になったら止めて曲を選ぶ
local function MenuTimerPickSong(top)
  local timer = nil
  pcall(function() timer = top:GetChild("Timer") end)
  if timer then pcall(function() timer:pause() end) end
  local mw = nil
  pcall(function() mw = top:GetChild("MusicWheel") end)
  if not mw then return false end
  local st = nil
  pcall(function() st = GAMESTATE:GetCurrentStyle():GetStepsType() end)
  local all = DDRSelectableSongs() or {}
  local cands = {}
  for _, sg in ipairs(all) do
    local ok, has = pcall(function() return st == nil or #sg:GetStepsByStepsType(st) > 0 end)
    if ok and has then cands[#cands + 1] = sg end
  end
  for try = 1, 30 do
    if #cands == 0 then break end
    local i = math.random(1, #cands)
    local song = cands[i]
    local okSel, sel = pcall(function() return mw:SelectSong(song) end)
    if okSel and sel then
      local section = nil
      pcall(function() section = GAMESTATE:GetExpandedSectionName() end)
      if section ~= nil then pcall(function() mw:SetOpenSection(section) end) end
      pcall(function() GAMESTATE:SetCurrentSong(song) end)
      -- MusicWheel:SelectSong はエンジンに曲の変更を知らせないので試聴が始まらない(2026-09-30 実機)。
      -- 試聴を自分で鳴らす(GALAXY 中の消音の回は鳴らさない)
      local mute = false
      if type(GalaxySuppressSongPreview) == "function" then pcall(function() mute = GalaxySuppressSongPreview() end) end
      if not mute then
        pcall(function()
          local path = song:GetPreviewMusicPath()
          if path and path ~= "" then
            SOUND:PlayMusicPart(path, type(DDRRandomAudioPreviewStart) == "function" and DDRRandomAudioPreviewStart(song) or song:GetSampleStart(), song:GetSampleLength(), 0, 1.5, true)
          end
        end)
      end
      Trace("[MenuTimer] 時間切れ: 曲の上ではないので曲を選ぶ " .. tostring(song:GetDisplayMainTitle()) .. " try=" .. try)
      return true
    end
    table.remove(cands, i)
  end
  Trace("[MenuTimer] 時間切れ: 曲を選べなかった(エンジンのランダム選曲に任せる)")
  if timer then pcall(function() timer:start() end) end
  return false
end

local function ChangeStyleLive(styleName)
  local screen = SCREENMAN:GetTopScreen()
  if not screen then Trace("[StyleChange] no top screen"); return false end
  local mw = screen:GetChild("MusicWheel")
  if not mw then Trace("[StyleChange] MusicWheel not found"); return false end

  local okStyle, errStyle = pcall(function() GAMESTATE:SetCurrentStyle(styleName) end)
  Trace("[StyleChange] SetCurrentStyle("..tostring(styleName)..") ok="..tostring(okStyle).." err="..tostring(errStyle))
  if not okStyle then return false end

  -- MusicWheelに曲リストを組み直させる。ソート順は現状を維持したいので取得を試み、
  -- 取れなければPreferredにフォールバックする。
  local sort
  local okSort = pcall(function() sort = GAMESTATE:GetSortOrder() end)
  Trace("[StyleChange] GetSortOrder ok="..tostring(okSort).." sort="..tostring(sort))
  if not okSort or not sort then sort = "SortOrder_Preferred" end

  local okCS, errCS = pcall(function() mw:ChangeSort(sort) end)
  Trace("[StyleChange] ChangeSort("..tostring(sort)..") ok="..tostring(okCS).." err="..tostring(errCS))
  return true
end

local function ChangeStyleReload(styleName)
  Trace("[StyleChange] reload mode -> "..tostring(styleName))
  setenv("ForceStyle", styleName)
  SCREENMAN:SetNewScreen("ScreenSelectMusic")
  return true
end

-- 同時押しを検知してスタイルを切り替える。切り替えたらtrueを返し、
-- 呼び出し元はその入力を消費して通常のホイール操作を行わない。
local function HandleStyleChange()
  local currentStyle = GAMESTATE:GetCurrentStyle():GetName()
  if currentStyle == "versus" then return false end

  -- 同時押しの判定はここでは行わない(Scripts/05 Shortcut.lua の StyleToggle が成立したときだけ呼ばれる)

  -- 交互に切り替える。方向で決めないことで MenuLeft+MenuDown が空く。
  local target = (currentStyle == "double") and "single" or "double"

  Trace("[StyleChange] triggered: "..currentStyle.." -> "..target.." mode="..STYLE_CHANGE_MODE)
  if STYLE_CHANGE_MODE == "reload" then
    return ChangeStyleReload(target)
  else
    return ChangeStyleLive(target)
  end
end

-- ============================================================
-- OPTIONS_RESCUE : / キー(Select)でオプションをポップアップ表示する。
--
-- エンジン内蔵の SelectMenu は画面遷移してしまい背景が消えるため、
-- metrics で SelectMenuAvailable=false にして無効化し、ここで処理する。
-- AddNewScreenToTop なら選曲画面がアンロードされないので、
-- 閉じたあとも曲・難易度の選択状態がそのまま残る。
--
-- 単曲プレイでは「決定してから」の救済はできない。
-- 1 回目の Start でエンジンが選択を確定し画面遷移を予約するため、
-- テーマ側から止める手段が無い(入力コールバックの戻り値では消費できない)。
-- そのため決定前に押せるこの経路を救済手段とする。
-- ============================================================
local function OptionsScreenName()
  local pm = GAMESTATE:GetPlayMode()
  local restricted = { "PlayMode_Oni", "PlayMode_Rave", "PlayMode_Nonstop" }
  for i = 1, #restricted do
    if restricted[i] == pm then return "ScreenPlayerOptionsRestricted" end
  end
  return "ScreenPlayerOptions"
end

local function OpenOptionsPopup()
  local top = SCREENMAN:GetTopScreen()
  if not top or top:GetName() ~= "ScreenSelectMusic" then return false end
  Trace("[SelectMusic] open options popup (Select)")
  -- MENU_TIMER : 残り 10 秒以内なら 1 訪問 1 回だけ +10(→ Scripts/05 MenuTimer.lua / docs/menu-timer.md)。
  -- 積む前(最前面がまだこの画面のうち)に呼ぶこと。
  if type(MenuTimerOptionsBonus) == "function" then MenuTimerOptionsBonus("SelectMusic wheel", top) end
  SCREENMAN:AddNewScreenToTop(OptionsScreenName())
  return true
end

-- MENU_TIMER : ポップアップの下で 00 になったかの控え(→ 下の見張りアクター)。
-- BGAnimation は使い回されるので InitCommand で戻す。
local mtScreen = nil               -- この選曲画面の Screen(ポップアップ中は GetTopScreen が別物になる)
local mtPopupOpen = false          -- ポップアップ(オプション / ↔)が積まれているのを見た
local mtExpiredUnderPopup = false  -- ポップアップの下でタイマーが 00 になったのを見た(ログ用。判定は閉じた瞬間の残りで行う)

-- =============================================================
-- CATEGORY : 並び替えのカテゴリ項目(ホイール内のカスタム項目)
--
-- IMPORTANT: カスタム項目のコマンドに "sort,X" を書いても並び替えは起きない。
-- エンジンが Sort 項目のときだけホイールへ Sort メッセージを送るためで、
-- 実機ログで確認済み(決定しても SortOrder_Group のまま・メッセージも無し)。
-- そのためここで ChangeSort() を呼ぶ。呼び方は ScreenSortList と同じ。
--
-- IMPORTANT: どのカスタム項目が選ばれているかは GetSelectedSection() では
-- 取れない(空文字が返る。実機ログで確認済み)。カスタム項目はホイールの
-- 末尾に CustomWheelItems() と同じ順で並ぶので、末尾からの位置で割り出す。
-- =============================================================

-- CATEGORY : 入場後にソートを復元するときの待ち方(→ RestoreSortCommand)。
-- ホイールのロックが解けるまで待つ。0.2 秒 x 25 = 最大 5 秒で打ち切る。
local RESTORE_POLL_SECONDS = 0.2
local RESTORE_MAX_TRIES    = 25

local function SelectedCategory(mw)
  if mw == nil or mw:GetSelectedType() ~= "WheelItemDataType_Custom" then return nil end

  -- IMPORTANT: CustomWheelItems() を呼び直さない。開いているカテゴリを隠す都合で
  -- 戻り値が変わり得るため、エンジンへ最後に渡した一覧(Scripts/04 DanSelect.lua)を読む。
  local list = {}
  for name in string.gmatch(CUSTOM_WHEEL_ITEMS_LAST or "", "[^,]+") do list[#list+1] = name end
  if #list == 0 then return nil end

  local pos = mw:GetCurrentIndex() - (mw:GetNumItems() - #list) + 1
  if pos < 1 or pos > #list then
    Trace(string.format("[Category] 位置の割り出しに失敗 pos=%d cur=%d items=%d custom=%d",
      pos, mw:GetCurrentIndex(), mw:GetNumItems(), #list))
    return nil
  end
  return list[pos]
end

-- 決定を処理したら true(呼び出し側で入力を消費する)
local function HandleCategory(mw)
  local name = SelectedCategory(mw)
  if name == nil then return false end

  if name == "CatBpm" and BPM_SORT_ENABLE then BpmSortGo(); return true end
  if name == "CatVersion" and VERSION_SORT_ENABLE then return VersionSortGo() end
  if name == "CatTitle" and TITLE_SORT_ENABLE then return TitleSortGo() end
  if name == "CatPickup" then PickupSortGo(); return end
  if name == "CatSelection" and SELECTION_SORT_ENABLE then return SelectionSortGo() end
  if RANK_SORT_ENABLE and RankSortResolveCategory(name) then return RankSortGo(name) end
  if name == "CatGenre" and GENRE_SORT_ENABLE then return GenreSortGo() end

  local sort = CategorySortOrder(name)   -- Scripts/04 DanSelect.lua
  -- LEVEL_SORT_ALL : 新レベルソートが有効なら「レベルから選ぶ」は自前ホイールの画面へ(→ Scripts/07 LevelSortAll.lua)
  if name == "CatLevel" and type(LevelSortAllUse) == "function" and LevelSortAllUse() then
    CUSTOM_SONG_CATEGORY = "CatLevel"
    Trace("[LevelSortAll] CatLevel -> ScreenSelectLevel")
    SOUND:PlayOnce(THEME:GetPathS("MusicWheel", "sort"))
    SELECT_MUSIC_QUICK_OUT = true
    -- 並び替えとして切り替える(カード / ワイドバー以外の入退場を出さない)
    if type(SelectQuickMark) == "function" then SelectQuickMark("music -> level") end
    local top = SCREENMAN:GetTopScreen()
    top:SetNextScreenName("ScreenSelectLevel")
    top:StartTransitioningScreen("SM_GoToNextScreen")
    return true
  end
  Trace(string.format("[Category] decide name=%s sort=%s", tostring(name), tostring(sort)))
  if sort == nil then
    -- コース / 段位認定 は並び替えではなく画面遷移。処理はエンジンに任せるが、
    -- 行き来を並び替えの一種として見せたいので音だけ合わせる。
    SOUND:PlayOnce(THEME:GetPathS("MusicWheel", "sort"))
    -- ホイールのカテゴリから移る場合も out を短くする
    -- (→ BGAnimations/ScreenSelectMusic out.lua)。遷移はエンジンが行う。
    SELECT_MUSIC_QUICK_OUT = true
    return false
  end

  -- CATEGORY : 色の付いた(= いま開いている)ボタンをもう一度押したとき。
  -- **純粋に ModeMenu(ソートボタンのみ)へ切り替える**(2026-09-10。本家で確認したユーザー指定)。
  -- IMPORTANT: 以前の「1 度目はフォルダを閉じる / 2 度目で ModeMenu」(2026-09-09)は
  --            **本家に無い動作だったので撤回した**。戻さないこと。
  --            フォルダを閉じる操作はエンジンの上下同時押し(MenuUp + MenuDown)が担う。
  -- IMPORTANT: 音は鳴らさない。**エンジンの ChangeSort 自身が `MusicWheel sort` を鳴らす**
  --            (→ docs/course-wheel.md)。ここでも鳴らすと二重になる。
  -- IMPORTANT: これは**廃止した「上下連打」と同じ機能**。入力方法だけが問題だった
  --            (`Up,Down,Up,Down` がフォルダ操作や難易度のダブルタップと誤爆した)。
  --            → docs/category.md
  if type(CurrentCategoryName) == "function" and name == CurrentCategoryName() then
    -- 2026-10-08: エンジン内蔵の ModeMenu ではなく、自前ホイール(ScreenSelectLevel)の ModeMenu へ並び替えとして移る。
    -- 自前のソート(曲名 / ジャンル / バージョン / クリアランク / BPM / レベル)はエンジンの ModeMenu に並べられないため。
    -- 旧経路(ApplyModeMenuSort + ModeMenuWatch)は MODEMENU_CUSTOM = false で戻せる。
    if MODEMENU_CUSTOM ~= false then
      Trace("[Category] 同じカテゴリ name=" .. tostring(name) .. " -> 自前の ModeMenu")
      MODEMENU_PENDING = name
      SOUND:PlayOnce(THEME:GetPathS("MusicWheel", "sort"))
      SELECT_MUSIC_QUICK_OUT = true
      if type(SelectQuickMark) == "function" then SelectQuickMark("music -> modemenu") end
      local top = SCREENMAN:GetTopScreen()
      top:SetNextScreenName("ScreenSelectLevel")
      top:StartTransitioningScreen("SM_GoToNextScreen")
      return true
    end
    Trace("[Category] 同じカテゴリ name=" .. tostring(name) .. " -> ModeMenu")
    MODEMENU_ENTER_CATEGORY = name   -- 見張り(ModeMenuWatch)がカーソルを合わせる先
    if not ApplyModeMenuSort(mw) then
      -- 切り替わらなかったときだけテーマ側で音を出す(押した手応えのため)
      SOUND:PlayOnce(THEME:GetPathS("MusicWheel", "sort"))
    end
    return true
  end

  ApplyCategorySort(mw, name, sort)
  return true
end

local function WheelMove(mov)
  local mw = SCREENMAN:GetTopScreen():GetChild("MusicWheel");
  mw:Move(mov)
end

-- =============================================================
-- CANCEL_HOLD : キャンセル(Back)の長押しは **この方式では不可能** と確定した
--
-- 1 秒長押しにしようと AddInputCallback で Back を消費しようとしたが効かず、
-- 仕込んだ [InputProbe] のログで理由が確定した:
--   MenuLeft / MenuRight / Start は届くのに、**Back は 1 件も届かない**。
-- つまり `return true` で消費できなかったのではなく、
-- そもそもエンジンが Back をテーマの入力コールバックへ渡していない。
-- (コース/段位画面でも同じ。→ docs/dan-select.md)
--
-- 残る手段は SCREENMAN:set_input_redirected() で入力そのものをテーマへ
-- 回すことだが、その場合はホイール操作・Start・曲決定まで自前で処理する
-- ことになる。採用するかは未決のため、ここには何も置かない。
-- =============================================================

-- POPUP : ポップアップを積んだ直後の後始末。
-- IMPORTANT: 同時押しの 1 つ目(MenuLeft 等)でエンジンは MusicWheel:Move(±1) を始めていて、
-- キーを離した Release は**ポップアップに吸われて選曲画面へ届かない**。放置すると
-- ポップアップの裏でホイールが回り続け(毎秒 15 ステップ)、項目の Set が毎秒 300 回走って
-- Song NormalPart の GetMusicWheel が nil エラーを毎秒 300 件ログに積む(実機 2026-09-03。
-- 旧 Code 方式でも同じ構造で起きていた)。
-- コールバックの中で Move(0) しても直後にエンジンが同じキーで Move(±1) を当て直すので、
-- 次フレーム(queuecommand)で止める。pressed も Release が来ないので空にする。
local function PopupOpened()
  pressed = {}
  MESSAGEMAN:Broadcast("SelectMusicPopupOpened")
end

-- SHORTCUT : 成立した操作を実行する。消費したら true。
local function HandleShortcut(action, pn)
  if action=="DifficultyEasier" or action=="DifficultyHarder" then return ShortcutMoveSongDifficulty(pn,action=="DifficultyEasier" and -1 or 1) end
  if action == "StyleToggle" then return HandleStyleChange() end
  if action == "OptionsPopup" then
    if not OpenOptionsPopup() then return false end
    PopupOpened()
    return true
  end
  if action == "PaneDetail" or action == "PaneScores" or action == "PaneNoPane" then
    -- 以前は metrics の Code(MenuLeft-MenuUp 等)だった。受け側(TargetScore の
    -- CodeMessageCommand)は同じ名前のメッセージで動くので、Lua から同じものを投げる。
    local code = (action == "PaneDetail") and "OpenPanes1" or (action == "PaneScores") and "OpenPanes3" or "ClosePanes"
    MESSAGEMAN:Broadcast("Code", { Name = code, PlayerNumber = pn })
    return true
  end
  if action == "CategoryPopup" then
    -- 以前は metrics の CodeSortList2(MenuLeft-MenuRight)→ MusicWheelCodeMessageCommand。
    if GAMESTATE:IsCourseMode() then return false end
    SCREENMAN:AddNewScreenToTop("ScreenSortList")
    PopupOpened()
    return true
  end
  return false
end

local function InputHandler(event)
  local player = event.PlayerNumber
  local MusicWheel = SCREENMAN:GetTopScreen("ScreenSelectMusic"):GetChild("MusicWheel");
  local held = player and pressed[player] or {}
  if player then pressed[player] = held end
  if type(ShortcutUpdatePressed) == "function" then ShortcutUpdatePressed(held, event)
  elseif event.GameButton and event.GameButton ~= "" then held[event.GameButton] = event.type ~= "InputEventType_Release" and true or nil end
  if event.type == "InputEventType_Release" then
    return false
  end

  -- CATEGORY : カテゴリ項目(カスタム項目)で決定されたときの並び替え
  if event.GameButton == "Start" and HandleCategory(MusicWheel) then return true end

  -- SHORTCUT : テーマ独自の操作(Scripts/05 Shortcut.lua)。ホイール操作より先に見る。
  -- 未割当キー(PlayerNumber なし・GameButton 空)もここで拾う。
  -- TargetUp / TargetDown は TargetScore/Scores/default.lua が自分のコールバックで見る。
  local action, spn = ShortcutFind(SHORTCUTS, event, held, true)
  if (action=="DifficultyEasier" or action=="DifficultyHarder") and event.type~="InputEventType_FirstPress" then return true end
  if action and HandleShortcut(action, spn) then return true end

  -- 未割当キーでショートカットに当たらなければ、以降(Menu ボタン前提)には渡さない
  -- 曲が無いときの難易度変更(フットパネル 2 回押し)
  if FootDiffNoSong(event, player) then return true end

  if player == nil or event.GameButton == nil or event.GameButton == "" then return false end

  if MusicWheel ~= nil then
    -- MenuLeft: 1つ左(手前)へ。曲以外(フォルダ見出し等)に止まった場合は、
    -- さらに同方向へ進んで曲を探す(最大20回で打ち切り、無限ループ防止)。
    if event.GameButton == "MenuLeft" and GAMESTATE:IsPlayerEnabled(player) and PREFSMAN:GetPreference("OnlyDedicatedMenuButtons") then
      if MusicWheel:GetSelectedType() == 'WheelItemDataType_Song' then
        WheelMove(-1)
        local tries = 0
        while MusicWheel:GetSelectedType() ~= 'WheelItemDataType_Song' and tries < 20 do
          WheelMove(-1)
          tries = tries + 1
        end
      else
        MusicWheel:Move(-1)
      end
      MusicWheel:Move(0)
      SOUND:PlayOnce(THEME:GetPathS("","_MusicWheel change"))
      return true
    end

    -- MenuRight: MenuLeftと同じ考え方で+1方向
    if event.GameButton == "MenuRight" and GAMESTATE:IsPlayerEnabled(player) and PREFSMAN:GetPreference("OnlyDedicatedMenuButtons") then
      if MusicWheel:GetSelectedType() == 'WheelItemDataType_Song' then
        WheelMove(1)
        local tries = 0
        while MusicWheel:GetSelectedType() ~= 'WheelItemDataType_Song' and tries < 20 do
          WheelMove(1)
          tries = tries + 1
        end
      else
        MusicWheel:Move(1)
      end
      MusicWheel:Move(0)
      SOUND:PlayOnce(THEME:GetPathS("","_MusicWheel change"))
      return true
    end

    if event.GameButton == "MenuDown" and GAMESTATE:IsPlayerEnabled(player) and PREFSMAN:GetPreference("OnlyDedicatedMenuButtons") then
      if MusicWheel:GetSelectedType() == 'WheelItemDataType_Song' then
        WheelMove(3)
        if MusicWheel:GetSelectedType() ~= 'WheelItemDataType_Song' then
          WheelMove(-2)
          if MusicWheel:GetSelectedType() == "WheelItemDataType_Song" then
            WheelMove(2)
            if MusicWheel:GetSelectedType() ~= "WheelItemDataType_Song" then
              WheelMove(-1)
              if MusicWheel:GetSelectedType() == "WheelItemDataType_Song" then
                WheelMove(1)
              end
            end
          end
        end
    else
      MusicWheel:Move(1)
    end
    MusicWheel:Move(0)
    SOUND:PlayOnce(THEME:GetPathS("","_MusicWheel change"))
    end
    if event.GameButton == "MenuUp" and GAMESTATE:IsPlayerEnabled(player) and PREFSMAN:GetPreference("OnlyDedicatedMenuButtons") then
      if MusicWheel:GetSelectedType() == 'WheelItemDataType_Song' then
        WheelMove(-3)
        if MusicWheel:GetSelectedType() ~= 'WheelItemDataType_Song' then
          WheelMove(2)
          if MusicWheel:GetSelectedType() == "WheelItemDataType_Song" then
            WheelMove(-2)
            if MusicWheel:GetSelectedType() ~= "WheelItemDataType_Song" then
              WheelMove(1)
              if MusicWheel:GetSelectedType() == "WheelItemDataType_Song" then
                WheelMove(-1)
              end
            end
          end
        end
      else
        WheelMove(-1)
      end
      WheelMove(0)
      SOUND:PlayOnce(THEME:GetPathS("","_MusicWheel change"))
    end
  end
end

-- =============================================================
-- MODEMENU : ModeMenu(ソートボタンのみ)の見張り(2026-09-10)
--
-- ModeMenu で項目を選ぶとエンジンが自分で ChangeSort する。そのときテーマは何も呼ばれず、
-- エンジンは **最後に ReloadMetrics したときの `CustomWheelItemNames`(= 直前に開いていた
-- カテゴリを末尾にした並び)** をそのまま使って一覧を組む。結果、開いたカテゴリのボタンが
-- 末尾に来ず、ワイドバーから離れる(2026-09-10 ユーザー報告「場所が離れる」。
-- 実機ログでも ModeMenu を抜けるときに CustomWheelItems の再評価が 1 度も無かった)。
--
-- 対策: ModeMenu の間、**カーソルが乗っている項目のカテゴリを CATEGORY_OPENING にして
-- その場で ReloadMetrics** しておく。決定した瞬間にはもう正しい並びがキャッシュされている。
-- 抜けたら CATEGORY_OPENING を戻し、LastCategory も保存する(ApplyCategorySort と同じ後始末)。
--
-- あわせて、ModeMenu に入った直後のカーソルを**いま開いているカテゴリの項目**へ移す。
-- エンジンは「前回 ModeMenu で選んだ項目」(m_sLastModeMenuItem)に合わせるので、
-- 初回は先頭、以後は前回選んだものに乗る(実機: レベル中に開くと曲名に乗る等)。
-- IMPORTANT: ChangeSort 直後はホイールが飛んでくる途中で Move が黙って無視されるので、
--            index が実際に動くまで毎フレーム試す(上限 MODEMENU_PLACE_SECONDS)。
-- =============================================================
-- WIDELAMP : ワイドバーのクリアランプ(Graphics/MusicWheelItem/WideLamp.lua)。
-- 入場のたびにキャッシュを捨て(プレイ後に記録が変わる)、ソートごとに 1 回だけ
-- 「曲 → フォルダ名」の組み立てをエンジンの一覧と突き合わせてログに出す。
local WideLamp = nil
do
  local chunk = loadfile(THEME:GetPathG("","MusicWheelItem/WideLamp.lua"))
  local ok, m = pcall(function() return chunk and chunk() end)
  if ok and type(m) == "table" then WideLamp = m end
end

-- ENCORE : Encore の選曲画面で鳳へ合わせ終わるまでホイールを隠す(2026-10-07)。false で従来どおり
ENCORE_COVER_ENABLE = true
ENCORE_WHEEL_HIDDEN = false
local function EncoreReveal(why)
  if not ENCORE_WHEEL_HIDDEN then return end
  ENCORE_WHEEL_HIDDEN = false
  pcall(function()
    local mw = SCREENMAN:GetTopScreen():GetChild("MusicWheel")
    if mw then mw:stoptweening():diffusealpha(1) end
  end)
  Trace("[Encore] ホイールを出す(" .. tostring(why) .. ")")
  MESSAGEMAN:Broadcast("WheelFlashAll")
end

local MODEMENU_CATS = { "CatTitle", "CatGenre", "CatVersion", "CatRank", "CatBpm", "CatLevel" }
local MODEMENU_PLACE_SECONDS = 2.0
local function ModeMenuIndexOf(cat)
  for i, c in ipairs(MODEMENU_CATS) do if c == cat then return i - 1 end end
  return nil
end
local function ModeMenuWatch(s, dt)
  local top = SCREENMAN:GetTopScreen()
  local mw = top and top:GetChild("MusicWheel")
  if mw == nil then return end
  local so = tostring(GAMESTATE:GetSortOrder())

  -- WHEELFLASH : フォルダ開閉の合図(2026-09-10)。エンジンの SortOn は並び替えでしか届かないので、
  -- **開いているフォルダ名(GetExpandedSectionName)** を毎フレーム見張り、変わって空でなければ
  -- WheelFolderOpened(曲カードが白発光)、空になれば WheelFolderClosed を送る。
  -- IMPORTANT: 項目数の増減で見てはいけない。開いたまま別のフォルダを開くと、曲数が同じなら
  --            項目数が変わらず、少なければ「閉じた」に見える(2026-09-10 ユーザー報告)。
  -- ソートが変わった枠は SortOn に任せる。
  do
    local exp = ""
    pcall(function() exp = tostring(GAMESTATE:GetExpandedSectionName() or "") end)
    if s.lastExp == nil or s.lastSort ~= so then
      s.lastExp, s.lastSort = exp, so
    elseif exp ~= s.lastExp then
      local msg = (exp ~= "") and "WheelFolderOpened" or "WheelFolderClosed"
      MESSAGEMAN:Broadcast(msg)
      s.lastExp = exp
    end
  end

  if so ~= "SortOrder_ModeMenu" then
    if s.inMode then
      s.inMode = false
      CATEGORY_OPENING = nil
      curFolder = ""
      local now = (type(CurrentCategoryName) == "function") and CurrentCategoryName() or nil
      if now ~= nil and type(SaveLastCategory) == "function" then SaveLastCategory(now) end
      if now == "CatBpm" and BPM_SORT_ENABLE then BpmSortGo(); return end
      if now == "CatVersion" and VERSION_SORT_ENABLE then VersionSortGo(); return end
      if now == "CatTitle" and TITLE_SORT_ENABLE then TitleSortGo(); return end
      if now == "CatSelection" and SELECTION_SORT_ENABLE then SelectionSortGo(); return end
      if RANK_SORT_ENABLE and RankSortResolveCategory(now) then RankSortGo(now); return end
      if now == "CatGenre" and GENRE_SORT_ENABLE then GenreSortGo(); return end
      Trace(string.format("[Category] ModeMenu を抜けた sort=%s now=%s (opening を解除)", so, tostring(now)))
    end
    return
  end

  if not s.inMode then
    s.inMode = true
    s.lastHover = nil
    s.placed = false
    s.placeTime = 0
    s.want = ModeMenuIndexOf(MODEMENU_ENTER_CATEGORY)
    Trace(string.format("[Category] ModeMenu に入った enter=%s want=%s",
      tostring(MODEMENU_ENTER_CATEGORY), tostring(s.want)))
  end

  local n, idx = 0, nil
  pcall(function() n = mw:GetNumItems() end)
  pcall(function() idx = mw:GetCurrentIndex() end)
  if type(idx) ~= "number" or type(n) ~= "number" or n <= 0 then return end
  idx = idx % n

  -- カーソルを、開いていたカテゴリの項目へ
  if not s.placed then
    s.placeTime = s.placeTime + (dt or 0)
    if s.want == nil or s.want == idx or s.placeTime > MODEMENU_PLACE_SECONDS then
      s.placed = true
    else
      local delta = s.want - idx
      if delta > n / 2 then delta = delta - n elseif delta < -n / 2 then delta = delta + n end
      pcall(function() mw:Move(delta); mw:Move(0) end)
      local after = idx
      pcall(function() after = mw:GetCurrentIndex() % n end)
      if after == s.want then
        s.placed = true
        Trace(string.format("[Category] ModeMenu のカーソルを %d -> %d へ(%.2f 秒)", idx, after, s.placeTime))
      end
      idx = after
    end
  end

  -- 乗っている項目のカテゴリを末尾にした並びを、いまのうちにキャッシュさせる
  local hover = MODEMENU_CATS[idx + 1]
  if hover ~= nil and hover ~= s.lastHover then
    s.lastHover = hover
    CATEGORY_OPENING = hover
    local ok, err = pcall(function() THEME:ReloadMetrics() end)
    Trace(string.format("[Category] ModeMenu hover idx=%d -> opening=%s reload=%s%s",
      idx, hover, tostring(ok), ok and "" or (" " .. tostring(err))))
  end
end

return Def.ActorFrame{
  Def.ActorFrame{
    Name = "ModeMenuWatch",
    InitCommand=function(self)
      self.inMode = false
      MODEMENU_ENTER_CATEGORY = nil
      WIDE_LAMP_CACHE = nil   -- 入場ごとに捨てる(記録が変わっているため)
      self:SetUpdateFunction(function(s, dt) ModeMenuWatch(s, dt) end)
    end,
  },
  -- IMPORTANT: 画面レイヤーのルート(decorations/default.lua)に置いた
  -- BeginCommand / OnCommand は届かなかった(実機ログで確認。子の InitCommand は届く)。
  -- 画面に入ったときの処理はこのファイルの InitCommand から流すこと。
  InitCommand=function(self)
    self.b2lSongChosen=false
    self.restoreTries = 0
    self:sleep(0.1):queuecommand("PendingCategory"):sleep(0.2):queuecommand("RestoreSort")
      :sleep(0.2):queuecommand("Add")
  end,

  -- CATEGORY : 前回のソートをテーマ側で復元する。
  --
  -- IMPORTANT: **エンジンはプロファイルの <SortOrder> をセッション終了時に書くが、
  -- 次回それを読み戻さない**(2026-09-05 実機で確認。書き込みは終了時の 1 回きりで
  -- 内容も当てにならず、次のログインは必ず metrics.ini [GameState] の
  -- DefaultSort="Group" = バージョンから選ぶ で始まる)。テーマが覚えた値で当て直す。
  --
  -- IMPORTANT: **同じソートのときは何もしない。** 同じソートへの ChangeSort は失敗するうえ、
  -- 失敗しても GAMESTATE のソートだけ書き換わる(→ docs/category.md)。
  -- IMPORTANT: 入場直後のホイールは**ロック中で ChangeSort を受け付けない**ので、解除を待つ。
  RestoreSortCommand=function(self)
    self.restoreTries = (self.restoreTries or 0) + 1

    -- ENCORE : GALAXY の Encore の選曲画面は、前回のソートを復元する代わりに
    -- EXPERT のレベルソート + 「鳳」へカーソル(→ Scripts/07 Galaxy.lua)。
    if self.restoreTries == 1 and type(GalaxyEncorePickWanted) == "function" then
      local ok, want = pcall(GalaxyEncorePickWanted)
      if ok and want == true then
        self.encoreTries = 0
        self.encoreSorted = false
        self:queuecommand("EncorePick")
        return
      end
    end

    local top = SCREENMAN:GetTopScreen()
    local mw  = top and top:GetChild("MusicWheel")
    local want = (type(LoadLastCategory) == "function") and LoadLastCategory() or nil
    -- GUEST : 全員ゲストなら、セッションの最初の選曲画面だけ「ジャンルから選ぶ」で始める(→ Scripts/07 Card.lua)
    local guestSort = false
    if not GUEST_SORT_APPLIED and type(AllGuestPlayers) == "function" and AllGuestPlayers() then
      want = GUEST_SORT_CATEGORY or "CatGenre"
      guestSort = true
    end
    local now  = (type(CurrentCategoryName) == "function") and CurrentCategoryName() or nil
    if want == "CatBpm" and BPM_SORT_ENABLE then BpmSortGo(); return end
    if want == "CatVersion" and VERSION_SORT_ENABLE then VersionSortGo(); return end
    if want == "CatTitle" and TITLE_SORT_ENABLE then TitleSortGo(); return end
    if want == "CatSelection" and SELECTION_SORT_ENABLE then SelectionSortGo(); return end
    if RANK_SORT_ENABLE and RankSortResolveCategory(want) then RankSortGo(want); return end
    if want == "CatGenre" and GENRE_SORT_ENABLE then
      GenreSortGo()
      return
    end

    -- DDR SELECTION(Preferred)のホイールが空で組まれてしまったら画面ごと作り直す(2026-09-17)。
    -- ステージ情報画面を ESC で抜けるとゲームプレイの準備中に選曲画面が作られ、MainLog に
    -- "MusicWheel::MusicWheel() - No selectable songs or courses found in WheelData" が出て Preferred の一覧が空のまま
    -- キャッシュされる(エンジンはソートごとに一覧をキャッシュするので、以後この画面では二度と組み直されない)。
    -- 曲の項目が 1 つも無い(= カスタム項目だけ)なら 1 回だけ SetNewScreen で作り直す(スタイル切替と同じ手)。
    if mw ~= nil and now == "CatSelection" then
      local n = 0
      for _ in string.gmatch(CUSTOM_WHEEL_ITEMS_LAST or "", "[^,]+") do n = n + 1 end
      local items = 0
      pcall(function() items = mw:GetNumItems() end)
      if items <= n and n > 0 then
        if not DDRSELECTION_WHEEL_RELOADED then
          DDRSELECTION_WHEEL_RELOADED = true
          Trace(string.format("[DDRSelection] Preferred のホイールが空(items=%d custom=%d)。選曲画面を作り直します", items, n))
          SCREENMAN:SetNewScreen("ScreenSelectMusic")
          return
        else
          Trace(string.format("[DDRSelection] Preferred のホイールが空のまま(items=%d)。作り直しは 1 回だけ", items))
        end
      else
        DDRSELECTION_WHEEL_RELOADED = false
      end
    end

    -- 覚えている値が無ければ復元しようがない(初回起動)。待っても変わらないので抜ける。
    if want == nil then return end

    local locked = true
    if mw ~= nil then pcall(function() locked = mw:IsLocked() end) end

    if mw == nil or now == nil or locked then
      if self.restoreTries < RESTORE_MAX_TRIES then
        self:sleep(RESTORE_POLL_SECONDS):queuecommand("RestoreSort")
      else
        Trace(string.format("[Category] ソート復元を打ち切り want=%s now=%s locked=%s",
          tostring(want), tostring(now), tostring(locked)))
      end
      return
    end

    -- 切り分け用: 入場時の一覧は EntryCategoryName()(= DefaultSort)を末尾にして組んで
    -- いる。ここで観測した実際のソートがそれと違うなら、**その並びのままエンジンに
    -- キャッシュされている**ので、そのカテゴリを選んだときだけ見出しが離れる
    -- (→ docs/category.md「エンジンはソートごとに一覧をキャッシュする」)。
    if type(EntryCategoryName) == "function" then
      local guess = EntryCategoryName()
      if guess ~= now then
        Trace(string.format("[Category] 入場時のソートの想定違い guess=%s now=%s",
          tostring(guess), tostring(now)))
      end
    end

    if guestSort then
      GUEST_SORT_APPLIED = true
      Trace(string.format("[Category] ゲストなのでソートを %s で始めます(now=%s)", tostring(want), tostring(now)))
      -- 並び替えが落ち着いたら、言語に合わせたジャンルのフォルダ(J-POP / 洋楽)を開いて曲に乗せる
      if GUEST_OPEN_GENRE then
        self.guestFolderTries = 0
        self:sleep(0.1):queuecommand("GuestFolder")
      end
    end
    if want == now then return end   -- 既に一致。触らない

    Trace(string.format("[Category] ソート復元 %s -> %s (try=%d)",
      tostring(now), tostring(want), self.restoreTries))
    -- 通常のカテゴリ決定とまったく同じ経路。ソートが変わるので ChangeSort は成功する。
    ApplyCategorySort(mw, want, CategorySortOrder(want))
  end,

  -- ENCORE : GALAXY の Encore の選曲画面(2026-09-11 ユーザー指定)。
  --   0. Encore 進出のリザルトで GalaxyEncorePrepare が SetPreferredSong(鳳)を入れているので、ふつうは
  --      画面が現れた時点で鳳が選ばれている(MusicWheel::BeginScreen が Preferred の曲を選ぶ)。ここは並び替えと保険
  --   1. ホイールのロック解除を待つ(入場直後は ChangeSort を受け付けない。RestoreSort と同じ)
  --   1'. **並び替えの前に**鳳が選ばれていなければ選ぶ(下の 3〜4)。ChangeSort は「並び替え前に選んでいた曲」を
  --      新しいソートでも選び直す(MusicWheel::UpdateSwitch)ので、飛び込んだ瞬間から鳳になり、前の曲のジャケットが
  --      一瞬見える隙間が無くなる(2026-09-11 実機で「一瞬だけ前の曲のジャケット」と報告された件)
  --   2. 直前の難易度のレベルソートでなければ ApplyCategorySort(CatLevel)で並び替え、**IsSettled() を待つ**
  --      IMPORTANT: GAMESTATE のソートは ChangeSort の瞬間に書き換わるので「並び替え完了」の判定に使えない
  --      (2026-09-11 実機: 飛び去りの最中に SelectSong して、次の入力まで表示が追いつかなかった)。
  --      IsLocked() も飛び去り中は false のまま。**IsSettled()**(動いていない)を見て、さらに ENCORE_SETTLE_WAIT 待つ
  --   3. GalaxyFindEncoreSong() で対象曲を決め、ENCORE_TARGET_SONG に控えてから MusicWheel:SelectSong()
  --      (控えてから選ぶ = 組み直しの Set でカードが赤字になる)。固定はしない
  --   4. IMPORTANT: **SelectSong は描画も画面への通知もしない**(2026-09-11 exe で確定。MusicWheel::SelectSong は
  --      「SetOpenSection(フォルダ)= その時点の選択のまま並べ直す → その後で m_iSelection だけ書く」の順で、
  --      SM_SongChanged も送らない。SM5 と同じ)。そのため 2 回の実機で「カーソルを動かすまで鳳に当たらない」。
  --      → SelectSong の後に **SetOpenSection(同じフォルダ)をもう一度**呼ぶ(選択 = 鳳 を保ったまま再構築 = 描画が追いつく)、
  --        さらに **GAMESTATE:SetCurrentSong(鳳)** でテーマ側(難易度パネル・情報・BGM)へ CurrentSongChanged を流す。
  -- GUEST : ゲストの最初の選曲画面で、言語が日本語なら J-POP、それ以外は 洋楽(POPULAR SONGS)のフォルダを開く
  -- (2026-09-30 ユーザー指定。HOW TO PLAY の後に Lesson by DJ に乗ったままにならないように)。
  -- 開き方は Encore の鳳と同じ: フォルダの先頭の曲を SelectSong → 同じフォルダで並べ直し → SetCurrentSong。
  -- SelectSong はエンジンに曲の変更を知らせず試聴が始まらないので、試聴は自分で鳴らす。
  GuestFolderCommand=function(self)
    self.guestFolderTries = (self.guestFolderTries or 0) + 1
    local top = SCREENMAN:GetTopScreen()
    local mw = top and top:GetChild("MusicWheel")
    local settled = false
    if mw then pcall(function() settled = mw:IsSettled() and not mw:IsLocked() end) end
    local sortOk = GAMESTATE:GetSortOrder() == "SortOrder_Genre"
    if not (mw and settled and sortOk) then
      if self.guestFolderTries < 50 then self:sleep(0.1):queuecommand("GuestFolder") end
      return
    end
    local genre = (Language() == "jp_") and GUEST_GENRE_JA or GUEST_GENRE_OTHER
    local st = nil
    pcall(function() st = GAMESTATE:GetCurrentStyle():GetStepsType() end)
    local pick = nil
    for _, sg in ipairs(DDRSelectableSongs() or {}) do
      local ok, hit = pcall(function()
        return sg:GetGenre() == genre and (st == nil or #sg:GetStepsByStepsType(st) > 0)
      end)
      if ok and hit then
        local t = string.lower(sg:GetTranslitMainTitle() or "")
        if pick == nil or t < pick.t then pick = { s = sg, t = t } end
      end
    end
    if not pick then
      Trace("[Category] ゲスト: ジャンル " .. tostring(genre) .. " の曲が無いのでフォルダを開かない")
      return
    end
    local song = pick.s
    local okSel, sel = pcall(function() return mw:SelectSong(song) end)
    pcall(function() mw:SetOpenSection(genre) end)
    pcall(function() GAMESTATE:SetCurrentSong(song) end)
    if GUEST_FOLDER_NOTIFY then
      local okPost, errPost = pcall(function() top:PostScreenMessage("SM_SongChanged", 0) end)
      Trace(string.format("[Category] ゲスト: フォルダ %s を開く 曲=%s SelectSong=%s/%s SM_SongChanged=%s%s", tostring(genre),
        tostring(song:GetDisplayMainTitle()), tostring(okSel), tostring(sel), tostring(okPost),
        okPost and "" or (" " .. tostring(errPost))))
      if okPost then return end
    end
    local mute = false
    if type(GalaxySuppressSongPreview) == "function" then pcall(function() mute = GalaxySuppressSongPreview() end) end
    if not mute then
      pcall(function()
        local path = song:GetPreviewMusicPath()
        if path and path ~= "" then SOUND:PlayMusicPart(path, type(DDRRandomAudioPreviewStart) == "function" and DDRRandomAudioPreviewStart(song) or song:GetSampleStart(), song:GetSampleLength(), 0, 1.5, true) end
      end)
    end
    Trace(string.format("[Category] ゲスト: フォルダ %s を開く 曲=%s SelectSong=%s/%s", tostring(genre),
      tostring(song:GetDisplayMainTitle()), tostring(okSel), tostring(sel)))
  end,

  EncorePickCommand=function(self)
    self.encoreTries = (self.encoreTries or 0) + 1
    local top = SCREENMAN:GetTopScreen()
    local mw  = top and top:GetChild("MusicWheel")
    local locked = true
    if mw ~= nil then pcall(function() locked = mw:IsLocked() end) end
    local want = (type(GalaxyEncoreSortOrder) == "function") and GalaxyEncoreSortOrder() or nil
    local now  = tostring(GAMESTATE:GetSortOrder())
    local function Retry(why)
      if self.encoreTries < RESTORE_MAX_TRIES then
        self:sleep(RESTORE_POLL_SECONDS):queuecommand("EncorePick")
      else
        Trace("[Encore] 打ち切り: " .. tostring(why) .. " now=" .. now .. " locked=" .. tostring(locked))
        EncoreReveal("打ち切り")
      end
    end
    if mw == nil or locked or want == nil then Retry("ホイール待ち") return end

    -- 対象曲(1 回だけ探す)
    if self.encoreSong == nil and not self.encoreSearched then
      self.encoreSearched = true
      if type(GalaxyFindEncoreSong) == "function" then
        local ok, s1, s2, s3 = pcall(GalaxyFindEncoreSong)
        if ok then self.encoreSong, self.encoreHow, self.encoreN = s1, s2, s3 end
      end
      ENCORE_TARGET_SONG = self.encoreSong
      if self.encoreSong == nil then Trace("[Encore] 対象曲なし(" .. tostring(self.encoreHow) .. ")") EncoreReveal("対象曲なし") return end
    end
    local song = self.encoreSong
    if song == nil then EncoreReveal("対象曲なし") return end
    local function OnTarget()
      if type(GalaxyEncoreOnTarget) == "function" then return GalaxyEncoreOnTarget() end
      return false
    end
    -- 鳳を選ぶ(SelectSong は描画も通知もしないので、並べ直しと GAMESTATE の更新を続けて行う)
    local function Select(when)
      local okSel, sel = pcall(function() return mw:SelectSong(song) end)
      local section = nil
      pcall(function() section = GAMESTATE:GetExpandedSectionName() end)
      local okSec = false
      if section ~= nil then okSec = pcall(function() mw:SetOpenSection(section) end) end
      local okCur = pcall(function() GAMESTATE:SetCurrentSong(song) end)
      local idx, curTitle = -1, "?"
      pcall(function() idx = mw:GetCurrentIndex() end)
      pcall(function() curTitle = GAMESTATE:GetCurrentSong():GetMainTitle() end)
      Trace(string.format("[Encore] %s: 対象曲 = %s/%s(%s。候補 %d 件)SelectSong ok=%s result=%s section=%s reopen=%s setcur=%s idx=%s cur=%s try=%d",
        tostring(when), tostring(song:GetGroupName()), tostring(song:GetMainTitle()), tostring(self.encoreHow),
        tonumber(self.encoreN) or 0, tostring(okSel), tostring(sel), tostring(section), tostring(okSec), tostring(okCur),
        tostring(idx), tostring(curTitle), self.encoreTries))
    end

    if not self.encoreSorted then
      self.encoreSorted = true
      -- 並び替えの前に鳳を選んでおく(ChangeSort は選んでいた曲を新しいソートでも選び直す)
      if OnTarget() then
        Trace("[Encore] 入場時点で既に対象曲の上(SetPreferredSong が効いた)")
      else
        Select("並び替え前")
      end
      if now ~= want then
        Trace("[Encore] ソート " .. now .. " -> " .. want)
        ApplyCategorySort(mw, "CatLevel", want)
        Retry("並び替え待ち")
        return
      end
    end
    if tostring(GAMESTATE:GetSortOrder()) ~= want then Retry("並び替え待ち") return end
    local settled = false
    pcall(function() settled = mw:IsSettled() end)
    if not settled then Retry("IsSettled 待ち") return end
    -- 保険: 並び替え後に対象曲から外れていたら選び直す(そのソートに曲が無いなど)
    if OnTarget() then
      Trace("[Encore] 並び替え後も対象曲の上。完了 try=" .. tostring(self.encoreTries))
    else
      Select("並び替え後")
    end
    EncoreReveal("完了")
  end,

  -- CATEGORY : コース/段位の画面でカテゴリを選んで戻ってきたときの並び替え。
  -- あちらはエンジンのホイールを持たないため、適用はこの画面に入ってから行う。
  PendingCategoryCommand=function(self)
    local name = TakePendingCategory()
    if name == "CatBpm" and BPM_SORT_ENABLE then BpmSortGo(); return end
    if name == "CatVersion" and VERSION_SORT_ENABLE then VersionSortGo(); return end
    if name == "CatTitle" and TITLE_SORT_ENABLE then TitleSortGo(); return end
    if name == "CatPickup" then PickupSortGo(); return end
  if name == "CatSelection" and SELECTION_SORT_ENABLE then SelectionSortGo(); return end
    if RANK_SORT_ENABLE and RankSortResolveCategory(name) then RankSortGo(name); return end
    if name == "CatGenre" and GENRE_SORT_ENABLE then GenreSortGo(); return end
    -- WHEELFLASH : コース/段位からカテゴリで来たときは、ホイールのフェードイン
    -- (metrics [ScreenSelectMusic] MusicWheelOnCommand の sleep 0.4 + 0.2 のフェード)を捨て、
    -- 並び替え(SortOff 0.15 秒)の間だけ隠してから即座に出す = 白発光だけが見える(2026-09-10)。
    -- IMPORTANT: 戻り先が**同じソート**(コース画面へ行く前のソートが GAMESTATE に残っている)だと
    -- ChangeSort は組み直さず SortOn が飛ばない = 白発光が出ない(2026-09-10 実機ログ)。
    -- その場合はテーマから WheelFlashAll を送って全項目を光らせる(下)。
    if name ~= nil then
      pcall(function()
        local mw = SCREENMAN:GetTopScreen():GetChild("MusicWheel")
        if mw then mw:stoptweening():diffusealpha(0):sleep(0.17):diffusealpha(1) end
      end)
    end
    local top = SCREENMAN:GetTopScreen()
    local mw = top and top:GetChild("MusicWheel")

    -- IMPORTANT: ここで「入場時の並べ直し」をしてはいけない(2026-09-05 に試して撤去)。
    -- 入場直後のホイールはロック中で ChangeSort を受け付けず、**失敗しても
    -- GAMESTATE のソートだけ書き換わる**ため、最後に選んだソートの記憶が壊れた。
    -- ログイン直後の並び順は Scripts/04 DanSelect.lua の EntryCategoryName() で解決する。
    if name == nil then return end

    local sort = CategorySortOrder(name)
    Trace(string.format("[Category] apply pending=%s sort=%s wheel=%s",
      tostring(name), tostring(sort), tostring(mw ~= nil)))
    if mw ~= nil and sort ~= nil then
      -- 画面に入った時点の CustomWheelItems() はまだ前のソートで評価されているので、
      -- ここも ApplyCategorySort を通して並べ直す(ホイールのボタンから開いたときと同じ)。
      local changed = ApplyCategorySort(mw, name, sort)
      if not changed then
        -- 同じソート = SortOn が来ないので、今すぐ見せて全項目を白発光させる
        pcall(function() mw:stoptweening():diffusealpha(1) end)
        MESSAGEMAN:Broadcast("WheelFlashAll")
      end
    end
  end,

  AddCommand=function(self)
    -- BGAnimationsの定義は使い回されることがあるため、押下状態を毎回クリアする
    pressed = {}
    SHORTCUTS = ShortcutTables()
    local top = SCREENMAN:GetTopScreen()
    wheelRef = top and top:GetChild("MusicWheel") or nil
    SCREENMAN:GetTopScreen():AddInputCallback(InputHandler)
  end,

  -- CATEGORY : ↔ ポップアップから「コースから選ぶ」「段位認定」を選んだときの遷移。
  -- ポップアップは選曲画面の上に積まれた画面で、あちらから SetNewScreen すると
  -- 下の選曲画面が残ってしまう(→ ScreenSortList overlay/default.lua)。
  -- そのため行き先だけ渡してもらい、遷移はこの画面から行う。
  --
  -- ポップアップが閉じたことを知る手段が無いため(ScreenChangedMessageCommand は
  -- 積み下ろしでは飛ばない)、自分が最前面に戻ったかを見張る。
  -- IMPORTANT: 監視の sleep はルートに積まない。専用の子アクターに持たせる
  -- (ルートには他の queuecommand が積まれるため。→ docs/course-wheel.md)。
  -- POPUP : ポップアップを積んだ次のフレームでホイールの送りを止める(→ PopupOpened)。
  -- LEVEL_SORT_ALL : 新レベルソートの画面との行き来(→ Scripts/07 LevelSortAll.lua)。
  -- IMPORTANT: Init ではなく On で行う(この画面はリザルトの間に事前準備され、Init がそこで走る)。
  --   選曲画面に入った = 従来のソートで遊ぶので LEVEL_SORT_ACTIVE を戻す。並び替えの合図は入場を出し終えてから捨てる。
  Def.ActorFrame{
    OnCommand=function(self)
      self.entryJackets=false
      LEVEL_SORT_ACTIVE = false
      self:stoptweening():sleep(0.1):queuecommand("QuickDone")
      -- ENCORE : 鳳へカーソルを合わせ終わるまでホイールを隠す(前のソートの並びが一瞬見えていた。2026-10-07)。
      -- 出すのは EncorePick の終わり(EncoreReveal)。metrics の MusicWheelOnCommand のフェードインは捨てる。
      ENCORE_WHEEL_HIDDEN = false
      if ENCORE_COVER_ENABLE and type(GalaxyEncorePickWanted) == "function" then
        local ok, want = pcall(GalaxyEncorePickWanted)
        if ok and want == true then
          pcall(function()
            local mw = SCREENMAN:GetTopScreen():GetChild("MusicWheel")
            if mw then mw:stoptweening():diffusealpha(0) ENCORE_WHEEL_HIDDEN = true end
          end)
        end
      end
      if PENDING_CATEGORY==nil and not (type(SelectQuickEntry)=="function" and SelectQuickEntry())
        and not ENCORE_WHEEL_HIDDEN then
        self.entryJackets=true
        self.entryJacketsAt=GetTimeSinceStart()
        MESSAGEMAN:Broadcast("WheelJacketsEntryPrepare")
        Trace("[JacketEntry] prepare native wheel")
        self:SetUpdateFunction(function(actor,dt)
          if GetTimeSinceStart()-actor.entryJacketsAt<.60 then return end
          actor:SetUpdateFunction(nil);actor.entryJackets=false
          MESSAGEMAN:Broadcast("WheelJacketsEntryFinish")
          Trace("[JacketEntry] finish native wheel")
        end)
      end
    end,
    OffCommand=function(self)
      self:SetUpdateFunction(nil)
      if self.entryJackets==true then MESSAGEMAN:Broadcast("WheelJacketsEntryCancel") end
      self.entryJackets=false
    end,
    QuickDoneCommand=function(self)
      if type(SelectQuickDone) == "function" then SelectQuickDone() end
    end,
  },
  Def.Actor{
    SelectMusicPopupOpenedMessageCommand=function(self) self:queuecommand("StopWheel") end,
    StopWheelCommand=function(self)
      if wheelRef then
        local ok, err = pcall(function() wheelRef:Move(0) end)
        if not ok then Trace("[SelectMusic] stop wheel failed: " .. tostring(err)) end
      end
    end,
  },
  Def.Actor{
    InitCommand=function(self) self:queuecommand("WatchPending") end,
    WatchPendingCommand=function(self)
      local top = SCREENMAN:GetTopScreen()
      if PENDING_COURSE_SCREEN and top and top:GetName() == "ScreenSelectMusic" then
        local dest = PENDING_COURSE_SCREEN
        PENDING_COURSE_SCREEN = nil
        Trace("[SortList] go -> " .. tostring(dest))
        if dest == "ScreenSelectLevel" then
          -- 新レベルソートは単曲のまま。並び替えとして切り替える(→ Scripts/07 LevelSortAll.lua)
          if type(SelectQuickMark) == "function" then SelectQuickMark("sortlist music -> level") end
        else
          GAMESTATE:SetCurrentPlayMode("PlayMode_Nonstop")
        end
        -- 音は 3 経路とも並び替え音に揃える(→ docs/category.md)。
        -- ポップアップ側は決定音を鳴らさないようにしてある。
        SOUND:PlayOnce(THEME:GetPathS("MusicWheel", "sort"))
        -- out トランジションを短くする(→ BGAnimations/ScreenSelectMusic out.lua)。
        -- 既定は曲決定用の 2 秒で、そのままだと明らかに待たされて見える。
        SELECT_MUSIC_QUICK_OUT = true
        top:SetNextScreenName(dest):StartTransitioningScreen("SM_GoToNextScreen")
        return
      end
      self:sleep(0.1):queuecommand("WatchPending")
    end,
  },

  -- MENU_TIMER : ポップアップ(オプション / ↔)の下でタイマーが 00 になったときの立て直し(2026-09-23)。
  -- exe で確定: MenuTimer は 0 で Stop してから SM_MenuTimer を**最前面**へ投げる。ポップアップ中は
  -- そちらへ届いて(オプションは保存して閉じる)、この画面は 00 で止まったままになる(2026-09-23 のログで確定)。
  -- ここでは「ポップアップの下で 00 になった」ことを控え、ポップアップが閉じて自分が最前面に戻ったら
  -- SM_MenuTimer を自分へ投げ直す = エンジンの通常の時間切れ処理にそのまま乗せる:
  --   ホイール上   … 曲を決めて難易度パネルへ(残り 10 秒未満なので TwoPartTimerSeconds = 20 秒に置き直される)
  --   難易度パネル … 全員ぶん確定してプレイへ
  -- ポップアップの下でもこの画面のアクターは更新される(タイマーが 00 まで進むのがその証拠)。
  -- IMPORTANT: 見張りの sleep はルートに積まない(専用の子アクター)。→ docs/menu-timer.md
  Def.Actor{
    InitCommand=function(self)
      mtScreen = nil
      mtPopupOpen = false
      mtExpiredUnderPopup = false
      if type(MenuTimerBeginVisit) == "function" then MenuTimerBeginVisit("ScreenSelectMusic") end
    end,
    OnCommand=function(self)
      if type(MenuTimerSeconds) ~= "function" or not MENUTIMER_ENABLE then return end
      mtScreen = SCREENMAN:GetTopScreen()
      -- CARRY : コース / 段位から来た(または作り直した)直後なら残り秒数と +10 の使用済みを引き継ぐ
      if type(MenuTimerCarryIn) == "function" then MenuTimerCarryIn(mtScreen, "ScreenSelectMusic") end
      -- 画面が使い回されて On が 2 度来ても見張りを 2 本にしない
      self:stoptweening():queuecommand("MenuTimerPoll")
    end,
    -- IMPORTANT: 「ポップアップの下で 00 になった瞬間」を捕まえる作りにしない。オプションの退場が短いと
    -- 0.1 秒の見張りが見逃す。**タイマーは 0 で止まったまま残る**(誰も置き直さない)ので、
    -- 「ポップアップが閉じた瞬間に残りが 0 で止まっていれば時間切れ」と判定すれば取りこぼさない。
    MenuTimerPollCommand=function(self)
      local top = SCREENMAN:GetTopScreen()
      local name = top and top:GetName() or ""
      -- 曲以外(フォルダ / カテゴリボタン)の上で 0 になるとエンジンはランダム選曲(StartRandom)で
      -- 難易度パネルを飛ばしてしまう(2026-09-30 実機ログで確定)。0 の直前に止め、曲を選んでから
      -- SM_MenuTimer を投げ直す = 曲の上で時間切れになったのと同じ(難易度パネル + 20 秒)
      if name == "ScreenSelectMusic" and top == mtScreen and not mtPopupOpen and MENUTIMER_PICK_SONG then
        local sec = MenuTimerSeconds(mtScreen)
        if sec ~= nil and sec > 0 and sec <= MENUTIMER_PICK_EPS and GAMESTATE:GetCurrentSong() == nil then
          local transitioning = false
          pcall(function() transitioning = top:IsTransitioning() end)
          if not transitioning and PENDING_COURSE_SCREEN == nil and MenuTimerPickSong(top) then
            self:sleep(0.1):queuecommand("MenuTimerRefire")
            return
          end
        end
      end
      -- CARRY : 次の画面(コース / 段位 / 作り直した自分)が引き継げるように、いまの残りを控える
      if type(MenuTimerRecord) == "function" and (top == mtScreen or MenuTimerIsPopupName(name)) then
        MenuTimerRecord(mtScreen, "ScreenSelectMusic")
      end
      if MenuTimerIsPopupName(name) then
        if not mtPopupOpen then
          mtPopupOpen = true
          Trace("[MenuTimer] ScreenSelectMusic: ポップアップ " .. name .. " を見張る 残り=" .. tostring(MenuTimerSeconds(mtScreen)))
        end
        local sec = MenuTimerSeconds(mtScreen)
        if sec ~= nil and sec <= 0 and not mtExpiredUnderPopup then
          mtExpiredUnderPopup = true
          Trace("[MenuTimer] ScreenSelectMusic: ポップアップ(" .. name .. ")の下で 00 になった")
        end
      elseif name == "ScreenSelectMusic" and mtPopupOpen then
        mtPopupOpen = false
        local sec = MenuTimerSeconds(mtScreen)
        local expired = mtExpiredUnderPopup or (sec ~= nil and sec <= 0)
        mtExpiredUnderPopup = false
        if expired then
          local transitioning = false
          pcall(function() transitioning = top:IsTransitioning() end)
          if transitioning or PENDING_COURSE_SCREEN ~= nil then
            Trace("[MenuTimer] ScreenSelectMusic: 画面が移るので投げ直さない")
          else
            Trace("[MenuTimer] ScreenSelectMusic: ポップアップが閉じた(残り " .. tostring(sec) .. ")。"
              .. tostring(MENUTIMER_REFIRE_DELAY or 0.3) .. " 秒後に SM_MenuTimer を投げ直す")
            self:sleep(MENUTIMER_REFIRE_DELAY or 0.3):queuecommand("MenuTimerRefire")
            return
          end
        else
          Trace("[MenuTimer] ScreenSelectMusic: ポップアップが閉じた(残り " .. tostring(sec) .. ")")
        end
      end
      self:sleep(0.1):queuecommand("MenuTimerPoll")
    end,
    MenuTimerResumeCommand=function(self)
      local sec = MenuTimerSeconds(mtScreen)
      -- 難易度パネルの秒数(20)に置き直されていなければこちらで置く(止めた時点の 0.1 秒のまま動かさない)
      if sec ~= nil and sec < 1 and GAMESTATE:GetCurrentSong() ~= nil and type(MenuTimerSet) == "function"
          and type(MenuTimerDiffSeconds) == "function" then
        MenuTimerSet(MenuTimerDiffSeconds(), mtScreen, "時間切れの後の難易度パネル")
        sec = MenuTimerSeconds(mtScreen)
      end
      if sec ~= nil and sec > 0 then
        pcall(function() mtScreen:GetChild("Timer"):start() end)
      end
      Trace("[MenuTimer] 時間切れの後 残り=" .. tostring(sec))
      self:sleep(0.1):queuecommand("MenuTimerPoll")
    end,
    MenuTimerRefireCommand=function(self)
      local top = SCREENMAN:GetTopScreen()
      local name = top and top:GetName() or ""
      local transitioning = false
      pcall(function() transitioning = top:IsTransitioning() end)
      -- 待っている間にユーザーが Start を押して難易度パネルへ入ると、エンジンが 20 秒に置き直している
      -- (残りが 0 でなくなる)。そのとき投げると難易度パネルを飛ばして確定してしまうので投げない
      local sec = MenuTimerSeconds(mtScreen)
      if name == "ScreenSelectMusic" and not transitioning and PENDING_COURSE_SCREEN == nil
          and sec ~= nil and sec <= MENUTIMER_PICK_EPS then
        -- ポップアップの下で 0 になった回も、曲の上でなければ先に曲を選ぶ
        if MENUTIMER_PICK_SONG and GAMESTATE:GetCurrentSong() == nil then MenuTimerPickSong(top) end
        MenuTimerPostExpired(top, "ScreenSelectMusic")
        -- 止めたタイマーを、難易度パネルでエンジンが秒数を置き直した後に動かす(止まったままにしない)
        self:sleep(0.2):queuecommand("MenuTimerResume")
        return
      else
        Trace("[MenuTimer] ScreenSelectMusic: 投げ直しを見送る top=" .. name .. " transitioning=" .. tostring(transitioning)
          .. " 残り=" .. tostring(sec))
      end
      self:sleep(0.1):queuecommand("MenuTimerPoll")
    end,
  },

  OffCommand=function(self)
    SCREENMAN:GetTopScreen():RemoveInputCallback(InputHandler)
  end,
  B2LKeypadActionMessageCommand=function(self,param)
    local top=SCREENMAN:GetTopScreen()
    if self.b2lSongChosen or not top or top:GetName()~="ScreenSelectMusic" then return end
    local transitioning=false
    pcall(function() transitioning=top:IsTransitioning() end)
    if transitioning then return end
    local pn=param.Side=="P1" and PLAYER_1 or param.Side=="P2" and PLAYER_2 or nil
    if not pn or not GAMESTATE:IsHumanPlayer(pn) then return end
    local action=B2LKeypadTestAction(param.Key,pn)
    if not action then return end
    Trace("[B2LKeypadAction] side="..param.Side.." key="..tostring(param.Key).." action="..action)
    HandleShortcut(action,pn)
  end,
  SongChosenMessageCommand=function(self) self.b2lSongChosen=true;self:playcommand("Off") end;
  SongUnchosenMessageCommand=function(self)
    self.b2lSongChosen=false
    self:sleep(0.5):queuecommand("On");
  end;
};
