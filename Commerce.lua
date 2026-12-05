-- Azeroth Commune, la base, partie commerce : les marchands (les recettes et les maîtres : Recettes.lua ; l'hôtel des ventes :
-- HV.lua).
--   AzerothCommuneDB.vendors[npc]   : ce que chaque marchand vend, à quel prix, par combien, en stock limité ou non.
-- Rien ne se lit sans la fenêtre ouverte : parle aux marchands.
local _, ns = ...

-- Marchands : tout ce qu'ils vendent, au prix que paie ce perso (remises de réputation comprises).
local function scanMerchant()
  local id, info = ns.pnj()
  local items = {}
  for i = 1, GetMerchantNumItems() do
    local m = C_MerchantFrame.GetItemInfo(i)
    if m then
      local row = {
        id = (GetMerchantItemID and GetMerchantItemID(i)) or ns.itemIDOf(GetMerchantItemLink(i)), name = m.name, price = m.price,
        stack = m.stackCount, limited = (m.numAvailable or -1) >= 0 and m.numAvailable or nil,
      }
      if m.hasExtendedCost then -- payé en objets ou en monnaie (insignes, réputation…)
        row.cost_items = {}
        for j = 1, GetMerchantItemCostInfo(i) do
          local _, value, link, currency = GetMerchantItemCostItem(i, j)
          row.cost_items[j] = { id = ns.itemIDOf(link), currency = currency, qty = value }
        end
      end
      items[#items + 1] = row
    end
  end
  info.items = items
  AzerothCommuneDB.vendors[id] = info
  ns.noterLot("marchands")
  ns.viderCache() -- les prix des marchands gardés le temps d'une image (Questions.lua) : plus ceux d'avant ce relevé
  ns.ecartsMarchand(id, info) -- les écarts avec la réserve des recettes (Recettes.lua)
end


ns.ecouter({ "MERCHANT_SHOW", "MERCHANT_UPDATE" }, function() ns.safe("merchant", scanMerchant) end,
  { MERCHANT_SHOW = "marchands", MERCHANT_UPDATE = "marchands" })

table.insert(ns.exportsSocle, { cle = "marchands", libelle = "Marchands", description = "ce que chaque marchand visité vend, et à quel prix",
  donnees = function() return AzerothCommuneDB.vendors end })
