# Faelnor: Artificer Quest (Godot 4.7 Mobile / Android Prototype)

Isometric 3D action-RPG prototype set on **Faelnor** (continent **Aurelion**, city **Altrieds**, Year **0043 3A**) starring **Elunala Lumina** (`she/her`), built with Godot 4.7's **Mobile** renderer for Android `.apk` export and desktop play with **Multi-Touch**, **Gamepad/Controller**, and **Keyboard/Mouse**.

## Quick Launch (macOS Desktop Test)

```bash
chmod +x play.sh
./play.sh
```

Or open in Godot Editor:
```bash
/Users/michdeleon/Downloads/Godot.app/Contents/MacOS/Godot --editor --path /Users/michdeleon/.gemini/antigravity/scratch/artificer-quest
```

## Controls (Touch, Controller & Keyboard/Mouse)

| Action | Touch (Landscape) | Gamepad / Controller | Keyboard & Mouse |
|---|---|---|---|
| Move | Left-Thumb Floating Joystick | Left Stick | `W A S D` / Arrows |
| Aim | Drag Bow Button | Right Stick | Mouse Cursor (hold `LMB`) or Auto-Target |
| Bow Attack | Tap / Hold **BOW** | `RT` / `X` (Square) | `LMB` / `J` |
| Jump / Double Jump / Wall Bounce | **JUMP** | `A` (Cross) | `Space` |
| Dagger Defense | **DAGGER** (pulses on danger) | `B` (Circle) / `LB` | `E` / `RMB` |
| Boots Traversal | **BOOTS** | `RB` | `Shift` |
| Left Glove Spells (1–3) | **SKILL 1 / 2 / 3** | `Y`, `LT`, `D-Pad Right` / `L3` | `1`/`Q`, `2`, `3`/`C` |
| Weapon Ultimate | **ULTIMATE** (top of arc) | `D-Pad Up` / `R3` | `R` |
| Interact / Hub Tabs | **INTERACT** | `A` (`LB`/`RB` switch Hub tabs) | `F` / `Enter` |
| Pause | — | `Start` | `Esc` |

## Prototype Highlights
- **Elunala Lumina (`ElunalaKit` on `ArtificerController`)**: Double Jump, 2× Wall Bounce, high-contrast ground drop-shadow, and dynamic camera occlusion fading on walls & pillars.
- **10-Socket Auracite Rig & Combat Loop**: Segmented Ether Cells, Conduit Heat (`80–99%` Overcharge window, `100%` 3.0s Thermal Overload lockout), and 12 dynamic `Element × Attack` Weapon Ultimates.
- **Altrieds Hub & Guild Progression**: Guild Board, Smith Torin (`+` Reinforcement & Rank D Risky Crystal Fusion), Merchant Lira (Buy/Sell), and Tavern Bram (Rank D Dice Wager).
- **Contract: The Quarry Ridge-Stalker**: 3-zone expedition culminating in the 3-phase **Blight-Scaled Ridge-Stalker** boss battle.
