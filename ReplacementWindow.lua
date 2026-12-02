-- A loot-side comparison panel, independent of BetterBags' merged icons.
local _, ns = ...
local window, selectedSlot
local POPUP = "LOOTTRIAGE_CONFIRM_MAKE_ROOM"

local function Refresh()
    if ns.QueueRefreshLoot then ns.QueueRefreshLoot() end
end

StaticPopupDialogs[POPUP] = {
    text = "%s\n\nDelete this entire stack permanently? This cannot be undone.\nAfterwards, take the loot normally.",
    button1 = "Delete stack", button2 = CANCEL,
    OnAccept = function(_, offer)
        local _, message = ns.MakeRoomForLoot(offer)
        ns.Print(message)
        Refresh()
    end,
    timeout = 0, whileDead = false, hideOnEscape = true,
    preferredIndex = 3,
}

local function New(kind, parent, template)
    local frame = CreateFrame(kind, nil, nil, template)
    frame:SetParent(parent)
    return frame
end

local function Label(parent, font, x, y, width)
    local text = parent:CreateFontString(nil, "ARTWORK", font)
    text:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    text:SetWidth(width)
    text:SetJustifyH("LEFT")
    text:SetWordWrap(true)
    return text
end

local function Button(parent, text, width, x, y, callback)
    local button = New("Button", parent, "UIPanelButtonTemplate")
    button:SetSize(width, 24)
    button:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", x, y)
    button:SetText(text)
    button:SetScript("OnClick", callback)
    return button
end

local function Select(delta)
    local offers = ns.GetReplacementOffers()
    for i, offer in ipairs(offers) do
        if offer.lootSlot == selectedSlot then
            local nextOffer = offers[i + delta]
            if nextOffer then selectedSlot = nextOffer.lootSlot end
            break
        end
    end
    ns.UpdateReplacementWindow()
end

local UNKNOWN_ICON = 134400
local function ItemIcon(icon, link)
    if icon then return icon end
    local getInfo = C_Item and C_Item.GetItemInfo or GetItemInfo
    return (getInfo and select(10, getInfo(link))) or UNKNOWN_ICON
end

local function ItemRow(parent, caption, y)
    local heading = Label(parent, "GameFontNormalSmall", 16, y, 408)
    heading:SetText(caption)
    local row = New("Button", parent)
    row:SetSize(408, 72)
    row:SetPoint("TOPLEFT", parent, "TOPLEFT", 16, y - 20)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(40, 40)
    row.icon:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
    row.count = row:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    row.count:SetPoint("BOTTOMRIGHT", row.icon, "BOTTOMRIGHT", -2, 2)
    row.count:SetShadowColor(0, 0, 0, 1)
    row.count:SetShadowOffset(1, -1)
    row.name = Label(row, "GameFontHighlight", 52, 0, 356)
    row.name:SetHeight(36)
    row.details = Label(row, "GameFontHighlightSmall", 52, -38, 356)
    row.details:SetHeight(34)
    row:SetScript("OnEnter", function(self)
        if not self.link then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetHyperlink(self.link)
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return row
end

local function UpdateItemRow(row, icon, link, count, details)
    row.link = link
    row.icon:SetTexture(ItemIcon(icon, link))
    row.count:SetText(tostring(count))
    row.name:SetText(link)
    row.details:SetText(details)
end

local function CreateWindow()
    local frame = New("Frame", UIParent, "BackdropTemplate")
    frame:SetSize(440, 396)
    frame:SetFrameStrata("DIALOG")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function(self) self:StartMoving() end)
    frame:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    frame:SetBackdrop({ bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", tile = true, tileSize = 16,
        edgeSize = 16, insets = { left = 4, right = 4, top = 4, bottom = 4 } })
    local anchor = LootFrame and LootFrame:IsShown() and LootFrame
        or (PlumberLootWindow and PlumberLootWindow:IsShown() and PlumberLootWindow)
        or (XLootFrame and XLootFrame:IsShown() and XLootFrame)
    if anchor then frame:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 8, 0)
    else frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0) end
    local title = Label(frame, "GameFontNormalLarge", 16, -16, 408)
    title:SetText("LootTriage — Make room")
    frame.position = Label(frame, "GameFontHighlightSmall", 16, -44, 408)
    frame.discard = ItemRow(frame, "DISCARD — entire stack", -66)
    frame.take = ItemRow(frame, "TAKE — incoming loot", -166)
    frame.gain = Label(frame, "GameFontNormal", 16, -272, 408)
    frame.gain:SetHeight(30)
    frame.makeRoom = Button(frame, "Make room", 125, 16, 57, function()
        local offer, reason = ns.ValidateReplacement(frame.offer)
        if not offer then ns.Print(reason); ns.OnOptionsChanged(); Refresh(); return end
        local discard, take, gain = ns.ReplacementText(offer)
        local discardIcon = ("|T%s:36:36|t "):format(ItemIcon(offer.icon, offer.link))
        local takeIcon = ("|T%s:36:36|t "):format(ItemIcon(offer.lootIcon, offer.lootLink))
        StaticPopup_Show(POPUP, discardIcon .. discard .. "\n\n" .. takeIcon .. take .. "\n\n" .. gain, nil, offer)
    end)
    frame.keep = Button(frame, "Keep this item", 145, 151, 57, function()
        StaticPopup_Hide(POPUP)
        local _, message = ns.KeepReplacementItem(frame.offer)
        ns.Print(message)
        Refresh()
    end)
    frame.previous = Button(frame, "<", 45, 324, 57, function() Select(-1) end)
    frame.next = Button(frame, ">", 45, 374, 57, function() Select(1) end)
    local hint = Label(frame, "GameFontHighlightSmall", 16, -352, 408)
    hint:SetText("Keep protects all copies. Make room asks before deleting one stack.\nNo automatic looting or bulk deletion. Drag this panel to move it.")
    ns.replacementWindow = frame
    return frame
end

function ns.UpdateReplacementWindow()
    local offers = ns.GetReplacementOffers()
    if InCombatLockdown() or #offers == 0 then
        if window then window.offer = nil; window:Hide() end
        StaticPopup_Hide(POPUP)
        if not ns.loot.open then selectedSlot = nil end
        return
    end
    local index = 1
    for i, offer in ipairs(offers) do if offer.lootSlot == selectedSlot then index = i; break end end
    local offer = offers[index]
    selectedSlot = offer.lootSlot
    window = window or CreateWindow()
    window.offer = offer
    window.position:SetText(("Replacement %d of %d — use < and > to choose loot"):format(index, #offers))
    local discard, take, gain = ns.ReplacementText(offer)
    local discardDetails, takeDetails = ns.ReplacementItemDetails(offer)
    UpdateItemRow(window.discard, offer.icon, offer.link, offer.count, discardDetails)
    UpdateItemRow(window.take, offer.lootIcon, offer.lootLink, offer.lootCount, takeDetails)
    window.gain:SetText(gain)
    window.previous:SetEnabled(index > 1)
    window.next:SetEnabled(index < #offers)
    local info = C_Container.GetContainerItemInfo(offer.bag, offer.slot)
    window.makeRoom:SetEnabled(not CursorHasItem() and info ~= nil and not info.isLocked)
    window.keep:SetEnabled(true)
    window:Show()
end

-- Hide immediately on combat; update action availability when the cursor or
-- locks change, even if the normal bag/loot refresh has not run yet.
local events = New("Frame", UIParent)
for _, event in ipairs({ "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "CURSOR_CHANGED", "ITEM_LOCK_CHANGED" }) do
    events:RegisterEvent(event)
end
events:SetScript("OnEvent", function() ns.UpdateReplacementWindow() end)
