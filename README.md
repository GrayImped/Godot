# Medieval Dominion

A 2D sandbox RPG / Strategy / Survival Sim built with Godot Engine 4.x.

## Project Structure

- `src/Autoloads/`: Global managers (GameManager, WorldGenerator, etc.)
- `src/Characters/`: Character, Player, and NPC logic.
- `src/Items/`: Item and Resource definitions.
- `src/Tasks/`: AI Task system.
- `src/Research/`: Technology and Research system.
- `src/UI/`: User Interface scenes.
- `assets/`: Textures, sounds, and other assets.

## Core Features Implemented

- **Character System**: Attributes (STR, AGI, INT, CHA) and a comprehensive skill system.
- **Combat System**: Formula-based hit/damage calculations with tactical pause support.
- **AI Task System**: Priority-based task queue for NPCs.
- **Economy & Factions**: Dynamic price calculation and faction relation management.
- **World Generation**: Procedural terrain generation using FastNoiseLite.
- **Save/Load System**: JSON-based game state persistence.
