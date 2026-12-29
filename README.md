# LootTriage — BetterBags fork

Fork of [Krelock/LootTriage](https://github.com/Krelock/LootTriage), adding an optional BetterBags integration. Developed against BetterBags v0.9.1 on WoW Forever.

LootTriage listens for BetterBags item and bag updates, draws one set of markers on the item decoration, and handles keep-item clicks on the interaction button. Grid and list rows share the same tooltip markers. Bank, virtual, empty, and static preview items are excluded.

For merged stacks, the icon shows the lowest numbered highlighted physical stack it represents. The tooltip gives that stack's quantity and bag/slot location. Use BetterBags' **Show Bags** before deleting: clicking a merged icon can pick up a different physical stack. Other highlighted stacks in the same icon become individually visible in Show Bags.

LootTriage's corner sorting still applies only to Blizzard's bags. BetterBags controls its own category layout. Without BetterBags, LootTriage retains its existing bag handling.

## Make room without hunting through BetterBags

With full bags and **Loot coins when bags are full** enabled, a movable **LootTriage — Replace** panel appears beside the loot window whenever a worthwhile replacement exists. Use **<** and **>** to choose among the offers.

- **Discard** shows an item icon with the exact physical stack count, item name, total value and bag/slot location. The count is the one stack being deleted, rather than the combined quantity on a BetterBags merged icon. Hover the item row for its native tooltip.
- **Take** has its own item icon, quantity, name, native hover tooltip and total value. Vendor prices and auction estimates are labelled separately; the difference is an estimate if either side uses auction data. Quest-priority loot is labelled explicitly, not presented as a monetary gain.
- **Replace** permanently deletes the displayed physical stack in one click. It then automatically takes only the selected loot. If WoW refuses the pickup, the deletion cannot be undone. Normal binding prompts still apply.
- **Keep this item** protects every copy of the proposed discard, using LootTriage's existing keep list, and finds the next eligible replacement. Undo with `/lt unkeep [item]` or your configured keep click in the bags.

On Forever, Replace uses `C_Item.DeleteItem` with the physical stack GUID when the API is available. A refused request never triggers a second deletion. Other clients retain cursor deletion.

Every click on Replace rechecks the current loot session, both exact item links and quantities, stack identity where available, prices, all keep/quest/quality rules, available space and stack/profession-bag room. Changed, locked or protected stacks cannot be deleted by a stale offer. An occupied cursor or combat blocks deletion. No bulk deletion is provided; deleting items cannot be undone or bought back.

The comparison panel is on by default; disable **Replace comparison panel** under `/lt` → **Loot window** if unwanted. The existing **Delete button** and **Double-click loot to make room** options are separate and unchanged. Existing saved settings are preserved.

The panel works independently of BetterBags' layout and does not click its merged icons. When manually deleting through BetterBags instead, the Show Bags warning above still applies.

Use `/lt status` to see the last Replace result from this session. Replace waits for the original bag to report a free slot. If WoW reports a full inventory, it can retry pickup once after checking the same loot and bag slot again. It never repeats deletion.

With loot open, use `/lt replace` to refresh the comparison or see why it is hidden. This command never deletes items.

## Local testing

Run the repeatable mocked regression checks from the repository root:

```sh
lua5.1 tests/replacements.lua
lua5.1 tests/replacements.lua hidden
lua5.1 tests/replacements.lua missing
lua5.1 tests/betterbags.lua
luac5.1 -p *.lua tests/*.lua
```

They cover real bag scanning/loot pairing with mocked game APIs, single-click replacement, exact-stack deletion, keeping items, changing loot/bag state, protection rules, cursor/combat restrictions, partial stacks, profession bags, native deletion refusal, and BetterBags grid/list/merged-stack integration. They do not prove in-game behaviour.

Copy the `.lua` files and `LootTriage.toc` from this checkout into the installed `Interface/AddOns/LootTriage` folder. Back up the installed files first. Restart WoW after the first installation because the TOC now loads `BetterBags.lua`; subsequent Lua edits can be tested with `/reload`.

1. Open BetterBags and use `/lt` to select **Always** highlighting or run the highlight preview.
2. Confirm each candidate has one glow/rank. Alt-left-click an item to toggle its keep gold border, then check its tooltip.
3. Switch categories, views and themes; close/reopen bags and move an item. Confirm markers follow their items and disappear from empty slots.
4. Enable merged stacks with differently sized stacks of the same item. Check the rank and physical quantity in the tooltip, then use Show Bags to locate the candidate.
5. Check list rows, bank items and the item browser. Bank and preview items must not get deletion markers or keep-click handling.
6. With full bags, open loot containing a more valuable item and confirm its coin agrees with the bag candidate rank.
7. With merged stacks enabled and full bags, confirm the Replace panel shows the discard icon and ranked physical count (including 1), incoming icon/count, both values and the gain. Hover both item rows for tooltips. Use the arrows to choose a different loot item.
8. Use Keep this item and confirm all copies gain protection and another candidate is offered. Undo that keep when done.
9. Only with expendable test items, confirm one click on Replace removes the named physical stack, leaves other merged stacks intact, and takes only the selected loot.
10. Close loot and check the panel hides. Combat hides the panel and a held cursor item disables Replace.
11. Check partial-stack/profession-bag space, quest-priority loot, and vendor/auction price labels. Disable the new panel in settings and confirm it stays hidden.
12. Disable BetterBags and reload to check the ordinary bag highlights and keep clicks.

The integration does not delete items automatically.

## Imported release provenance

The 1.2.3 runtime was imported from the installed stock package on 6 December
2026 because the original GitHub main still contained 1.2.2. Its import commit
contains only original runtime files, followed by a merge preserving this fork's
BetterBags integration and visual Make room confirmation. The original GitHub
remote remains unchanged; later upstream updates should reconcile against this
preserved release rather than dropping its Waylaid-crate and quest-note changes.
