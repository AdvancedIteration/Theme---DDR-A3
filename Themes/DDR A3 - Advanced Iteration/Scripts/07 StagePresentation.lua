-- A3 / EXTENDED automatic backgrounds. Keep the original stage table intact
-- for STANDARD, manual choices, unrelated mixes and missing installations.
-- Rows use the two trailing path components, not a particular drive/Songs root.
local entries = {}
local function key(s)
    return (s:lower():gsub("%s+",""):gsub("（","("):gsub("）",")"):gsub("～","~")
        :gsub("…","..."):gsub("“",'"'):gsub("”",'"'))
end
local function stem(file)
    return (file:match("([^/\\]+)%.[^%.]+$") or ""):lower()
end
local function add(kind, folder, title, artist, audio, file, beat, stage, romanTitle, romanArtist)
    entries[folder:lower()] = {
        kind=kind, title=key(title), artist=key(artist), audio=key(stem(audio)),
        file=file, beat=beat, stage=stage,
        romanTitle=romanTitle and key(romanTitle), romanArtist=romanArtist and key(romanArtist)
    }
end

-- Stage rows give the assigned stage. Movie rows keep the previous stage
-- as fallback when a translated title cannot be found in StagesManager.
add('stage', '02 - DDR 2ndMIX/MAKE IT BETTER (So-REAL Mix)', 'MAKE IT BETTER (So-REAL Mix)', 'mitsu-O!SUMMER', 'MAKE IT BETTER (So-REAL Mix).ogg', '', nil, '(X) DANCING RAYS')
add('stage', '02 - DDR 2ndMIX/PUT YOUR FAITH IN ME (Jazzy Groove)', 'PUT YOUR FAITH IN ME (Jazzy Groove)', 'UZI-LAY', 'PUT YOUR FAITH IN ME (Jazzy Groove).ogg', '', nil, '(X) DANCING RAYS')
add('stage', '11 - DDR X/Inspiration', 'Inspiration', 'DKC Crew', 'Inspiration.ogg', '', nil, '(X) CRYSTALDIUM')
add('stage', '11 - DDR X/On The Break', 'On The Break', 'Darwin', 'On The Break.ogg', '', nil, '(X2) CYBER')
add('stage', '11 - DDR X/Tracers (4Beat Remix)', 'Tracers (4Beat Remix)', 'Ruffage & Size', 'Tracers (4Beat Remix).ogg', '', nil, '(X) CRYSTALDIUM')
add('stage', '11 - DDR X/Trigger', 'Trigger', 'sonic-coll.', 'Trigger.ogg', '', nil, '(X) CRYSTALDIUM')
add('stage', '16 - DDR A/Determination', 'Determination', '柊木りお', 'Determination.ogg', '', nil, '(X) DAWN STREETS', nil, 'Rio Hiiragi')
add('stage', '11 - DDR X/puzzle', 'puzzle', '日本少年', 'puzzle.ogg', '', nil, '(X) CRYSTALDIUM', nil, 'NIPPON SHONEN')
add('stage', '11 - DDR X/SEKAI HA ODORU', '世界は踊る', 'BREAKERZ', 'SEKAI HA ODORU.ogg', '', nil, '(X) CRYSTALDIUM', 'SEKAI HA ODORU')
add('stage', '01 - DDR 1st/MAKE IT BETTER', 'MAKE IT BETTER', 'mitsu-o!', 'MAKE IT BETTER.ogg', '', nil, '(X) DANCING RAYS')
add('stage', '02 - DDR 2ndMIX/SP-TRIP MACHINE~JUNGLE MIX~', 'SP-TRIP MACHINE~JUNGLE MIX~', 'DE-SIRE', 'SP-TRIP MACHINE~JUNGLE MIX~.ogg', '', nil, '(X) CRYSTALDIUM')
add('stage', '12 - DDR X2/Leaving', 'Leaving...', 'seiya-murai meets "eimy"', 'Leaving....ogg', '', nil, '(X2) MOVIE WHITE')
add('stage', '12 - DDR X2/roppongi EVOLVED ver. D', 'roppongi EVOLVED ver.D', 'TAG underground', 'roppongi EVOLVED ver.D.ogg', '', nil, '(X2) MOVIE WHITE')

-- Confirmed full-screen movies, including the two X3 conversions.
add('movie', '02 - DDR 2ndMIX/BRILLIANT 2U', 'BRILLIANT 2U', 'NAOKI', 'BRILLIANT 2U.ogg', 'BRILLIANT 2U.avi', 0, '(X2) CYBER')
add('movie', '04 - DDR 4thMIX/BURNIN\' THE FLOOR', 'BURNIN\' THE FLOOR', 'NAOKI', 'BURNIN\' THE FLOOR.ogg', 'BURNIN\' THE FLOOR.avi', 3.75, '(X2) CLUB')
add('movie', '05 - DDR 5thMIX/AFRONOVA PRIMEVAL', 'AFRONOVA PRIMEVAL', '8 bit', 'AFRONOVA PRIMEVAL.ogg', 'AFRONOVA PRIMEVAL.avi', 3.75, '(X) BOOM BOOM BOOM')
add('movie', '07 - DDR MAX2/BRILLIANT 2U(K.O.G G3 MIX)', 'BRILLIANT 2U(K.O.G G3 MIX)', 'NAOKI', 'BRILLIANT 2U(K.O.G G3 MIX).ogg', 'BRILLIANT 2U(K.O.G G3 MIX).avi', 3.75, '(X2) CYBER')
add('movie', '07 - DDR MAX2/SEXY PLANET(FROM NONSTOP MEGAMIX)', 'SEXY PLANET(FROM NONSTOP MEGAMIX)', 'Crystal Aliens', 'SEXY PLANET(FROM NONSTOP MEGAMIX).ogg', 'SEXY PLANET(FROM NONSTOP MEGAMIX).avi', 3.75, '(X) CRYSTALDIUM')
add('movie', '07 - DDR MAX2/Sweet Sweet Love Magic', 'Sweet Sweet ♥ Magic', 'jun', 'Sweet Sweet Love Magic.ogg', 'Sweet Sweet Love Magic.avi', 3.75, '(X) LOVE SWEETS')
add('movie', '08 - DDR EXTREME/1998', '1998', 'NAOKI', '1998.ogg', '1998.avi', 0, '(X2) CYBER')
add('movie', '08 - DDR EXTREME/air', 'air', 'DJ SIMON', 'air.ogg', 'air.avi', 0, '(X) CRYSTALDIUM')
add('movie', '08 - DDR EXTREME/bag', 'bag', 'RevenG', 'bag.ogg', 'bag.avi', 0, '(X2) CYBER')
add('movie', '08 - DDR EXTREME/BE LOVIN', 'BE LOVIN', 'D-Crew', 'BE LOVIN.ogg', 'BE LOVIN.avi', 3.5, '(X2) CYBER')
add('movie', '08 - DDR EXTREME/Colors ~for EXTREME~', 'Colors ～for EXTREME～', 'dj TAKA', 'Colors ~for EXTREME~.ogg', 'Colors ~for EXTREME~.avi', 0, '(X2) CYBER', 'Colors ~for EXTREME~')
add('movie', '08 - DDR EXTREME/DAIKENKAI', '大見解', 'Des-ROW feat. TSUBOI for ALPHA', 'DAIKENKAI.ogg', 'DAIKENKAI.avi', 0, '(X2) CYBER', 'DAIKENKAI')
add('movie', '08 - DDR EXTREME/Dance Dance Revolution', 'Dance Dance Revolution', 'DDR ALL STARS', 'Dance Dance Revolution.ogg', 'Dance Dance Revolution.avi', 0, '(X) DANCING RAYS')
add('movie', '08 - DDR EXTREME/Gamelan de Couple', 'Gamelan de Couple', 'TOMOSUKE', 'Gamelan de Couple.ogg', 'Gamelan de Couple.avi', 0, '(X2) BOOM LIGHT')
add('movie', '08 - DDR EXTREME/GRADUATION', 'GRADUATION ～それぞれの明日～', 'BeForU', 'GRADUATION.ogg', 'GRADUATION.avi', 0, '(X2) BOOM LIGHT')
add('movie', '08 - DDR EXTREME/L\'amour et la liberte(DDR Ver.)', 'L\'amour et la liberté(DDR Ver.)', 'NAOKI underground', 'L\'amour et la liberte(DDR Ver.).ogg', 'L\'amour et la liberte(DDR Ver.).avi', 0, '(X2) CYBER')
add('movie', '08 - DDR EXTREME/Miracle Moon ~L.E.D.LIGHT STYLE MIX~', 'Miracle Moon ～L.E.D.LIGHT STYLE MIX～', 'Togo Project feat.Sana', 'Miracle Moon ~L.E.D.LIGHT STYLE MIX~.ogg', 'Miracle Moon ~L.E.D.LIGHT STYLE MIX~.avi', 0, '(X) DANCING RAYS', 'Miracle Moon ~L.E.D.LIGHT STYLE MIX~')
add('movie', '08 - DDR EXTREME/PARANOIA survivor', 'PARANOIA survivor', '270', 'PARANOIA survivor.ogg', 'PARANOIA survivor.avi', 0, '(X) BOOM BOOM BOOM')
add('movie', '08 - DDR EXTREME/SAKURA', '桜', 'RevenG', 'SAKURA.ogg', 'SAKURA.avi', 0, '(X) CRYSTALDIUM', 'SAKURA')
add('movie', '08 - DDR EXTREME/sync (EXTREME version)', 'sync (EXTREME version)', 'OutPhase', 'sync (EXTREME version).ogg', 'sync (EXTREME version).avi', 0, '(X2) CYBER')
add('movie', '08 - DDR EXTREME/Twin Bee -Generation X-', 'Twin Bee -Generation X-', 'FinalOffset', 'Twin Bee -Generation X-.ogg', 'Twin Bee -Generation X-.avi', 0, '(X2) CYBER')
add('movie', '09 - DDR SuperNOVA/Baile Le Samba', 'Baile Le Samba', 'Big Idea', 'Baile Le Samba.ogg', 'Baile Le Samba.avi', 0, '(X) DANCING RAYS')
add('movie', '09 - DDR SuperNOVA/DoLL', 'DoLL', 'TЁЯRA', 'DoLL.ogg', 'DoLL.avi', 0, '(X) DANCING RAYS')
add('movie', '09 - DDR SuperNOVA/INSIDE YOUR HEART', 'INSIDE YOUR HEART', 'AKIRA YAMAOKA', 'INSIDE YOUR HEART.ogg', 'INSIDE YOUR HEART.avi', 5, '(X2) CYBER')
add('movie', '09 - DDR SuperNOVA/KEEP ON MOVIN\' ~DMX MIX~', 'KEEP ON MOVIN\' ～DMX MIX～', 'N.M.R-typeG', 'KEEP ON MOVIN\' ~DMX MIX~.ogg', 'KEEP ON MOVIN\' ~DMX MIX~.avi', 0, '(X2) BOOM LIGHT')
add('movie', '09 - DDR SuperNOVA/MARIA(I believe...)', 'MARIA(I believe...)', 'NAOKI feat. PAULA TERRY', 'MARIA(I believe...).ogg', 'MARIA(I believe...).avi', 7, '(X2) CYBER')
add('movie', '09 - DDR SuperNOVA/PASSION OF LOVE', 'PASSION OF LOVE', 'NAOKI feat. PAULA TERRY', 'PASSION OF LOVE.ogg', 'PASSION OF LOVE.avi', 7.5, '(X) BOOM BOOM BOOM')
add('movie', '09 - DDR SuperNOVA/SEDUCTION', 'SEDUCTION', 'nc ft. FINALFORCE', 'SEDUCTION.ogg', 'SEDUCTION.avi', 4.5, '(X2) CYBER')
add('movie', '09 - DDR SuperNOVA/un deux trois', 'un deux trois', 'SDMS', 'un deux trois.ogg', 'un deux trois.avi', 4, '(X2) CYBER')
add('movie', '10 - DDR SuperNOVA2/Freeway Shuffle', 'Freeway Shuffle', 'dj TAKA', 'Freeway Shuffle.ogg', 'Freeway Shuffle.avi', 0, '(X) CRYSTALDIUM')
add('movie', '10 - DDR SuperNOVA2/PARANOiA ~HADES~', 'PARANOiA ～HADES～', 'αTYPE-300', 'PARANOiA ~HADES~.ogg', 'PARANOiA ~HADES~.avi', 0, '(A) BOOM DARK')
add('movie', '10 - DDR SuperNOVA2/STARS (Re-tuned by HAL) - DDR EDITION -', 'STARS☆☆☆（Re-tuned by HΛL） - DDR EDITION -', 'TЁЯRA', 'STARS(Re-tuned by HAL) - DDR EDITION -.ogg', 'STARS(Re-tuned by HAL) - DDR EDITION -.avi', 0, '(X) BOOM BOOM BOOM')
add('movie', '10 - DDR SuperNOVA2/TRIP MACHINE PhoeniX', 'TRIP MACHINE PhoeniX', 'DE-SIRE改', 'TRIP MACHINE PhoeniX.ogg', 'TRIP MACHINE PhoeniX.avi', 0, '(A) BOOM DARK', nil, 'DE-SIRE alterative')
add('movie', '10 - DDR SuperNOVA2/Unreal', 'Unreal', 'Black Rose Garden', 'Unreal.ogg', 'Unreal.avi', 0, '(X2) CYBER')
add('movie', '11 - DDR X/Flourish', 'Flourish', 'sonic-coll. feat. frances maya', 'Flourish.ogg', 'Flourish.avi', 0, '(X) DANCING RAYS')
add('movie', '11 - DDR X/Horatio', 'Horatio', 'OR-IF-IS', 'Horatio.ogg', 'Horatio.avi', 0, '(X) BOOM BOOM BOOM')
add('movie', '11 - DDR X/on the bounce', 'on the bounce', 'neuras', 'on the bounce.ogg', 'on the bounce.avi', 0, '(X) CRYSTALDIUM')
add('movie', '12 - DDR X2/Dazzlin\' Darlin', 'Dazzlin\' Darlin', 'HHH', 'Dazzlin\' Darlin.ogg', 'Dazzlin\' Darlin.avi', 0, '(X2) BOOM LIGHT')
add('movie', '12 - DDR X2/deltaMAX', 'ΔMAX', 'DM Ashura', 'deltaMAX.ogg', 'deltaMAX.avi', 0, '(X2) CYBER', 'deltaMAX')
add('movie', '12 - DDR X2/DROP', 'DROP', 'dj TAKA feat.Kanako Hoshino', 'DROP.ogg', 'DROP.avi', 0, '(X2) BOOM LIGHT')
add('movie', '12 - DDR X2/going up', 'going up', 'colors', 'going up.ogg', 'going up.avi', 0, '(X) BOOM BOOM BOOM')
add('movie', '13 - DDR X3 VS 2ndMIX/PARANOiA Revolution', 'PARANOiA Revolution', 'CLIMAX of MAXX 360', 'PARANOiA Revolution.ogg', 'PARANOiA Revolution.avi', 0, '(X2) MOVIE BLACK')
add('movie', '13 - DDR X3 VS 2ndMIX/TRIP MACHINE EVOLUTION', 'TRIP MACHINE EVOLUTION', 'DE-JAVU', 'TRIP MACHINE EVOLUTION.ogg', 'TRIP MACHINE EVOLUTION.avi', 0, '(X2) MOVIE BLACK')
add('movie', '14 - DDR 2013/Chikuwa parfait da yo CKP', 'ちくわパフェだよ☆CKP', '日向美ビタースイーツ♪', 'Chikuwa parfait da yo CKP.ogg', 'Chikuwa parfait da yo CKP.avi', 0, '(X) LOVE SWEETS', 'Chikuwa parfait da yo☆CKP', 'Hinatabi Bittersweets♪')
add('movie', '14 - DDR 2013/Nagisa no koakuma lovely~radio', '†渚の小悪魔ラヴリィ～レイディオ†', '夏色ビキニのPrim', 'Nagisa no koakuma lovely~radio.ogg', 'Nagisa no koakuma lovely~radio.avi', 0, '(X) DANCING RAYS', 'Nagisa no koakuma lovely~radio', 'Natsuiro Bikini no Prim')
add('movie', '14 - DDR 2013/Rin to shite saku hana no gotoku ~HinaBitter edition~', '凛として咲く花の如く～ひなビタ♪edition～', '日向美ビタースイーツ♪', 'Rin to shite saku hana no gotoku ~HinaBitter edition~.ogg', 'Rin to shite saku hana no gotoku ~HinaBitter edition~.avi', 0, '(X) LOVE SWEETS', 'Rin to shite saku hana no gotoku ~HinaBitter edition~', 'Hinatabi Bittersweets')
add('movie', '14 - DDR 2013/The Island Song', 'The Island Song', 'TAG feat. Eric Anthony', 'The Island Song.ogg', 'The Island Song.avi', 0, '(X) DANCING RAYS')
add('movie', '15 - DDR 2014/Ayakashi kakushi', '妖隠し -あやかしかくし-', 'DJ TOTTO feat.3L', 'Ayakashi kakushi.ogg', 'Ayakashi kakushi.avi', 0, '(2014) BOOM DARK', 'Ayakashi kakushi')
add('movie', '15 - DDR 2014/Chocolate Smile', 'チョコレートスマイル', '日向美ビタースイーツ♪ & ここなつ', 'Chocolate Smile.ogg', 'Chocolate Smile.avi', 0, '(X) LOVE SWEETS', 'Chocolate Smile', 'Hinatabi Bittersweets♪ & KokoNatsu')
add('movie', '15 - DDR 2014/Homeneko sensation', 'ホメ猫☆センセーション', 'P*Light feat. mow*2', 'Homeneko sensation.ogg', 'Homeneko sensation.avi', -1, '(X) LOVE SWEETS', 'Homeneko☆sensation')
add('movie', '15 - DDR 2014/Scarlet Moon', 'Scarlet Moon', 'REDALiCE feat. Ayumi Nomiya', 'Scarlet Moon.ogg', 'Scarlet Moon.avi', 0, '(X) DANCING RAYS')
add('movie', '15 - DDR 2014/Shikkoku no Special Princess Sundae', '漆黒のスペシャルプリンセスサンデー', '日向美ビタースイーツ♪', 'Shikkoku no Special Princess Sundae.ogg', 'Shikkoku no special princess sundae.avi', 0, '(X) BOOM BOOM BOOM', 'Shikkoku no Special Princess Sundae', 'Hinatabi Bitter Sweets♪')
add('movie', '15 - DDR 2014/SUMMER DIARY -DDR mix-', '夏色DIARY -DDR mix-', '猫叉王子 feat. TAG', 'SUMMER DIARY -DDR mix-.ogg', 'SUMMER DIARY -DDR mix-.avi', 0, '(X) BOOM BOOM BOOM', 'SUMMER DIARY -DDR mix-', 'Nekomata Ouji feat. TAG')
add('movie', '16 - DDR A/ACE FOR ACES', 'ACE FOR ACES', 'TAG×U1', 'ACE FOR ACES.ogg', 'ACE FOR ACES.avi', 0, '(X) BOOM BOOM BOOM')
add('movie', '16 - DDR A/Electric Dance System Music', 'Electric Dance System Music', 'U1 overground', 'Electric Dance System Music.ogg', 'Electric Dance System Music.avi', 0, '(X2) CYBER')
add('movie', '16 - DDR A/Shiawase ni nareru kakushi command ga arurashii', '幸せになれる隠しコマンドがあるらしい', 'うたたP feat. 結月ゆかり', 'Shiawase ni nareru kakushi command ga arurashii.ogg', 'Shiawase ni nareru kakushi command ga arurashii.avi', 0, '(X) BOOM BOOM BOOM', 'Shiawase ni nareru kakushi command ga arurashii', 'UtataP feat. Yuzuki Yukari')
add('movie', '17 - DDR A20/50th Memorial Songs -Beginning Story-', '50th Memorial Songs -Beginning Story-', 'BEMANI Sound Team', '50th Memorial Songs -Beginning Story-.ogg', '50th Memorial Songs -Beginning Story-.avi', 0, '(A) BOOM RED')
add('movie', '17 - DDR A20/50th Memorial Songs -The BEMANI History-', '50th Memorial Songs -The BEMANI History-', 'BEMANI Sound Team', '50th Memorial Songs -The BEMANI History-.ogg', '50th Memorial Songs -The BEMANI History-.avi', 0, '(X2) CYBER')
add('movie', '17 - DDR A20/Love kira splash', 'ラブキラ☆スプラッシュ', 'BEMANI Sound Team "Sota F." feat.いちか', 'Love kira splash.ogg', 'Love kira splash.avi', 0, '(X) LOVE SWEETS', 'Love kira splash', 'BEMANI Sound Team "Sota F." feat. Ichika')
add('movie', '17 - DDR A20/The History of the Future', 'The History of the Future', 'BEMANI Sound Team"U1×TAG"', 'The History of the Future.ogg', 'The History of the Future.avi', 0, '(A) BOOM BLUE')
add('movie', '18 - DDR A20 PLUS/Jetcoaster Windy', 'Jetcoaster Windy', 'BEMANI Sound Team "dj TAKA" feat.のの', 'Jetcoaster Windy.ogg', 'Jetcoaster Windy.avi', 0, '(X) LOVE SWEETS', nil, 'BEMANI Sound Team "dj TAKA" feat. Nono')
add('movie', '18 - DDR A20 PLUS/Koko kara yoroshiku daisakusen 143', 'ここからよろしく大作戦143', 'BEMANI Sound Team "あさき隊"', 'Koko kara yoroshiku daisakusen 143.ogg', 'Koko kara yoroshiku daisakusen 143.avi', 0, '(X) BOOM BOOM BOOM', 'Koko kara yoroshiku daisakusen 143', 'BEMANI Sound Team "Asaki-tai"')
add('movie', '18 - DDR A20 PLUS/Sparkle Smilin\'', 'Sparkle Smilin\'', 'BEMANI Sound Team "Qrispy Joybox" feat.いちか', 'Sparkle Smilin\'.ogg', 'Sparkle Smilin\'.avi', 0, '(X2) BOOM LIGHT', nil, 'BEMANI Sound Team "Qrispy Joybox" feat. Ichika')
add('movie', '20 - DDR A3/Look at the Sky', 'Look at the Sky', 'Porter Robinson', 'Look at the Sky.ogg', 'Look at the Sky.avi', 0, '(X) DANCING RAYS')
add('movie', '20 - DDR A3/MEGALOVANIA', 'MEGALOVANIA', 'Toby Fox', 'MEGALOVANIA.ogg', 'MEGALOVANIA.avi', 0, '(X2) CYBER')
add('movie', '20 - DDR A3/Musician', 'Musician', 'Porter Robinson', 'Musician.ogg', 'Musician.avi', 0, '(X) CRYSTALDIUM')
add('movie', '20 - DDR A3/Renaikansoku -2021 manatsu no ending ver.-', '恋愛観測 -2021真夏のエンディング ver.-', '2021真夏のSingers', 'Renaikansoku -2021 manatsu no ending ver.-.ogg', 'Renaikansoku -2021 manatsu no ending ver.-.avi', 0, '(X2) BOOM LIGHT', 'Renaikansoku -2021 manatsu no ending ver.-', '2021 manatsu no Singers')
add('movie', '20 - DDR A3/Something Comforting', 'Something Comforting', 'Porter Robinson', 'Something Comforting.ogg', 'Something Comforting.avi', 0, '(X2) CLUB')
add('movie', '11 - DDR X/Here It Goes Again', 'Here It Goes Again', 'OK Go', 'Here It Goes Again.ogg', 'Here It Goes Again.avi', 0, '(X) DANCING RAYS')
add('movie', '11 - DDR X/Put \'Em Up', 'Put \'Em Up', 'Edun', 'Put \'Em Up.ogg', 'Put \'Em Up.avi', 0, '(X) DANCING RAYS')
add('movie', '11 - DDR X/Tabibito', '旅人', '高杉さと美', 'Tabibito.ogg', 'Tabibito.avi', 0, '(X2) BOOM LIGHT', 'Tabibito', 'Satomi Takasugi')
add('movie', '12 - DDR X2/Be your wings', 'Be your wings', 'GIRL NEXT DOOR', 'Be your wings.ogg', 'Be Your Wings.avi', 0, '(X) DANCING RAYS')
add('movie', '12 - DDR X2/Everytime We Touch', 'Everytime We Touch', 'Cascada', 'Everytime We Touch.ogg', 'Everytime We Touch.avi', 0, '(X2) CLUB')
add('movie', '12 - DDR X2/EZ DO DANCE', 'EZ DO DANCE', 'TRF', 'EZ DO DANCE.ogg', 'EZ DO DANCE.avi', 0, '(X) DANCING RAYS')
add('movie', '12 - DDR X2/Hide-away', 'Hide-away', 'AAA', 'Hide-away.ogg', 'Hide-away.avi', 0, '(X) DANCING RAYS')
add('movie', '12 - DDR X2/only my railgun', 'only my railgun', 'fripSide', 'only my railgun.ogg', 'only my railgun.avi', 0, '(X) CRYSTALDIUM')
add('movie', '12 - DDR X2/Super Driver', 'Super Driver', '平野綾', 'Super Driver.ogg', 'Super Driver.avi', 0, '(X2) CYBER', nil, 'Aya Hirano')
add('movie', '12 - DDR X2/TENSHI', 'TENSHI', 'GOURYELLA', 'TENSHI.ogg', 'TENSHI.avi', 0, '(X2) CYBER')
add('movie', '12 - DDR X2/Time After Time', 'Time After Time', 'Novaspace', 'Time After Time.ogg', 'Time After Time.avi', 0, '(X) DANCING RAYS')
add('movie', '13 - DDR X3 VS 2ndMIX/Memeshikute', '女々しくて', 'ゴールデンボンバー', 'Memeshikute.ogg', 'Memeshikute.avi', 0, '(X) DANCING RAYS', 'Memeshikute', 'Golden Bomber')
add('movie', '16 - DDR A/39', '39', 'sasakure.UK×DECO*27', '39.ogg', '39.avi', 0, '(X2) BOOM LIGHT')
add('movie', '16 - DDR A/Arifureta sekai seifuku', 'ありふれたせかいせいふく', 'ピノキオピー', 'Arifureta sekai seifuku.ogg', 'Arifureta sekai seifuku.avi', 0, '(X) BOOM BOOM BOOM', 'Arifureta sekai seifuku', 'PinocchioP')
add('movie', '16 - DDR A/Happy', 'Happy', 'Pharrell Williams', 'Happy.ogg', 'Happy.avi', 0, '(X) BOOM BOOM BOOM')
add('movie', '16 - DDR A/Hello, planet', '*ハロー、プラネット。', 'sasakure.UK', 'Hello, planet.ogg', 'Hello, planet.avi', 0, '(X2) CLUB', 'Hello, planet.')
add('movie', '16 - DDR A/Houkago stride', '放課後ストライド', 'Last Note.', 'Houkago stride.ogg', 'Houkago stride.avi', 0, '(X2) BOOM LIGHT', 'Houkago stride')
add('movie', '16 - DDR A/I Want You To Know', 'I Want You To Know', 'Zedd feat. Selena Gomez', 'I Want You To Know.ogg', 'I Want You To Know.avi', 0, '(X) CRYSTALDIUM')
add('movie', '16 - DDR A/Mousou zei', '妄想税', 'DECO*27', 'Mousou zei.ogg', 'Mousou zei.avi', 0, '(X2) CYBER', 'Mousou zei')
add('movie', '16 - DDR A/Rinnetensei', '輪廻転生', 'まふまふ', 'Rinnetensei.ogg', 'Rinnetensei.avi', 0, '(A) BOOM DARK', 'Rinnetensei', 'Mafumafu')
add('movie', '16 - DDR A/SLoWMoTIoN', 'すろぉもぉしょん', 'ピノキオピー', 'SLoWMoTIoN.ogg', 'SLoWMoTIoN.avi', 0, '(X) CRYSTALDIUM', 'SLoWMoTIoN', 'PinocchioP')
add('movie', '16 - DDR A/Wake Me Up', 'Wake Me Up', 'Avicii', 'Wake Me Up.ogg', 'Wake Me Up.avi', 0, '(X) BOOM BOOM BOOM')
add('movie', '16 - DDR A/Youkoso Japari Park e', 'ようこそジャパリパークへ', 'どうぶつビスケッツ×PPP', 'Youkoso Japari Park e.ogg', 'Youkoso Japari Park e.avi', 0, '(X2) BOOM LIGHT', 'Youkoso Japari Park e', 'Doubutsu biscuits×PPP')
add('movie', '17 - DDR A20/The Light', 'The Light', 'W&W ft. Kizuna AI', 'The Light.ogg', 'The Light.avi', 0, '(X2) CYBER')

-- Entire performance is in the video. No stage-to-video transition.
add('movie', '12 - DDR X2/She is my wife', 'She is my wife', 'SUPER STAR 満-MITSURU-', 'She is my wife.ogg', 'She is my wife.avi', 0, '(X2) BOOM LIGHT', nil, 'SUPER STAR -MITSURU-')

local function matches(value, native, translit)
    local k = key(value or "")
    return k == native or k == translit
end

function A3StagePresentation(song)
    if not song or not song.GetSongDir then return end
    local folder = (song:GetSongDir() or ""):gsub("\\","/"):match("([^/]+/[^/]+)/?$")
    local row = folder and entries[folder:lower()]
    if not row or not matches(song:GetDisplayFullTitle(),row.title,row.romanTitle)
        or not matches(song:GetDisplayArtist(),row.artist,row.romanArtist) then return end
    if song.GetMusicPath then
        local music = key(stem(song:GetMusicPath() or ""))
        if music ~= "" and music ~= row.audio and not (row.title=="leaving..." and music=="leaving") then return end
    end
    if GetUserPref("OptionRowGameplayBackground") ~= "DanceStages" or A3DanceStageMode()=="STANDARD"
        or (type(IsLessonByDJ)=="function" and IsLessonByDJ()) then return end
    local choice = tostring(GetUserPref("SelectDanceStage") or "DEFAULT"):upper()
    if choice=="NONE" or choice=="OFF" then return end
    if choice~="DEFAULT" and choice~="" and not GAMESTATE:IsDemonstration() then return end
    return row
end

-- MOVIE WHITE looks up the video by the *resolved* music filename. In
-- mixed .sm/.ssc sets Leaving.ogg and Leaving....ogg can point to the
-- same song with only one movie. Never borrow the Chinese edit's file.
function A3StageMovieAlias(song)
    local path = song and song:GetMusicPath()
    local name = path and stem(path)
    if name~="leaving..." and name~="leaving" then return end
    local row = A3StagePresentation(song)
    if row and row.title=="leaving..." then
        local file = song:GetSongDir()..(name=="leaving..." and "Leaving.avi" or "Leaving....avi")
        if FILEMAN:DoesFileExist(file) then return file end
    end
end
