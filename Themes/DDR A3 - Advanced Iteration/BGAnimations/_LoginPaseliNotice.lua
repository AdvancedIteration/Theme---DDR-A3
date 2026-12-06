-- One independent notice for each logged-in player. The sprite is already localized.
local pn = ...
local lang = Language()
local suffix = lang == 'jp_' and 'ja' or (lang == 'kor_' and 'ko' or 'en')
return Def.ActorFrame {
    Name = 'PaseliNotice' .. ToEnumShortString(pn),
    InitCommand = function(s)
        s:xy(SCREEN_CENTER_X + (pn == PLAYER_1 and -214 or 214), SCREEN_CENTER_Y + 15)
            :draworder(400):zoomx(0.667 * 0.667):zoomy(0):visible(false)
    end,
    LoginPaseliNoticeMessageCommand = function(s, p)
        if not p or p.Player ~= pn then return end
        s:GetChild('AppearSound'):play()
        s:stoptweening():visible(true):zoomy(0)
            :linear(0.175):zoomy(0.667 * 0.667):sleep(2.5)
            :linear(0.1):zoomy(0):queuecommand('NoticeHidden')
    end,
    NoticeHiddenCommand = function(s) s:visible(false) end,
    OffCommand = function(s) s:stoptweening():zoomy(0):visible(false) end,
    Def.Sprite { Texture = THEME:GetPathG('', 'DDRRegister/paseli_notice_' .. suffix .. '.png') },
    Def.Sound { Name = 'AppearSound', File = THEME:GetPathS('', 'Profile Start.ogg'), SupportPan = true },
}
