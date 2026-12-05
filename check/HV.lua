-- Tests du module HV (HV.lua, #131 : le cours de l'HV, son scan, ses fournisseurs, le dépôt), lancés par check.lua à leur place
-- dans le déroulé (luajit AzerothCommune/check.lua, depuis le dossier des add-ons) : chaque phase reçoit ctx, ce qu'elle lit du
-- déroulé (l'espace de noms privé du socle, son global, ses bouchons). Hors de la TOC et du zip.
local M = {}
local ns, lib, fausseBase

-- La ligne de l'HV d'un objet, comme la lisent les questions Cours et EtatHV : l'accesseur de la base, par ses fournisseurs.
local function lireHV() return ns.lireParFournisseurs("cours de l'HV", ns.lire["cours de l'HV"]()) end
-- Une fausse API d'Auctionator : ses prix (PRIX), son âge en jours (AGE), les appelants qu'elle reçoit (appels).
local appels = {}
local PRIX, AGE = { [2772] = 95, [2840] = 40, [2841] = 300 }, { [2772] = 0, [2840] = 0, [2841] = 3 }
local function fausseAPI()
  return { API = { v1 = {
    GetAuctionPriceByItemID = function(appelant, id) appels[#appels + 1] = appelant return PRIX[id] end,
    GetAuctionAgeByItemID = function(appelant, id) appels[#appels + 1] = appelant return AGE[id] end } } }
end
local function prendre(ctx) ns, lib, fausseBase = ctx.ns, ctx.lib, ctx.fausseBase end

-- Partie 1 (la base n'est pas chargée : fausseBase pose ses accesseurs).
function M.fournisseurs(ctx)
  prendre(ctx)
  local d, raison
  -- Fournisseurs des cours de l'HV (GameData#6, option B). Sans scan du socle, la lib passe directement par un fournisseur :
  -- une fausse API d'Auctionator donne les prix, provenance « autre add-on ». Son âge 0 veut dire « vu aujourd'hui ».
  -- La ligne de l'HV d'un objet, comme la lisent les questions Cours et EtatHV : l'accesseur de la base, par ses fournisseurs.
  fausseBase() -- la base n'a pas scanné l'HV
  d, raison = lireHV()
  assert(d == nil and raison == "pas encore relevé", "ni scan ni fournisseur : " .. tostring(raison))
  time = os.time
  Auctionator = fausseAPI()
  local hv, lotHV = lireHV()
  assert(hv and hv.objet(2772).min == 95 and hv.objet(2772).age == 0 and hv.objet(2772).sources.min == "Auctionator", "prix venus d'Auctionator")
  assert(appels[1] == "AzerothCommune", "l'API d'Auctionator reçoit le nom de l'appelant")
  local vieux = hv.objet(2841)
  assert(vieux and vieux.min == nil and vieux.age == 3, "pas vu aujourd'hui (âge 3 j) : plus en vente, l'âge reste")
  assert(hv.objet(1) == nil and hv.hv == nil and hv.depot == nil, "objet inconnu d'Auctionator ; rien de la base")
  assert(lotHV.provenance == "autre add-on" and lotHV.fournisseur == "Auctionator" and lotHV.champs.min == "Auctionator", "lot autre add-on")
  assert(lotHV.build == nil and lotHV.releve == nil and not lotHV.fragile, "un autre add-on ne dit pas son build ; API publique : pas fragile")
  local reste = ns.champsARelever("cours de l'HV")
  assert(reste.min and reste.qty and reste.auctions and reste.tiers and reste.hist, "Auctionator là : GameData relève quand même tout")
  -- Un fournisseur qui plante ne fait pas planter la lecture (ni ne prive des autres).
  Auctionator.API.v1.GetAuctionPriceByItemID = function() error("Auctionator cassé") end
  assert(lireHV().objet(2772) == nil, "fournisseur en erreur : ignoré")
  Auctionator = { API = { v1 = { GetAuctionPriceByItemID = function() return 95 end } } } -- sans l'âge : on ne sait pas s'il est du jour
  assert(lireHV() == nil, "Auctionator sans GetAuctionAgeByItemID : pas fournisseur")
  Auctionator = nil

  -- TSM (API publique documentée, pas installé ici) : prix par TSM_API.GetCustomPriceValue("dbminbuyout", "i:<id>").
  TSM_API = { GetCustomPriceValue = function(source, item) if source == "dbminbuyout" and item == "i:2772" then return 88 end end }
  hv, lotHV = lireHV()
  assert(hv.objet(2772).min == 88 and lotHV.fournisseur == "TSM", "prix venus de TSM")
  TSM_API = nil

  -- AuctionDB : pas d'API publique, ses SavedVariables (fragile). La maison de la faction la plus récemment scannée ; un
  -- point qui n'est pas du dernier scan de la maison : plus en vente (min nil, quantité 0), l'historique reste.
  local T = os.time() - 600 -- dernier scan d'AuctionDB il y a 10 min
  AuctionDBForeverSaved = { houses = {
    ["na-forever-rp Alliance"] = { scans = { { T }, { T - 900 } }, items = {
      [2772] = ("%d,90,95,300 %d,0,0,10"):format(T - 900, T), [2840] = ("%d,41,45,800"):format(T),
      [44] = ("%d,20100,20100,1"):format(T - 900), [45] = ("%d,7,7,7"):format(T + 5) } },
    ["na-forever-pvp Alliance"] = { scans = { { 1000 } }, items = { [2772] = "1000,1,1,1" } },
    ["na-forever-rp Horde"] = { scans = { { T + 60 } }, items = { [2772] = ("%d,7,7,7"):format(T + 60) } } } }
  hv, lotHV = lireHV()
  local cuivre = hv.objet(2772)
  assert(cuivre.min == nil and cuivre.qty == 10 and #cuivre.hist == 2 and cuivre.hist[1][2] == 90 and cuivre.hist[1][3] == 300, "AuctionDB : quantité et historique")
  assert(hv.objet(2840).min == 41 and hv.objet(2840).qty == 800, "AuctionDB : prix du dernier scan")
  local retire = hv.objet(44)
  assert(retire.min == nil and retire.qty == 0 and #retire.hist == 1, "plus à l'HV au dernier scan : plus en vente, historique gardé")
  assert(hv.objet(45).min == 7, "point d'un perso de confiance plus récent que le dernier scan : frais")
  assert(lotHV.fournisseur == "AuctionDB" and lotHV.fragile and lotHV.champs.hist == "AuctionDB", "SavedVariables : marqué fragile")
  -- Pas de copie du lourd : AuctionDB a scanné il y a moins de 6 h, GameData ne garde pas l'historique ; le reste, si.
  reste = ns.champsARelever("cours de l'HV")
  assert(not reste.hist and reste.min and reste.qty and reste.auctions and reste.tiers, "AuctionDB frais : tout sauf l'historique")
  AuctionDBForeverSaved.houses["na-forever-rp Alliance"].scans = { { os.time() - 7 * 3600 } }
  assert(ns.champsARelever("cours de l'HV").hist, "dernier scan d'AuctionDB il y a 7 h : GameData garde l'historique")
  AuctionDBForeverSaved = { houses = "format changé" }
  assert(lireHV() == nil, "format d'AuctionDB changé : plus de fournisseur, rien ne plante")

  -- Sans scan du socle, Auctionator puis AuctionDB : prix d'Auctionator, quantité et historique d'AuctionDB.
  Auctionator = fausseAPI()
  local SV_ADB = { houses = { ["na-forever-rp Alliance"] = { scans = { { T } }, items = {
    [2772] = ("%d,90,95,300"):format(T), [2841] = ("%d,280,290,12"):format(T) } } } }
  AuctionDBForeverSaved = SV_ADB
  hv, lotHV = lireHV()
  cuivre = hv.objet(2772)
  assert(cuivre.min == 95 and cuivre.qty == 300 and cuivre.sources.min == "Auctionator" and cuivre.sources.qty == "AuctionDB", "Auctionator > AuctionDB")
  assert(hv.objet(2841).min == 280 and hv.objet(2841).sources.min == "AuctionDB", "Auctionator pas du jour : le prix d'AuctionDB")
  assert(lotHV.fournisseur == "Auctionator" and lotHV.champs.qty == "AuctionDB" and lotHV.fragile, "lot sans scan du socle")

  -- Avec GameData : son dernier scan fait foi pour prix, quantité, annonces, paliers (relevé direct) ; un objet absent de ce
  -- scan est plus en vente, même si Auctionator l'a vu aujourd'hui. L'historique : AuctionDB s'il est frais (pas de copie).
  local lotGD = { provenance = "relevé direct", build = 64000, date = "2026-11-19 10:00:00" }
  local marche = { items = { [2772] = { min = 100, qty = 5, auctions = 1, tiers = { { price = 100, qty = 5 } } } },
    hist = { [2840] = { { 1, 40, 3 } } }, time = T, scanned = "2026-11-19 10:00:00" }
  fausseBase({ ["cours de l'HV"] = function() return { hv = { ["6942-Alliance"] = marche }, depot = { rate24 = 0.3 } }, lotGD end })
  ns.sondes["maison de l'HV"].valeur = nil
  hv, lotHV = lireHV()
  assert(lib.Sondes()["maison de l'HV"].valeur == "6942-Alliance", "la maison de l'HV des fournisseurs : celle de la lib, sondée")
  cuivre = hv.objet(2772)
  assert(cuivre.min == 100 and cuivre.qty == 5 and cuivre.auctions == 1 and cuivre.tiers[1].price == 100, "le scan de GameData fait foi")
  assert(cuivre.sources.min == "GameData" and cuivre.sources.qty == "GameData" and cuivre.hist[1][1] == T and cuivre.sources.hist == "AuctionDB", "historique d'AuctionDB frais")
  retire = hv.objet(2841)
  assert(retire.min == nil and retire.qty == 0 and retire.sources.qty == "GameData" and #retire.hist == 1, "absent du scan de GameData : plus en vente")
  assert(lotHV.provenance == "relevé direct" and lotHV.build == 64000 and lotHV.fournisseur == nil and lotHV.releve == lotGD, "lot : relevé direct")
  assert(lotHV.champs.min == "GameData" and lotHV.champs.qty == "GameData" and lotHV.champs.hist == "AuctionDB" and lotHV.fragile, "d'où vient chaque champ")
  assert(hv.depot.rate24 == 0.3 and hv.hv["6942-Alliance"], "dépôt et relevé de GameData")
  assert(lotHV.scan.time == T and lotHV.scan.scanned == "2026-11-19 10:00:00" and lotHV.scan.items == nil, "lot : le dernier scan de ton HV (#13)")
  -- AuctionDB plus frais (7 h) : son historique reste le bon (des jours de points ; GameData vient peut-être de recommencer
  -- le sien, un seul point) ; celui de GameData seulement pour un objet qu'AuctionDB n'a pas. (Relecture de Negoce#1 : avec
  -- l'historique de GameData d'abord, Mécréant passait de 97 affaires à 3 et les Alertes de 51 à 0 sur les vraies données.)
  SV_ADB.houses["na-forever-rp Alliance"].scans = { { os.time() - 7 * 3600 } }
  marche.hist[2772] = { { T + 3600, 100, 5 } } -- GameData vient de recommencer son historique : un seul point
  hv, lotHV = lireHV()
  assert(hv.objet(2772).sources.hist == "AuctionDB" and hv.objet(2772).hist[1][1] == T, "historique : AuctionDB même pas frais, avant le point unique de GameData")
  assert(hv.objet(2840).sources.hist == "GameData", "historique de GameData pour un objet qu'AuctionDB n'a pas")
  marche.hist[2772] = nil
  assert(lotHV.champs.hist == "AuctionDB", "lot : historique d'AuctionDB")
  -- GameData sans scan de cet HV : les fournisseurs seuls.
  marche = nil
  ns.lire["cours de l'HV"] = function() return { hv = { ["6942-Horde"] = {} } }, lotGD end
  hv, lotHV = lireHV()
  assert(hv.objet(2772).min == 95 and lotHV.fournisseur == "Auctionator" and lotHV.scan == nil, "pas de scan de cet HV : fournisseurs")
  -- HV neutre ou faction inconnue : rien ne plante.
  local faction = UnitFactionGroup
  UnitFactionGroup = function() return nil end
  assert(pcall(lireHV) and pcall(ns.champsARelever, "cours de l'HV"), "faction inconnue")
  UnitFactionGroup = faction
  -- Sans fournisseur, avec GameData : son relevé ; rien de relevé : « pas encore relevé ».
  Auctionator, AuctionDBForeverSaved = nil, nil
  ns.lire["cours de l'HV"] = function() return { hv = { ["6942-Alliance"] = { items = { [2841] = { min = 500, qty = 4 } } } } }, lotGD end
  hv, lotHV = lireHV()
  assert(hv.objet(2841).min == 500 and lotHV.provenance == "relevé direct" and lotHV.champs.min == "GameData", "GameData seul")
  reste = ns.champsARelever("cours de l'HV")
  assert(reste.min and reste.qty and reste.auctions and reste.tiers and reste.hist, "sans fournisseur : GameData relève tout")
  ns.lire["cours de l'HV"] = function() end
  d, raison = lireHV()
  assert(d == nil and raison == "pas encore relevé", "GameData sans relevé, sans fournisseur : " .. tostring(raison))
  fausseBase()
  print("Azeroth Commune : fournisseurs des cours de l'HV OK")
end

function M.prixAchat(ctx)
  prendre(ctx)
  -- Prix d'achat (Negoce#14, LibCommune#27 ; la question AC.PrixAchat, HV.lua) : le moins cher entre marchand et HV,
  -- palier par palier ; règle reprise de Handshake. Marchands : le moins cher à l'unité, hors stock limité et monnaies spéciales.
  GetTime = function() return 0 end -- les lignes de l'HV et les prix des marchands sont gardés le temps d'une image
  local hvTest = {
    [3575] = { tiers = { { price = 300, qty = 10 }, { price = 310, qty = 30 } }, qty = 40 }, -- barres : deux paliers
    [2772] = { tiers = { { price = 100, qty = 5 } }, qty = 5 },                             -- minerai : pas assez
    [2880] = { min = 500, qty = 50 },                                                       -- sans paliers
  }
  fausseBase({ ["cours de l'HV"] = function() return { hv = { ["6942-Alliance"] = { items = hvTest } } } end,
    marchands = function() return {
      [1] = { items = { { id = 2880, price = 600, stack = 5 }, { id = 159, price = 25 } } },
      [2] = { items = { { id = 2880, price = 100, limited = true }, { id = 159, price = 30 }, { id = 17, price = 10, cost_items = { 1 } } } },
    } end })
  ns.viderCache()
  local c, src, partiel = lib.PrixAchat(3575, 20)
  assert(c == 10 * 300 + 10 * 310 and src == "HV" and partiel == false, "palier par palier : " .. tostring(c))
  c, src, partiel = lib.PrixAchat(2772, 8)
  assert(c == 8 * 100 and src == "HV" and partiel == true, "pas assez à l'HV : reste au dernier palier, partiel")
  c, src = lib.PrixAchat(2880, 2)
  assert(c == 240 and src == "marchand", "marchand moins cher que l'HV, à l'unité, hors stock limité : " .. tostring(c))
  c, src = lib.PrixAchat(159, 2)
  assert(c == 50 and src == "marchand", "le marchand le moins cher")
  assert(lib.PrixAchat(17, 1) == nil, "payé en monnaie spéciale : pas un prix d'achat")
  assert(lib.PrixAchat(1, 3) == nil, "ni marchand ni HV : rien")
  hvTest[9] = { tiers = {} }
  assert(lib.PrixAchat(9, 1) == nil, "paliers vides : rien, sans erreur")
  -- Sans scan du socle, par un fournisseur sans paliers ni quantité (Auctionator) : son prix pour tout.
  fausseBase()
  ns.viderCache()
  Auctionator = fausseAPI()
  c, src, partiel = lib.PrixAchat(2772, 3)
  assert(c == 3 * 95 and src == "HV" and not partiel, "par Auctionator : " .. tostring(c))
  print("Azeroth Commune : prix d'achat OK")
end

-- Dans le bloc des sondes de check.lua : ctx.dits (les avertissements dits), ctx.etat(nom), ctx.rougeUneFois(nom, relever).
function M.sondesFournisseurs(ctx)
  prendre(ctx)
  local dits, etat, rougeUneFois = ctx.dits, ctx.etat, ctx.rougeUneFois
  -- Fournisseurs de prix, quand ils sont présents : leur API rend un prix numérique ou rien ; la première ligne seulement.
  fausseBase()
  AuctionDBForeverSaved, TSM_API = nil, nil
  for _, nom in ipairs({ "prix Auctionator", "prix TSM", "prix AuctionDB" }) do ns.sondes[nom] = nil end
  local avant = #dits
  Auctionator = fausseAPI()
  local hv = lireHV()
  assert(hv.objet(2772).min == 95 and etat("prix Auctionator") == "vert", "Auctionator : verte")
  for _, nom in ipairs({ "prix TSM", "prix AuctionDB" }) do
    assert(lib.RelancerSondes()[nom].etat == "pas encore vue", "fournisseur absent : pas encore vue, " .. nom)
  end
  assert(#dits == avant, "fournisseur absent : aucun avertissement")
  PRIX[2840] = "40" -- 2e ligne d'une lecture : pas vérifiée
  assert(hv.objet(2840).min == "40" and etat("prix Auctionator") == "vert", "seule la première ligne est vérifiée")
  rougeUneFois("prix Auctionator", function() lireHV().objet(2840) end)
  assert(lireHV().objet(2840).min == "40", "prix pas numérique : rendu tel quel")
  PRIX[2840], Auctionator = 40, nil
  TSM_API = { GetCustomPriceValue = function() return 88 end }
  assert(lireHV().objet(2772).min == 88 and etat("prix TSM") == "vert", "TSM : verte")
  TSM_API.GetCustomPriceValue = function() return { 88 } end
  rougeUneFois("prix TSM", function() lireHV().objet(2772) end)
  TSM_API = nil
  local maison = { scans = { { os.time() } }, items = { [2772] = ("%d,90,95,300"):format(os.time()), [2840] = 42 } }
  AuctionDBForeverSaved = { houses = { ["na-forever-rp Alliance"] = maison } }
  assert(lireHV().objet(2772).min == 90 and etat("prix AuctionDB") == "vert", "AuctionDB : verte")
  assert(lireHV().objet(1) == nil and etat("prix AuctionDB") == "vert", "objet absent d'AuctionDB : rien, verte")
  rougeUneFois("prix AuctionDB", function() lireHV().objet(2840) end)
  assert(lireHV().objet(2840) == nil, "point illisible : rien rendu, comme avant")
  AuctionDBForeverSaved = nil

  -- La première ligne non nulle d'une lecture est vérifiée (#45) : une lecture qui commence par un objet sans prix ne
  -- passe pas au vert sans avoir vu le format ; deux lignes sans prix : « pas encore vue ».
  local function lecture(premier, second) local hv = lireHV(); hv.objet(premier); hv.objet(second) end
  local fournisseurs = {
    { "prix Auctionator", function() Auctionator = fausseAPI() end, function() Auctionator = nil end },
    { "prix TSM", function() TSM_API = { GetCustomPriceValue = function(_, i) return PRIX[tonumber(i:match("%d+"))] end } end,
      function() TSM_API = nil end },
    { "prix AuctionDB", function()
        local items = {}
        for id, p in pairs(PRIX) do items[id] = type(p) == "number" and ("%d,%d,1,1"):format(os.time(), p) or p end
        AuctionDBForeverSaved = { houses = { ["na-forever-rp Alliance"] = { scans = { { os.time() } }, items = items } } }
      end, function() AuctionDBForeverSaved = nil end },
  }
  for _, f in ipairs(fournisseurs) do
    local nom, poser, oter = f[1], f[2], f[3]
    PRIX[2840] = "40" -- mal formé
    poser()
    ns.sondes[nom] = nil
    lecture(1, 2)
    assert(etat(nom) == "pas encore vue", nom .. " : deux lignes sans prix, pas encore vue")
    lecture(1, 2840)
    assert(etat(nom) == "rouge", nom .. " : 1re ligne sans prix, 2e mal formée : rouge, " .. etat(nom))
    PRIX[2840] = 40
    oter()
  end
end

-- Partie 2 (la base chargée) : ctx.export(clé), un export du socle ; le cadre du module HV est le global cadreHV.
function M.agregation(ctx)
  prendre(ctx)
  local m = ns.aggregate({
    { id = 2772, count = 20, buyout = 2000 },  -- 100 l'unité
    { id = 2772, count = 5, buyout = 400 },    -- 80 l'unité : le moins cher
    { id = 2772, count = 10, buyout = 1000 },  -- 100 : même palier que le premier
    { id = 2772, count = 1, buyout = 0 },      -- enchère sans achat immédiat : ignorée
    { id = 3575, count = 0, buyout = 150 },    -- quantité 0 lue comme 1
  })
  assert(m[2772].min == 80 and m[2772].qty == 35 and m[2772].auctions == 3)
  assert(#m[2772].tiers == 2 and m[2772].tiers[1].price == 80 and m[2772].tiers[2].qty == 30)
  assert(m[3575].min == 150)
end

function M.scan(ctx)
  prendre(ctx)
  local export, noop = ctx.export, function() end
  -- Lecture de l'HV : le scan appelle lui-même le signal « type relevé à nouveau » (#41 : plus de crochet).
  pousses = 0 -- global : check.lua est à 200 locales
  C_AuctionHouse = { ReplicateItems = noop, MakeItemKey = function(id) return { itemID = id } end,
    SendSearchQuery = function() pousses = pousses + 1 end, GetNumReplicateItems = function() return 1 end,
    GetReplicateItemInfo = function() return nil, nil, 5, nil, nil, nil, nil, nil, nil, 500, nil, nil, nil, nil, nil, nil, 2772 end }
  -- La maison de l'HV vient de la lib (ns.maisonHV, GameData#24) : « n° de serveur-faction », le numéro tiré du GUID
  -- (LibCommune#35 : le jeu ne donne plus le royaume).
  local MAISON = "6942-Alliance"
  UnitGUID = function(u) if u == "player" then return "Player-6942-014B6DDC" end end
  UnitFactionGroup, time, AzerothCommuneMarket = function() return "Alliance" end, os.time, {}
  local scanned, realPrint = 0, print
  ns.rappels["cours de l'HV"] = { function() scanned = scanned + 1 end } -- un rappel de QuandChange (AzerothCommune.lua)
  -- La demande se voit dans le chat, et l'absence de réponse aussi (le serveur n'a rien renvoyé le 26/11/2026).
  do
  local dits, after0, rep0, demandes = {}, C_Timer.After, C_AuctionHouse.ReplicateItems, 0
  GetTime = function() return 100 end -- jeu lancé il y a 100 s (Wine) : la première demande part quand même (27/11/2026)
  print, C_Timer.After = function(m) dits[#dits + 1] = m end, function(_, fn) fn() end -- délais écoulés sans réponse
  C_AuctionHouse.ReplicateItems = function() demandes = demandes + 1 end
  cadreHV.fn(cadreHV, "AUCTION_HOUSE_SHOW")
  C_Timer.After, C_AuctionHouse.ReplicateItems = after0, rep0
  assert(demandes == 1 and pousses == 0, "sans réponse : jamais de 2e demande, aucune recherche pour pousser la réponse")
  assert(dits[1]:find("demandée") and dits[2] and dits[2]:find("pas de réponse"),
    "scan demandé, puis sans réponse : dit dans le chat")
  end
  GetTime = function() return 20000 end -- la demande suivante passe le délai de 15 min
  print = noop
  cadreHV.fn(cadreHV, "AUCTION_HOUSE_SHOW")
  cadreHV.fn(cadreHV, "REPLICATE_ITEM_LIST_UPDATE")
  print = realPrint
  assert(AzerothCommuneMarket[MAISON].items[2772].min == 100 and scanned == 1, "HV lu, puis l'abonné prévenu une fois, sans crochet")
  -- Sans fournisseur, le scan de l'HV marche comme avant : GameData relève tout (prix, quantité, paliers, historique).
  local hvR = AzerothCommuneMarket[MAISON]
  assert(hvR.items[2772].qty == 5 and hvR.items[2772].auctions == 1 and hvR.items[2772].tiers[1].price == 100, "tout relevé")
  assert(#hvR.hist[2772] == 1 and hvR.hist[2772][1][2] == 100 and hvR.hist[2772][1][3] == 5, "historique relevé")
  local hvLib, lotLib = lireBase(ns, "cours de l'HV")
  assert(hvLib.objet(2772).min == 100 and hvLib.objet(2772).sources.min == "GameData" and lotLib.provenance == "relevé direct", "lu par la lib")
  -- Après un /reload (GetTime sans mémoire), un scan enregistré il y a moins de 15 min suffit : pas de 2e demande, que le
  -- serveur laisserait sans réponse en bloquant les recherches de l'HV (28/11/2026).
  do
  local rep0, after0, demandes = C_AuctionHouse.ReplicateItems, C_Timer.After, 0
  C_AuctionHouse.ReplicateItems, C_Timer.After = function() demandes = demandes + 1 end, function(_, fn) fn() end
  GetTime, print = function() return 50000 end, noop
  cadreHV.fn(cadreHV, "AUCTION_HOUSE_SHOW")
  cadreHV.fn(cadreHV, "AUCTION_HOUSE_CLOSED")
  assert(demandes == 0, "scan enregistré il y a moins de 15 min : pas de nouvelle demande")
  hvR.time, AzerothCommuneDB.scanDemande = os.time() - 16 * 60, os.time() - 16 * 60 -- scan et demande d'il y a 16 min
  GetTime = function() return 60000 end
  cadreHV.fn(cadreHV, "AUCTION_HOUSE_SHOW")
  cadreHV.fn(cadreHV, "AUCTION_HOUSE_CLOSED")
  assert(demandes >= 1, "scan enregistré il y a plus de 15 min : demandé")
  -- La demande est restée sans réponse, puis /reload (GetTime repart) : pas de nouvelle demande avant 15 min (29/11/2026).
  local avant = demandes
  GetTime = function() return 5 end
  cadreHV.fn(cadreHV, "AUCTION_HOUSE_SHOW")
  cadreHV.fn(cadreHV, "AUCTION_HOUSE_CLOSED")
  assert(demandes == avant, "demande sans réponse avant le reload : pas de 2e demande")
  AzerothCommuneDB.scanDemande = os.time() - 16 * 60
  C_AuctionHouse.ReplicateItems, C_Timer.After, print = rep0, after0, realPrint
  end
  -- #122 : ns.scanHVEnAttente() dit si un scan est dû ou attend sa réponse ; la réponse est attendue jusqu'à
  -- 3 min (nombre d'entrées sondé toutes les 2 s, jamais de 2e demande), et aucun message ne conseille de recharger (le 30/11/2026, elle est arrivée au bout de 2 min 20).
  do
  local rep0, after0, dits, minuteurs, demandes, scanned0 = C_AuctionHouse.ReplicateItems, C_Timer.After, {}, {}, 0, scanned
  local horloge = 70000
  GetTime = function() return horloge end
  print = function(m) dits[#dits + 1] = m end
  C_Timer.After = function(d, fn) minuteurs[#minuteurs + 1] = { d, fn } end
  C_AuctionHouse.ReplicateItems = function() demandes = demandes + 1 end
  local function ecouler(d) -- lance les minuteurs posés pour ce délai
    for i = #minuteurs, 1, -1 do local m = minuteurs[i]; if m[1] == d then table.remove(minuteurs, i); m[2]() end end
  end
  hvR.time, AzerothCommuneDB.scanDemande = os.time() - 16 * 60, os.time() - 16 * 60
  assert(ns.scanHVEnAttente() == false, "HV fermé : pas de scan en attente")
  cadreHV.fn(cadreHV, "AUCTION_HOUSE_SHOW")
  assert(demandes == 0 and ns.scanHVEnAttente() == true, "HV ouvert, scan dû (demande dans la seconde) : vrai")
  ecouler(1)
  assert(demandes == 1 and ns.scanHVEnAttente() == true, "demande partie, réponse attendue : vrai")
  horloge = 70005
  cadreHV.fn(cadreHV, "AUCTION_HOUSE_CLOSED")
  assert(ns.scanHVEnAttente() == false, "HV fermé pendant l'attente : faux")
  cadreHV.fn(cadreHV, "AUCTION_HOUSE_SHOW")
  ecouler(1)
  assert(demandes == 1 and ns.scanHVEnAttente() == true, "HV rouvert pendant l'attente : vrai, pas de 2e demande")
  local p0 = pousses
  horloge = 70020
  for s = 2, 178, 2 do ecouler(s) end
  assert(demandes == 1 and pousses == p0, "nombre d'entrées sondé, ni recherche ni 2e demande")
  horloge = 70179
  assert(ns.scanHVEnAttente() == true, "2 min 59 sans réponse : toujours en attente")
  horloge = 70180
  ecouler(180)
  assert(dits[#dits]:find("pas de réponse du serveur pour l'hôtel des ventes ; rouvre l'HV dans 15 min", 1, true), "3 min sans réponse : dit")
  assert(ns.scanHVEnAttente() == false, "au-delà de 3 min : faux")
  for _, m in ipairs(dits) do assert(not m:find("/reload", 1, true), "aucun message ne conseille /reload : " .. m) end
  cadreHV.fn(cadreHV, "AUCTION_HOUSE_CLOSED")
  -- La réponse arrive : faux dès la lecture, ni relance ni message d'absence de réponse.
  horloge = 72000
  hvR.time, AzerothCommuneDB.scanDemande = os.time() - 16 * 60, os.time() - 16 * 60
  minuteurs, dits = {}, {}
  cadreHV.fn(cadreHV, "AUCTION_HOUSE_SHOW")
  ecouler(1)
  assert(demandes == 2 and ns.scanHVEnAttente() == true, "nouvelle demande en attente")
  -- Les entrées arrivent sans REPLICATE_ITEM_LIST_UPDATE (02/12/2026) : nombre changé puis stable 4 s, on lit.
  local nb0 = C_AuctionHouse.GetNumReplicateItems
  C_AuctionHouse.GetNumReplicateItems = function() return 2 end
  horloge = 72002; ecouler(2)
  horloge = 72004; ecouler(4)
  assert(ns.scanHVEnAttente() == true, "nombre stable depuis 2 s : pas encore lu")
  horloge = 72006; ecouler(6)
  C_AuctionHouse.GetNumReplicateItems = nb0
  assert(ns.scanHVEnAttente() == false, "HV lu sans l'événement : plus en attente")
  horloge = 72180
  local p1 = pousses
  for s = 2, 178, 2 do ecouler(s) end ecouler(180)
  assert(pousses == p1 and demandes == 2 and not dits[#dits]:find("pas de réponse", 1, true), "lu : ni recherche qui pousse ni message d'absence")
  cadreHV.fn(cadreHV, "AUCTION_HOUSE_CLOSED")
  -- /reload pendant l'attente : la demande d'avant (moins de 3 min, pas lue) est encore attendue, sans 2e demande (01/12/2026).
  horloge = 80000
  AzerothCommuneMarket[MAISON].time, AzerothCommuneDB.scanDemande = os.time() - 16 * 60, os.time() - 30 -- lu au tour d avant
  minuteurs = {}
  cadreHV.fn(cadreHV, "AUCTION_HOUSE_SHOW")
  ecouler(1)
  assert(demandes == 2 and ns.scanHVEnAttente() == true, "demande d'avant le reload : en attente, pas redemandée")
  local p2 = pousses
  C_AuctionHouse.IsThrottledMessageSystemReady = function() return false end
  for s = 2, 148, 2 do ecouler(s) end
  assert(pousses == p2, "demande d'avant le reload : attendue sans recherche")
  C_AuctionHouse.IsThrottledMessageSystemReady = nil
  minuteurs = {}
  cadreHV.fn(cadreHV, "AUCTION_HOUSE_CLOSED")
  cadreHV.fn(cadreHV, "AUCTION_HOUSE_SHOW")
  ecouler(1) ecouler(2) -- la demande, puis le dépôt
  assert(#minuteurs == 0, "déjà en attente : rien de reposé")
  cadreHV.fn(cadreHV, "AUCTION_HOUSE_CLOSED")
  AzerothCommuneDB.scanDemande, scanned = os.time() - 16 * 60, scanned0
  C_AuctionHouse.ReplicateItems, C_Timer.After, print = rep0, after0, realPrint
  end

  -- Fournisseurs (GameData#6, option B). Un nouveau scan, 15 min plus tard, avec Auctionator et AuctionDB frais : GameData
  -- garde ce que son scan vient de voir (prix, quantité, annonces, paliers : comme avant, ils font foi en relevé direct),
  -- mais pas de copie de l'historique, qu'AuctionDB tient.
  local horloge = 100000 -- après les demandes ci-dessus
  GetTime = function() return horloge end
  local function scanHV()
    horloge = horloge + 1000
    print = noop
    cadreHV.fn(cadreHV, "AUCTION_HOUSE_SHOW")
    cadreHV.fn(cadreHV, "REPLICATE_ITEM_LIST_UPDATE")
    print = realPrint
  end
  Auctionator = { API = { v1 = { GetAuctionPriceByItemID = function(_, id) return ({ [2772] = 95, [9999] = 70 })[id] end,
    GetAuctionAgeByItemID = function(_, id) if id == 2772 or id == 9999 then return 0 end end } } } -- 9999 vu aujourd'hui
  local T = os.time() - 600
  AuctionDBForeverSaved = { houses = { ["na-forever-rp Alliance"] = { scans = { { T } }, items = { [2772] = ("%d,90,95,300"):format(T) } } } }
  local signale = 0 -- un add-on prévenu de chaque scan de l'HV par le signal « type relevé à nouveau »
  table.insert(ns.rappels["cours de l'HV"], function() signale = signale + 1 end)
  scanHV()
  assert(signale == 1, "scan de l'HV : signal « type relevé à nouveau » aux abonnés")
  hvR = AzerothCommuneMarket[MAISON]
  assert(scanned == 2 and hvR.items[2772].min == 100 and hvR.items[2772].qty == 5 and hvR.items[2772].tiers[1].price == 100, "prix, quantité, paliers gardés comme avant")
  assert(hvR.hist == nil, "AuctionDB frais : pas de copie de l'historique")
  hvLib, lotLib = lireBase(ns, "cours de l'HV")
  local l = hvLib.objet(2772)
  assert(l.min == 100 and l.sources.min == "GameData" and l.qty == 5 and l.hist[1][1] == T and l.sources.hist == "AuctionDB", "lu : scan de GameData, historique d'AuctionDB")
  assert(lotLib.provenance == "relevé direct" and lotLib.champs.hist == "AuctionDB", "relevé direct")
  local retire = hvLib.objet(9999)
  assert(retire.min == nil and retire.qty == 0, "absent du scan de GameData : plus en vente, même vu aujourd'hui par Auctionator")
  assert(export("hv").donnees().items == "2772,100,5,1,100:5", "export comme avant")
  -- AuctionDB plus frais (son dernier scan il y a 7 h) : GameData garde son historique, comme avant ; à la lecture,
  -- celui d'AuctionDB (plusieurs jours) passe quand même avant le point unique de GameData (relecture de Negoce#1).
  AuctionDBForeverSaved.houses["na-forever-rp Alliance"].scans = { { os.time() - 7 * 3600 } }
  scanHV()
  hvR = AzerothCommuneMarket[MAISON]
  assert(scanned == 3 and #hvR.hist[2772] == 1 and hvR.hist[2772][1][2] == 100, "historique gardé par GameData")
  assert(lireBase(ns, "cours de l'HV").objet(2772).sources.hist == "AuctionDB", "lu : l'historique d'AuctionDB d'abord")
  Auctionator, AuctionDBForeverSaved = nil, nil
  print("Azeroth Commune : fournisseurs des cours de l'HV OK")

  -- Sondes du relevé (#131). Le scan : la première ligne (index 0) porte une quantité, un prix d'achat immédiat (ou rien) et un
  -- itemID ; une réponse sans itemID la met au rouge, un seul avertissement, et le scan est rangé tel quel.
  assert(lib.Sondes()["scan de l'HV"].etat == "vert", "scan de l'HV : verte après les scans d'au-dessus")
  print = noop
  assert(lib.RelancerSondes()["scan de l'HV"].etat == "vert", "HV ouvert : pas relancée, son dernier résultat reste")
  print = realPrint
  local dits = {}
  local info0 = C_AuctionHouse.GetReplicateItemInfo
  C_AuctionHouse.GetReplicateItemInfo = function() return nil, nil, 5, nil, nil, nil, nil, nil, nil, 500 end -- sans itemID
  ns.sondes["scan de l'HV"] = nil
  horloge = horloge + 1000
  print = function(m) dits[#dits + 1] = m end
  cadreHV.fn(cadreHV, "AUCTION_HOUSE_SHOW")
  cadreHV.fn(cadreHV, "REPLICATE_ITEM_LIST_UPDATE")
  horloge = horloge + 1000
  cadreHV.fn(cadreHV, "REPLICATE_ITEM_LIST_UPDATE")
  print = realPrint
  local s = lib.Sondes()["scan de l'HV"]
  local avertis = 0
  for _, m in ipairs(dits) do if m:find("scan de l'HV", 1, true) then avertis = avertis + 1 end end
  assert(s.etat == "rouge" and s.valeur[1] == 5 and s.valeur[2] == 500 and avertis == 1, "scan sans itemID : rouge, un seul avertissement")
  assert(AzerothCommuneMarket[MAISON].auctions == 1 and next(AzerothCommuneMarket[MAISON].items) == nil, "rangé tel quel (rien de lisible)")
  C_AuctionHouse.GetReplicateItemInfo = info0
  -- Le dépôt : la première mesure (CalculateCommodityDeposit) est un montant ; une autre réponse : rouge, rien de mesuré.
  local after0, vdb0, deposit0 = C_Timer.After, ns.VENDOR_DB, AzerothCommuneDB.deposit
  C_Timer.After = function(_, fn) fn() end
  ns.VENDOR_DB = { [2589] = { 10, 1, "1", 25 } } -- le tissu de lin : revendu 25 pc
  C_AuctionHouse.CalculateCommodityDeposit = function(_, _, n) return n * 5 end
  ns.sondes["dépôt de l'HV"] = nil
  print = noop
  cadreHV.fn(cadreHV, "AUCTION_HOUSE_SHOW")
  assert(lib.Sondes()["dépôt de l'HV"].etat == "vert" and AzerothCommuneDB.deposit.rate24 == 0.2, "dépôt mesuré : verte, taux 5 / 25")
  -- Un objet qui n'est pas une marchandise (une arme, un patron) ne rend aucun dépôt : la sonde n'est pas rouge pour autant.
  ns.VENDOR_DB = { [2589] = { 10, 1, "1", 25 }, [2488] = { 100, 1, "1", 20, 1 } }
  C_AuctionHouse.CalculateCommodityDeposit = function(id, _, n) if id == 2589 then return n * 5 end end
  ns.sondes["dépôt de l'HV"] = nil
  cadreHV.fn(cadreHV, "AUCTION_HOUSE_SHOW")
  assert(lib.Sondes()["dépôt de l'HV"].etat == "vert", "un objet sans dépôt de marchandise : pas rouge")
  C_AuctionHouse.CalculateCommodityDeposit = function() end
  ns.sondes["dépôt de l'HV"] = nil
  cadreHV.fn(cadreHV, "AUCTION_HOUSE_SHOW")
  assert(lib.Sondes()["dépôt de l'HV"].etat == "rouge", "aucun objet ne rend de dépôt : rouge")
  ns.VENDOR_DB, ns.sondes["dépôt de l'HV"] = { [2589] = { 10, 1, "1", 25 } }, nil
  AzerothCommuneDB.deposit = nil
  C_AuctionHouse.CalculateCommodityDeposit = function() return "5 pa" end
  dits = {}
  print = function(m) dits[#dits + 1] = m end
  cadreHV.fn(cadreHV, "AUCTION_HOUSE_SHOW")
  print = realPrint
  s = lib.Sondes()["dépôt de l'HV"]
  assert(s.etat == "rouge" and s.valeur == "5 pa" and dits[1]:find("dépôt de l'HV", 1, true), "dépôt pas un nombre : rouge, dit")
  assert(AzerothCommuneDB.errors.auction_deposit, "et le relevé du dépôt a planté (comparaison), noté dans les erreurs")
  cadreHV.fn(cadreHV, "AUCTION_HOUSE_CLOSED")
  C_Timer.After, ns.VENDOR_DB, AzerothCommuneDB.deposit, C_AuctionHouse.CalculateCommodityDeposit = after0, vdb0, deposit0, nil
  AzerothCommuneDB.errors.auction_deposit = nil
  print("Azeroth Commune : sondes du scan de l'HV et du dépôt OK")
end

-- Les questions, par l'adapter de test (tests/adaptateur/socle.lua), dans la partie « questions » de check.lua : ctx = { AC, lib,
-- ns, jeu (l'état des bouchons du jeu), MOI, ALT, ALT2, AILLEURS (des GUID), guidDe (le UnitGUID du jeu), lien(id), noop,
-- dire(message) }.
function M.questions(ctx)
  local AC, lib, ns, jeu, lien, noop, dire, guidDe = ctx.AC, ctx.lib, ctx.ns, ctx.jeu, ctx.lien, ctx.noop, ctx.dire, ctx.guidDe
  local MOI, ALT, ALT2, AILLEURS = ctx.MOI, ctx.ALT, ctx.ALT2, ctx.AILLEURS
  -- Cours et état de l'HV : le scan du socle (un objet absent : plus en vente) ; la ligne en mots du langage commun.
  local TIERS = { { price = 300, qty = 10 }, { price = 310, qty = 30 } }
  AC.remplir{ cours = { [3575] = { min = 300, qty = 40, tiers = TIERS, auctions = 4 } }, scan = "05/12 10:00" }
  local l = lib.Cours(3575)
  assert(l.min == 300 and l.qty == 40 and l.tiers[2].price == 310 and l.auctions == nil and l.sources == nil, "min, qty, tiers")
  assert(lib.Cours(2772).qty == 0 and lib.Cours(2772).min == nil, "absent du scan : plus en vente")
  local etat = lib.EtatHV()
  assert(etat.scan == "05/12 10:00" and etat.fournisseur == nil, "date du scan, pas de fournisseur")
  -- Le cache d'une image : la même ligne dans l'image ; relue à l'image suivante ; vidée par un relevé, même dans l'image.
  assert(lib.Cours(3575) == l, "même image : la même ligne")
  jeu.horloge = jeu.horloge + 1
  local l2 = lib.Cours(3575)
  assert(l2 ~= l and l2.min == 300, "image suivante : relue")
  local enVente = { { 3575, 5, 1250 } } -- { objet, quantité, prix de la pile }
  C_AuctionHouse.GetNumReplicateItems = function() return #enVente end
  C_AuctionHouse.GetReplicateItemInfo = function(i)
    local a = enVente[i + 1]
    return nil, nil, a[2], nil, nil, nil, nil, nil, nil, a[3], nil, nil, nil, nil, nil, nil, a[1]
  end
  local cours = {}
  assert(lib.QuandChange("Cours", function(q) cours[#cours + 1] = q end))
  AC.evenement("AUCTION_HOUSE_SHOW")
  AC.evenement("REPLICATE_ITEM_LIST_UPDATE") -- le scan de l'HV lu, dans la même image
  AC.evenement("AUCTION_HOUSE_CLOSED")
  local l3 = lib.Cours(3575)
  assert(l3 ~= l2 and l3.min == 250 and l3.qty == 5 and cours[1] == "Cours", "scan lu : cache vidé, nouvelle ligne, rappel")
  assert(lib.EtatHV().scan ~= "05/12 10:00", "état : le nouveau scan")
  -- Sans scan du socle : un fournisseur (Auctionator), sans paliers ; le cache le garde le temps d'une image.
  AC.remplir{}
  local prix = { [2772] = 95 }
  Auctionator = { API = { v1 = { GetAuctionPriceByItemID = function(_, id) return prix[id] end,
    GetAuctionAgeByItemID = function() return 0 end } } }
  local a = lib.Cours(2772)
  assert(a.min == 95 and a.tiers == nil and lib.EtatHV().fournisseur == "Auctionator" and lib.EtatHV().scan == nil, "fournisseur")
  prix[2772] = 80
  assert(lib.Cours(2772) == a and a.min == 95, "même image : la ligne gardée, mille prix sans saccade")
  jeu.horloge = jeu.horloge + 1
  assert(lib.Cours(2772).min == 80, "image suivante : relue")
  prix[2772] = 70
  AC.remplir{}
  assert(lib.Cours(2772).min == 70, "remplir vide le cache")
  Auctionator = nil
  AC.remplir{}
  assert(lib.Cours(2772) == nil and lib.EtatHV().scan == nil and lib.EtatHV().fournisseur == nil, "rien : nil")
  dire("cours, état de l'HV, cache d'une image")

  -- Prix d'achat sans tables : marchands et HV du socle ; les prix des marchands gardés le temps d'une image, vidés quand un
  -- marchand est vu. L'ancienne forme (lib:PrixAchat(id, qty, hv, marchands)) est retirée (#129).
  AC.remplir{ marchands = { [2880] = 100 }, cours = {
    [2880] = { min = 90, qty = 50, tiers = { { price = 90, qty = 50 } } },
    [2772] = { min = 100, qty = 5, tiers = { { price = 100, qty = 5 } } } } }
  local c, src, partiel = lib.PrixAchat(2880, 2)
  assert(c == 180 and src == "HV" and partiel == false, "HV moins chère : palier par palier")
  c, src, partiel = lib.PrixAchat(2772, 8)
  assert(c == 800 and src == "HV" and partiel == true, "pas assez à l'HV : le reste au dernier palier, partiel")
  assert(lib.PrixAchat(4242, 1) == nil, "ni marchand ni HV : nil")
  jeu.PNJ = "Creature-0-0-0-0-4242-0"
  GetMerchantNumItems = function() return 1 end
  GetMerchantItemID = function() return 2880 end
  C_MerchantFrame = { GetItemInfo = function() return { name = "Fil", price = 40, stackCount = 1, numAvailable = -1 } end }
  C_Map = { GetBestMapForUnit = noop }
  GetZoneText, GetSubZoneText = function() return "Hurlevent" end, function() return "" end
  AC.evenement("MERCHANT_SHOW") -- un marchand vu, dans la même image
  c, src = lib.PrixAchat(2880, 2)
  assert(c == 80 and src == "marchand", "marchand vu : les prix des marchands relus, même image")
  assert(lib.PrixMarchands == nil and select("#", lib.PrixAchat(2880, 2, { [2880] = { min = 10 } }, {})) == 2
    and lib.PrixAchat(2880, 2, { [2880] = { min = 10 } }, {}) == 80, "plus de tables passées au socle : ignorées")
  dire("prix d'achat")

  -- Dépôt : prix de revente × taux pour 8 h × facteur de durée × quantité, minimum respecté ; mesuré à l'HV (relevé simulé).
  AC.remplir{ objets = { [2589] = { nom = "Étoffe de lin", prixRevente = 25 } } }
  assert(lib.Depot(2589, 10, 8) == 50 and lib.Depot(2589, 10) == 50, "8 h, avant mesure : 20 % du prix de revente")
  assert(lib.Depot(2589, 10, 24) == 150 and lib.Depot(2589, 10, 2) == 25, "24 h : trois fois 8 h ; 2 h : la moitié")
  assert(lib.Depot(424242, 3, 8) == 1 and lib.Depot(2589, 10, 12) == nil, "sans prix de revente : le minimum ; 12 h : nil")
  ns.VENDOR_DB = { [2589] = { 10, 1, "1", 25 } } -- l'objet que le socle mesure (revente 25)
  C_AuctionHouse.CalculateCommodityDeposit = function(_, duree, n) assert(duree == 2, "mesuré pour 8 h") return n == 1 and 100 or n * 25 * 0.15 end
  AC.evenement("AUCTION_HOUSE_SHOW")
  AC.evenement("AUCTION_HOUSE_CLOSED")
  assert(lib.Depot(2589, 10, 8) == 100, "minimum mesuré : 1 pa")
  assert(lib.Depot(2589, 100, 8) == 375 and lib.Depot(2589, 100, 24) == 1125, "taux mesuré (15 % pour 8 h), 24 h : 45 %")
  dire("dépôt à 8 h et à 24 h")
end

return M
