-- Azeroth Commune, module Objets (#131) : les objets du jeu de bout en bout, leur relevé (le balayage de tous les objets que
-- le client connaît, puis leurs détails demandés au serveur), le catalogue extrait du client, les objets arrivés du serveur
-- pendant la session, la sonde, les questions (Objet, NomObjet, TrouverObjet, ChercherObjets).
--   AzerothCommuneItems.items[itemID] : { class, subclass, slot, icon, puis name, link, quality, ilvl, min_level, stack,
--                                       price (revente au marchand), bind ; unknown : inconnu du serveur } ; next_id : où
--                                       reprend le balayage. Lu aussi par tools/negoce.py de l'atelier (class, subclass,
--                                       min_level, price, stack, name).
local _, ns = ...
local lib = AzerothCommune

---------------------------------------------------------------------------------------------------
-- Objets du jeu, en deux passes et en tâche de fond :
--   1. catalogue local : chaque ID que le client connaît (GetItemInfoInstant), avec catégorie,
--      emplacement et icône (GetItemInfoInstant). Aucune question au serveur, 2000 IDs par tick.
--   2. détails : nom, qualité, niveau, niveau requis, prix de vente, pile, lien. Il faut les demander
--      au serveur : 5 questions par demi-seconde (le rythme de ForeverDungeonJournal sur ce client),
--      jamais en combat, ni pendant 5 s autour d'un écran de chargement ou d'une fenêtre de quête,
--      de PNJ ou de marchand, pour que leurs propres objets passent d'abord.
-- La progression est sauvée : le scan reprend où il en était à la session suivante.
-- Borne (#56) : le plus grand ID du catalogue des objets extrait du client (CatalogueObjets.lua) et une marge, posée à la
-- connexion (itemsReady, au chargement de la base) ; sans catalogue (repo cloné tel quel), 300 000.
-- ponytail: marge fixe de 5 000 IDs pour les objets ajoutés depuis l'extraction ; régénérer le catalogue la fait suivre.
local MAX_ITEM_ID, LOCAL_PER_TICK, ASK_PER_TICK, TICK = 300000, 2000, 5, 0.5
local todo, pos, quietUntil, sondeObjets = {}, 1, 0, false

local function record(id)
  local it = AzerothCommuneItems.items[id]
  if not it then return true end -- effacé entre-temps (/ac effacer objets)
  local name, link, quality, ilvl, minLevel, _, _, stack, _, _, price, _, _, bind = C_Item.GetItemInfo(id)
  if not name then return false end
  if not sondeObjets then sondeObjets = true; ns.sonder("nom d'objet", name) end -- le premier objet détaillé de la session
  it.name, it.link, it.quality, it.ilvl, it.min_level, it.stack, it.price, it.bind = name, link, quality, ilvl, minLevel, stack, price, bind
  ns.noterLot("objets")
  return true
end

local function quiet()
  if InCombatLockdown() then return true end
  for _, f in ipairs({ QuestFrame, GossipFrame, MerchantFrame }) do
    if f and f:IsShown() then quietUntil = GetTime() + 5 end
  end
  return GetTime() < quietUntil
end

local function itemTick()
  local items = AzerothCommuneItems.items
  local first = AzerothCommuneItems.next_id
  local last = math.min(first + LOCAL_PER_TICK - 1, MAX_ITEM_ID)
  for id = first, last do
    if not items[id] then
      -- Sur Forever, DoesItemExistByID ne répond vrai que pour une poignée d'objets (89 sur 54 000 IDs le
      -- 18/11/2026) : GetItemInfoInstant, local et sans serveur, ne renvoie rien pour un ID qui n'existe pas.
      local _, _, _, slot, icon, class, subclass = C_Item.GetItemInfoInstant(id)
      if class then
        items[id] = { class = class, subclass = subclass, slot = slot ~= "" and slot or nil, icon = icon }
        todo[#todo + 1] = id
      end
    end
  end
  AzerothCommuneItems.next_id = last + 1
  if quiet() then return end
  local asked = 0
  while pos <= #todo and asked < ASK_PER_TICK do
    local id = todo[pos]
    pos = pos + 1
    if not record(id) then C_Item.RequestLoadItemDataByID(id); asked = asked + 1 end
  end
end
ns.itemTick = itemTick

local function itemLoaded(id, success)
  local it = AzerothCommuneItems.items[id]
  if not it or it.name then return end
  if success then record(id) else it.unknown = true end -- le serveur ne le connaît pas : on ne redemandera pas
end
ns.itemLoaded = itemLoaded

local function itemsReady() -- à la connexion : reprendre les objets encore sans détails
  AzerothCommuneItems.items = AzerothCommuneItems.items or {}
  AzerothCommuneItems.next_id = AzerothCommuneItems.next_id or 1
  MAX_ITEM_ID = 300000
  if ns.catalogueObjets and next(ns.catalogueObjets) then -- un catalogue vide ne raccourcit pas le balayage
    MAX_ITEM_ID = 0
    for id in pairs(ns.catalogueObjets) do if id > MAX_ITEM_ID then MAX_ITEM_ID = id end end
    MAX_ITEM_ID = MAX_ITEM_ID + 5000
  end
  for id, it in pairs(AzerothCommuneItems.items) do
    if not it.name and not it.unknown then todo[#todo + 1] = id end
  end
  table.sort(todo)
end
ns.itemsReady = itemsReady

local itemTicker
local function setItemScan(on)
  AzerothCommuneDB.item_scan = on
  if itemTicker then itemTicker:Cancel(); itemTicker = nil end
  if on and ns.souscrit("objets") then
    itemTicker = C_Timer.NewTicker(TICK, function()
      local ok, err = pcall(itemTick)
      if not ok then
        itemTicker:Cancel(); itemTicker = nil
        AzerothCommuneDB.errors.item_scan = ns.now() .. " " .. tostring(err)
        print("Azeroth Commune : scan des objets arrêté, " .. tostring(err))
      end
    end)
  end
end
ns.setItemScan = setItemScan -- /ac objets
function ns.borneObjets() return MAX_ITEM_ID end -- /ac

-- Le scan des objets, relevé sans contexte (ns.relevesSansContexte) : refait aussitôt qu'une question souscrit pour la première
-- fois aux objets (ns.poser, #128).
table.insert(ns.relevesSansContexte, function() setItemScan(AzerothCommuneDB.item_scan) end)

ns.ecouter({ "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "ITEM_DATA_LOAD_RESULT" }, function(event, a1, a2)
  if event == "PLAYER_LOGIN" then
    setItemScan(AzerothCommuneDB.item_scan)
  elseif event == "PLAYER_ENTERING_WORLD" then
    quietUntil = GetTime() + 5
  elseif event == "ITEM_DATA_LOAD_RESULT" then
    itemLoaded(a1, a2)
  end
end)

---------------------------------------------------------------------------------------------------
-- Objets (#52) : les objets relevés en jeu, puis le catalogue des objets (CatalogueObjets.lua, généré par
-- tools/build_item_catalog.py de l'atelier depuis la table ItemSparse du client, hors du repo tant que la licence n'est pas
-- choisie : absent d'un repo cloné tel quel) pour les autres, chaque ligne marquée « extrait du client ». Un objet relevé
-- l'emporte dès qu'il a son nom, ou que le serveur ne le connaît pas (unknown) ; vu par le balayage mais pas encore demandé
-- au serveur, il prend la ligne du catalogue. Lot : celui du relevé dès qu'un objet relevé a son nom, sinon celui du
-- catalogue (extrait du client, peut-être périmé sous un autre build). Sans catalogue : les objets relevés, comme avant.
-- ponytail: fusion gardée 5 s (les add-ons lisent « objets » objet par objet) ; un objet relevé entre-temps attend la
-- suivante, le catalogue a déjà son nom.
local fusion = {}
local function lireObjets()
  local vus, cat = AzerothCommuneItems.items, ns.catalogueObjets
  if not cat then return vus, AzerothCommuneDB.lots.objets end
  if fusion.vus ~= vus or fusion.cat ~= cat or GetTime() - fusion.quand >= 5 then
    local d, releve = {}, false
    for id, it in pairs(cat) do d[id] = it end
    for id, it in pairs(vus or {}) do
      if it.name or it.unknown or not cat[id] then d[id], releve = it, releve or it.name ~= nil end
    end
    fusion = { vus = vus, cat = cat, quand = GetTime(), d = d, releve = releve }
  end
  if fusion.releve then return fusion.d, AzerothCommuneDB.lots.objets end
  local lot = {}
  for k, v in pairs(ns.catalogueObjetsLot or {}) do lot[k] = v end
  -- ponytail: GetBuildInfo est toujours là en jeu ; le garde sert aux check.lua des add-ons qui ne le bouchonnent pas.
  lot.provenance, lot.perime = "extrait du client", GetBuildInfo and lot.build ~= ns.build() or nil
  return fusion.d, lot
end

---------------------------------------------------------------------------------------------------
-- Noms d'objets, et les questions (ADR 0005 de l'atelier, #128).
local demandes = {} -- [id] = true : déjà demandé au serveur cette session
local cadreObjets -- écoute ITEM_DATA_LOAD_RESULT, créé à la première demande
-- Les objets arrivés du serveur cette session, à la demande d'AC.Objet : { [id] = { name, link, price } } (dans ns : l'adapter
-- de test la vide entre deux tests).
ns.objetsDeSession = {}

-- Sonde : un objet en cache rend son nom. Vérifiée quand le client rend quelque chose de l'objet, ou quand le serveur
-- vient de l'envoyer (charge) ; un objet pas encore en cache n'est pas vérifié. Sans relevé sans contexte : il faut un objet.
ns.declarerSonde("nom d'objet", "C_Item.GetItemInfo(id) rend le nom d'un objet en cache, non vide",
  function(nom) return type(nom) == "string" and nom ~= "" end)
local function infoObjet(id, charge)
  local name, link, _, _, _, _, _, _, _, _, price = C_Item.GetItemInfo(id)
  if name ~= nil or link ~= nil or charge then ns.sonder("nom d'objet", name) end
  return name, link, price
end

-- Nom et lien d'un objet ; pas encore connu du client : demandé au serveur (une fois par session), retenu dans les objets
-- de la session quand il arrive (avec son prix de revente).
local function retenir(id)
  local name, link, price = infoObjet(id)
  if name then
    ns.objetsDeSession[id] = { name = name, link = link, price = price }
    return
  end
  if not demandes[id] and C_Item.RequestLoadItemDataByID then
    demandes[id] = true
    if not cadreObjets then
      cadreObjets = CreateFrame("Frame")
      cadreObjets:SetScript("OnEvent", function(_, _, iid, reussi)
        if iid and demandes[iid] then
          if reussi then infoObjet(iid, true) end
          retenir(iid)
        end
      end)
      pcall(cadreObjets.RegisterEvent, cadreObjets, "ITEM_DATA_LOAD_RESULT")
    end
    C_Item.RequestLoadItemDataByID(id)
  end
end

-- La question (#128) : { nom, lien, prixRevente }, chaque champ de l'objet relevé, à défaut du catalogue extrait du client (un
-- nom seulement), à défaut de ce que le serveur a envoyé cette session, à défaut du cache du jeu ; nil sans nom. Un objet sans
-- lien est demandé au serveur (une fois par session) et retenu pour la session. ns.objet : la même, sans souscrire.
local function objet(id)
  local vu = AzerothCommuneItems and AzerothCommuneItems.items and AzerothCommuneItems.items[id]
  local cat = ns.catalogueObjets and ns.catalogueObjets[id]
  local o = { nom = vu and vu.name or cat and cat.name, lien = vu and vu.link, prixRevente = vu and vu.price }
  if not (o.nom and o.lien and o.prixRevente) then
    local m = ns.objetsDeSession[id] or {}
    local nom, lien, prix = infoObjet(id)
    o.nom, o.lien, o.prixRevente = o.nom or m.name or nom, o.lien or m.link or lien, o.prixRevente or m.price or prix
  end
  if not o.lien then retenir(id) end
  return o.nom and o or nil
end
ns.objet = objet
-- Demande au serveur le nom d'un objet que rien ne nomme (relevé, catalogue, session, cache du jeu), retenu pour la session :
-- les objets des recettes vues (BaseDesRecettes, Recettes.lua). Pas le lien : le catalogue nomme presque tout.
function ns.demanderNom(id)
  local vu = AzerothCommuneItems and AzerothCommuneItems.items and AzerothCommuneItems.items[id]
  if vu and vu.name or ns.catalogueObjets and ns.catalogueObjets[id] or ns.objetsDeSession[id] or infoObjet(id) then return end
  retenir(id)
end
function lib.Objet(id)
  ns.poser("Objet")
  return objet(id)
end

-- Le lien d'un objet, à défaut son nom, à défaut « objet <id> » : d'après AC.Objet.
function lib.NomObjet(id)
  local o = lib.Objet(id)
  return o and (o.lien or o.nom) or ("objet " .. id)
end

-- Un objet d'après un lien, un ID, ou son nom exact (sans casse) parmi les objets (relevés, puis le catalogue), puis ceux
-- arrivés du serveur pendant la session (ns.objetsDeSession), à défaut le nom d'une recette de la base des recettes (on rend
-- alors son produit ; un enchantement n'en a pas : on cherche plus loin).
function lib.TrouverObjet(text)
  local id = tonumber(text:match("item:(%d+)")) or tonumber(text)
  if id then return id end
  ns.poser("TrouverObjet")
  local wanted = text:lower()
  for iid, it in pairs(ns.lire.objets() or {}) do
    if it.name and it.name:lower() == wanted then return iid end
  end
  for iid, it in pairs(ns.objetsDeSession) do
    if it.name and it.name:lower() == wanted then return iid end
  end
  for _, r in pairs(ns.lire["base des recettes"]() or {}) do
    if r.output and r.name and r.name:lower() == wanted then return r.output end
  end
end

-- Recherche d'objets (#49) : la seule des add-ons. Parmi les objets (type « objets » : les objets vus, et avec le catalogue
-- des objets extrait du client, #52, n'importe quel objet du jeu) et les objets fabriqués de la base des recettes, même
-- jamais vus (trouvés alors par le nom de leur recette). Sans catalogue, le jeu ne donnant aucune liste de ses objets, un
-- objet jamais vu et non fabricable ne se trouve que par son lien (TrouverObjet). Une question : elle souscrit elle-même aux
-- objets et à la base des recettes.
-- Index en mémoire (ns.indexObjets = { liste, fait }), refait au plus toutes les 5 s (les objets relevés grossissent pendant
-- le balayage), et après chaque relevé qui vide le cache des questions (ns.viderCache).
-- ponytail: un objet relevé ou effacé (/ac effacer) dans ces 5 s attend l'index suivant ; si ça se voit, refaire
-- l'index sur un signal (« objets » et « base des recettes » ne signalent pas encore : ns.signalerReleve)
local function indexObjets()
  local maintenant = GetTime()
  local ix = ns.indexObjets
  if ix and maintenant - ix.fait < 5 then return ix.liste end
  local craft, objets, index = {}, ns.lire.objets() or {}, {}
  ns.indexObjets = { liste = index, fait = maintenant }
  for _, r in pairs(ns.lire["base des recettes"]() or {}) do
    if r.output then craft[r.output] = r.name or craft[r.output] or true end
  end
  for id, it in pairs(objets) do
    if it.name then index[#index + 1] = { id = id, name = it.name, low = it.name:lower(), fabricable = craft[id] ~= nil } end
  end
  for id, nom in pairs(craft) do
    if type(nom) == "string" and not (objets[id] and objets[id].name) then
      index[#index + 1] = { id = id, name = nom, low = nom:lower(), fabricable = true }
    end
  end
  return index
end

-- Les objets dont le nom contient texte (sans casse, au moins 2 caractères), au plus max (8 par défaut) :
-- { { id, name, fabricable }, … }, fabricables d'abord, puis ceux qui commencent par le texte, puis les noms courts, puis l'ID.
-- ponytail: :lower() ne connaît pas les accents (« É » reste « É ») ; taper en minuscules marche
function lib.ChercherObjets(texte, max)
  ns.poser("ChercherObjets")
  local q = (texte or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
  if #q < 2 then return {} end
  local hits = {}
  for _, e in ipairs(indexObjets()) do
    local at = e.low:find(q, 1, true)
    if at then hits[#hits + 1] = { e = e, s = (e.fabricable and 0 or 2) + (at == 1 and 0 or 1) } end
  end
  table.sort(hits, function(a, b)
    if a.s ~= b.s then return a.s < b.s end
    if #a.e.name ~= #b.e.name then return #a.e.name < #b.e.name end
    return a.e.id < b.e.id
  end)
  local out = {}
  for i = 1, math.min(max or 8, #hits) do
    local e = hits[i].e
    out[i] = { id = e.id, name = e.name, fabricable = e.fabricable }
  end
  return out
end

ns.declarerType{ nom = "objets", rangement = { sv = "AzerothCommuneItems" }, sondes = { AzerothCommuneItems = "nom d'objet" },
  lire = lireObjets, questions = { "Depot", "Objet", "TrouverObjet", "ChercherObjets" } }
