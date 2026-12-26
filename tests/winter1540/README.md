# Crystal Server 15.40

Run from the root of the repository.

```sh
python3 tests/winter1540/protocol.py
python3 tests/winter1540/messages.py
texlua tests/winter1540/content.lua
```

The Python test compiles the gem writer and bounty arithmetic with a small packet buffer, checks all vessel masks and checks the XML and SQL definitions. The Lua test uses stub engine bindings for both datapacks. It checks dialogue, registration, summons, fallback outfits, XP timers and migration error handling. These are isolated tests.

## Deployment checks

1. Back up the database. Start on a copy with the full data directory. Existing installations run migration 70. New installations use schema.sql. Verify the database version and the columns in player_bounty_tasks before accepting logins.
2. Connect CrystalOTCtin branch 1540. Import a K1, P1, S1, D1 or M1 preset on a matching vocation. The client decodes the text and sends 36 point values, one occupancy mask and the occupied gem indices. The server validates the layout and saves gem UUIDs. Check a legacy character with incompatible gem qualities, then save and reconnect.
3. At a temple, request a reshape. Check the fragment and gold charge, cancel a roll, confirm another, and check that a second confirmation cannot reapply the offer. Compare mana and cooldowns before and after removing the last gem.
4. Test free and premium claims at a shrine and through Instant Reward Access. Check duplicate claims, full inbox, daily and store XP active together, and streak changes. The temporary scroll uses item 25718 and expires on use after seven days. Cosmetic Tokens are character KV balances. The server accepts flag 1 for eligible purchases. The existing OTC store sends flag 0 until it has a currency selector.
5. Roll an Elite task. Check damage only against that race until the last kill. Claim once and reconnect. Verify the separate Elite promotion pool, weekly talisman and 20-token cap. Platinum odds, Elite promotion prices and scroll lifetime are Crystal tuning. Calendar XP reads the calendar-xp-percent KV key. It requires an event to set and clear it.
6. Summon Giant Rat, Omega Rampart, The Greedking and Paratcelsus with staff commands. Both datapacks load one Lua file per creature under monster/winter_update_2026 and npc/winter_update_2026. Check the registered looks with the installed appearances.dat. Fallback outfits are intentional. Both packs use the race and outfit IDs from Tibia Linux 15.40.caad4a staticdata (SHA-256 `0bbf7e44329d4b4e3678c065a7d814876be96898e80950e00e4f7456f9d6c4bc`, groups 1 and 5). The server registers only the twelve additional outfit IDs. Clients need their own matching assets. Existing progress recorded with temporary IDs 3001–3012 or 3020–3024 requires a separate database migration. Combat, loot, encounter objects and dialogue are custom. Maps, spawns, travel, arena triggers and quest progression are outside these definitions.

## Winter creatures

Each datapack contains 12 hunting creatures, 5 bosses, 14 encounter actors and 20 NPCs. Edit the corresponding files in both packs to keep them aligned. The Lua test uses the Unix find command to check each file individually.

Loot estimates use community observations from TibiaWiki contributors via TibiaGG (CC BY-SA 3.0), including [Giant Rat](https://tibia.gg/en/wiki/giant-rat), [Hoarder Rat](https://tibia.gg/en/wiki/hoarder-rat) and [Banner's Nemesis](https://tibia.gg/en/wiki/banners-nemesis). Percentages were converted to Crystal chances out of 100000. Sub-percent rates, small boss samples, rat boss rewards and attack values require playtesting. Named drops missing from the installed catalog activate on reload once ItemType resolves their names. Encounter actors have no ordinary loot.

In the red-gullet zone, unsummoned Omega Cinderflayers, Moonbreakers and Ramparts credit the highest damage player or summon owner, falling back to the killer. Crystal awards one charge per kill and scales Blood Cinders from 1 to 8 up to 250 charges, with more than 840 stamina minutes required. Ask Ash Sentry about cinders to check both balances. Core interactions, spending and party distribution are not implemented here.

## Server item catalog

Deploy data/items/items.xml and data/items/appearances.dat together, then restart the server. The latter preserves the original catalog and adds server-only protobuf records for 57 IDs. It does not contain new client sprite frames. Use matching 15.40 client assets to display them. The Lua test resolves every named winter drop against the XML and checks the 12 Soul Core names.

IDs, weights and vendor prices are based on [TibiaGG's 15.40 index](https://tibia.gg/en/wiki/update-15-40-bc14e9) and TibiaWiki contributors (CC BY-SA 3.0). Crystal calls [container 55894](https://tibia.gg/en/wiki/bag-item-55894) brown rat bag and assumes the same 12 slots and 8 oz as the Dusk and Pearl variants. Verify this assignment in game. The six pairs of boss reward items use the lower IDs for named loot and distinct names for the alternate IDs. They have no verified weight or opening scripts. Quest item registration does not implement quest actions.

## Winter map

Rebuild the server before deploying these data files. Run `python3 tests/winter1540/map.py` and `texlua tests/winter1540/map.lua` from the repository root. They check the original OTBM checksum, item registration, spawn names, coordinates, collisions, protection zones, duplicate spawns and Red Gullet floor selection. They do not simulate live pathfinding.

Map::loadMap now installs the adjacent 15.40/winter.otbm synchronously for the main world.otbm, before creating Lua items or reading spawn lists. It restores the main XML paths and merges winter-monster.xml and winter-npc.xml into the regular spawn managers. Deploy all three files together. No custom map toggle is required. Of 88,139 positions, 4,599 overlap the bundled world. The base file remains unchanged.

The 603 terrain records use server physics and lighting values from the [official launcher manifest](https://static.tibia.com/launcher/assets-current/assets.json) for appearances SHA-256 1536639b75d1eafa63414bf8a4893f904b8289cbe34329bfedcef9b862a7c5b0. No new sprite frames are included. The records cover 36 grounds, 361 movement blockers and 234 projectile blockers.

The 558 hunting positions are a custom approximation using the uploaded terrain, [Kusnier's Rattica and Greed Dimension hunt](https://www.youtube.com/watch?v=yacx7q4ic8k), [TibiaMaps markers](https://github.com/tibiamaps/tibia-map-data) and Tibia Watch hunting lists for [Onyx Massif](https://tibiawatch.com/en/respawns/b03-onyx-massif), [Darkfire Gorge](https://tibiawatch.com/en/respawns/b04-darkfire-gorge) and [Red Gullet](https://tibiawatch.com/en/respawns/b05-red-gullet). Base timers are 180 seconds for monsters and 60 for NPCs. Quest bosses and encounter actors do not respawn as regular hunting creatures.

The 25 positions for 20 NPCs use TibiaWiki contributor data via TibiaGG (CC BY-SA 3.0), including [Rogue Captain Banner](https://tibia.gg/en/wiki/rogue-captain-banner) and [Angler](https://tibia.gg/en/wiki/angler). Angler on Onyx Massif uses the adjacent boat marker at 34087,32941,7 because the listed tile is blocked. Rumourmonger uses main world pavement at 32368,32189,7. Verify travel and quest progression separately. Of the 43 teleport attributes, 39 have no destination in the supplied map.

## Official client comparison

Run `python3 tests/winter1540/messages.py /path/to/client` with the Linux 15.40.caad4a executable to check the pinned internal message registry offline. The test reads the file without launching it. It separately checks Crystal dispatch and writer bytes and compiles the Task Board parser with a recording backend. Internal protobuf tags alone do not establish the wire format. Verify login, initial map, stats, Wheel, gem actions, tasks and reward collection in a live integration test before claiming client compatibility. Monthly reward messages and CloseRewardWall are outside the 14 checked routes.
