local pn = ...
local player = ToEnumShortString(pn)

-- DDR SELECTION 1st-5th のオプション制限中は、オプション画面の値ではなく**プレーで実際に効いている値**を出す
-- (2026-09-22 ユーザー指定: 等倍なのに x2.5 と出ていた)。速度はプレー中の左右キーの値(無ければ x1)、
-- 動き方 / 見え方 / ステップゾーン / スクロールはアイコンなし(= NORMAL / VISIBLE / ON / NORMAL)。
local function SelLocked()
	return type(DDRSelectionOptionLock) == "function" and DDRSelectionOptionLock()
end

return Def.ActorFrame {
	-- Speed
	Def.ActorFrame{
		OnCommand=function(s) s:x(-186) end,
		PlayerJoinedMessageCommand=function(self, params)
			if params.Player == pn then
				self:playcommand("On");
			end;
		end;
		CodeMessageCommand=function(self, params)
			if params.PlayerNumber == pn then
				self:queuecommand("On");
			end;
		end;
		Def.Sprite{
			Texture=THEME:GetPathG("","OptionIcon/"..player.."/Speed"),
		};
		Def.BitmapText{
			Font="_arial black 28px",
			OnCommand=function(self)
				self:y(1):zoomx(0.78):zoomy(0.74):maxwidth(34)
				if SelLocked() then
					local x = (type(DDRSELECTION_PLAY_XMOD) == "table" and DDRSELECTION_PLAY_XMOD[pn]) or 1
					self:settext("x" .. string.format("%g", x))
					return
				end
				self:settext("x"..GAMESTATE:GetPlayerState(pn):GetPlayerOptions("ModsLevel_Preferred"):ScrollSpeed());
			end;	
		};
	};
	-- Boost
	Def.Sprite {
		InitCommand=function(self)
			self:x(-153);
			if SelLocked() then return end
			if GAMESTATE:GetPlayerState(pn):GetPlayerOptions('ModsLevel_Current'):Boost() == 1 then
				self:Load(THEME:GetPathG("","OptionIcon/"..player.."/Boost/Boost.png"));
			elseif GAMESTATE:GetPlayerState(pn):GetPlayerOptions('ModsLevel_Current'):Brake() == 1 then
				self:Load(THEME:GetPathG("","OptionIcon/"..player.."/Boost/Brake.png"));
			elseif GAMESTATE:GetPlayerState(pn):GetPlayerOptions('ModsLevel_Current'):Wave() == 1 then
				self:Load(THEME:GetPathG("","OptionIcon/"..player.."/Boost/Wave.png"));
			end;
		end;
		PlayerJoinedMessageCommand=function(self, params)
			if params.Player == pn then
				self:playcommand("Init");
			end;
		end;
	};
	-- Appearance
	Def.Sprite {
		InitCommand=function(self)
			self:x(-119);
			if SelLocked() then self:Load(THEME:GetPathG("","OptionIcon/"..player.."/Off.png")); return end
			local PlayerUID = PROFILEMAN:GetProfile(pn):GetGUID()
			local MyValue = ReadOrCreateAppearancePlusValueForPlayer(PlayerUID,MyValue);
			if MyValue == "Visible" then
				self:Load(THEME:GetPathG("","OptionIcon/"..player.."/Off.png"));
			elseif MyValue == "Hidden" then
				self:Load(THEME:GetPathG("","OptionIcon/"..player.."/Appearance/Hidden.png"));
			elseif MyValue == "Sudden" then
				self:Load(THEME:GetPathG("","OptionIcon/"..player.."/Appearance/Sudden.png"));
			elseif MyValue == "Stealth" then
				self:Load(THEME:GetPathG("","OptionIcon/"..player.."/Appearance/Stealth.png"));
			elseif MyValue == "Hidden+" then
				self:Load(THEME:GetPathG("","OptionIcon/"..player.."/Appearance/HiddenPlus.png"));
			elseif MyValue == "Sudden+" then
				self:Load(THEME:GetPathG("","OptionIcon/"..player.."/Appearance/SuddenPlus.png"));
			elseif MyValue == "Hidden+&Sudden+" then
				self:Load(THEME:GetPathG("","OptionIcon/"..player.."/Appearance/HiddenSuddenPlus.png"));
			elseif MyValue == "Constant" then
				-- 旧保存値(APPEARANCE に Constant があった頃)の互換。本家では CONSTANT のアイコンは出ない。
				self:Load(THEME:GetPathG("","OptionIcon/"..player.."/Off.png"));
			end;
		end;
		PlayerJoinedMessageCommand=function(self, params)
			if params.Player == pn then
				self:playcommand("Init");
			end;
		end;
	};
	-- Turn
	Def.Sprite {
		InitCommand=function(self)
			self:x(-85);
			if GAMESTATE:GetPlayerState(pn):GetPlayerOptions('ModsLevel_Current'):Mirror() then
				self:Load(THEME:GetPathG("","OptionIcon/"..player.."/Turn/Mirror.png"));
			elseif GAMESTATE:GetPlayerState(pn):GetPlayerOptions('ModsLevel_Current'):Left() then
				self:Load(THEME:GetPathG("","OptionIcon/"..player.."/Turn/Left.png"));
			elseif GAMESTATE:GetPlayerState(pn):GetPlayerOptions('ModsLevel_Current'):Right() then
				self:Load(THEME:GetPathG("","OptionIcon/"..player.."/Turn/Right.png"));
			elseif GAMESTATE:GetPlayerState(pn):GetPlayerOptions('ModsLevel_Current'):Shuffle() then
				self:Load(THEME:GetPathG("","OptionIcon/"..player.."/Turn/Shuffle.png"));
			end;
		end;
		PlayerJoinedMessageCommand=function(self, params)
			if params.Player == pn then
				self:playcommand("Init");
			end;
		end;
	};
	-- Dark
	Def.Sprite {
		InitCommand=function(self)
			self:x(-51);
			if SelLocked() then return end
			if GAMESTATE:GetPlayerState(pn):GetPlayerOptions('ModsLevel_Current'):Dark() == 1 then
				self:Load(THEME:GetPathG("","OptionIcon/"..player.."/Dark/Off.png"));
			end;
		end;
		PlayerJoinedMessageCommand=function(self, params)
			if params.Player == pn then
				self:playcommand("Init");
			end;
		end;
	};
	-- Scroll
	Def.Sprite {
		InitCommand=function(self)
			self:x(-18);
			if SelLocked() then return end
			if GAMESTATE:GetPlayerState(pn):GetPlayerOptions('ModsLevel_Current'):Reverse() == 1 then
				self:Load(THEME:GetPathG("","OptionIcon/"..player.."/Scroll/Reverse.png"));
			end;
		end;
		PlayerJoinedMessageCommand=function(self, params)
			if params.Player == pn then
				self:playcommand("Init");
			end;
		end;
	};
	-- Arrow
	Def.Sprite {
		InitCommand=function(self)
			self:x(16);
			if not GAMESTATE:IsDemonstration() then
				if GetUserPref("NTOption")=='On' then
					self:Load(THEME:GetPathG("","OptionIcon/"..player.."/Arrow/"..GetArrowColor(pn)));
				else
					self:Load(THEME:GetPathG("","OptionIcon/"..player.."/Arrow/Note"));
				end
			end
		end;
		PlayerJoinedMessageCommand=function(self, params)
			if params.Player == pn then
				self:playcommand("Init");
			end;
		end;
	};
	-- Cut
	Def.Sprite {
		InitCommand=function(self)
			self:x(49);
			local po = GAMESTATE:GetPlayerState(pn):GetPlayerOptions('ModsLevel_Current')
			if po:Little() then
				self:Load(THEME:GetPathG("","OptionIcon/"..player.."/Cut/On1.png"));
			elseif type(Cut2Active) == "function" and Cut2Active(pn) then
				-- CUT2(2026-10-01。目印 dizzyholds。→ Scripts/07 Cut2.lua)
				self:Load(THEME:GetPathG("","OptionIcon/"..player.."/Cut/On2.png"));
			end;
		end;
		PlayerJoinedMessageCommand=function(self, params)
			if params.Player == pn then
				self:playcommand("Init");
			end;
		end;
	};
	-- Freeze arrow
	Def.Sprite {
		InitCommand=function(self)
			self:x(83);
			if GAMESTATE:GetPlayerState(pn):GetPlayerOptions('ModsLevel_Current'):NoHolds() then
				self:Load(THEME:GetPathG("","OptionIcon/"..player.."/Freeze/Off.png"));
			end;
		end;
		PlayerJoinedMessageCommand=function(self, params)
			if params.Player == pn then
				self:playcommand("Init");
			end;
		end;
	};
	-- Jump
	Def.Sprite {
		InitCommand=function(self)
			self:x(116);
			if GAMESTATE:GetPlayerState(pn):GetPlayerOptions('ModsLevel_Current'):NoJumps() then
				self:Load(THEME:GetPathG("","OptionIcon/"..player.."/Jump/On2.png"));
			end;
		end;
		PlayerJoinedMessageCommand=function(self, params)
			if params.Player == pn then
				self:playcommand("Init");
			end;
		end;
	};
	-- Risky / Flare
	Def.Sprite {
		InitCommand=function(self)
			self:x(151);
			-- FLOATING FLARE は今のレベル(Scripts/07 FloatingFlare.lua)
			local st = (type(FLOATING_STATE) == "table") and FLOATING_STATE[pn] or nil
			if st and st.level then
				self:Load(THEME:GetPathG("","OptionIcon/"..player.."/Gauge/flare"..st.level..".png"));
			elseif type(FlareModeForPlayer) == "function" and FlareModeForPlayer(pn) then
				self:Load(THEME:GetPathG("","OptionIcon/"..player.."/Gauge/flare"..FlareModeForPlayer(pn)..".png"));
			elseif table.search(GAMESTATE:GetPlayerState(pn):GetPlayerOptionsArray("ModsLevel_Preferred"), '4Lives') then			
				self:Load(THEME:GetPathG("","OptionIcon/"..player.."/Gauge/Life4.png"));
			elseif table.search(GAMESTATE:GetPlayerState(pn):GetPlayerOptionsArray("ModsLevel_Preferred"), '1Lives') then			
				self:Load(THEME:GetPathG("","OptionIcon/"..player.."/Gauge/Risky.png"));                                			
			end;
		end;
		PlayerJoinedMessageCommand=function(self, params)
			if params.Player == pn then
				self:playcommand("Init");
			end;
		end;
		-- FLOATING FLARE: 判定でレベルが変わった瞬間に差し替える(全滅 = Level nil のときはそのまま)
		FloatingLevelChangedMessageCommand=function(self, params)
			if params.Player == pn and params.Level then
				self:Load(THEME:GetPathG("","OptionIcon/"..player.."/Gauge/flare"..params.Level..".png"));
			end;
		end;
	};
};
