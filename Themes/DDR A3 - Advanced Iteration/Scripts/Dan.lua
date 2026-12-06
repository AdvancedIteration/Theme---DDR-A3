-- =============================================================
-- 段位認定 共通ヘルパー / 置き場所: Scripts\Dan.lua
-- =============================================================

-- BreakTimeの長さ(秒)。next course song.lua のhold延長と、
-- CourseTransition のカウントダウンの両方が参照する共有値。
DAN_BREAK_SECONDS = 60

-- 演出フェーズの長さ(秒)。BreakTime本体の後、スキップ不可で必ず実行する
-- 「ジャケット走査線+提示→ドア開き→曲」の尺。3ファイルが参照する共有値。
DAN_OUTRO_SECONDS = 3.0

-- BreakTime開始の白フェード完了+1秒後にカウントを始動させるための遅延(秒)。
DAN_COUNT_START_DELAY = 3.0

-- Dan と Dan - バージョン名だけを段位として扱う(Windowsの名前の大小文字も許容)。
function IsDanGroup(group)
	local name = tostring(group or ""):lower()
	return name == "dan" or name:match("^dan %- %S") ~= nil
end

function IsDanCourse()
	if not GAMESTATE:IsCourseMode() then return false end
	if COURSE_GROUP_ENABLE and SELECTION_COURSE_ACTIVE == "Course" and not SELECTION_COURSE_PLAYING
		and COURSE_FOLDER_FOCUS then return COURSE_OPEN_DAN == true end
	local c = GAMESTATE:GetCurrentCourse()
	return (c and IsDanGroup(c:GetGroupName())) and true or false
end

-- 列挙中の各コースが段位グループかを判定(通常コース一覧からの除外等に使用)。
function IsDanCourseObject(course)
	return (course and course.GetGroupName and IsDanGroup(course:GetGroupName())) and true or false
end

-- -------------------------------------------------------------
-- BreakTime BGM : Sounds\Dan\ からランダム再生。
-- 1回の段位(4曲=3回のBreak)で同じ曲を出さない。曲数は動的に列挙。
-- -------------------------------------------------------------
local danBreakUsed = {}   -- このセッションで使用済みのBGMパス

local function listDanBgm()
	local dir  = THEME:GetCurrentThemeDirectory() .. "Sounds/Dan/"
	local list = FILEMAN:GetDirListing(dir, false, true)  -- フルパスで取得
	local out  = {}
	for _, f in ipairs(list) do
		local lf = f:lower()
		if lf:find("%.ogg$") or lf:find("%.mp3$") or lf:find("%.wav$") then
			out[#out + 1] = f
		end
	end
	return out
end

-- 段位開始時に1回呼ぶ: 使用済み履歴をリセット
function ResetDanBreakBGM()
	danBreakUsed = {}
end

-- Break毎に呼ぶ: 未使用の中からランダムに1つ返す(全部使い切ったら履歴だけ回復)
function PickDanBreakBGM()
	local all = listDanBgm()
	if #all == 0 then return nil end

	local pool = {}
	for _, f in ipairs(all) do
		if not danBreakUsed[f] then pool[#pool + 1] = f end
	end
	if #pool == 0 then          -- 万一使い切った場合の保険
		danBreakUsed = {}
		pool = all
	end

	local pick = pool[math.random(#pool)]
	danBreakUsed[pick] = true
	return pick
end
-- -------------------------------------------------------------
-- コース名の表示
--
-- IMPORTANT: Course には現地語名を返す API が無い(Docs\Luadoc\Lua.xml で確認。
-- あるのは GetDisplayFullTitle と GetTranslitFullTitle の 2 つだけ)。
-- GetDisplayFullTitle が現地語を返すかは ShowNativeLanguage 設定次第で、
-- この環境では #COURSETRANSLIT(1st DAN 等)が返る。
-- 日本語表記(初段・皆伝)を出すには .crs の #COURSE を自分で読むしかない。
-- -------------------------------------------------------------

-- 末尾の (Single) / (Double) を落とす。
-- スタイルごとに一覧を分離済みなので、表示としては冗長なため。
function StripCourseStyleSuffix(title)
	if not title then return "" end
	local s = tostring(title)
	s = s:gsub("%s*%([Ss]ingles?%)%s*$", "")
	s = s:gsub("%s*%([Dd]oubles?%)%s*$", "")
	return s
end

-- .crs から #COURSE(現地語表記)を読む。読めなければ nil。
-- パスは Course:GetCourseDir() が .crs のフルパスを返す(実機ログで確認済み)。
local nativeTitleCache = {}

function CourseNativeTitle(course)
	if not course then return nil end

	local path = nil
	pcall(function() path = tostring(course:GetCourseDir()) end)
	if not path or path == "" then return nil end

	local cached = nativeTitleCache[path]
	if cached ~= nil then
		return cached ~= false and cached or nil
	end

	local title = nil
	local file = RageFileUtil:CreateRageFile()
	if file:Open(path, 1) then
		local raw = file:Read()
		file:Close()
		if raw and raw ~= "" then
			-- #COURSETRANSLIT にも前方一致してしまうので、コロンまで含めて見る。
			title = raw:match("#COURSE:([^;\r\n]*)")
		end
	end
	file:destroy()

	if title then
		title = title:gsub("^%s+", "")
		title = title:gsub("%s+$", "")
	end
	if title == "" then title = nil end

	nativeTitleCache[path] = title or false
	return title
end

-- 画面に出すコース名。
--   日本語 … .crs の #COURSE(初段 / 皆伝)
--   その他 … GetDisplayFullTitle()(1st DAN / KAIDEN)
-- どちらも末尾の (Single) / (Double) は落とす。
function CourseDisplayName(course)
	if not course then return "" end

	local title = nil
	if type(Language) == "function" and Language() == "jp_" then
		title = CourseNativeTitle(course)
	end
	if not title then
		pcall(function() title = tostring(course:GetDisplayFullTitle()) end)
	end
	return StripCourseStyleSuffix(title)
end
