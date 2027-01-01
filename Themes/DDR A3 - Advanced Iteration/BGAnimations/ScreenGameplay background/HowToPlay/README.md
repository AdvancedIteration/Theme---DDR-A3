# Lesson by DJ 移植メモ

## Theme内の配置

|配置先|役割|
|---|---|
|Scripts/07 LessonByDJ.lua|曲判定、時計、GoldとWhiteの選択、BGAnimations内の場所、閉扉時刻|
|BGAnimations/ScreenGameplay background/HowToPlay|カメラ、Rage、モーション、筐体、スピーカー、床、ライトと描画処理|
|BGAnimations/ScreenGameplay overlay/Lesson by DJ|確定済み日韓65枚、従来の英語22枚、表示位置と時刻|
|BGAnimations/ScreenHowToPlay overlay|約41秒のアトラクト専用ガイド、既存音声、フェード|
|Scripts/07 GuestHowToPlay.lua|開始条件と曲設定、終了後のステージ数の復帰|

3D部分はScene.luaに仮想絶対ディレクトリ、GoldまたはWhite、開始からの経過秒を返す関数を渡す。Camera.luaは角度、距離、注視点を持つ。Pulse.luaは照明の軌跡や床の周期を持つ。専用RAGE・振付・筐体・背景はThemeに同梱し、アドオンのない環境でも単独で動作する。

## 通常選曲でのキャラクター切替

- タイトルのデモは独立した時計、ログイン後のHOW TO PLAYはGuestHowToPlayArmed()で識別する。どちらも専用RAGEを使用する。
- 通常選曲で背景がDanceStages、ステージがOFF・NONE以外、Characters/DanceRepo/SongDance/Config.luaのenabledがtrueの場合に限り、同じフォルダのLesson/Init.luaを呼び出す。対応するモデル、テクスチャ、体格、モーションのどれかが揃わなければ専用RAGEに戻す。Themeやアドオンを移植する際はLessonフォルダもまとめて配布する。
- 台が1台のため、SINGLE・DOUBLE・VERSUSとも講師は1人。参加側の明示選択をRandomより優先し、両側が明示選択なら先の参加側（通常は1P）を使う。Noneだけの場合は専用RAGE。追加ダンサーの設定と保存済みのキャラ選択は変更しない。
- 専用RAGEは毎秒30キー。選択キャラはプレビューの体格と靴に合わせた腰・脚の動きを毎秒60キー、上半身を毎秒30キーで格納し、Modelの再生位置だけ2倍にする。曲・カメラ・字幕は従来の時計に従う。ログの [LessonCast] に経路と表示キャラを記録する。

他のThemeではHowToPlayとLesson by DJを各フォルダごとコピーし、07 LessonByDJ.luaの場所とModel()を移植先のものに合わせる。LessonScene(clock)を矢印の背面で読み、字幕は最前面でLoadActor(LessonCaptionRoot().."default.lua",mode,language,clock,model)を呼ぶ。modeはplayまたはdemo、languageはjp_、en_、kor_、modelはgold_、blue_を使用。blue_が白筐体。曲を再生する側と同じ時計を両方に渡す。プレーの開始前は負の値を許容する。

HOWとGOは移植先のGraphics/_shared/messageに合わせる。ENJOYとドアは3Dモデルから独立し、A3 AIではScreenGameplay cancel.luaとScreenGameplay outが担当する。アトラクト用のGuide.luaを移す場合はライフ、スコア、ステージ枠、判定、レーン、共通フッター、NoteSkin関連の関数も移植先のものに合わせる。HOW TO PLAYのデモは左右とも同じ10個のノーツを表示する。後続の通常デモはエンジンが曲と譜面を決める。

A3 AIのGuide.luaは参加者のいないScreenAttractで動作する。ScreenGameplay decorationsのStageFrame・lifeframe・ScoreFrameに `lesson-demo` を渡して通常プレーと同じ表示部品を使う。ライフは両側とも半分で固定し、光だけを流す。スコアは全44判定行とフリーズ終端1回を分母にDDRScoreFromCountsで計算し、LessonScoreで左右のRollingNumbersに渡す。NoteSkin読み込み中にPlayerが未設定の場合だけ左右の番号を補い、読み込み直後に元へ戻す。

## A3 AIでの挙動

- アトラクトの言語はSystemLanguage()。プレイ時はLanguage()を開始時に読む。韓国語デモ音声は既存の英語リダイレクト。プレー中の音声は曲側に従う。更新済みのLesson by DJとLesson by DJ (Lua)は日本語を選ぶと日本語、それ以外では英語を使う。曲位置を使ってナレーションの開始位置を補正する。
- ゲスト・初回登録は既存のSINGLE判定、スキップ、ステージ返却を利用する。途中スキップを除き、最後のノーツ約97.5秒から約102秒まで演出を続ける。配布時は該当する曲フォルダの譜面・伴奏・luaを一緒に更新して曲を再読込する。通常版はLesson backing.ogg、(Lua)版はLesson by DJ.oggが伴奏。両版とも #LASTSECONDHINT:102.550; を使う。最終判定の直後に譜面の時計を止めず、102秒からドアを閉じ、約102.4秒でプレーを抜ける。旧キャッシュではゲスト・初回登録の譜面取得前に該当曲を再読込する。戻る際に曲の時計が止まる本体は実時間で残りを補う。
- 通常選曲は通常のリザルト処理を維持する。コースや他曲のデモでは専用シーンを呼ばない。
- アトラクトはWARNING、会社ロゴ類、ライセンス18枚、タイトル、HOW TO PLAY、通常デモ、WARNINGの順。広告と50周年画像は含めない。ライセンスは検証/Licencesの元画像から黒い字形だけを透過画像に変換し、拡大と輪郭補正を施した。初期画像の細部のつぶれは残る。
- HOW TO PLAYのデモはSYSTEM SETTINGのフィルターとガイドラインに従う。NoteSkinは本体のDefaultModifiersを参照し、未指定時はSCH-NORMAL-RAINBOWを優先してValidatedNoteSkinNameで導入済みのものを選ぶ。
- 専用画像とモデルは既存フォルダにまとめた。古い動画と未使用画面は検証先のoriginalに保管し、以前の比較プレビューからはそちらを参照する。
