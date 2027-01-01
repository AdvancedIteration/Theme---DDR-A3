# DDR A3 – Advanced Iteration

A comprehensive recreation and expansion of the **DanceDanceRevolution A3** experience for home play.

[Latest Release](https://github.com/AdvancedIteration/Theme---DDR-A3/releases/latest) · [Dance Add-on](https://github.com/AdvancedIteration/Theme---DDR-A3/releases/tag/20270101) · [Step Environment Manager](#7-companion-application--step-environment-manager)  
**Current version:** `20270101`

**DDR A3 – Advanced Iteration** builds upon the work of the DDR theming community to recreate the look, feel, and flow of **DanceDanceRevolution A3** on home systems.

From scanning a card and selecting a play style to choosing music, watching the dancers perform, checking your results, and saving your progress, this project aims to recreate the entire arcade session. Both **GOLD** and **WHITE** cabinet styles are supported, alongside features adapted specifically for offline, long-term home play.

> **For personal, non-commercial use only.**  
> Please do not use this theme in public venues or commercial arcade installations. A keyboard is recommended for accessing additional controls and configuration options.

---

## 1. Getting Started

### Supported Game Engines

| Engine | Support |
| --- | --- |
| **Project OutFox 0.5.0 Alpha** | Recommended |
| **Project OutFox 0.4.19 LTS** | Supported |
| **ITGmania** | Supported |
| **StepMania 5.1** | Supported |

Some visual effects, video playback behavior, and rendering features vary depending on the engine and build.

### Downloads

All release packages are available on the [Releases](https://github.com/AdvancedIteration/Theme---DDR-A3/releases) page.

| Package | Description |
| --- | --- |
| **DDR A3 – Advanced Iteration Theme** | The main theme package. |
| **Dance Add-on** | Optional choreography, camera sequences, and characters (~699 MB download / ~2 GB installed). |
| **Courses** | Bundled course definitions and banners, including Dan courses. |
| **CAPTURE ME Overwrite Patch** | Compatibility fix for CAPTURE ME background video playback. |
| **Stage Stars Patch** | Rendering support for animated stars on the DANCING RAYS and CLUB stages. |
| **SHA256SUMS** | Checksums for verifying downloaded archives. |

The **Code → Download ZIP** option on GitHub includes the main theme, courses, and stage patches. Because of its file size, the **Dance Add-on** is distributed separately via GitHub Releases.

Songs, the base DanceStages and Characters packages, NoteSkins, and other external assets must be obtained separately where required.

### Installation

1. Download and extract the main theme package.
2. Place the `DDR A3 - Advanced Iteration` folder inside your game's `Themes` directory:
   - **OutFox:** `Appearance/Themes/`
   - **ITGmania / StepMania:** `Themes/`
3. Select **DDR A3 – Advanced Iteration** in your game's theme settings.
4. Install any optional assets and configure your preferred gameplay settings.

For guided setup, asset verification, recommended presets, and compatibility patches, see [Step Environment Manager](#7-companion-application--step-environment-manager).

### Updating from an Older Version

> **Important:** A clean theme installation is strongly recommended.

Older releases may contain files that have since been renamed, reorganized, or removed. Extracting a new release directly over an existing folder can leave obsolete files behind and cause unexpected behavior.

1. Back up your existing theme folder.
2. Move the old theme folder outside your game's `Themes` directory.
3. Install a fresh copy of the new release.
4. Restore any personal assets or customizations you still need.

The 18 **DDR SELECTION** gameplay background videos are not bundled in the release packages. If you already have them installed, preserve them before replacing the theme folder and move them back into:

```text
BGAnimations/ScreenGameplay background/DDRSelection/
```

Keep your existing `Save` folder and player profiles in place.

---

## 2. The Arcade Experience

### GOLD and WHITE Cabinet Styles

Switch between the **GOLD** and **WHITE** cabinet presentations, complete with their respective color schemes, interface elements, backgrounds, and transitions.

The theme supports **Japanese**, **English**, and **Korean**, featuring localized menus, gameplay instructions, category buttons, and result screens.

### Login, Profiles, and Logout

Experience the complete flow of an arcade session using locally stored player profiles:

- Guest play and new player registration
- Profile selection and per-player settings
- Card-style login via supported IC card readers or assigned keys
- Independent login and confirmation windows for each player
- Player-side menu sound panning where supported
- Simulated credit and PASELI payment selection
- GOLDEN LEAGUE status announcements and profile updates
- End-of-credit saving and logout sequence

All profile data and payment simulations operate entirely offline and locally.

### Music Select

Browse your library through an A3-style Music Wheel featuring animated song jackets, category tabs, folder transitions, difficulty switching, clear lamps, and target scores.

Audio previews crossfade smoothly as you scroll, while transitions between Music Select and Course Select keep the background music playing continuously.

Available browsing categories include:

- Song Title
- Genre
- Version
- Clear Rank
- BPM
- Difficulty Level (across all chart types)
- DDR SELECTION
- Courses and Dan Courses
- EVENTS
- Special Selections

Visible categories adjust automatically based on your installed content, player settings, and current game mode.

### Scoring and Results

Scoring follows the DDR A3 calculation formula and tracks **EX SCORE**, detailed judgment counts, and clear lamps.

Combo colors shift at the exact step where your judgment tier changes. Full Combo animations are evaluated independently per chart, allowing two players on different difficulties in **VERSUS** to see their celebrations trigger on their own final notes.

### EXTRA STAGE and ENCORE EXTRA STAGE

Earn stars during regular stages to qualify for bonus stages.

Outside **EVENT MODE**, EXTRA STAGE progression stays enabled automatically. If you qualify for EXTRA STAGE but prefer to end your credit early, hold the **Down** button for **3 seconds** on the FINAL STAGE results screen to skip straight to Total Results.

---

## 3. DanceStages, Characters, and Choreography

One of the central goals of **Advanced Iteration** is bringing the dancers and 3D stages back to life. The DanceStage system coordinates animated characters, song-specific routines, synchronized camera work, stage lighting, and video playback.

### Stage Selection and Camera Work

Stage assignments have been reviewed against arcade footage—including tracks that originally used **CAPTURE ME** before later DDR titles reassigned them. Supported tracks feature dedicated choreography and camera work, while regular gameplay also benefits from expanded dance routines and camera variations.

The **DANCE STAGE MODE** setting offers three behaviors:

| Mode | Behavior |
| --- | --- |
| `STANDARD` | Prioritizes conventional background video playback. |
| `A3` | Prioritizes A3 stage assignments and dedicated song performances. |
| `EXTENDED` | Unlocks the expanded choreography catalog when the Dance Add-on is installed. |

You can also pick a specific stage manually, or select `NONE` to disable DanceStages and characters in favor of standard 2D/video backgrounds. Dedicated **DDR SELECTION** backgrounds retain their own playback behavior.

### Character and Costume Selection

When the `ALL` option set is enabled, character selection is organized cleanly into two steps: choose your dancer first, then choose from their available costumes. When a character has multiple outfits, selecting `RANDOM` rotates costumes while keeping your chosen dancer.

Supporting backup dancers (DancerMates) can also accompany the main performer on compatible stages.

### CAPTURE ME

The main stage monitor in **CAPTURE ME** displays the dancers performing live on stage in real time, recreating one of the stage's signature visual effects.

The **CAPTURE ME MONITOR** setting offers two rendering modes:

- `NORMAL` — Renders the live dancers on the stage monitor.
- `LIGHT` — Displays the song jacket instead to reduce rendering load.

If a song provides its own dedicated stage video, that video takes priority. A separate compatibility patch is available on the Releases page for the stage's background videos.

### Additional Rendering Options

The **DANCING RAYS STARS** setting adjusts how many animated stars render on the **DANCING RAYS** and **CLUB** stages to help tune performance on lower-spec systems:

| Setting | Number of Stars |
| --- | --- |
| `NORMAL` | 20 |
| `LIGHT` | 12 |
| `NONE` | 0 |

### Optional Dance Add-on

The optional **Dance Add-on** expands stage performances with:

- Dedicated choreography and camera sequences for supported arcade songs
- Additional routines from DDR home console releases (an expanded catalog of **135 home-version entries**, including routines that never appeared in arcades)
- New combinations of generic dance movements and camera sequences
- Three **Disk** characters

Examples of supported tracks include:

- *will*
- *Dance Floor*
- *Dream Machine*
- *Butterfly (2008 X-edit)*
- *INTO YOUR HEART (Ruffage remix)*
- *LOVING YOU (Epidemik remix)*
- *Dance Celebration (System 7 Remix)*
- *Taj He Spitz (Tommie Sunshine's Brooklyn Fire Re-Touch)*

Availability depends on your installed song version, timing data, character models, and stage assets.

### Installing the Dance Add-on

1. Install the base **DanceStages** and **Characters** packages first.
2. Back up your existing `Characters` folder.
3. Extract the Dance Add-on into your game's root directory, merging the included `Characters` folder with your existing installation (keep your existing DanceRepo files).
4. Enable **DanceStages** and select a character.
5. Set **DANCE STAGE MODE** to `EXTENDED` to activate the expanded catalog.

**Storage requirement:** ~699 MB download / ~2 GB extracted.  
*Note: The Dance Add-on does not include songs or simfiles.*

---

## 4. Special Modes and Music Collections

### DDR SELECTION

Revisit classic DDR eras with dedicated interfaces, stage styling, announcer behavior, and gameplay effects inspired by past releases. Supported tracks feature:

- Era-specific gameplay frames and interfaces
- Original-version banners and logos
- Classic judgment and combo fonts/animations
- Battery life gauges and FAST/SLOW indicators
- Automatically applied gameplay and NoteSkin rules
- Era-matched background videos and announcer packs

The default song order follows DDR A3 and can be customized via `SongManager PreferredSongs.txt`. Built-in entries display their assigned version banners, while custom songs can automatically receive matching banners based on their recognized series folder.

### Courses and Dan (Class)

Play multi-song courses and challenge the **Dan** class certification system. Dan courses feature a persistent gauge across stages, fixed gameplay rules, **BREAK TIME** intermissions, next-stage previews, and profile-saved rank credentials.

The bundled `Courses` package includes courses from **DDR A20**, **DDR A20 PLUS**, and **DDR A3**, with separate SINGLE and DOUBLE Dan tiers. Course availability requires the corresponding songs and charts to be installed in your library.

### EVENTS

The **Choose from EVENTS** category introduces offline song collections tailored for home play.

#### Player's BEST
Rediscover your most-played tracks automatically compiled from your local play history, tracked individually per player profile.

#### Seasonal Events
Explore themed song collections that rotate throughout the year, such as:

- *First Dance of the Year*
- *City Lights*
- *Love Songs*
- *Cat Beats*
- *Piano Session*
- *Cherry Blossoms*

Seasonal events pull from songs already in your library when enough matching tracks are installed—no unlock grinds or exclusive rewards required.

#### Create Your Own Events
You can add custom events, edit existing lineups, or hide specific events without touching Lua code:

- **Default reference file:** `Other/Events/Events.default.ini`
- **User configuration file:** `Save/UserPrefs/DDR A3 - Advanced Iteration/Events/Events.ini`

Custom events support date ranges, song lists, fallback song paths, custom banners, and annual song rotation. Use the **EVENT DISPLAY** option to show all events, show only **Player's BEST**, or hide the category altogether.

### Special Selections

Curated folders such as **FIRST STEP** and **NEXT STEP** offer an approachable starting point for newcomers and an easy way to pick up recommended tracks.

### HOW TO PLAY – Lesson by DJ

The interactive tutorial features a real-time 3D stage performance with synchronized choreography, camera work, lighting, and instructional captions, paired with AI-assisted recreations of the GOLD and WHITE cabinets.

The tutorial uses its own **RAGE** instructor and stage presentation; during regular gameplay, compatible characters can also perform the routine when the Dance Add-on is installed. Guest and newly registered players are offered the tutorial before entering Music Select. *(Requires compatible `Lesson by DJ` song data for interactive play.)*

### LET'S CHECK YOUR LEVEL!

Select **Steps to the Star** from Music Select at any time to play the interactive skill check. The theme automatically applies constant scroll speed, a non-draining tutorial gauge, and guided prompts, then restores your personal modifiers once the song finishes.

### GALAXY STAGE

Inspired by **BABY-LON'S GALAXY**, this optional **EXTRA STAGE** style transforms Music Select and Results with dedicated backgrounds and continuous BGM while keeping standard Music Wheel navigation and removing planet-based unlock requirements.

---

## 5. GOLDEN LEAGUE

**GOLDEN LEAGUE** has been adapted for solo offline play, letting you experience promotions, demotions, and class retention without an online service. Choose the season structure that fits your schedule:

| Format | Available Periods |
| --- | --- |
| **Calendar-based** | 1, 2, 3, or 4 weeks |
| **Song-count-based** | 60, 120, or 240 songs |

- **Song-count seasons** advance only while you play, so taking a break never penalizes your rank. They also use adaptive score thresholds calibrated to your prior league results and ongoing performance.
- When promotion and retention borders sit close together, the score graph automatically zooms the relevant range so your progress remains easy to read.
- End-of-period results include localized promotion, retention, and demotion announcements.
- No songs or Dan courses are locked behind league classes.

---

## 6. Gameplay Options and Additional Features

### FLARE and FLOATING FLARE
- **FLARE** gauges scale gauge damage per judgment according to your chosen FLARE level (`FLARE I` – `FLARE EX`).
- **FLOATING FLARE** starts at `FLARE EX` and steps down level by level each time the bar empties, down to `FLARE I`.
- Gauge life and clear badges are tracked independently for each player.
- On supported OutFox builds, FLARE gauges appear visually full from the start of regular gameplay while preserving authentic drain math.

### Announcers and Crowd Reactions
The announcer system coordinates spoken commentary, combo milestones, stage callouts, and crowd cheers. Crowd reactions run on an independent schedule (typically every 64 beats during supported gameplay) and adapt to low-gauge states, FLOATING FLARE transitions, rapid BPM shifts, overlapping voice lines, and course transitions. Compatible announcer packs can also switch automatically during **DDR SELECTION** stages.

### CONSTANT
Locks arrow visibility duration to a fixed time window regardless of BPM changes, adjustable from **100 ms to 3,000 ms** in **10 ms** steps.

### FREEZE ARROW ASSIST
Extends the release grace period on Freeze Arrows beyond the arcade default (0.25 s) to help compensate for older or less sensitive dance pads.

### Shock Arrows
Includes arcade-inspired lightning bursts and temporary note-vanish animations when hitting Shock Arrows.

### LEVEL CONVERT
Converts classic 10-foot ratings to the modern 20-level DDR scale so old and new song packs sit on a unified difficulty scale. *(Converted values are estimates and may differ from official re-ratings.)*

### Local Rivals and Target Scores
Compare your live pace against:
- Your personal best
- The top three machine scores
- Up to three local rival profiles

Target scores update dynamically on Music Select and carry directly into gameplay.

### Legacy Background Compatibility
Provides partial compatibility handling for legacy scripted `BGAnimations` used in older community packs such as **foonmix**. *(Compatibility varies by song and script.)*

---

## 7. Companion Application – Step Environment Manager

**Step Environment Manager** is an optional Windows utility built to streamline setup, library maintenance, and peripheral configuration across supported engines.

### Theme and Asset Management
- Apply recommended theme and engine presets with before/after previews
- Verify installed NoteSkins, DanceStages, and Characters
- Apply supported compatibility patches and detect missing or mismatched files

### Song and Course Management
- Check and download song updates from **Zenius -I- vanisher (ZIv)** with resume support and diff previews
- Exclude unwanted songs from future updates
- Batch-edit genres, clean up duplicate charts, and configure randomized audio variations
- Detect missing files, broken references, and potentially unplayable charts
- Inspect and edit course song slots and difficulties, including legacy difficulty labels
- Reuse scan data across installations that share song libraries

### Controllers and Card Login
- Configure supported **B2L** controllers, keypads, function keys, and IC card readers
- Bind physical cards or keyboard keys to local profiles
- Launch games together with required background input services

### Save Data Sharing
Synchronize profiles and scores across **Project OutFox 0.4.19**, **Project OutFox 0.5.0**, **ITGmania**, and **StepMania 5.1** installations that share a compatible song library structure.

- [Download Step Environment Manager](https://github.com/AdvancedIteration/Step-Environment-Manager/releases/latest)

---

## 8. Visual Assets and Localization

### Visual Reconstruction
Many visual elements in **Advanced Iteration** were recreated from direct-feed (line-out) gameplay recordings, reference captures, manual reconstruction, and AI-assisted image generation to match the arcade look and atmosphere as closely as possible. Minor differences in typography, proportions, animation timing, and layout remain.

### Language Support
- **Japanese**
- **English**
- **Korean**

Official terminology and layouts were matched wherever reference footage was available. Where verified English or Korean cabinet footage could not be found, text was translated from Japanese, and certain Korean Hangul glyphs were reconstructed with AI assistance. Corrections and reference material from native speakers are always welcome.

---

## 9. Known Limitations

- **Arcade-Exclusive Modes:** **BPL BATTLE MODE** and dedicated **Rival Comparison** screens have not been recreated due to insufficient reference material. *(Local rivals and target score comparisons are supported.)*
- **Two-Player Judgment Draw Order:** Whether judgments render in front of or behind arrows is shared between P1 and P2 and cannot currently be set independently per player.
- **Simultaneous Freeze Arrows:** OutFox evaluates simultaneous Freeze Arrows independently; dropping one hold does not automatically trigger an N.G. on the other.
- **Target Score Pace (`+/-`):** Real-time point differences are calculated from your current progress against the target total rather than step-by-step ghost data, so mid-song fluctuations differ from arcade hardware.
- **Audio and Video Playback:** Preview crossfades and video performance depend on your engine build, hardware, and media encoding; certain audio files may cause brief stalls on Music Select.
- **Offline Scope:** Designed strictly for local offline play. Official server authentication, cloud saves, real PASELI transactions, live online rankings, and official event delivery are not supported.

---

## 10. Development Status and Contributions

With the `20270101` release, nearly everything originally planned for **DDR A3 – Advanced Iteration** is complete.

No further major feature updates are currently planned for the A3 theme, though bug fixes and compatibility updates may still be released as needed. A few remaining areas could still be documented or expanded if sufficient reference material surfaces:

- **BPL BATTLE MODE**
- **Rival Comparison** screens
- Unverified **English** and **Korean** cabinet UI text

If you have gameplay recordings, direct-feed captures, screenshots, or detailed notes on these features, sharing them would be greatly appreciated. Thank you to everyone who has shared information, tested builds, reported bugs, and supported this project!

---

## 11. Credits and Acknowledgments

This project stands on the shoulders of many talented creators across the DanceDanceRevolution and StepMania communities:

- **SchneiderAFX** and **Curilang** — Original DDR A3 theme
- **Razorblade** — Groove Radar system
- **MadkaT**, **Inorizushi**, and **Takuya20** — Legacy DDR themes
- **Monty_Usui** — GALAXY visuals and music
- **Enciso0720** — DanceStages and Characters

Special thanks to everyone who contributed to the foundational themes, built community assets, supplied reference material, and tested **Advanced Iteration**.

### Related Projects
- [Original DDR A3 Theme by Curilang](https://github.com/Curilang/DDR-A3-THEME)
- [DanceStages and Characters by Enciso0720](https://github.com/Enciso0720/Enciso0720DDR)
- [Step Environment Manager](https://github.com/AdvancedIteration/Step-Environment-Manager)

---

*DDR A3 – Advanced Iteration is an unofficial, non-commercial community project and is not affiliated with or endorsed by KONAMI.*
