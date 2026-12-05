-- Azeroth Commune, module HV (#131) : le cours de l'hôtel des ventes de bout en bout, son relevé (le scan complet), son
-- rangement, ses fournisseurs (Auctionator, TSM, AuctionDB), le dépôt d'une annonce, ses sondes, ses questions (Cours, EtatHV,
-- PrixAchat, Depot) et son export.
--   AzerothCommuneMarket[maison] : dernier scan complet de l'hôtel des ventes, sous la maison de l'HV (ns.maisonHV,
--                              « n° de serveur-faction », « 6942-Alliance ») : { scanned, time, auctions, items = { [itemID] =
--                              { min, qty, auctions, tiers = { { price, qty }, … } } }, hist } : par objet, le prix unitaire le
--                              plus bas, la quantité en vente et les paliers de prix les moins chers ; l'historique, seulement
--                              si aucun fournisseur ne le tient (AuctionDB frais). Lu aussi par tools/negoce.py de l'atelier.
--   AzerothCommuneDB.deposit     : { rate24, min, checked } : le dépôt mesuré à l'HV (rate24 : le taux pour 8 h).
--   AzerothCommuneDB.scanDemande : l'heure (time()) de la dernière demande de scan.
-- Rien ne se lit sans l'HV ouvert.
--
-- Fournisseurs (GameData#6). Un fournisseur tient un type de données relevées pour le joueur : l'API
-- publique d'un autre add-on d'abord, à défaut ses SavedVariables (fragile, si sa licence le permet), en dernier notre
-- propre relevé (la base du socle, nommée « GameData » dans les sources d'une ligne). On ne copie pas ce qui est lourd et
-- qu'un fournisseur tient déjà (l'historique de l'HV) ; ce que le scan du socle vient de voir est gardé et fait foi : un
-- « dernier vu » d'un autre add-on ne dit pas si l'objet est encore en vente. Sans scan ni fournisseur : « pas encore
-- relevé ».
-- ponytail: « GameData » reste le nom de notre scan dans sources et champs (lu par le Négoce) ; à renommer avec lui.
--
-- Cours de l'HV, ligne d'un objet de ton HV (royaume-faction du personnage connecté) :
--   Avec un scan de GameData pour cet HV : min (prix unitaire le plus bas), qty (quantité en vente), auctions (annonces),
--     tiers (paliers { {price, qty} }) de son dernier scan, relevé direct ; un objet absent de ce scan est plus en vente
--     (min nil, qty 0). hist ({ {heure, min, qté}, … }) : AuctionDB dès qu'il en a un, même ancien (un historique reste juste) ;
--     sinon celui de GameData. GameData n'en garde pas de copie quand AuctionDB a scanné l'HV il y a moins de 6 h.
--   Sans : les fournisseurs seuls. min : Auctionator (API v1 ; seulement si son âge est 0, « vu aujourd'hui » : le mieux
--     qu'il dise, pas « vu au dernier scan ») > TSM (TSM_API, non essayé) > AuctionDB ; qty et hist : AuctionDB. age :
--     jours depuis qu'Auctionator a vu l'objet. AuctionDB : un point qui n'est pas du dernier scan de la maison (ou plus
--     récent : persos de confiance) veut dire plus en vente (min nil, qty 0), l'historique reste.
-- Fournisseurs lus (rien de leur code n'est repris) : Auctionator (« All Rights Reserved ») et TSM par leur API publique
-- seulement ; AuctionDB (GPL v3 dans son LICENSE, LGPLv3 dans son TOC) n'a pas d'API publique : ses SavedVariables, au
-- format décrit dans son History.lua. Sa qty compte aussi les enchères sans achat immédiat.
local _, ns = ...
local lib = AzerothCommune

local HV = "cours de l'HV"
local CHAMPS = { [HV] = { "min", "qty", "auctions", "tiers", "hist" } }
local APPELANT = "AzerothCommune" -- l'API d'Auctionator demande le nom de l'add-on qui l'appelle
local AUCTIONDB_RECENT = 6 * 3600 -- un scan d'AuctionDB plus vieux : son historique n'est plus frais pour ton HV

local function maison() return ns.maisonHV() end -- même clé que AzerothCommuneMarket, sondée ; nil si la faction est inconnue

-- Sondes des fournisseurs : un prix numérique, ou rien, pour un objet. Vérifiées sur la première ligne non nulle de chaque
-- lecture (relevé en masse : un objet sans prix ne dit rien du format) ; un fournisseur absent n'est jamais lu : sa sonde
-- reste « pas encore vue », sans relevé sans contexte.
local function prixOuRien(p) return p == nil or type(p) == "number" end
ns.declarerSonde("prix Auctionator", "Auctionator.API.v1 rend un prix et un âge numériques, ou rien",
  function(p, age) return prixOuRien(p) and prixOuRien(age) end)
ns.declarerSonde("prix TSM", "TSM_API.GetCustomPriceValue rend un prix numérique, ou rien", prixOuRien)
ns.declarerSonde("prix AuctionDB", "AuctionDBForeverSaved : la ligne d'un objet est « heure,min,médiane,qté … », ou rien",
  function(l) return l == nil or (type(l) == "string" and l:find("^%d+,%d+,%d+,%d+") ~= nil) end)
-- Une fonction qui sonde nom sur sa première ligne non nulle seulement (une par lecteur, donc par lecture).
local function premiereLigne(nom)
  local faite = false
  return function(premier, ...)
    if not faite and premier ~= nil then faite = true; ns.sonder(nom, premier, ...) end
  end
end

-- AuctionDB v2.8.1 : AuctionDBForeverSaved.houses["<région-règles> <Faction>"] = { items = { [itemID] = "heure,min,médiane,
-- qté heure,…" (du plus ancien au plus récent ; min 0 : seulement des enchères sans achat immédiat) }, scans = { {heure, …} } }.
-- Sa maison de la faction du personnage, la plus récemment scannée (la clé dit la région, pas le royaume), et l'heure de
-- ce dernier scan.
local function maisonAuctionDB()
  local sv, faction = AuctionDBForeverSaved, lib.Faction()
  if type(sv) ~= "table" or type(sv.houses) ~= "table" or not faction then return nil end
  faction = " " .. faction
  local meilleure, quand = nil, -1
  for nom, h in pairs(sv.houses) do
    if type(nom) == "string" and nom:sub(-#faction) == faction and type(h) == "table" and type(h.items) == "table" then
      local t = 0
      for _, scan in ipairs(type(h.scans) == "table" and h.scans or {}) do
        t = math.max(t, type(scan) == "table" and tonumber(scan[1]) or 0)
      end
      if t > quand then meilleure, quand = h, t end
    end
  end
  return meilleure, quand
end

-- Chaque fournisseur : lecteur() rend une fonction (itemID) -> { champ = valeur } s'il est présent, sinon nil. lourds :
-- les champs qu'il donne encore à côté du scan de GameData (pas de copie), frais() : ses données valent pour ton HV.
ns.fournisseurs = {
  [HV] = {
    { nom = "Auctionator", provenance = "autre add-on", champs = { "min", "age" },
      lecteur = function()
        local api = Auctionator and Auctionator.API and Auctionator.API.v1
        if not (api and api.GetAuctionPriceByItemID and api.GetAuctionAgeByItemID) then return nil end
        local sonder = premiereLigne("prix Auctionator")
        return function(id)
          local p = api.GetAuctionPriceByItemID(APPELANT, id)
          if not p then sonder(p) return nil end -- nil : pas vérifié (premiereLigne) ; false : vérifié
          local age = api.GetAuctionAgeByItemID(APPELANT, id) -- jours ; nil au-delà de 21
          sonder(p, age)
          return { min = age == 0 and p or nil, age = age } -- pas vu aujourd'hui : plus en vente
        end
      end },
    -- ponytail: TSM n'est pas installé ici, écrit d'après son API publique documentée, jamais essayé en jeu.
    { nom = "TSM", provenance = "autre add-on", champs = { "min" },
      lecteur = function()
        if not (TSM_API and TSM_API.GetCustomPriceValue) then return nil end
        local sonder = premiereLigne("prix TSM")
        return function(id)
          local p = TSM_API.GetCustomPriceValue("dbminbuyout", "i:" .. id)
          sonder(p)
          return p and { min = p }
        end
      end },
    { nom = "AuctionDB", provenance = "autre add-on", fragile = true, champs = { "min", "qty", "hist" }, lourds = { "hist" },
      frais = function() local _, quand = maisonAuctionDB() return quand ~= nil and time() - quand < AUCTIONDB_RECENT end,
      lecteur = function()
        local h, quand = maisonAuctionDB()
        if not h then return nil end
        local sonder = premiereLigne("prix AuctionDB")
        return function(id)
          local s = h.items[id]
          sonder(type(s) == "string" and s:sub(1, 40) or s) -- son début : un historique peut être long
          if type(s) ~= "string" then return nil end
          local hist = {}
          for t, min, med, qty in s:gmatch("(%d+),(%d+),(%d+),(%d+)") do
            min = tonumber(min)
            hist[#hist + 1] = { tonumber(t), min > 0 and min or nil, tonumber(qty), tonumber(med) }
          end
          local der = hist[#hist]
          if not der then return nil end
          if der[1] < quand then return { min = nil, qty = 0, hist = hist } end -- plus à l'HV à son dernier scan
          return { min = der[2], qty = der[3], hist = hist }
        end
      end },
  },
}

-- Le dernier scan du socle pour ton HV (ce que rend la base : { hv = AzerothCommuneMarket, depot }, ou nil), en lecteur
-- du même genre : un objet absent de ce scan est plus en vente. 2e retour : ce scan.
local function lecteurDuSocle(d)
  local h = maison()
  local m = h and d and d.hv and d.hv[h]
  if not m then return nil end
  return function(id)
    local r = { qty = 0, hist = m.hist and m.hist[id] }
    for k, v in pairs(m.items and m.items[id] or {}) do r[k] = v end
    return r
  end, m
end

local function presents(typeDeDonnees)
  local out = {}
  for _, f in ipairs(ns.fournisseurs[typeDeDonnees] or {}) do
    local ok, lire = pcall(f.lecteur)
    if ok and lire then
      local frais = false
      if f.frais then local okF, v = pcall(f.frais); frais = okF and v end
      out[#out + 1] = { nom = f.nom, provenance = f.provenance, fragile = f.fragile, champs = f.champs, lourds = f.lourds,
        frais = frais, lire = lire }
    end
  end
  return out
end

-- Les champs que GameData garde à son scan : tous, sauf un champ lourd qu'un fournisseur présent tient, frais, pour ton HV.
function ns.champsARelever(typeDeDonnees)
  local reste = {}
  for _, c in ipairs(CHAMPS[typeDeDonnees] or {}) do reste[c] = true end
  if not maison() then return reste end
  for _, f in ipairs(presents(typeDeDonnees)) do
    if f.frais then for _, c in ipairs(f.lourds or {}) do reste[c] = nil end end
  end
  return reste
end

-- Appelé par les questions Cours et EtatHV (plus bas) ; d, lotGD : ce que rend la base (nil sans relevé).
-- Rend { objet = fn(itemID) -> ligne ou nil, hv, depot } et le lot { provenance, fournisseur, champs, releve, fragile, scan }.
-- ligne = { min, qty, auctions, tiers, hist, age, sources = { champ = nom du fournisseur } }. Lot : celui de GameData
-- (relevé direct) s'il a scanné ton HV, sinon la provenance du premier fournisseur (« autre add-on » et son nom ; un autre
-- add-on ne dit pas son build : ni build ni date) ; champs = { champ = qui le donne } ; releve : le lot de GameData ;
-- scan = { time (heure du jeu, time()), scanned (date lisible) } : le dernier scan de GameData pour ton HV, absent sans lui
-- (le lot de GameData vaut pour tous ses HV, scan pour le tien).
function ns.lireParFournisseurs(typeDeDonnees, d, lotGD)
  local chaine = presents(typeDeDonnees)
  local gd, scan = lecteurDuSocle(d)
  if gd then -- son scan fait foi ; un fournisseur ne donne plus que ses champs lourds (l'historique), avant GameData
    -- même s'il n'est plus frais : un historique de plusieurs jours reste juste quand son dernier point a 7 h, alors que
    -- celui de GameData peut n'avoir qu'un point (il le recommence quand AuctionDB était frais). « frais » ne décide que
    -- de ce que GameData garde à son scan (ns.champsARelever).
    local avant = {}
    for _, f in ipairs(chaine) do
      if f.lourds then f.champs = f.lourds; avant[#avant + 1] = f end
    end
    avant[#avant + 1] = { nom = "GameData", provenance = "relevé direct", champs = CHAMPS[typeDeDonnees], lire = gd }
    chaine = avant
  end
  if #chaine == 0 then return nil, "pas encore relevé" end
  local champs, lot = {}, {}
  for _, f in ipairs(chaine) do
    for _, c in ipairs(f.champs) do
      if not champs[c] then champs[c], lot.fragile = f.nom, lot.fragile or f.fragile end
    end
  end
  if gd then for k, v in pairs(lotGD or {}) do lot[k] = v end
  else lot.provenance, lot.fournisseur = chaine[1].provenance, chaine[1].nom end
  lot.champs, lot.releve = champs, lotGD
  lot.scan = scan and { time = scan.time, scanned = scan.scanned }
  local function objet(id)
    local ligne, sources = {}, {}
    for _, f in ipairs(chaine) do
      local ok, r = pcall(f.lire, id) -- un fournisseur qui plante ne prive pas des autres
      if ok and type(r) == "table" then
        for _, c in ipairs(f.champs) do
          if ligne[c] == nil and r[c] ~= nil then ligne[c], sources[c] = r[c], f.nom end
        end
      end
    end
    if not next(ligne) then return nil end
    ligne.sources = sources
    return ligne
  end
  return { objet = objet, hv = d and d.hv, depot = d and d.depot }, lot
end

---------------------------------------------------------------------------------------------------
-- Hôtel des ventes : scan complet (C_AuctionHouse.ReplicateItems). Ce qu'on sait de Forever (AuctionDB, GPL,
-- commentaires de son Scan.lua) : environ 85 000 entrées, données en ~10 s, index 0..n-1, un scan par 15 min
-- et par session (une 2e demande est ignorée), REPLICATE_ITEM_LIST_UPDATE arrive une fois avec les données
-- puis des milliers de fois pendant que les infos d'objets chargent ; itemID, quantité et prix d'achat
-- immédiat sont toujours là. Le prix d'achat immédiat vaut pour toute la pile.
-- Le scan est demandé à l'ouverture de l'HV si le dernier date de plus de 15 min ; si un autre add-on
-- (AuctionDB) l'a déjà demandé, on lit simplement les mêmes données.
-- Paliers gardés : jusqu'à couvrir 60 % de ce qui est en vente (et au moins 2 000 unités), au plus 60 prix. Les 8
-- premiers ne voyaient que la fine couche bon marché d'un marché à deux étages (le charbon : 530 unités à 4-5 pa,
-- le gros à 13 pa, le 18/11/2026) ; le Négoce lit l'échelle entière.
local SCAN_COOLDOWN, TIERS = 15 * 60, 60
local ceder -- plus bas : cède la main à l'image suivante pendant la lecture
local ahOpen, reading, lastRequest, readAt, readI, readN = false, false, nil, nil, 0, 0 -- pas 0 : sous Wine, GetTime() part du lancement du jeu

local house = ns.maisonHV
-- ponytail: un HV par royaume et faction ; les HV neutres (gobelins) se mélangent à celui de la faction.

-- Lecture découpée : tout le travail du scan (lecture des ~200 000 entrées, regroupement, historique) tourne dans une
-- coroutine qui cède dès que l'image a pris BUDGET ms (2 000 entrées par image puis le regroupement d'un bloc gelaient
-- le jeu ~330 ms, mesuré le 02/12/2026, scénario scan-mesure). Hors du jeu (pas de debugprofilestop), tout d'un trait.
local BUDGET, debutImage = 8
ceder = function()
  if debutImage and coroutine.running() and debugprofilestop() - debutImage > BUDGET then coroutine.yield() end
end
local function decouper(nom, fn)
  local co = coroutine.create(fn)
  local function pas()
    debutImage = debugprofilestop and debugprofilestop()
    local ok, err = coroutine.resume(co)
    debutImage = nil
    AzerothCommuneDB.errors[nom] = (not ok) and tostring(err) or nil -- comme ns.safe, sur toute la coroutine
    if not ok then reading = false return end
    if coroutine.status(co) ~= "dead" then C_Timer.After(0, pas) end
  end
  pas()
end

-- rows : { {id, count, buyout}, … } -> { [itemID] = { min, qty, auctions, tiers = { {price, qty}, … } } }
local function aggregate(rows)
  local by = {}
  for _, r in ipairs(rows) do
    ceder()
    local count = (r.count and r.count > 0) and r.count or 1
    if r.id and r.buyout and r.buyout > 0 then
      local t = by[r.id] or {}
      t[#t + 1] = { math.floor(r.buyout / count), count }
      by[r.id] = t
    end
  end
  local out = {}
  for id, list in pairs(by) do
    ceder()
    table.sort(list, function(a, b) return a[1] < b[1] end)
    local total = 0
    for _, e in ipairs(list) do total = total + e[2] end
    local tiers, qty, cover = {}, 0, math.max(2000, total * 0.6)
    for _, e in ipairs(list) do
      local last = tiers[#tiers]
      if last and last.price == e[1] then last.qty = last.qty + e[2]
      elseif #tiers < TIERS and qty < cover then tiers[#tiers + 1] = { price = e[1], qty = e[2] } end
      qty = qty + e[2]
    end
    out[id] = { min = list[1][1], qty = qty, auctions = #list, tiers = tiers }
  end
  return out
end
ns.aggregate = aggregate

-- L'historique (lourd) n'est pas copié quand un fournisseur le tient, frais, pour cet HV (plus haut) ; prix,
-- quantité, annonces et paliers que le scan vient de voir sont toujours gardés : ils font foi.
local function historiqueFourni() return not ns.champsARelever("cours de l'HV").hist end

local function readReplicate()
  local n = C_AuctionHouse.GetNumReplicateItems()
  local rows = {}
  readI, readN = 0, n
  for idx = 0, n - 1 do
    local _, _, count, _, _, _, _, _, _, buyout, _, _, _, _, _, _, itemID = C_AuctionHouse.GetReplicateItemInfo(idx)
    if idx == 0 then ns.sonder("scan de l'HV", count, buyout, itemID) end
    rows[idx + 1] = { id = itemID, count = count, buyout = buyout }
    if idx % 500 == 0 then readI = idx; ceder() end
  end
  readI = n
  local items = aggregate(rows)
  rows = nil
  local h = house()
  -- Historique : prix le plus bas et quantité en vente à chaque scan (les 12 derniers), pour estimer ce qui part.
  local hist = AzerothCommuneMarket[h] and AzerothCommuneMarket[h].hist or {}
  local stamp = time()
  for id, it in pairs(items) do
    ceder()
    local list = hist[id] or {}
    list[#list + 1] = { stamp, it.min, it.qty }
    while #list > 12 do table.remove(list, 1) end
    hist[id] = list
  end
  for id, list in pairs(hist) do -- plus rien en vente : tout est parti (ou retiré)
    ceder()
    if not items[id] and list[#list][1] ~= stamp then
      list[#list + 1] = { stamp, nil, 0 }
      while #list > 12 do table.remove(list, 1) end
    end
  end
  AzerothCommuneMarket[h] = { scanned = ns.now(), time = stamp, auctions = n, items = items, hist = not historiqueFourni() and hist or nil }
  -- ponytail: lot entier, un seul HV relevé en pratique ; un lot par HV si un joueur en relève plusieurs (sinon l'HV
  -- de l'autre faction passe pour frais après un nouveau build)
  ns.noterLot("cours de l'HV", true)
  reading, readAt = false, GetTime()
  print(("Azeroth Commune : hôtel des ventes lu, %d enchères. /reload pour l'écrire sur le disque."):format(n))
  ns.signalerReleve("cours de l'HV") -- les rappels de AzerothCommune.QuandChange("Cours" ou "EtatHV")
end

-- Dépôt d'une annonce : un taux du prix de revente au marchand, avec un minimum par annonce. HV ouvert, on le mesure avec le
-- jeu (C_AuctionHouse.CalculateCommodityDeposit, durée n° 2 : 8 h sur Forever, qui a 2 h, 8 h et 24 h) : le taux sur 1 000
-- unités (le minimum n'y joue pas) et le minimum sur une seule unité d'un objet bon marché. Résultats : AzerothCommuneDB.deposit
-- = { rate24, min, checked }. Attention : rate24 est le taux pour 8 h (nom d'origine gardé dans la base) ; les autres durées
-- en sont des multiples mesurés au Journal du Négoce (AzerothCommune.Depot, plus bas).
local function learnDeposit()
  local rates, mins, sondee, essais = {}, {}, false, 0
  for id, d in pairs(ns.VENDOR_DB or {}) do
    local sell = d[4]
    if sell and sell > 0 then
      local many = C_AuctionHouse.CalculateCommodityDeposit(id, 2, 1000)
      essais = essais + 1
      -- un objet qui n'est pas une marchandise (arme, patron : 88 % de VendorData) ne rend rien : la première réponse est vérifiée
      if many ~= nil and not sondee then sondee = true; ns.sonder("dépôt de l'HV", many) end
      if many and many > 0 then
        local rate = many / (1000 * sell)
        rates[#rates + 1] = rate
        local one = C_AuctionHouse.CalculateCommodityDeposit(id, 2, 1)
        if one and one > rate * sell + 1 then mins[#mins + 1] = one end -- le minimum l'a emporté
      end
      if #rates >= 20 then break end
    end
  end
  if not sondee and essais > 0 then ns.sonder("dépôt de l'HV", nil) end -- aucun objet n'a rendu de montant
  if #rates == 0 then return end
  local function median(t) table.sort(t) return t[math.floor((#t + 1) / 2)] end
  AzerothCommuneDB.deposit = { rate24 = median(rates), min = #mins > 0 and median(mins) or nil, checked = ns.now() }
end

-- Arrivée du scan (mesuré le 02/12/2026, scénario scan-mesure, et journal de CraftersJournal du 24/11) : les entrées
-- arrivent seules, par tranches (~12 000 par seconde, 193 761 en 16 s), et REPLICATE_ITEM_LIST_UPDATE part à la fin
-- (puis des dizaines de milliers de fois pendant que les infos d'objets chargent) ; sur Forever il peut aussi ne jamais
-- partir (CraftersJournal). On ne dépend donc plus de lui : pendant l'attente, le nombre d'entrées est sondé toutes les
-- 2 s (0,14 ms l'appel) ; changé depuis la demande puis stable 4 s, on lit. L'événement, s'il vient, lit aussitôt.
-- Plus aucune recherche pour « pousser » la réponse (fausse piste du 30/11 au 01/12). Jamais de 2e demande : une
-- demande en moins de 15 min est ignorée et bloque les recherches de l'HV (28/11/2026).
-- Le délai compte aussi le dernier scan enregistré (heure du serveur) : après un /reload, GetTime() repart sans mémoire.
-- La dernière demande aussi est gardée à l'heure du serveur (AzerothCommuneDB.scanDemande) : une demande restée sans
-- réponse, puis un /reload ou une reconnexion, et la suivante partait trop tôt, sans réponse non plus (29/11/2026).
local ATTENTE, SONDE, STABLE = 3 * 60, 2, 4
local attenteDepuis -- GetTime() de la demande en attente
-- Secondes avant qu'un scan puisse être redemandé (0 : maintenant).
local function scanLeft()
  local left = lastRequest and SCAN_COOLDOWN - (GetTime() - lastRequest) or 0
  local m = AzerothCommuneMarket and AzerothCommuneMarket[house()]
  if m and m.time then left = math.max(left, SCAN_COOLDOWN - (time() - m.time)) end
  local d = AzerothCommuneDB and AzerothCommuneDB.scanDemande
  if d then left = math.max(left, SCAN_COOLDOWN - (time() - d)) end
  return math.max(0, math.ceil(left))
end
ns.scanLeft = scanLeft

-- Une demande attend sa réponse : faite il y a moins de 3 min, pas lue depuis (la lecture en cours compte comme lue).
local function enAttente()
  return attenteDepuis and not reading and not (readAt and readAt >= attenteDepuis) and GetTime() - attenteDepuis < ATTENTE
end

local function lancerLecture()
  if reading or (readAt and GetTime() - readAt < SCAN_COOLDOWN) then return end -- une lecture par scan
  reading = true
  decouper("auction_read", readReplicate)
end

-- Attend la réponse de la demande faite à GetTime() = depuis : le nombre d'entrées sondé toutes les 2 s jusqu'à 3 min.
-- n0 : le nombre d'avant la demande (un scan précédent reste dans le client). ponytail: un scan neuf de même taille
-- exacte que l'ancien n'est lu que par l'événement.
local recu = 0 -- entrées déjà arrivées, pour le bouton
local function attendre(depuis)
  attenteDepuis, recu = depuis, 0
  local n0 = C_AuctionHouse.GetNumReplicateItems and C_AuctionHouse.GetNumReplicateItems() or 0
  local vu, stableDepuis = n0, nil
  local reste = ATTENTE - (GetTime() - depuis)
  for s = SONDE, reste - 1, SONDE do -- des minuteurs posés d'avance : rien ne tourne une fois lu ou l'HV fermé
    C_Timer.After(s, function()
      if attenteDepuis ~= depuis or not enAttente() or not ahOpen then return end
      local n = C_AuctionHouse.GetNumReplicateItems and C_AuctionHouse.GetNumReplicateItems() or 0 -- absent du simulateur
      if n ~= vu then vu, stableDepuis = n, (n ~= n0 and n > 0) and GetTime() or nil; recu = n ~= n0 and n or 0
      elseif stableDepuis and GetTime() - stableDepuis >= STABLE then ns.safe("auction_read", lancerLecture) end
    end)
  end
  C_Timer.After(reste, function()
    if attenteDepuis ~= depuis or reading or (readAt and readAt >= depuis) then return end
    print("Azeroth Commune : pas de réponse du serveur pour l'hôtel des ventes ; rouvre l'HV dans 15 min.")
  end)
end

local function requestScan()
  if scanLeft() > 0 then
    -- Une demande d'avant un /reload, pas encore lue et de moins de 3 min : on continue de l'attendre.
    local d, m = AzerothCommuneDB.scanDemande, AzerothCommuneMarket[house()]
    if not enAttente() and d and time() - d < ATTENTE and not (m and m.time and m.time >= d) then
      attendre(GetTime() - (time() - d))
    end
    return
  end
  lastRequest, AzerothCommuneDB.scanDemande = GetTime(), time()
  C_AuctionHouse.ReplicateItems()
  print("Azeroth Commune : lecture de l'hôtel des ventes demandée, laisse-le ouvert (jusqu'à 3 min).")
  attendre(lastRequest)
end

-- Le scan part quand l'HV est au calme : pendant que ses entrées arrivent (~20 s), le serveur laisse des recherches
-- sans réponse (blocages du mode marchand à 15:46:22 et 15:46:39 le 02/12/2026, scan demandé à 15:46:17, lu à 15:46:40 ;
-- pareil à 12:27 et 10:57). À l'ouverture, on attend donc 3 s sans aucune requête de l'HV (de nous ou d'un autre add-on :
-- les recherches du Négoce d'abord), au plus 60 s, puis on demande le scan. Le bouton, lui, demande tout de suite.
local CALME, CALME_MAX = 3, 60
local derniereRequete -- GetTime() de la dernière requête de l'HV
local guette = false
local function guetterRequetes()
  if guette then return end
  guette = true
  for _, n in ipairs({ "SendSearchQuery", "SendSellSearchQuery", "SearchForItemKeys", "SendBrowseQuery", "QueryOwnedAuctions" }) do
    if C_AuctionHouse[n] then hooksecurefunc(C_AuctionHouse, n, function() derniereRequete = GetTime() end) end
  end
end
local function demanderAuCalme(depuis)
  if not ahOpen then return end
  if not derniereRequete or GetTime() - derniereRequete >= CALME or GetTime() - depuis >= CALME_MAX then
    return ns.safe("auction_request", requestScan)
  end
  C_Timer.After(1, function() demanderAuCalme(depuis) end)
end

-- Un scan complet de l'HV est-il dû ou en route ? Vrai HV ouvert quand le scan est dû (sa demande part dans la seconde qui
-- suit l'ouverture), ou qu'une demande attend sa réponse (moins de 3 min) ou se lit ; faux une fois lu, HV fermé, ou au-delà
-- de 3 min sans réponse. Privé depuis que le Négoce ne retient plus ses recherches (Negoce#80, retour en arrière) : check.lua.
function ns.scanHVEnAttente()
  if not ahOpen then return false end
  return reading or enAttente() or scanLeft() == 0
end

-- Bouton du scan sur l'HV, comme celui d'AuctionDB : l'attente des 15 min dessus, clic = demander le scan quand il est prêt.
-- Bouton du scan sur l'HV, comme celui d'AuctionDB, son état dessus : 1/2 la demande (secondes d'attente du serveur),
-- 2/2 la lecture (en %), puis Recharger pour écrire le scan sur le disque (le décompte des 15 min à côté), Scanner l'HV
-- quand un nouveau scan est permis.
local scanBtn
local function majScanBtn()
  local left = scanLeft()
  local attend = enAttente() -- toute l'attente, jusqu'à 3 min
  local decompte = ("%d:%02d"):format(math.floor(left / 60), left % 60)
  local action
  if reading then scanBtn:SetText(("2/2 Lecture %d %%"):format(readN > 0 and math.floor(readI * 100 / readN) or 0))
  elseif attend and recu > 0 then scanBtn:SetText(("1/2 Arrivée %d"):format(recu))
  elseif attend then scanBtn:SetText(("1/2 Demande… %d s"):format(GetTime() - attenteDepuis))
  elseif left == 0 then scanBtn:SetText("Scanner l'HV"); action = "scan"
  elseif readAt then scanBtn:SetText("Recharger · " .. decompte); action = "reload" -- lu, pas encore écrit
  else scanBtn:SetText("Scan dans " .. decompte) end
  scanBtn.action = action
  scanBtn:SetEnabled(action ~= nil)
end
local function scanButton()
  if scanBtn or not AuctionHouseFrame then return end
  scanBtn = CreateFrame("Button", "AzerothCommuneScanHV", AuctionHouseFrame, "UIPanelButtonTemplate")
  scanBtn:SetSize(160, 22)
  scanBtn:SetPoint("TOPRIGHT", AuctionHouseFrame, "BOTTOMRIGHT", -4, -2) -- à droite des onglets, place libre
  scanBtn:SetScript("OnClick", function(b)
    if b.action == "reload" then return ReloadUI() end
    ns.safe("auction_request", requestScan) majScanBtn()
  end)
  scanBtn:SetScript("OnEnter", function(b)
    GameTooltip:SetOwner(b, "ANCHOR_BOTTOMLEFT")
    GameTooltip:SetText("Scan complet de l'hôtel des ventes")
    GameTooltip:AddLine("Un toutes les 15 min, demandé seul à l'ouverture de l'HV. Les cours d'Azeroth Commune et du Négoce en viennent.", 1, 1, 1, true)
    if b.action == "reload" then GameTooltip:AddLine("Scan lu : recharger l'interface l'écrit sur le disque (le chrono est celui du prochain scan).", 0.4, 1, 0.4, true) end
    GameTooltip:Show()
  end)
  scanBtn:SetScript("OnLeave", GameTooltip_Hide)
  local acc = 1
  scanBtn:SetScript("OnUpdate", function(_, dt) -- chaque seconde, chaque image pendant la lecture
    acc = acc + dt
    if reading or acc >= 1 then acc = 0; majScanBtn() end
  end)
  majScanBtn()
end
ns.scanButton = scanButton

-- Sondes du relevé (#131) : la première ligne de chaque scan (l'index 0) porte ce que lit readReplicate ; la première mesure du
-- dépôt est un nombre. HV ouvert : pas de relevé sans contexte, RelancerSondes les saute.
ns.declarerSonde("scan de l'HV", "C_AuctionHouse.GetReplicateItemInfo(0) rend une quantité (3e retour), un prix d'achat immédiat (10e, un nombre ou rien) et un itemID (17e)",
  function(qte, prix, id) return type(qte) == "number" and (prix == nil or type(prix) == "number") and type(id) == "number" end)
ns.declarerSonde("dépôt de l'HV", "C_AuctionHouse.CalculateCommodityDeposit(objet, 2, 1000) rend un montant en cuivre",
  function(cuivre) return type(cuivre) == "number" end)

-- Le cadre du relevé : ouverture et fermeture de l'HV, réponse du scan. Rien n'est lu sans souscription au cours de l'HV.
ns.ecouter({ "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED", "REPLICATE_ITEM_LIST_UPDATE" }, function(event)
  if event == "AUCTION_HOUSE_SHOW" then
    ahOpen = true
    ns.safe("auction_button", scanButton)
    ns.safe("auction_guet", guetterRequetes)
    local ouvert = GetTime()
    C_Timer.After(1, function() demanderAuCalme(ouvert) end) -- l'HV prêt avant la demande, puis au calme
    C_Timer.After(2, function() ns.safe("auction_deposit", learnDeposit) end)
  elseif event == "AUCTION_HOUSE_CLOSED" then
    ahOpen = false
  elseif event == "REPLICATE_ITEM_LIST_UPDATE" and ahOpen and not reading then
    lancerLecture() -- une lecture par scan : les dizaines de milliers d'événements suivants sont ignorés
  end
end, { AUCTION_HOUSE_SHOW = HV, REPLICATE_ITEM_LIST_UPDATE = HV })

---------------------------------------------------------------------------------------------------
-- Les questions (ADR 0005 de l'atelier, #128). Cours de l'HV : la chaîne des fournisseurs (le scan du socle fait foi, sinon
-- Auctionator, TSM, AuctionDB) est montée une fois par image, chaque ligne lue une fois par image (ns.image : vidé à chaque
-- relevé).
local function hv()
  local img = ns.image()
  if img.lignes == nil then
    local d, lot = ns.lire[HV]()
    local r, lotHV = ns.lireParFournisseurs(HV, d, lot)
    img.lignes, img.objetHV, img.lotHV = {}, r and r.objet, r and lotHV
  end
  return img
end

function lib.Cours(id)
  ns.poser("Cours")
  local img = hv()
  local l = img.lignes[id]
  if l == nil then
    local brute = img.objetHV and img.objetHV(id)
    l = brute and { min = brute.min, qty = brute.qty, tiers = brute.tiers } or false
    img.lignes[id] = l
  end
  return l or nil
end

function lib.EtatHV()
  ns.poser("EtatHV")
  local lot = hv().lotHV
  return { scan = lot and lot.scan and lot.scan.scanned, fournisseur = lot and lot.fournisseur }
end

-- Prix d'achat (langage commun de l'atelier) : ce que coûtent qty objets, au moins cher entre les marchands (ns.prixMarchands :
-- { [itemID] = prix unitaire } du marchand le moins cher, payé en or, hors stock limité) et l'HV : palier par palier au dernier
-- scan, sinon le prix le plus bas d'un fournisseur sans paliers (Auctionator) ; plus que les paliers gardés : le reste au prix
-- du dernier palier (partiel si l'HV n'en a pas assez).
function lib.PrixAchat(id, qty)
  ns.poser("PrixAchat")
  local v, m = ns.prixMarchands()[id], lib.Cours(id)
  local ah, partiel
  if m and not m.tiers and m.min then
    ah, partiel = m.min * qty, m.qty ~= nil and m.qty < qty
  elseif m and m.tiers and #m.tiers > 0 then
    ah, partiel = 0, false
    local reste = qty
    for _, t in ipairs(m.tiers) do
      local pris = math.min(reste, t.qty)
      ah, reste = ah + pris * t.price, reste - pris
      if reste <= 0 then break end
    end
    if reste > 0 then -- plus que les paliers gardés : le reste au prix du dernier palier
      ah, partiel = ah + reste * m.tiers[#m.tiers].price, (m.qty or 0) < qty
    end
  end
  if v and (not ah or v * qty <= ah) then return v * qty, "marchand" end
  if ah then return ah, "HV", partiel end
end

-- Dépôt d'une annonce : taux mesuré à l'HV (AzerothCommuneDB.deposit.rate24, qui est le taux pour 8 h ; 20 % tant qu'il
-- n'est pas mesuré) × facteur de la durée × prix de revente × quantité, au moins le minimum mesuré (1 pc sans). Les facteurs :
-- rapports au dépôt de 8 h mesurés au Journal du Négoce (Negoce/Ledger.lua).
local FACTEUR = { [2] = 0.5, [8] = 1, [24] = 3 }
function lib.Depot(id, qty, duree)
  ns.poser("Depot")
  local f = FACTEUR[duree or 8]
  if not f then return nil end
  local d = AzerothCommuneDB and AzerothCommuneDB.deposit or {}
  local o = ns.objet(id)
  return math.max(d.min or 1, math.floor((o and o.prixRevente or 0) * (d.rate24 or 0.20) * f * (qty or 1)))
end

---------------------------------------------------------------------------------------------------
-- Export (/ac export hv) : en lignes compactes (65 pages en JSON complet avec l'historique, le 18/11/2026), le dernier scan
-- de ton HV, une ligne par objet « id,min,quantité,enchères,prix:qté prix:qté prix:qté » (3 premiers paliers).
local function exportHV()
  local h = ns.maisonHV()
  local m = AzerothCommuneMarket[h]
  if not m then return { hv = h, absent = true } end
  local lines = {}
  for id, it in pairs(m.items or {}) do
    local tiers = {}
    for i = 1, math.min(3, #(it.tiers or {})) do tiers[i] = it.tiers[i].price .. ":" .. it.tiers[i].qty end
    -- %.0f et pas %d : une annonce au prix maximum (~10 milliards de cuivre) dépasse les entiers de %d sur ce client
    lines[#lines + 1] = ("%.0f,%.0f,%.0f,%.0f,%s"):format(id, it.min or 0, it.qty or 0, it.auctions or 0, table.concat(tiers, " "))
  end
  return { hv = h, scanned = m.scanned, auctions = m.auctions, format = "id,min,qty,auctions,tiers", items = table.concat(lines, "\n") }
end

ns.declarerType{ nom = HV, rangement = { base = { "deposit" }, sv = "AzerothCommuneMarket" },
  sondes = { deposit = "dépôt de l'HV", AzerothCommuneMarket = "scan de l'HV" },
  lire = function()
    if next(AzerothCommuneMarket) then return { hv = AzerothCommuneMarket, depot = AzerothCommuneDB.deposit }, AzerothCommuneDB.lots[HV] end
  end,
  questions = { "Cours", "EtatHV", "PrixAchat", "Depot" }, quandChange = { "Cours", "EtatHV" },
  exports = { { cle = "hv", libelle = "Hôtel des ventes", description = "le dernier scan : prix le plus bas, quantité, 3 premiers paliers",
    donnees = exportHV } } }
