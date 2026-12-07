# Open Practice: A FOSS Hockey Game

<a href="https://wolfrats.com/hockey">
<img width="627" height="360" alt="gameplay" src="https://github.com/user-attachments/assets/0aa1fab8-87ea-4748-a084-70cc6d5a9b43" />
</a>


This repo contains the code and assets for _Open Practice: A FOSS Hockey Game_, an arcade-style,
local multiplayer ice hockey game. The game is made with Godot and compiled for the web automatically.
It is playable in-browser [here](https://wolfrats.com/hockey). 

# Controls (3D Third-Person Manual Physics)
The game runs in 3D third-person with full 3D Jolt physics. There is no magnetic puck possession, auto-passing, or auto-shooting — all stickhandling, passing, and shooting are done purely manually by positioning and swinging your 3D hockey stick into the puck.

| Action | Keyboard + Mouse | Gamepad |
|--------|------------------|---------|
| Skate | WASD | Left Stick |
| Stick Angle & Reach (Handle / Pass / Shoot) | Mouse Position & Motion | Right Stick |
| Lift Stick Above Puck | Hold Left Mouse Button | Hold Left Trigger (LT) |
| Open Blade Face (Loft / High Shots & Saucer Passes) | Hold Right Mouse Button or Spacebar | Hold Right Trigger (RT) or X |
| Orbit Camera | Hold Middle Mouse Button + Drag (Scroll to Zoom) | — |
| Cycle Camera Mode (3rd-Person Follow / Puck Lock / Broadcast 3D) | C | Right Stick Click (R3) |
| Sprint | Hold Shift | Hold Left Shoulder (LB) |
| Body Check | E | B |
| Grab / Tie-Up | Hold M | Hold Right Shoulder (RB) |
| Swap Skater | Q | Y |
| Call for Pass from AI Teammate | F | A |

Move the mouse (or Right Stick) smoothly around your skater to cradle, dribble, and toe-drag the puck on your taped blade. Hold Left Mouse Button (or LT) to lift your stick higher than the puck to clear or hop over it while repositioning. Whip the mouse or Right Stick quickly through the puck to fire manual passes, wrist shots, slapshots, and one-timers. Hold Right Mouse Button (or Space / RT) to open your blade's loft angle and lift the puck off the ice for saucer passes and top-shelf snipes.

You may slam into another skater to attempt to knock the puck free. You may also cross-check them. Both actions
deal some damage to the other player's stamina. A player will collapse on the ice if their stamina is depleted.
Stamina slowly recharges over time. Stamina may also be recharged by changing shifts by skating to your team's bench.

You may grab other skaters to attempt to slow them down. Checking them while grabbing will deal additional damage. Being checked
has a chance of breaking the grab. 

Playing dirty in front of the ref may lead to penalties and a power play for the opposing team.

<details>
<summary>
<h1>Team Bios</h1>
</summary>
The game currently features 17 totally original teams.

### The Wide Street Wackos
The best team. Prefers violence over skilled hockey.

### The Thunderbolts
A balanced team focused on strong play.

### The Flightless Birds
A team focused on good control over the puck. The worst team, despite their great success.

### The Candy Canes
An offense-focused team aiming to win with high-skill shooters.

### The Loch Ness Monsters
A team hoping to balance offense and defense while still getting the puck to their star snipers.

### The Shapes
A team focused on possession, cycle-control, and generating offensive chances.

### The Pinkertons
A fictional team, I needed an all-pink team to bring incredible violence to the game.

### The Bears
Another team focused on hurting players.

### The Long Island Ice Teas
A defensive team.

### The Haberdashers
A fairly balanced team focused on winning the most.

### The Rockslides
A team focused on generating scoring chances while sacrificing everything else.

Plus 6 teams I did not yet write a bio for: The Queens, the Swords, the Syrups,
the Evil Wrenches, the Tire Fires, and the Gasoline Fights.

To be added:  
- The Hot Wings  
- The Ranges  
- The Music  
- The Congressmen  
- The Planes  
- The Hammerheads  
- The Hosers  
- The Mighty Movie Tie-Ins  
- The Elephants  
- The Silver Squires  
- The Apache Choppers  
- The Blue Belts  
- The Prey  
- The Block Busters  
- The Freeze  
- The Lowers


</details>

# AI Disclosure
AI was used somewhat heavily for the game's code, mostly for trivial features and tweaks. No AI was, or ever will be, used for
graphical or audio assets. At the time of writing, the split of human-to-ai code was about 60%-40%.

# TODO:
- Improve UI and cutscenes
- Improve readme
