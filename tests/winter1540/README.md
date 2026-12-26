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
6. Summon Giant Rat, Omega Rampart, The Greedking and Paratcelsus with staff commands. Both datapacks load shared definitions from data/winter1540. Check the registered looks with the installed appearances.dat. Fallback outfits are intentional. Replace provisional race IDs 3001–3012 and boss IDs 3020–3024 with the matching client staticdata IDs before recording production bestiary progress. Combat, loot, encounter objects and dialogue are custom. Maps, spawns, travel, arena triggers and quest progression are outside these definitions.
