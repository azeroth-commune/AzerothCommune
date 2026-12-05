-- Tests du module Marchands (Marchands.lua, #131 : le relevé d'un marchand, la base livrée VendorData.lua, les prix des
-- marchands), lancés par check.lua à leur place dans le déroulé (luajit AzerothCommune/check.lua, depuis le dossier des
-- add-ons) : chaque phase reçoit ctx, ce qu'elle lit du déroulé. Hors de la TOC et du zip. Le lot mixte des marchands est
-- vérifié avec les lots (check.lua), leurs écarts avec la réserve des recettes dans check/Recettes.lua.
local M = {}

-- Partie 2, une session (ctx.session(nom, souscriptions)) ; ctx.charger(fichier, espace de noms).
function M.base(ctx)
  local session, charger = ctx.session, ctx.charger
  local gns, glib
-- La base des marchands générée (#82) : une source par objet selon sa catégorie (patrons des recettes : Fabrikao ; le reste,
-- composants compris : QuestieDB), sans les objets vendus seulement en stock limité (cMaNGOS), prix du client ; et le prix
-- d'achat qui en sort.
  AzerothCommuneDB, AzerothCommuneItems, AzerothCommuneMarket = { souscriptions = { marchands = os.time() } }, nil, nil
  gns, glib = session("Alice") -- personnage de l'Alliance
  charger("VendorData", gns)
  local mv = lireBase(gns, "marchands")
  local function vend(pnj, id)
    for _, it in ipairs((mv[pnj] or {}).items or {}) do if it.id == id then return true end end
    return false
  end
  -- Recette : Sagerelle fumée (21099), un patron : 2664 la vend d'après Fabrikao ; 242498, d'après QuestieDB seulement, qui
  -- ne fait pas foi pour un patron (il vend d'autres objets : il est bien dans la base).
  assert(vend(2664, 21099) and mv[242498] and not vend(242498, 21099), "patron : les marchands de Fabrikao seuls")
  -- Bûches épaisses (272941), composant ajouté par Forever : d'après QuestieDB (242498 l'y vend, Fabrikao ne le dit pas).
  assert(vend(242498, 272941), "composant : les marchands de QuestieDB")
  -- Flèche grossière (2512), munitions : d'après QuestieDB (1198 l'y vend ; Fabrikao ne la connaît pas).
  assert(vend(1198, 2512), "objet hors artisanat : les marchands de QuestieDB")
  local d = gns.VENDOR_DB[272941]
  local c, src = glib.PrixAchat(272941, 3)
  assert(src == "marchand" and c == 3 * d[1] / d[2], "prix d'achat d'un composant de Forever : son prix marchand")
  c, src = glib.PrixAchat(2512, 400)
  assert(src == "marchand" and c == 20, "prix d'achat d'un objet hors artisanat : 10 pc les 200")
  assert(glib.PrixAchat(2447, 1) == nil and gns.VENDOR_DB[2447] == nil, "Pacifique, vendu seulement en stock limité (cMaNGOS) : pas de prix marchand")
  print("Azeroth Commune : base des marchands par catégorie et prix d'achat OK")
end

-- La sonde des marchands (#131), par l'adapter (ctx comme pour les questions) : le premier objet lu a son ID, un prix et une
-- taille de lot ; une réponse inattendue la met au rouge, avec un seul avertissement, et le marchand est relevé tel quel.
function M.sondesReleves(ctx)
  local AC, lib, ns, jeu, dire = ctx.AC, ctx.lib, ctx.ns, ctx.jeu, ctx.dire
  local dits, print0 = {}, print
  print = function(m) dits[#dits + 1] = m end
  AC.remplir{}
  jeu.PNJ = "Creature-0-0-0-0-4242-0"
  local fiche = { name = "Fil", price = 40, stackCount = 1, numAvailable = -1 }
  GetMerchantNumItems = function() return 1 end
  GetMerchantItemID = function() return 2880 end
  C_MerchantFrame = { GetItemInfo = function() return fiche end }
  ns.sondes.marchands = nil
  assert(lib.RelancerSondes().marchands.etat == "pas encore vue", "fenêtre de marchand : pas relancée")
  AC.evenement("MERCHANT_SHOW")
  assert(lib.Sondes().marchands.etat == "vert" and lib.PrixAchat(2880, 2) == 80, "marchands : verte, prix relevé")
  fiche = { name = "Fil", price = "40 pc", stackCount = 1, numAvailable = -1 } -- un prix qui n'est plus un nombre
  AC.evenement("MERCHANT_SHOW")
  AC.evenement("MERCHANT_UPDATE")
  local n = 0
  for _, m in ipairs(dits) do if m:find("(marchands :", 1, true) then n = n + 1 end end
  assert(lib.Sondes().marchands.etat == "rouge" and n == 1, "prix pas un nombre : rouge, un seul avertissement")
  assert(AzerothCommuneDB.vendors[4242].items[1].price == "40 pc", "relevé tel quel")
  GetMerchantNumItems, GetMerchantItemID, C_MerchantFrame = nil, nil, nil
  jeu.PNJ, print = nil, print0
  AC.remettre()
  dire("sonde des marchands")
end

return M
