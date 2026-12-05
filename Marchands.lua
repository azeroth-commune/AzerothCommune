-- Azeroth Commune, module Marchands (#131) : ce que vendent les marchands, de bout en bout : le relevé de la fenêtre d'un
-- marchand, la base livrée avec le socle (VendorData.lua, générée), le lot mixte des deux, la sonde, les prix des marchands
-- (lus par PrixAchat, HV.lua) et l'export « marchands ».
--   AzerothCommuneDB.vendors[npc]   : ce que chaque marchand vend, à quel prix, par combien, en stock limité ou non.
-- Rien ne se lit sans la fenêtre ouverte : parle aux marchands.
local _, ns = ...
local lib = AzerothCommune
local MARCHANDS = "marchands"

-- Sonde : le premier objet lu a son ID, un prix et une taille de lot, des nombres : ce que lisent PrixAchat et Composants.
-- Fenêtre ouverte : pas de relevé sans contexte.
ns.declarerSonde("marchands", "C_MerchantFrame.GetItemInfo(i) rend un prix et une taille de lot (price, stackCount : des nombres), GetMerchantItemID(i) l'objet",
  function(id, prix, lot) return type(id) == "number" and type(prix) == "number" and type(lot) == "number" end)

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
      if #items == 0 then ns.sonder("marchands", row.id, row.price, row.stack) end
      items[#items + 1] = row
    end
  end
  info.items = items
  AzerothCommuneDB.vendors[id] = info
  ns.noterLot("marchands")
  ns.viderCache() -- les prix des marchands gardés le temps d'une image (plus bas) : plus ceux d'avant ce relevé
  ns.ecartsMarchand(id, info) -- les écarts avec la réserve des recettes (Recettes.lua)
end

ns.ecouter({ "MERCHANT_SHOW", "MERCHANT_UPDATE" }, function() ns.safe("merchant", scanMerchant) end,
  { MERCHANT_SHOW = MARCHANDS, MERCHANT_UPDATE = MARCHANDS })

---------------------------------------------------------------------------------------------------
-- Marchands : un lot mixte. Les marchands vus en jeu (relevé direct) et la base VendorData.lua, générée hors jeu (quel
-- PNJ vend quoi : Fabrikao pour un patron, QuestieDB sinon, source externe ; prix, lots et piles : client Forever, extrait du client), dont la ligne vaut
-- donc « source externe », la moins fiable de ses deux sources. La provenance la plus fiable gagne : un marchand vu en
-- jeu prend toute sa liste au relevé (elle dit aussi ce qu'il ne vend pas), la base ne remplit que les marchands pas vus.
-- Une ligne de la base porte aussi la revente au marchand (sell) et la taille de pile (maxStack) ; un PNJ amical pour la
-- seule faction adverse du personnage connecté n'en fait pas partie.
local parPNJ, pourFaction, deBase -- ponytail: VendorData ne change pas en jeu, regroupée par PNJ une fois par faction (et par base : l'adapter de test la retire)
local function vendorDataParPNJ()
  local faction = (lib.Faction() or ""):sub(1, 1) -- "A", "H", ou "" (inconnue : sa sonde prévient)
  if pourFaction ~= faction or deBase ~= ns.VENDOR_DB then
    parPNJ, pourFaction, deBase = {}, faction, ns.VENDOR_DB
    for id, d in pairs(ns.VENDOR_DB or {}) do
      for pnj, seule in d[3]:gmatch("(%d+)(%a?)") do
        if seule == "" or faction == "" or seule == faction then
          pnj = tonumber(pnj)
          parPNJ[pnj] = parPNJ[pnj] or { items = {} }
          table.insert(parPNJ[pnj].items, { id = id, price = d[1], stack = d[2], sell = d[4], maxStack = d[5] })
        end
      end
    end
  end
  return parPNJ
end
local function lireMarchands()
  local d, provenance = ns.fusionner({ { donnees = AzerothCommuneDB.vendors, provenance = "relevé direct" },
    { donnees = vendorDataParPNJ(), provenance = "source externe" } })
  if provenance == "relevé direct" then return d, AzerothCommuneDB.lots.marchands end
  -- ponytail: VendorData.lua porte sa date et son build en commentaire seulement : illisible ici, donc peut-être périmé ;
  -- émettre ns.VENDOR_LOT dans tools/build_vendor_data.py le jour où le lot doit le dire.
  return d, { provenance = provenance, perime = true }
end

-- Prix des marchands (PrixAchat, HV.lua) : { [itemID] = prix unitaire } du marchand le moins cher, payé en or, hors stock
-- limité (vu en jeu, ou d'après cMaNGOS pour la base générée, #82), gardé le temps d'une image (la liste des marchands est
-- refaite à chaque lecture).
function ns.prixMarchands()
  local img = ns.image()
  if img.marchands then return img.marchands end
  local best = {}
  for _, v in pairs((ns.lire[MARCHANDS]()) or {}) do
    for _, it in ipairs(v.items or {}) do
      if it.id and it.price and it.price > 0 and not it.limited and not it.cost_items then
        local unit = it.price / math.max(1, it.stack or 1)
        if not best[it.id] or unit < best[it.id] then best[it.id] = unit end
      end
    end
  end
  img.marchands = best
  return best
end

ns.declarerType{ nom = MARCHANDS, rangement = { base = { "vendors" } }, sondes = { vendors = "marchands" }, lire = lireMarchands,
  questions = { "PrixAchat" },
  exports = { { cle = "marchands", libelle = "Marchands", description = "ce que chaque marchand visité vend, et à quel prix",
    donnees = function() return AzerothCommuneDB.vendors end } } }
