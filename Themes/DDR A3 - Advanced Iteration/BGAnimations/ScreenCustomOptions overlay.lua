-- Operator-menu entry uses the same full-screen editor as SYSTEM SETTING.
return Def.ActorFrame{
	(type(LevelConvertGroups) == "table" and type(LevelConvertGroups.OptionInputBridge) == "function")
		and LevelConvertGroups.OptionInputBridge() or Def.Actor{},
}
