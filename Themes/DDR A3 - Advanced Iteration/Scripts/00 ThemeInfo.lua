themeInfo = {
    ProductCode = "DDR A3 Theme",
    Name = "DDR A3",
    Version = "2.0",
    Date = "20260708",
    Author = "KENP",
    Mod = "SchneiderAFX, Curilang, Inorizushi, Wyvern-D, Midflight Digital"
}

-- 起動時の未初期化C++関数呼び出しによるクラッシュを完全に遮断するプロキシハック
if GAMESTATE and not GAMESTATE.__is_proxy then
    local native_gamestate = GAMESTATE
    local proxy = { __is_proxy = true }
    
    setmetatable(proxy, {
        __index = function(t, key)
            -- 起動不能の原因となっている2つの関数を狙い撃ちで安全化
            if key == "IsExtraStage" or key == "IsExtraStage2" then
                return function(_)
                    -- プレイ中でなければC++側を叩かずに即座に偽を返す安全弁
                    if not native_gamestate:GetCurrentSong() then 
                        return false 
                    end
                    return native_gamestate[key](native_gamestate)
                end
            end
            
            -- それ以外の通常の関数・プロパティはネイティブへそのまま転送
            local val = native_gamestate[key]
            if type(val) == "function" then
                return function(_, ...)
                    return val(native_gamestate, ...)
                end
            end
            return val
        end
    })
    
    -- グローバル変数の実体をプロキシに差し替え
    GAMESTATE = proxy
end