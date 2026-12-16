# Faelnor: Artificer Quest (Godot 4.7 Mobile / Android Prototype)

Isometric 3D action-RPG prototype set on **Faelnor** (continent **Aurelion**, city **Altrieds**, Year **0043 3A**) starring **Elunala Lumina** (`she/her`), built with Godot 4.7's **Mobile** renderer for Android `.apk` export and desktop play with **Multi-Touch**, **Gamepad/Controller**, and **Keyboard**.

## Android APK Download

Prebuilt signed debug `.apk` builds (`arm64-v8a`, Godot 4.7.2 Mobile) are built automatically by GitHub Actions on every push to `main`:
- **Direct APK download (GitHub Releases)**: https://github.com/coderjdx/artificer-quest/releases
- **Workflow Artifacts (GitHub Actions)**: https://github.com/coderjdx/artificer-quest/actions

## Quick Launch (macOS Desktop Test)

```bash
chmod +x play.sh
./play.sh
```

Or open in Godot Editor:
```bash
/Users/michdeleon/Downloads/Godot.app/Contents/MacOS/Godot --editor --path /Users/michdeleon/.gemini/antigravity/scratch/artificer-quest
```

## Controls (Touch, Nintendo Switch Controller & Keyboard)

| Action | Touch (Landscape) | Nintendo Switch Controller | Keyboard |
|---|---|---|---|
| Move & Facing Direction | Left-Thumb Floating Joystick | Left Analog Stick | `W A S D` / Arrows |
| Hold to Lock On (Strafe/Kite) | **LOCK ON** (above stick) | Hold `ZL` | Hold `Tab` / `U` |
| Basic Attack (Bow) | Tap / Hold **BOW** (drag to aim) | `Y` | `J` |
| Secondary / Defensive Skill (Dagger) | **DAGGER** (pulses on danger) | `X` | `K` |
| Jump / Double Jump / Wall Bounce | **JUMP** | `B` | `Space` |
| Movement Skill (Boots) | **BOOTS** | `A` | `Shift` / `L` |
| Active Skill 1 (Glove Slot 1) | **SKILL 1** | `R` | `I` |
| Active Skill 2 (Glove Slot 2) | **SKILL 2** | `L` | `O` |
| Active Skill 3 (Glove Slot 3) | **SKILL 3** | `ZR` | `P` |
| Ultimate Skill (Weapon Resonance) | **ULTIMATE** (top of arc) | `R + L` | `R` |
| Quick Items (Tonic / Phial / Coolant) | Tap bottom-left **D-Pad Bar** | Directional Pad (`Up` / `Right` / `Down`) | `5` / `6` / `7` / `8` |
| Interact / Confirm / Hub Tabs | **INTERACT** | `A` (`B` Back, `L`/`R` Switch Tabs) | `F` / `Enter` |
| Menu / Pause | — | `+` (Plus) | `Esc` |

## Prototype Highlights
- **Elunala Lumina (`ElunalaKit` on `ArtificerController`)**: Double Jump, 2× Wall Bounce, high-contrast ground drop-shadow, forward sprint lean, and dynamic camera occlusion fading on walls & pillars.
- **Tactical *Hades*-Inspired Combat (`SkillVFX`)**: Readable red enemy ground telegraphs (`cone` cleaves, `lane` pounces, `circle` slams, jumpable shockwaves), **Perfect Dodge** (`+1 Ether Cell` & **Dash-Strike** buff), **Perfect Counter** (interrupts winding-up foes at `0.65s` CD & `+1.5 Cells`), **Flank/Air Crits**, **Aether Mark Detonation**, **Overload** (`Blaze` + `Storm`), and **Thermal Shatter** (`Blaze`/`Frost`), backed by 3D chain lightning, flame cones, orbital Stone Aegis rune plates, and Verdure Sanctuary helices.
- **10-Socket Auracite Rig & Combat Loop**: Segmented Ether Cells, Conduit Heat (`80–99%` Overcharge window, `100%` 3.0s Thermal Overload lockout), and 12 dynamic `Element × Attack` Weapon Ultimates.
- **Altrieds Hub & Guild Progression**: Triplanar PBR flagstone terrace framed by stratified mountain cliffs, Guild Board, Smith Torin (`+` Reinforcement & Rank D Risky Crystal Fusion), Merchant Lira (Buy/Sell), and Tavern Bram (Rank D Dice Wager).
- **6-Zone Expanded Contract: The Quarry Ridge-Stalker (~216m)**:
  - **Zone 1 (Ambushed Supply Road)**: Overturned supply carts, lantern posts, & road ambush (Scavengers, Hounds, Arbalest).
  - **Zone 2 (Timber Excavation Yards)**: Quarry climb ramp, rail spur, optional **Supply Cache** alcove (`+35 Coins` & `Frost-Tuned Lv.1`), & 2 combat waves with a heavy **Quarry Bruiser**.
  - **Zone 3 (Broken Terraces Chasm)**: Mossy stepping islands, plank bridges, **Wall-Bounce Rune** monolith leading to an optional **Elevated `+1 Bow` Chest**, Arbalest overwatch, & Fall-Rescue.
  - **Zone 4 (Auracite Mineworks)**: Dual mine-rail tracks, glowing Auracite crystal clusters, and **Mini-Boss Scavenger Captain Varkas** with his elite crew.
  - **Zone 5 (Obsidian Descent & Rest Brazier)**: Switchback descent overlook with a **Field Rest Brazier** (`100% HP` & Quick Item refill).
  - **Zone 6 (Sunken Obsidian Basin)**: Fractured obsidian crater with wall-bounce terraces, destructible cover pillars, and the 3-phase **Blight-Scaled Ridge-Stalker** boss battle.
- **Procedural + Scanned CC0 Terrain, Props & Models (`TerrainKit`)**: 1K scanned **Poly Haven (CC0)** PBR textures (`flagstone`, `slate_ground`, `cliff_rock`, `moss_terrace`, `timber_wood`, `basin_obsidian`), HDRI skies (`alps_field`, `drackenstein_quarry_puresky`), and scanned rock boulders alongside stylized **KayKit (CC0)** modular dungeon ruins, chests, barrels, Hub stations/NPCs, humanoid enemies (`Rogue_Hooded`, `Rogue`, `Barbarian`, `Knight`), and Blender-sculpted beasts (**Quarry Hound** & **Blight-Scaled Ridge-Stalker**).

## CC0 Asset Credits
- **Poly Haven (`polyhaven.com`)**: Scanned CC0 PBR terrain/character textures, boulders, and mountain/quarry HDRI skies.
- **Kay Lousberg — KayKit (`kaylousberg.itch.io`)**: CC0 *Dungeon Remastered 1.0* props and *Character Pack: Adventures 1.0* humanoid models & animations.
