-- Azeroth Commune, module Personnage (#131) : mes personnages de bout en bout, leur fiche, leurs sacs, leur banque, leur
-- courrier, leur équipement et leurs métiers : les relevés, le rangement, les sondes, les questions (Personnage, Personnages,
-- MonPersonnage, Inventaire, Metiers pour sa partie fiche) et les exports « perso » et « persos ».
--   AzerothCommuneDB.chars[GUID] : chaque perso, sous son GUID (UnitGUID, LibCommune#19), avec nom (« Prénom Nom »), niveau et
--     faction, écrits à chacune de ses connexions sans souscription (AC.Personnage) ; relevés pour « inventaires » : character
--     (la fiche : name, realm, level, faction), equipped ({ [emplacement] = lien } ; 0 = munitions, 1-19), bags et bank
--     ({ [conteneur] = { size, items = { { id, count, link }, … } } }), mail ({ { sender, subject, money, cod, days_left,
--     items = { { id, link, count }, … } }, … } : la boîte à la dernière ouverture, complétée des achats à l'HV, Achats.lua, et
--     des lettres envoyées, Lettres.lua) ; pour « métiers et compétences » : professions ({ { name, rank, max }, … }). Les
--     recettes connues du perso (recipes) sont au module Recettes. Lus aussi hors du jeu par tools/negoce.py de l'atelier
--     (character.name, bags, bank).
-- Un perso n'est lisible que connecté : chaque perso apparaît après une connexion. La banque et le courrier ne se lisent que
-- fenêtre ouverte : ouvre-les une fois par perso.
local _, ns = ...
local lib = AzerothCommune -- royaume, faction, GUID et nom : relevés et sondés par AzerothCommune.lua
local monGUID, monNom = ns.monGUID, ns.monNom
local INV, METIERS = "inventaires", "métiers et compétences"
local function nonVide(v) return type(v) == "string" and v ~= "" end

---------------------------------------------------------------------------------------------------
-- Personnage (CONTEXT-MAP de l'atelier) : identifié par son GUID (UnitGUID), unique, fourni par le serveur, qui survit à
-- un renommage ; son nom, « Prénom Nom » sur Forever, sert à l'afficher et à lui chuchoter (LibCommune#35).
-- Sur Forever, le 2e retour de UnitName, UnitFullName et GetUnitName(unité, true) est le NOM DE FAMILLE, pas le royaume
-- (/handshake noms en jeu, 20/11/2026).

-- Le nom, le niveau et la faction d'un perso du joueur, gardés dans sa fiche à chaque connexion ; à défaut (fiche d'avant
-- #128), ceux de son dernier relevé de la fiche (inventaires).
function ns.personnage(guid)
  local c = AzerothCommuneDB and AzerothCommuneDB.chars[guid]
  if not (c and c.nom) then return nil end
  local f = c.character or {}
  return { guid = guid, nom = c.nom, niveau = c.niveau or f.level, faction = c.faction or f.faction }
end

-- { guid, nom, niveau, faction } du personnage connecté (guid nil ou le sien), lu dans le jeu, ou d'un personnage du joueur
-- dont la base a la fiche (écrite à chaque connexion de ce personnage) ; nil sinon. Pas une question à types : la fiche est
-- écrite sans souscription.
-- ponytail: pas de GetPlayerInfoByGUID pour un autre joueur (forme de ses retours pas relevée sur Forever) ; à ajouter
-- quand un add-on aura besoin du nom d'un autre joueur par son GUID.
local function perso(guid)
  local moi = monGUID()
  if guid == nil or guid == moi then
    local prenom, nomDeFamille = monNom()
    -- ponytail: UnitLevel est toujours là en jeu ; le garde sert aux check.lua des add-ons qui ne le bouchonnent pas.
    return { guid = moi, nom = (nomDeFamille and nomDeFamille ~= "") and (prenom .. " " .. nomDeFamille) or prenom,
      niveau = UnitLevel and UnitLevel("player") or nil, faction = lib.Faction() }
  end
  return ns.personnage(guid)
end
lib.Personnage = perso

-- Range une liste de GUID : le connecté d'abord, puis par nom (celui de la fiche), puis par GUID.
function ns.trierPersos(guids)
  local moi, chars = monGUID(), AzerothCommuneDB and AzerothCommuneDB.chars or {}
  local function nom(g) return chars[g] and chars[g].nom or "" end
  table.sort(guids, function(a, b)
    if (a == moi) ~= (b == moi) then return a == moi end
    if nom(a) ~= nom(b) then return nom(a) < nom(b) end
    return a < b
  end)
  return guids
end

-- Mes personnages relevés (ceux dont la base a la fiche), le connecté d'abord (toujours là), puis par nom.
function lib.Personnages()
  local guids, moi = {}, monGUID()
  if moi then guids[1] = moi end
  for g in pairs(AzerothCommuneDB and AzerothCommuneDB.chars or {}) do if g ~= moi then guids[#guids + 1] = g end end
  local out = {}
  for _, g in ipairs(ns.trierPersos(guids)) do out[#out + 1] = perso(g) end
  return out
end

-- Le GUID de celui de mes personnages relevés, du même royaume, que désigne le nom saisi ou reçu : « Prénom », « Prénom
-- Nom » ou « Prénom-Royaume », sans égard à la casse (la règle des lettres envoyées, Lettres.lua, rendue publique).
-- ponytail: le prénom seul désigne le premier personnage trouvé qui le porte (deux « Prénom » de noms de famille
-- différents : saisir le nom entier) ; string.lower ignore les majuscules accentuées (« élo » ne trouve pas « Élo »).
function lib.MonPersonnage(saisi)
  if type(saisi) ~= "string" or not AzerothCommuneDB then return nil end
  saisi = lib.Destinataire(saisi):lower():match("^%s*(.-)%s*$")
  local royaume = lib.Royaume()
  for guid, c in pairs(AzerothCommuneDB.chars or {}) do
    local nom = type(c.nom) == "string" and c.nom:lower()
    if nom and guid:match("^Player%-(%d+)%-") == royaume and (saisi == nom or saisi == nom:match("^%S+")) then return guid end
  end
end

---------------------------------------------------------------------------------------------------
-- Conteneurs d'Enum.BagIndex dont le nom passe le filtre (sacs, banque, onglets : ce que ce client a), lus à l'instant :
-- { [nom] = { size, items = { { id, count, link }, … } } }. Seule lecture des sacs : les relevés (sacs : lib.EstSac, banque :
-- ns.estBanque) et Be a Good Pal passent par elle. Sondes : le premier conteneur lu et le premier objet vu (relevé en masse).
ns.declarerSonde("emplacements d'un conteneur", "C_Container.GetContainerNumSlots(sac) rend un nombre d'emplacements",
  function(n) return type(n) == "number" end, function() lib.Conteneurs(lib.EstSac) end)
ns.declarerSonde("objet d'un conteneur", "C_Container.GetContainerItemInfo rend, pour un objet présent, son itemID et son lien",
  function(id, lien) return type(id) == "number" and type(lien) == "string" and lien:match("item:(%d+)") == tostring(id) end,
  function() lib.Conteneurs(lib.EstSac) end)

function lib.Conteneurs(garder)
  local out, vus, sondeTaille, sondeObjet = {}, {}, true, true
  for nom, sac in pairs(Enum.BagIndex or {}) do
    if garder(nom) and not vus[sac] then
      vus[sac] = true
      local taille = C_Container.GetContainerNumSlots(sac)
      if sondeTaille then sondeTaille = false; ns.sonder("emplacements d'un conteneur", taille) end
      if taille and taille > 0 then
        local items = {}
        for slot = 1, taille do
          local it = C_Container.GetContainerItemInfo(sac, slot)
          if it then
            if sondeObjet then sondeObjet = false; ns.sonder("objet d'un conteneur", it.itemID, it.hyperlink) end
            items[#items + 1] = { id = it.itemID, count = it.stackCount, link = it.hyperlink }
          end
        end
        out[nom] = { size = taille, items = items }
      end
    end
  end
  return out
end
function lib.EstSac(n) return n == "Backpack" or n == "Keyring" or n == "ReagentBag" or n:find("^Bag_") ~= nil end
function ns.estBanque(n) return n:find("[Bb]ank") ~= nil end

---------------------------------------------------------------------------------------------------
-- Les relevés. Lisibles à tout moment hors combat : à la connexion, puis toutes les 60 s (scan) ; seulement fenêtre ouverte :
-- lancés par les événements plus bas (fenetre). Chacun sonde la première réponse dont notre code dépend.
local scan, fenetre = {}, {}

-- La fiche : ce qu'en lisent les outils de l'atelier (name), AC.Personnage pour une fiche d'avant #128 (level, faction).
ns.declarerSonde("fiche", "la fiche du perso connecté a un nom (UnitName) et un niveau (UnitLevel, un nombre)",
  function(nom, niveau) return nonVide(nom) and type(niveau) == "number" end, function() scan.character() end)
function scan.character()
  local f = { name = perso().nom, realm = lib.Royaume(), level = UnitLevel("player"), faction = lib.Faction() }
  ns.sonder("fiche", f.name, f.level)
  return f
end

-- L'équipement : Inventaire lit l'objet dans le lien de chaque emplacement. Rien d'équipé : pas vérifiée.
ns.declarerSonde("équipement", "GetInventoryItemLink(\"player\", emplacement) rend, pour un emplacement occupé, un lien d'objet (item:<id>)",
  function(lien) return type(lien) == "string" and lien:find("item:%d+") ~= nil end, function() scan.equipped() end)
function scan.equipped() -- 0 = munitions, 1-19 = équipement
  local t, sondee = {}, false
  for slot = 0, 19 do
    local link = GetInventoryItemLink("player", slot)
    if link then
      if not sondee then sondee = true; ns.sonder("équipement", link) end
      t[slot] = link
    end
  end
  return t
end

function scan.bags() return lib.Conteneurs(lib.EstSac) end -- la seule lecture des sacs, avec les liens

-- Les métiers : Metiers et Maîtrise lisent le nom, le rang et le plafond. Aucun métier : pas vérifiée.
ns.declarerSonde("métiers", "GetProfessionInfo(index de GetProfessions()) rend un nom de métier, un rang et un plafond (3e et 4e retours, des nombres)",
  function(nom, rang, max) return nonVide(nom) and type(rang) == "number" and type(max) == "number" end,
  function() scan.professions() end)
function scan.professions()
  local t = {}
  for i = 1, select("#", GetProfessions()) do
    local index = select(i, GetProfessions())
    if index then
      local name, _, rank, max = GetProfessionInfo(index)
      if #t == 0 then ns.sonder("métiers", name, rank, max) end
      t[#t + 1] = { name = name, rank = rank, max = max }
    end
  end
  return t
end

-- La banque : ses conteneurs se reconnaissent à leur nom dans Enum.BagIndex (ns.estBanque) ; une banque ouverte sans aucun
-- conteneur lu veut dire que ces noms ont changé. Fenêtre ouverte : pas de relevé sans contexte.
ns.declarerSonde("banque", "la banque ouverte a au moins un conteneur lu (Enum.BagIndex : un nom en « Bank » avec des emplacements)",
  function(n) return type(n) == "number" and n > 0 end)
function fenetre.bank()
  local t, n = lib.Conteneurs(ns.estBanque), 0
  for _ in pairs(t) do n = n + 1 end
  ns.sonder("banque", n)
  return t
end

-- Le courrier : Inventaire lit l'objet (dans le lien) et la quantité de chaque pièce jointe ; la première est vérifiée.
-- Boîte ouverte : pas de relevé sans contexte.
ns.declarerSonde("courrier", "une pièce jointe a un lien d'objet (GetInboxItemLink, item:<id>) et une quantité (GetInboxItem, 4e retour, un nombre)",
  function(lien, n) return type(lien) == "string" and lien:find("item:%d+") ~= nil and type(n) == "number" end)
function fenetre.mail()
  local t, sondee = {}, false
  for i = 1, GetInboxNumItems() do
    local _, _, sender, subject, money, cod, daysLeft, hasItem = GetInboxHeaderInfo(i)
    local items = {}
    if hasItem then
      for a = 1, ATTACHMENTS_MAX_RECEIVE or 16 do
        local link = GetInboxItemLink(i, a)
        if link then
          local _, _, _, count = GetInboxItem(i, a)
          if not sondee then sondee = true; ns.sonder("courrier", link, count) end
          items[#items + 1] = { id = tonumber(link:match("item:(%d+)")), link = link, count = count }
        end
      end
    end
    t[i] = { sender = sender, subject = subject, money = money, cod = cod, days_left = daysLeft, items = items }
  end
  return t
end

local function scanAll()
  if InCombatLockdown() then return end
  for name, fn in pairs(scan) do ns.run(name, fn) end
end
ns.scanAll = scanAll -- /ac, les exports
-- Aussi refaits aussitôt qu'une question souscrit pour la première fois à un de leurs types (ns.poser, #128).
table.insert(ns.relevesSansContexte, scanAll)

-- Gain de compétence (SKILL_LINES_CHANGED, #69) : les métiers relus tout de suite, puis signalés (QuandChange), en combat
-- aussi (un bandage, un dépeçage, une récolte y font monter un métier ; une petite liste à relire). Pas avant la connexion ni
-- pendant un chargement, où le jeu rend une liste de métiers vide : rien n'est écrasé, le relevé des 60 s suit.
-- ponytail: un événement par gain, parfois plusieurs (et jusqu'à 30 quand un add-on déplie les en-têtes) : relu à chaque fois.
local connecte, bankOpen = false, false
local function metiersChanges()
  if not connecte or not next({ GetProfessions() }) then return end
  ns.run("professions", scan.professions)
  ns.signalerReleve(METIERS)
end
ns.metiersChanges = metiersChanges

-- Pas de relevé au PLAYER_LOGOUT : à la déconnexion le perso est déjà vidé (sacs vides).
ns.ecouter({ "PLAYER_LOGIN", "BANKFRAME_OPENED", "BANKFRAME_CLOSED", "PLAYERBANKSLOTS_CHANGED", "BAG_UPDATE_DELAYED",
  "MAIL_INBOX_UPDATE", "SKILL_LINES_CHANGED" }, function(event)
  if event == "PLAYER_LOGIN" then
    connecte = true
    ns.char() -- la fiche du perso connecté, reprise tout de suite sous son GUID
    C_Timer.After(5, scanAll)
    C_Timer.NewTicker(60, scanAll)
  elseif event == "SKILL_LINES_CHANGED" then
    metiersChanges()
  elseif event == "BANKFRAME_OPENED" then
    bankOpen = true
    ns.run("bank", fenetre.bank)
  elseif event == "BANKFRAME_CLOSED" then
    bankOpen = false
  elseif event == "PLAYERBANKSLOTS_CHANGED" or (event == "BAG_UPDATE_DELAYED" and bankOpen) then
    if bankOpen then ns.run("bank", fenetre.bank) end
  elseif event == "MAIL_INBOX_UPDATE" then
    ns.run("mail", fenetre.mail)
  end
end)

---------------------------------------------------------------------------------------------------
-- Les questions (ADR 0005 de l'atelier, #128).
local function chars() return AzerothCommuneDB and AzerothCommuneDB.chars or {} end

-- Inventaire (langage commun) : { [itemID] = { sacs, banque, courrier, equipe } }. Les relevés rangent sacs et banque en
-- conteneurs ({ [nom] = { items = { { id, count } } } }), le courrier en lettres ({ { items = { { id, count } } } } : boîte
-- relevée, achats à l'HV et lettres envoyées ajoutés par Achats.lua et Lettres.lua), l'équipement en liens par emplacement.
local function compter(out, lieu, id, n)
  if type(id) ~= "number" then return end
  local o = out[id] or { sacs = 0, banque = 0, courrier = 0, equipe = 0 }
  out[id], o[lieu] = o, o[lieu] + (n or 1)
end
local function conteneurs(out, lieu, t)
  for _, sac in pairs(t or {}) do for _, it in ipairs(sac.items or {}) do compter(out, lieu, it.id, it.count) end end
end

function lib.Inventaire(guid)
  ns.poser("Inventaire")
  local moi = monGUID()
  local estMoi = guid == nil or guid == moi
  local c = chars()[estMoi and moi or guid]
  if not estMoi and not (c and (c.bags or c.bank or c.mail or c.equipped)) then return nil end
  local out = {}
  conteneurs(out, "sacs", estMoi and lib.Conteneurs(lib.EstSac) or c.bags) -- le connecté : ses sacs à l'instant
  if c then
    conteneurs(out, "banque", c.bank)
    for _, lettre in ipairs(c.mail or {}) do
      for _, it in ipairs(lettre.items or {}) do compter(out, "courrier", it.id, it.count) end
    end
    for _, lien in pairs(c.equipped or {}) do compter(out, "equipe", tonumber(tostring(lien):match("item:(%d+)")), 1) end
  end
  return out
end

-- Métiers d'un personnage : la fiche « métiers et compétences » (professions = { { name, rank, max } }), complétée de sa partie
-- recettes (ns.metiersRecettes : la fenêtre de métier ou le relevé sans fenêtre, module Recettes) ; le meilleur des deux pour le
-- rang et le plafond.
function lib.Metiers(guid)
  ns.poser("Metiers")
  local c = chars()[guid or monGUID()]
  if not c then return nil end
  local out = {}
  local function metier(nom, rang, max)
    local m = out[nom] or {}
    out[nom] = m
    if rang and (not m.rang or rang > m.rang) then m.rang = rang end
    if max and (not m.max or max > m.max) then m.max = max end
    return m
  end
  for _, p in ipairs(c.professions or {}) do if p.name then metier(p.name, p.rank, p.max) end end
  local recettes = ns.metiersRecettes(c, out, metier, next(out) ~= nil)
  if not (c.professions or recettes) then return nil end
  return out
end

---------------------------------------------------------------------------------------------------
-- Les types, et les exports de mes personnages (tout ce qui est relevé par perso, recettes connues comprises).
ns.declarerType{ nom = INV, rangement = { persos = { "character", "equipped", "bags", "bank", "mail" } },
  sondes = { character = "fiche", equipped = "équipement", bags = "objet d'un conteneur", bank = "banque", mail = "courrier" },
  lire = function() return ns.parPerso(INV) end, questions = { "Inventaire" },
  exports = {
    { cle = "perso", libelle = "Mon perso", description = "fiche, sacs, banque, courrier, équipement, métiers, recettes connues",
      donnees = function() scanAll() return { [perso().guid] = ns.char() } end },
    { cle = "persos", libelle = "Tous mes persos", description = "la même chose pour chaque perso déjà connecté",
      donnees = function() scanAll() return AzerothCommuneDB.chars end },
  } }
ns.declarerType{ nom = METIERS, rangement = { persos = { "professions" } }, sondes = { professions = "métiers" },
  lire = function() return ns.parPerso(METIERS) end, questions = { "Metiers" }, quandChange = { "Metiers" } }
