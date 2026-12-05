-- Azeroth Commune, le noyau de la base (#131 : ce qui n'est à aucun module) : la souscription, les lots, le chargement de la
-- base, la fiche et le relevé d'un champ de perso, /ac et ses exports. Les données relevées du jeu sont écrites dans les
-- SavedVariables (WTF/Account/<COMPTE>/SavedVariables/AzerothCommune.lua, au /reload ou à la déconnexion) ; chaque module
-- range et documente les siennes (Personnage, Recettes, Marchands, HV, Objets, Quêtes), les add-ons les lisent par les
-- questions, jamais ses tables. Chaque lecture tourne sous pcall : une API absente sur ce client devient une ligne dans
-- `errors`. Chaque lot relevé porte sa provenance, le build du client et sa date (ns.lot) : AzerothCommuneDB.lots[type] pour
-- un type du joueur, chars[perso].lots[champ] pour un champ de perso ; au chargement, un lot figé sous un autre build est
-- marqué perime = true, « peut-être périmé » (ns.verifierLots). Les types sans lecteur (réputations, quêtes terminées, prix
-- des vols, add-ons installés, #129 ; monnaies, compétences d'armes, et dans la fiche classe, race, guilde, or, XP et zone,
-- #133) ne sont plus relevés : leurs données d'avant sont effacées au chargement.
--
-- Souscriptions : on ne relève que les types de données auxquels un add-on a souscrit (en posant
-- une question qui en a besoin : ns.poser, AzerothCommune.lua). AzerothCommuneDB.souscriptions[type] = date de la dernière
-- souscription (time()). Elle vaut
-- pour tout le joueur : à la connexion de n'importe quel personnage, le socle relève les types souscrits, même si
-- l'add-on qui a souscrit n'y est pas activé.
-- Un type sans nouvelle souscription depuis 30 jours cesse d'être relevé ; ses données restent jusqu'à ce que le joueur
-- les efface. /ac souscriptions : la liste (aussi sur la page « Azeroth Commune » des options) ; /ac effacer <type> ;
-- /ac souscrire <type|tout> (le joueur souscrit lui-même, pour ses exports).
local _, ns = ...
local lib = AzerothCommune
local DUREE = 30 * 24 * 3600

-- Les types de données et leur rangement : déclarés par leurs modules (ns.declarerType, AzerothCommune.lua).
local RANGEMENT, typeDuChamp = ns.rangement, ns.typeDuChamp

-- Le seul endroit où une souscription est tenue (une question posée, /ac souscrire). Base absente : pas encore chargée, ou
-- hors du jeu.
function ns.souscrire(nom)
  if not AzerothCommuneDB then return end
  AzerothCommuneDB.souscriptions = AzerothCommuneDB.souscriptions or {}
  AzerothCommuneDB.souscriptions[nom] = time()
end

function ns.souscrit(nom) -- une souscription en cours : ce type est à relever
  local quand = AzerothCommuneDB and AzerothCommuneDB.souscriptions and AzerothCommuneDB.souscriptions[nom]
  return quand ~= nil and time() - quand < DUREE
end
function ns.champSouscrit(champ) return ns.souscrit(typeDuChamp[champ]) end

---------------------------------------------------------------------------------------------------
local function plein(v) return v ~= nil and (type(v) ~= "table" or next(v) ~= nil) end
local function aDesDonnees(r)
  for _, c in pairs(AzerothCommuneDB.chars) do
    for _, f in ipairs(r.persos or {}) do if plein(c[f]) then return true end end
  end
  for _, f in ipairs(r.base or {}) do if plein(AzerothCommuneDB[f]) then return true end end
  if r.sv == "AzerothCommuneItems" then return plein(AzerothCommuneItems.items) end
  return r.sv ~= nil and plein(_G[r.sv])
end

---------------------------------------------------------------------------------------------------
-- Lots (GameData#5). Au chargement : des données sans lot reçoivent une provenance plausible (relevé direct : la base
-- ne sauvegarde que ce qu'elle relève en jeu), build inconnu ; puis tout lot figé sous un autre build que celui
-- du client est marqué perime (peut-être périmé). Rien n'est effacé ; un nouveau relevé entier du lot lève la marque.
function ns.verifierLots()
  local build = tonumber((select(2, GetBuildInfo())))
  for nom, r in pairs(RANGEMENT) do
    if not r.persos and not AzerothCommuneDB.lots[nom] and aDesDonnees(r) then AzerothCommuneDB.lots[nom] = { provenance = "relevé direct" } end
  end
  for _, l in pairs(AzerothCommuneDB.lots) do if l.build ~= build then l.perime = true end end
  for _, c in pairs(AzerothCommuneDB.chars) do ns.verifierFiche(c) end
end
-- Les lots d'une fiche de perso, vérifiés de même.
function ns.verifierFiche(c)
  local build = tonumber((select(2, GetBuildInfo())))
  c.lots = c.lots or {}
  for f in pairs(typeDuChamp) do
    if c[f] ~= nil and not c.lots[f] then c.lots[f] = { provenance = "relevé direct", date = c.scanned and c.scanned[f] } end
  end
  c.scanned = nil -- la date du relevé est dans le lot
  for _, l in pairs(c.lots) do if l.build ~= build then l.perime = true end end
end

---------------------------------------------------------------------------------------------------
-- Accesseurs privés, lus par les questions, ns.lire[type] : les données et leur lot. Par perso : persos[perso] = le
-- champ s'il est seul, sinon { champ = … }, et lots.persos[perso] = le lot le moins frais de ses champs (un peut-être
-- périmé d'abord, sinon le plus ancien) ; « recettes connues » a le sien (Recettes.lua).
local function moinsFrais(a, b)
  if not a or not b then return a or b end
  if not a.perime ~= not b.perime then return a.perime and a or b end
  return (a.date or "") <= (b.date or "") and a or b
end
function ns.parPerso(nom)
  local champs, persos, lots = RANGEMENT[nom].persos, {}, {}
  for k, c in pairs(AzerothCommuneDB.chars) do
    for _, f in ipairs(champs) do
      if c[f] ~= nil then
        if #champs == 1 then persos[k] = c[f] else persos[k] = persos[k] or {}; persos[k][f] = c[f] end
        lots[k] = moinsFrais(lots[k], c.lots and c.lots[f])
      end
    end
  end
  return { persos = persos }, { persos = lots }
end


---------------------------------------------------------------------------------------------------
-- La base : lots, fiche et relevé d'un champ de perso, chargement, /ac.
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
local f = CreateFrame("Frame")
for _, e in ipairs({ "ADDON_LOADED", "PLAYER_LOGIN" }) do
  pcall(f.RegisterEvent, f, e) -- un événement absent de ce client ne doit pas bloquer les autres
end


function ns.releverSansContexte()
  if not connecte then return end
  for _, fn in ipairs(ns.relevesSansContexte) do pcall(fn) end
end

f:SetScript("OnEvent", function(_, event, a1)
  if event == "ADDON_LOADED" then
    if a1 ~= "AzerothCommune" then return end
    AzerothCommuneDB = AzerothCommuneDB or {}
    for _, k in ipairs({ "chars", "recipes", "trainers", "vendors", "ecarts", "errors", "lots" }) do AzerothCommuneDB[k] = AzerothCommuneDB[k] or {} end
    AzerothCommuneMarket = AzerothCommuneMarket or {}
    if AzerothCommuneDB.item_scan == nil then AzerothCommuneDB.item_scan = true end
    AzerothCommuneItems = AzerothCommuneItems or {}
    -- Les types retirés (#129), sans lecteur : leurs données d'avant effacées (sinon gardées pour rien, sans /ac effacer).
    AzerothCommuneDB.taxi, AzerothCommuneDB.addons, AzerothCommuneDB.addons_scanned = nil, nil, nil
    AzerothCommuneDB.errors.taxi = nil -- la dernière erreur du relevé des prix des vols (safe("taxi"))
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
    ns.itemsReady()
    ns.verifierLots()
  elseif event == "PLAYER_LOGIN" then
    connecte = true
  end
end)

-- Les exports du socle (/ac export <clé>, ou la liste de Diagnostic) : chacun photographie une partie de la base en grilles
-- (AzerothCommune.Exporter), sans /reload ; déclarés par chaque type (ns.declarerType), rendus par AzerothCommune.Exports()
-- avant ceux des add-ons regroupés.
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
-- /ac souscriptions | effacer <type> | souscrire <type|tout> (plus haut) ; /ac retour : signaler un problème (Retour.lua). Le socle n'appelle aucun add-on.
SLASH_AZEROTHCOMMUNE1 = "/ac"
SlashCmdList.AZEROTHCOMMUNE = function(msg)
  local cmd, rest = (msg or ""):match("^%s*(%S*)%s*(.-)$")
  if cmd:lower() == "export" then return ns.exportCommand(rest:lower()) end
  if cmd:lower() == "retour" then return ns.ouvrirRetour() end
  if ns.souscriptionsCommand(cmd:lower(), rest) then return end
  msg = (msg or ""):lower()
  if msg == "objets" then
    ns.setItemScan(not AzerothCommuneDB.item_scan)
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
    chars, total, math.min(AzerothCommuneItems.next_id - 1, ns.borneObjets()), ns.borneObjets(), named, unknown, AzerothCommuneDB.item_scan and "en marche" or "en pause"))
  local function compter(t) local n = 0 for _ in pairs(t or {}) do n = n + 1 end return n end
  local m = AzerothCommuneMarket[ns.maisonHV()]
  print(("  Recettes : %d. Maîtres : %d. Marchands : %d. Hôtel des ventes : %s."):format(compter(AzerothCommuneDB.recipes),
    compter(AzerothCommuneDB.trainers), compter(AzerothCommuneDB.vendors),
    m and (compter(m.items) .. " objets, scan du " .. m.scanned) or "pas encore scanné (ouvre l'HV)"))
  for name, err in pairs(char().errors) do print("  erreur", name, err) end
  for name, err in pairs(AzerothCommuneDB.errors) do print("  erreur", name, err) end
  print("  /reload pour écrire la base sur le disque. /ac souscriptions : ce qui est relevé. /ac export <clé> : photographier un export (sans clé : la liste). /ac retour : signaler un problème.")
end

---------------------------------------------------------------------------------------------------
function ns.effacer(nom)
  local r = RANGEMENT[nom]
  for _, c in pairs(AzerothCommuneDB.chars) do
    for _, f in ipairs(r.persos or {}) do
      c[f] = nil
      if c.lots then c.lots[f] = nil end
      if c.errors then c.errors[f] = nil end
    end
  end
  for _, f in ipairs(r.base or {}) do AzerothCommuneDB[f] = type(AzerothCommuneDB[f]) == "table" and {} or nil end
  if r.sv then _G[r.sv] = {} end
  AzerothCommuneDB.lots[nom] = nil
  ns.viderCache()
  if nom == "objets" then ns.itemsReady() end -- le balayage repart de 1 (s'il est souscrit)
end

local function noms()
  local t = {}
  for nom in pairs(RANGEMENT) do t[#t + 1] = nom end
  table.sort(t)
  return t
end

-- Les souscriptions et l'état des données relevées, une ligne par type : ce que dit /ac souscriptions et ce que montre la
-- page « Azeroth Commune » des options (Regroupement.lua).
function ns.lignesSouscriptions()
  local t = {}
  for _, nom in ipairs(noms()) do
    local quand = AzerothCommuneDB and AzerothCommuneDB.souscriptions and AzerothCommuneDB.souscriptions[nom]
    local etat = not quand and "aucune souscription"
      or ns.souscrit(nom) and ("souscrit le " .. date("%Y-%m-%d", quand) .. ", relevé")
      or ("plus de souscription depuis 30 jours (dernière le " .. date("%Y-%m-%d", quand) .. "), plus relevé")
    t[#t + 1] = ("%s : %s%s"):format(nom, etat, AzerothCommuneDB and aDesDonnees(RANGEMENT[nom]) and " (données gardées)" or "")
  end
  return t
end

-- /ac souscriptions | effacer <type> | souscrire <type|tout> ; rend true si la commande est la sienne.
function ns.souscriptionsCommand(cmd, rest)
  if cmd == "souscriptions" then
    print("Azeroth Commune : souscriptions des add-ons aux types de données (relevés sur chaque personnage à sa connexion) :")
    for _, l in ipairs(ns.lignesSouscriptions()) do print("  " .. l) end
    print("  /ac effacer <type> : effacer ses données. /ac souscrire <type||tout> : y souscrire toi-même.")
    return true
  end
  if cmd ~= "effacer" and cmd ~= "souscrire" then return false end
  local nom = rest:lower()
  for n in pairs(RANGEMENT) do if n:lower() == nom then nom = n end end -- « cours de l'HV » : la clé a des majuscules
  if cmd == "souscrire" and nom == "tout" then
    for _, n in ipairs(noms()) do ns.souscrire(n) end
    print("Azeroth Commune : souscrit à tous les types ; relevés dès maintenant (objets : à la prochaine connexion).")
    return true
  end
  if not RANGEMENT[nom] then
    print(("Azeroth Commune : type « %s » inconnu. Types : %s."):format(nom, table.concat(noms(), ", ")))
    return true
  end
  if cmd == "effacer" then
    ns.effacer(nom)
    print(("Azeroth Commune : données « %s » effacées%s. /reload pour l'écrire sur le disque."):format(nom,
      ns.souscrit(nom) and " (le type a encore une souscription : il sera relevé à nouveau)" or ""))
  else
    ns.souscrire(nom)
    print(("Azeroth Commune : « %s » souscrit ; relevé sur chaque personnage à sa connexion, pendant 30 jours."):format(nom))
  end
  return true
end

-- L'export du diagnostic, après ceux des types (/ac export erreurs).
ns.exportErreurs = { cle = "erreurs", libelle = "Diagnostic", description = "erreurs de scan et derniers événements vus",
  donnees = function() return { base = AzerothCommuneDB.errors, perso = ns.char().errors, events = AzerothCommuneDB.events } end }
