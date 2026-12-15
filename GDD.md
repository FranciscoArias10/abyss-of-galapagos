# Abyss of Galápagos — Game Design Document & Development Roadmap

> **Genre:** First-Person Underwater Survival-Horror & Base Building  
> **Engine:** Godot 4.7.2 (Forward+, GDScript, Sculta + Blender asset pipelines)  
> **Setting:** Authentic Galápagos Archipelago (1:100 scale real coastlines, reefs, volcanic vents & abyssal trenches)

---

## 1. Lore, Narrative & Main Objective

### The Protagonist (Hidden Identity)
The player is an **alien scout disguised as a human diver**. This extraterrestrial physiology naturally explains why the character can endure deeper pressures, harsher underwater currents, and longer submerged excursions than an ordinary human—while still relying on diving equipment (masks, rebreathers, and pressurized suits) to survive prolonged abyssal operations and maintain their human cover above the surface.

### Mission & Endgame Arc
1. **Infiltrate & Survive:** Gather oceanic materials (`Titanium`, `Copper`, `Quartz`, and future deep-sea resources), craft upgraded diving gear, maintain hunger/health/suit integrity, and blend in on the Galápagos islands.
2. **Establish Deep-Sea Outposts:** Build, power, and reinforce underwater habitats capable of withstanding both abyssal crush pressure and **aggressive deep-sea monsters that actively stalk, harass, and ram the player's underwater base**.
3. **Eliminate All Deep-Sea Monsters:** Track down and exterminate every apex abyssal threat prowling the hydrothermal vents, trenches, and deep channels so the ocean floor becomes safe for colonization.
4. **Secure the Depths & Depart:** Once the last deep-sea monsters are eradicated, activate the beacon / signal the alien colony fleet to inhabit the Galápagos abyssal depths, and **board the protagonist's hidden spaceship to depart the planet** (endgame victory sequence).

---

## 2. Weapons & Defense Systems *(Planned — Future Milestone)*

To transition from pure evasion to hunting and eliminating the abyssal threats:
- **Melee & Close-Range Defense:**
  - Underwater diving knife / thermal blade (defensive parry, cutting tangled kelp, emergency counter-attack when grabbed).
  - Electrified shock baton / stun prod powered by Copper cells to briefly stagger lunging predators.
- **Ranged Underwater Weapons (Craftable Tiers):**
  - **Pneumatic Harpoon Launcher (Mk1 → Mk3):** Kinetic underwater bolts with recoverable tethers and progressive penetration upgrades.
  - **Alien-Tech Acoustic / Plasma Pulse Rifle:** High-tier craftable weapon unlocked via deep-trench resources, capable of lethal damage against leviathan-class monsters (like the Vent Wraith).
- **Tactical & Habitat Defenses:**
  - **Acoustic Decoy Flares & Sonic Repulsors:** Break monster line-of-sight or disrupt stalks when fleeing with low oxygen or a torn suit.
  - **Perimeter Habitat Defenses:** Craftable electrified hull grids and automated sonar/pulse turrets mounted on underwater base modules to repel monsters harassing the player's house.

---

## 3. Campfires, Fishing & Cooking *(Planned — Future Milestone)*

Expanding the survival loop beyond raw ocean foraging:
- **Island Campfires:** Build wood/lava-stone campfires on beaches and island clearings as light, warmth, and cooking stations.
- **Fishing Mechanics:** Craftable handlines, spears, and rods usable from beaches, rocks, or small boats to catch abundant edible Galápagos fish (*Salema*, *Cabrilla / Creolefish*).
- **Cooking & Nutrition:**
  - Cook raw fish, oysters, and seaweed over campfires (or inside a habitat galley module) to create high-recovery meals that restore significantly more **Health** and **Hunger** than raw foraging.
- **Ecological & Conservation Rules (Endangered Species):**
  - The game's **Marine Species Encyclopedia** distinguishes **abundant edible species** from **protected / endangered Galápagos species** (*Scalloped Hammerhead*, *Green Sea Turtle*, *Spotted Eagle Ray*, *Marine Iguana*, ornamental reef fish).
  - Endangered species **cannot and should not be eaten**—preserving real-world Galápagos conservation ethics (attempting to harm or harvest protected species triggers warnings/penalties, and islanders/rangers react negatively).

---

## 4. Mythological Deep-Sea Creatures — Sirens / Mermaids *(Planned — Future Milestone)*

Introducing psychological horror alongside physical monsters:
- **Lure & Acoustic Deception:** Haunting underwater vocalizations and ghostly silhouettes appearing in twilight reefs and misty drop-offs.
- **Capture & Drag-Down Mechanic:**
  - If the player approaches carelessly or lets a Siren close the distance, it **grabs the diver and drags them rapidly downward into the abyssal depths**.
  - Falling into the depths drains oxygen rapidly, risks crush-depth hull/suit failure, and **kills the player if they fail to resist or break free**.
- **Counterplay:** Resist/escape via melee/weapon strikes, acoustic stun devices, or careful awareness of eerie vocal cues before entering their ambush zone.

---

## 5. Authentic Galápagos Islands, NPCs & Local Venues *(Planned — Future Milestone)*

Bringing the surface world of the archipelago to life with real-world Ecuadorian / Galápagos character:
- **Real Island Landmarks & Zones:**
  - Recreate authentic features of the major islands (**Isabela**, **Santa Cruz**, **Fernandina**, **San Cristóbal**, **Floreana**, **Española**, **Darwin & Wolf**): coastal research stations, **natural history museums**, protected **giant tortoise & wildlife reserves**, volcanic lava tunnels, piers, and docked **boats / dive vessels**.
- **Island Inhabitants, Scientists & Tourists (NPCs):**
  - Populate towns and docks with local **Galapagueños (islanders)**, marine biologists, park rangers, and tourists.
  - **Interactive Dialogue & Quests:** Talk with islanders and researchers to learn rumors about strange abyssal monsters, unlock encyclopedia entries, and **receive useful items, blueprints, or supplies**—while keeping the protagonist's alien identity hidden.
- **Local Houses & Venues (Food & Healing):**
  - Enterable local houses, docks, and coastal **eateries / restaurants / cafes** on inhabited islands where the player can purchase or receive freshly cooked local meals to **fully restore Health and Hunger** safely between expeditions.

---

## 6. Underwater Exploration, Sculptures & Points of Interest *(Planned — Future Milestone)*

Enriching the seafloor with storytelling and memorable dive landmarks:
- **Submerged Sculptures & Monuments:** Underwater art installations, eroded stone statues, and commemorative marine plaques scattered across shallow reefs and sunken ridges.
- **Points of Interest (POIs):**
  - Sunken fishing boats, crashed research pods, forgotten diving bells, submerged lava-tube caverns, and hidden alien crash/beacon relics tied to the protagonist's spaceship departure objective.
  - Each POI rewards exploration with rare crafting materials, lore logs, or blueprint unlocks.

---

## 7. Visual Polish & Photorealism Pass *(Later Stage — Deferred Intentionally)*

> **Current Priority Rule:** Gameplay, physics, controls, animations, AI collisions, and core survival loops come **first**. Textures are intentionally left untouched during the gameplay phase.

Once all core gameplay systems, weapons, NPCs, and monsters are solid:
- **High-Resolution PBR Texture Overhaul:** Upgrade terrain sand, volcanic lava rock, coral reefs, underwater architecture, diving suit neoprene, creatures, and island buildings to photorealistic PBR materials.
- **Cinematic Underwater Lighting & Post-Processing:** Volumetric god rays, improved turbidity/depth color grading, underwater particulate depth-of-field, and horror lighting contrasts in the abyssal trench.
- **Animation & VFX Polish:** Detailed creature gore/damage states, richer bubble trails, mask condensation micro-effects, and polished NPC/creature animation sets.

---

## Milestone Summary

| Phase | Focus | Status |
|---|---|---|
| **Phase 1 (Current)** | Core swimming/land/crouch physics, diving mask logic & toggle, horror Vent Wraith + solid fauna collisions, hunger/ocean food/suit durability, icon-only watch + 3D rotating inventory/crafting + species encyclopedia, Dev Menu & Fly Mode | **Implemented** |
| **Phase 2** | Craftable underwater weapons, monster HP/kill loop, base-defense mechanics, mission tracker for eliminating all monsters | Planned |
| **Phase 3** | Campfires, fishing, cooking, conservation enforcement on endangered species | Planned |
| **Phase 4** | Mythological Sirens / Mermaids with lure audio and abyssal drag-down grab | Planned |
| **Phase 5** | Authentic Galápagos towns, museums, reserves, boats, NPCs with dialogue/gifts, venues to eat & heal, underwater sculptures & POIs | Planned |
| **Phase 6** | Endgame alien spaceship launch finale + full photorealistic texture & visual polish pass | Planned |
