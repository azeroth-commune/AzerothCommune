-- Tests du module Personnage (Personnage.lua, #131 : mes personnages, leur fiche, sacs, banque, courrier, équipement, métiers),
-- lancés par check.lua à leur place dans le déroulé (luajit AzerothCommune/check.lua, depuis le dossier des add-ons) : chaque
-- phase reçoit ctx, ce qu'elle lit du déroulé. Hors de la TOC et du zip.
local M = {}

-- Partie 1 (la base n'est pas chargée : fausseBase pose ses accesseurs ; ns.personnage, la fiche d'un autre perso).
function M.personnage(ctx)
  local lib, fausseBase, MOI, ALT = ctx.lib, ctx.fausseBase, ctx.MOI, ctx.ALT
  -- Personnage : GUID et nom « Prénom Nom », plus d'adresse (#35 : le jeu ne donne plus le royaume). Un chuchotement part
  -- vers « Prénom Nom », la forme que le serveur accepte (au prénom seul : « Aucun joueur nommé 'Belegard' », 21/11/2026).
  assert(lib.Destinataire("Belegard Marteaudefer") == "Belegard Marteaudefer", "chuchotement : le nom complet")
  assert(lib.Destinataire("Belegard Marteaudefer-CAMWOWEU4Realm8PvP") == "Belegard Marteaudefer",
    "« -Royaume » retiré : Forever le lit comme un nom de famille")
  assert(lib.Destinataire("Bob|cff") == "Bob|cff" and lib.Destinataire(nil) == nil, "illisible : tel quel")
  fausseBase()
  local moiP = lib.Personnage()
  assert(moiP.guid == MOI and moiP.nom == "Belegard Marteaudefer" and moiP.adresse == nil, "personnage connecté : GUID et nom")
  assert(lib.Adresse == nil, "plus d'adresse « Prénom-Royaume » (dernier appelant parti avec Handshake#29)")
  assert(lib.Personnage(MOI).nom == "Belegard Marteaudefer", "par son GUID")
  assert(lib.Personnage(ALT) == nil, "autre GUID sans fiche dans la base : inconnu")
  fausseBase(nil, function(g) if g == ALT then return { guid = ALT, nom = "Alt Dupont" } end end)
  assert(lib.Personnage(ALT).nom == "Alt Dupont" and lib.Personnage("Player-6942-0000DEAD") == nil, "un personnage du joueur : la fiche de la base")
  fausseBase()
  print("Azeroth Commune : personnage OK")
end

function M.sacs(ctx)
  local ns, lib = ctx.ns, ctx.lib
  -- Sacs lus à l'instant (lib.Conteneurs, seule lecture des sacs, la base comprise : LibCommune#20), avec le lien de chaque
  -- objet ; un sac vide est ignoré.
  Enum = { BagIndex = { Backpack = 0, Bag_1 = 1, Bank = -1, BankBag_1 = 5 } }
  local CHARBON = "|cffffffff|Hitem:2772::::::::60:::::::|h[Minerai de fer]|h|r"
  local slots = { [0] = { { itemID = 2772, stackCount = 5, hyperlink = CHARBON } }, [1] = {}, [-1] = { { itemID = 2840, stackCount = 7, hyperlink = "|Hitem:2840|h" }, false } }
  C_Container = { GetContainerNumSlots = function(b) return slots[b] and #slots[b] or 0 end,
    GetContainerItemInfo = function(b, s) return slots[b][s] or nil end }
  local sacs = lib.Conteneurs(lib.EstSac)
  assert(sacs.Backpack.size == 1 and sacs.Backpack.items[1].link == CHARBON and sacs.Backpack.items[1].count == 5, "lien de l'objet")
  assert(not sacs.Bag_1 and not sacs.Bank, "sac vide ignoré ; la banque n'est pas un sac")
  assert(lib.Conteneurs(ns.estBanque).Bank.items[1].count == 7, "banque")
  assert(lib.EstSac("Bag_1") and lib.EstSac("ReagentBag") and not lib.EstSac("Bank") and ns.estBanque("BankBag_1"), "sacs et banque")
  print("Azeroth Commune : sacs lus à l'instant OK")
end

-- Dans le bloc des sondes de check.lua : ctx.etat(nom), ctx.rougeUneFois(nom, relever).
function M.sondesSacs(ctx)
  local ns, lib, etat, rougeUneFois = ctx.ns, ctx.lib, ctx.etat, ctx.rougeUneFois
  -- Sacs (sans contexte : relancés par RelancerSondes) : un nombre d'emplacements ; un objet a son ID et son lien.
  local LIEN = "|cffffffff|Hitem:2772::::::::60:::::::|h[Minerai de fer]|h|r"
  Enum = { BagIndex = { Backpack = 0, Bag_1 = 1 } }
  local sac = { [0] = { false, { itemID = 2772, stackCount = 5, hyperlink = LIEN } }, [1] = {} }
  local taille = function(b) return #sac[b] end
  C_Container = { GetContainerNumSlots = function(b) return taille(b) end, GetContainerItemInfo = function(b, s) return sac[b][s] or nil end }
  ns.sondes["emplacements d'un conteneur"], ns.sondes["objet d'un conteneur"] = nil, nil
  local relance = lib.RelancerSondes()
  assert(relance["emplacements d'un conteneur"].etat == "vert" and relance["objet d'un conteneur"].etat == "vert", "sacs relancés : verts")
  assert(relance["objet d'un conteneur"].valeur[1] == 2772 and relance["objet d'un conteneur"].valeur[2] == LIEN, "valeur : ID et lien")
  sac[0][2] = { itemID = 2772, stackCount = 5 } -- sans lien
  rougeUneFois("objet d'un conteneur", function() lib.Conteneurs(lib.EstSac) end)
  local lu = lib.Conteneurs(lib.EstSac).Backpack.items[1]
  assert(lu.id == 2772 and lu.count == 5 and lu.link == nil, "objet sans lien : rendu tel quel")
  sac[0][2] = { itemID = 2772, stackCount = 5, hyperlink = LIEN }
  taille = function() return nil end
  rougeUneFois("emplacements d'un conteneur", function() lib.Conteneurs(lib.EstSac) end)
  assert(next(lib.Conteneurs(lib.EstSac)) == nil, "pas de nombre d'emplacements : rien de lu, comme avant")
  taille = function(b) return #sac[b] end
  assert(lib.RelancerSondes()["emplacements d'un conteneur"].etat == "vert", "le nombre revient : verte")
end

-- Partie 2 (la base chargée, sessions qui partagent les SavedVariables) : ctx.cadres() = les cadres de la dernière session,
-- par fichier ; A, B : les GUID d'Alice et de Bob ; ctx.session(nom, souscriptions) ; NOM_DE_FAMILLE.
function M.sacsEtBanque(ctx)
  local frames, A = ctx.cadres(), ctx.A
  -- Sacs et banque relevés par lib.Conteneurs (LibCommune#20) : exactement ce que rendait la copie de GameData d'avant,
  -- gardée ici comme référence.
  local function avant(keep)
    local out, seen = {}, {}
    for name, bag in pairs(Enum.BagIndex) do
      if keep(name) and not seen[bag] then
        seen[bag] = true
        local size = C_Container.GetContainerNumSlots(bag)
        if size and size > 0 then
          local items = {}
          for slot = 1, size do
            local it = C_Container.GetContainerItemInfo(bag, slot)
            if it then items[#items + 1] = { id = it.itemID, count = it.stackCount, link = it.hyperlink } end
          end
          out[name] = { size = size, items = items }
        end
      end
    end
    return out
  end
  local function isBag(n) return n == "Backpack" or n == "Keyring" or n == "ReagentBag" or n:find("^Bag_") ~= nil end
  local function isBank(n) return n:find("[Bb]ank") ~= nil end
  local function pareil(a, b)
    if type(a) ~= "table" or type(b) ~= "table" then return a == b end
    for k, v in pairs(a) do if not pareil(v, b[k]) then return false end end
    for k in pairs(b) do if a[k] == nil then return false end end
    return true
  end
  local bags = AzerothCommuneDB.chars[A].bags
  assert(bags.Backpack and bags.Bag_1 and bags.Keyring and bags.ReagentBag, "sacs manquants")
  assert(not bags.Bag_2, "un sac de 0 place ne doit pas apparaître")
  assert(not bags.Bank and not bags.Reagentbank, "la banque n'est pas un sac")
  assert(bags.Backpack.items[1].id == 100 and bags.Backpack.items[1].count == 3 and bags.Backpack.items[1].link == "l")
  assert(pareil(bags, avant(isBag)), "sacs : le même relevé qu'avant")
  frames.Personnage.fn(frames.Personnage, "BANKFRAME_OPENED")
  local bank, n = AzerothCommuneDB.chars[A].bank, 0
  for _ in pairs(bank) do n = n + 1 end
  assert(n == 3, "banque : Bank, Reagentbank et un seul des deux noms de l'onglet 1, trouvé " .. n)
  assert(pareil(bank, avant(isBank)), "banque : le même relevé qu'avant")
  frames.Personnage.fn(frames.Personnage, "BANKFRAME_CLOSED")
  print("Azeroth Commune : sacs et banque par lib.Conteneurs, comme avant OK")
end

function M.fiches(ctx)
  local session, NOM_DE_FAMILLE, A, B = ctx.session, ctx.NOM_DE_FAMILLE, ctx.A, ctx.B
  local gns, glib
  -- Fiches par GUID (LibCommune#19), avec le nom « Prénom Nom » ; un autre perso du joueur se lit par sa fiche.
  -- (SavedVariables neuves : plus de reprise des fiches d'avant le GUID.)
  NOM_DE_FAMILLE.Alice = "Dupont"
  AzerothCommuneDB = { souscriptions = { inventaires = os.time() } }
  AzerothCommuneItems, AzerothCommuneMarket = nil, nil
  gns, glib = session("Alice")
  local fa = AzerothCommuneDB.chars[A]
  assert(fa and fa.nom == "Alice Dupont" and fa.adresse == nil and fa.bags, "fiche sous le GUID, avec le nom")
  local pa = glib.Personnage(A)
  assert(pa.guid == A and pa.adresse == nil and pa.nom == "Alice Dupont", "AzerothCommune.Personnage : le perso connecté")
  assert(gns.personnage(A).nom == "Alice Dupont" and gns.personnage("Player-6942-0000DEAD") == nil, "accesseur privé personnage")
  gns, glib = session("Bob")
  assert(glib.Personnage(A).nom == "Alice Dupont" and glib.Personnage(A).adresse == nil, "un autre perso du joueur : sa fiche dans la base")
  for k in pairs(lireBase(gns, "inventaires", "tous").persos) do assert(k:find("^Player%-"), "lu : seulement des GUID, pas " .. k) end
  local exportPerso
  for _, e in ipairs(glib.Exports()) do if e.cle == "perso" then exportPerso = e end end
  assert(next(exportPerso.donnees()) == B, "export perso : sous le GUID")
  NOM_DE_FAMILLE.Alice = nil
  print("Azeroth Commune : fiches par GUID OK")

  -- Les relevés sans lecteur (#133) : monnaies, compétences d'armes, et dans la fiche classe, race, guilde, or, XP, zone. Leurs
  -- données d'avant sont purgées au chargement ; la fiche relevée ne porte plus que nom, royaume, niveau et faction.
  local fa = AzerothCommuneDB.chars[A]
  fa.currencies, fa.skills, fa.lots.currencies, fa.lots.skills = { { name = "Honneur" } }, { { name = "Épées" } }, {}, {}
  fa.errors.skills = "C_SkillInfo absent"
  fa.character = { name = "Alice Dupont", realm = "6942", level = 12, faction = "Alliance", class = "MAGE", race = "Human",
    guild = "Commune", money = 5, xp = 1, xp_max = 2, zone = "Hurlevent" }
  local niveau0 = UnitLevel
  UnitLevel = function() return 7 end
  session("Bob")
  UnitLevel = niveau0
  fa = AzerothCommuneDB.chars[A]
  assert(fa.currencies == nil and fa.skills == nil and fa.lots.currencies == nil and fa.lots.skills == nil
    and fa.errors.skills == nil, "monnaies et compétences d'armes d'avant : purgées")
  local f, champs = fa.character, {}
  assert(f.name == "Alice Dupont" and f.realm == "6942" and f.level == 12 and f.faction == "Alliance", "la fiche d'avant garde le reste")
  for k in pairs(f) do champs[#champs + 1] = k end
  table.sort(champs)
  assert(table.concat(champs, ",") == "faction,level,name,realm", "fiche d'avant purgée : " .. table.concat(champs, ","))
  champs = {}
  for k in pairs(AzerothCommuneDB.chars[B].character) do champs[#champs + 1] = k end
  table.sort(champs)
  assert(table.concat(champs, ",") == "faction,level,name,realm" and AzerothCommuneDB.chars[B].character.level == 7,
    "fiche relevée : nom, royaume, niveau, faction, " .. table.concat(champs, ","))
  print("Azeroth Commune : relevés sans lecteur supprimés, données d'avant purgées OK")
end

-- Les questions, par l'adapter de test (tests/adaptateur/socle.lua), dans la partie « questions » de check.lua : ctx = { AC, lib,
-- ns, jeu (l'état des bouchons du jeu), MOI, ALT, ALT2, AILLEURS (des GUID), guidDe (le UnitGUID du jeu), lien(id), noop,
-- dire(message) }.
function M.questions(ctx)
  local AC, lib, ns, jeu, lien, noop, dire, guidDe = ctx.AC, ctx.lib, ctx.ns, ctx.jeu, ctx.lien, ctx.noop, ctx.dire, ctx.guidDe
  local MOI, ALT, ALT2, AILLEURS = ctx.MOI, ctx.ALT, ctx.ALT2, ctx.AILLEURS
  -- Inventaire : par objet et par lieu, rempli en forme de réponse ; nil pour un personnage jamais relevé.
  AC.remplir{ inventaires = {
    [MOI] = { [3575] = { sacs = 20, banque = 5 }, [2589] = { courrier = 2, equipe = 1 } },
    [ALT] = { [2772] = { sacs = 3, courrier = 4 } } } }
  local inv = lib.Inventaire()
  assert(inv[3575].sacs == 20 and inv[3575].banque == 5 and inv[3575].courrier == 0 and inv[3575].equipe == 0, "sacs et banque")
  assert(inv[2589].courrier == 2 and inv[2589].equipe == 1 and inv[2589].sacs == 0, "courrier et équipé, des nombres")
  assert(lib.Inventaire(MOI)[3575].sacs == 20 and lib.Inventaire(ALT)[2772].courrier == 4, "par GUID, un autre personnage")
  assert(lib.Inventaire(ALT2) == nil, "jamais relevé : nil")
  -- Les sacs du connecté : ceux de l'instant, pas ceux du dernier relevé.
  AC.remettre()
  jeu.sac = { { itemID = 2772, stackCount = 5, hyperlink = lien(2772) } }
  AC.evenement("PLAYER_LOGIN") -- le relevé de la connexion (sacs : 5 minerais)
  jeu.sac[1].stackCount, jeu.sac[2] = 12, { itemID = 3575, stackCount = 1, hyperlink = lien(3575) }
  inv = lib.Inventaire()
  assert(inv[2772].sacs == 12 and inv[3575].sacs == 1, "sacs du connecté lus à l'instant")
  -- Le courrier, complété des achats à l'HV (Achats.lua) et des lettres envoyées à mes personnages (Lettres.lua).
  AC.remplir{ personnages = { [ALT] = { nom = "Durgan Bourselourde" } },
    inventaires = { [MOI] = { [2772] = { courrier = 1 } }, [ALT] = {} } }
  C_AuctionHouse.StartCommoditiesPurchase(2772, 10)
  AC.evenement("COMMODITY_PRICE_UPDATED", 50, 500)
  C_AuctionHouse.ConfirmCommoditiesPurchase(2772, 10)
  AC.evenement("COMMODITY_PURCHASE_SUCCEEDED")
  assert(lib.Inventaire()[2772].courrier == 11, "achat à l'HV : au courrier tout de suite")
  jeu.jointes = { { 3575, 20 } }
  SendMail("durgan", "Pour le projet", "")
  AC.evenement("MAIL_SEND_SUCCESS")
  assert(lib.Inventaire(ALT)[3575].courrier == 20, "lettre envoyée à mon personnage : à son courrier")
  dire("inventaire")

  -- Personnages : le connecté lu dans le jeu, les autres d'après leur fiche ; MonPersonnage (la règle des lettres).
  AC.remplir{ personnages = { [ALT] = { nom = "Durgan Bourselourde", niveau = 42, faction = "Horde" },
    [ALT2] = { nom = "Alice Dupont", niveau = 12, faction = "Alliance" }, [AILLEURS] = { nom = "Homonyme Lointain" } } }
  local p = lib.Personnage()
  assert(p.guid == MOI and p.nom == "Belegard Marteaudefer" and p.niveau == 60 and p.faction == "Alliance", "le connecté")
  p = lib.Personnage(ALT)
  assert(p.nom == "Durgan Bourselourde" and p.niveau == 42 and p.faction == "Horde", "un autre : sa fiche")
  assert(lib.Personnage("Player-6942-0000DEAD") == nil, "inconnu : nil")
  local tous = lib.Personnages()
  assert(#tous == 4 and tous[1].guid == MOI and tous[2].guid == ALT2 and tous[3].guid == ALT, "le connecté d'abord, puis par nom")
  for _, nom in ipairs({ "durgan", "Durgan Bourselourde", "DURGAN-Forgefer", " Durgan " }) do
    assert(lib.MonPersonnage(nom) == ALT, "désigne mon personnage : « " .. nom .. " »")
  end
  assert(lib.MonPersonnage("Durgan Autrenom") == nil and lib.MonPersonnage("Homonyme") == nil and lib.MonPersonnage(nil) == nil,
    "un autre nom de famille, un autre royaume, rien : nil")
  AC.remplir{}
  AC.evenement("PLAYER_LOGIN") -- la fiche du connecté, écrite à sa connexion
  UnitGUID = function(u) if u == "player" then return ALT end end -- plus tard, connecté sur un autre de mes personnages
  p = lib.Personnage(MOI)
  assert(p.nom == "Belegard Marteaudefer" and p.niveau == 60 and p.faction == "Alliance", "fiche écrite à la connexion")
  UnitGUID = guidDe
  dire("personnage, personnages, MonPersonnage")
end

-- Les sondes des relevés du module (#131), par l'adapter (ctx comme pour les questions) : une réponse inattendue du jeu met
-- chacune au rouge, avec un seul avertissement, sans rien corriger ; une réponse attendue la remet au vert.
function M.sondesReleves(ctx)
  local AC, lib, ns, jeu, lien, dire = ctx.AC, ctx.lib, ctx.ns, ctx.jeu, ctx.lien, ctx.dire
  local dits, print0 = {}, print
  print = function(m) dits[#dits + 1] = m end
  local function etat(nom) return lib.Sondes()[nom].etat end
  local function rouge(nom, relever)
    ns.sondes[nom] = nil
    local avant, n = #dits, 0
    relever(); relever()
    for i = avant + 1, #dits do if dits[i]:find("(" .. nom .. " :", 1, true) then n = n + 1 end end
    assert(etat(nom) == "rouge" and n == 1, nom .. " : rouge, un seul avertissement (" .. etat(nom) .. ", " .. n .. ")")
  end
  local function relancer() lib.RelancerSondes() end
  AC.remplir{}
  local moi = AC.moi()

  -- La fiche (sans contexte : relancée) : un nom et un niveau.
  assert(lib.RelancerSondes().fiche.etat == "vert", "fiche : verte")
  local niveau0 = UnitLevel
  UnitLevel = function() return nil end
  rouge("fiche", relancer)
  UnitLevel = niveau0
  assert(lib.RelancerSondes().fiche.etat == "vert", "fiche : le niveau revient, verte")

  -- L'équipement (sans contexte) : un emplacement occupé rend un lien d'objet ; rien d'équipé : pas vérifiée.
  local equipe = {}
  GetInventoryItemLink = function(_, slot) return equipe[slot] end
  ns.sondes["équipement"] = nil
  assert(lib.RelancerSondes()["équipement"].etat == "pas encore vue", "rien d'équipé : pas vérifiée")
  equipe[1] = lien(2589)
  assert(lib.RelancerSondes()["équipement"].etat == "vert", "équipement : verte")
  equipe[1] = "Casque"
  rouge("équipement", relancer)
  ns.run("equipped", function() local t = {}; t[1] = GetInventoryItemLink("player", 1) return t end)
  assert(AzerothCommuneDB.chars[moi].equipped[1] == "Casque", "rangé tel quel")

  -- Les métiers (sans contexte) : un nom, un rang et un plafond, des nombres.
  assert(lib.RelancerSondes()["métiers"].etat == "vert", "métiers : verte")
  local minage = jeu.metiers[1]
  jeu.metiers[1] = { "Minage", "140", 225 }
  rouge("métiers", relancer)
  jeu.metiers[1] = minage

  -- La banque (fenêtre ouverte) : au moins un conteneur lu ; sans conteneur de banque dans Enum.BagIndex, rouge.
  AC.evenement("BANKFRAME_OPENED")
  rouge("banque", function() AC.evenement("BANKFRAME_OPENED") end)
  local bagIndex, nbSlots = Enum.BagIndex, C_Container.GetContainerNumSlots
  Enum.BagIndex = { Backpack = 0, Bank = -1 }
  C_Container.GetContainerNumSlots = function(b) return b == -1 and 2 or nbSlots(b) end
  AC.evenement("BANKFRAME_OPENED")
  assert(etat("banque") == "vert" and AzerothCommuneDB.chars[moi].bank.Bank.size == 2, "banque : verte, relevée")
  AC.evenement("BANKFRAME_CLOSED")
  Enum.BagIndex, C_Container.GetContainerNumSlots = bagIndex, nbSlots

  -- Le courrier (boîte ouverte) : une pièce jointe a un lien d'objet et une quantité, un nombre.
  local quantite = 5
  GetInboxNumItems = function() return 1 end
  GetInboxHeaderInfo = function() return nil, nil, "Expéditeur", "Sujet", 0, 0, 3, true end
  GetInboxItemLink = function(_, a) if a == 1 then return lien(2589) end end
  GetInboxItem = function() return "Étoffe de lin", nil, nil, quantite end
  AC.evenement("MAIL_INBOX_UPDATE")
  assert(etat("courrier") == "vert" and AzerothCommuneDB.chars[moi].mail[1].items[1].count == 5, "courrier : verte, relevé")
  quantite = "5"
  rouge("courrier", function() AC.evenement("MAIL_INBOX_UPDATE") end)
  assert(AzerothCommuneDB.chars[moi].mail[1].items[1].count == "5", "rangé tel quel")

  GetInventoryItemLink, GetInboxNumItems, GetInboxHeaderInfo, GetInboxItemLink, GetInboxItem = nil, nil, nil, nil, nil
  print = print0
  AC.remettre()
  dire("sondes de la fiche, de l'équipement, des métiers, de la banque et du courrier")
end

return M
