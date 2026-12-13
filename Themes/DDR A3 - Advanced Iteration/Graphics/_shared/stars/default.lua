local Player = ...
local t = Def.ActorFrame{};

local x_positions = { -100.5, -75.5, -50.5, -25.5, 0.5, 25.5, 50.5, 75.5, 100.5 }

local function GetStarCount(pn)
	if not pn then return 0 end
	if type(GetPlayerStarCount) == "function" then
		return GetPlayerStarCount(pn) or 0
	elseif type(LoadDDRProfileData) == "function" then
		local pData = LoadDDRProfileData(pn)
		return tonumber(pData and pData.Star) or 0
	end
	return 0
end

local starsGroup = Def.ActorFrame{
	Name = "StarsGroup",
	InitCommand = function(s)
		s:visible(true)
	end,
	OnCommand = function(s)
		s:playcommand("Refresh")
	end,
	RefreshCommand = function(s, params)
		local count = 0
		if params and params.Star then
			count = tonumber(params.Star) or 0
		else
			count = GetStarCount(Player)
		end
		
		for i = 1, 9 do
			local baseStar = s:GetChild("Star_" .. i)
			local flashStar = s:GetChild("StarFlash_" .. i)
			local isVisible = (i <= count)
			if baseStar then
				baseStar:visible(isVisible)
			end
			if flashStar then
				flashStar:visible(isVisible)
			end
		end
	end,
	SetProfileDataMessageCommand = function(s, params)
		if params and params.Player == Player then
			s:playcommand("Refresh", params)
		end
	end,
}

starsGroup[#starsGroup+1] = LoadActor(Model().."nine")..{
	InitCommand = function(s) s:zoom(1):y(-1) end,
}

for i = 1, 9 do
	local xPos = x_positions[i]


	starsGroup[#starsGroup+1] = DDRStarVisual(THEME:GetPathG("", "_shared/stars/star"))..{
		Name = "StarFlash_" .. i,
		InitCommand = function(s)
			s:x(xPos)
			 :zoom(1.12)
			 :diffusealpha(1)
			 :visible(false)
			 :diffuseramp()
			 :effectcolor1(color("1,.95,.025,.35"))
			 :effectcolor2(color("1,.95,.025,.85"))
			 :effectperiod(0.70)
		end,
	}
	starsGroup[#starsGroup+1] = DDRStarVisual(THEME:GetPathG("", "_shared/stars/star"))..{
		Name = "Star_" .. i,
		InitCommand = function(s)
			s:x(xPos):diffusealpha(1):visible(false)
		end,
	}

end

t[#t+1] = starsGroup

return t