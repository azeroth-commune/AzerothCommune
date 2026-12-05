-- Azeroth Commune, la base (l'ex-GameData) : les données relevées du jeu, scannées en jouant, écrites dans les
-- SavedVariables (WTF/Account/<COMPTE>/SavedVariables/AzerothCommune.lua, au /reload ou à la déconnexion). Privée : les
-- add-ons la lisent par les questions du socle, jamais ses tables. Chaque module range et documente les siennes (#131) :
--   AzerothCommuneDB.chars[GUID]      : chaque perso (Personnage.lua ; ses recettes connues : Commerce.lua).
--   AzerothCommuneDB.recipes / trainers / vendors / ecarts : voir Commerce.lua ; AzerothCommuneMarket, deposit : HV.lua.
--   AzerothCommuneItems.items[itemID] : tous les objets du jeu (plus bas).
-- Ici, le commun : la fiche et le relevé d'un champ de perso (ns.char, ns.run), les lots, le chargement de la base (et la
-- purge des relevés retirés), le scan des objets, /ac et ses exports.
-- Les types sans lecteur (réputations, quêtes terminées, prix des vols, add-ons installés, #129 ; monnaies, compétences
-- d'armes, et dans la fiche classe, race, guilde, or, XP et zone, #133) ne sont plus relevés : leurs données d'avant sont
-- effacées au chargement.
-- Chaque lecture tourne sous pcall : une API absente sur ce client devient une ligne dans `errors`.
-- Seuls les types de données auxquels un add-on a souscrit sont relevés (Souscriptions.lua, /ac souscriptions).
-- Chaque lot relevé porte sa provenance, le build du client et sa date (ns.lot) : AzerothCommuneDB.lots[type] pour un type du
-- joueur, chars[perso].lots[champ] pour un champ de perso. Au chargement, un lot figé sous un autre build est marqué
-- perime = true, « peut-être périmé » (Souscriptions.lua, ns.verifierLots).

local _, ns = ...
local lib = AzerothCommune

local now = ns.now

-- Le lot d'un relevé fait maintenant, par le socle en jeu (ns.build : le build du client, sondé, AzerothCommune.lua).
local function lot()
  return { provenance = "relevé direct", build = ns.build(), version = (GetBuildInfo()), date = now() }
end
-- Note un relevé dans le lot nom de lots (AzerothCommuneDB.lots par défaut). entier : le relevé remplace tout le lot ; sinon il
-- n'en remplace qu'une partie (un marchand, un objet…) et un lot figé sous un autre build reste peut-être périmé, avec sa
-- date d'alors (quand il a été figé).
local function noterLot(nom, entier, lots)
  lots = lots or AzerothCommuneDB.lots
  local l = lots[nom]
  if l and l.perime and not entier then return end
  if l and not l.perime then l.date = now() return end -- ponytail: un lot de la base est toujours un relevé direct
  lots[nom] = lot()
end
ns.lot, ns.noterLot = lot, noterLot

-- La fiche du perso connecté, sous son GUID, avec son nom, son niveau et sa faction à jour (un renommage change le nom, pas
-- le GUID), écrits sans souscription : AzerothCommune.Personnage les lit pour un autre perso du joueur (#128).
local function char()
  local p = lib.Personnage()
  local c = AzerothCommuneDB.chars[p.guid] or { errors = {}, lots = {} }
  AzerothCommuneDB.chars[p.guid], c.nom, c.niveau, c.faction = c, p.nom, p.niveau, p.faction
  return c
end

-- fn(c) rend le champ relevé, et en 2e retour false s'il n'a rien relevé, "partiel" s'il n'en a relevé qu'une partie.
local function run(name, fn)
  if not ns.champSouscrit(name) then return end -- aucune souscription à son type (Souscriptions.lua)
  local c = char()
  local ok, result, releve = pcall(fn, c)
  if ok then
    c[name], c.errors[name] = result, nil
    if releve ~= false then noterLot(name, releve ~= "partiel", c.lots) end
  else c.errors[name] = tostring(result) end
end

ns.now, ns.char, ns.run = now, char, run

local connecte = false -- après PLAYER_LOGIN : les relevés sans contexte partent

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
-- connexion (itemsReady : la TOC charge le catalogue après Base.lua) ; sans catalogue (repo cloné tel quel), 300 000.
-- ponytail: marge fixe de 5 000 IDs pour les objets ajoutés depuis l'extraction ; régénérer le catalogue la fait suivre.
local MAX_ITEM_ID, LOCAL_PER_TICK, ASK_PER_TICK, TICK = 300000, 2000, 5, 0.5
local todo, pos, quietUntil = {}, 1, 0

local function record(id)
  local it = AzerothCommuneItems.items[id]
  if not it then return true end -- effacé entre-temps (/ac effacer objets)
  local name, link, quality, ilvl, minLevel, _, _, stack, _, _, price, _, _, bind = C_Item.GetItemInfo(id)
  if not name then return false end
  it.name, it.link, it.quality, it.ilvl, it.min_level, it.stack, it.price, it.bind = name, link, quality, ilvl, minLevel, stack, price, bind
  noterLot("objets")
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

---------------------------------------------------------------------------------------------------
local f = CreateFrame("Frame")
for _, e in ipairs({ "ADDON_LOADED", "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "ITEM_DATA_LOAD_RESULT" }) do
  pcall(f.RegisterEvent, f, e) -- un événement absent de ce client ne doit pas bloquer les autres
end

local itemTicker
local function setItemScan(on)
  AzerothCommuneDB.item_scan = on
  if itemTicker then itemTicker:Cancel(); itemTicker = nil end
  if on and ns.souscrit("objets") then
    itemTicker = C_Timer.NewTicker(TICK, function()
      local ok, err = pcall(itemTick)
      if not ok then
        itemTicker:Cancel(); itemTicker = nil
        AzerothCommuneDB.errors.item_scan = now() .. " " .. tostring(err)
        print("Azeroth Commune : scan des objets arrêté, " .. tostring(err))
      end
    end)
  end
end

-- Les relevés sans contexte (ns.relevesSansContexte, AzerothCommune.lua : chaque module y ajoute les siens ; ici le scan des
-- objets), refaits aussitôt qu'une question souscrit pour la première fois à un de leurs types (ns.poser, #128). Avant la
-- connexion : rien, celui de la connexion suit. Chacun ne relève que les types souscrits.
table.insert(ns.relevesSansContexte, function() setItemScan(AzerothCommuneDB.item_scan) end)
function ns.releverSansContexte()
  if not connecte then return end
  for _, fn in ipairs(ns.relevesSansContexte) do pcall(fn) end
end

f:SetScript("OnEvent", function(_, event, a1, a2)
  if event == "ADDON_LOADED" then
    if a1 ~= "AzerothCommune" then return end
    AzerothCommuneDB = AzerothCommuneDB or {}
    for _, k in ipairs({ "chars", "recipes", "trainers", "vendors", "ecarts", "errors", "lots" }) do AzerothCommuneDB[k] = AzerothCommuneDB[k] or {} end
    AzerothCommuneMarket = AzerothCommuneMarket or {}
    if AzerothCommuneDB.item_scan == nil then AzerothCommuneDB.item_scan = true end
    AzerothCommuneItems = AzerothCommuneItems or {}
    -- Les types retirés (#129), sans lecteur : leurs données d'avant effacées (sinon gardées pour rien, sans /ac effacer).
    AzerothCommuneDB.taxi, AzerothCommuneDB.addons, AzerothCommuneDB.addons_scanned = nil, nil, nil
    AzerothCommuneDB.errors.taxi = nil -- la dernière erreur du relevé des prix des vols (safe("taxi"), Commerce.lua)
    for _, t in ipairs({ "réputations", "quêtes terminées", "prix des vols", "add-ons installés" }) do
      AzerothCommuneDB.lots[t] = nil
      if AzerothCommuneDB.souscriptions then AzerothCommuneDB.souscriptions[t] = nil end
    end
    -- Et ceux retirés par #133, sans lecteur : monnaies, compétences d'armes, et dans la fiche classe, race, guilde, or, XP, zone.
    for _, c in pairs(AzerothCommuneDB.chars) do
      for _, champ in ipairs({ "reputations", "quests_done", "currencies", "skills" }) do
        c[champ] = nil
        if c.lots then c.lots[champ] = nil end
        if c.errors then c.errors[champ] = nil end
      end
      local f = c.character
      if type(f) == "table" then f.class, f.race, f.guild, f.money, f.xp, f.xp_max, f.zone = nil, nil, nil, nil, nil, nil, nil end
    end
    itemsReady()
    ns.verifierLots()
  elseif event == "PLAYER_LOGIN" then
    connecte = true
    setItemScan(AzerothCommuneDB.item_scan)
  elseif event == "PLAYER_ENTERING_WORLD" then
    quietUntil = GetTime() + 5
  elseif event == "ITEM_DATA_LOAD_RESULT" then
    itemLoaded(a1, a2)
  end
end)

-- Les exports du socle (/ac export <clé>, ou la liste de Diagnostic) : chacun photographie une partie de la base en
-- grilles (AzerothCommune.Exporter), sans /reload. Rendus par AzerothCommune.Exports() avant ceux des add-ons regroupés ;
-- ceux d'un type déclaré viennent de sa déclaration (ns.declarerType).
for _, e in ipairs({
  { cle = "recettes", libelle = "Recettes", description = "toutes les recettes vues, avec produit et composants",
    donnees = function() return AzerothCommuneDB.recipes end },
  { cle = "marchands", libelle = "Marchands", description = "ce que chaque marchand visité vend, et à quel prix",
    donnees = function() return AzerothCommuneDB.vendors end },
  { cle = "maitres", libelle = "Maîtres", description = "ce que chaque maître enseigne, prix et niveau requis",
    donnees = function() return AzerothCommuneDB.trainers end },
}) do table.insert(ns.exportsSocle, e) end

-- /ac export <clé> : l'export déclaré sous cette clé, par le socle ou n'importe quel add-on regroupé
-- (AzerothCommune.Exports) ; sans clé (ou une clé inconnue), la liste des clés. L'image est nommée « ac-<clé> ». La
-- liste à cliquer est dans Diagnostic, l'add-on de debug de l'atelier.
function ns.exportCommand(what)
  local e, cles = nil, {}
  for _, x in ipairs(lib.Exports()) do
    cles[#cles + 1] = x.cle
    if x.cle == what then e = e or x end
  end
  if not e then
    table.sort(cles)
    return print("Azeroth Commune : /ac export " .. table.concat(cles, " | "))
  end
  print("Azeroth Commune : préparation de l'export « " .. what .. " »…")
  local ok, err = pcall(function() lib.Exporter(e.donnees(), "ac-" .. what) end)
  if not ok then
    AzerothCommuneDB.errors.export = ns.now() .. " " .. what .. " : " .. tostring(err)
    print("|cffe64d4dAzeroth Commune : l'export « " .. what .. " » a planté :|r " .. tostring(err))
  end
end

-- /ac : le résumé de la base ; /ac objets : scan des objets en marche ou en pause ; /ac export <clé> ;
-- /ac souscriptions | effacer <type> | souscrire <type|tout> (Souscriptions.lua) ; /ac retour : signaler un problème (Retour.lua). Le socle n'appelle aucun add-on.
SLASH_AZEROTHCOMMUNE1 = "/ac"
SlashCmdList.AZEROTHCOMMUNE = function(msg)
  local cmd, rest = (msg or ""):match("^%s*(%S*)%s*(.-)$")
  if cmd:lower() == "export" then return ns.exportCommand(rest:lower()) end
  if cmd:lower() == "retour" then return ns.ouvrirRetour() end
  if ns.souscriptionsCommand(cmd:lower(), rest) then return end
  msg = (msg or ""):lower()
  if msg == "objets" then
    setItemScan(not AzerothCommuneDB.item_scan)
    return print("Azeroth Commune : scan des objets " .. (AzerothCommuneDB.item_scan and "en marche." or "en pause."))
  end
  ns.scanAll()
  local chars, total, named, unknown = 0, 0, 0, 0
  for _ in pairs(AzerothCommuneDB.chars) do chars = chars + 1 end
  for _, it in pairs(AzerothCommuneItems.items) do
    total = total + 1
    if it.name then named = named + 1 elseif it.unknown then unknown = unknown + 1 end
  end
  print(("Azeroth Commune : %d perso(s). Objets : %d connus du client (IDs lus jusqu'à %d sur %d), %d avec détails, %d inconnus du serveur. Scan %s (/ac objets)."):format(
    chars, total, math.min(AzerothCommuneItems.next_id - 1, MAX_ITEM_ID), MAX_ITEM_ID, named, unknown, AzerothCommuneDB.item_scan and "en marche" or "en pause"))
  print("  " .. ns.commerceStatus())
  for name, err in pairs(char().errors) do print("  erreur", name, err) end
  for name, err in pairs(AzerothCommuneDB.errors) do print("  erreur", name, err) end
  print("  /reload pour écrire la base sur le disque. /ac souscriptions : ce qui est relevé. /ac export <clé> : photographier un export (sans clé : la liste). /ac retour : signaler un problème.")
end
