# Relay Station

Cross a maintenance yard and reach the relay at `>`. Boulders `O` and
trees `T` block movement and sight. An alert robot `R` can see you.
An idle robot `r` stays where it is.

From the EX716 repository root, run

```sh
CPUPATH=lib:projects/relay-station python3 cpu.py -q projects/relay-station/relay-station.asm
```

Add `-f` before the source path to use the native emulator. Use an
terminal with ANSI 256-color support. The game starts in line mode. Type one or more
commands and press Enter to submit them. Type `M` on its own line and press
Enter to switch to character mode, where each key acts immediately. Press
`M` again to return to line mode. Uppercase and lowercase commands both work.
In line mode, Backspace erases one character and Ctrl+U clears the line.

| Key | Action |
| --- | --- |
| W / A / S / D | Move one tile north / west / south / east |
| Q / E / Z / X | Move one tile northwest / northeast / southwest / southeast |
| . | Wait one turn |
| F, then any movement key | Fire a pulse in that direction |
| C | Cancel aiming |
| M | Switch between line and character input |
| L1 / L2 / L3 | Load a level. Enter this on its own in line mode, with optional leading zeros such as `L003` |
| N | Continue to the next level after reaching the relay |
| R | Restart the level |
| K | Quit |

Walk over `!` to pick up the pulse tool and its two charges. A shot
disables the first robot it reaches and stops at cover. It uses a charge
even if it misses. A diagonal move needs a clear destination and room on
at least one side of the corner. A diagonal shot needs both sides clear.
A blocked move, entering or cancelling aim, and switching input modes leave
the turn counter unchanged.

Robots check their sight after each move, shot, or wait and take at most one
step toward you. The relay is reached when you finish a turn on its tile
without getting caught.

## Levels

Each run uses a seed to generate layouts for the three levels. Cover and
objective locations vary, along with the pond, divider, and river crossing.
Restarting or reselecting a level within the same run restores its original
layout and resets the robots, puzzles, and timers.

1. **Relay Station.** Cross the yard using trees and boulders as cover. You
   can reach the relay without spending a charge.
2. **Pump Yard.** Visit console `1`, then console `2`, to unlock the door
   from `+` to `/`. Blue water `,` blocks walking. Robots can see across
   it, and pulses can pass over it.
3. **Floodgate.** Walk onto switch `^` to deploy the bridge `=` and open the
   gate for ten seconds. The counter runs while you wait or edit a command.
   The crossing closes at expiry once the bridge and gate tiles are empty.
   Step back onto the switch to start a fresh countdown. Robots also get
   a pursuit step every four seconds on this level, even if you stand still.

## Building a level

The campaign table in `relay_levels.ld` gives each level a builder, a
briefing, and a title. A builder starts with a walled floor, uses the
terrain routines in `relay_map.ld`, and sets `PlayerTile`, `PickupTile`,
`ExitTile`, and the three `Robots` slots. The pickup and relay are stamped
after the builder returns. Tile numbers are `row * 32 + column`.

`relay_features.ld` provides `AddConsoleDoor(first, second, door)` and
`AddTimedCrossing(switch, gate, bridgeStart, width, seconds)`. The bridge
extends east from `bridgeStart` for `width` tiles. A builder can install
one of each feature on distinct tiles and set `RobotPeriod` independently
to enable real-time robot moves. Each builder is responsible for keeping
the perimeter solid and leaving routes between the player, feature
triggers, and relay.
