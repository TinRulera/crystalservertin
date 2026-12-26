# Crystal Server 15.40

Run from the root of the repository.

```sh
python3 tests/winter1540/protocol.py
texlua tests/winter1540/content.lua
```

The Python test compiles the gem writer and bounty arithmetic with a small packet buffer, checks all vessel masks and checks the XML and SQL definitions. The Lua test uses stub engine bindings for both datapacks. It checks dialogue, registration, summons, fallback outfits, XP timers and migration error handling. These are isolated tests.

## Deployment checks

1. Back up the database. Start on a copy with the full data directory. Existing installations run migration 70. New installations use schema.sql. Verify the database version and the columns in player_bounty_tasks before accepting logins.
2. Connect CrystalOTCtin branch 1540. Import a K1, P1, S1, D1 or M1 preset on a matching vocation. The client decodes the text and sends 36 point values, one occupancy mask and the occupied gem indices. The server validates the layout and saves gem UUIDs. Check a legacy character with incompatible gem qualities, then save and reconnect.
3. At a temple, request a reshape. Check the fragment and gold charge, cancel a roll, confirm another, and check that a second confirmation cannot reapply the offer. Compare mana and cooldowns before and after removing the last gem.
4. Test free and premium claims at a shrine and through Instant Reward Access. Check duplicate claims, full inbox, daily and store XP active together, and streak changes. The temporary scroll uses item 25718 and expires on use after seven days. Cosmetic Tokens are character KV balances. The server accepts flag 1 for eligible purchases. The existing OTC store sends flag 0 until it has a currency selector.
5. Roll an Elite task. Check damage only against that race until the last kill. Claim once and reconnect. Verify the separate Elite promotion pool, weekly talisman and 20-token cap. Platinum odds, Elite promotion prices and scroll lifetime are Crystal tuning. Calendar XP reads the calendar-xp-percent KV key. It requires an event to set and clear it.
6. Summon Giant Rat, Omega Rampart, The Greedking and Paratcelsus with staff commands. Both datapacks load one Lua file per creature under monster/winter_update_2026 and npc/winter_update_2026. Check the registered looks with the installed appearances.dat. Fallback outfits are intentional. Replace provisional race IDs 3001–3012 and boss IDs 3020–3024 with the matching client staticdata IDs before recording production bestiary progress. Combat, loot, encounter objects and dialogue are custom. Maps, spawns, travel, arena triggers and quest progression are outside these definitions.

## Winter creatures

Each datapack contains 12 hunting creatures, 5 bosses, 14 encounter actors and 20 NPCs. Edit the corresponding files in both packs to keep them aligned. The Lua test uses the Unix find command to check each file individually.

Loot estimates use community observations from TibiaWiki contributors via TibiaGG (CC BY-SA 3.0), including [Giant Rat](https://tibia.gg/en/wiki/giant-rat), [Hoarder Rat](https://tibia.gg/en/wiki/hoarder-rat) and [Banner's Nemesis](https://tibia.gg/en/wiki/banners-nemesis). Percentages were converted to Crystal chances out of 100000. Sub-percent rates, small boss samples, rat boss rewards and attack values require playtesting. Named drops missing from the installed catalog activate on reload once ItemType resolves their names. Encounter actors have no ordinary loot.

When the map is installed, define the red-gullet zone. Inside it, unsummoned Omega Cinderflayers, Moonbreakers and Ramparts credit the highest damage player or summon owner, falling back to the killer. Crystal awards one charge per kill and scales Blood Cinders from 1 to 8 up to 250 charges, with more than 840 stamina minutes required. Ask Ash Sentry about cinders to check both balances. Core interactions, spending and party distribution are not implemented here.

## Server item catalog

Deploy data/items/items.xml and data/items/appearances.dat together, then restart the server. The latter preserves the original catalog and adds server-only protobuf records for 57 IDs. It does not contain new client sprite frames. Use matching 15.40 client assets to display them. The Lua test resolves every named winter drop against the XML and checks the 12 Soul Core names.

IDs, weights and vendor prices are based on [TibiaGG's 15.40 index](https://tibia.gg/en/wiki/update-15-40-bc14e9) and TibiaWiki contributors (CC BY-SA 3.0). Crystal calls [container 55894](https://tibia.gg/en/wiki/bag-item-55894) brown rat bag and assumes the same 12 slots and 8 oz as the Dusk and Pearl variants. Verify this assignment in game. The six pairs of boss reward items use the lower IDs for named loot and distinct names for the alternate IDs. They have no verified weight or opening scripts. Quest item registration does not implement quest actions.

## Winter map

Run `python3 tests/winter1540/map.py` and `texlua tests/winter1540/map.lua` from the repository root. These tests check the source checksum, tile positions, catalog coverage, ground classification and Lua startup selection. They do not simulate movement or the live dispatcher.

The global world loads the supplied OTBM at its original coordinates through Game.loadMap at startup. No custom-map toggle is required. Of the 88,139 positions, 4,599 overlap the bundled world, including coastal water and existing terrain. Disable the global event before starting if you have local edits in those areas. The original world.otbm is unchanged.

This is a terrain preview. The server catalog has provisional records for 603 previously missing map IDs. The 36 inline ground IDs use speed 150. The 567 child IDs are immovable and block movement and projectiles until verified against matching 15.40 appearance flags. Replace these temporary records when importing the full catalog. Check paths, stairs, water and line of sight before production use.

The OTBM references external monster, NPC, house and zone XML files that were not supplied. It has no house tiles or embedded zones. Game.loadMap only loads the geometry. Of 43 teleport attributes, 39 have zero destinations. Do not rely on those portals for access until the corresponding scripts or destinations are available.
