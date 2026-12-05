-- Tests du module Quêtes (Quetes.lua et QuetesQuestieDB.lua, #131 : la base des quêtes, de la réserve ou de QuestieDB en
-- direct), lancés par check.lua à leur place dans le déroulé (luajit AzerothCommune/check.lua, depuis le dossier des
-- add-ons) : chaque phase reçoit ctx, ce qu'elle lit du déroulé. Hors de la TOC et du zip.
local M = {}

-- Partie 2, des sessions (ctx.session(nom, souscriptions)) ; ctx.charger(fichier, espace de noms) ; ctx.realPrint.
function M.base(ctx)
  local session, charger, realPrint = ctx.session, ctx.charger, ctx.realPrint
  local gns, glib, sortie
-- La base des quêtes (#43, #112) : la réserve (QuetesReserve.lua, la sortie du convertisseur sur QuestieDB, un texte par
-- faction), seulement celui du perso ; rien sans souscription.
  AzerothCommuneDB, AzerothCommuneItems, AzerothCommuneMarket = { souscriptions = {} }, nil, nil
  gns, glib = session("Alice")
  charger("QuetesReserve", gns)
  local d, raison = lireBase(gns, "base des quêtes")
  assert(d == nil and raison == "pas encore relevé", "sans souscription : rien")
  gns.souscrire("base des quêtes") -- une question posée
  local lot
  d, lot = lireBase(gns, "base des quêtes")
  assert(lot.provenance == "source externe" and lot.source == "QuestieDB" and lot.version:find("^%d+%.%d+%.%d+")
    and lot.date:find("^%d%d%d%d%-%d%d%-%d%d$"), "lot : provenance, version de QuestieDB, date")
  local q = d[952] -- Bosquet des Anciens, à Sombrivage ; prérequis : Teldrassil (940), à Teldrassil
  assert(q.zone == 148 and q.prerequis_un[1] == 940 and d[940].zone == 141, "952 : zone et prérequis")
  assert(q.donneur.pnj == 3516 and q.donneur.objet == nil and d[940].donneur.objet == 673378, "donneur : PNJ, ou objet (ID négatif)")
  assert(d[93963].races[1] == 95 and #d[93963].races == 1 and q.races[1] == 1 and q.races[5] == 95, "races : raceID, Skyborne 95")
  assert(d[729].amorces[1] == 730 and d[729].prerequis == nil and d[729].prerequis_un == nil, "730 : une amorce de 729, pas un prérequis")
  assert(d[99233] and not d[4641] and d[687].prerequis_un[1] == 653, "Alliance : les deux factions oui, la Horde non")
  local faction = UnitFactionGroup
  UnitFactionGroup = function() return "Horde" end -- un perso de la Horde
  d, lot = lireBase(gns, "base des quêtes")
  UnitFactionGroup = faction
  assert(lot.provenance == "source externe" and lot.source == "QuestieDB", "Horde : la réserve")
  assert(d[4641] and d[4641].races[1] == 2 and d[99233] and not d[952], "Horde : les siennes et les deux factions, pas l'Alliance")
  assert(d[687].prerequis_un[1] == 688 and d[687].donneur.pnj == 2787 and d[78124].zone == 1497, "Horde : ses corrections de faction")
  assert(lireBase(gns, "base des quêtes")[952], "de retour dans l'Alliance : sa réserve")
  print("Azeroth Commune : base des quêtes OK")

-- La base des quêtes en direct depuis QuestieDB (#111) : présent et contrat accepté → sa base, de la faction du perso, lot
-- « autre add-on » ; absent → la réserve, sans message ; contrat refusé → la réserve, et la sonde prévient une fois.
  -- Une fausse LibQuestieDB (forme de QuestieDB 1.1.6) : un nombre absent se lit 0, startedBy absent {}.
  local NOMBRES = { zoneOrSort = true, questLevel = true, requiredLevel = true, requiredRaces = true, requiredClasses = true,
    nextQuestInChain = true, breadcrumbForQuestId = true }
  local function entite(t)
    local ids = {}
    for id in pairs(t) do ids[#ids + 1] = id end
    table.sort(ids)
    return { GetAllIds = function() return ids end, Exists = function(id) return t[id] ~= nil end,
      Get = function(id, c)
        local v = t[id] and t[id][c]
        if v == nil and NOMBRES[c] then return 0 end
        if v == nil and c == "startedBy" then return {} end
        return v
      end }
  end
  local ALLIANCE, HORDE = 1 + 4 + 8 + 64 + 2 ^ 32, 2 + 16 + 32 + 128 + 2 ^ 33
  local function faux(contrat)
    return { addonName = "QuestieDB",
      RequireContract = function(v) if contrat == false then return false, "contract mismatch" end return v == 4 end,
      Enum = { raceMaskById = { [1] = 1, [2] = 2, [3] = 4, [4] = 8, [5] = 16, [6] = 32, [7] = 64, [8] = 128, [95] = 2 ^ 32, [96] = 2 ^ 33 },
        factionRaceMasks = { Alliance = ALLIANCE, Horde = HORDE } },
      Support = { Get = function() return { private = { areaIdToUiMapId = "return {[12]=1429}" } } end },
      Quest = entite({
        [1] = { name = "Un", zoneOrSort = 12, requiredRaces = ALLIANCE, startedBy = { { 11, 10 } }, nextQuestInChain = 2 },
        [2] = { name = "Deux", zoneOrSort = 12, preQuestSingle = { 1 }, startedBy = { {}, {}, { 30 } } },
        [3] = { name = "Amorce", breadcrumbForQuestId = 2, startedBy = { {}, { 20 } } },
        [4] = { name = "Horde", requiredRaces = HORDE, preQuestGroup = { 1 } } }),
      Npc = entite({ [10] = { name = "Garde", friendlyToFaction = "A", spawns = { [12] = { { 45.678, 12.3 } } } },
        [11] = { name = "Grunt", friendlyToFaction = "H" }, [12] = { name = "Kobold" }, [13] = { name = "Kobold" },
        [14] = { name = "Gnoll" }, [15] = { name = "Murloc" }, [16] = { name = "Harpie" } }),
      Object = entite({ [20] = { name = "Coffre" } }),
      Item = entite({ [30] = { name = "Lettre", npcDrops = { 12, 13, 14, 15, 16 } } }) }
  end
  C_AddOns = { GetAddOnMetadata = function(a, k) if a == "QuestieDB" and k == "Version" then return "1.1.6" end end }
  AzerothCommuneDB, AzerothCommuneItems, AzerothCommuneMarket = { souscriptions = {} }, nil, nil
  gns, glib = session("Alice") -- personnage de l'Alliance
  charger("QuetesReserve", gns)
  -- Les textes de la réserve lus (pour être compilés en tables) : aucun tant que QuestieDB est retenu.
  local construites, textes = 0, gns.quetesReserve
  gns.quetesReserve = setmetatable({}, { __index = function(_, f) construites = construites + 1 return textes[f] end })
  LibQuestieDB = faux()
  assert(lireBase(gns, "base des quêtes") == nil, "sans souscription : rien, même avec QuestieDB")
  gns.souscrire("base des quêtes") -- une question posée
  local d, lot = lireBase(gns, "base des quêtes")
  assert(lot.provenance == "autre add-on" and lot.source == "QuestieDB" and lot.version == "1.1.6", "lot : autre add-on, sa version")
  assert(d[1] and d[2] and d[3] and not d[4] and not d[952], "la faction du perso, sans mélange avec la réserve")
  assert(d[1].suites[1] == 2 and #d[1].suites == 1 and d[2].prerequis_un[1] == 1, "suites inversées (la Horde n'y est pas)")
  assert(d[2].amorces[1] == 3 and d[1].races[5] == 95 and d[3].races == nil, "amorces ; races (Skyborne 95), nil : toutes")
  local g = d[1].donneur
  assert(g.pnj == 10 and g.nom == "Garde" and g.carte == 1429 and g.x == 45.68 and g.y == 12.3, "donneur : le premier amical")
  assert(d[3].donneur.objet == 20 and d[3].donneur.pnj == nil and d[3].donneur.carte == nil, "donneur : un objet du monde")
  local o = d[2].origine
  assert(d[2].objet == 30 and o.nom == "Lettre" and #o.pnjs == 3 and o.pnjs[2] == "Gnoll" and o.objets == nil, "origine : 3 noms")
  assert(construites == 0, "QuestieDB retenu : la réserve n'a construit aucune table")
  LibQuestieDB = nil
  d, lot = lireBase(gns, "base des quêtes")
  assert(lot.provenance == "source externe" and d[952] and construites == 1, "QuestieDB absent : la réserve, construite une fois")
  sortie = {}
  print = function(...) sortie[#sortie + 1] = table.concat({ ... }, " ") end
  LibQuestieDB = faux(false)
  local _, lot1 = lireBase(gns, "base des quêtes")
  LibQuestieDB = faux(false)
  local _, lot2 = lireBase(gns, "base des quêtes")
  print = realPrint
  assert(lot1.provenance == "source externe" and lot2.provenance == "source externe", "contrat refusé : la réserve")
  assert(#sortie == 1 and sortie[1]:find("QuestieDB", 1, true) and sortie[1]:find("contract mismatch", 1, true),
    "contrat refusé : un seul message : " .. table.concat(sortie, " | "))
  assert(glib.Sondes().QuestieDB.etat == "rouge", "sonde QuestieDB rouge")
  local ancien = faux(); ancien.RequireContract = nil
  LibQuestieDB = ancien
  d, lot = lireBase(gns, "base des quêtes")
  assert(lot.provenance == "source externe" and glib.Sondes().QuestieDB.etat == "rouge", "sans RequireContract : incompatible")
  local sansZones = faux(); sansZones.Support = nil
  LibQuestieDB = sansZones
  d, lot = lireBase(gns, "base des quêtes")
  assert(lot.provenance == "source externe" and glib.Sondes().QuestieDB.etat == "rouge", "sans ZoneDB : la réserve, sonde rouge")
  local faction = UnitFactionGroup
  UnitFactionGroup = function() return nil end
  LibQuestieDB = faux()
  d, lot = lireBase(gns, "base des quêtes")
  assert(d == nil and lot == "pas encore relevé", "faction inconnue : rien pour cette lecture (la réserve est par faction)")
  UnitFactionGroup = faction
  d, lot = lireBase(gns, "base des quêtes")
  assert(lot.provenance == "autre add-on" and d[1] and glib.Sondes().QuestieDB.etat == "vert", "faction connue : choix retenté")
  LibQuestieDB, C_AddOns = nil, nil
  print("Azeroth Commune : base des quêtes en direct depuis QuestieDB OK")
end

return M
