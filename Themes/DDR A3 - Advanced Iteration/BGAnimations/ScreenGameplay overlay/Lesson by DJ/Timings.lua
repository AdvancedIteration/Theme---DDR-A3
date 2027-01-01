-- Japanese audio, seconds. Shared across languages, cabinets and the demo prefix.
local times = {
	{5.84, 11.60}, -- intro
	{11.84, 15.75}, -- directions
	{15.86, 19.74}, -- vertical
	{19.88, 21.78}, -- follow
	{21.88, 23.80}, -- right
	{23.88, 25.80}, -- left
	{25.88, 27.80}, -- up2
	{27.88, 29.80}, -- down2
	{29.88, 33.80}, -- up3
	{33.88, 41.16}, -- hold
	{41.22, 45.27}, -- feet
	{45.32, 49.72}, -- center
	{49.82, 51.76}, -- follow
	{51.85, 53.77}, -- right
	{53.85, 55.77}, -- left
	{55.85, 57.77}, -- rl
	{57.85, 59.77}, -- lr
	{59.85, 63.77}, -- rll
	{63.85, 67.77}, -- lrr
	{67.85, 69.78}, -- focus
	{69.85, 77.48}, -- sequence
	{77.85, 79.60}, -- jump
	{79.85, 81.60}, -- jump
	{81.85, 83.67}, -- jump
	{84.30, 85.65}, -- last
	{85.85, 86.90}, -- ddr_steps
	{86.90, 87.85}, -- ddr
	{87.85, 88.90}, -- ddr_steps
	{88.90, 90.15}, -- ddr
	{92.30, 93.73}, -- again
	{93.85, 94.90}, -- ddr_steps
	{94.90, 95.85}, -- ddr
	{95.85, 96.90}, -- ddr_steps
	{96.90, 98.08}, -- ddr
}
local art = {
	play_jp_gold = {
		{"play_jp_intro", 651, 589, 494, 114},
		{"play_jp_directions", 635, 586, 460, 116},
		{"play_jp_vertical", 658, 585.5, 474, 117},
		{"play_jp_follow", 654, 605, 524, 74},
		{"play_jp_right", 646, 594.5, 134, 103},
		{"play_jp_left", 646, 594.5, 134, 103},
		{"play_jp_up2", 645, 594.5, 304, 103},
		{"play_jp_down2", 639.5, 595, 303, 104},
		{"play_jp_up3", 640, 594.5, 474, 103},
		{"play_jp_hold", 642, 595, 552, 104},
		{"play_jp_feet", 649.5, 610.5, 687, 65},
		{"play_jp_center", 638, 584, 454, 116},
		{"play_jp_follow", 654, 605, 524, 74},
		{"play_jp_right", 646, 594.5, 134, 103},
		{"play_jp_left", 646, 594.5, 134, 103},
		{"play_jp_rl", 645, 594.5, 304, 103},
		{"play_jp_lr", 645, 594.5, 304, 103},
		{"play_jp_rll", 645.5, 594.5, 473, 103},
		{"play_jp_lrr", 645, 594.5, 474, 103},
		{"play_jp_focus", 641, 605, 538, 74},
		{"play_jp_sequence", 638.5, 606, 815, 86},
		{"play_jp_jump", 645, 594.5, 358, 109},
		{"play_jp_jump", 645, 594.5, 358, 109},
		{"play_jp_jump", 645, 594.5, 358, 109},
		{"play_jp_last", 641, 610, 376, 74},
		{"play_jp_ddr_steps", 625.5, 595, 365, 104},
		{"play_jp_ddr", 641, 591.5, 368, 89},
		{"play_jp_ddr_steps", 625.5, 595, 365, 104},
		{"play_jp_ddr", 641, 591.5, 368, 89},
		{"play_jp_again", 654, 607, 214, 74},
		{"play_jp_ddr_steps", 625.5, 595, 365, 104},
		{"play_jp_ddr", 641, 591.5, 368, 89},
		{"play_jp_ddr_steps", 625.5, 595, 365, 104},
		{"play_jp_ddr", 641, 591.5, 368, 89},
	},
	play_jp_blue = {
		{"play_jp_intro", 651, 589, 494, 114},
		{"play_jp_directions", 635, 586, 460, 116},
		{"play_jp_vertical", 658, 585.5, 474, 117},
		{"play_jp_follow", 654, 605, 524, 74},
		{"play_jp_right", 646, 594.5, 134, 103},
		{"play_jp_left", 646, 594.5, 134, 103},
		{"play_jp_up2", 645, 594.5, 304, 103},
		{"play_jp_down2", 639.5, 595, 303, 104},
		{"play_jp_up3", 640, 594.5, 474, 103},
		{"play_jp_hold", 642, 595, 552, 104},
		{"play_jp_feet", 649.5, 610.5, 687, 65},
		{"play_jp_center", 638, 584, 454, 116},
		{"play_jp_follow", 654, 605, 524, 74},
		{"play_jp_right", 646, 594.5, 134, 103},
		{"play_jp_left", 646, 594.5, 134, 103},
		{"play_jp_rl", 645, 594.5, 304, 103},
		{"play_jp_lr", 645, 594.5, 304, 103},
		{"play_jp_rll", 645.5, 594.5, 473, 103},
		{"play_jp_lrr", 645, 594.5, 474, 103},
		{"play_jp_focus", 641, 605, 538, 74},
		{"play_jp_sequence", 638.5, 606, 815, 86},
		{"play_jp_jump", 645, 594.5, 358, 109},
		{"play_jp_jump", 645, 594.5, 358, 109},
		{"play_jp_jump", 645, 594.5, 358, 109},
		{"play_jp_last", 641, 610, 376, 74},
		{"play_jp_ddr_steps", 625.5, 595, 365, 104},
		{"play_jp_ddr", 641, 591.5, 368, 89},
		{"play_jp_ddr_steps", 625.5, 595, 365, 104},
		{"play_jp_ddr", 641, 591.5, 368, 89},
		{"play_jp_again", 654, 607, 214, 74},
		{"play_jp_ddr_steps", 625.5, 595, 365, 104},
		{"play_jp_ddr", 641, 591.5, 368, 89},
		{"play_jp_ddr_steps", 625.5, 595, 365, 104},
		{"play_jp_ddr", 641, 591.5, 368, 89},
	},
	play_kor_gold = {
		{"play_kor_intro", 651, 610, 596, 58},
		{"play_kor_directions", 641, 588.5, 680, 113},
		{"play_kor_vertical", 637, 609, 508, 64},
		{"play_kor_follow", 651.5, 607, 365, 66},
		{"play_kor_right", 641.5, 603, 229, 90},
		{"play_kor_left", 642, 602.5, 168, 91},
		{"play_kor_up2", 642, 602, 346, 92},
		{"play_kor_down2", 642, 602, 468, 92},
		{"play_kor_up3", 642, 602, 526, 92},
		{"play_kor_hold", 640, 591.5, 568, 107},
		{"play_kor_feet", 642.5, 612.5, 915, 61},
		{"play_kor_center", 640.5, 610, 961, 58},
		{"play_kor_follow", 651.5, 607, 365, 66},
		{"play_kor_right", 641.5, 603, 229, 90},
		{"play_kor_left", 642, 602.5, 168, 91},
		{"play_kor_rl", 642, 602.5, 408, 91},
		{"play_kor_lr", 642, 602.5, 408, 91},
		{"play_kor_rll", 641, 602.5, 726, 91},
		{"play_kor_lrr", 642, 602, 648, 92},
		{"play_kor_focus", 639.5, 607, 237, 66},
		{"play_kor_sequence", 642, 612.5, 938, 77},
		{"play_kor_jump", 639, 602, 166, 92},
		{"play_kor_jump", 639, 602, 166, 92},
		{"play_kor_jump", 639, 602, 166, 92},
		{"play_kor_last", 628.5, 610, 237, 66},
		{"play_kor_ddr_steps", 643, 594, 774, 106},
		{"play_kor_ddr", 653, 591.5, 308, 87},
		{"play_kor_ddr_steps", 643, 594, 774, 106},
		{"play_kor_ddr", 653, 591.5, 308, 87},
		{"play_kor_last", 628.5, 609, 237, 66},
		{"play_kor_ddr_steps", 643, 594, 774, 106},
		{"play_kor_ddr", 653, 591.5, 308, 87},
		{"play_kor_ddr_steps", 643, 594, 774, 106},
		{"play_kor_ddr", 653, 591.5, 308, 87},
	},
	play_kor_blue = {
		{"play_kor_intro", 651, 610, 596, 58},
		{"play_kor_directions", 641, 588.5, 680, 113},
		{"play_kor_vertical", 637, 609, 508, 64},
		{"play_kor_follow", 651.5, 607, 365, 66},
		{"play_kor_right", 641.5, 603, 229, 90},
		{"play_kor_left", 642, 602.5, 168, 91},
		{"play_kor_up2", 642, 602, 346, 92},
		{"play_kor_down2", 642, 602, 468, 92},
		{"play_kor_up3", 642, 602, 526, 92},
		{"play_kor_hold", 640, 591.5, 568, 107},
		{"play_kor_feet", 642.5, 612.5, 915, 61},
		{"play_kor_center", 640.5, 610, 961, 58},
		{"play_kor_follow", 651.5, 607, 365, 66},
		{"play_kor_right", 641.5, 603, 229, 90},
		{"play_kor_left", 642, 602.5, 168, 91},
		{"play_kor_rl", 642, 602.5, 408, 91},
		{"play_kor_lr", 642, 602.5, 408, 91},
		{"play_kor_rll", 641, 602.5, 726, 91},
		{"play_kor_lrr", 642, 602, 648, 92},
		{"play_kor_focus", 639.5, 607, 237, 66},
		{"play_kor_sequence", 642, 612.5, 938, 77},
		{"play_kor_jump", 639, 602, 166, 92},
		{"play_kor_jump", 639, 602, 166, 92},
		{"play_kor_jump", 639, 602, 166, 92},
		{"play_kor_last", 628.5, 610, 237, 66},
		{"play_kor_ddr_steps", 643, 594, 774, 106},
		{"play_kor_ddr", 653, 591.5, 308, 87},
		{"play_kor_ddr_steps", 643, 594, 774, 106},
		{"play_kor_ddr", 653, 591.5, 308, 87},
		{"play_kor_last", 628.5, 609, 237, 66},
		{"play_kor_ddr_steps", 643, 594, 774, 106},
		{"play_kor_ddr", 653, 591.5, 308, 87},
		{"play_kor_ddr_steps", 643, 594, 774, 106},
		{"play_kor_ddr", 653, 591.5, 308, 87},
	},
	demo_jp_gold = {
		{"demo_jp_intro", 668, 573, 438, 102},
		{"demo_jp_directions", 653.5, 570.5, 409, 105},
		{"demo_jp_vertical", 673.5, 569.5, 421, 105},
		{"demo_jp_follow", 670.5, 586.5, 465, 67},
		{"demo_jp_right", 663, 577, 120, 92},
		{"demo_jp_left", 663.5, 578, 119, 92},
		{"demo_jp_up2", 663, 578, 270, 92},
		{"demo_jp_down2", 658, 578.5, 270, 93},
		{"demo_jp_up3", 658.5, 577.5, 421, 93},
		{"demo_jp_hold", 659.5, 578.5, 489, 93},
	},
	demo_jp_blue = {
		{"demo_jp_intro", 668, 573, 438, 102},
		{"demo_jp_directions", 653.5, 570.5, 409, 105},
		{"demo_jp_vertical", 673.5, 569.5, 421, 105},
		{"demo_jp_follow", 670.5, 586.5, 465, 67},
		{"demo_jp_right", 663, 577, 120, 92},
		{"demo_jp_left", 663.5, 578, 119, 92},
		{"demo_jp_up2", 663, 578, 270, 92},
		{"demo_jp_down2", 658, 578.5, 270, 93},
		{"demo_jp_up3", 658.5, 577.5, 421, 93},
		{"demo_jp_hold", 659.5, 578.5, 489, 93},
	},
	demo_kor_gold = {
		{"demo_kor_intro", 667.5, 591.5, 529, 53},
		{"demo_kor_directions", 659, 572.5, 602, 101},
		{"demo_kor_vertical", 655, 590.5, 450, 59},
		{"demo_kor_follow", 668, 589, 324, 60},
		{"demo_kor_right", 660, 585.5, 204, 81},
		{"demo_kor_left", 660, 584.5, 150, 83},
		{"demo_kor_up2", 660, 584.5, 308, 83},
		{"demo_kor_down2", 660, 584.5, 416, 83},
		{"demo_kor_up3", 660, 584.5, 466, 83},
		{"demo_kor_hold", 657.5, 575, 503, 96},
	},
	demo_kor_blue = {
		{"demo_kor_intro", 667.5, 591.5, 529, 53},
		{"demo_kor_directions", 659, 572.5, 602, 101},
		{"demo_kor_vertical", 655, 590.5, 450, 59},
		{"demo_kor_follow", 668, 589, 324, 60},
		{"demo_kor_right", 660, 585.5, 204, 81},
		{"demo_kor_left", 660, 584.5, 150, 83},
		{"demo_kor_up2", 660, 584.5, 308, 83},
		{"demo_kor_down2", 660, 584.5, 416, 83},
		{"demo_kor_up3", 660, 584.5, 466, 83},
		{"demo_kor_hold", 657.5, 575, 503, 96},
	},
}
-- English and Korean share the spoken introduction. Rejoin at RIGHT.
local spokenIntro = {
	{5.94, 10.45},
	{11.92, 16.66},
	{16.78, 19.16},
	{20.62, 21.82},
}
return function(mode, language, model, english)
	local intro=language=="en_" or language=="kor_"
	local en=language=="en_"
	local rows=en and english or art[mode.."_"..language..model:sub(1,-2)]
	local cues={}
	for i=1,mode=="demo" and 10 or #times do
		local row=rows[i]
		local timing=(intro and spokenIntro[i]) or times[i]
		cues[i]={row[1],timing[1],timing[2],row[2],row[3],row[4],row[5]}
	end
	return cues
end
