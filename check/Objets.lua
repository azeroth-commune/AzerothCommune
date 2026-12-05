-- Tests du module Objets (Objets.lua, #131 : le balayage des objets du jeu, le catalogue, les noms d'objets, la recherche),
-- lancés par check.lua à leur place dans le déroulé (luajit AzerothCommune/check.lua, depuis le dossier des add-ons) : chaque
-- phase reçoit ctx, ce qu'elle lit du déroulé. Hors de la TOC et du zip.
local M = {}
local cadreObjets -- le cadre privé des noms d'objets, créé à la première demande au serveur (phase noms)

-- Partie 1 (la base n'est pas chargée) : ctx.cadres, les cadres créés jusque-là.
function M.noms(ctx)
  local ns, lib, cadres, fausseBase = ctx.ns, ctx.lib, ctx.cadres, ctx.fausseBase
  -- Noms d'objets (AC.Objet, AC.NomObjet) : le relevé (ici rien), puis le client, sinon demandé au serveur une fois par session
  -- et retenu pour la session à son arrivée.
  local client, demandesServeur = { [3] = { "Cuivre", "|lien3|" } }, {}
  C_Item = { GetItemInfo = function(id) local i = client[id]; if i then return i[1], i[2] end end,
    RequestLoadItemDataByID = function(id) demandesServeur[#demandesServeur + 1] = id end }
  assert(lib.NomObjet(3) == "|lien3|" and lib.Objet(3).nom == "Cuivre" and #demandesServeur == 0, "connu du client : son lien, rien de demandé")
  assert(lib.NomObjet(4) == "objet 4" and lib.NomObjet(4) == "objet 4" and lib.Objet(4) == nil)
  assert(#demandesServeur == 1 and demandesServeur[1] == 4, "demandé une seule fois au serveur")
  client[4] = { "Épice", "|lien4|" }
  cadreObjets = cadres[#cadres] -- le cadre privé d'Interface.lua, créé à la première demande au serveur
  cadreObjets.onEvent(cadreObjets, "ITEM_DATA_LOAD_RESULT", 4, true)
  client[4] = nil -- sorti du cache du jeu : retenu pour la session
  assert(ns.objetsDeSession[4].link == "|lien4|" and lib.NomObjet(4) == "|lien4|", "nom arrivé : retenu pour la session")
  -- Trouver un objet : un lien, un ID, le nom exact d'un objet (sans casse), à défaut le nom d'une recette (son produit).
  ns.lire.objets = function() return { [1] = { name = "Barre de fer", link = "|lien1|" }, [2] = { name = "Toile de lin" } } end
  ns.lire["base des recettes"] = function() return { [7] = { name = "Fonte du cuivre", output = 2840 } } end
  assert(lib.TrouverObjet("|Hitem:2589:0|h") == 2589 and lib.TrouverObjet("42") == 42, "lien, ID")
  assert(lib.TrouverObjet("barre DE fer") == 1 and lib.TrouverObjet("fonte du cuivre") == 2840, "nom d'objet, nom de recette")
  assert(lib.TrouverObjet("rien") == nil)
  fausseBase()
  print("Azeroth Commune : noms d'objets OK")
end

function M.recherche(ctx)
  local ns, lib = ctx.ns, ctx.lib
  -- Recherche d'objets (#49) : objets vus et objets fabriqués de la base des recettes, sans doublon ; fabricables d'abord,
  -- puis ceux qui commencent par le texte, puis les noms courts, puis l'ID. L'index est refait au plus toutes les 5 s.
  do
  local horloge = 0
  GetTime = function() return horloge end
  ns.lire.objets = function() return { [1] = { name = "Barre de bronze" }, [2] = { name = "Bronze" },
    [3] = { name = "Lame en bronze" }, [4] = { name = "Fer" }, [5] = {} } end
  ns.lire["base des recettes"] = function() return { [9] = { name = "Lame en bronze", output = 3 },
    [8] = { name = "Cuirasse changeante", output = 210794 } } end
  local trouves = lib.ChercherObjets("  BRON ")
  assert(#trouves == 3 and trouves[1].id == 3 and trouves[1].fabricable and trouves[2].id == 2 and trouves[3].id == 1
    and not trouves[2].fabricable, "ordre, sans doublon")
  assert(trouves[1].name == "Lame en bronze", trouves[1].name)
  local change = lib.ChercherObjets("chang")
  assert(#change == 1 and change[1].id == 210794 and change[1].name == "Cuirasse changeante" and change[1].fabricable,
    "objet fabriqué jamais vu : trouvé par le nom de sa recette")
  assert(#lib.ChercherObjets("b") == 0 and #lib.ChercherObjets(nil) == 0, "au moins 2 lettres")
  assert(#lib.ChercherObjets("bron", 1) == 1 and lib.ChercherObjets("bron", 1)[1].id == 3, "en nombre limité")
  local beaucoup = {}
  for i = 1, 20 do beaucoup[100 + i] = { name = "Objet " .. i } end
  ns.lire.objets = function() return beaucoup end
  assert(#lib.ChercherObjets("objet") == 0, "index gardé moins de 5 s")
  horloge = 5
  assert(#lib.ChercherObjets("objet") == 8 and #lib.ChercherObjets("objet", 30) == 20, "8 par défaut")
  ns.lire.objets, ns.lire["base des recettes"] = function() return nil end, function() return {} end
  horloge = 10
  assert(#lib.ChercherObjets("objet") == 0, "rien de relevé : rien")
  GetTime = nil
  end
  print("Azeroth Commune : recherche d'objets OK")
end

-- Dans le bloc des sondes de check.lua : ctx.etat(nom), ctx.rougeUneFois(nom, relever).
function M.sondesNoms(ctx)
  local ns, lib, etat, rougeUneFois, noop = ctx.ns, ctx.lib, ctx.etat, ctx.rougeUneFois, function() end
  -- Noms d'objets (un objet en cache : pas relancés) : le client rend son nom ; un objet pas encore en cache n'est pas vérifié.
  local client = { [3] = { "Cuivre", "|lien3|" } }
  C_Item = { GetItemInfo = function(id) local i = client[id]; if i then return i[1], i[2] end end, RequestLoadItemDataByID = noop }
  ns.sondes["nom d'objet"] = nil
  assert(lib.NomObjet(99) == "objet 99" and etat("nom d'objet") == "pas encore vue", "pas en cache : pas vérifié")
  assert(lib.NomObjet(3) == "|lien3|" and etat("nom d'objet") == "vert", "en cache : verte")
  client[5] = { "", "|lien5|" }
  rougeUneFois("nom d'objet", function() lib.NomObjet(5) end)
  assert(lib.NomObjet(5) == "|lien5|", "nom vide : lien rendu tel quel")
  -- Le serveur dit l'avoir envoyé (ITEM_DATA_LOAD_RESULT réussi) et le client ne rend rien : rouge aussi.
  lib.Objet(6) -- pas en cache : demandé au serveur
  rougeUneFois("nom d'objet", function() cadreObjets.onEvent(cadreObjets, "ITEM_DATA_LOAD_RESULT", 6, true) end)
  ns.sondes["nom d'objet"] = nil
  lib.Objet(8)
  cadreObjets.onEvent(cadreObjets, "ITEM_DATA_LOAD_RESULT", 8, false) -- objet inexistant : le serveur dit non
  assert(etat("nom d'objet") == "pas encore vue", "chargement refusé : pas vérifié")
end

-- Partie 2 (la base chargée) : ctx.requested, les objets demandés au serveur par le bouchon C_Item.
function M.balayage(ctx)
  local ns, requested = ctx.ns, ctx.requested
  AzerothCommuneItems, AzerothCommuneDB = {}, { lots = {} }
  ns.itemsReady()
  ns.itemTick()
  local items = AzerothCommuneItems.items
  assert(items[1] and items[2] and items[5] and not items[3], "catalogue local")
  assert(items[1].name == "Casque" and items[1].price == 50, "objet en cache enregistré tout de suite")
  assert(items[1].slot == "INVTYPE_HEAD" and items[1].class == 4)
  assert(#requested == 2 and requested[1] == 2 and requested[2] == 5, "seuls les objets hors cache sont demandés")
  assert(AzerothCommuneItems.next_id == 2001)

  ns.itemLoaded(5, false)
  assert(items[5].unknown, "inconnu du serveur : marqué pour ne pas redemander")
  ns.itemTick() -- rien de neuf à demander
  assert(#requested == 2)

  -- Borne du balayage (#56) : posée à la connexion (itemsReady), quand le catalogue des objets est chargé ; son plus grand
  -- ID et une marge de 5 000, sinon (repo cloné tel quel) 300 000, qui couvre Forever.
  do
  local avant = AzerothCommuneItems
  local function balayerDepuis(id)
    AzerothCommuneItems = {}
    ns.itemsReady()
    AzerothCommuneItems.next_id = id
    ns.itemTick(); ns.itemTick()
    return AzerothCommuneItems.next_id
  end
  assert(balayerDepuis(299001) == 300001, "sans catalogue : jusqu'à 300 000, pas plus loin")
  ns.catalogueObjets = { [7] = {}, [291005] = {} }
  assert(balayerDepuis(295001) == 296006, "avec le catalogue : son plus grand ID (291 005) et 5 000 de marge")
  ns.catalogueObjets = {}
  assert(balayerDepuis(299001) == 300001, "catalogue vide : comme sans catalogue")
  ns.catalogueObjets = nil
  balayerDepuis(1)
  AzerothCommuneItems = avant
  end
end

function M.catalogue(ctx)
  local ns = ctx.ns
  -- Objets (#52) : les objets relevés (1 nommé, 2 vu sans nom, 5 inconnu du serveur : scan plus haut), puis le catalogue des
  -- objets extrait du client (CatalogueObjets.lua, généré, privé au socle : ns.catalogueObjets) pour les autres, chaque
  -- ligne marquée « extrait du client ». La fusion est gardée 5 s.
  do
  local horloge, vus = 100, AzerothCommuneItems.items
  GetTime = function() return horloge end
  AzerothCommuneDB.lots.objets = { provenance = "relevé direct", build = 64000 }
  local ob, lotOb = lireBase(ns, "objets")
  assert(ob == vus and lotOb == AzerothCommuneDB.lots.objets, "sans catalogue (repo cloné tel quel) : les objets relevés, comme avant")
  local function ligne(nom, q) return { name = nom, quality = q, provenance = "extrait du client" } end
  ns.catalogueObjets = { [1] = ligne("Casque (client)", 1), [2] = ligne("Gants", 2), [5] = ligne("Objet fantôme", 1),
    [7] = ligne("Épée", 3) }
  ns.catalogueObjetsLot = { provenance = "extrait du client", build = 64000, version = "1.16.1.64000", date = "2026-11-21" }
  ob, lotOb = lireBase(ns, "objets")
  assert(ob[1] == vus[1] and ob[1].name == "Casque", "un objet relevé l'emporte")
  assert(ob[2].name == "Gants" and ob[2].provenance == "extrait du client", "vu, nom pas encore demandé au serveur : le catalogue")
  assert(ob[5] == vus[5], "inconnu du serveur : le relevé l'emporte")
  assert(ob[7].name == "Épée" and ob[7].quality == 3 and ob[7].provenance == "extrait du client", "jamais vu : le catalogue")
  assert(lotOb == AzerothCommuneDB.lots.objets and vus[7] == nil, "lot du relevé ; les objets relevés ne sont pas touchés")
  vus[8] = { name = "Neuf" }
  assert(lireBase(ns, "objets")[8] == nil, "fusion gardée moins de 5 s")
  horloge = 105
  assert(lireBase(ns, "objets")[8] == vus[8], "puis refaite")
  -- Le catalogue seul (rien de relevé, ou relevé sans nom) : son lot, extrait du client, peut-être périmé sous un autre build.
  AzerothCommuneItems.items = { [2] = { class = 4 } }
  ob, lotOb = lireBase(ns, "objets")
  assert(ob[2].name == "Gants" and ob[7] and lotOb.provenance == "extrait du client" and lotOb.build == 64000
    and not lotOb.perime, "le catalogue seul, sous le build du client")
  ns.catalogueObjetsLot.build = 63000
  assert(select(2, lireBase(ns, "objets")).perime, "extrait sous un autre build : peut-être périmé")
  ns.catalogueObjets, AzerothCommuneItems.items = {}, {}
  assert(select(2, lireBase(ns, "objets")) == "pas encore relevé", "ni objet relevé ni catalogue : pas encore relevé")
  ns.catalogueObjets, ns.catalogueObjetsLot, AzerothCommuneItems.items = nil, nil, vus
  GetTime = function() return 100 end
  end
end

-- Les questions, par l'adapter de test (tests/adaptateur/socle.lua), dans la partie « questions » de check.lua : ctx = { AC, lib,
-- ns, jeu (l'état des bouchons du jeu), MOI, ALT, ALT2, AILLEURS (des GUID), guidDe (le UnitGUID du jeu), lien(id), noop,
-- dire(message) }.
function M.questions(ctx)
  local AC, lib, ns, jeu, lien, noop, dire, guidDe = ctx.AC, ctx.lib, ctx.ns, ctx.jeu, ctx.lien, ctx.noop, ctx.dire, ctx.guidDe
  local MOI, ALT, ALT2, AILLEURS = ctx.MOI, ctx.ALT, ctx.ALT2, ctx.AILLEURS
  -- Objet : du relevé, à défaut du catalogue, à défaut du cache du jeu ; inconnu : demandé au serveur, retenu pour la session.
  AC.remplir{ objets = { [3575] = { nom = "Barre de fer", lien = lien(3575), prixRevente = 100 } } }
  local o = lib.Objet(3575)
  assert(o.nom == "Barre de fer" and o.lien == lien(3575) and o.prixRevente == 100, "l'objet relevé")
  o.nom = "touché"
  assert(lib.Objet(3575).nom == "Barre de fer" and lib.NomObjet(3575) == lien(3575), "une copie ; NomObjet sans tables")
  AC.remplir{}
  ns.catalogueObjets = { [2590] = { name = "Étoffe de laine", quality = 1 } }
  jeu.client[2590] = { "Wool Cloth", lien(2590), 33 }
  o = lib.Objet(2590)
  assert(o.nom == "Étoffe de laine" and o.lien == lien(2590) and o.prixRevente == 33, "nom du catalogue, lien et prix du jeu")
  jeu.demandes = {}
  assert(lib.Objet(7777) == nil and lib.Objet(7777) == nil and #jeu.demandes == 1 and jeu.demandes[1] == 7777, "inconnu : demandé une fois")
  jeu.client[7777] = { "Épice", lien(7777), 5 }
  AC.evenement("ITEM_DATA_LOAD_RESULT", 7777, true)
  jeu.client[7777] = nil -- le cache du jeu l'oublie
  o = lib.Objet(7777)
  assert(o and o.nom == "Épice" and o.prixRevente == 5 and lib.NomObjet(424243) == "objet 424243", "retenu pour la session")
  -- La demande des noms des objets des recettes vues passe dans le socle : une fois par recette et par session.
  jeu.demandes = {}
  AC.remplir{ recettes = { [3308] = { profession = "Minage", name = "Fondre l'or", output = 3577, reagents = { { id = 2776, qty = 1 } } } },
    objets = { [3577] = { nom = "Barre d'or" } } } -- nommé, sans lien : pas demandé (le catalogue nomme presque tout)
  assert(lib.BaseDesRecettes()[3308].output == 3577 and #jeu.demandes == 1 and jeu.demandes[1] == 2776, "seul le composant sans nom : demandé")
  lib.BaseDesRecettes()
  assert(#jeu.demandes == 1, "une fois par session")
  dire("objet, noms des objets des recettes vues")

  -- Trouver et chercher un objet sans tables : les objets et la base des recettes du socle.
  AC.remplir{ objets = { [3575] = { nom = "Barre de fer" }, [3576] = { nom = "Barre d'étain" } },
    recettes = { [2662] = { profession = "Forge", name = "Cuirasse en cuivre", output = 2852, reagents = {} } } }
  assert(lib.TrouverObjet("barre DE fer") == 3575 and lib.TrouverObjet("cuirasse en cuivre") == 2852
    and lib.TrouverObjet(lien(42)) == 42 and lib.TrouverObjet("rien") == nil, "nom, recette, lien")
  lib.Objet(8889) -- inconnu : demandé au serveur, qui l'envoie
  jeu.client[8889] = { "Graine de pierre", lien(8889), 1 }
  AC.evenement("ITEM_DATA_LOAD_RESULT", 8889, true)
  jeu.client[8889] = nil
  assert(lib.TrouverObjet("graine de PIERRE") == 8889, "un nom arrivé du serveur pendant la session (#129)")
  local t = lib.ChercherObjets("barre")
  assert(#t == 2 and t[1].id == 3575 and lib.ChercherObjets("cuirasse")[1].fabricable, "chercher : objets et recettes")
  AC.remplir{ objets = { [4000] = { nom = "Barre de mithril" } } }
  assert(#lib.ChercherObjets("barre") == 1, "remplir refait l'index de la recherche")
  dire("trouver et chercher un objet")
end

return M
