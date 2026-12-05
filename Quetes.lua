-- Azeroth Commune, module Quêtes (#131) : la base des quêtes, rendue entière (forme : en-tête d'AzerothCommune.lua), d'une de
-- ses deux provenances : QuestieDB en direct (QuetesQuestieDB.lua, qui la convertit et la sonde) ou la réserve livrée avec le
-- socle (QuetesReserve.lua, la sortie du même convertisseur). Rien n'est relevé : le type « base des quêtes » n'a pas de
-- rangement, sa souscription dit seulement qu'un add-on la lit.
local _, ns = ...
local lib = AzerothCommune

-- Base des quêtes : deux blocs, jamais mélangés par quête ni par champ. QuestieDB en direct quand il est là et accepte notre
-- contrat (#111, QuetesQuestieDB.lua : lot « autre add-on ») ; sinon la réserve QuetesReserve.lua (#43, #112), la sortie
-- du même convertisseur sur QuestieDB (GPL-3.0), un texte par faction (tools/reserve_quetes.sh de l'atelier), commitée :
-- seulement celui de la faction du perso, compilé et mis en forme une fois (champs nommés, en-tête d'AzerothCommune.lua), quand la
-- réserve est retenue (QuestieDB retenu : aucune table construite, seul le texte reste) ; faction encore inconnue : rien
-- pour cette lecture. Lot : une copie de ns.quetesReserveLot. Rien sans souscription (le type n'a rien à relever : la
-- souscription dit seulement qu'un add-on la lit).
local quetes, quetesDe -- quetesDe : le texte de la réserve dont quetes est la mise en forme
local function lireQuetes()
  if not ns.souscrit("base des quêtes") then return nil end
  local direct, lotDirect = ns.quetesQuestieDB()
  if direct then return direct, lotDirect end
  local faction = lib.Faction()
  local texte = faction and ns.quetesReserve and ns.quetesReserve[faction]
  if not texte then return nil end
  if quetesDe ~= texte then
    local brutes = assert(loadstring(texte, "QuetesReserve " .. faction))() -- compilée d'abord : une erreur le reste
    quetesDe, quetes = texte, {}
    for id, c in pairs(brutes) do
      local d = c[11] -- { ID (négatif : un objet du monde), nom, carte, x, y } ; races, classes : listes d'IDs, nil : toutes
      quetes[id] = { nom = c[1], zone = c[2], niveau = c[3], niveau_requis = c[4], races = c[5], classes = c[6],
        prerequis = c[7], prerequis_un = c[8], suites = c[9], amorces = c[10], objet = c[12],
        origine = c[13] and { nom = c[13][1], pnjs = c[13][2], objets = c[13][3] }, -- l'objet de départ : d'où il vient
        donneur = d and { pnj = d[1] > 0 and d[1] or nil, objet = d[1] < 0 and -d[1] or nil, nom = d[2], carte = d[3], x = d[4], y = d[5] } }
    end
  end
  local lot = {}
  for f, v in pairs(ns.quetesReserveLot or {}) do lot[f] = v end
  return quetes, lot
end

-- La base des quêtes rendue entière (vraie table, lecture seule par contrat).
function lib.BaseDesQuetes()
  ns.poser("BaseDesQuetes")
  local d = (ns.lire["base des quêtes"]())
  return d and next(d) and d or nil
end

ns.declarerType{ nom = "base des quêtes", rangement = {}, lire = lireQuetes, questions = { "BaseDesQuetes" } }
