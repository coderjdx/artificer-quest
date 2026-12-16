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
| Active Skill 1 (Glove Slot 1) | **SKILL 1** | `R` | `Q` / `1` |
| Active Skill 2 (Glove Slot 2) | **SKILL 2** | `L` | `E` / `2` |
| Active Skill 3 (Glove Slot 3) | **SKILL 3** | `ZR` | `C` / `3` |
| Ultimate Skill (Weapon Resonance) | **ULTIMATE** (top of arc) | `R + L` | `R` |
| Quick Items (Tonic / Phial / Coolant) | Tap bottom-left **D-Pad Bar** | Directional Pad (`Up` / `Right` / `Down`) | `5` / `6` / `7` / `8` |
| Interact / Confirm / Hub Tabs | **INTERACT** | `A` (`B` Back, `L`/`R` Switch Tabs) | `F` / `Enter` |
| Menu / Pause | — | `+` (Plus) | `Esc` |

## Prototype Highlights
- **Elunala Lumina (`ElunalaKit` on `ArtificerController`)**: Double Jump, 2× Wall Bounce, high-contrast ground drop-shadow, and dynamic camera occlusion fading on walls & pillars.
- **10-Socket Auracite Rig & Combat Loop**: Segmented Ether Cells, Conduit Heat (`80–99%` Overcharge window, `100%` 3.0s Thermal Overload lockout), and 12 dynamic `Element × Attack` Weapon Ultimates.
- **Altrieds Hub & Guild Progression**: Guild Board, Smith Torin (`+` Reinforcement & Rank D Risky Crystal Fusion), Merchant Lira (Buy/Sell), and Tavern Bram (Rank D Dice Wager).
- **Contract: The Quarry Ridge-Stalker**: 3-zone expedition culminating in the 3-phase **Blight-Scaled Ridge-Stalker** boss battle.
