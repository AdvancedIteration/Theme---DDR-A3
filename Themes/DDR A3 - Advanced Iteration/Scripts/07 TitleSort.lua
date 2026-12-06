-- 日本語の行 → A-Z → 数字、記号。Lua 5.1だけで動くUTF-8処理。
TITLE_SORT_ENABLE = true
TITLE_SORT_LAST = nil
local ROWS = { "あ行","か行","さ行","た行","な行","は行","ま行","や行","ら行","わ行" }
local function Chars(s)
	return string.gmatch(tostring(s or ""), "[%z\1-\127\194-\244][\128-\191]*")
end
local function Code(c)
	local a,b,d,e = string.byte(c,1,4)
	if not a then return 0 end
	if a < 128 then return a end
	if a < 224 and b then return (a-192)*64+b-128 end
	if a < 240 and b and d then return (a-224)*4096+(b-128)*64+d-128 end
	if b and d and e then return (a-240)*262144+(b-128)*4096+(d-128)*64+e-128 end
	return a
end
local function Char(n)
	if n < 128 then return string.char(n) end
	if n < 2048 then return string.char(192+math.floor(n/64),128+n%64) end
	if n < 65536 then return string.char(224+math.floor(n/4096),128+math.floor(n/64)%64,128+n%64) end
	return string.char(240+math.floor(n/262144),128+math.floor(n/4096)%64,128+math.floor(n/64)%64,128+n%64)
end
local half = {}
do
	local full = {"を","ぁ","ぃ","ぅ","ぇ","ぉ","ゃ","ゅ","ょ","っ","ー","あ","い","う","え","お","か","き","く","け","こ","さ","し","す","せ","そ","た","ち","つ","て","と","な","に","ぬ","ね","の","は","ひ","ふ","へ","ほ","ま","み","む","め","も","や","ゆ","よ","ら","り","る","れ","ろ","わ","ん"}
	for i,c in ipairs(full) do half[0xFF65+i] = c end
end
local function Width(c)
	local n = Code(c)
	if n >= 0xFF01 and n <= 0xFF5E then return Char(n-0xFEE0) end
	if half[n] then return half[n] end
	if n == 0x3000 then return " " end
	return c
end
local base, vowel, rowOf = {}, {}, {}
do
	local sets = {
		{"ぁあぃいぅうぇえぉおゔ","ああいいううええおおう","あいうえお"},
		{"かがきぎくぐけげこご","かかききくくけけここ","かきくけこ"},
		{"さざしじすずせぜそぞ","ささししすすせせそそ","さしすせそ"},
		{"ただちぢっつづてでとど","たたちちつつつててとと","たちつてと"},
		{"なにぬねの","なにぬねの","なにぬねの"},
		{"はばぱひびぴふぶぷへべぺほぼぽ","はははひひひふふふへへへほほほ","はひふへほ"},
		{"まみむめも","まみむめも","まみむめも"},
		{"ゃやゅゆょよ","ややゆゆよよ","やゆよ"},
		{"らりるれろ","らりるれろ","らりるれろ"},
		{"ゎわゐゑを","わわいえを","わゐゑを"}
	}
	local vowels = {"あ","い","う","え","お"}
	for i,set in ipairs(sets) do
		local dst = {}
		for c in Chars(set[2]) do dst[#dst+1] = c end
		local j = 0
		for c in Chars(set[1]) do j=j+1; base[c]=dst[j]; rowOf[c]=i end
		j=0
		for c in Chars(set[3]) do
			j=j+1
			if i == 8 then vowel[c] = ({ "あ","う","お" })[j]
			elseif i == 10 then vowel[c] = ({ "あ","い","え","お" })[j]
			else vowel[c] = vowels[j] end
		end
	end
	base["ゕ"],base["ゖ"] = "か","け"
	rowOf["ゕ"],rowOf["ゖ"] = 2,2
	base["ん"] = "ん"
end
local function Hiragana(c)
	c = Width(c)
	local n = Code(c)
	if n >= 0x30A1 and n <= 0x30F6 then return Char(n-0x60) end
	return c
end
local function Japanese(c)
	local n = Code(Hiragana(c))
	return (n >= 0x3041 and n <= 0x3096) or (n >= 0x3400 and n <= 0x9FFF) or c == "々" or c == "〆" or c == "〇"
end
local function Letter(c)
	local n = Code(c)
	return (n >= 0xC0 and n <= 0x2AF and n ~= 0xD7 and n ~= 0xF7)
		or (n >= 0x370 and n <= 0x52F) or (n >= 0x1E00 and n <= 0x1EFF)
end
local function Punctuation(c)
	local n = Code(c)
	if n < 128 then return not string.match(c,"[%w]") end
	return n == 0xA0 or n == 0xD7 or n == 0xF7 or n == 0xB7
		or (n >= 0x2000 and n <= 0x206F) or (n >= 0x2190 and n <= 0x2BFF)
		or (n >= 0x3000 and n <= 0x303F) or n == 0x30FB
		or n == 0x3099 or n == 0x309A or n == 0xFF9E or n == 0xFF9F
		or n >= 0x1F000
end
function TitleSortKey(text)
	local out, prev = {}, nil
	for c in Chars(text) do
		c = Hiragana(c)
		if c == "ー" then
			if prev and vowel[prev] then out[#out+1] = vowel[prev] end
		elseif not Punctuation(c) then
			c = base[c] or string.lower(c)
			out[#out+1], prev = c, c
		end
	end
	return table.concat(out)
end
local function First(text)
	for c in Chars(text) do
		c = Width(c)
		if c ~= " " and c ~= "\t" and c ~= "\r" and c ~= "\n" then return c end
	end
	return ""
end
local function RomanRow(text)
	local t = string.lower(text or ""):gsub("^%s+","")
	if t:match("^ch") or t:match("^ts") then return 4 end
	if t:match("^j") or t:match("^sh") then return 3 end
	local c=t:sub(1,1)
	if c ~= "" and c:match("[aeiou]") then return 1 end
	return ({k=2,g=2,s=3,z=3,t=4,d=4,n=5,h=6,b=6,p=6,f=6,m=7,y=8,r=9,w=10})[c]
end
-- rank(1-10/11-36/37), 比較キー, 読み辞書の有無。分類前には記号を除去しない。
function TitleSortClassify(title, translit)
	title,translit = tostring(title or ""),tostring(translit or "")
	local c=First(title)
	if Japanese(c) then
		local reading = TITLE_SORT_READINGS and TITLE_SORT_READINGS[title]
		local hc = Hiragana(c)
		local row = rowOf[hc]
		if reading then row = rowOf[Hiragana(First(reading))] or row end
		if row then return row,TitleSortKey(reading or title),reading ~= nil end
		row = RomanRow(translit)
		-- 新規の漢字曲は候補として分類し、Buildで辞書不足をログに出す。
		if row then return row,TitleSortKey(translit),false end
		return 37,TitleSortKey(translit ~= "" and translit or title),false
	end
	local letter=string.upper(c)
	if c:match("^[A-Za-z]$") then
		return 10+string.byte(letter)-64,TitleSortKey(title),true
	end
	if Letter(c) then
		letter=string.upper(First(translit))
		if letter:match("^[A-Z]$") then return 10+string.byte(letter)-64,TitleSortKey(translit),true end
	end
	return 37,TitleSortKey(title),true
end
function TitleSortBuild()
	local st=GAMESTATE:GetCurrentStyle():GetStepsType()
	local pn=GAMESTATE:GetMasterPlayerNumber()
	local groups, ranks, missing = {},{},0
	for _,song in ipairs(DDRSelectableSongs()) do
		local steps=GenreSortSteps(song,pn,st)
		if steps then
			local title=song:GetDisplayMainTitle()
			local translit=song:GetTranslitMainTitle()
			local rank,key,known=TitleSortClassify(title,translit)
			if not known then
				missing=missing+1
				Trace("[TitleSort] 読み辞書未登録: "..title.." / "..translit.." / "..song:GetSongDir())
			end
			if not groups[rank] then groups[rank]={}; ranks[#ranks+1]=rank end
			groups[rank][#groups[rank]+1]={song=song,steps=steps,diff=steps:GetDifficulty(),key=key,ord=0}
		end
	end
	table.sort(ranks)
	local data={folders={},levels={},labels={},st=st,count=0,missing=missing}
	for i,rank in ipairs(ranks) do
		local list=groups[rank]
		table.sort(list,function(a,b)
			if a.key ~= b.key then return a.key < b.key end
			local at,bt=a.song:GetDisplayFullTitle(),b.song:GetDisplayFullTitle()
			if at ~= bt then return at < bt end
			return a.song:GetSongDir() < b.song:GetSongDir()
		end)
		for _,entry in ipairs(list) do entry.meter=i end
		data.folders[i],data.levels[i]=list,i
		data.labels[i]=ROWS[rank] or (rank==37 and "数字、記号" or string.char(64+rank-10))
		data.count=data.count+#list
	end
	Trace(string.format("[TitleSort] %s 曲=%d フォルダ=%d 読み未登録=%d",st,data.count,#ranks,missing))
	return data
end
function TitleSortGo()
	if not TITLE_SORT_ENABLE or type(TitleSortBuild) ~= "function" or type(GenreSortSteps) ~= "function" then return false end
	SOUND:PlayOnce(THEME:GetPathS("MusicWheel","sort"))
	CUSTOM_SONG_CATEGORY="CatTitle"
	SetPendingCategory("CatTitle")
	SelectQuickMark("title")
	SELECT_MUSIC_QUICK_OUT=true
	local top=SCREENMAN:GetTopScreen()
	top:SetNextScreenName("ScreenSelectLevel")
	top:StartTransitioningScreen("SM_GoToNextScreen")
	return true
end
