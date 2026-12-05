-- Azeroth Commune, module Recettes (#131) : les recettes de bout en bout, les recettes connues de mes persos, la base des
-- recettes (vues en jeu, puis la réserve livrée avec le socle), les maîtres de métier et les écarts entre un relevé et la
-- réserve : relevés, rangement, sondes, questions (Metiers pour sa partie recettes, QuiSaitFabriquer, BaseDesRecettes,
-- MaitresDuMetier, Ecarts) et exports « recettes » et « maitres ».
--   AzerothCommuneDB.recipes[clé]  : chaque recette vue dans une fenêtre de métier, avec ce qu'elle produit et ses
--                              composants. Clé = ID du sort de la recette quand le jeu le donne, sinon « Métier:Nom ».
--   chars[perso].recipes      : par métier, rang, maximum et recettes connues (clé -> difficulté,
--                              ou true quand relevée sans fenêtre).
--   AzerothCommuneDB.trade_seen[métier] : la dernière fenêtre de ce métier vue, et combien de recettes le jeu y a données.
--   AzerothCommuneDB.trainers[npc]  : ce que chaque maître enseigne, à quel prix, quel rang et quel niveau requis.
--   AzerothCommuneDB.ecarts[clé]    : les écarts entre un maître ou un marchand vu et la réserve des recettes (#84).
-- Rien ne se lit sans la fenêtre ouverte (sauf les recettes connues, relevées aussi à la connexion parmi celles déjà
-- vues) : ouvre tes métiers, parle aux maîtres.
local _, ns = ...
local lib = AzerothCommune
local CONNUES, BASE, MAITRES = "recettes connues", "base des recettes", "maîtres de métier"
local function nonVide(v) return type(v) == "string" and v ~= "" end
local cadreRecettes, reprise -- le cadre des événements (plus bas) ; le relevé sans fenêtre en pause pendant un combat

-- Relevé des recettes connues, dans la fenêtre de métier ouverte (API moderne C_TradeSkillUI de Forever) : toutes
-- les recettes du métier, apprises ou non, avec produit et composants. La base sauvegarde ce qu'il rend (plus bas). Rend
-- { metier, rang, max, connues = { [clé] = difficulté }, recettes = { [clé] = … }, total, illisibles, premiereErreur }, ou
-- nil, raison (et le métier pour « liste vide »).
local DIFFICULTE = { [0] = "optimal", [1] = "medium", [2] = "easy", [3] = "trivial" } -- Enum.TradeskillRelativeDifficulty

-- Sonde : la fiche de la première recette lisible (relevé en masse) a un nom, un produit (sauf un enchantement) et des
-- composants. Fenêtre de métier ouverte : pas de relevé sans contexte, RelancerSondes la saute.
-- ponytail: une liste vide n'est pas rouge : c'est l'état passager juste après l'ouverture (TRADE_SKILL_LIST_UPDATE
-- suit) ; une liste toujours vide ne se verrait qu'à « pas encore vue ». La sonder si ce cas arrive.
ns.declarerSonde("recettes", "la fiche d'une recette (GetRecipeInfo, GetRecipeSchematic) porte un nom, un produit (sauf un enchantement) et ses composants",
  function(nom, produit, composants, enchant)
    return nonVide(nom) and (type(produit) == "number" or enchant == true) and type(composants) == "number" and composants > 0
  end)

function ns.releverRecettes()
  local T = C_TradeSkillUI
  local p = T and T.GetBaseProfessionInfo and T.GetBaseProfessionInfo()
  local metier = p and p.professionName
  if not metier or metier == "" then return nil, "pas de métier ouvert" end
  -- Pièges vus dans Mastercraft : une fenêtre liée (le métier d'un autre joueur) ou d'un PNJ n'est pas à nous ; et
  -- juste après l'ouverture, la liste peut encore être celle du métier précédent.
  if (T.IsTradeSkillLinked and T.IsTradeSkillLinked()) or (T.IsTradeSkillGuild and T.IsTradeSkillGuild())
    or (T.IsNPCCrafting and T.IsNPCCrafting()) then return nil, "métier d'un autre" end
  -- GetAllRecipeIDs (non documentée, utilisée par DataStore sur ce client) ignore filtres et en-têtes repliés.
  local liste = T.GetAllRecipeIDs and T.GetAllRecipeIDs() or T.GetFilteredRecipeIDs()
  if liste and liste[1] and T.GetProfessionInfoByRecipeID then
    local owner = T.GetProfessionInfoByRecipeID(liste[1])
    if owner and owner.professionName ~= metier and owner.parentProfessionName ~= metier then return nil, "liste pas à jour" end
  end
  if not liste or #liste == 0 then return nil, "liste vide", metier end -- TRADE_SKILL_LIST_UPDATE suivra
  local r = { metier = metier, rang = p.skillLevel, max = p.maxSkillLevel, connues = {}, recettes = {}, total = #liste, illisibles = 0 }
  local sondee = false
  for _, id in ipairs(liste) do
    -- une recette qui fait planter l'API ne doit pas faire perdre tout le métier
    local ok, err = pcall(function()
      local info = T.GetRecipeInfo(id)
      if not info or info.isDummyRecipe then return end
      local s = T.GetRecipeSchematic(id, false)
      local composants = {}
      for _, slot in ipairs(s and s.reagentSlotSchematics or {}) do
        local rg = slot.reagents and slot.reagents[1]
        local base = not Enum.CraftingReagentType or slot.reagentType == nil or slot.reagentType == Enum.CraftingReagentType.Basic
        if rg and base and slot.required ~= false then -- composants de base seulement (pas les optionnels)
          composants[#composants + 1] = { id = rg.itemID, currency = rg.currencyID, qty = slot.quantityRequired }
        end
      end
      if not sondee then
        sondee = true
        ns.sonder("recettes", info.name, s and s.outputItemID, #composants, info.isEnchantingRecipe)
      end
      r.recettes[id] = {
        profession = metier, name = info.name, output = s and s.outputItemID, reagents = composants,
        made_min = s and s.quantityMin, made_max = s and s.quantityMax ~= s.quantityMin and s.quantityMax or nil,
        enchant = info.isEnchantingRecipe or nil, icon = info.icon,
      }
      if info.learned then r.connues[id] = DIFFICULTE[info.relativeDifficulty] or info.relativeDifficulty or true end
    end)
    if not ok then r.illisibles, r.premiereErreur = r.illisibles + 1, r.premiereErreur or (id .. " : " .. tostring(err)) end
  end
  return r
end

-- Range un relevé de la fenêtre (r) dans metiers = { [métier] = { rank, max, known } } : sa liste prime ; une recette
-- connue qu'elle ne liste pas du tout (trouvée sans fenêtre) reste. Rend l'entrée du métier.
function ns.rangerRecettes(metiers, r)
  for id, v in pairs(metiers[r.metier] and metiers[r.metier].known or {}) do
    if type(id) == "number" and not r.recettes[id] then r.connues[id] = v end -- clé « Métier:Nom » : ancien relevé, pas reprise
  end
  metiers[r.metier] = { rank = r.rang, max = r.max, known = r.connues }
  return metiers[r.metier]
end

---------------------------------------------------------------------------------------------------
-- Relevé des recettes connues sans la fenêtre : sur Forever, IsPlayerSpell(ID du sort de la recette) dit vrai pour une
-- recette connue (idée vue dans Mastercraft, dont le code n'est pas repris). Pour chaque métier du personnage, interroge
-- les recettes candidates (recettes = { [ID] = { profession, … } } : la base passe les recettes vues et la réserve,
-- plus bas). PAR_IMAGE par image, jamais en combat (reprise à la fin du combat). Fusionne dans
-- metiers = { [métier] = { rank, max, known } } : ajoute les connues qui manquent (true), ne retire rien, garde la
-- difficulté lue en fenêtre. fini() une fois tout interrogé.
local PAR_IMAGE = 60

function ns.releverRecettesSansFenetre(metiers, recettes, fini)
  if not (IsPlayerSpell and GetProfessions) then return nil, "API absente" end
  local miens = {}
  for _, index in pairs({ GetProfessions() }) do -- des index, avec des trous
    local nom, _, rang, max = GetProfessionInfo(index)
    if nom then miens[nom] = { rang, max } end
  end
  local file, vu = {}, {}
  local function candidate(id, metier)
    if type(id) == "number" and miens[metier] and not vu[id] then vu[id], file[#file + 1] = true, { id, metier } end
  end
  -- ponytail: un métier se reconnaît à son nom ; une recette sous un nom d'une autre langue que le client ne sert pas.
  for id, rec in pairs(recettes or {}) do candidate(id, type(rec) == "table" and rec.profession) end
  local i = 0
  local function image()
    if InCombatLockdown() then
      reprise = image -- ponytail: un seul relevé en pause à la fois (il n'y en a qu'un par session)
      pcall(cadreRecettes.RegisterEvent, cadreRecettes, "PLAYER_REGEN_ENABLED") -- la fin du combat le reprend
      return
    end
    for _ = 1, PAR_IMAGE do
      i = i + 1
      local c = file[i]
      if not c then if fini then fini() end return end
      local ok, connue = pcall(IsPlayerSpell, c[1]) -- un ID que ce client ignore n'arrête pas le relevé
      if ok and connue then
        local m = metiers[c[2]] or { known = {} }
        metiers[c[2]], m.rank, m.max = m, miens[c[2]][1], miens[c[2]][2]
        m.known[c[1]] = m.known[c[1]] or true
      end
    end
    C_Timer.After(0, image)
  end
  image()
  return true
end


local itemIDOf = ns.itemIDOf

-- L'ID du sort d'une recette se lit dans son lien (« |Henchant:2662| » ou « |Hspell:…| ») ;
-- sans lien, le métier et le nom servent de clé.
local function recipeKey(link, prof, name)
  return tonumber(link and (link:match("enchant:(%d+)") or link:match("spell:(%d+)"))) or (prof .. ":" .. name)
end
ns.recipeKey = recipeKey

local safe = ns.safe


---------------------------------------------------------------------------------------------------
-- Recettes. Sur Forever les métiers passent par l'API moderne C_TradeSkillUI (GetTradeSkillLine n'existe pas). Le
-- relevé de la fenêtre ouverte est dans AzerothCommune.lua (ns.releverRecettes) ; la base sauvegarde ce qu'il rend.
-- Une fenêtre ne relève qu'un métier : le lot des recettes d'un perso n'est relevé entier (plus peut-être périmé) que
-- quand chacun de ses métiers a été relevé sous ce build (build noté par métier). Rend le 2e retour attendu par ns.run.
local function releveRecettes(c)
  for _, m in pairs(c.recipes) do if m.build ~= ns.build() then return "partiel" end end
  return true
end

local function saveProfession(c, prof, rank, max, known)
  c.recipes = c.recipes or {}
  c.recipes[prof] = { rank = rank, max = max, known = known, scanned = ns.now(), build = ns.build() }
  return releveRecettes(c)
end

-- Rend false si rien n'a été relevé, sinon le 2e retour de ns.run. Sans fiche c (base des recettes souscrite seule) : les
-- recettes vues seulement.
local function scanTradeSkill(c)
  local r, why, prof = ns.releverRecettes()
  if why == "liste pas à jour" then ns.retryTrade() return false end
  AzerothCommuneDB.trade_seen = AzerothCommuneDB.trade_seen or {}
  if r or why == "liste vide" then
    AzerothCommuneDB.trade_seen[r and r.metier or prof] = ns.now() .. " : " .. (r and r.total or "aucune") .. " recette(s) données par le jeu"
  end
  if not r then return false end -- pas notre métier, ou données pas prêtes : TRADE_SKILL_LIST_UPDATE suivra
  for id, rec in pairs(r.recettes) do AzerothCommuneDB.recipes[id] = rec end
  ns.baseChangee()
  AzerothCommuneDB.errors["recipes:" .. r.metier] = r.premiereErreur and (r.illisibles .. " recette(s) illisible(s), ex. " .. r.premiereErreur) or nil
  if not c then return false end
  c.recipes = c.recipes or {}
  local m = ns.rangerRecettes(c.recipes, r) -- la liste de la fenêtre prime, sans perdre une connue relevée sans elle
  m.scanned, m.build = ns.now(), ns.build()
  return releveRecettes(c)
end

-- La partie recettes de la question Metiers (Personnage.lua) : la fenêtre de métier ou le relevé sans fenêtre (recipes = {
-- [métier] = { rank, max, known } }) complète out par metier(nom, rang, max) ; quand la fiche existe (aFiche), seulement ses
-- métiers : un métier abandonné garde ses recettes relevées (jamais élaguées). Rend les recettes du perso (nil : jamais relevées).
function ns.metiersRecettes(c, out, metier, aFiche)
  for nom, r in pairs(c.recipes or {}) do
    local m = (not aFiche or out[nom]) and metier(nom, r.rank, r.max)
    if m and type(r.known) == "table" then
      m.connues = {}
      for k in pairs(r.known) do m.connues[k] = true end -- la difficulté (lue en fenêtre) n'est plus rendue
    end
  end
  return c.recipes
end

-- L'accesseur privé des recettes connues : les recettes vues et, par perso, ses métiers et recettes connues.
ns.declarerType{ nom = CONNUES, rangement = { persos = { "recipes" }, base = { "recipes", "trade_seen" } },
  sondes = { recipes = "recettes", trade_seen = "recettes" }, questions = { "Metiers", "QuiSaitFabriquer" },
  lire = function()
    local persos, lots = {}, {}
    for k, c in pairs(AzerothCommuneDB.chars) do persos[k], lots[k] = c.recipes, c.recipes and c.lots and c.lots.recipes end
    return { recettes = AzerothCommuneDB.recipes, persos = persos }, { persos = lots }
  end }

-- La réserve : RecettesReserve.lua, généré par tools/build_recipe_data_client.py de l'atelier depuis les
-- tables du client Forever et ses correctifs en cache (#54), hors du repo tant que la licence n'est pas choisie : absent
-- d'un repo cloné tel quel. Mise en forme une fois dans la forme des recettes vues, chaque ligne marquée « extrait du
-- client », avec les seuils jaune et gris du client (vert = (jaune + gris) / 2) et, depuis #64, la source de la recette
-- (« d'emblée », « maître », « patron vendu », « retirée », « inconnue »), la provenance de cette source (« extrait du
-- client », « source externe » : Fabrikao, ou « relevé direct » : un maître de l'atelier, #83), la compétence pour l'apprendre (level), le prix du
-- patron (cuivre, nil sans), le temps de recharge (secondes, 0 sans) et, depuis #67, la condition d'accès (« spécialisation : … »,
-- « réputation : … », « plus enseignée », nil sans) et, depuis Maitrise#15, l'objet patron qui l'enseigne (patron : marchand, butin
-- ou quête, nil sans) : le générateur en décide. Un enchantement n'a pas
-- d'objet produit (output nil). Depuis #80, les marchands du patron (Fabrikao, source externe ; nil sans), chacun
-- { pnj, nom, prix (cuivre, nil inconnu), carte (uiMapID), x, y (pourcentage de la carte ; nil sans), faction (« Alliance »,
-- « Horde », nil : les deux ou inconnue) } d'après la table des PNJ de la réserve (ns.recettesPNJ). Depuis #81, la provenance
-- de la compétence pour l'apprendre (level_provenance, 17e champ) : « règle » (la règle du décalage), « incertaine » (recette
-- ajoutée par Forever ou seuils incomplets : Fabrikao), « patron » (la compétence requise de l'objet patron, dans le client),
-- « extrait du client » (d'emblée) ; nil dans une réserve d'avant #81. Depuis #83, les relevés directs de l'atelier : une recette
-- vue chez un maître de l'atelier a sa compétence, la source « maître », source_provenance et level_provenance « relevé direct »
-- et la date du relevé (level_date, 18e champ, « AAAA-MM-JJ hh:mm:ss » ; nil sans) ; les marchands vus complètent ceux de Fabrikao.
-- Depuis #70, le temps d'incantation (cast, 19e champ, secondes, du client ; nil sans) ; depuis #71, les outils demandés
-- (outils, 20e champ : des clés de ns.recettesOutils, rendues { { nom, objets = { objet qui convient, … } }, … } ; nil sans).
local reserve, brute
local function fichePNJ(id) -- un PNJ hors de la table garde son ID, sans nom ni position
  local p = ns.recettesPNJ and ns.recettesPNJ[id] or {}
  return { pnj = id, nom = p[1], carte = p[2], x = p[3], y = p[4], faction = p[5] }
end
-- Le lot des marchands et des maîtres de la réserve (ns.recettesMarchandsLot : provenance « source externe », source
-- « Fabrikao », version, date de ses données), en copie ; nil sans réserve.
local function lotMarchands()
  if not ns.recettesMarchandsLot then return nil end
  local lot = {}
  for f, v in pairs(ns.recettesMarchandsLot) do lot[f] = v end
  return lot
end
local function marchandsDe(liste)
  local out = {}
  for i = 1, #liste, 2 do
    local m = fichePNJ(liste[i])
    m.prix = liste[i + 1] ~= 0 and liste[i + 1] or nil
    out[#out + 1] = m
  end
  return out
end
local function outilsDe(cles)
  local out = {}
  for _, k in ipairs(cles) do
    local o = ns.recettesOutils and ns.recettesOutils[k]
    if o then out[#out + 1] = { nom = o[1], objets = o[2] } end
  end
  return out
end
local function reserveRecettes()
  if reserve == nil or brute ~= ns.recettesReserve then
    brute, reserve = ns.recettesReserve, {}
    -- { objet, produit min, produit max, métier, nom, { composant, quantité, … }, compétence, jaune, gris, source,
    --   provenance de la source, prix du patron, recharge, condition (nil sans), objet patron (nil sans),
    --   marchands du patron ({ PNJ, prix, … }, nil sans), provenance de la compétence, date du relevé direct,
    --   temps d'incantation, outils demandés }
    for k, c in pairs(brute or {}) do
      local reagents = {}
      for i = 1, #c[6], 2 do reagents[#reagents + 1] = { id = c[6][i], qty = c[6][i + 1] } end
      reserve[k] = { output = c[1], made_min = c[2], made_max = c[3], profession = c[4], name = c[5], reagents = reagents,
        level = c[7], yellow = c[8], grey = c[9], source = c[10], source_provenance = c[11],
        pattern_price = c[12] ~= 0 and c[12] or nil, cooldown = c[13], condition = c[14], patron = c[15],
        marchands = c[16] and marchandsDe(c[16]), level_provenance = c[17], level_date = c[18], cast = c[19],
        outils = c[20] and outilsDe(c[20]), provenance = "extrait du client" }
    end
  end
  return reserve
end

-- À la connexion, sans fenêtre : les recettes connues parmi celles déjà vues (tous persos) et la réserve, toutes interrogées
-- (même une recette de la réserve dont l'objet a une recette vue), relevées par AzerothCommune.lua.
local function scanKnownRecipes()
  if not ns.souscrit("recettes connues") then return end
  local c = ns.char()
  c.recipes = c.recipes or {}
  local candidates = {}
  for k, r in pairs(reserveRecettes()) do candidates[k] = r end
  for k, r in pairs(AzerothCommuneDB.recipes) do candidates[k] = r end
  -- ajoute des connues sans rien retirer : relevé partiel, noté une fois fini (il court sur plusieurs images)
  ns.releverRecettesSansFenetre(c.recipes, candidates, function() ns.noterLot("recipes", false, c.lots) end)
end
-- Aussi refait aussitôt qu'une question souscrit pour la première fois aux recettes connues (ns.poser, #128).
table.insert(ns.relevesSansContexte or {}, function() safe("recipes_login", scanKnownRecipes) end)

-- Le relevé des maîtres de métier passe devant la réserve (#72) : pour chaque service d'un maître relevé (AzerothCommuneDB.trainers),
-- la recette qu'il enseigne prend level = la compétence demandée (skill_rank), source « maître », source_provenance et
-- level_provenance « relevé direct », level_date = la date de ce relevé (seen du maître, #83) et prix_maitre = son prix (cuivre) ;
-- la base livrée se trompe parfois de 25 points (#68).
-- Rapprochement, dans le métier du service (service.skill, le nom du métier) : par l'objet enseigné (service.item = output de
-- la recette) quand une seule recette du métier le produit, sinon par le nom exact (un enchantement n'a pas d'objet : par
-- son nom). Un service qui ne rapproche rien (« Minage d'apprenti », une compétence de classe) est ignoré. Plusieurs maîtres
-- pour une recette : la compétence la plus basse, puis le prix le plus bas. d est modifié (ses lignes sont déjà des copies
-- ou des lignes de la réserve : une ligne touchée est remplacée par une copie, jamais modifiée sur place).
-- Le rapprochement d'un service de maître (avec skill et skill_rank) à sa recette de d, limité aux métiers de metiers
-- ({ [métier] = true }) : rend function(service) -> clé de la recette, ou nil. Plusieurs recettes du métier pour ce service
-- (même nom, même objet : deux enchantements d'époques différentes…) : nil, on ne choisit pas (pas d'état deviné ;
-- relecture de la PR #74).
local function rapprocheur(d, metiers)
  local parObjet, parNom = {}, {}
  for k, r in pairs(d) do
    local m = r.profession
    if m and metiers[m] and r.name then
      parNom[m] = parNom[m] or {}
      parNom[m][r.name] = parNom[m][r.name] or {}
      table.insert(parNom[m][r.name], k)
      if r.output then
        parObjet[m] = parObjet[m] or {}
        parObjet[m][r.output] = parObjet[m][r.output] or {}
        table.insert(parObjet[m][r.output], k)
      end
    end
  end
  return function(sv)
    local m = sv.skill
    local cles = sv.item and parObjet[m] and parObjet[m][sv.item]
    if not cles or #cles ~= 1 then cles = parNom[m] and parNom[m][sv.name] end
    return cles and #cles == 1 and cles[1] or nil
  end
end
local function metiersDe(services, metiers)
  for _, sv in ipairs(services or {}) do
    if sv.skill and sv.skill_rank then metiers[sv.skill] = true end
  end
  return metiers
end

local function appliquerMaitres(d)
  -- ponytail: la base est lue souvent ; on n'indexe que les métiers d'un maître relevé (rien sans maître).
  local metiers = {}
  for _, t in pairs(AzerothCommuneDB.trainers or {}) do metiersDe(t.services, metiers) end
  if not next(metiers) then return 0 end
  local recette = rapprocheur(d, metiers)
  local meilleur, quand = {}, {} -- clé -> service retenu, date du relevé de son maître
  for _, t in pairs(AzerothCommuneDB.trainers or {}) do
    for _, sv in ipairs(t.services or {}) do
      local k = sv.skill and sv.skill_rank and recette(sv)
      if k then
        local b = meilleur[k]
        if not b or sv.skill_rank < b.skill_rank or (sv.skill_rank == b.skill_rank and (sv.cost or 0) < (b.cost or 0)) then
          meilleur[k], quand[k] = sv, t.seen
        end
      end
    end
  end
  local n = 0
  for k, sv in pairs(meilleur) do
    local copie = {}
    for f, v in pairs(d[k]) do copie[f] = v end
    copie.level, copie.source, copie.source_provenance, copie.prix_maitre = sv.skill_rank, "maître", "relevé direct", sv.cost
    copie.level_provenance, copie.level_date = "relevé direct", quand[k]
    if copie.condition == "plus enseignée" then copie.condition = nil end -- un maître l'enseigne : elle l'est encore
    d[k] = copie
    n = n + 1
  end
  return n
end

-- L'accesseur privé de la base des recettes (BaseDesRecettes, plus bas) : les recettes vues, puis la réserve pour les objets qu'aucune
-- recette vue ne fabrique. Une recette vue que la réserve connaît aussi en prend la compétence pour l'apprendre (et sa provenance), les seuils
-- jaune et gris, la source, le prix du patron, le temps de recharge, la condition, le patron et ses marchands, le temps
-- d'incantation et les outils (la fenêtre de métier ne les donne pas), sur une copie.
-- Puis les maîtres relevés (appliquerMaitres) l'emportent sur les deux. Lot : relevé direct dès qu'une recette est vue ou
-- qu'un maître en a donné une ; la réserve seule, comme le catalogue des objets : le lot de la réserve (extrait du client),
-- peut-être périmé sous un autre build ou sans lot.
local function fusionnerBase()
  local vues, res, d, fait = AzerothCommuneDB.recipes or {}, reserveRecettes(), {}, {}
  for k, r in pairs(vues) do
    local c = res[k]
    if c and r.level == nil then
      local copie = { level = c.level, level_provenance = c.level_provenance, level_date = c.level_date, yellow = c.yellow, grey = c.grey, source = c.source,
        source_provenance = c.source_provenance, pattern_price = c.pattern_price, cooldown = c.cooldown, condition = c.condition, patron = c.patron,
        marchands = c.marchands, cast = c.cast, outils = c.outils }
      for f, v in pairs(r) do copie[f] = v end
      r = copie
    end
    d[k] = r
    if r.output then fait[r.output] = true end
  end
  for k, r in pairs(res) do
    if d[k] == nil and not fait[r.output] then d[k] = r end
  end
  if appliquerMaitres(d) > 0 or next(vues) then return d, { provenance = "relevé direct", marchands = lotMarchands() } end
  local lot = { marchands = lotMarchands() }
  for f, v in pairs(ns.recettesReserveLot or {}) do lot[f] = v end
  -- ponytail: GetBuildInfo est toujours là en jeu ; le garde sert aux check.lua des add-ons qui ne le bouchonnent pas.
  lot.provenance, lot.perime = "extrait du client", not (GetBuildInfo and lot.build == ns.build()) or nil
  return d, lot
end
-- La base fusionnée est gardée jusqu'au prochain relevé qui la change (#129 : le Négoce la demande à chaque sort réussi) :
-- une fenêtre de métier ou un maître vus (ns.baseChangee), ou d'autres tables sous elle (recettes vues, maîtres relevés,
-- réserve et son lot : /ac effacer, l'adapter de test). La même table est rendue tant qu'elle vaut : en lecture seule par
-- contrat.
local gardee -- { d, lot, sous = { tables d'où elle vient } }
function ns.baseChangee() gardee = nil end
local function lireBase()
  local sous = { AzerothCommuneDB.recipes, AzerothCommuneDB.trainers, ns.recettesReserve, ns.recettesReserveLot }
  local g = gardee
  if not (g and g.sous[1] == sous[1] and g.sous[2] == sous[2] and g.sous[3] == sous[3] and g.sous[4] == sous[4]) then
    local d, lot = fusionnerBase()
    g = { d = d, lot = lot, sous = sous }
    gardee = g
  end
  return g.d, g.lot
end
-- les recettes vues, partagées avec les recettes connues ; la réserve n'est pas relevée
ns.declarerType{ nom = BASE, rangement = { base = { "recipes" } }, sondes = { recipes = "recettes" },
  questions = { "TrouverObjet", "ChercherObjets", "BaseDesRecettes" }, lire = lireBase,
  exports = { { cle = "recettes", libelle = "Recettes", description = "toutes les recettes vues, avec produit et composants",
    donnees = function() return AzerothCommuneDB.recipes end } } }
ns.declarerType{ nom = MAITRES, rangement = { base = { "trainers" } }, sondes = { trainers = "maîtres" },
  questions = { "BaseDesRecettes", "MaitresDuMetier" },
  lire = function() return AzerothCommuneDB.trainers, AzerothCommuneDB.lots[MAITRES] end,
  exports = { { cle = "maitres", libelle = "Maîtres", description = "ce que chaque maître enseigne, prix et niveau requis",
    donnees = function() return AzerothCommuneDB.trainers end } } }

-- Les maîtres d'un métier (« Forge », les noms de métier de la base des recettes), d'après la réserve (Fabrikao, source
-- externe, #80) : { { pnj, nom, carte, x, y, faction, services }, … } (champs comme les marchands de la base des recettes), dans
-- l'ordre de Fabrikao (niveau du PNJ), et leur lot { provenance = « source externe », source = « Fabrikao », version, date (de
-- ses données) } ; nil pour un métier inconnu ou sans réserve. services (#128) : ce qu'un maître relevé en jeu enseigne dans
-- ce métier, { { nom, competence (pour l'apprendre), prix (cuivre), objet (enseigné, nil sans), niveau (requis) }, … } dans
-- l'ordre de sa fenêtre ; nil pour un maître jamais relevé. Copies : à modifier sans risque. Une question : elle souscrit aux
-- maîtres de métier.
-- ponytail: un maître relevé que la réserve ne connaît pas n'est pas rendu (où apprendre, chez Maîtrise, suit la réserve) ;
-- l'ajouter, sans faction (le relevé ne dit que celle du perso qui l'a vu), quand un add-on en aura besoin.
function lib.MaitresDuMetier(metier)
  ns.poser("MaitresDuMetier")
  local ids = ns.recettesMaitres and ns.recettesMaitres[metier]
  if not ids then return nil end
  local trainers = AzerothCommuneDB and AzerothCommuneDB.trainers or {}
  local out = {}
  for _, id in ipairs(ids) do
    local m = fichePNJ(id)
    for _, sv in ipairs(trainers[id] and trainers[id].services or {}) do
      if sv.skill == metier then
        m.services = m.services or {}
        m.services[#m.services + 1] = { nom = sv.name, competence = sv.skill_rank, prix = sv.cost, objet = sv.item, niveau = sv.level }
      end
    end
    out[#out + 1] = m
  end
  return out, lotMarchands()
end

local function scanCraft(c) -- la fenêtre « Craft » de vanilla (Enchantement), si ce client l'a encore
  if not GetCraftDisplaySkillLine then return false end
  local prof, rank, max = GetCraftDisplaySkillLine()
  if not prof then return false end
  local known = {}
  for i = 1, GetNumCrafts() do
    local name, _, kind = GetCraftInfo(i)
    if name and kind ~= "header" then
      local link = GetCraftItemLink and GetCraftItemLink(i)
      local key = recipeKey(link, prof, name)
      local reagents = {}
      for r = 1, GetCraftNumReagents(i) do
        local rname, _, qty = GetCraftReagentInfo(i, r)
        reagents[r] = { id = itemIDOf(GetCraftReagentItemLink(i, r)), qty = qty, name = rname }
      end
      AzerothCommuneDB.recipes[key] = { profession = prof, name = name, output = itemIDOf(link), made_min = 1, reagents = reagents }
      known[key] = kind
    end
  end
  ns.baseChangee()
  return saveProfession(c, prof, rank, max, known)
end

---------------------------------------------------------------------------------------------------
-- Écarts (#84) : quand un relevé direct du joueur (la fenêtre d'un maître ou d'un marchand) contredit la réserve (la base
-- livrée), l'écart est noté dans AzerothCommuneDB.ecarts[genre:recette:PNJ] = { genre, recette (clé), nom (de la recette),
-- attendu (la réserve), vu (le relevé), pnj, pnjNom, patron (l'objet patron de la réserve), date } ; un écart revu remplace
-- le précédent (nouvelle date). La donnée du joueur l'emporte déjà (appliquerMaitres, lire.marchands) : rien d'autre n'est
-- corrigé. Lus par AC.Ecarts() (Diagnostic). Genres :
--   « compétence »       : un maître enseigne la recette à une autre compétence que celle de la réserve (attendu nil ou 0 :
--                          la réserve ne la connaissait pas) ; revue à la même compétence, l'écart s'efface ;
--   « patron absent »    : la réserve dit que ce marchand vend le patron, il ne l'a pas ;
--   « marchand inconnu » : il vend le patron, la réserve ne le compte pas parmi ses marchands.
local function noterEcart(genre, k, r, pnj, info, attendu, vu)
  AzerothCommuneDB.ecarts[genre .. ":" .. k .. ":" .. pnj] = { genre = genre, recette = k, nom = r.name, attendu = attendu, vu = vu,
    pnj = pnj, pnjNom = info.name, patron = r.patron, date = ns.now() }
end
-- ponytail: un service caché par les filtres du joueur n'est pas revu, son écart reste tel quel.
local function ecartsMaitre(pnj, info)
  local metiers = metiersDe(info.services, {})
  if not next(metiers) then return end
  local res = reserveRecettes()
  local recette = rapprocheur(res, metiers)
  for _, sv in ipairs(info.services) do
    local k = sv.skill and sv.skill_rank and recette(sv)
    if k and res[k].level ~= sv.skill_rank then
      noterEcart("compétence", k, res[k], pnj, info, res[k].level, sv.skill_rank)
    elseif k then
      AzerothCommuneDB.ecarts["compétence:" .. k .. ":" .. pnj] = nil
    end
  end
end
-- La liste d'un marchand dit tout ce qu'il vend : ses écarts sont refaits à chaque relevé. Seules les recettes dont la réserve
-- expose l'objet patron sont comparées.
-- ponytail: un patron en stock limité épuisé disparaît peut-être de la liste (à vérifier en jeu) : noté « patron absent » ;
-- un patron qui se lie à la prise n'a pas d'objet dans la réserve, pas comparé.
function ns.ecartsMarchand(pnj, info)
  for cle, e in pairs(AzerothCommuneDB.ecarts) do
    if e.pnj == pnj and e.genre ~= "compétence" then AzerothCommuneDB.ecarts[cle] = nil end
  end
  local vend = {}
  for _, it in ipairs(info.items) do if it.id then vend[it.id] = true end end
  for k, r in pairs(reserveRecettes()) do
    if r.patron then
      local annonce = false
      for _, m in ipairs(r.marchands or {}) do annonce = annonce or m.pnj == pnj end
      if annonce and not vend[r.patron] then noterEcart("patron absent", k, r, pnj, info, "en vente", "absent")
      elseif vend[r.patron] and not annonce then noterEcart("marchand inconnu", k, r, pnj, info, "absent", "en vente") end
    end
  end
end

-- Un écart que la réserve en cours a réglé (régénérée depuis le relevé) est effacé ; « attendu » suit la réserve en cours.
local function regle(e, r)
  if not r then return true end -- recette sortie de la réserve
  if e.genre == "compétence" then
    e.attendu = r.level
    return r.level == e.vu
  end
  local annonce = false
  for _, m in ipairs(r.marchands or {}) do annonce = annonce or m.pnj == e.pnj end
  return annonce == (e.genre == "marchand inconnu")
end
-- Les écarts notés, en copies : { { genre, recette, nom, attendu, vu, pnj, pnjNom, patron, date }, … } ({} sans écart).
function lib.Ecarts()
  local out, ecarts = {}, AzerothCommuneDB and AzerothCommuneDB.ecarts or {}
  local res = next(ecarts) and reserveRecettes()
  for cle, e in pairs(ecarts) do
    if regle(e, res[e.recette]) then
      ecarts[cle] = nil
    else
      local c = {}
      for f, v in pairs(e) do c[f] = v end
      out[#out + 1] = c
    end
  end
  return out
end

---------------------------------------------------------------------------------------------------
-- Maîtres de métier (et de classe). Les filtres « disponible / indisponible / déjà appris » du joueur
-- cachent des lignes : on les note pour savoir si la liste est complète.
-- Sonde : le premier service lu a un nom, une catégorie (« header » pour un en-tête, sautée) et un prix ; c'est ce que lisent
-- la base des recettes et MaitresDuMetier. Fenêtre ouverte : pas de relevé sans contexte.
ns.declarerSonde("maîtres", "GetTrainerServiceInfo(i) rend un nom et une catégorie (des textes), GetTrainerServiceCost(i) un prix en cuivre",
  function(nom, categorie, prix) return nonVide(nom) and type(categorie) == "string" and type(prix) == "number" end)
local CATEGORIES = { available = true, unavailable = true, used = true, header = true }
local function scanTrainer()
  local id, info = ns.pnj()
  local services, sondee = {}, false
  for i = 1, GetNumTrainerServices() do
    -- Forever rend nom, catégorie, icône, niveau (vu en jeu le 05/12/2026 : « Couture d'apprenti », « available », 136249, 1) ;
    -- l'API Classic rendait nom, rang, catégorie. Les deux formes sont lues : la catégorie est le texte connu.
    local name, rank, category = GetTrainerServiceInfo(i)
    if CATEGORIES[rank] then rank, category = nil, rank end
    if not sondee and category ~= "header" then sondee = true; ns.sonder("maîtres", name, category, (GetTrainerServiceCost(i))) end
    if name and category ~= "header" then
      local skill, skillRank = GetTrainerServiceSkillReq(i)
      services[#services + 1] = {
        name = name, rank = rank ~= "" and rank or nil, category = category, cost = (GetTrainerServiceCost(i)),
        skill = skill, skill_rank = skillRank, level = GetTrainerServiceLevelReq(i),
        item = GetTrainerServiceItemLink and itemIDOf(GetTrainerServiceItemLink(i)) or nil,
      }
    end
  end
  info.services = services
  info.filters = {}
  for _, f in ipairs({ "available", "unavailable", "used" }) do
    info.filters[f] = GetTrainerServiceTypeFilter and (GetTrainerServiceTypeFilter(f) and true or false) or nil
  end
  info.tradeskill = IsTradeskillTrainer and IsTradeskillTrainer() or nil
  AzerothCommuneDB.trainers[id] = info
  ns.noterLot("maîtres de métier")
  ns.baseChangee() -- ses services passent devant la réserve (appliquerMaitres)
  ecartsMaitre(id, info)
end


---------------------------------------------------------------------------------------------------
-- Ces événements arrivent en rafale : un seul scan, une demi-seconde après le dernier.
local tradeToken, retries = 0, 0
local function queueTrade()
  tradeToken = tradeToken + 1
  local mine = tradeToken
  C_Timer.After(0.5, function()
    if mine ~= tradeToken then return end
    if ns.souscrit("recettes connues") then
      ns.run("recipes", function(c) local releve = scanTradeSkill(c); return c.recipes, releve end)
    elseif ns.souscrit("base des recettes") then -- les recettes vues seules, pas les connues du perso
      safe("recipes_base", scanTradeSkill)
    end
  end)
end
function ns.retryTrade() -- liste pas encore à jour : jusqu'à 4 nouveaux essais
  retries = retries + 1
  if retries <= 4 then C_Timer.After(0.6, queueTrade) end
end

-- Le type de données que relève chaque fenêtre : rien n'est lu sans souscription à ce type (Souscriptions.lua). Les recettes
-- passent par queueTrade (recettes connues, ou base des recettes seule) et ns.run, qui vérifient eux-mêmes. La fin d'un combat
-- reprend le relevé sans fenêtre en pause (PLAYER_REGEN_ENABLED, demandé par lui).
-- ponytail: la fenêtre « Craft » de vanilla (scanCraft) ne relève que sous « recettes connues » ; Forever ne l'a plus.
cadreRecettes = ns.ecouter({ "PLAYER_LOGIN", "TRADE_SKILL_SHOW", "TRADE_SKILL_LIST_UPDATE", "TRADE_SKILL_DATA_SOURCE_CHANGED",
  "CRAFT_SHOW", "CRAFT_UPDATE", "TRAINER_SHOW", "TRAINER_UPDATE" }, function(event)
  if event == "PLAYER_LOGIN" then
    C_Timer.After(5, function() safe("recipes_login", scanKnownRecipes) end)
  elseif event == "PLAYER_REGEN_ENABLED" then
    local r = reprise
    reprise = nil
    if r then r() end
  elseif event == "TRADE_SKILL_SHOW" or event == "TRADE_SKILL_LIST_UPDATE" or event == "TRADE_SKILL_DATA_SOURCE_CHANGED" then
    retries = 0
    queueTrade()
  elseif event == "CRAFT_SHOW" or event == "CRAFT_UPDATE" then
    ns.run("recipes", function(c) local releve = scanCraft(c); return c.recipes, releve end)
  elseif event == "TRAINER_SHOW" or event == "TRAINER_UPDATE" then
    safe("trainer", scanTrainer)
  end
end, { TRAINER_SHOW = MAITRES, TRAINER_UPDATE = MAITRES })

---------------------------------------------------------------------------------------------------
-- Les questions (ADR 0005 de l'atelier, #128) ; MaitresDuMetier et Ecarts plus haut, Metiers dans Personnage.lua.

-- Mes personnages qui connaissent la recette (clé de la base des recettes), le connecté d'abord, puis par nom.
function lib.QuiSaitFabriquer(cle)
  ns.poser("QuiSaitFabriquer")
  local out = {}
  for guid, c in pairs(AzerothCommuneDB and AzerothCommuneDB.chars or {}) do
    for _, m in pairs(c.recipes or {}) do
      if type(m.known) == "table" and m.known[cle] ~= nil then out[#out + 1] = guid break end
    end
  end
  return ns.trierPersos(out)
end

-- La base des recettes, rendue entière (vraie table, lecture seule par contrat), est gardée par le socle
-- jusqu'au prochain relevé qui la change (plus haut) ; poser la question souscrit aussi aux maîtres de métier, dont vient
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
