-- L'adapter de test du socle (#128, PRD #127 ; ADR 0005 de l'atelier). Jamais dans la TOC ni dans le zip (tests/ est exclu
-- partout : .pkgmeta, tools/package.py de l'atelier) ; dans un sous-dossier de tests/, que le simulateur ne prend pas pour un
-- fichier de tests. Il remplit le socle avec des données en forme des réponses de ses questions, rangées comme ses relevés les
-- rangeraient : les tests d'un add-on appellent les vraies questions sans rien savoir du stockage du socle.
--
-- luajit, dans le check.lua d'un add-on (lancé depuis le dossier des add-ons) :
--   local AC = dofile("AzerothCommune/tests/adaptateur/socle.lua")
-- charge le socle comme le jeu (les fichiers de sa TOC, dans l'ordre, avec son espace de noms privé), sans ses gros fichiers
-- générés (VendorData, RecettesReserve, QuetesReserve, CatalogueObjets ; AC.charger("RecettesReserve") en charge un), et pose
-- les bouchons de l'API WoW qui manquent (ceux que l'add-on a posés avant restent : UnitGUID, UnitName, UnitLevel,
-- UnitFactionGroup font le personnage connecté, AC.moi() ; C_AuctionHouse, SendMail et GetSendMailItem* font taire les sondes
-- « achat HV » et « lettre envoyée »). Le socle part vide, comme après son ADDON_LOADED.
-- Simulateur : tools/sim.sh test <AddOn> l'ajoute au bout de la TOC du socle, dans une racine temporaire (il reçoit alors
-- l'espace de noms privé du socle) ; le global AzerothCommuneTest le porte, et chaque test de l'add-on commence par
-- AzerothCommuneTest.remettre() et finit par AzerothCommuneTest.verifier().
--
-- AC.remplir{ … } : remet le socle en état (AC.remettre), puis le remplit ; chaque champ a la forme de la réponse de sa question :
--   personnages = { [guid] = { nom, niveau, faction } }                          Personnage, Personnages, MonPersonnage
--   inventaires = { [guid] = { [itemID] = { sacs, banque, courrier, equipe } } }  Inventaire (les sacs du connecté vont dans les
--                                                                                 sacs du jeu, lus à l'instant)
--   metiers     = { [guid] = { [métier] = { rang, max, connues } } }             Metiers, QuiSaitFabriquer
--   cours       = { [itemID] = { min, qty, tiers } }, scan = date lisible       Cours, EtatHV, PrixAchat : le scan du socle
--                                                                                 pour ton HV (un objet absent : plus en vente)
--   marchands   = { [itemID] = prix unitaire, en cuivre }                        PrixAchat
--   recettes    = { [clé] = recette }                                            BaseDesRecettes (vues : leurs noms d'objets
--                                                                                 sont demandés au serveur s'ils manquent)
--   quetes      = { [questID] = quête }                                          BaseDesQuetes
--   objets      = { [itemID] = { nom, lien, prixRevente } }                      Objet, TrouverObjet, ChercherObjets, Depot
--   maitres     = { [métier] = { { pnj, nom, carte, x, y, faction, services }, … } }  MaitresDuMetier
--   Un champ absent laisse au socle ce qu'il livre (réserve des recettes, VendorData, catalogue des objets, réserve des quêtes
--   ou QuestieDB, maîtres de Fabrikao) ; marchands, recettes, quetes, objets et maitres donnés le remplacent : rien d'autre.
--   Le dépôt n'est pas mesuré : AC.Depot prend 20 % pour 8 h, 1 pc au moins.
-- AC.remettre() : vérifie les bases (AC.verifier), puis remet le socle en état : vide en luajit, ses SavedVariables d'origine
--   au simulateur ; cache des questions et objets de la session vidés, sacs du jeu rendus.
-- AC.verifier() : la base des recettes et la base des quêtes sont rendues en vraies tables, en lecture seule par contrat ;
--   l'adapter photographie ce qu'elles rendent et lève une erreur si un add-on l'a modifié depuis (puis oublie les photos).
-- AC.signaler(question) : un relevé simulé qui change les réponses de la question (« Metiers », « Cours », « EtatHV ») : le
--   cache des questions vidé, puis les fonctions posées par AzerothCommune.QuandChange rappelées, comme au relevé du socle.
-- AC.moi() : le GUID du personnage connecté. AC.ns : l'espace de noms privé du socle (pour ses propres tests seulement).
-- AC.evenement(nom, …) : luajit, avec le bouchon CreateFrame de l'adapter : un événement du jeu, à chaque cadre du socle.
local _, nsJeu = ...
local JEU = nsJeu ~= nil
local ns, cadres = nsJeu or {}, {}

if not JEU then
  local noop = function() end
  local function defaut(nom, v) if _G[nom] == nil then _G[nom] = v end end
  defaut("CreateFrame", function()
    local f = setmetatable({}, { __index = function() return noop end })
    f.SetScript = function(self, quoi, fn) if quoi == "OnEvent" then self.onEvent = fn end end
    cadres[#cadres + 1] = f
    return f
  end)
  defaut("SlashCmdList", {}); defaut("StaticPopupDialogs", {}); defaut("UISpecialFrames", {})
  defaut("C_Timer", { After = function(_, fn) fn() end, NewTicker = function() return { Cancel = noop } end })
  defaut("date", os.date); defaut("time", os.time); defaut("GetTime", function() return 0 end)
  defaut("GetBuildInfo", function() return "1.16.1", "64000", "Nov 1 2026", 11601 end)
  defaut("UnitGUID", function(u) if u == "player" then return "Player-6942-0000AC01" end end)
  defaut("UnitName", function(u) if u == "player" then return "Belegard", "Marteaudefer" end end)
  defaut("UnitLevel", function() return 60 end)
  defaut("UnitFactionGroup", function() return "Alliance" end)
  defaut("InCombatLockdown", function() return false end)
  defaut("geterrorhandler", function() return function(e) error(e, 0) end end)
  defaut("hooksecurefunc", function(t, nom, fn)
    if type(t) == "string" then t, nom, fn = _G, t, nom end
    local avant = t[nom]
    t[nom] = function(...) local r = { avant(...) }; fn(...); return unpack(r) end
  end)
  defaut("C_Item", {}); defaut("Enum", {}); defaut("C_Container", {})
  -- Le carnet (Carnet.lua) crée ses polices et son style de menu au chargement ; ses éléments, à l'ouverture d'une fenêtre.
  defaut("CreateFontFamily", function() return { SetTextColor = noop } end)
  defaut("CreateFromMixins", function() return {} end)
  C_Item.GetItemInfo, C_Item.RequestLoadItemDataByID = C_Item.GetItemInfo or noop, C_Item.RequestLoadItemDataByID or noop
  C_Item.GetItemIconByID = C_Item.GetItemIconByID or noop
  Enum.BagIndex = Enum.BagIndex or { Backpack = 0 }
  C_Container.GetContainerNumSlots = C_Container.GetContainerNumSlots or function() return 0 end
  C_Container.GetContainerItemInfo = C_Container.GetContainerItemInfo or noop
  -- Les appels que crochètent les achats de l'HV et les lettres envoyées (Achats.lua, Lettres.lua) : sans eux, leurs sondes
  -- prévenaient à chaque chargement.
  defaut("C_AuctionHouse", {})
  for _, nom in ipairs({ "StartCommoditiesPurchase", "ConfirmCommoditiesPurchase", "PlaceBid" }) do
    C_AuctionHouse[nom] = C_AuctionHouse[nom] or noop
  end
  defaut("SendMail", noop); defaut("GetSendMailItem", noop); defaut("GetSendMailItemLink", noop)

  local SAUTES = { VendorData = true, RecettesReserve = true, QuetesReserve = true, CatalogueObjets = true }
  local toc = assert(io.open("AzerothCommune/AzerothCommune.toc"), "adapter du socle : lancer depuis le dossier des add-ons")
  for f in toc:read("*a"):gmatch("([%w_]+)%.lua") do
    if not SAUTES[f] then assert(loadfile("AzerothCommune/" .. f .. ".lua"))("AzerothCommune", ns) end
  end
  toc:close()
end

local lib = AzerothCommune
local AC = { ns = ns }
function AC.moi() return UnitGUID("player") end
function AC.signaler(question)
  ns.signalerReleve(assert(ns.signalDe[question], "AC.signaler : pas de rappel pour cette question : " .. tostring(question)))
end

local function copie(v)
  if type(v) ~= "table" then return v end
  local t = {}
  for k, x in pairs(v) do t[k] = copie(x) end
  return t
end
local function pareil(a, b)
  if type(a) ~= "table" or type(b) ~= "table" then return a == b end
  for k, v in pairs(a) do if not pareil(v, b[k]) then return false end end
  for k in pairs(b) do if a[k] == nil then return false end end
  return true
end

-- Ce que livre le socle et qu'un champ de remplir remplace : rendu par remettre.
local NS = { "recettesReserve", "recettesMaitres", "recettesPNJ", "VENDOR_DB", "catalogueObjets", "quetesQuestieDB" }
local origineNS = {}
local function retenirOrigine() for _, n in ipairs(NS) do origineNS[n] = ns[n] end end
retenirOrigine()
function AC.charger(fichier) -- luajit : un fichier généré du socle, sauté au chargement
  assert(loadfile("AzerothCommune/" .. fichier .. ".lua"))("AzerothCommune", ns)
  retenirOrigine()
end

-- Le socle vide, comme après son ADDON_LOADED, chaque type déjà souscrit (une question n'y lance aucun relevé).
local function etatNeuf()
  local db = { chars = {}, recipes = {}, trainers = {}, vendors = {}, ecarts = {}, errors = {}, lots = {}, souscriptions = {},
    item_scan = false }
  for t in pairs(ns.rangement) do db.souscriptions[t] = time() end
  AzerothCommuneDB, AzerothCommuneItems, AzerothCommuneMarket = db, { items = {}, next_id = 1 }, {}
end
if not JEU then etatNeuf() end

-- Les sacs du jeu du personnage connecté (lus à l'instant par Inventaire) : son sac à dos, un objet par emplacement.
local sacsDuJeu -- { fonctions du jeu remplacées } tant que remplir a posé des sacs
local function poserSacs(items)
  local bi = Enum.BagIndex
  sacsDuJeu = sacsDuJeu or { C_Container.GetContainerNumSlots, C_Container.GetContainerItemInfo, bi.Backpack == nil }
  bi.Backpack = bi.Backpack or 0
  C_Container.GetContainerNumSlots = function(sac) return sac == bi.Backpack and #items or 0 end
  C_Container.GetContainerItemInfo = function(sac, i)
    local o = sac == bi.Backpack and items[i]
    if o then return { itemID = o.id, stackCount = o.count, hyperlink = o.link } end
  end
end
local function rendreSacs()
  if not sacsDuJeu then return end
  C_Container.GetContainerNumSlots, C_Container.GetContainerItemInfo = sacsDuJeu[1], sacsDuJeu[2]
  if sacsDuJeu[3] then Enum.BagIndex.Backpack = nil end
  sacsDuJeu = nil
end

-- Photos des bases rendues : [ligne] = { base, cle, copie } ; [base gardée par le socle] = { base, lignes = { [clé] = ligne } }.
-- Le socle garde les deux bases entières (celle des recettes jusqu'au prochain relevé qui la change) : une ligne ajoutée,
-- remplacée ou retirée se voit aussi.
local photos, hauts = {}, {}
local function photographier(nom, d, entiere)
  if type(d) ~= "table" then return d end
  for k, l in pairs(d) do
    if type(l) == "table" and not photos[l] then photos[l] = { base = nom, cle = k, copie = copie(l) } end
  end
  if entiere and not hauts[d] then
    local lignes = {}
    for k, l in pairs(d) do lignes[k] = l end
    hauts[d] = { base = nom, lignes = lignes }
  end
  return d
end
local baseDesRecettes, baseDesQuetes = lib.BaseDesRecettes, lib.BaseDesQuetes
function lib.BaseDesRecettes() return photographier("base des recettes", baseDesRecettes(), true) end
function lib.BaseDesQuetes() return photographier("base des quêtes", baseDesQuetes(), true) end

function AC.verifier()
  local fautes = {}
  for l, p in pairs(photos) do
    if not pareil(l, p.copie) then fautes[#fautes + 1] = p.base .. ", " .. tostring(p.cle) .. " modifiée" end
  end
  for d, h in pairs(hauts) do
    for k, l in pairs(h.lignes) do if rawget(d, k) ~= l then fautes[#fautes + 1] = h.base .. ", " .. tostring(k) .. " remplacée ou retirée" end end
    for k in pairs(d) do if h.lignes[k] == nil then fautes[#fautes + 1] = h.base .. ", " .. tostring(k) .. " ajoutée" end end
  end
  photos, hauts = {}, {}
  if #fautes > 0 then
    table.sort(fautes)
    error("un add-on a modifié une base rendue par le socle (lecture seule, ADR 0005) : " .. table.concat(fautes, " ; "), 2)
  end
end

local origineSV -- au simulateur : les SavedVariables du socle d'avant le premier remplir
function AC.remettre()
  AC.verifier()
  rendreSacs()
  for _, n in ipairs(NS) do ns[n] = origineNS[n] end
  if not JEU then etatNeuf()
  elseif origineSV then AzerothCommuneDB, AzerothCommuneItems, AzerothCommuneMarket = origineSV[1], origineSV[2], origineSV[3] end
  ns.objetsDeSession = {}
  ns.viderCache()
end

function AC.remplir(d)
  AC.remettre()
  if JEU then
    origineSV = origineSV or { AzerothCommuneDB, AzerothCommuneItems, AzerothCommuneMarket }
    etatNeuf()
  end
  local db, moi = AzerothCommuneDB, AC.moi()
  local function fiche(guid)
    db.chars[guid] = db.chars[guid] or { errors = {}, lots = {} }
    return db.chars[guid]
  end
  local function lien(id)
    local o = d.objets and d.objets[id]
    return ("|cffffffff|Hitem:%d::::::::|h[%s]|h|r"):format(id, o and o.nom or ("objet " .. id))
  end
  for guid, p in pairs(d.personnages or {}) do
    local c = fiche(guid)
    c.nom, c.niveau, c.faction = p.nom, p.niveau, p.faction
  end
  for guid, inv in pairs(d.inventaires or {}) do
    local ids, lieux = {}, { sacs = {}, banque = {}, courrier = {}, equipe = {} }
    for id in pairs(inv) do ids[#ids + 1] = id end
    table.sort(ids)
    for _, id in ipairs(ids) do
      for lieu, liste in pairs(lieux) do
        local n = inv[id][lieu] or 0
        if lieu == "equipe" then for _ = 1, n do liste[#liste + 1] = lien(id) end
        elseif n > 0 then liste[#liste + 1] = { id = id, count = n, link = lien(id) } end
      end
    end
    local c = fiche(guid)
    c.bags = { Backpack = { size = #lieux.sacs, items = lieux.sacs } }
    c.bank = { Bank = { size = #lieux.banque, items = lieux.banque } }
    c.mail = { { sender = "adapter de test", items = lieux.courrier } }
    c.equipped = lieux.equipe
    if guid == moi then poserSacs(lieux.sacs) end
  end
  for guid, metiers in pairs(d.metiers or {}) do
    local c = fiche(guid)
    c.professions, c.recipes = {}, {}
    for nom, m in pairs(metiers) do
      c.professions[#c.professions + 1] = { name = nom, rank = m.rang, max = m.max }
      if m.connues then
        local known = {}
        for k in pairs(m.connues) do known[k] = true end
        c.recipes[nom] = { rank = m.rang, max = m.max, known = known }
      end
    end
  end
  if d.cours then
    local h = assert(ns.maisonHV(), "remplir{ cours } : pas de maison de l'HV (UnitGUID, UnitFactionGroup)")
    AzerothCommuneMarket[h] = { scanned = d.scan or date("%Y-%m-%d %H:%M:%S"), time = time(), items = copie(d.cours) }
  end
  if d.marchands then
    local items = {}
    for id, prix in pairs(d.marchands) do items[#items + 1] = { id = id, price = prix, stack = 1 } end
    db.vendors[0] = { name = "Marchand de l'adapter de test", items = items }
    ns.VENDOR_DB = nil
  end
  if d.recettes then
    db.recipes = copie(d.recettes)
    ns.recettesReserve = nil
  end
  if d.quetes then
    local quetes = copie(d.quetes)
    ns.quetesQuestieDB = function() return quetes, { provenance = "autre add-on", source = "adapter de test" } end
  end
  if d.objets then
    for id, o in pairs(d.objets) do AzerothCommuneItems.items[id] = { name = o.nom, link = o.lien, price = o.prixRevente } end
    ns.catalogueObjets = nil
  end
  if d.maitres then
    local pnjs = setmetatable({}, { __index = origineNS.recettesPNJ })
    ns.recettesMaitres, ns.recettesPNJ = {}, pnjs
    for metier, liste in pairs(d.maitres) do
      ns.recettesMaitres[metier] = {}
      for _, m in ipairs(liste) do
        table.insert(ns.recettesMaitres[metier], m.pnj)
        pnjs[m.pnj] = { m.nom, m.carte, m.x, m.y, m.faction }
        if m.services then
          local t = db.trainers[m.pnj] or { name = m.nom, services = {} }
          db.trainers[m.pnj] = t
          for _, s in ipairs(m.services) do
            t.services[#t.services + 1] = { name = s.nom, skill = metier, skill_rank = s.competence, cost = s.prix,
              item = s.objet, level = s.niveau }
          end
        end
      end
    end
  end
  ns.viderCache()
end

function AC.evenement(nom, ...)
  for _, f in ipairs(cadres) do if type(f.onEvent) == "function" then f.onEvent(f, nom, ...) end end
end

if JEU then AzerothCommuneTest = AC end
return AC
