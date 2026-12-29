-- Run from the repository root: lua5.1 tests/replacements.lua
-- Real bag scanning, loot pairing, deletion and comparison UI with mocked WoW APIs.
local function noop() end
local frames = {}
local function Frame()
    local f = { shown = false, scripts = {}, enabled = true }
    setmetatable(f, { __index = function(_, key)
        if key:match('^Set') or key:match('^Register') or key:match('^Unregister')
            or key == 'ClearAllPoints' or key == 'EnableMouse' or key == 'StartMoving'
            or key == 'StopMovingOrSizing' then return noop end
    end })
    function f:SetScript(k, fn) self.scripts[k] = fn end
    function f:HookScript(k, fn) self.scripts[k] = fn end
    function f:SetParent(p) self.parent = p end
    function f:GetParent() return self.parent end
    function f:SetText(t) self.text = t end
    function f:SetTexture(t) self.texture = t end
    function f:SetSize(w, h) self.width, self.height = w, h end
    function f:SetEnabled(v) self.enabled = v end
    function f:SetPoint(...) self.point = { ... } end
    function f:Show() self.shown = true end
    function f:Hide() self.shown = false end
    function f:IsShown() return self.shown end
    f.IsVisible = f.IsShown
    function f:CreateFontString() return Frame() end
    function f:CreateTexture() return Frame() end
    function f:GetFrameLevel() return 1 end
    frames[#frames + 1] = f
    return f
end
CreateFrame = Frame
UIParent, LootFrame = Frame(), Frame()
LootFrame:Show()
if arg and arg[1] == 'hidden' then LootFrame:Hide() end
if arg and arg[1] == 'missing' then LootFrame = nil end
if arg and (arg[1] == 'xloot' or arg[1] == 'plumber') then
    LootFrame:Hide()
    LootFrame.IsEventRegistered = function() return false end
    if arg[1] == 'xloot' then
        XLootFrame = Frame(); XLootFrame:Show(); XLootFrame.slots = {}
    else
        PlumberLootWindow = Frame(); PlumberLootWindow:Show(); PlumberLootWindow.activeFrames = {}
    end
end
local queue = {}
C_Timer = { After = function(_, fn) queue[#queue + 1] = fn end }
local function Flush()
    local iterations = 0
    while #queue > 0 do
        local pending = queue; queue = {}
        for _, fn in ipairs(pending) do fn() end
        iterations = iterations + 1
        assert(iterations < 100, 'refresh loop')
    end
end
wipe = function(t) for k in pairs(t) do t[k] = nil end end
GetTime = function() return 100 end
GetBuildInfo = function() return '1.60.1', '70862', '', 16001 end
UnitClass = function() return 'Warrior', 'WARRIOR' end
NUM_BAG_SLOTS = 1
Enum = { LootSlotType = { Item = 1 }, BagIndex = { ReagentBag = 2 } }
bit = { band = function(a, b)
    local r, p = 0, 1
    while a > 0 and b > 0 do
        if a % 2 == 1 and b % 2 == 1 then r = r + p end
        a, b, p = math.floor(a / 2), math.floor(b / 2), p * 2
    end
    return r
end }
local combat, cursor, cursorSource, pickupWrong, refuseDelete = false, nil, nil, false, false
local inventory, lootItems, itemData, free, families, questItems = {}, {}, {}, {}, {}, {}
local deleted, picked, cleared = {}, {}, 0
local function Link(id) return '|Hitem:' .. id .. ':0:0:0|h[Item ' .. id .. ']|h' end
local function Item(id, count, guid)
    return { itemID = id, stackCount = count, hyperlink = Link(id), quality = 0, itemGUID = guid, iconFileID = id + 10000 }
end
InCombatLockdown = function() return combat end
CursorHasItem = function() return cursor ~= nil end
GetCursorInfo = function() if cursor then return 'item', cursor end end
ClearCursor = function() cursor = nil; cursorSource = nil; cleared = cleared + 1 end
C_Container = {
    GetContainerNumSlots = function(b) return b == 0 and 3 or ((b == 1 or b == 2) and 1 or 0) end,
    GetContainerNumFreeSlots = function(b) return free[b] or 0, families[b] or 0 end,
    GetContainerItemInfo = function(b, s) return inventory[b * 1000 + s] end,
    GetContainerItemQuestInfo = function(b, s)
        local info = inventory[b * 1000 + s]
        return info and info.quest and { isQuestItem = true } or {}
    end,
    PickupContainerItem = function(b, s)
        picked[#picked + 1] = { b, s }
        cursorSource = b * 1000 + s
        cursor = pickupWrong and 999999 or inventory[cursorSource].itemID
    end,
}
DeleteCursorItem = function()
    if refuseDelete then return end
    deleted[#deleted + 1] = cursorSource
    inventory[cursorSource] = nil
    free[0] = free[0] + 1
    cursor, cursorSource = nil, nil
end
GetItemInfo = function(id)
    if type(id) == 'string' then id = tonumber(id:match('item:(%d+)')) end
    local data = itemData[id]
    if not data or data.pending then return end
    return 'Item ' .. id, Link(id), data.quality or 0, 10, 0, '', '', data.maxStack or 20,
        '', 1, data.price, data.class or 15, data.subclass or 0, data.bindType or 0, nil, nil, data.reagent
end
C_Item = { GetItemInfo = GetItemInfo, GetItemFamily = function(id) return itemData[id].family or 0 end }
local taken = {}
LootSlot = function(slot)
    taken[#taken + 1] = slot
    lootItems[slot] = nil
end
GetNumLootItems = function() return #lootItems end
GetLootSlotType = function(slot) return lootItems[slot] and (lootItems[slot].type or 1) end
GetLootSlotLink = function(slot) return lootItems[slot] and Link(lootItems[slot].id) end
GetLootSlotInfo = function(slot)
    local item = lootItems[slot]
    if item then return item.id + 10000, 'Loot', item.count or 1, nil, 0, item.locked or false, item.quest end
end
Auctionator = { API = { v1 = {
    GetAuctionPriceByItemLink = function(_, link)
        local id = tonumber(link:match('item:(%d+)'))
        return itemData[id] and itemData[id].auction
    end,
    GetAuctionAgeByItemLink = function(_, link)
        local id = tonumber(link:match('item:(%d+)'))
        return itemData[id] and (itemData[id].age or 0)
    end,
} } }
local ns = {}
assert(loadfile('LootTriage.lua'))('LootTriage', ns)
ns.NeededForQuest = function(id) return questItems[id] end
ns.IsLeftover = function() return false end
ns.QuestClassItem = function(_, class) if class == ns.CLASS_QUEST then return "kept" end end
ns.UpdateVisualIndex = noop
assert(loadfile('Bags.lua'))('LootTriage', ns)
assert(loadfile('Loot.lua'))('LootTriage', ns)
assert(loadfile('Replacements.lua'))('LootTriage', ns)
assert(loadfile('ReplacementWindow.lua'))('LootTriage', ns)
ns.AddTooltipLine, ns.ShowWhatsNew, ns.RegisterSettings = noop, noop, noop
ns.CollectContainerFrames, ns.HookContainerFrames, ns.HookBaganator = noop, noop, noop
local messages = {}
ns.Print = function(message) messages[#messages + 1] = message end
-- OnAddonLoaded resolves the actual defaults and the bag scanner's private db.
ns.events.scripts.OnEvent(nil, 'ADDON_LOADED', 'LootTriage')
assert(ns.db.makeRoomPanel and not ns.db.trashButton and not ns.db.doubleClickLoot,
    'new panel does not opt in to the old destructive shortcuts')
local function Reset()
    -- Let queued flags clear before replacing the fixture; discarding callbacks
    -- alone would leave the real coalescing scheduler permanently queued.
    Flush()
    taken = {}
    queue, deleted, picked, messages = {}, {}, {}, {}
    combat, cursor, pickupWrong, refuseDelete = false, nil, false, false
    free, families, questItems = { [0] = 0, [1] = 0 }, { [1] = 32 }, {}
    itemData = { [100] = { price = 4 }, [101] = { price = 20 },
        [200] = { price = 48 }, [201] = { price = 35 } }
    inventory = { [1] = Item(100, 3, 'small'), [2] = Item(101, 1, 'other'), [3] = Item(100, 10, 'large') }
    lootItems = { { id = 200 }, { id = 201 } }
    ns.db.keep = {}; ns.db.maxQuality = 1; ns.db.lootAdvice = true; ns.db.makeRoomPanel = true
    ns.db.auctionPrices = false
    ns.OnLootClosed(); ns.OnLootOpened(); Flush()
    return ns.GetReplacementOffers()[1]
end
local function Rejected(offer, name)
    local before = #deleted
    local ok = ns.MakeRoomForLoot(offer)
    assert(not ok and #deleted == before and #taken == 0, name)
end
Reset()
ns.OnLootClosed()
local delayed = lootItems
lootItems = {}
ns.OnLootOpened()
C_Timer.After(0, function() lootItems = delayed end)
Flush()
assert(ns.replacementWindow:IsShown() and ns.replacementWindow.offer.lootSlot == 1,
    'late loot data opens the comparison even without a visible Blizzard window')
SlashCmdList = {}
RED_FONT_COLOR = { WrapTextInColorCode = function(_, text) return text end }
assert(loadfile('Settings.lua'))('LootTriage', ns)
ns.OnLootClosed()
SlashCmdList.LOOTTRIAGE('replace')
Flush()
assert(ns.replacementWindow:IsShown() and #deleted == 0, 'manual refresh only shows the comparison')
combat = true
SlashCmdList.LOOTTRIAGE('replace')
assert(messages[#messages]:find('combat') and #deleted == 0, 'manual refresh explains combat restrictions')
local offer = Reset()
assert(offer.itemID == 100 and offer.count == 3 and offer.value == 12 and offer.lootValue == 48,
    'highest-value loot pairs with cheapest WHOLE physical stack')
assert(#ns.GetReplacementOffers() == 2, 'one offer for each worthwhile loot pair')
local discard, take, gain = ns.ReplacementText(offer)
assert(discard:find('3 x', 1, true) and discard:find('12c (vendor)', 1, true)
    and take:find('48c (vendor)', 1, true) and gain:find('36c', 1, true), 'explicit values and gain')
local w = ns.replacementWindow
assert(w:IsShown() and w.offer.itemID == 100 and w.makeRoom.enabled, 'panel opens alongside loot')
assert(w.discard.icon.texture == 10100 and w.discard.count.text == '3'
    and w.discard.name.text == Link(100), 'discard card shows physical icon/count, not the merged quantity of thirteen')
assert(w.discard.details.text:find('12c (vendor)', 1, true)
    and w.discard.details.text:find('Bag 0, slot 1', 1, true), 'discard value and exact location retained')
assert(w.take.icon.texture == 10200 and w.take.count.text == '1'
    and w.take.name.text == Link(200), 'incoming card shows icon and explicit singleton quantity')
local hovered
GameTooltip = { SetOwner = noop, SetHyperlink = function(_, link) hovered = link end, Show = noop, Hide = noop }
w.discard.scripts.OnEnter(w.discard)
assert(hovered == Link(100) and #deleted == 0, 'discard hover shows its native item tooltip without acting')
w.take.scripts.OnEnter(w.take)
assert(hovered == Link(200), 'incoming hover uses incoming item link')

w.next.scripts.OnClick(); assert(w.offer.lootSlot == 2, 'can choose the second loot item')
assert(w.discard.count.text == tostring(w.offer.count) and w.take.icon.texture == 10201, 'paging refreshes both item cards')
w.previous.scripts.OnClick(); assert(w.offer.lootSlot == 1, 'can return to first loot item')
assert(w.makeRoom.text == 'Replace', 'single-click action is labelled Replace')
w.makeRoom.scripts.OnClick()
assert(#deleted == 1, 'one click deletes without a popup')
Flush()
assert(#deleted == 1 and deleted[1] == 1 and inventory[3].stackCount == 10,
    'Replace deletes the exact small stack, never the merged root or another stack')
assert(not w:IsShown(), 'panel hides once a free slot exists')
assert(not ns.MakeRoomForLoot(offer) and #deleted == 1, 'same offer cannot delete twice')
assert(#taken == 1 and taken[1] == 1 and lootItems[2], 'takes only the selected loot')
Reset(); w.next.scripts.OnClick(); w.makeRoom.scripts.OnClick(); Flush()
assert(#taken == 1 and taken[1] == 2 and lootItems[1] and deleted[1] == 2, 'second offer takes second slot')
offer = Reset(); lootItems[1].locked = true; Rejected(offer, 'locked loot')
local savedLootSlot = LootSlot
offer = Reset(); LootSlot = nil; Rejected(offer, 'missing loot API'); LootSlot = savedLootSlot
-- Forever: obtain the GUID from the physical bag slot, even when the
-- container info has no GUID. A blocked direct request must never fall back.
ItemLocation = { CreateFromBagAndSlot = function(_, bag, slot) return bag * 1000 + slot end }
C_Item.GetItemGUID = function(location) return location == 1 and 'pants' or nil end
local calls = 0
C_Item.DeleteItem = function(guid)
    calls = calls + 1
    assert(guid == 'pants', 'use the displayed physical stack GUID')
    C_Timer.After(0, function() inventory[1] = nil; free[0] = 1 end)
end
Reset()
inventory[1].itemGUID = nil
w.makeRoom.scripts.OnClick()
assert(calls == 1 and #picked == 0 and #taken == 0, 'direct click waits for actual deletion')
Flush()
assert(#taken == 1 and taken[1] == 1 and inventory[3].stackCount == 10, 'loot after GUID deletion')
C_Item.DeleteItem = function() calls = calls + 1 end
Reset(); w.makeRoom.scripts.OnClick(); Flush()
assert(calls == 2 and #picked == 0 and #taken == 0 and not ns.loot.pendingReplacement
    and ns.loot.replaceStatus:find('C_Item.DeleteItem', 1, true), 'silent block never retries deletion')
C_Item.DeleteItem = function() calls = calls + 1; error('blocked') end
Reset(); w.makeRoom.scripts.OnClick(); Flush()
assert(calls == 3 and #picked == 0 and #taken == 0 and ns.loot.replaceStatus:find('blocked'),
    'direct refusal reports the error without falling back')
Reset(); C_Item.GetItemGUID = function() return 'changed' end
w.makeRoom.scripts.OnClick(); Flush()
assert(calls == 3 and #picked == 0 and #taken == 0, 'changed physical GUID rejects the click')
C_Item.GetItemGUID, ItemLocation = nil, nil
Reset(); inventory[1].itemGUID = nil; ns.UpdateReplacementWindow()
w.makeRoom.scripts.OnClick(); Flush()
assert(calls == 3 and #picked == 0 and #taken == 0, 'missing GUID fails closed')
C_Item.DeleteItem = nil
local delete = DeleteCursorItem
-- Slot contents and the free-space counter can update in separate frames.
DeleteCursorItem = function()
    delete()
    free[0] = 0
    C_Timer.After(0, function()
        free[0] = 1
        ns.events.scripts.OnEvent(nil, 'BAG_UPDATE_DELAYED')
    end)
end
Reset(); w.makeRoom.scripts.OnClick()
assert(#taken == 0, 'empty slot alone is insufficient')
SlashCmdList.LOOTTRIAGE('replace')
Flush()
assert(#deleted == 1 and #taken == 1 and taken[1] == 1, 'wait for bag capacity even during manual refresh')
DeleteCursorItem = delete
ERR_INV_FULL = 'Inventory full'
local requests
LootSlot = function(slot)
    requests = requests + 1
    if requests == 1 then
        ns.events.scripts.OnEvent(nil, 'UI_ERROR_MESSAGE', 1, ERR_INV_FULL)
        ns.events.scripts.OnEvent(nil, 'UI_ERROR_MESSAGE', 1, ERR_INV_FULL)
    else
        savedLootSlot(slot)
        ns.OnLootSlotCleared(slot)
    end
end
requests = 0
Reset(); w.makeRoom.scripts.OnClick(); Flush()
assert(requests == 2 and #deleted == 1 and #taken == 1, 'inventory full retries only the pickup once')
SlashCmdList.LOOTTRIAGE('status')
assert(messages[#messages]:find('slot cleared'), 'status reports the observed result')
requests = 0
Reset(); w.makeRoom.scripts.OnClick(); lootItems[1].id = 201; Flush()
assert(requests == 1 and #deleted == 1 and #taken == 0, 'retry refuses changed loot')
requests = 0
LootSlot = function()
    requests = requests + 1
    ns.events.scripts.OnEvent(nil, 'UI_ERROR_MESSAGE', 2, 'Unique item limit')
end
Reset(); w.makeRoom.scripts.OnClick(); Flush()
assert(requests == 1 and messages[#messages]:find('Unique item limit'), 'other errors reported without retry')
LootSlot = savedLootSlot
DeleteCursorItem = function()
    local slot = cursorSource
    deleted[#deleted + 1] = slot
    cursor, cursorSource = nil, nil
    C_Timer.After(0, function() inventory[slot] = nil; free[0] = 1 end)
end
offer = Reset(); w.makeRoom.scripts.OnClick()
assert(#taken == 0 and not ns.MakeRoomForLoot(offer), 'wait for bag update and block repeated clicks')
Flush()
assert(#taken == 1 and taken[1] == 1 and #deleted == 1, 'delayed deletion takes loot once')
Reset(); w.makeRoom.scripts.OnClick(); lootItems[1].id = 201; Flush()
assert(#taken == 0, 'changed loot is never taken')
Reset(); w.makeRoom.scripts.OnClick(); ns.OnLootClosed(); ns.OnLootOpened(); Flush()
assert(#taken == 0, 'never loot from a later window')
DeleteCursorItem = delete
Reset()
LootSlot = function(slot)
    assert(not inventory[1] and free[0] == 1, 'old stack removed before loot request')
    inventory[1] = Item(lootItems[slot].id, 1, 'received')
    free[0] = 0
    lootItems[slot] = nil
    ns.OnLootSlotCleared(slot)
end
w.makeRoom.scripts.OnClick(); Flush()
assert(inventory[1].itemID == 200 and not ns.loot.pendingReplacement and #deleted == 1,
    'loot received and pending action cleared')
Reset()
LootSlot = function() error('game blocked loot') end
w.makeRoom.scripts.OnClick(); Flush()
assert(#deleted == 1 and not ns.loot.pendingReplacement and messages[#messages]:find('stopped'),
    'blocked loot reports failure without another deletion')
LootSlot = savedLootSlot
offer = Reset(); inventory[1].stackCount = 4
w.makeRoom.scripts.OnClick()
assert(#deleted == 0, 'Replace revalidates the displayed stack before deletion')
-- Keep protects all copies and recomputes the next cheapest offer.
offer = Reset(); w.keep.scripts.OnClick(); Flush()
assert(ns.db.keep[100] and #deleted == 0 and #ns.GetReplacementOffers() == 1
    and ns.GetReplacementOffers()[1].itemID == 101, 'Keep excludes all copies and repairs pairings')
-- Every destructive click revalidates state even BEFORE queued events fire.
offer = Reset(); inventory[1].stackCount = 4; Rejected(offer, 'changed stack count')
offer = Reset(); inventory[1].hyperlink = Link(100) .. 'changed'; Rejected(offer, 'changed exact item link')
offer = Reset(); inventory[1].itemGUID = 'replacement'; Rejected(offer, 'same-looking different stack GUID')
offer = Reset(); inventory[1], inventory[3] = inventory[3], inventory[1]; Rejected(offer, 'moved stack')
offer = Reset(); inventory[1].isLocked = true; Rejected(offer, 'locked stack')
offer = Reset(); combat = true; Rejected(offer, 'combat')
ns.UpdateReplacementWindow(); assert(not w:IsShown(), 'combat hides panel')
offer = Reset(); cursor = 123; Rejected(offer, 'occupied cursor'); ns.UpdateReplacementWindow()
assert(not w.makeRoom.enabled and cursor == 123, 'unrelated cursor item is never cleared')
offer = Reset(); free[0] = 1; Rejected(offer, 'space already available')
offer = Reset(); ns.db.keep[100] = true; Rejected(offer, 'new explicit keep rule')
offer = Reset(); inventory[1].quest = true; Rejected(offer, 'new quest binding')
offer = Reset(); questItems[100] = true; Rejected(offer, 'new quest requirement')
offer = Reset(); inventory[1].quality = 1; itemData[100].class = ns.CLASS_QUEST; Rejected(offer, 'protected quest class')
offer = Reset(); inventory[1].quality = 2; Rejected(offer, 'quality exceeds limit')
offer = Reset(); inventory[1].quality = 1; itemData[100].class = 7; Rejected(offer, 'protected reagent category')
offer = Reset(); lootItems[1].id = 201; Rejected(offer, 'changed loot identity')
offer = Reset(); lootItems[1].count = 2; Rejected(offer, 'changed loot quantity')
offer = Reset(); itemData[200].price = 47; Rejected(offer, 'changed incoming valuation')
offer = Reset(); itemData[100].price = 5; Rejected(offer, 'changed outgoing valuation')
offer = Reset(); itemData[100].pending = true; Rejected(offer, 'uncached bag item fails closed')
offer = Reset(); itemData[200].pending = true; Rejected(offer, 'uncached loot fails closed')
offer = Reset(); ns.db.makeRoomPanel = false; Rejected(offer, 'panel disabled before click')
offer = Reset(); ns.db.lootAdvice = false; Rejected(offer, 'loot advice disabled before click')
offer = Reset(); ns.OnLootClosed()
assert(not w:IsShown() and #deleted == 0, 'closing loot hides the panel without deleting')
Rejected(offer, 'loot closed')
offer = Reset(); ns.OnLootClosed(); ns.OnLootOpened(); Rejected(offer, 'old offer cannot act in a new session')
-- Recount partial stack and profession bag room at click time.
offer = Reset(); inventory[2] = Item(200, 19, 'partial'); Rejected(offer, 'loot now fits existing partial stack')
offer = Reset(); itemData[200].family = 32; free[1] = 1; Rejected(offer, 'loot now fits profession bag')
offer = Reset(); pickupWrong = true; Rejected(offer, 'unexpected cursor identity')
assert(cursor == nil, 'failed pickup is returned instead of destroying the wrong item')
offer = Reset(); refuseDelete = true; Rejected(offer, 'native deletion refusal')
assert(cursor == nil and inventory[1], 'native refusal returns original item to its bag')
-- Quest priority is not displayed as an infinite or guaranteed monetary gain.
offer = Reset(); lootItems[1].quest = true; itemData[200].price = 0; ns.OnOptionsChanged(); Flush()
offer = ns.GetReplacementOffers()[1]
assert(offer.lootKind == 'quest', 'quest priority preserved')
discard, take, gain = ns.ReplacementText(offer)
assert(take:find('Quest priority', 1, true) and gain:find('no monetary gain', 1, true), 'honest quest explanation')
-- Read-only rendering must not delete, protect, or use a BetterBags root.
offer = Reset(); ns.UpdateReplacementWindow(); ns.UpdateReplacementWindow()
assert(#deleted == 0 and not next(ns.db.keep), 'rendering is non-destructive')
-- Counts refresh with loot changes; missing artwork uses a neutral fallback.
offer = Reset(); lootItems[1].count = 2; ns.OnOptionsChanged(); Flush()
assert(w.take.count.text == '2' and w.discard.count.text == tostring(w.offer.count), 'updated loot quantity reaches the card')
offer = Reset()
local getInfo = C_Item.GetItemInfo
inventory[1].iconFileID = nil
C_Item.GetItemInfo = function() return nil end
ns.UpdateReplacementWindow()
assert(w.discard.icon.texture == 134400 and w.discard.count.text == '3', 'uncached artwork keeps a fallback icon and exact count')
C_Item.GetItemInfo = getInfo
offer = Reset()
-- Real auction price engine: both incoming and outgoing source flags survive
-- evaluation and pairing, and cut/age changes invalidate a pending offer.
ns.db.auctionPrices = true
inventory[1].quality, inventory[3].quality = 1, 1
itemData[100].auction, itemData[100].quality = 8, 1
itemData[200].auction, itemData[200].quality = 100, 1
itemData[201].auction, itemData[201].quality = 60, 1
ns.events.scripts.OnEvent(nil, 'AUCTION_HOUSE_CLOSED')
ns.OnOptionsChanged(); Flush()
local auctionOffer
for _, entry in ipairs(ns.GetReplacementOffers()) do if entry.itemID == 100 then auctionOffer = entry end end
assert(auctionOffer and auctionOffer.auction and auctionOffer.lootAuction, 'live auction sources retained')
discard, take, gain = ns.ReplacementText(auctionOffer)
assert(discard:find('auction estimate', 1, true) and take:find('auction estimate', 1, true)
    and gain:find('Estimated gain', 1, true), 'auction valuations explicitly labelled as estimates')
ns.db.auctionCutPercent = 15
Rejected(auctionOffer, 'auction settings changed before click')
ns.db.auctionCutPercent = 0
for _, data in pairs(itemData) do data.age = 30 end
ns.events.scripts.OnEvent(nil, 'AUCTION_HOUSE_CLOSED')
ns.OnOptionsChanged(); Flush()
for _, entry in ipairs(ns.GetReplacementOffers()) do
    assert(not entry.auction and not entry.lootAuction, 'stale auction data falls back to vendor prices')
end
-- Imported 1.2.3 crate handling must survive the fork merge. Crates remain
-- zero-value candidates regardless of quality/reagent rules, unless kept.
offer = Reset()
itemData[248549] = { price = 0, class = 7, quality = 2 }
inventory[1] = Item(248549, 1, 'waylaid')
inventory[1].quality = 2
ns.db.keepWaylaidCrates, ns.db.keepReagents = false, true
ns.OnOptionsChanged(); Flush()
offer = ns.GetReplacementOffers()[1]
assert(offer and offer.itemID == 248549 and offer.value == 0,
    'Waylaid crate is a zero-value candidate despite quality and reagent protection')
ns.db.keepWaylaidCrates = true
ns.OnOptionsChanged(); Flush()
for _, entry in ipairs(ns.GetReplacementOffers()) do
    assert(entry.itemID ~= 248549, 'explicit Waylaid crate protection excludes it')
end
print('PASS: replacement comparisons, single-click Replace, exact physical deletion, Keep, paging, protections, stale-state safety, stack/profession capacity, combat, cursor and native refusal')

-- Upstream 1.2.4: reagent-slot candidates can only replace fitting loot.
Reset()
itemData[248549] = { price = 0, class = 7, quality = 2 }
inventory[2001] = Item(248549, 1, 'reagent-crate')
ns.db.keepWaylaidCrates = false
itemData[201].reagent = true
ns.OnLootClosed(); ns.OnLootOpened(); Flush()
assert(ns.lootPairs[1].bag == 0, 'non-reagent loot must use a regular bag candidate')
assert(ns.lootPairs[2].bag == 2, 'reagent loot may replace the cheap reagent-slot crate')
families[2] = 32
itemData[201].family = 0
ns.OnLootClosed(); ns.OnLootOpened(); Flush()
assert(ns.lootPairs[2].bag == 0, 'profession bag rejects mismatched item families')
itemData[201].family = 32
ns.OnLootClosed(); ns.OnLootOpened(); Flush()
assert(ns.lootPairs[2].bag == 2, 'profession bag accepts matching item families')
print('PASS: reagent-slot and profession-family replacement pairing')
