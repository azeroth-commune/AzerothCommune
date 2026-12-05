-- Azeroth Commune, les questions (ADR 0005 de l'atelier, #128) : ce que les add-ons demandent aux données relevées, en mots
-- du langage commun, sans rien savoir du rangement du socle. Leur liste et la forme de chaque réponse sont dans l'en-tête
-- d'AzerothCommune.lua ; ici, celles qui n'ont pas d'autre place (Personnage, Personnages et MonPersonnage sont dans
-- AzerothCommune.lua, Objet, TrouverObjet et ChercherObjets dans Interface.lua, MaitresDuMetier dans Commerce.lua, Cours, EtatHV,
-- PrixAchat et Depot dans HV.lua).
-- Chaque question commence par ns.poser(son nom) : la souscription implicite à ses types (AzerothCommune.lua). Les lignes de
-- l'HV et les prix des marchands sont gardés le temps d'une image (ns.image), vidés à chaque relevé.
-- Chargé après Souscriptions.lua : les accesseurs privés de la base (ns.lire) sont là.
local _, ns = ...
local lib = AzerothCommune

local function chars() return AzerothCommuneDB and AzerothCommuneDB.chars or {} end

---------------------------------------------------------------------------------------------------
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
  local moi = ns.monGUID()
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

---------------------------------------------------------------------------------------------------
-- Métiers d'un personnage : la fiche « métiers et compétences » (professions = { { name, rank, max } }) et la fenêtre de
-- métier ou le relevé sans fenêtre (« recettes connues » : recipes = { [métier] = { rank, max, known } }), fusionnées.
function lib.Metiers(guid)
  ns.poser("Metiers")
  local c = chars()[guid or ns.monGUID()]
  if not (c and (c.professions or c.recipes)) then return nil end
  local out = {}
  local function metier(nom, rang, max)
    local m = out[nom] or {}
    out[nom] = m
    if rang and (not m.rang or rang > m.rang) then m.rang = rang end
    if max and (not m.max or max > m.max) then m.max = max end
    return m
  end
  for _, p in ipairs(c.professions or {}) do if p.name then metier(p.name, p.rank, p.max) end end
  local aFiche = next(out) ~= nil
  for nom, r in pairs(c.recipes or {}) do
    -- Un métier abandonné garde ses recettes relevées (jamais élaguées) : la fiche, quand elle existe, dit les métiers qu'il a.
    local m = (not aFiche or out[nom]) and metier(nom, r.rank, r.max)
    if m and type(r.known) == "table" then
      m.connues = {}
      for k in pairs(r.known) do m.connues[k] = true end -- la difficulté (lue en fenêtre) n'est plus rendue
    end
  end
  return out
end

-- Mes personnages qui connaissent la recette (clé de la base des recettes), le connecté d'abord, puis par nom.
function lib.QuiSaitFabriquer(cle)
  ns.poser("QuiSaitFabriquer")
  local out = {}
  for guid, c in pairs(chars()) do
    for _, m in pairs(c.recipes or {}) do
      if type(m.known) == "table" and m.known[cle] ~= nil then out[#out + 1] = guid break end
    end
  end
  return ns.trierPersos(out)
end

---------------------------------------------------------------------------------------------------
-- Prix des marchands (PrixAchat, HV.lua) : { [itemID] = prix unitaire } du marchand le moins cher, payé en or, hors stock
-- limité (vu en jeu, ou d'après cMaNGOS pour la base générée, #82), gardé le temps d'une image (la liste des marchands est
-- refaite à chaque lecture).
function ns.prixMarchands()
  local img = ns.image()
  if img.marchands then return img.marchands end
  local best = {}
  for _, v in pairs((ns.lire.marchands()) or {}) do
    for _, it in ipairs(v.items or {}) do
      if it.id and it.price and it.price > 0 and not it.limited and not it.cost_items then
        local unit = it.price / math.max(1, it.stack or 1)
        if not best[it.id] or unit < best[it.id] then best[it.id] = unit end
      end
    end
  end
  img.marchands = best
  return best
end

---------------------------------------------------------------------------------------------------
-- Les deux bases rendues entières (vraies tables, lecture seule par contrat). La base des recettes est gardée par le socle
-- jusqu'au prochain relevé qui la change (Commerce.lua) ; poser la question souscrit aussi aux maîtres de métier, dont vient
-- prix_maitre. Les noms des objets des recettes vues (le produit, les composants), quand rien ne les connaît, sont demandés au
-- serveur, une fois par recette et par session, parcourus une fois par base : la demande que Composants et Handshake faisaient
-- chacun.
local nomsDemandes, parcourue = {}, nil -- [clé] = true ; la base déjà parcourue
function lib.BaseDesRecettes()
  ns.poser("BaseDesRecettes")
  local d = (ns.lire["base des recettes"]())
  if d ~= parcourue then
    parcourue = d
    for k, r in pairs(d or {}) do
      if not r.provenance and not nomsDemandes[k] then -- une recette vue (la réserve est marquée par sa provenance)
        nomsDemandes[k] = true
        if r.output then ns.demanderNom(r.output) end
        for _, rg in ipairs(r.reagents or {}) do if rg.id then ns.demanderNom(rg.id) end end
      end
    end
  end
  return d and next(d) and d or nil
end

function lib.BaseDesQuetes()
  ns.poser("BaseDesQuetes")
  local d = (ns.lire["base des quêtes"]())
  return d and next(d) and d or nil
end

---------------------------------------------------------------------------------------------------
-- Rappels : fn(question) après chaque relevé qui change les réponses de la question (le signal du type relevé,
-- ns.signalerReleve). ponytail: seuls ces deux relevés signalent ; un autre type signalera quand une question en aura besoin.
local SIGNAL = ns.signalDe -- rempli par les déclarations de types (quandChange) ; l'adapter de test : AC.signaler(question)
function lib.QuandChange(question, fn)
  local t = SIGNAL[question]
  if not t then return nil, "pas de rappel pour cette question" end
  ns.poser(question) -- sans souscription, rien ne serait relevé, donc jamais rappelé
  ns.rappels[t] = ns.rappels[t] or {}
  table.insert(ns.rappels[t], function() fn(question) end)
  return true
end
