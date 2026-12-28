-- Run from the repository root: lua5.1 tests/betterbags.lua
local root = './'
local function noop() end
local function frame()
  local f = {shown=true, hooks={}, textures={}}
  setmetatable(f, {__index=function(_, k) return noop end})
  function f:IsVisible() return self.shown end
  f.IsShown=f.IsVisible
  function f:Show() self.shown=true end
  function f:Hide() self.shown=false end
  function f:HookScript(k, fn) self.hooks[k]=fn end
  function f:GetFrameLevel() return 2 end
  function f:GetWidth() return 37 end
  f.GetHeight=f.GetWidth
  function f:CreateTexture() local t=frame(); self.textures[#self.textures+1]=t; return t end
  function f:CreateFontString() return frame() end
  function f:GetFont() return nil end
  function f:SetAtlas(a) self.atlas=a end
  function f:GetParent() return nil end
  return f
end
CreateFrame=frame
C_Timer={After=noop}
GetTime=function() return 100 end
wipe=function(t) for k in pairs(t) do t[k]=nil end end
local inventory={['0:1']={itemID=100}, ['0:2']={itemID=100}}
C_Container={GetContainerItemInfo=function(b,s) return inventory[b..':'..s] end,
 GetContainerNumSlots=function() return 2 end, GetContainerItemQuestInfo=function() return {} end}
GetItemInfo=function() return 'item' end
GameTooltip=frame(); GameTooltip.lines={}
function GameTooltip:GetOwner() return self.owner end
function GameTooltip:AddLine(s) self.lines[#self.lines+1]=s end
IsShiftKeyDown=function() return false end
IsControlKeyDown=IsShiftKeyDown
IsAltKeyDown=function() return true end
local scanHook
local ns={LAST_ANY_BAG=4, MARK_OFF=0, MARK_ALL=2, SHOW_OFF=0, SHOW_ALWAYS=3,
 KEEP_CLICKS={{button='LeftButton',alt=true,name='Alt+Left-click'}}, loot={},lootPairs={},
 candidates={{bag=0,slot=2,itemID=100,count=3},{bag=0,slot=1,itemID=100,count=10}},
 SlotKey=function(b,s) return b..':'..s end, NormalBags=function() return {0} end,
 FreeSlots=function() return 0 end, WaitForItemInfo=noop,
 ScanBags=function() if scanHook then scanHook() end end,
 ItemClass=function(_,class,subclass) return class,subclass end, QuestClassItem=noop,
 NeededForQuest=function() return false end, IsProtected=function() return 'crafting material' end,
 OnOptionsChanged=noop, ValueText=function() return '1 copper' end,
 LootSlotOf=noop, KeepReason=function() return 'crafting material' end,
 DeleteButtonLine=function(owner) if rawget(owner,'delete') then return 'delete target',1,0,0 end end,
 db={keep={},markItems=0,highlightMode=3,count=5,keepClick=1,tooltipLines=true}}
assert(loadfile(root..'Bags.lua'))('LootTriage',ns)
assert(loadfile(root..'BetterBags.lua'))('LootTriage',ns)
local messages={}
local visual,button,rowButton=frame(),frame(),frame()
local data={bagid=0,slotid=1,itemInfo={itemID=100,currentItemCount=10},stackedCount=13,itemHash='hash',slotkey='root'}
local item={button=button,kind=1,GetItemData=function() return data end}
local slotInfo={stacks={GetStackInfo=function() return {rootItem='root',slotkeys={root=true,child=true}} end},
 visibleItemsBySlotKey={root=true}, itemsBySlotKey={child={bagid=0,slotid=2,itemInfo={itemID=100}}}}
local modules={Events={RegisterMessage=function(_,k,fn) messages[k]=fn end},ItemFrame={},
 Constants={BAG_KIND={BACKPACK=1}},Items={GetAllSlotInfo=function() return {[1]=slotInfo} end}}
LibStub=function() return {GetAddon=function() return {GetModule=function(_,k) return modules[k] end} end} end
ns.InitBetterBags()
messages['item/NewButton'](nil,item,visual)
ns.ApplyHighlights()
assert(ns.overlays[visual].rank==1 and ns.overlays[visual].entry.slot==2 and ns.overlays[visual].combined)
assert(ns.hookedBagButtons[button] and not ns.hookedBagButtons[visual])
local n=0; for _ in pairs(ns.overlays) do n=n+1 end; assert(n==1)
assert(loadfile(root..'Tooltip.lua'))('LootTriage',ns)
local function tooltip(owner)
 GameTooltip.owner=owner; GameTooltip.lines={}; ns.AddTooltipLine(GameTooltip,{id=100}); return table.concat(GameTooltip.lines,'\n')
end
assert(tooltip(button):find('3 items in bag 0, slot 2',1,true))
assert(tooltip(button):find('Show Bags',1,true))
button.hooks.OnClick(button,'LeftButton'); assert(ns.db.keep[100]); button.hooks.OnClick(button,'LeftButton'); assert(not ns.db.keep[100])
messages['item/UpdatedRow'](nil,{button=item,rowButton=rowButton,frame=frame()})
ns.ApplyHighlights(); assert(ns.hookedBagButtons[rowButton]); assert(tooltip(rowButton):find('delete candidate #1',1,true))
-- BetterBags entries must resolve before generic GetBagID/GetID methods.
function rowButton:GetBagID() return 4 end
function rowButton:GetID() return 99 end
local b,s=ns.ButtonSlot(rowButton); assert(b==0 and s==1)
ns.db.tooltipLines=false; assert(tooltip(rowButton)=='')
local delete=frame(); delete.delete=true; assert(tooltip(delete)=='delete target')
ns.db.tooltipLines=true
ns.db.markItems=2; ns.ApplyHighlights(); assert(visual.textures[#visual.textures].atlas=='worldquest-icon-tailoring')
ns.db.markItems=0; wipe(ns.candidates); ns.ApplyHighlights(); assert(tooltip(rowButton):find('crafting material',1,true))
for _, key in ipairs({'blank','released','staticData','isVirtual'}) do
 item[key]=true; assert(not ns.ButtonSlot(rowButton)); item[key]=nil
end
item.kind=2; assert(not ns.ButtonSlot(rowButton)); item.kind=1
data.isItemEmpty=true; assert(not ns.ButtonSlot(rowButton)); data.isItemEmpty=nil
messages['item/Clearing'](nil,item); assert(not ns.ButtonSlot(rowButton)); assert(not ns.overlays[visual]:IsShown())
local default=frame(); function default:GetBagID() return 0 end; function default:GetID() return 2 end
b,s=ns.ButtonSlot(default); assert(b==0 and s==2)
-- Upstream 1.2.2 Baganator fixes must coexist with the BetterBags fork.
local junk
Baganator={API={RegisterJunkPlugin=function(_,_,fn) junk=fn end,RequestItemButtonsRefresh=noop}}
ns.HookBaganator()
ns.db.highlightMode=0
ns.ApplyHighlights()
inventory['0:1']={itemID=100,quality=0,hasNoValue=false}
inventory['0:2']={itemID=101,quality=1}
inventory['0:3']={itemID=102,quality=0,hasNoValue=true}
assert(junk(0,1) and not junk(0,2) and not junk(0,3), 'gray vendor junk remains junk without highlights')
ns.db.highlightMode=3
ns.candidates[1]={bag=0,slot=2,itemID=101,count=1}
ns.ApplyHighlights()
assert(junk(0,2), 'highlighted white candidate is added to Baganator junk')
local scans=0
scanHook=function()
 scans=scans+1
 wipe(ns.candidates)
 ns.candidates[1]={bag=0,slot=1,itemID=101,count=1}
end
inventory['0:1'],inventory['0:2']=inventory['0:2'],{itemID=103,quality=1}
ns.NoteBagsChanged()
assert(not junk(0,2) and junk(0,1) and scans==1, 'sorting rescan follows moved item before queued rebuild')
print('PASS: BetterBags merged stacks, grid/list tooltips, keep clicks, exclusions and marks; Baganator gray junk and synchronous sorting rescan')
