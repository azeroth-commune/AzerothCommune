-- Tests du module Recettes (Recettes.lua, #131 : recettes connues, base des recettes, maîtres de métier, écarts), lancés par
-- check.lua à leur place dans le déroulé (luajit AzerothCommune/check.lua, depuis le dossier des add-ons) : chaque phase reçoit
-- ctx, ce qu'elle lit du déroulé. Hors de la TOC et du zip.
local M = {}

-- Partie 1 (la base n'est pas chargée) : ctx.cadre, le cadre de Recettes.lua (la fin du combat reprend le relevé sans fenêtre).
function M.sansFenetre(ctx)
  local ns, lib, cadre = ctx.ns, ctx.lib, ctx.cadre
  -- Recettes connues sans fenêtre de métier (IsPlayerSpell ; la base le lance à la connexion) : un personnage jamais passé
  -- par sa fenêtre. Candidates : celles que la base lui passe (les recettes vues et la réserve, #48).
  local metiers, vues = {}, { [3307] = { profession = "Minage" }, [3308] = { profession = "Minage" } }
  local images = {}
  C_Timer = { After = function(_, fn) images[#images + 1] = fn end } -- une image à la fois, pompée à la main
  local function image() local fns = images; images = {}; for _, fn in ipairs(fns) do fn() end; return #fns end
  local enCombat = false
  InCombatLockdown = function() return enCombat end
  GetProfessions = function() return 1, nil, nil, 2 end -- des trous, comme en jeu
  GetProfessionInfo = function(i) if i == 1 then return "Minage", "icône", 150, 225 end return "Pêche", "icône", 1, 75 end
  local connues, demandees, parImage = { [3307] = true, [9001] = true, [10100] = true }, {}, 0
  IsPlayerSpell = function(id) demandees[id] = true; parImage = parImage + 1; return connues[id] or false end
  -- Peu de candidates : relevées d'un coup (moins de 60), seulement elles.
  local seul = {}
  assert(ns.releverRecettesSansFenetre(seul, vues) and image() == 0, "peu de candidates : une seule image")
  assert(seul.Minage.known[3307] and not demandees[9001] and not next(seul.Minage.known, next(seul.Minage.known)), "seulement les candidates")
  demandees, parImage = {}, 0
  -- Plus aucune remise par un add-on (#48 : le socle porte la réserve, il ne lit aucune donnée d'un consommateur).
  assert(lib.RemettreRecettes == nil, "plus de remise des recettes")
  local candidates = { [9001] = { profession = "Minage", name = "Barre de cuivre" }, [9002] = { profession = "Travail du cuir" } }
  for id = 10000, 10149 do candidates[id] = { profession = "Minage" } end
  for id, r in pairs(vues) do candidates[id] = r end
  local finis = 0
  assert(ns.releverRecettesSansFenetre(metiers, candidates, function() finis = finis + 1 end))
  local nImages, maxParImage = 1, parImage
  repeat
    parImage = 0
    local n = image()
    if parImage > 0 then nImages, maxParImage = nImages + 1, math.max(maxParImage, parImage) end
    if nImages == 2 and not enCombat then -- combat après la 2e image : plus rien n'est interrogé
      enCombat, parImage = true, 0
      assert(image() == 1 and parImage == 0, "en combat : rien d'interrogé")
      assert(image() == 0, "en combat : relevé en pause, pas d'image en attente")
      enCombat = false
      cadre.onEvent(cadre, "PLAYER_REGEN_ENABLED") -- fin du combat : reprise, une image tout de suite
      assert(parImage > 0, "reprise après le combat")
      nImages, maxParImage = nImages + 1, math.max(maxParImage, parImage)
    end
  until n == 0
  assert(nImages >= 3 and maxParImage <= 60, ("étalé : %d images, %d au plus par image"):format(nImages, maxParImage))
  assert(not demandees[9002], "un métier que le personnage n'a pas n'est pas interrogé")
  local sans = metiers.Minage
  assert(sans.rank == 150 and sans.max == 225, "rang et maximum du métier")
  local n = 0 for _ in pairs(sans.known) do n = n + 1 end
  assert(sans.known[3307] and sans.known[9001] and sans.known[10100] and n == 3, "recettes connues relevées sans fenêtre : " .. n)
  assert(not metiers["Pêche"], "aucune recette connue trouvée : métier pas inventé")
  assert(finis == 1, "fini une fois")
  print("Azeroth Commune : recettes connues sans fenêtre OK")

  -- Puis la fenêtre de métier s'ouvre (3307 apprise, 3308 non) : sa liste prime, sans doublon ni perte.
  C_Timer.After = function(_, fn) fn() end
  Enum = {}
  C_TradeSkillUI = { -- fenêtre de métier ouverte : une recette apprise, une pas encore apprise
    GetBaseProfessionInfo = function() return { professionName = "Minage", skillLevel = 140, maxSkillLevel = 225 } end,
    GetAllRecipeIDs = function() return { 3307, 3308 } end,
    GetRecipeInfo = function(id) return { name = id == 3307 and "Fondre le fer" or "Fondre l'or", learned = id == 3307, relativeDifficulty = 0 } end,
    GetRecipeSchematic = function(id) return { outputItemID = id == 3307 and 3575 or 3577, quantityMin = 1, quantityMax = 1,
      reagentSlotSchematics = { { reagents = { { itemID = id == 3307 and 2772 or 2776 } }, quantityRequired = 1, required = true } } } end,
  }
  local fen = assert(ns.releverRecettes())
  assert(fen.recettes[3307].output == 3575 and fen.recettes[3307].reagents[1].id == 2772 and fen.recettes[3308], "recettes lues, apprises ou non")
  local apres = ns.rangerRecettes(metiers, fen)
  n = 0 for _ in pairs(apres.known) do n = n + 1 end
  assert(apres.known[3307] == "optimal" and not apres.known[3308] and apres.rank == 140, "la fenêtre prime")
  assert(apres.known[9001] and apres.known[10100] and n == 3, "rien de perdu, rien en double : " .. n)
  -- Fenêtre déjà relevée, relevé sans fenêtre ensuite (ex. ouverte pendant le relevé) : rien d'écrasé.
  ns.releverRecettesSansFenetre(metiers, vues)
  assert(metiers.Minage.known[3307] == "optimal", "la difficulté lue en fenêtre reste")
  C_TradeSkillUI = nil
  print("Azeroth Commune : fenêtre après le relevé sans fenêtre OK")
end

-- Dans le bloc des sondes de check.lua : ctx.etat(nom), ctx.rougeUneFois(nom, relever).
function M.sondesRecettes(ctx)
  local ns, lib, etat, rougeUneFois = ctx.ns, ctx.lib, ctx.etat, ctx.rougeUneFois
  -- Recettes (fenêtre ouverte : pas relancées) : la fiche de la première recette lisible a un nom, un produit (sauf un
  -- enchantement) et des composants ; les lignes suivantes ne sont pas vérifiées.
  Enum = {}
  local fiches = {
    [3307] = { outputItemID = 3575, reagentSlotSchematics = { { reagents = { { itemID = 2772 } }, quantityRequired = 1 } } },
    [3308] = { outputItemID = 3577, reagentSlotSchematics = { { reagents = { { itemID = 2776 } }, quantityRequired = 1 } } },
  }
  C_TradeSkillUI = {
    GetBaseProfessionInfo = function() return { professionName = "Minage", skillLevel = 140, maxSkillLevel = 225 } end,
    GetAllRecipeIDs = function() return { 3307, 3308 } end,
    GetRecipeInfo = function(id) return { name = "Recette " .. id, learned = true, relativeDifficulty = 0, isEnchantingRecipe = id == 7 } end,
    GetRecipeSchematic = function(id) return fiches[id] end,
  }
  ns.sondes.recettes = nil
  assert(lib.RelancerSondes().recettes.etat == "pas encore vue", "recettes sans fenêtre : pas relancées, pas encore vues")
  assert(ns.releverRecettes() and etat("recettes") == "vert", "recettes : verte")
  fiches[3308] = { reagentSlotSchematics = {} } -- 2e ligne cassée : pas vérifiée
  assert(ns.releverRecettes() and etat("recettes") == "vert", "seule la première ligne est vérifiée")
  fiches[3307] = { reagentSlotSchematics = {} } -- ni produit ni composants
  rougeUneFois("recettes", function() ns.releverRecettes() end)
  local r = ns.releverRecettes()
  assert(r.recettes[3307] and r.recettes[3307].output == nil and #r.recettes[3307].reagents == 0 and r.total == 2, "recette rendue telle quelle")
  C_TradeSkillUI.GetAllRecipeIDs = function() return { 7 } end -- un enchantement : pas de produit, c'est attendu
  fiches[7] = { reagentSlotSchematics = { { reagents = { { itemID = 10940 } }, quantityRequired = 1 } } }
  assert(ns.releverRecettes() and etat("recettes") == "vert", "enchantement sans produit : verte")
  C_TradeSkillUI = nil
end

-- Partie 2 (la base chargée) : ctx.c, la fiche du perso que reçoit ns.run ; ctx.cadre, le cadre de Recettes.lua ; le cadre des
-- marchands est le global cadreMarchands.
function M.base(ctx)
  local ns, c, cadreRec, noop = ctx.ns, ctx.c, ctx.cadre, function() end
  cadreRec.fn(cadreRec, "TRADE_SKILL_LIST_UPDATE")
  local r = AzerothCommuneDB.recipes[3307]
  assert(r and r.output == 3575 and r.reagents[1].id == 2772 and r.reagents[1].qty == 1, "recette lue")
  assert(AzerothCommuneDB.recipes[3308] and AzerothCommuneDB.recipes[3308].output == 3577, "recette pas encore apprise : lue aussi")
  assert(c.recipes.Minage.rank == 140 and c.recipes.Minage.known[3307] == "optimal" and not c.recipes.Minage.known[3308])
  -- Ce que lit LibCommune (type « recettes connues ») : les recettes vues et, par perso, ses métiers.
  AzerothCommuneDB.chars["Belegard-Test"], AzerothCommuneDB.chars["Sans-Metier"] = c, { errors = {} }
  local rc = ns.lire["recettes connues"]()
  assert(rc.recettes[3307].output == 3575 and rc.persos["Belegard-Test"].Minage.known[3307], "recettes connues pour la lib")
  assert(rc.persos["Sans-Metier"] == nil, "un perso sans métier relevé n'apparaît pas")
  assert(lireBase(ns, "recettes connues", "Belegard-Test").persos["Belegard-Test"].Minage, "lu par la lib")
  -- Base des recettes (#48, #54) : les recettes vues d'abord (3307 et 3308, relevé direct), la réserve extraite du client
  -- (RecettesReserve.lua, générée, privée au socle : ns.recettesReserve) pour les objets qu'aucune recette vue
  -- ne fabrique, chaque ligne de la réserve marquée « extrait du client », avec les seuils jaune et gris du client. La
  -- compétence requise, que la fenêtre ne donne pas, vient de la réserve.
  ns.recettesReserve = {
    [3307] = { 3575, 1, 1, "Minage", "Fondre le fer", { 2772, 1 }, 125, 130, 140 },        -- vue aussi : la vue gagne
    [9003] = { 3577, 1, 1, "Minage", "Barre d'or (réserve)", { 2776, 1 }, 155, 160, 170 }, -- même objet que la vue 3308 : écartée
    [9002] = { 4255, 1, 2, "Travail du cuir", "Armure verte en cuir", { 4234, 9, 2321, 2 }, 175, 180, 200 },
  }
  ns.recettesReserveLot = { provenance = "extrait du client", build = 64000, version = "1.16.1.64000", date = "2026-11-21" }
  local br, lotBr = lireBase(ns, "base des recettes")
  assert(br[3307].name == "Fondre le fer" and br[3307].provenance == nil and br[3307].level == 125, "recette vue, sa compétence requise de la réserve")
  assert(AzerothCommuneDB.recipes[3307].level == nil, "la base des recettes vues n'est pas touchée")
  assert(br[3308] and br[9003] == nil, "même objet qu'une recette vue : la réserve ne la double pas")
  local cuir = br[9002]
  assert(cuir and cuir.provenance == "extrait du client" and cuir.profession == "Travail du cuir" and cuir.output == 4255
    and cuir.made_min == 1 and cuir.made_max == 2 and cuir.level == 175 and cuir.reagents[2].id == 2321
    and cuir.reagents[2].qty == 2 and cuir.reagents[1].qty == 9, "recette de la réserve, dans la forme des recettes vues")
  assert(cuir.yellow == 180 and cuir.grey == 200 and br[3307].yellow == 130 and br[3307].grey == 140,
    "seuils jaune et gris de la réserve, aussi pour une recette vue (Maîtrise en a besoin)")
  assert(lotBr.provenance == "relevé direct", "lot mixte : la provenance la plus fiable")
  -- #64 : chaque recette de la réserve porte sa source, la provenance de cette source, le prix du patron (nil sans) et son
  -- temps de recharge (secondes) ; une recette vue que la réserve connaît les prend aussi. Un enchantement (sans objet
  -- produit) entre dans la base sans casser l'index par objet.
  assert(cuir.source == nil and cuir.cooldown == nil, "réserve d'avant #64 : pas de source")
  ns.recettesReserve = {
    [3307] = { 3575, 1, 1, "Minage", "Fondre le fer", { 2772, 1 }, 125, 130, 140, "maître", "source externe", 0, 0 },
    [9002] = { 4255, 1, 2, "Travail du cuir", "Armure verte en cuir", { 4234, 9 }, 175, 180, 200, "patron vendu", "source externe", 12000, 0 },
    [18560] = { 14342, 1, 1, "Couture", "Etoffe lunaire", { 14256, 2 }, 250, 270, 300, "patron vendu", "source externe", 20000, 342000 },
    [13501] = { nil, 1, 1, "Enchantement", "Ench. de bracelets (Endurance inférieure)", { 11083, 1 }, 130, 155, 195, "maître", "source externe", 0, 0 },
    [9005] = { nil, 1, 1, "Enchantement", "Ench. de cape (réserve)", { 11083, 2 }, 70, 90, 130, "inconnue", "source externe", 0, 0 },
  }
  br = lireBase(ns, "base des recettes")
  assert(br[9002].source == "patron vendu" and br[9002].source_provenance == "source externe" and br[9002].pattern_price == 12000
    and br[9002].cooldown == 0, "patron vendu, son prix, sans recharge")
  assert(br[18560].cooldown == 342000, "recharge de l'étoffe lunaire : 95 h")
  assert(br[3307].source == "maître" and br[3307].pattern_price == nil and br[3307].level == 125 and br[3307].provenance == nil,
    "recette vue : la source de la réserve, sans prix de patron")
  local ench = br[13501]
  assert(ench and ench.output == nil and ench.reagents[1].id == 11083 and ench.level == 130 and ench.yellow == 155
    and ench.source == "maître", "enchantement : sans objet produit, avec composants, seuils et source")
  assert(br[9005], "deux enchantements : l'un ne cache pas l'autre")
  assert(AzerothCommune.TrouverObjet("Ench. de bracelets (Endurance inférieure)", {}, br) == nil
    and AzerothCommune.TrouverObjet("Etoffe lunaire", {}, br) == 14342, "un enchantement n'est pas un objet")
  -- #67 : la condition d'accès de la réserve (14e champ : spécialisation, réputation, plus enseignée) est exposée, sur une recette
  -- de la réserve et sur une recette vue ; absente (nil) sinon.
  ns.recettesReserve = {
    [3307] = { 3575, 1, 1, "Minage", "Fondre le fer", { 2772, 1 }, 125, 130, 140, "maître", "source externe", 0, 0 },
    [19053] = { 15074, 1, 1, "Travail du cuir", "Gants chimériques", { 8170, 6 }, 260, 260, 280, "patron vendu", "source externe", 12000, 0,
      "spécialisation : travail du cuir tribal" },
    [18560] = { 14342, 1, 1, "Couture", "Etoffe lunaire", { 14256, 2 }, 250, 270, 300, "patron vendu", "source externe", 20000, 342000, "réputation : Aube d'argent" },
  }
  AzerothCommuneDB.recipes[3307].condition = nil
  br = lireBase(ns, "base des recettes")
  assert(br[19053].condition == "spécialisation : travail du cuir tribal" and br[18560].condition == "réputation : Aube d'argent"
    and br[3307].condition == nil, "condition de la réserve exposée, nil sans")
  ns.recettesReserve = { [3307] = { 3575, 1, 1, "Minage", "Fondre le fer", { 2772, 1 }, 125, 130, 140, "retirée", "extrait du client", 0, 0, "plus enseignée" } }
  br = lireBase(ns, "base des recettes")
  assert(br[3307].condition == "plus enseignée" and br[3307].name == "Fondre le fer" and AzerothCommuneDB.recipes[3307].condition == nil,
    "une recette vue en prend la condition, sur une copie")
  -- Maitrise#15 : l'objet patron de la réserve (15e champ, nil entre condition et patron quand la recette n'a pas de condition) est
  -- exposé sur une recette de la réserve et, sur une copie, sur une recette vue ; nil sans.
  ns.recettesReserve = {
    [3307] = { 3575, 1, 1, "Minage", "Fondre le fer", { 2772, 1 }, 125, 130, 140, "maître", "source externe", 0, 0 },
    [2158] = { 2307, 1, 1, "Travail du cuir", "Bottes élégantes en cuir", { 2318, 7, 2320, 2 }, 90, 95, 125, "inconnue", "source externe", 0, 0, nil, 2406 },
    [19053] = { 15074, 1, 1, "Travail du cuir", "Gants chimériques", { 8170, 6 }, 260, 260, 280, "patron vendu", "source externe", 12000, 0,
      "spécialisation : travail du cuir tribal", 15750 },
  }
  local vue3307 = AzerothCommuneDB.recipes[3307] -- la recette vue des tests suivants : rendue telle quelle à la fin
  AzerothCommuneDB.recipes[3307].patron = nil
  br = lireBase(ns, "base des recettes")
  assert(br[2158].patron == 2406 and br[2158].condition == nil and br[19053].patron == 15750 and br[19053].condition ~= nil
    and br[3307].patron == nil, "patron de la réserve exposé, nil sans")
  AzerothCommuneDB.recipes[3307] = nil
  AzerothCommuneDB.recipes[2158] = { profession = "Travail du cuir", name = "Bottes élégantes en cuir", output = 2307, reagents = {} }
  br = lireBase(ns, "base des recettes")
  assert(br[2158].patron == 2406 and AzerothCommuneDB.recipes[2158].patron == nil, "une recette vue en prend le patron, sur une copie")
  AzerothCommuneDB.recipes[2158] = nil
  AzerothCommuneDB.recipes[3307] = vue3307
  -- #80 : les marchands du patron (16e champ, liste plate { PNJ, prix, … } ; nil à la place de la condition et du patron absents),
  -- joints à la table des PNJ de la réserve (ns.recettesPNJ : nom, carte, x, y, faction) ; prix 0 : inconnu (nil) ; un PNJ hors de
  -- la table garde son ID. Nil sans marchand, et copiés sur une recette vue. Les maîtres d'un métier : AC.MaitresDuMetier.
  do
  ns.recettesPNJ = { [254151] = { "Vayn Moongaze", 2521, 63.8, 36 }, [5] = { "Marchand", 1429, 41.8, 67, "Alliance" },
    [7] = { "Maître", nil, nil, nil, "Horde" } }
  ns.recettesMaitres = { Forge = { 7, 5 } }
  ns.recettesMarchandsLot = { provenance = "source externe", source = "Fabrikao", version = "0.9.1", date = "2026-11-22" }
  ns.recettesReserve = {
    [3307] = { 3575, 1, 1, "Minage", "Fondre le fer", { 2772, 1 }, 125, 130, 140, "maître", "source externe", 0, 0 },
    [1301421] = { 276992, 1, 1, "Forge", "Cotte de mailles forge-ciel nuageuse", { 2840, 8 }, 60, 65, 70, "patron vendu", "source externe",
      1250, 0, nil, nil, { 254151, 0 } },
    [2158] = { 2307, 1, 1, "Travail du cuir", "Bottes élégantes en cuir", { 2318, 7 }, 90, 95, 125, "patron vendu", "source externe", 500, 0,
      nil, 2406, { 5, 450, 6, 0 } },
  }
  local lotM
  br, lotM = lireBase(ns, "base des recettes")
  assert(lotM.marchands.provenance == "source externe" and lotM.marchands.source == "Fabrikao" and lotM.marchands.version == "0.9.1"
    and lotM.marchands.date == "2026-11-22", "le lot dit la provenance des marchands : Fabrikao, sa version, la date de ses données")
  lotM.marchands.date = "touché"
  assert(ns.recettesMarchandsLot.date == "2026-11-22", "lot des marchands en copie")
  local vayn = br[1301421].marchands
  assert(#vayn == 1 and vayn[1].pnj == 254151 and vayn[1].nom == "Vayn Moongaze" and vayn[1].prix == nil and vayn[1].carte == 2521
    and vayn[1].x == 63.8 and vayn[1].y == 36 and vayn[1].faction == nil and br[1301421].source == "patron vendu"
    and br[1301421].source_provenance == "source externe" and br[1301421].patron == nil and br[1301421].pattern_price == 1250,
    "patron de Forever lié à la prise : son marchand, sa position, prix inconnu, provenance source externe")
  local bottes = br[2158].marchands
  assert(#bottes == 2 and bottes[1].prix == 450 and bottes[1].faction == "Alliance" and bottes[1].carte == 1429 and br[2158].patron == 2406
    and bottes[2].pnj == 6 and bottes[2].nom == nil and bottes[2].carte == nil and bottes[2].prix == nil, "deux marchands, un hors de la table des PNJ")
  assert(br[3307].marchands == nil, "aucun marchand connu : nil")
  AzerothCommuneDB.recipes[3307] = nil
  AzerothCommuneDB.recipes[2158] = { profession = "Travail du cuir", name = "Bottes élégantes en cuir", output = 2307, reagents = {} }
  br = lireBase(ns, "base des recettes")
  assert(br[2158].marchands[1].pnj == 5 and AzerothCommuneDB.recipes[2158].marchands == nil, "une recette vue en prend les marchands, sur une copie")
  AzerothCommuneDB.recipes[2158] = nil
  AzerothCommuneDB.recipes[3307] = vue3307
  local forge, lotF = AzerothCommune.MaitresDuMetier("Forge")
  assert(lotF.provenance == "source externe" and lotF.source == "Fabrikao" and lotF.date == "2026-11-22", "maîtres : leur lot")
  assert(#forge == 2 and forge[1].pnj == 7 and forge[1].nom == "Maître" and forge[1].faction == "Horde" and forge[1].carte == nil
    and forge[2].pnj == 5 and forge[2].carte == 1429 and forge[2].x == 41.8 and forge[2].y == 67, "maîtres de la Forge, dans l'ordre, avec position")
  forge[1].nom = "touché"
  assert(AzerothCommune.MaitresDuMetier("Forge")[1].nom == "Maître" and AzerothCommune.MaitresDuMetier("Pêche") == nil, "copies ; métier inconnu : nil")
  ns.recettesPNJ, ns.recettesMaitres, ns.recettesMarchandsLot = nil, nil, nil
  assert(AzerothCommune.MaitresDuMetier("Forge") == nil, "sans réserve : nil")
  end
  -- #81 : la provenance de la compétence pour l'apprendre (17e champ ; nil à la place des champs absents avant elle), exposée
  -- en level_provenance, copiée sur une recette vue ; nil dans une réserve d'avant #81. #83 : un relevé direct de l'atelier, avec
  -- sa date (18e champ, level_date), copiée aussi.
  ns.recettesReserve = {
    [3307] = { 3575, 1, 1, "Minage", "Fondre le fer", { 2772, 1 }, 125, 130, 140, "maître", "relevé direct", 0, 0, nil, nil, nil,
      "relevé direct", "2026-11-23 23:43:24" },
    [2666] = { 2857, 1, 1, "Forge", "Ceinture runique en cuivre", { 2840, 10 }, 45, 85, 125, "maître", "source externe", 0, 0, nil, nil, nil, "règle" },
    [1301421] = { 276992, 1, 1, "Forge", "Cotte de mailles forge-ciel nuageuse", { 2840, 8 }, 60, 65, 70, "patron vendu", "source externe",
      1250, 0, nil, nil, { 254151, 0 }, "patron" },
    [1249630] = { 249409, 1, 1, "Alchimie", "Teinture céruléenne", { 249399, 2 }, 50, 50, 90, "maître", "extrait du client", 0, 0, nil, nil, nil, "incertaine" },
    [9002] = { 4255, 1, 2, "Travail du cuir", "Armure verte en cuir", { 4234, 9 }, 175, 180, 200, "patron vendu", "source externe", 12000, 0 },
  }
  br = lireBase(ns, "base des recettes")
  assert(br[2666].level == 45 and br[2666].level_provenance == "règle" and br[1301421].level_provenance == "patron"
    and br[1301421].marchands[1].pnj == 254151 and br[1249630].level_provenance == "incertaine" and br[9002].level_provenance == nil,
    "provenance de la compétence exposée ; nil dans une réserve d'avant #81")
  assert(br[3307].level_provenance == "relevé direct" and br[3307].level_date == "2026-11-23 23:43:24" and br[3307].provenance == nil
    and br[3307].source_provenance == "relevé direct" and AzerothCommuneDB.recipes[3307].level_provenance == nil
    and AzerothCommuneDB.recipes[3307].level_date == nil and br[2666].level_date == nil,
    "une recette vue en prend la provenance de la compétence et la date du relevé, sur une copie ; sans relevé : nil")
  -- #70, #71 : le temps d'incantation (19e champ, secondes) et les outils demandés (20e : clés de ns.recettesOutils), rendus
  -- { { nom, objets } } ; une recette vue que la réserve connaît les prend aussi ; nil sans.
  ns.recettesReserve = {
    [3307] = { 3575, 1, 1, "Minage", "Fondre le fer", { 2772, 1 }, 125, 130, 140, "maître", "source externe", 0, 0, nil, nil, nil, nil, nil, 3 },
    [2666] = { 2857, 1, 1, "Forge", "Ceinture runique en cuivre", { 2840, 10 }, 45, 85, 125, "maître", "source externe", 0, 0, nil, nil, nil,
      "règle", nil, 8, { 162, -4471 } },
    [9002] = { 4255, 1, 2, "Travail du cuir", "Armure verte en cuir", { 4234, 9 }, 175, 180, 200, "patron vendu", "source externe", 12000, 0 },
  }
  ns.recettesOutils = { [162] = { "Marteau de forgeron", { 5956, 260811 } }, [-4471] = { "Silex et amadou", { 4471 } } }
  br = lireBase(ns, "base des recettes")
  assert(br[2666].cast == 8 and #br[2666].outils == 2 and br[2666].outils[1].nom == "Marteau de forgeron"
    and br[2666].outils[1].objets[2] == 260811 and br[2666].outils[2].objets[1] == 4471, "temps d'incantation et outils")
  assert(br[3307].cast == 3 and br[3307].outils == nil and AzerothCommuneDB.recipes[3307].cast == nil, "recette vue : le temps de la réserve, sur une copie")
  assert(br[9002].cast == nil and br[9002].outils == nil, "sans : nil")
  ns.recettesOutils = nil
  -- #72 : le relevé des maîtres de métier passe devant la réserve et la copie d'une recette vue. Bouchon : trois recettes de
  -- la réserve (patron vendu, ajout de Forever « inconnue », jamais vue chez un maître) et une recette vue (3307).
  ns.recettesReserve = {
    [3307] = { 3575, 1, 1, "Minage", "Fondre le fer", { 2772, 1 }, 125, 130, 140, "retirée", "extrait du client", 0, 0, "plus enseignée" },
    [9002] = { 4255, 1, 2, "Travail du cuir", "Armure verte en cuir", { 4234, 9 }, 175, 180, 200, "patron vendu", "source externe", 12000, 0,
      nil, nil, nil, "relevé direct", "2026-11-01 08:00:00" },
    [461708] = { 4300, 1, 1, "Forge", "Bottes brillantes en cuivre", { 2840, 4 }, 40, 40, 40, "inconnue", "extrait du client", 0, 0 },
    [13501] = { nil, 1, 1, "Enchantement", "Ench. de bracelets (Endurance inférieure)", { 11083, 1 }, 130, 155, 195, "patron vendu", "source externe", 500, 0 },
    [9009] = { 4301, 1, 1, "Forge", "Jamais vue chez un maître", { 2840, 1 }, 60, 70, 80, "maître", "source externe", 0, 0 },
    -- deux enchantements de même nom (époques différentes) : un service par ce nom est ambigu
    [9101] = { nil, 1, 1, "Enchantement", "Ench. en double", { 11083, 1 }, 200, 225, 245, "maître", "source externe", 0, 0 },
    [9102] = { nil, 1, 1, "Enchantement", "Ench. en double", { 11137, 4 }, 300, 320, 360, "inconnue", "source externe", 0, 0 },
  }
  AzerothCommuneDB.trainers = {
    [1] = { services = {
      { name = "Minage d'apprenti", cost = 9, skill_rank = 0 },                                      -- compétence, pas une recette : ignorée
      { name = "Barre de fer", item = 3575, skill = "Minage", skill_rank = 100, cost = 450 },        -- par l'objet enseigné (le nom diffère)
      { name = "Armure verte en cuir", skill = "Travail du cuir", skill_rank = 150, cost = 800 },    -- par le nom, sans objet
      { name = "Bottes brillantes en cuivre", item = 4300, skill = "Forge", skill_rank = 35, cost = 60 },
      { name = "Ench. de bracelets (Endurance inférieure)", skill = "Enchantement", skill_rank = 120, cost = 300 }, -- enchantement : par le nom
      { name = "Recette inconnue de la base", item = 99999, skill = "Forge", skill_rank = 10, cost = 1 },
      { name = "Fondre le fer", item = 4300, skill = "Minage", skill_rank = 1, cost = 1 },           -- l'objet est celui d'un autre métier : le nom décide
      { name = "Ench. en double", skill = "Enchantement", skill_rank = 210, cost = 5 },              -- deux recettes de ce nom : ignoré
    } },
    [2] = { seen = "2026-11-24 09:30:00", services = { { name = "Armure verte en cuir", skill = "Travail du cuir", skill_rank = 140, cost = 900 } } }, -- un autre maître, plus bas
  }
  br, lotBr = lireBase(ns, "base des recettes")
  assert(br[3307].level == 1 and br[3307].source == "maître" and br[3307].prix_maitre == 1 and br[3307].condition == nil,
    "nom exact quand l'objet ne rapproche rien dans le métier ; enseignée par un maître : plus « plus enseignée »")
  assert(br[9002].level == 140 and br[9002].prix_maitre == 900 and br[9002].source == "maître" and br[9002].source_provenance == "relevé direct"
    and br[9002].level_provenance == "relevé direct" and br[9002].level_date == "2026-11-24 09:30:00"
    and br[9002].pattern_price == 12000 and br[9002].yellow == 180, "vue chez un maître : sa compétence, son prix et la date de son relevé (même sur un relevé de l'atelier, #83), les autres champs de la réserve gardés ; plusieurs maîtres : le plus bas")
  assert(br[461708].level == 35 and br[461708].source == "maître" and br[461708].source_provenance == "relevé direct"
    and br[461708].prix_maitre == 60, "recette Forever « inconnue » vendue par un maître : maître")
  assert(br[13501].level == 120 and br[13501].source == "maître" and br[13501].prix_maitre == 300, "enchantement rapproché par son nom")
  assert(br[9009].level == 60 and br[9009].source == "maître" and br[9009].source_provenance == "source externe" and br[9009].prix_maitre == nil,
    "jamais vue chez un maître : valeurs de la réserve")
  assert(br[9101].level == 200 and br[9101].prix_maitre == nil and br[9102].level == 300 and br[9102].source == "inconnue",
    "service ambigu (deux recettes de ce nom) : ignoré, rien n'est deviné")
  assert(lotBr.provenance == "relevé direct", "un maître relevé : lot en relevé direct")
  local avant = AzerothCommuneDB.trainers
  AzerothCommuneDB.trainers = nil
  br, lotBr = lireBase(ns, "base des recettes")
  assert(br[9002].level == 175 and br[9002].source == "patron vendu" and br[9002].prix_maitre == nil and br[461708].source == "inconnue"
    and br[9002].level_provenance == "relevé direct" and br[9002].level_date == "2026-11-01 08:00:00" and AzerothCommuneDB.recipes[3307].level == nil and lotBr.provenance == "relevé direct",
    "tables relevées et réserve intactes")
  AzerothCommuneDB.trainers = avant
  assert(avant[1].services[2].skill_rank == 100 and avant[2].services[1].cost == 900, "relevé des maîtres intact")
  AzerothCommuneDB.trainers = nil
  -- #84 : un maître ou un marchand vu (fenêtre simulée) qui contredit la réserve : l'écart est noté (AC.Ecarts), sans doublon,
  -- et la donnée du joueur l'emporte comme avant. Réserve : deux recettes de maître, deux patrons vendus (2406 par 5, 2407 par 6).
  do (function() -- une fonction : le fichier a atteint 200 locales
    local reserve0, guid0 = ns.recettesReserve, UnitGUID
    ns.recettesReserve = {
      [2666] = { 2857, 1, 1, "Forge", "Ceinture runique en cuivre", { 2840, 10 }, 45, 85, 125, "maître", "source externe", 0, 0, nil, nil, nil, "règle" },
      [2667] = { 2858, 1, 1, "Forge", "Gantelets en cuivre", { 2840, 6 }, 30, 40, 50, "maître", "source externe", 0, 0, nil, nil, nil, "règle" },
      [2158] = { 2307, 1, 1, "Travail du cuir", "Bottes élégantes en cuir", { 2318, 7 }, 90, 95, 125, "patron vendu", "source externe", 500, 0,
        nil, 2406, { 5, 450 }, "patron" },
      [2159] = { 2308, 1, 1, "Travail du cuir", "Cape fine en cuir", { 2318, 5 }, 85, 90, 120, "patron vendu", "source externe", 400, 0,
        nil, 2407, { 6, 0 }, "patron" },
    }
    AzerothCommuneDB.ecarts, AzerothCommuneDB.trainers, AzerothCommuneDB.vendors = {}, {}, {}
    UnitGUID = function(u) if u == "npc" then return "Creature-0-1-2-3-5-0" end end -- le PNJ 5
    strsplit = function(sep, x) local t = {} for v in (x .. sep):gmatch("(.-)" .. sep) do t[#t + 1] = v end return unpack(t) end
    C_Map, GetZoneText, GetSubZoneText = { GetBestMapForUnit = noop }, noop, noop
    local services = { { "Ceinture runique en cuivre", 50, 2857 }, { "Gantelets en cuivre", 30, 2858 }, { "Minage d'apprenti", 0 } }
    GetNumTrainerServices = function() return #services end
    GetTrainerServiceInfo = function(i) return services[i][1], "", "available" end
    GetTrainerServiceSkillReq = function(i) return services[i][3] and "Forge" or nil, services[i][2] end
    GetTrainerServiceCost, GetTrainerServiceLevelReq = function() return 100 end, function() return 1 end
    GetTrainerServiceItemLink = function(i) return services[i][3] and ("|Hitem:" .. services[i][3] .. "|h") end
    cadreRec.fn(cadreRec, "TRAINER_SHOW")
    assert(AzerothCommuneDB.errors.trainer == nil, tostring(AzerothCommuneDB.errors.trainer))
    local e = AzerothCommune.Ecarts()
    assert(#e == 1 and e[1].genre == "compétence" and e[1].recette == 2666 and e[1].nom == "Ceinture runique en cuivre" and e[1].attendu == 45
      and e[1].vu == 50 and e[1].pnj == 5 and e[1].date, "maître qui contredit la réserve : écart noté (recette, attendu, vu, PNJ, date)")
    assert(lireBase(ns, "base des recettes")[2666].level == 50, "la donnée du joueur l'emporte")
    e[1].vu = 0
    assert(AzerothCommune.Ecarts()[1].vu == 50, "en copies")
    AzerothCommuneDB.ecarts["compétence:2666:5"].date = "avant"
    cadreRec.fn(cadreRec, "TRAINER_UPDATE")
    e = AzerothCommune.Ecarts()
    assert(#e == 1 and e[1].date ~= "avant", "revu : pas de doublon, la date du dernier relevé")
    services[1][2] = 45
    cadreRec.fn(cadreRec, "TRAINER_SHOW")
    assert(#AzerothCommune.Ecarts() == 0, "revu d'accord avec la réserve : l'écart s'efface")
    -- Marchand 5 : la réserve dit qu'il vend 2406, il vend 2407 (que la réserve donne au seul 6).
    services[1][2] = 50
    cadreRec.fn(cadreRec, "TRAINER_SHOW") -- un écart de compétence chez le même PNJ, que le relevé du marchand ne touche pas
    local vend = { 2407, 117 }
    GetMerchantNumItems = function() return #vend end
    GetMerchantItemID = function(i) return vend[i] end
    C_MerchantFrame = { GetItemInfo = function() return { name = "x", price = 1, stackCount = 1, numAvailable = -1 } end }
    cadreMarchands.fn(cadreMarchands, "MERCHANT_SHOW")
    assert(AzerothCommuneDB.errors.merchant == nil, tostring(AzerothCommuneDB.errors.merchant))
    local par = {}
    for _, x in ipairs(AzerothCommune.Ecarts()) do par[x.genre] = x end
    assert(par["patron absent"] and par["patron absent"].recette == 2158 and par["patron absent"].patron == 2406 and par["patron absent"].pnj == 5,
      "patron absent chez un marchand annoncé")
    assert(par["marchand inconnu"] and par["marchand inconnu"].recette == 2159 and par["marchand inconnu"].patron == 2407, "patron vendu par un marchand inconnu de la base")
    assert(#AzerothCommune.Ecarts() == 3, "un écart par recette et par PNJ")
    vend = { 2406 }
    cadreMarchands.fn(cadreMarchands, "MERCHANT_UPDATE")
    e = AzerothCommune.Ecarts()
    assert(#e == 1 and e[1].genre == "compétence", "la liste du marchand dit tout : ses écarts refaits ; celui du maître reste")
    -- Réserve régénérée : l'attendu suit la réserve en cours ; réglé par elle (50, le relevé), l'écart s'efface.
    local function regen(niveau)
      local t = {}
      for k, c in pairs(ns.recettesReserve) do t[k] = { unpack(c, 1, 17) } end
      t[2666][7] = niveau
      ns.recettesReserve = t
    end
    regen(48)
    e = AzerothCommune.Ecarts()
    assert(#e == 1 and e[1].attendu == 48, "l'attendu suit la réserve en cours")
    regen(50)
    assert(#AzerothCommune.Ecarts() == 0 and not next(AzerothCommuneDB.ecarts), "réglé par la réserve en cours : effacé")
    ns.recettesReserve, UnitGUID, AzerothCommuneDB.ecarts, AzerothCommuneDB.vendors = reserve0, guid0, {}, {}
    print("Azeroth Commune : écarts entre relevés et réserve OK")
  end)() end
  -- Sans fichier de réserve (repo cloné tel quel) : les seules recettes vues, sans erreur.
  ns.recettesReserve = nil
  br, lotBr = lireBase(ns, "base des recettes")
  assert(br[3307] and br[3307].level == nil and br[9002] == nil and lotBr.provenance == "relevé direct", "sans réserve : les recettes vues")
  -- La réserve seule (aucune recette vue) : son lot, extrait du client, au build du client (64000 ici) ; périmé sous un
  -- autre build, ou sans lot (une réserve d'avant #54) ; ni l'une ni l'autre : pas encore relevé.
  local vuesAvant = AzerothCommuneDB.recipes
  AzerothCommuneDB.recipes = {}
  ns.recettesReserve = { [9002] = { 4255, 1, 1, "Travail du cuir", "Armure verte en cuir", { 4234, 9 }, 175, 180, 200 } }
  br, lotBr = lireBase(ns, "base des recettes")
  assert(br[9002] and lotBr.provenance == "extrait du client" and lotBr.build == 64000 and lotBr.version == "1.16.1.64000"
    and lotBr.date == "2026-11-21" and not lotBr.perime, "la réserve seule, au build du client")
  assert(ns.recettesReserveLot.perime == nil, "le lot de la réserve n'est pas touché")
  ns.recettesReserveLot = { provenance = "extrait du client", build = 63000 }
  assert(select(2, lireBase(ns, "base des recettes")).perime, "réserve extraite sous un autre build : peut-être périmée")
  ns.recettesReserveLot = nil
  lotBr = select(2, lireBase(ns, "base des recettes"))
  assert(lotBr.provenance == "extrait du client" and lotBr.perime, "réserve sans lot : peut-être périmée")
  ns.recettesReserve = nil
  assert(select(2, lireBase(ns, "base des recettes")) == "pas encore relevé", "ni recette vue ni réserve")
  AzerothCommuneDB.recipes = vuesAvant
end

function M.connexion(ctx)
  local ns, cadreRec = ctx.ns, ctx.cadre
  -- Connexion : recettes connues relevées sans fenêtre (IsPlayerSpell, recettes déjà vues), pour un perso jamais passé par
  -- sa fenêtre de métier, et sauvegardées dans son perso. Puis la fenêtre s'ouvre : elle prime, sans rien perdre.
  local neuf, char0, run0 = { errors = {}, lots = {} }, ns.char, ns.run
  ns.char, ns.run = function() return neuf end, function(_, fn) fn(neuf) end
  AzerothCommuneDB.recipes[3310] = { profession = "Minage", name = "Fondre le thorium" } -- vue chez un autre perso
  -- La réserve du socle (#48) est interrogée aussi, même pour un objet qu'une recette vue fabrique déjà (9004 : la
  -- barre de fer, comme 3307) : le même relevé que quand Handshake la remettait.
  ns.recettesReserve = { [9001] = { 2840, 1, 1, "Minage", "Fondre le cuivre", { 2770, 1 }, 1 },
    [9004] = { 3575, 1, 1, "Minage", "Fondre le fer (autre)", { 2772, 1 }, 125 } }
  GetProfessions = function() return 1 end
  GetProfessionInfo = function() return "Minage", "icône", 150, 225 end
  IsPlayerSpell = function(id) return id == 3307 or id == 3310 or id == 9001 or id == 9004 end
  cadreRec.fn(cadreRec, "PLAYER_LOGIN")
  ns.recettesReserve = nil
  local mn = neuf.recipes and neuf.recipes.Minage
  assert(mn and mn.rank == 150 and mn.known[3307] == true and mn.known[3310] and not mn.known[3308], "relevé sans fenêtre sauvegardé")
  assert(mn.known[9001] and mn.known[9004], "relevé sans fenêtre : la réserve du socle interrogée")
  cadreRec.fn(cadreRec, "TRADE_SKILL_LIST_UPDATE")
  mn = neuf.recipes.Minage
  assert(mn.known[3307] == "optimal" and mn.rank == 140 and mn.scanned and not mn.known[3308], "la fenêtre prime")
  assert(mn.known[3310], "connue mais absente de la liste de la fenêtre : gardée")
  ns.char, ns.run = char0, run0
end

-- Sessions qui partagent les SavedVariables : ctx.session(nom, souscriptions), ctx.cadres() (les cadres de la dernière
-- session, par fichier), ctx.ac(commande), ctx.sortie() (ce que la dernière commande a dit), A (le GUID d'Alice).
function M.lots(ctx)
  local session, A, ac, sortie = ctx.session, ctx.A, ctx.ac, ctx.sortie
  local frames
  local function enSession(...) local gns, glib = session(...); frames = ctx.cadres() return gns, glib end
  local gns, glib = ctx.gns, nil
  frames = ctx.cadres()
  -- Recettes connues sous un nouveau build (64100) : la fenêtre d'un métier ne relève que ce métier. Une fenêtre qui ne
  -- relève rien (liste pas à jour, métier d'un autre) ne touche pas au lot ; le lot n'est plus périmé que quand chaque
  -- métier a été relevé sous ce build. Le relevé sans fenêtre note son lot à la fin.
  AzerothCommuneDB.souscriptions["recettes connues"] = os.time()
  local ca = AzerothCommuneDB.chars[A]
  ca.recipes = { Minage = { rank = 100, max = 150, known = {} }, Couture = { rank = 50, max = 75, known = {} } }
  ca.lots.recipes = { provenance = "relevé direct", build = 64000, date = "2026-11-01 12:00:00", perime = true }
  local lr = ca.lots.recipes
  local commerceS = frames.Recettes
  local function fenetre() commerceS.fn(commerceS, "TRADE_SKILL_LIST_UPDATE") end
  local function inchange(quoi)
    assert(ca.lots.recipes == lr and lr.perime and lr.build == 64000 and lr.date == "2026-11-01 12:00:00", quoi)
    assert(ca.errors.recipes == nil, tostring(ca.errors.recipes))
  end
  C_TradeSkillUI.GetProfessionInfoByRecipeID = function() return { professionName = "Forge" } end
  fenetre()
  inchange("liste pas à jour : rien de relevé, lot inchangé")
  C_TradeSkillUI.GetProfessionInfoByRecipeID, C_TradeSkillUI.IsTradeSkillLinked = nil, function() return true end
  fenetre()
  inchange("métier d'un autre : rien de relevé, lot inchangé")
  C_TradeSkillUI.IsTradeSkillLinked = nil
  fenetre()
  assert(ca.recipes.Minage.known[3307] and ca.recipes.Minage.build == 64100, "Minage relevé sous le nouveau build")
  inchange("un métier relevé, Couture encore d'avant : relevé partiel, lot toujours peut-être périmé")
  local base0 = C_TradeSkillUI.GetBaseProfessionInfo
  C_TradeSkillUI.GetBaseProfessionInfo = function() return { professionName = "Couture", skillLevel = 60, maxSkillLevel = 75 } end
  fenetre()
  C_TradeSkillUI.GetBaseProfessionInfo = base0
  assert(ca.lots.recipes.build == 64100 and not ca.lots.recipes.perime, "chaque métier relevé sous ce build : lot entier, plus périmé")
  local fini
  gns.releverRecettesSansFenetre = function(_, _, f) fini = f return true end
  ca.lots.recipes = nil
  commerceS.fn(commerceS, "PLAYER_LOGIN")
  assert(fini and ca.lots.recipes == nil, "relevé sans fenêtre en cours : lot pas encore noté")
  fini()
  assert(ca.lots.recipes and ca.lots.recipes.build == 64100, "relevé sans fenêtre fini : lot noté")
  print("Azeroth Commune : lot des recettes connues, par métier OK")

  -- Base des recettes (#48) : sans souscription, la fenêtre de métier n'en relève rien ; souscrite seule (sans « recettes
  -- connues »), elle relève les recettes vues, pas les recettes connues du perso. /ac la connaît.
  AzerothCommuneDB = { souscriptions = { inventaires = os.time() } }
  AzerothCommuneItems, AzerothCommuneMarket = nil, nil
  gns, glib = enSession("Alice")
  frames.Recettes.fn(frames.Recettes, "TRADE_SKILL_LIST_UPDATE")
  assert(not next(AzerothCommuneDB.recipes or {}), "aucune souscription : aucune recette relevée")
  assert(select(2, lireBase(gns, "base des recettes")) == "pas encore relevé", "rien de relevé pour la base des recettes")
  gns, glib = enSession("Alice", { "base des recettes" })
  frames.Recettes.fn(frames.Recettes, "TRADE_SKILL_LIST_UPDATE")
  assert(AzerothCommuneDB.recipes[3307] and AzerothCommuneDB.chars[A].recipes == nil, "base des recettes seule : les recettes vues, pas les connues")
  assert(lireBase(gns, "base des recettes")[3307].output == 3575, "lue par l'accesseur de la base")
  ac("souscriptions")
  assert(table.concat(sortie(), "\n"):find("base des recettes : souscrit le", 1, true), table.concat(sortie(), "\n"))
  print("Azeroth Commune : souscription à la base des recettes OK")
end

-- Les questions, par l'adapter de test (tests/adaptateur/socle.lua), dans la partie « questions » de check.lua : ctx = { AC, lib,
-- ns, jeu (l'état des bouchons du jeu), MOI, ALT, ALT2, AILLEURS (des GUID), guidDe (le UnitGUID du jeu), lien(id), noop,
-- dire(message) }.
function M.questions(ctx)
  local AC, lib, ns, jeu, lien, noop, dire, guidDe = ctx.AC, ctx.lib, ctx.ns, ctx.jeu, ctx.lien, ctx.noop, ctx.dire, ctx.guidDe
  local MOI, ALT, ALT2, AILLEURS = ctx.MOI, ctx.ALT, ctx.ALT2, ctx.AILLEURS
  -- Métiers : les deux relevés fusionnés (le meilleur rang, le plus grand plafond) ; connues sans difficulté, nil sans recette
  -- relevée. Relevés simulés : la fiche (connexion) puis la fenêtre du métier.
  AC.remettre()
  AC.evenement("PLAYER_LOGIN")
  C_TradeSkillUI = {
    GetBaseProfessionInfo = function() return { professionName = "Minage", skillLevel = 150, maxSkillLevel = 225 } end,
    GetAllRecipeIDs = function() return { 3307, 3308 } end,
    GetRecipeInfo = function(id) return { name = "Recette " .. id, learned = id == 3307, relativeDifficulty = 2 } end,
    GetRecipeSchematic = function(id) return { outputItemID = id + 268, quantityMin = 1, quantityMax = 1,
      reagentSlotSchematics = { { reagents = { { itemID = 2772 } }, quantityRequired = 1 } } } end,
  }
  AC.evenement("TRADE_SKILL_LIST_UPDATE")
  m = lib.Metiers()
  assert(m.Minage.rang == 150 and m.Minage.max == 225, "fenêtre (150) meilleure que la fiche (140) : 150")
  assert(m.Minage.connues[3307] == true and m.Minage.connues[3308] == nil, "connues : true, plus de difficulté")
  assert(m.Couture.rang == 60 and m.Couture.connues == nil, "métier sans recette relevée : connues nil")
  local rappels = {}
  assert(lib.QuandChange("Metiers", function(q) rappels[#rappels + 1] = q end), "QuandChange : la question nommée")
  jeu.metiers[1][2] = 160
  AC.evenement("SKILL_LINES_CHANGED") -- un gain de compétence : la fiche relue, signalée
  assert(lib.Metiers().Minage.rang == 160 and rappels[1] == "Metiers", "gain relu : le meilleur des deux, rappel")
  assert(lib.QuandChange("Inventaire", noop) == nil, "pas de rappel pour cette question : nil")
  -- L'adapter simule le relevé pour les tests d'un add-on (AC.signaler) : les mêmes rappels.
  AC.signaler("Metiers")
  assert(#rappels == 2 and rappels[2] == "Metiers" and not pcall(AC.signaler, "Inventaire"), "AC.signaler : les rappels de QuandChange")
  C_TradeSkillUI = nil
  -- Remplis : d'autres personnages, et qui sait fabriquer (le connecté d'abord, puis par nom).
  AC.remplir{ personnages = { [ALT] = { nom = "Durgan Bourselourde" }, [ALT2] = { nom = "Alice Dupont" } }, metiers = {
    [ALT] = { Forge = { rang = 50, max = 75, connues = { [2662] = true } } },
    [ALT2] = { Forge = { rang = 10, max = 75, connues = { [2662] = true } } },
    [MOI] = { Forge = { rang = 1, max = 75, connues = { [2662] = true } }, Minage = { rang = 30, max = 75 } } } }
  local qui = lib.QuiSaitFabriquer(2662)
  assert(#qui == 3 and qui[1] == MOI and qui[2] == ALT2 and qui[3] == ALT, "le connecté d'abord, puis par nom")
  assert(#lib.QuiSaitFabriquer(9999) == 0, "personne : {}")
  assert(lib.Metiers(ALT).Forge.rang == 50 and lib.Metiers(ALT).Forge.connues[2662] and lib.Metiers(MOI).Minage.connues == nil
    and lib.Metiers(AILLEURS) == nil, "métiers d'un autre ; jamais relevé : nil")
  -- Revue de #129 : un métier abandonné (recettes relevées, plus dans la fiche) n'est plus rendu.
  AzerothCommuneDB.chars[AILLEURS] = { professions = { { name = "Couture", rank = 10, max = 75 } },
    recipes = { Minage = { rank = 150, max = 150, known = { [1] = "optimal" } }, Couture = { rank = 5, max = 75, known = { [2] = true } } },
  }
  local ab = lib.Metiers(AILLEURS)
  assert(ab.Minage == nil and ab.Couture.rang == 10 and ab.Couture.connues[2], "métier abandonné : plus rendu")
  AzerothCommuneDB.chars[AILLEURS] = nil
  dire("métiers, qui sait fabriquer, QuandChange")

  -- Les deux bases rendues entières, en lecture seule par contrat : l'adapter signale toute modification.
  AC.remplir{ recettes = { [3308] = { profession = "Minage", name = "Fondre l'or", output = 3577, reagents = {} } },
    quetes = { [952] = { nom = "Bosquet des Anciens", zone = 148, prerequis_un = { 940 } } } }
  local base, quetes = lib.BaseDesRecettes(), lib.BaseDesQuetes()
  assert(base[3308].name == "Fondre l'or" and quetes[952].zone == 148, "les bases remplies")
  assert(pcall(AC.verifier), "rien de modifié : rien à dire")
  base, quetes = lib.BaseDesRecettes(), lib.BaseDesQuetes()
  base[3308].name = "touché"
  quetes[953] = { nom = "ajoutée" }
  local ok, err = pcall(AC.verifier)
  assert(not ok and err:find("base des recettes, 3308 modifiée", 1, true) and err:find("base des quêtes, 953 ajoutée", 1, true), tostring(err))
  assert(pcall(AC.verifier), "signalé une fois")
  -- Gardée jusqu'au prochain relevé qui la change (#129) : la même table ; la question souscrit aussi aux maîtres de métier.
  AC.remplir{ recettes = { [3308] = { profession = "Minage", name = "Fondre l'or", output = 3577, reagents = {} } } }
  AzerothCommuneDB.souscriptions = {}
  base = lib.BaseDesRecettes()
  assert(lib.BaseDesRecettes() == base and ns.souscrit("maîtres de métier"), "la même table ; souscrit aux maîtres de métier")
  AC.remplir{}
  assert(lib.BaseDesRecettes() == nil and lib.BaseDesQuetes() == nil, "rien de relevé, sans réserve : nil")
  dire("bases des recettes et des quêtes, lecture seule")

  -- Maîtres d'un métier, avec ce qu'ils enseignent : remplis, puis un maître relevé en jeu (fenêtre de maître simulée).
  AC.remplir{ maitres = { Forge = { { pnj = 5, nom = "Forgeron", carte = 1429, x = 41.8, y = 67, faction = "Alliance",
    services = { { nom = "Forge de compagnon", competence = 50, prix = 450, niveau = 10 },
      { nom = "Cuirasse en cuivre", competence = 10, prix = 100, objet = 2852 } } }, { pnj = 7, nom = "Grak" } } },
    recettes = { [2662] = { profession = "Forge", name = "Cuirasse en cuivre", output = 2852, reagents = {} } } }
  local f = lib.MaitresDuMetier("Forge")
  assert(#f == 2 and f[1].pnj == 5 and f[1].faction == "Alliance" and f[1].carte == 1429 and #f[1].services == 2
    and f[1].services[1].prix == 450 and f[1].services[1].competence == 50 and f[1].services[2].objet == 2852
    and f[2].services == nil, "maîtres et services ; un maître jamais relevé : services nil")
  assert(lib.MaitresDuMetier("Couture") == nil, "métier sans maître connu : nil")
  jeu.PNJ = "Creature-0-0-0-0-7-0"
  GetNumTrainerServices = function() return 1 end
  GetTrainerServiceInfo = function() return "Forge d'expert", "", "available" end
  GetTrainerServiceSkillReq = function() return "Forge", 125 end
  GetTrainerServiceCost = function() return 10000 end
  GetTrainerServiceLevelReq = function() return 20 end
  local avant = lib.BaseDesRecettes()
  assert(avant[2662].prix_maitre == 100 and avant[2662].level == 10, "la base des recettes : le prix et la compétence du maître")
  AC.evenement("TRAINER_SHOW")
  assert(lib.BaseDesRecettes() ~= avant and lib.BaseDesRecettes()[2662].prix_maitre == 100, "un maître relevé : la base refaite")
  local grak = lib.MaitresDuMetier("Forge")[2]
  assert(grak.pnj == 7 and grak.services[1].nom == "Forge d'expert" and grak.services[1].competence == 125
    and grak.services[1].prix == 10000 and grak.services[1].niveau == 20, "un maître relevé : ce qu'il enseigne")
  dire("maîtres d'un métier, avec leurs services")
end

-- La sonde des maîtres (#131), par l'adapter (ctx comme pour les questions) : le premier service lu a un nom, une catégorie et
-- un prix ; une réponse inattendue la met au rouge, avec un seul avertissement, et le maître est relevé tel quel.
function M.sondesReleves(ctx)
  local AC, lib, ns, jeu, dire = ctx.AC, ctx.lib, ctx.ns, ctx.jeu, ctx.dire
  local dits, print0 = {}, print
  print = function(m) dits[#dits + 1] = m end
  AC.remplir{}
  jeu.PNJ = "Creature-0-0-0-0-7-0"
  local service = { "Forge d'expert", "", "available" }
  GetNumTrainerServices = function() return 1 end
  GetTrainerServiceInfo = function() return unpack(service) end
  GetTrainerServiceSkillReq = function() return "Forge", 125 end
  GetTrainerServiceCost = function() return 10000 end
  GetTrainerServiceLevelReq = function() return 20 end
  ns.sondes["maîtres"] = nil
  assert(lib.RelancerSondes()["maîtres"].etat == "pas encore vue", "fenêtre de maître : pas relancée")
  AC.evenement("TRAINER_SHOW")
  assert(lib.Sondes()["maîtres"].etat == "vert", "maîtres : verte")
  -- Un en-tête en tête de liste (catégorie « header », sans prix) : la sonde lit le premier service.
  GetNumTrainerServices = function() return 2 end
  GetTrainerServiceInfo = function(i) if i == 1 then return "Forge", nil, "header" end return unpack(service) end
  GetTrainerServiceCost = function(i) if i == 2 then return 10000 end end
  ns.sondes["maîtres"] = nil
  AC.evenement("TRAINER_SHOW")
  assert(lib.Sondes()["maîtres"].etat == "vert", "un en-tête d'abord : pas rouge")
  GetNumTrainerServices, GetTrainerServiceCost = function() return 1 end, function() return 10000 end
  GetTrainerServiceInfo = function() return unpack(service) end
  -- La forme de Forever (vue en jeu le 05/12/2026) : nom, catégorie, icône, niveau ; un en-tête est sauté.
  GetNumTrainerServices = function() return 2 end
  GetTrainerServiceInfo = function(i) if i == 1 then return "Couture", "header", 0, 0 end return "Couture d'apprenti", "available", 136249, 1 end
  ns.sondes["maîtres"] = nil
  AC.evenement("TRAINER_SHOW")
  local sv = AzerothCommuneDB.trainers[7].services
  assert(lib.Sondes()["maîtres"].etat == "vert" and #sv == 1 and sv[1].name == "Couture d'apprenti" and sv[1].category == "available"
    and sv[1].rank == nil, "forme de Forever : verte, en-tête sauté, catégorie lue")
  GetNumTrainerServices = function() return 1 end
  GetTrainerServiceInfo = function() return unpack(service) end
  service = { nil, "", "available" } -- plus de nom
  AC.evenement("TRAINER_SHOW")
  AC.evenement("TRAINER_UPDATE")
  local n = 0
  for _, m in ipairs(dits) do if m:find("(maîtres :", 1, true) then n = n + 1 end end
  assert(lib.Sondes()["maîtres"].etat == "rouge" and n == 1, "service sans nom : rouge, un seul avertissement")
  assert(AzerothCommuneDB.errors.trainer == nil and #AzerothCommuneDB.trainers[7].services == 0, "relevé tel quel (rien de lisible)")
  GetNumTrainerServices, GetTrainerServiceInfo, GetTrainerServiceSkillReq, GetTrainerServiceCost, GetTrainerServiceLevelReq = nil, nil, nil, nil, nil
  jeu.PNJ, print = nil, print0
  AC.remettre()
  dire("sonde des maîtres")
end

return M
