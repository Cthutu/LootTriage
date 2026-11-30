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

local function CreateWindow()
    local frame = New("Frame", UIParent, "BackdropTemplate")
    frame:SetSize(440, 352)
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
    frame.discard = Label(frame, "GameFontHighlight", 16, -68, 408)
    frame.discard:SetHeight(80)
    frame.take = Label(frame, "GameFontHighlight", 16, -153, 408)
    frame.take:SetHeight(62)
    frame.gain = Label(frame, "GameFontNormal", 16, -222, 408)
    frame.gain:SetHeight(36)
    frame.makeRoom = Button(frame, "Make room", 125, 16, 57, function()
        local offer, reason = ns.ValidateReplacement(frame.offer)
        if not offer then ns.Print(reason); ns.OnOptionsChanged(); Refresh(); return end
        local discard, take, gain = ns.ReplacementText(offer)
        StaticPopup_Show(POPUP, discard .. "\n\n" .. take .. "\n\n" .. gain, nil, offer)
    end)
    frame.keep = Button(frame, "Keep this item", 145, 151, 57, function()
        StaticPopup_Hide(POPUP)
        local _, message = ns.KeepReplacementItem(frame.offer)
        ns.Print(message)
        Refresh()
    end)
    frame.previous = Button(frame, "<", 45, 324, 57, function() Select(-1) end)
    frame.next = Button(frame, ">", 45, 374, 57, function() Select(1) end)
    local hint = Label(frame, "GameFontHighlightSmall", 16, -307, 408)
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
    window.discard:SetText(discard)
    window.take:SetText(take)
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
