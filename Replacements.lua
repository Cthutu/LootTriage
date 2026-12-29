-- Physical-stack replacement offers. No BetterBags button is clicked: merged
-- icons need not represent the stack LootTriage ranked for deletion.
local _, ns = ...

local function BagIdentity(bag, slot)
    local info = C_Container.GetContainerItemInfo(bag, slot)
    if not info then return end
    local guid = info.itemGUID
    if C_Item and C_Item.GetItemGUID and ItemLocation and ItemLocation.CreateFromBagAndSlot then
        guid = C_Item.GetItemGUID(ItemLocation:CreateFromBagAndSlot(bag, slot)) or guid
    end
    return info, guid
end

local function SameStack(offer)
    local info, guid = BagIdentity(offer.bag, offer.slot)
    return info and not info.isLocked and info.itemID == offer.itemID
        and info.hyperlink == offer.link and (info.stackCount or 1) == offer.count
        and (not offer.guid or guid == offer.guid)
end

local function LootIdentity(slot)
    local link = GetLootSlotLink(slot)
    local _, _, count, _, _, locked = GetLootSlotInfo(slot)
    if locked then return end
    return link, count or 1
end

-- Copy scalar fields: lootPairs and scan candidates are pooled/mutated. A
-- displayed offer must retain exactly what the player saw, not follow a new pair.
function ns.GetReplacementOffers()
    local loot, result = ns.loot, {}
    if loot.pendingReplacement or not ns.db or not ns.db.makeRoomPanel or not ns.db.lootAdvice
        or not loot.open or not loot.session or ns.FreeSlots() > 0 then return result end
    for slot, pair in pairs(ns.lootPairs) do
        if pair.worth and pair.rank and ns.PairValid(pair) and pair.link then
            local kind, value, auction = ns.EvaluateReplacementLoot(slot)
            local link, count = LootIdentity(slot)
            local info, guid = BagIdentity(pair.bag, pair.slot)
            if (kind == "item" or kind == "quest") and link and info
                and info.hyperlink == pair.link and (info.stackCount or 1) == pair.count
                and (kind == "quest" or value > pair.value) then
                result[#result + 1] = { generation = loot.generation, lootSlot = slot,
                    lootLink = link, lootCount = count, lootKind = kind,
                    lootValue = value, lootAuction = not not auction,
                    bag = pair.bag, slot = pair.slot, itemID = pair.itemID,
                    link = pair.link, count = pair.count, guid = guid,
                    icon = info.iconFileID, lootIcon = select(1, GetLootSlotInfo(slot)),
                    value = pair.value, auction = not not pair.auction, rank = pair.rank }
            end
        end
    end
    table.sort(result, function(a, b) return a.rank < b.rank end)
    return result
end

local function Money(value)
    return GetMoneyString and GetMoneyString(value, true) or (value .. "c")
end

local function Price(value, auction)
    if auction then return Money(value) .. " (auction estimate)" end
    return Money(value) .. " (vendor)"
end

function ns.ReplacementItemDetails(offer)
    return Price(offer.value, offer.auction)
            .. ("\nBag %d, slot %d — one physical stack"):format(offer.bag, offer.slot),
        offer.lootKind == "quest" and "Quest priority (not a monetary upgrade)"
            or Price(offer.lootValue, offer.lootAuction)
end

function ns.ReplacementText(offer)
    local discard = ("Discard: %d x %s\n%s\nBag %d, slot %d — one whole physical stack"):format(
        offer.count, offer.link, Price(offer.value, offer.auction), offer.bag, offer.slot)
    local take = ("Take: %d x %s\n%s"):format(offer.lootCount, offer.lootLink,
        offer.lootKind == "quest" and "Quest priority (not a monetary upgrade)"
            or Price(offer.lootValue, offer.lootAuction))
    local gain = offer.lootKind == "quest" and "Quest item: no monetary gain claimed."
        or ((offer.auction or offer.lootAuction) and "Estimated gain: " or "Vendor-value gain: ")
            .. Money(offer.lootValue - offer.value)
    return discard, take, gain
end

local CHANGED = "The replacement changed or is no longer safe. Review the refreshed offer."

-- Re-evaluate protections, exact stack identity, loot, prices and available
-- space at the moment of the Replace click.
function ns.ValidateReplacement(offer)
    local loot = ns.loot
    if loot.pendingReplacement or not offer or not ns.db or not ns.db.makeRoomPanel or not ns.db.lootAdvice
        or not loot.open or not loot.session or loot.generation ~= offer.generation
        or InCombatLockdown() or CursorHasItem() or ns.FreeSlots() > 0 then return nil, CHANGED end
    local pair = ns.lootPairs[offer.lootSlot]
    if not pair or not pair.worth or pair.bag ~= offer.bag or pair.slot ~= offer.slot
        or pair.itemID ~= offer.itemID or not SameStack(offer) then return nil, CHANGED end
    local link, count = LootIdentity(offer.lootSlot)
    if link ~= offer.lootLink or count ~= offer.lootCount then return nil, CHANGED end
    local kind, value, auction = ns.EvaluateReplacementLoot(offer.lootSlot)
    if kind ~= offer.lootKind or value ~= offer.lootValue or (not not auction) ~= offer.lootAuction then
        return nil, CHANGED
    end
    -- ScanBags applies ALL current keep, quest, quality and equipment rules.
    -- Refresh highlights afterwards because their candidate tables are pooled.
    ns.ScanBags()
    local candidate
    for _, entry in ipairs(ns.candidates) do
        if entry.bag == offer.bag and entry.slot == offer.slot then candidate = entry; break end
    end
    ns.ApplyHighlights()
    if not candidate or candidate.itemID ~= offer.itemID or candidate.link ~= offer.link
        or candidate.count ~= offer.count or candidate.value ~= offer.value
        or (not not candidate.auction) ~= offer.auction
        or (kind ~= "quest" and value <= candidate.value) then return nil, CHANGED end
    return offer
end

-- The bag slot can look empty before its capacity is available to the server.
-- Wait for both signals from the same bag. Never retry a deletion.
local function StopPickup(loot, reason)
    loot.pendingReplacement = nil
    loot.replaceStatus = "Automatic looting stopped. " .. reason
    ns.Print(loot.replaceStatus)
    ns.OnOptionsChanged()
end

local function TakeSelectedLoot(offer, retries)
    local loot = ns.loot
    if loot.pendingReplacement ~= offer then return end
    if not loot.open or loot.generation ~= offer.generation then
        return StopPickup(loot, "Loot window changed.")
    end
    if InCombatLockdown() or CursorHasItem() then
        return StopPickup(loot, "In combat or cursor occupied.")
    end
    local link, count = LootIdentity(offer.lootSlot)
    if link ~= offer.lootLink or count ~= offer.lootCount then
        return StopPickup(loot, "Selected loot changed or is locked.")
    end
    local occupied = C_Container.GetContainerItemInfo(offer.bag, offer.slot)
    local free = C_Container.GetContainerNumFreeSlots(offer.bag) or 0
    if occupied or free <= offer.freeBefore then
        if retries == 0 then
            return StopPickup(loot, occupied and (offer.deleteMethod .. " did not clear the discard slot. Check for a WoW prompt.")
                or "The bag did not report a free slot.")
        end
        C_Timer.After(0.05, function() TakeSelectedLoot(offer, retries - 1) end)
        return
    end

    -- Only an explicit inventory-full response permits one more pickup attempt.
    -- A binding prompt, silence, or another game error must never cause a retry.
    offer.attempts = offer.attempts + 1
    local attempt = offer.attempts
    offer.gameError = nil
    loot.replaceStatus = "Slot free. Requested loot slot " .. offer.lootSlot .. " (attempt " .. attempt .. ")."
    local ok, err = pcall(LootSlot, offer.lootSlot)
    if loot.pendingReplacement ~= offer then return end
    if not ok then return StopPickup(loot, tostring(err)) end
    C_Timer.After(2, function()
        if loot.pendingReplacement ~= offer or offer.attempts ~= attempt then return end
        if GetLootSlotLink(offer.lootSlot) == offer.lootLink then
            return StopPickup(loot, offer.gameError or "Loot still available. Check for a prompt or take it manually.")
        end
        loot.pendingReplacement = nil
        loot.replaceStatus = "The selected loot left its slot."
        ns.OnOptionsChanged()
    end)
end

function ns.ReplacementError(code, message)
    local offer = ns.loot.pendingReplacement
    if not offer or offer.attempts == 0 then return end
    offer.gameError = message
    if offer.attempts == 1 and not offer.retryQueued
        and ((ERR_INV_FULL and message == ERR_INV_FULL) or (LE_GAME_ERR_INV_FULL and code == LE_GAME_ERR_INV_FULL)) then
        offer.retryQueued = true
        C_Timer.After(0.2, function()
            if offer.gameError == message then TakeSelectedLoot(offer, 0) end
        end)
    end
end

function ns.MakeRoomForLoot(offer)
    if type(LootSlot) ~= "function" then return false, "Looting unavailable. Nothing deleted." end
    local valid, reason = ns.ValidateReplacement(offer)
    if not valid then ns.OnOptionsChanged(); return false, reason end
    -- Request exactly one deletion on this click. A nil return from the
    -- Forever API is not evidence of success or permission to try again.
    if InCombatLockdown() or CursorHasItem() or not SameStack(valid) then return false, CHANGED end
    local direct = ns.IS_FOREVER and C_Item and type(C_Item.DeleteItem) == "function"
    if direct and (type(valid.guid) ~= "string" or valid.guid == "") then
        return false, "Cannot identify the physical stack. Nothing deleted."
    end
    valid.freeBefore = C_Container.GetContainerNumFreeSlots(valid.bag) or 0
    valid.attempts = 0
    valid.deleteMethod = direct and "C_Item.DeleteItem" or "Cursor deletion"
    ns.loot.replaceStatus = valid.deleteMethod .. " requested. Waiting for bag space."
    ns.loot.pendingReplacement = valid
    local requested, detail
    if direct then
        local ok, result = pcall(C_Item.DeleteItem, valid.guid)
        requested = ok and result ~= false
        if not ok then detail = tostring(result) end
    else
        requested = ns.DeletePairItem(valid)
        if requested and CursorHasItem() then
            ClearCursor()
            requested = false
        end
    end
    if not requested then
        ns.loot.pendingReplacement = nil
        ns.OnOptionsChanged()
        return false, valid.deleteMethod .. " failed. No loot requested." .. (detail and " " .. detail or "")
    end
    TakeSelectedLoot(valid, 40)
    ns.OnOptionsChanged()
    return true
end

function ns.KeepReplacementItem(offer)
    if not offer or not ns.loot.open or ns.loot.generation ~= offer.generation
        or not SameStack(offer) then return false, CHANGED end
    ns.SetKeep(offer.itemID, true)
    return true, "This item is now kept; all copies are excluded from deletion suggestions."
end
