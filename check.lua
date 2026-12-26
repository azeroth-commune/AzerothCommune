-- Vérification hors jeu (non chargée par le TOC) : luajit AzerothCommune/check.lua, depuis le dossier des add-ons.
-- Juste assez de l'API WoW pour le socle. Deux parties : l'API publique (AzerothCommune.lua, HV.lua, Interface.lua,
-- Capture.lua, Regroupement.lua, et les modules un à un), puis la base (le socle entier : l'ex-GameData).
-- Avec des dossiers en arguments (luajit AzerothCommune/check.lua Handshake Negoce BeAGoodPal/BeAGoodPal …), vérifie aussi
-- que leurs fichiers chargés n'appellent plus LibStub("LibCommune-1.0") ni GameDataAPI (ADR 0002).
-- Les questions (#128) sont vérifiées à la fin, par l'adapter de test, dans un interpréteur remis aux globaux d'ici.
-- Les tests de chaque module du socle (#131) sont dans check/<Module>.lua, hors de la TOC et du zip : le fichier rend ses
-- phases, function(ctx), lancées ici à leur place dans le déroulé (ctx : ce que la phase lit du déroulé : espace de noms privé,
-- global, bouchons partagés). Chaque fichier de check/ est lancé (vérifié à la fin).
MODULES_TESTES = {} -- [module] = ses phases ; [phases] = { [phase] = true } : celles lancées
function lancerModule(nom, phase, ctx)
  local m = MODULES_TESTES[nom]
  if not m then
    m = assert(loadfile("AzerothCommune/check/" .. nom .. ".lua"))()
    MODULES_TESTES[nom], MODULES_TESTES[m] = m, {}
  end
  assert(m[phase], "check/" .. nom .. ".lua : pas de phase " .. phase)(ctx)
  MODULES_TESTES[m][phase] = true
end

-- ponytail: un global et pas une locale : le fichier a atteint ses 200 locales.
GLOBAUX_DU_CHECK = {}
for k, v in pairs(_G) do GLOBAUX_DU_CHECK[k] = v end

-- Les fichiers .lua que charge la TOC d'un add-on (dossier/dossier.toc, la règle du jeu).
-- ponytail: lignes de la TOC seulement ; un .lua inclus par un .xml n'est pas vu (aucun de nos add-ons n'en a).
local function fichiersCharges(dossier)
  local toc = assert(io.open(dossier .. "/" .. dossier:match("[^/]+$") .. ".toc"), "pas de TOC : " .. dossier)
  local t = {}
  for ligne in toc:lines() do
    ligne = ligne:gsub("\r$", ""):match("^%s*(.-)%s*$")
    if ligne:match("%.lua$") and not ligne:match("^#") then t[#t + 1] = dossier .. "/" .. ligne:gsub("\\", "/") end
  end
  toc:close()
  return t
end
-- Rend la liste des « fichier : texte » trouvés tels quels dans le code (commentaires ôtés) des fichiers chargés de dossier (un
-- fichier absent est sauté : VendorData.lua, généré, peut manquer).
local function appelsInterdits(dossier, textes)
  local trouves = {}
  for _, f in ipairs(fichiersCharges(dossier)) do
    local h = io.open(f)
    if h then
      local code = h:read("*a"):gsub("%-%-[^\n]*", "")
      h:close()
      for _, m in ipairs(textes) do if code:find(m, 1, true) then trouves[#trouves + 1] = f .. " : " .. m end end
    end
  end
  return trouves
end
-- Le socle : ni LibStub, ni GameDataAPI, ni MINOR ou VERSION par fichier, ni les emplacements que Handshake remplissait.
-- Ni aucun global d'un consommateur (#48 : le socle porte lui-même la réserve des recettes, plus rien ne lui est remis) ; « Diagnostic » est aussi
-- le libellé d'un export du socle, pas cherché.
local interdits = appelsInterdits("AzerothCommune", { "LibStub", "GameDataAPI", "MINOR", "local VERSION", "lib.versions",
  "costCommand", "openCraftWindow", "SLASH_GAMEDATA", "GameDataDB", "GameDataItems", "GameDataMarket",
  "Handshake", "Negoce", "BeAGoodPal", "GameContext", "Compagnie" })
assert(#interdits == 0, "dans le socle : " .. table.concat(interdits, ", "))
assert(#fichiersCharges("AzerothCommune") == 22, "les fichiers des deux, dans une seule TOC (le carnet, les modules, #131, et la réserve des recettes, #48, le catalogue des objets, #52, la réserve des quêtes, #43, l'état de combat, #98, le retour des joueurs, l'Arbre, #108, QuestieDB en direct, #111, les achats de l'HV, #116, les lettres envoyées, #119, les questions, #128)")
local nos = {}
for _, dossier in ipairs(arg or {}) do
  for _, x in ipairs(appelsInterdits(dossier, { 'LibStub("LibCommune-1.0"', "GameDataAPI" })) do nos[#nos + 1] = x end
end
assert(#nos == 0, "encore la lib ou GameData dans nos add-ons : " .. table.concat(nos, ", "))
print("Azeroth Commune : ni LibStub ni GameDataAPI dans les fichiers chargés" .. (#(arg or {}) > 0 and (" (socle et " .. table.concat(arg, ", ") .. ")") or "") .. " OK")

-- Architecture (#129, ADR 0005 de l'atelier) : aucun add-on voisin (les dossiers d'à côté, là d'où luajit est lancé, le socle
-- excepté) ne nomme un nom retiré du global, ni les SavedVariables du socle. Un nom retiré compte quand il suit le global ou
-- l'un de ses alias dans le fichier (local AC = AzerothCommune) : « AC:Lire(… », pas le libellé « Lire » d'un bouton ;
-- commentaires ôtés. Pas lus : les check.lua (leurs propres tests d'architecture nomment ces noms) et les scénarios de
-- Diagnostic (DiagnosticScenarios.lua, écrit par tools/scenarios.py : un scénario observe le socle en jeu).
do
  local RETIRES = { "Lire", "Souscrire", "PrixMarchands", "QuandReleve", "RetenirObjet", "types", "provenances", "Signaler",
    "MaisonHV", "Build", "DeclarerSonde", "Sonder", "EstBanque", "Fusionner", "TrierLignes", "JsonSur", "EXPORT_N",
    "EXPORT_PAGE_BYTES", "NePlusSuivre", "ScanHVEnAttente", "fournisseurs", "ChampsARelever", "LireParFournisseurs",
    "ReleverRecettes", "RangerRecettes", "ReleverRecettesSansFenetre" }
  local function nommes(code) -- les noms retirés et les SavedVariables du socle que nomme ce code
    code = code:gsub("%-%-[^\n]*", "")
    local alias, out = { AzerothCommune = true }, {}
    for a in code:gmatch("local%s+([%a_][%w_]*)[%w_,%s]*=%s*AzerothCommune%f[^%w_]") do alias[a] = true end
    for a in pairs(alias) do
      for _, n in ipairs(RETIRES) do
        if code:find("%f[%w_]" .. a .. "%s*[.:]%s*" .. n .. "%f[^%w_]") then out[#out + 1] = a .. "." .. n end
      end
    end
    for _, sv in ipairs({ "AzerothCommuneDB", "AzerothCommuneItems", "AzerothCommuneMarket" }) do
      if code:find(sv .. "%f[^%w_]") then out[#out + 1] = sv end
    end
    return out
  end
  local exemple = nommes("local AC, M = AzerothCommune, {}\nAC:Lire(\"objets\") -- AC.Souscrire\nlocal t = { \"Lire\", x.Build }\n"
    .. "f(AzerothCommuneDB)")
  assert(#exemple == 2 and exemple[1] == "AC.Lire" and exemple[2] == "AzerothCommuneDB", table.concat(exemple, ", "))
  local trouves, lus = {}, 0
  local liste = io.popen("find . -mindepth 2 -name '*.lua' -not -path '*/.*/*' -not -path './AzerothCommune/*'")
  for f in liste:lines() do
    local nom = f:match("[^/]+$")
    if nom ~= "check.lua" and nom ~= "DiagnosticScenarios.lua" then
      local h = io.open(f)
      lus = lus + 1
      for _, n in ipairs(nommes(h:read("*a"))) do trouves[#trouves + 1] = f:sub(3) .. " : " .. n end
      h:close()
    end
  end
  liste:close()
  assert(#trouves == 0, "un add-on voisin nomme un nom retiré du socle ou ses SavedVariables : " .. table.concat(trouves, ", "))
  print(("Azeroth Commune : aucun add-on voisin ne nomme un nom retiré ni les SavedVariables du socle (%d fichiers) OK"):format(lus))
end

local noop = function() end
local cadres = {}
CreateFrame = function()
  local f = { RegisterEvent = noop }
  f.SetScript = function(self, _, fn) self.onEvent = fn end
  cadres[#cadres + 1] = f
  return f
end
C_Timer = { After = function(_, fn) fn() end } -- le relevé différé part tout de suite dans le test
UnitName = function() return "Belegard", "Marteaudefer" end
GetRealmName, GetNormalizedRealmName = nil, nil -- le build 71037 les rend vides : le socle ne s'en sert plus (#35)
GetBuildInfo = function() return "1.16.1", "64000", "Nov 1 2026", 11601 end
date = os.date
-- Un personnage est identifié par son GUID (LibCommune#19) : persos est rangé par GUID.
-- Numéro de serveur 6942, celui de nos quatre personnages en jeu (21/11/2026).
local MOI, ALT = "Player-6942-0000BE1E", "Player-6942-00000A17"
UnitGUID = function(u) if u == "player" then return MOI end end

-- L'espace de noms privé de l'add-on (le 2e argument que le jeu passe à chaque fichier). Dans cette partie, la base n'est
-- pas chargée : fausseBase(lire, personnage) y pose ses accesseurs privés, ns.lire[type] (ceux de lire ; les autres ne
-- rendent rien : rien de relevé) et ns.personnage.
local ns = {}
local function charger(f) assert(loadfile("AzerothCommune/" .. f .. ".lua"))("AzerothCommune", ns) end
local function fausseBase(lire, personnage)
  ns.lire = setmetatable(lire or {}, { __index = function() return noop end })
  ns.personnage = personnage or noop
end
charger("AzerothCommune")
local cadre = cadres[#cadres] -- celui d'AzerothCommune.lua : connexion, fin du combat
charger("Personnage")
charger("Recettes")
cadres.recettes = cadres[#cadres] -- celui de Recettes.lua : fenêtres de métier, maîtres, fin du combat
charger("HV")
local lib = AzerothCommune
UnitFactionGroup = function() return "Alliance" end
-- Sondes (#30), avant tout relevé : chacune « pas encore vue ».
local IDENTITE = { "royaume", "maison de l'HV", "GUID", "nom", "faction", "build" }
for _, nom in ipairs({ "emplacements d'un conteneur", "objet d'un conteneur", "recettes", "prix Auctionator",
  "prix TSM", "prix AuctionDB", unpack(IDENTITE) }) do
  assert(lib.Sondes()[nom] and lib.Sondes()[nom].etat == "pas encore vue", "jamais vérifiée : " .. nom)
end

lancerModule("Personnage", "personnage", { lib = lib, fausseBase = fausseBase, MOI = MOI, ALT = ALT })

-- Royaume (#35) : le numéro de serveur du GUID du personnage, « 6942 » ; maison de l'HV « 6942-Alliance ». Rien n'est
-- deviné : GetRealmName et GetNormalizedRealmName (vides depuis le build 71037) ne sont plus appelés.
assert(lib.Royaume() == "6942" and lib.Sondes().royaume.etat == "vert", "royaume : le numéro de serveur du GUID")
assert(ns.maisonHV() == "6942-Alliance" and lib.Sondes()["maison de l'HV"].etat == "vert", "maison de l'HV")
assert(lib.RoyaumeNormalise == nil and lib.Sondes()["royaume normalisé"] == nil, "plus de royaume normalisé")
-- Sondes (#30) : un GUID au numéro 0 (ou pas de GUID) est une réponse inattendue. La sonde est rouge, avec la valeur
-- reçue et le build ; un seul avertissement par session ; la valeur rendue ne change pas (pas de refus, pas de secours).
local dits, vraiPrint = {}, print
print = function(m) dits[#dits + 1] = m end
local buildAvant = GetBuildInfo
GetBuildInfo = function() return "1.16.1", "71037", "Nov 21 2026", 11601 end
ns.buildLu = nil -- une mise à jour du jeu : le build de la session est relu
UnitGUID = function(u) if u == "player" then return "Player-0-0000BE1E" end end
assert(lib.Royaume() == "0", "valeur rendue inchangée : 0")
local s = lib.Sondes().royaume
assert(s.etat == "rouge" and s.valeur == "0" and s.build == "71037" and s.heure:match("^%d%d:%d%d:%d%d$"), "rouge, valeur et build")
assert(#dits == 1 and dits[1]:find("^Azeroth Commune : ") and dits[1]:find("royaume", 1, true) and dits[1]:find("71037"),
  "un avertissement qui nomme la sonde et le build : " .. tostring(dits[1]))
lib.Royaume()
assert(#dits == 1, "deux relevés de suite : un seul avertissement")
assert(ns.maisonHV() == "0-Alliance" and lib.Sondes()["maison de l'HV"].etat == "rouge", "maison au numéro 0 : telle quelle, rouge")
UnitGUID = function() return nil end
assert(lib.Royaume() == nil and lib.Sondes().royaume.etat == "rouge", "sans GUID : pas de royaume, rouge")
assert(ns.maisonHV() == nil, "sans royaume : pas de maison")
UnitGUID = function(u) if u == "player" then return MOI end end
assert(lib.Royaume() == "6942" and lib.Sondes().royaume.etat == "vert", "le GUID revient : verte")
assert(lib.Faction() == "Alliance" and ns.build() == 71037 and lib.Personnage().guid == MOI, "faction, build, GUID")
for _, nom in ipairs({ "faction", "build", "GUID", "nom" }) do assert(lib.Sondes()[nom].etat == "vert", "verte : " .. nom) end
assert(lib.Sondes().nom.valeur[1] == "Belegard" and lib.Sondes().nom.valeur[2] == "Marteaudefer", "nom : les deux retours gardés")
UnitFactionGroup = function() return nil end
assert(ns.maisonHV() == nil and lib.Sondes().faction.etat == "rouge", "faction inconnue : pas de maison, faction rouge")
UnitFactionGroup = function() return "Alliance" end
UnitName = function() return "Belegard" end
assert(lib.Personnage().nom == "Belegard" and lib.Sondes().nom.etat == "rouge", "sans nom de famille : rouge, nom inchangé")
UnitName = function() return "Belegard", "Marteaudefer" end
-- Relancer : les relevés sans contexte refaits, sans rien rendre de plus à l'appelant que l'état des sondes.
local etat = lib.RelancerSondes()
for _, nom in ipairs(IDENTITE) do assert(etat[nom].etat == "vert", "relancée verte : " .. nom .. " " .. tostring(etat[nom].valeur)) end
assert(#dits == 4, "un avertissement par sonde rouge (royaume, maison, faction, nom) : " .. #dits)
print = vraiPrint
GetBuildInfo = buildAvant
ns.buildLu = nil
print("Azeroth Commune : sondes, royaume vide OK")

local d, raison
-- Lot mixte : pour chaque clé, la provenance la plus fiable gagne ; une ligne d'une autre provenance porte la sienne.
local vu, base = { [1] = { price = 90 } }, { [1] = { price = 100 }, [2] = { price = 50 } }
local autre = { [2] = { price = 60 }, [3] = { price = 70 } }
local mixte, tete = ns.fusionner({ { donnees = base, provenance = "source externe" }, { donnees = autre, provenance = "autre add-on" },
  { donnees = vu, provenance = "relevé direct" } })
assert(tete == "relevé direct" and mixte[1] == vu[1] and mixte[1].provenance == nil, "vu en jeu > base externe")
assert(mixte[2].price == 60 and mixte[2].provenance == "autre add-on", "autre add-on > source externe")
assert(mixte[3].provenance == "autre add-on" and base[2].provenance == nil, "les sources ne sont pas touchées")
mixte, tete = ns.fusionner({ { donnees = {}, provenance = "relevé direct" }, { donnees = base, provenance = "source externe" } })
assert(tete == "source externe" and mixte[2].provenance == nil, "une seule source avec des données : c'est la provenance du lot")
local sources = { { donnees = { [1] = { x = "inconnue" } }, provenance = "rumeur" }, { donnees = base, provenance = "source externe" },
  { donnees = vu, provenance = "relevé direct" } }
mixte, tete = ns.fusionner(sources)
assert(sources[1].provenance == "rumeur" and sources[3].provenance == "relevé direct", "le tableau des sources de l'appelant n'est pas trié")
assert(tete == "relevé direct" and mixte[1] == vu[1], "provenance inconnue : classée en dernier, sans erreur")
mixte, tete = ns.fusionner({ { donnees = { [9] = { x = 1 } }, provenance = "rumeur" } })
assert(tete == "rumeur" and mixte[9].x == 1, "seule source, provenance inconnue")
print("Azeroth Commune : lot mixte, la provenance la plus fiable gagne OK")

lancerModule("Personnage", "sacs", { ns = ns, lib = lib })

lancerModule("HV", "fournisseurs", { ns = ns, lib = lib, fausseBase = fausseBase })

-- Signal « type relevé à nouveau » (#14) : rappels par type (posés par AC.QuandChange, AzerothCommune.lua), appelés par le relevé
-- lui-même (le scan de l'HV : plus bas, avec la base) ; un rappel qui plante ne prive pas les autres.
local erreurs, recus = {}, {}
geterrorhandler = function() return function(e) erreurs[#erreurs + 1] = e end end
ns.rappels["cours de l'HV"] = { function() error("rappel cassé") end, function(t) recus[#recus + 1] = t end }
ns.sondes.build.etat = nil
cadre.onEvent(cadre, "PLAYER_LOGIN")
assert(lib.Sondes().build.etat == "vert", "sondes relancées à la connexion")
ns.signalerReleve("cours de l'HV")
assert(#recus == 1 and recus[1] == "cours de l'HV" and #erreurs == 1, "rappels appelés, erreur rendue au jeu")
ns.rappels["cours de l'HV"] = nil
print("Azeroth Commune : signal « type relevé à nouveau » OK")

lancerModule("Recettes", "sansFenetre", { ns = ns, lib = lib, cadre = cadres.recettes })

---------------------------------------------------------------------------------------------------
-- Outils communs (Interface.lua, Capture.lua) : tri des tableaux, montants, noms d'objets, pages et grilles d'export.
charger("Interface")
charger("Objets")
charger("Capture")

-- Tri : par colonne, cases vides toujours en bas, égalités dans l'ordre d'arrivée.
local cols = { { key = "h", get = function(r) return r.h end }, { key = "n", get = function(r) return r.n end } }
local rows = { { n = "b", h = 5 }, { n = "a" }, { n = "c", h = 9 }, { n = "d", h = 5 } }
ns.trierLignes(rows, cols, { key = "h", desc = true })
assert(rows[1].n == "c" and rows[2].n == "b" and rows[3].n == "d" and rows[4].n == "a", "décroissant, vide en bas")
ns.trierLignes(rows, cols, { key = "h", desc = false })
assert(rows[1].n == "b" and rows[2].n == "d" and rows[3].n == "c" and rows[4].n == "a", "croissant, vide toujours en bas")
ns.trierLignes(rows, cols, { key = "n", desc = false })
assert(rows[1].n == "a" and rows[4].n == "d")
assert(ns.trierLignes(rows, cols, { key = "inconnue" })[1].n == "a", "colonne inconnue : ordre gardé")
print("Azeroth Commune : tri des tableaux OK")

-- L'Arbre (Arbre.lua, #108) : le placement seul, sans cadre. Deux bandes : x (racine A, A → B → C et A → C qui saute
-- l'étage 1 ; A → D, B → D), y (racine E, E → F) ; un lien de bande à bande, F → C.
charger("Arbre")
do
  local function case(key, band, index) return { key = key, band = band, index = index } end
  local A, B, C, D, E, F = case("A", "x", 1), case("B", "x"), case("C", "x"), case("D", "x"), case("E", "y", 2), case("F", "y")
  local cases = { A, B, C, D, E, F }
  local liens = { { from = A, to = B }, { from = B, to = C }, { from = A, to = C }, { from = A, to = D }, { from = B, to = D },
    { from = E, to = F }, { from = F, to = C } }
  local g = lib.PlacerArbre(cases, liens, { { key = "x", title = "X" }, { key = "y", title = "Y" } })
  local d = g.dims
  assert(d.hauteur == 42 and d.relais == 10 and d.entreBandes == 34, "tailles par défaut : celles de l'arbre de Composants")
  assert(A.col == 0 and E.col == 0 and B.col == 1 and F.col == 1 and C.col == 2 and D.col == 2 and g.cols == 3, "étages")
  for _, e in ipairs(liens) do assert(e.to.col > e.from.col, "une case à droite de ses parents : " .. e.from.key .. e.to.key) end
  -- A → C passe par un relais à l'étage 1, dans la bande de A, qu'aucune case de l'étage ne recouvre.
  local saut = liens[3]
  assert(#saut.path == 3 and saut.path[2].kind == "relay" and saut.path[2].col == 1 and saut.path[2].band == "x", "relais")
  assert(saut.first == saut.path[2] and saut.last == saut.path[2] and liens[1].first == B, "first, last")
  local function haut(n) return n.kind == "relay" and d.relais or d.hauteur end
  for _, n in ipairs(g.all) do -- rien ne se chevauche dans un étage, relais compris
    for _, m in ipairs(g.all) do
      assert(n == m or n.col ~= m.col or n.y + haut(n) <= m.y or m.y + haut(m) <= n.y, "chevauchement " .. n.key .. " " .. m.key)
    end
  end
  -- Bandes empilées dans l'ordre, sans se mêler : tout x au-dessus de tout y, l'écart entre les deux ; la hauteur rendue.
  local bas = { x = -math.huge, y = -math.huge }
  local dessus = { x = math.huge, y = math.huge }
  for _, n in ipairs(g.all) do bas[n.band], dessus[n.band] = math.max(bas[n.band], n.y + haut(n)), math.min(dessus[n.band], n.y) end
  assert(dessus.x == 0 and dessus.y - bas.x == d.entreBandes and g.height == bas.y, "bandes empilées, hauteur " .. g.height)
  -- Sans bandes : une seule ; les racines dans l'ordre de leur rang.
  local R1, R2 = case("R1", nil, 2), case("R2", nil, 1)
  g = lib.PlacerArbre({ R1, R2 }, {})
  assert(R2.y == 0 and R1.y == d.hauteur + d.ecart and g.height == 2 * d.hauteur + d.ecart, "racines par rang")
  -- Tailles de l'add-on.
  g = lib.PlacerArbre({ case("S", nil, 1), case("T", nil, 2) }, {}, nil, { hauteur = 20, ecart = 2 })
  assert(g.height == 42 and g.dims.relais == 10, "dims de l'add-on, défauts pour le reste")
end
print("Azeroth Commune : placement de l'arbre OK")

-- Montants : arrondis, version courte (pc oubliés au-delà d'1 po, pa au-delà de 100 po), signée.
GetCoinTextureString = function(c, taille) return c .. (taille and ("@" .. taille) or "") end
assert(lib.Argent(1234.6) == "1235" and lib.Argent(nil) == "?")
assert(lib.ArgentCourt(nil) == "–" and lib.ArgentCourt(0.2) == "0" and lib.ArgentCourt(9999) == "9999@10")
assert(lib.ArgentCourt(12345) == "12300@10" and lib.ArgentCourt(-1234567) == "1230000@10", "arrondis : " .. lib.ArgentCourt(12345))
assert(lib.ArgentSigne(150) == "|cff59cc73+150@10|r" and lib.ArgentSigne(-150) == "|cffe64d4d-150@10|r" and lib.ArgentSigne(nil) == "–")
C_CurrencyInfo = { GetCoinTextureString = function(c) return "moderne " .. c end }
assert(lib.Argent(5) == "moderne 5", "l'API moderne d'abord")
C_CurrencyInfo = nil
print("Azeroth Commune : montants OK")

lancerModule("Objets", "noms", { ns = ns, lib = lib, cadres = cadres, fausseBase = fausseBase })

lancerModule("Objets", "recherche", { ns = ns, lib = lib })

-- Export : pages (en-tête + morceau), grille de couleurs, et retour grille -> octets -> donnée, comme le décodeur.
local N = ns.EXPORT_N
local data = {}
for i = 1, ns.EXPORT_PAGE_BYTES * 2 + 77 do data[i] = string.char((i * 37 + math.floor(i / 7)) % 256) end
data = table.concat(data)
local pages = lib.PagesExport(data, 4242)
assert(#pages == 3 and pages[1]:sub(1, 4) == "BGP1", "3 pages")
local relu = {}
for p, page in ipairs(pages) do
  local g = lib.GrilleExport(page)
  assert(#g == N * N)
  for c = 0, N - 1 do assert(g[c + 1] == (c % 2 == 0 and 0 or 7), "damier de la ligne 0") end
  for c = 1, N - 2 do assert(g[(N - 1) * N + c + 1] == c % 8, "palette de la dernière ligne") end
  local bits, octets, acc, n = {}, {}, 0, 0
  for r = 1, N - 2 do for c = 1, N - 2 do bits[#bits + 1] = g[r * N + c + 1] end end
  for _, s in ipairs(bits) do
    acc, n = acc * 8 + s, n + 3
    if n >= 8 then n = n - 8; local d = 2 ^ n; octets[#octets + 1] = string.char(math.floor(acc / d)); acc = acc % d end
  end
  local b = table.concat(octets)
  local function u16(i) return b:byte(i) * 256 + b:byte(i + 1) end
  assert(b:sub(1, 4) == "BGP1" and u16(5) * 65536 + u16(7) == 4242 and u16(9) == p and u16(11) == #pages, "en-tête page " .. p)
  local chunk = b:sub(17, 16 + u16(13))
  local somme = 0
  for i = 1, #chunk do somme = (somme + chunk:byte(i)) % 65536 end
  assert(somme == u16(15), "somme de contrôle page " .. p)
  relu[p] = chunk
end
assert(table.concat(relu) == data, "aller-retour de l'export")
local trou = ns.jsonSur({ [0] = "a", [5] = { 1, 2 }, liste = { "x", "y" } })
assert(trou["0"] == "a" and trou["5"][2] == 2 and trou.liste[2] == "y", "clés numériques à trous en texte, listes gardées")
local boucle = {}
boucle.moi = boucle
assert(ns.jsonSur(boucle).moi == nil, "boucle coupée")
print("Azeroth Commune : pages et grilles d'export OK")

---------------------------------------------------------------------------------------------------
-- Regroupement (Regroupement.lua, LibCommune#3) : un seul bouton de minicarte, une seule entrée des options, une
-- sous-page par add-on ; seul, un add-on n'a qu'un bouton et une entrée. Cadres factices : toute méthode existe.
local function regroupement()
  local etat = { boutons = {}, categories = {}, sous = {}, inscrites = 0, ouvertes = {}, menus = {} }
  local cadresR = {}
  local function cadre(nom)
    local f = { scripts = {}, points = {} }
    setmetatable(f, { __index = function() return noop end })
    f.SetScript = function(self, quoi, fn) self.scripts[quoi] = fn end
    f.SetPoint = function(self, ...) self.points = { ... } end
    f.CreateTexture = function() return cadre() end
    f.CreateFontString = function() local t = cadre(); t.SetText = function(s, x) s.texte = x end; return t end
    f.SetTexture = function(self, t) self.texture = t end
    if nom then _G[nom] = f end
    return f
  end
  CreateFrame = function(_, nom)
    local f = cadre(nom)
    cadresR[#cadresR + 1] = f
    if nom == "AzerothCommuneMinimapButton" then etat.boutons[#etat.boutons + 1] = f end
    return f
  end
  Minimap = cadre()
  Minimap.GetWidth = function() return 140 end
  Minimap.GetCenter = function() return 500, 500 end
  Minimap.GetEffectiveScale = function() return 1 end
  GameTooltip = cadre()
  local connecte = false
  IsLoggedIn = function() return connecte end
  C_AddOns = { GetAddOnMetadata = function(d, k) return k == "Notes" and ("notes de " .. d) or nil end }
  local id = 0
  local function categorie(page, nom) id = id + 1; return { page = page, nom = nom, GetID = function() return "cat" .. id end } end
  Settings = {
    RegisterCanvasLayoutCategory = function(page, nom) local c = categorie(page, nom); etat.categories[#etat.categories + 1] = c; return c end,
    RegisterAddOnCategory = function() etat.inscrites = etat.inscrites + 1 end,
    RegisterCanvasLayoutSubcategory = function(parent, page, nom)
      local c = categorie(page, nom); c.parent = parent; etat.sous[#etat.sous + 1] = c; return c
    end,
    OpenToCategory = function(i) etat.ouvertes[#etat.ouvertes + 1] = i end,
  }
  MenuUtil = { CreateContextMenu = function(_, gen)
    local m = {}
    local menu = { CreateTitle = function(_, t) m[#m + 1] = { titre = t } end, CreateDivider = noop,
      CreateButton = function(_, t, fn) m[#m + 1] = { t, fn } end }
    gen(nil, menu)
    etat.menus[#etat.menus + 1] = m
  end }
  local n = #cadresR
  charger("Regroupement")
  local cadreR = cadresR[n + 1] -- le cadre de Regroupement.lua, privé : le seul créé à son chargement
  local function connexion()
    connecte = true
    cadreR.scripts.OnEvent(cadreR, "PLAYER_LOGIN")
  end
  return etat, connexion
end

-- Deux add-ons (Compagnie puis Handshake, dans l'ordre de chargement) : rien avant l'entrée en jeu, puis un bouton,
-- une entrée « Azeroth Commune » (la page du socle), deux sous-pages dans l'ordre d'arrivée.
CompagnieDB, HandshakeDB = { minimap_angle = 90 }, {}
local ouverts = {}
ns.lignesSouscriptions = function() return { "inventaires : souscrit le 2026-11-21, relevé", "objets : aucune souscription" } end
local etat, connexion = regroupement()
local cp = { nom = "Compagnie", dossier = "Compagnie", icone = "icone-cp", ouvrir = function() ouverts[#ouverts + 1] = "cp" end,
  store = function() return CompagnieDB end }
local reglagesFaits = 0
local hs = { nom = "Handshake", dossier = "Handshake", icone = "icone-hs", ouvrir = function() ouverts[#ouverts + 1] = "hs" end,
  store = function() return HandshakeDB end, reglages = function(page, ancre) reglagesFaits = reglagesFaits + 1; assert(page and ancre) end }
lib.Regrouper(cp)
lib.Regrouper(hs)
assert(#etat.boutons == 0 and #etat.categories == 0, "rien de construit avant l'entrée en jeu")
connexion()
assert(#etat.boutons == 1 and #etat.categories == 1 and etat.inscrites == 1, "un bouton, une entrée")
assert(etat.categories[1].nom == "Azeroth Commune", etat.categories[1].nom)
assert(#etat.sous == 2 and etat.sous[1].nom == "Compagnie" and etat.sous[2].nom == "Handshake", "une sous-page par add-on, dans l'ordre")
assert(etat.sous[1].parent == etat.categories[1] and cp.categorie == etat.sous[1], "sous Azeroth Commune")
assert(reglagesFaits == 1, "les réglages de l'add-on posés une fois sur sa page")
-- La page du socle : les souscriptions et l'état des données relevées (ce que dit /ac souscriptions).
local texteSouscriptions = etat.categories[1].page.souscriptions.texte
assert(next(etat.categories[1].page.scripts) == nil, "page du socle : ni OnShow ni OnRefresh, aucun code à l'ouverture")
assert(texteSouscriptions == "inventaires : souscrit le 2026-11-21, relevé\nobjets : aucune souscription", tostring(texteSouscriptions))
local bouton = etat.boutons[1]
assert(bouton.icone.texture ~= "icone-cp", "plusieurs add-ons : l'icône commune")
-- Position : l'angle d'avant (CompagnieDB.minimap_angle = 90°) est gardé ; glisser l'écrit chez chaque add-on.
assert(math.abs(bouton.points[4]) < 1e-6 and math.abs(bouton.points[5] - 76) < 1e-6, "angle gardé : en haut de la carte")
GetCursorPosition = function() return 400, 500 end -- à gauche du centre : 180°
bouton.scripts.OnDragStart(bouton)
bouton.scripts.OnUpdate(bouton)
bouton.scripts.OnDragStop(bouton)
assert(CompagnieDB.minimap_angle == 180 and HandshakeDB.minimap_angle == 180, "nouvel angle écrit chez chaque add-on")
assert(math.abs(bouton.points[4] + 76) < 1e-6, "bouton déplacé")
-- Clic : la liste des add-ons, sans ligne pour le socle ; chaque ligne ouvre le sien ; clic droit : les réglages.
bouton.scripts.OnClick(bouton, "LeftButton")
local m = etat.menus[1]
assert(m and m[1].titre == "Azeroth Commune" and m[2][1]:find("Compagnie") and m[3][1]:find("Handshake") and m[4][1] == "Réglages" and m[5][1] == "Signaler un problème" and #m == 5,
  "menu : les deux add-ons, les réglages et le signalement, pas de ligne du socle")
m[3][2]()
assert(ouverts[1] == "hs", "la ligne Handshake ouvre Handshake")
bouton.scripts.OnClick(bouton, "RightButton")
assert(etat.ouvertes[1] == etat.categories[1]:GetID(), "clic droit : l'entrée Azeroth Commune")
-- Une 2e entrée en jeu (ou un add-on chargé plus tard) : toujours un bouton, une entrée ; le retardataire a sa sous-page.
connexion()
lib.Regrouper({ nom = "Négoce", ouvrir = noop })
assert(#etat.boutons == 1 and #etat.categories == 1 and etat.inscrites == 1 and #etat.sous == 3 and etat.sous[3].nom == "Négoce", "tard")
print("Azeroth Commune : regroupement de plusieurs add-ons OK")

-- Un seul add-on à côté du socle : un bouton (son icône, le clic l'ouvre), l'entrée du socle et sa sous-page.
etat, connexion = regroupement()
ouverts = {}
CompagnieDB, cp.categorie = { minimap_angle = 90 }, nil
lib.Regrouper(cp)
connexion()
assert(#etat.boutons == 1 and #etat.categories == 1 and #etat.sous == 1, "un bouton, l'entrée du socle, une sous-page")
assert(etat.categories[1].nom == "Azeroth Commune" and etat.categories[1].page.souscriptions and cp.categorie == etat.sous[1],
  "l'entrée est la page du socle, l'add-on a la sienne dessous")
bouton = etat.boutons[1]
assert(bouton.icone.texture == "icone-cp", "seul : son icône")
bouton.scripts.OnClick(bouton, "LeftButton")
assert(ouverts[1] == "cp" and #etat.menus == 0, "seul : le clic l'ouvre, sans menu")
print("Azeroth Commune : un seul add-on OK")

-- Le socle seul : pas de bouton (rien à ouvrir), mais sa page des options, avec les souscriptions.
etat, connexion = regroupement()
connexion()
assert(#etat.boutons == 0 and #etat.categories == 1 and etat.categories[1].page.souscriptions, "socle seul : sa page, pas de bouton")
ns.lignesSouscriptions = nil
print("Azeroth Commune : le socle seul OK")

-- Outils et exports déclarés par chaque add-on (LibCommune#21) : les outils sous la ligne de leur add-on dans le menu,
-- les exports du socle puis ceux de tous les add-ons regroupés par lib.Exports(), un retardataire compris.
etat, connexion = regroupement()
ns.exportsSocle = { { cle = "hv", libelle = "Hôtel des ventes", donnees = function() return { c = 3 } end } }
local ouvertsOutils, devant = {}, 0
local fenetreJournal = { shown = false, IsShown = function(s) return s.shown end, Raise = function() devant = devant + 1 end }
NegoceLedgerFrame = fenetreJournal
local gdx = { nom = "Compagnie", ouvrir = noop,
  exports = { { cle = "perso", libelle = "Mon perso", description = "fiche", donnees = function() return { a = 1 } end } } }
local neg = { nom = "Négoce", ouvrir = noop,
  outils = { { libelle = "Mécréant", ouvrir = function() ouvertsOutils[#ouvertsOutils + 1] = "mecreant" end },
             { libelle = "Journal", ouvrir = function() ouvertsOutils[#ouvertsOutils + 1] = "journal" end, fenetre = "NegoceLedgerFrame" } },
  exports = { { cle = "journal", libelle = "Journal", donnees = function() return { b = 2 } end } } }
lib.Regrouper(gdx)
lib.Regrouper(neg)
lib.Regrouper({ nom = "Handshake", ouvrir = noop })
connexion()
etat.boutons[1].scripts.OnClick(etat.boutons[1], "LeftButton")
m = etat.menus[1]
local lignes = {}
for i = 2, #m do lignes[#lignes + 1] = (m[i][1]:gsub("|T.-|t ", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
assert(table.concat(lignes, ",") == "Compagnie,Négoce,        Mécréant,        Journal,Handshake,Réglages,Signaler un problème", table.concat(lignes, ","))
m[4][2]()
assert(ouvertsOutils[1] == "mecreant", "la ligne Mécréant ouvre Mécréant")
m[5][2]()
assert(ouvertsOutils[2] == "journal" and devant == 0, "fenêtre fermée : l'outil s'ouvre")
fenetreJournal.shown = true
m[5][2]()
assert(#ouvertsOutils == 2 and devant == 1, "fenêtre déjà ouverte : elle passe devant, sans se refermer")
local ex = lib.Exports()
assert(#ex == 3 and ex[1].cle == "hv" and ex[1].addon == "Azeroth Commune" and ex[1].donnees().c == 3, "les exports du socle d'abord")
assert(ex[2].cle == "perso" and ex[2].addon == "Compagnie" and ex[2].libelle == "Mon perso" and ex[2].description == "fiche"
  and ex[2].donnees().a == 1, "export d'un add-on regroupé")
assert(ex[3].cle == "journal" and ex[3].addon == "Négoce" and ex[3].donnees().b == 2, "export du Négoce, après")
-- Regroupé après l'entrée en jeu : ses outils au prochain clic, ses exports dans la liste.
lib.Regrouper({ nom = "Tard", ouvrir = noop, outils = { { libelle = "Outil tardif", ouvrir = noop } },
  exports = { { cle = "tard", libelle = "Tard", donnees = function() return {} end } } })
etat.boutons[1].scripts.OnClick(etat.boutons[1], "LeftButton")
assert(etat.menus[2][#etat.menus[2] - 2][1]:find("Outil tardif", 1, true), "outil du retardataire dans le menu")
assert(lib.Exports()[4].cle == "tard", "export du retardataire")
-- Déclarations incomplètes : refusées tout de suite, pas au clic.
assert(not pcall(lib.Regrouper, { nom = "X", ouvrir = noop, outils = { { libelle = "sans ouvrir" } } }), "outil sans ouvrir")
assert(not pcall(lib.Regrouper, { nom = "X", ouvrir = noop, exports = { { cle = "x", libelle = "x" } } }), "export sans donnees")
-- Seul, un add-on avec des outils reste discret : le clic l'ouvre, sans menu.
etat, connexion = regroupement()
ouverts = {}
lib.Regrouper({ nom = "Seul", ouvrir = function() ouverts[#ouverts + 1] = "seul" end, outils = neg.outils })
connexion()
etat.boutons[1].scripts.OnClick(etat.boutons[1], "LeftButton")
assert(ouverts[1] == "seul" and #etat.menus == 0, "seul avec des outils : le clic l'ouvre")
NegoceLedgerFrame, ns.exportsSocle = nil, {}
print("Azeroth Commune : outils et exports des add-ons regroupés OK")

charger("Marchands")
lancerModule("HV", "prixAchat", { ns = ns, lib = lib, fausseBase = fausseBase })

-- Sondes des autres relevés (LibCommune#31) : sacs, recettes, noms d'objets, fournisseurs de prix. Une réponse de forme
-- inattendue met la sonde au rouge avec un seul avertissement, sans changer la valeur rendue ; un relevé en masse ne vérifie
-- que sa première ligne. Une sonde qui demande un contexte (fenêtre, fournisseur) reste « pas encore vue » sans lui.
do
  local dits, vraiPrint = {}, print
  print = function(m) dits[#dits + 1] = m end
  local function etat(nom) return lib.Sondes()[nom].etat end
  -- Rouge après deux relevés, avec un seul avertissement qui la nomme ; réarmée pour le cas suivant.
  local function rougeUneFois(nom, relever)
    ns.sondes[nom] = nil
    local avant = #dits
    relever(); relever()
    assert(etat(nom) == "rouge", nom .. " : rouge, " .. etat(nom))
    assert(#dits == avant + 1 and dits[#dits]:find(nom, 1, true), nom .. " : un seul avertissement, " .. (#dits - avant))
  end

  lancerModule("Personnage", "sondesSacs", { ns = ns, lib = lib, etat = etat, rougeUneFois = rougeUneFois })

  lancerModule("Recettes", "sondesRecettes", { ns = ns, lib = lib, etat = etat, rougeUneFois = rougeUneFois })

  lancerModule("Objets", "sondesNoms", { ns = ns, lib = lib, etat = etat, rougeUneFois = rougeUneFois })

  lancerModule("HV", "sondesFournisseurs", { ns = ns, lib = lib, fausseBase = fausseBase, dits = dits, etat = etat, rougeUneFois = rougeUneFois })

  print = vraiPrint
end
print("Azeroth Commune : sondes des sacs, recettes, noms d'objets et fournisseurs OK")

-- Le global ne porte que l'interface (#45, #129) : les noms que nomme l'en-tête d'AzerothCommune.lua (« AC.Nom », « AC:Nom »),
-- sa liste exacte ; cadres, états de session et tout ce qu'aucun add-on n'appelle sont privés (ns ou locaux), après un
-- regroupement, des noms d'objets demandés au serveur, des sondes vérifiées et des rappels posés. Rejoué après le chargement
-- de la base, et à la fin, le socle entier chargé par l'adapter : chaque nom de l'en-tête y est aussi.
function interfaceDocumentee()
  local noms = {}
  for ligne in io.lines("AzerothCommune/AzerothCommune.lua") do
    if not ligne:find("^%-%-") then break end
    for nom in ligne:gmatch("AC[.:]([%a_][%w_]*)") do noms[nom] = true end
  end
  return noms
end
-- Les relevés sans sonde (#131) : pour chaque type déclaré (gns.types), un relevé (champ de son rangement, sa SavedVariable)
-- qui ne nomme pas dans t.sondes une sonde déclarée (sondes : lib.Sondes()). Rend { « type : relevé », … }, triés.
function relevesSansSonde(gns, sondes)
  local out = {}
  for _, t in ipairs(gns.types) do
    for _, r in ipairs(gns.relevesDu(t)) do
      local s = t.sondes and t.sondes[r]
      if not (s and sondes[s]) then out[#out + 1] = t.nom .. " : " .. r end
    end
  end
  table.sort(out)
  return out
end
function verifierGlobalDocumente(lib, documentes)
  documentes = documentes or interfaceDocumentee()
  for k in pairs(lib) do assert(documentes[k], "sur le global, pas dans l'en-tête d'AzerothCommune.lua : " .. tostring(k)) end
end
verifierGlobalDocumente(lib)
print("Azeroth Commune : le global ne porte que l'API publique OK")

-- Les tests de la base lisent ses accesseurs privés (ns.lire[type]) comme le faisait AzerothCommune:Lire, retiré (#129) : les
-- cours de l'HV par leurs fournisseurs (comme les questions Cours et EtatHV) ; un type par personnage filtré sur celui-ci (nil :
-- le connecté ; « tous ») ; rien de relevé : nil, « pas encore relevé ».
-- ponytail: un global et pas une locale : le fichier a atteint ses 200 locales.
function lireBase(gns, t, perso)
  local d, lot = gns.lire[t]()
  if t == "cours de l'HV" then return gns.lireParFournisseurs(t, d, lot) end
  if type(d) ~= "table" then return nil, "pas encore relevé" end
  if not d.persos then
    if not next(d) then return nil, "pas encore relevé" end
    return d, lot or {}
  end
  lot = { persos = lot and lot.persos or {} }
  if perso ~= "tous" then
    local p = perso or gns.monGUID()
    if not d.persos[p] then return nil, "pas encore relevé" end
    local un = { persos = { [p] = d.persos[p] } }
    for k, v in pairs(d) do if k ~= "persos" then un[k] = v end end
    d, lot = un, { persos = { [p] = lot.persos[p] } }
  end
  if not next(d.persos) and not next(d.recettes or {}) then return nil, "pas encore relevé" end
  return d, lot
end

---------------------------------------------------------------------------------------------------
-- La base (l'ex-GameData : Souscriptions.lua et les modules), chargée avec le reste du socle dans un espace de
-- noms neuf. Simule juste ce qu'il faut de l'API WoW pour le filtre des conteneurs, le scan des objets, le commerce.
do
AzerothCommune = nil
Auctionator, TSM_API, AuctionDBForeverSaved, C_TradeSkillUI, Settings = nil, nil, nil, nil, nil
hooksecurefunc = function() error("crochet posé dans la base : le signal de l'HV passe sans crochet (#41)") end
local ns = {}
local noop = function() end
CreateFrame = function() return { RegisterEvent = noop, SetScript = noop } end
SlashCmdList = {}
C_Timer = { After = noop, NewTicker = noop }
InCombatLockdown = function() return false end
GetTime = function() return 100 end
date = os.date
local BUILD = "64000"
GetBuildInfo = function() return "1.16.1", BUILD, "Nov 1 2026", 11601 end

-- Conteneurs : deux noms pour le même sac (Characterbanktab = CharacterBankTab_1), un sac vide.
Enum = { BagIndex = { Backpack = 0, Bag_1 = 1, Bag_2 = 2, Keyring = -2, ReagentBag = 5,
  Bank = -1, CharacterBankTab_1 = 6, Characterbanktab = 6, Reagentbank = -3 } }
C_Container = {
  GetContainerNumSlots = function(bag) return bag == 2 and 0 or 2 end,
  GetContainerItemInfo = function(bag, slot) if slot == 1 then return { itemID = 100 + bag, stackCount = 3, hyperlink = "l" } end end,
}

-- Objets : le client connaît 1, 2 et 5 ; le serveur a 1 en cache, ne connaît pas 5.
local requested = {}
C_Item = {
  DoesItemExistByID = function(id) return id == 1 or id == 2 or id == 5 end,
  GetItemInfoInstant = function(id) if id == 1 or id == 2 or id == 5 then return id, "t", "s", "INVTYPE_HEAD", 1234, 4, 1 end end,
  GetItemInfo = function(id) if id == 1 then return "Casque", "lien", 2, 10, 5, nil, nil, 1, nil, nil, 50, nil, nil, 1 end end,
  RequestLoadItemDataByID = function(id) requested[#requested + 1] = id end,
}

-- Le socle : le noyau, Personnage et Objets ; Recettes, Marchands, HV et Quêtes plus bas.
local function charger(f, gns) assert(loadfile("AzerothCommune/" .. f .. ".lua"))("AzerothCommune", gns or ns) end
for _, f in ipairs({ "AzerothCommune", "Interface", "Capture", "Regroupement", "Personnage", "Objets", "Souscriptions" }) do charger(f) end
-- Un export du socle (AzerothCommune.Exports), par sa clé.
local function export(cle)
  for _, e in ipairs(AzerothCommune.Exports()) do if e.cle == cle then return e end end
end

lancerModule("Objets", "balayage", { ns = ns, requested = requested })

-- Fenêtre de métier simulée (API moderne de Forever) : recette apprise et recette pas encore apprise.
AzerothCommuneDB = { recipes = {}, errors = {}, chars = {}, lots = {} }
C_Timer.After = function(_, fn) fn() end -- le scan différé part tout de suite dans le test
C_TradeSkillUI = {
  GetBaseProfessionInfo = function() return { professionName = "Minage", skillLevel = 140, maxSkillLevel = 225 } end,
  GetAllRecipeIDs = function() return { 3307, 3308 } end,
  GetRecipeInfo = function(id) return { name = id == 3307 and "Fondre le fer" or "Fondre l'or", learned = id == 3307, relativeDifficulty = 0 } end,
  GetRecipeSchematic = function(id) return { outputItemID = id == 3307 and 3575 or 3577, quantityMin = 1, quantityMax = 1,
    reagentSlotSchematics = { { reagents = { { itemID = id == 3307 and 2772 or 2776 } }, quantityRequired = 1, required = true } } } end,
}
local c = { errors = {}, lots = {} }
ns.run = function(_, fn) fn(c) end
local frames = {}
CreateFrame = function() local fr = { RegisterEvent = noop }; fr.SetScript = function(self, _, fn) self.fn = fn end; frames[#frames + 1] = fr; return fr end
charger("Recettes")
local cadreRec = frames[#frames]
charger("Marchands")
cadreMarchands = frames[#frames] -- global : check.lua est à 200 locales
charger("HV")
cadreHV = frames[#frames] -- global : check.lua est à 200 locales
-- Commerce : clés de recettes, et agrégation des enchères en prix unitaires et paliers (HV.lua).
assert(ns.itemIDOf("|cff|Hitem:3575::::|h[Barre de fer]|h|r") == 3575)
assert(ns.recipeKey("|Henchant:3307|h[Fondre le fer]|h", "Minage", "Fondre le fer") == 3307)
assert(ns.recipeKey(nil, "Minage", "Fondre le fer") == "Minage:Fondre le fer")
lancerModule("HV", "agregation", { ns = ns })

-- Rien n'est relevé sans souscription (Souscriptions.lua, testé plus bas) : ici, souscription à tous les types.
time = os.time
charger("QuetesQuestieDB")
charger("Quetes")
for nom in pairs(ns.rangement) do ns.souscrire(nom) end
lancerModule("Recettes", "base", { ns = ns, c = c, cadre = cadreRec })
-- L'état de combat (Combat.lua, #98 ; testé au simulateur, tests/suivi.lua) : chargé ici pour le global documenté.
charger("Combat")
assert(AzerothCommune:Suivre("portée", nil) == false and AzerothCommune:Suivre("lecture inconnue", noop) == false, "Suivre : garde de type")
verifierGlobalDocumente(AzerothCommune) -- la base chargée : MaitresDuMetier, Suivre et NePlusSuivre sont documentés
lancerModule("Objets", "catalogue", { ns = ns })
lancerModule("Recettes", "connexion", { ns = ns, cadre = cadreRec })
local realPrint = print
lancerModule("HV", "scan", { ns = ns, lib = AzerothCommune, export = export })
-- Royaume et faction relevés par la lib, qui les sonde (GameData#24) : plus d'appel direct dans le code chargé.
for _, f in ipairs({ "Personnage.lua", "Recettes.lua", "Marchands.lua", "HV.lua", "Objets.lua", "Quetes.lua", "Souscriptions.lua" }) do
  local code = io.open("AzerothCommune/" .. f):read("*a")
  for _, appel in ipairs({ "GetRealmName", "GetNormalizedRealmName", "UnitFactionGroup" }) do
    local n = select(2, code:gsub(appel .. "%(", ""))
    assert(n == 0, f .. " : appel direct à " .. appel)
  end
end
print("Azeroth Commune : royaume et faction par AzerothCommune.lua OK")
-- Le socle ne se regroupe pas lui-même (pas de ligne dans son menu) ; /ac remplace /gdata, sans « cout » (le socle
-- n'appelle aucun add-on) ; ses exports sont rendus par AzerothCommune.Exports(), sous son nom.
assert(#AzerothCommune.regroupes == 0, "le socle n'est pas dans le menu de son bouton")
assert(SlashCmdList.GAMEDATA == nil and SLASH_GAMEDATA1 == nil and SLASH_AZEROTHCOMMUNE1 == "/ac", "/ac, plus de /gdata")
AzerothCommuneDB = AzerothCommuneDB or {}
local dits, exporte = {}, nil
local garde, exporter = print, AzerothCommune.Exporter
print = function(m) dits[#dits + 1] = m end
AzerothCommune.Exporter = function(v, nom) exporte = nom end
SlashCmdList.AZEROTHCOMMUNE("export")
SlashCmdList.AZEROTHCOMMUNE("export erreurs")
print, AzerothCommune.Exporter = garde, exporter
assert(dits[1]:find("/ac export erreurs | hv | maitres", 1, true), tostring(dits[1]))
assert(exporte == "ac-erreurs", "/ac export erreurs : l'image s'appelle ac-erreurs")
local cles = {}
for _, e in ipairs(AzerothCommune.Exports()) do
  assert(e.addon == "Azeroth Commune" and e.libelle and e.description and type(e.donnees) == "function", e.cle)
  cles[#cles + 1] = e.cle
end
assert(table.concat(cles, ",") == "perso,persos,recettes,maitres,marchands,hv,erreurs", table.concat(cles, ","))
assert(ns.costCommand == nil and ns.openCraftWindow == nil, "plus d'emplacement pour Handshake")
-- La TOC : une seule, « Azeroth Commune », catégorie Données, des SavedVariables neuves.
local toc = io.open("AzerothCommune/AzerothCommune.toc"):read("*a")
assert(toc:find("## Title: Azeroth Commune\n", 1, true) and toc:find("## Category: Data\n", 1, true)
  and toc:find("## Category-frFR: Données\n", 1, true), "titre et catégorie")
assert(toc:find("## SavedVariables: AzerothCommuneDB, AzerothCommuneItems, AzerothCommuneMarket\n", 1, true), "SavedVariables neuves")
assert(not toc:find("LibStub", 1, true) and not toc:gsub("## OptionalDeps: QuestieDB\n", ""):find("Deps", 1, true),
  "ni LibStub ni dépendance, sauf QuestieDB, facultatif (#111)")
print("Azeroth Commune : /ac, exports du socle, TOC OK")

-- Souscriptions (GameData#4), sur plusieurs sessions qui partagent les SavedVariables : une souscription faite sur le
-- personnage A fait relever le type sur le personnage B à sa connexion, même sans l'add-on qui a souscrit ; un type sans
-- souscription n'est pas relevé ; après 30 jours sans souscription il ne l'est plus, ses données restent ;
-- /ac effacer <type> les efface.
AzerothCommuneDB, AzerothCommuneItems, AzerothCommuneMarket = nil, nil, nil
time = os.time
local tickers
C_Timer = { After = function(_, fn) fn() end, NewTicker = function(t) tickers[#tickers + 1] = t return { Cancel = noop } end }
local sortie = {}
local GUID = { Alice = "Player-6942-0000A11C", Bob = "Player-6942-00000B0B", Carl = "Player-6942-0000CA71" }
local NOM_DE_FAMILLE = {} -- 2e retour de UnitName sur Forever
local function session(nom, souscriptions)
  UnitName = function() return nom, NOM_DE_FAMILLE[nom] end
  UnitGUID = function(u) if u == "player" then return GUID[nom] end end
  tickers, sortie = {}, {}
  AzerothCommune = nil -- nouvelle session : le socle repart de zéro, seules les SavedVariables restent
  frames = {} -- [fichier] = son dernier cadre, et dans l'ordre de création
  local gns = {}
  for _, f in ipairs({ "AzerothCommune", "Interface", "Capture", "Regroupement", "Personnage", "Recettes", "Marchands", "HV", "Objets", "Quetes", "QuetesQuestieDB", "Souscriptions" }) do
    local n = #frames
    charger(f, gns)
    if #frames > n then frames[f] = frames[#frames] end
  end
  frames.Souscriptions.fn(frames.Souscriptions, "ADDON_LOADED", "AzerothCommune")
  local lib = AzerothCommune
  for _, t in ipairs(souscriptions or {}) do gns.souscrire(t) end -- une question posée par l'add-on, chargé après le socle
  print = function(...) sortie[#sortie + 1] = table.concat({ ... }, " ") end
  for _, fr in ipairs(frames) do if fr.fn then fr.fn(fr, "PLAYER_LOGIN") end end
  print = realPrint
  return gns, lib
end
local function ac(cmd) print = function(...) sortie[#sortie + 1] = table.concat({ ... }, " ") end; SlashCmdList.AZEROTHCOMMUNE(cmd); print = realPrint end
local function objetsScannes() for _, t in ipairs(tickers) do if t == 0.5 then return true end end return false end
local A, B, C = GUID.Alice, GUID.Bob, GUID.Carl -- les fiches sont rangées par GUID (LibCommune#19)

-- Une souscription faite par un add-on (#41) : relevée, visible dans /ac souscriptions, tenue à un seul endroit (la base).
local gns, glib = session("Alice", { "inventaires" })
assert(type(AzerothCommuneDB.souscriptions.inventaires) == "number", "souscription retenue avec sa date")
assert(AzerothCommuneDB.chars[A].bags.Backpack, "A : inventaires relevés")
assert(glib.souscriptions == nil and gns.retenirSouscriptions == nil, "pas d'état en double")
ac("souscriptions")
assert(table.concat(sortie, "\n"):find("inventaires : souscrit le " .. os.date("%Y-%m-%d") .. ", relevé (données gardées)", 1, true),
  table.concat(sortie, "\n"))

lancerModule("Personnage", "sacsEtBanque", { cadres = function() return frames end, A = A })
assert(not objetsScannes(), "objets sans souscription : pas de scan des objets")
for nom in pairs(gns.rangement) do assert(type(gns.lire[nom]) == "function", "accesseur de la base : " .. nom) end

-- Les types retirés (#129 : réputations, quêtes terminées, prix des vols, add-ons installés) : leurs données d'avant
-- effacées au chargement suivant.
AzerothCommuneDB.taxi, AzerothCommuneDB.addons, AzerothCommuneDB.addons_scanned = { Hurlevent = {} }, {}, "2026-11-01"
AzerothCommuneDB.chars[A].reputations, AzerothCommuneDB.chars[A].quests_done = { {} }, { 1 }
AzerothCommuneDB.chars[A].lots.reputations, AzerothCommuneDB.lots["prix des vols"] = {}, {}
AzerothCommuneDB.souscriptions["add-ons installés"] = os.time()
gns = session("Bob") -- l'add-on qui a souscrit n'est pas activé sur B
assert(AzerothCommuneDB.taxi == nil and AzerothCommuneDB.addons == nil and AzerothCommuneDB.addons_scanned == nil
  and AzerothCommuneDB.chars[A].reputations == nil and AzerothCommuneDB.chars[A].quests_done == nil
  and AzerothCommuneDB.chars[A].lots.reputations == nil and AzerothCommuneDB.lots["prix des vols"] == nil
  and AzerothCommuneDB.souscriptions["add-ons installés"] == nil, "types retirés : leurs données d'avant effacées")
local b = AzerothCommuneDB.chars[B]
assert(b and b.bags.Backpack.items[1].id == 100, "B : inventaires relevés à sa connexion, souscrits sur A")
assert(b.professions == nil and b.skills == nil and b.errors.professions == nil, "B : un type sans souscription n'est pas relevé")
assert(lireBase(gns, "inventaires", B).persos[B].bags, "lu par l'accesseur de la base")
ac("souscriptions")
local liste = table.concat(sortie, "\n")
assert(liste:find("inventaires : souscrit le", 1, true) and liste:find("objets : aucune souscription", 1, true), liste)

AzerothCommuneDB.souscriptions.inventaires = os.time() - 31 * 24 * 3600
session("Carl")
assert(not (AzerothCommuneDB.chars[C] and AzerothCommuneDB.chars[C].bags), "C : plus de souscription depuis 31 jours, plus relevé")
assert(AzerothCommuneDB.chars[B].bags.Backpack and AzerothCommuneDB.chars[A].bags, "les données relevées restent")
ac("souscriptions")
assert(table.concat(sortie, "\n"):find("plus relevé", 1, true), "la liste dit qu'il n'est plus relevé")

ac("effacer inventaires")
assert(AzerothCommuneDB.chars[A].bags == nil and AzerothCommuneDB.chars[B].bags == nil and AzerothCommuneDB.chars[B].lots.bags == nil, "inventaires effacés")
ac("effacer pas un type")
assert(table.concat(sortie, "\n"):find("inconnu", 1, true), "type inconnu refusé")

-- Types globaux : recettes, maîtres, marchands, HV, objets. Le joueur souscrit lui-même aux objets (/ac souscrire).
ac("souscrire objets")
ac("souscrire cours de l'HV")
assert(gns.souscrit("cours de l'HV"), "/ac souscrire cours de l'HV : le nom tapé tel quel")
session("Bob")
assert(objetsScannes(), "objets souscrits : scan des objets lancé")
AzerothCommuneDB.vendors[42] = { items = {} }
AzerothCommuneItems.items[7] = { name = "x" }
ac("effacer objets")
assert(next(AzerothCommuneItems.items) == nil and AzerothCommuneItems.next_id == 1, "objets effacés, le balayage repart de 1")
gns.itemTick() -- un ID encore en file d'attente, effacé entre-temps : ignoré sans erreur
ac("effacer marchands")
assert(next(AzerothCommuneDB.vendors) == nil, "marchands effacés")
print("Azeroth Commune : souscriptions OK")

-- Provenance (GameData#5) : chaque lot porte sa provenance, son build et sa date. Une base d'avant les lots est migrée
-- (relevé direct, build inconnu donc peut-être périmé) ; un build différent marque les lots figés peut-être périmés ;
-- dans le lot mixte des marchands, la provenance la plus fiable gagne.
AzerothCommuneDB = { souscriptions = { inventaires = os.time(), marchands = os.time() },
  chars = { [A] = { errors = {}, scanned = { bags = "2026-11-01 12:00:00" }, bags = { Backpack = { size = 16, items = {} } } } },
  vendors = { [42] = { name = "Vu en jeu", items = { { id = 159, price = 30, stack = 5 } } } } }
AzerothCommuneItems, AzerothCommuneMarket = nil, nil
gns, glib = session("Carl")
local la = AzerothCommuneDB.chars[A].lots.bags
assert(la.provenance == "relevé direct" and la.date == "2026-11-01 12:00:00" and la.perime and la.build == nil, "migration d'un champ de perso")
assert(AzerothCommuneDB.chars[A].scanned == nil, "la date du relevé est passée dans le lot")
assert(AzerothCommuneDB.lots.marchands.provenance == "relevé direct" and AzerothCommuneDB.lots.marchands.perime, "migration d'un type du joueur")
local _, lot = lireBase(gns, "inventaires")
lot = lot.persos[C]
assert(lot.provenance == "relevé direct" and lot.build == 64000 and lot.version == "1.16.1" and lot.date and not lot.perime, "lire un type rend provenance, build et date")
_, lot = lireBase(gns, "inventaires", "tous")
assert(lot.persos[A].perime and lot.persos[C].build == 64000, "lots de chaque perso")

-- Lot mixte : le marchand 42 vu en jeu garde sa liste, le 7 (seulement dans VendorData) vient de la base, marqué.
-- Le 8 n'est amical que pour la Horde : absent pour un personnage de l'Alliance ; le 9 (Alliance) reste.
gns.VENDOR_DB = { [159] = { 25, 5, "42,7,8H,9A", 1, 20 } }
local m7
m, lot = lireBase(gns, "marchands")
m7 = m[7]
assert(m[42].items[1].price == 30 and m[42].provenance == nil and lot == AzerothCommuneDB.lots.marchands, "vu en jeu > VendorData")
assert(m7.provenance == "source externe" and m7.items[1].price == 25 and AzerothCommuneDB.vendors[7] == nil, "marchand pas vu : la base, sans rien sauvegarder")
assert(m7.items[1].sell == 1 and m7.items[1].maxStack == 20, "ligne de la base : revente et taille de pile")
assert(m[8] == nil and m[9].items[1].id == 159, "base : pas de PNJ amical pour la seule faction adverse")
ac("effacer marchands")
m, lot = lireBase(gns, "marchands")
assert(m[42].provenance == nil and m[42].items[1].price == 25 and lot.provenance == "source externe" and lot.perime, "seule la base : lot source externe, build inconnu")

-- Nouveau build du client : les lots figés sous l'ancien sont marqués peut-être périmés, rien n'est effacé.
gns.noterLot("marchands") -- un marchand vu sous le build 64000
assert(AzerothCommuneDB.lots.marchands.build == 64000 and not AzerothCommuneDB.lots.marchands.perime)
BUILD = "64100"
gns, glib = session("Alice")
local lm = AzerothCommuneDB.lots.marchands
assert(lm.perime and lm.build == 64000, "lot du joueur figé sous l'ancien build : peut-être périmé")
assert(AzerothCommuneDB.chars[C].lots.bags.perime and AzerothCommuneDB.chars[C].bags, "lot d'un perso pas connecté : marqué, gardé")
assert(AzerothCommuneDB.chars[A].lots.bags.build == 64100 and not AzerothCommuneDB.chars[A].lots.bags.perime, "perso connecté : relevé à nouveau, plus périmé")
local figeLe = lm.date
lm.date = "2026-11-01 12:00:00"
gns.noterLot("marchands") -- un autre marchand vu : les autres restent d'avant
assert(lm.perime and lm.build == 64000 and AzerothCommuneDB.lots.marchands == lm, "relevé partiel : le lot reste peut-être périmé")
assert(lm.date == "2026-11-01 12:00:00" and figeLe, "relevé partiel d'un lot périmé : sa date reste celle où il a été figé")
gns.noterLot("marchands", true)
assert(AzerothCommuneDB.lots.marchands.build == 64100 and not AzerothCommuneDB.lots.marchands.perime, "relevé entier : plus périmé")
print("Azeroth Commune : provenance, build et date des lots OK")

lancerModule("Recettes", "lots", { session = session, gns = gns, A = A, ac = ac, cadres = function() return frames end, sortie = function() return sortie end })

lancerModule("Personnage", "fiches", { session = session, NOM_DE_FAMILLE = NOM_DE_FAMILLE, A = A, B = B })

lancerModule("Marchands", "base", { session = session, charger = charger })

lancerModule("Quetes", "base", { session = session, charger = charger, realPrint = realPrint })
end

---------------------------------------------------------------------------------------------------
-- Lettres envoyées (#119) : SendMail crocheté retient le destinataire et les pièces jointes ; MAIL_SEND_SUCCESS ajoute la
-- lettre au courrier relevé de celui de mes personnages qu'elle désigne et appelle QuandLettreEnvoyee ; MAIL_FAILED l'oublie.
do
  AzerothCommune = nil
  local MOI, ALT, AILLEURS = "Player-6942-0000BE1E", "Player-6942-00000A17", "Player-7000-00000A18"
  UnitGUID = function(u) if u == "player" then return MOI end end
  UnitName = function() return "Belegard", "Marteaudefer" end
  GetBuildInfo = function() return "1.16.1", "64000", "Nov 1 2026", 11601 end
  date = os.date
  local cadre
  CreateFrame = function()
    local f = { RegisterEvent = function() end }
    f.SetScript = function(self, _, fn) self.onEvent = fn end
    cadre = f
    return f
  end
  hooksecurefunc = function(t, nom, fn)
    local avant = t[nom]
    t[nom] = function(...) avant(...); fn(...) end
  end
  local erreurs, souscrit = {}, true
  geterrorhandler = function() return function(e) erreurs[#erreurs + 1] = e end end
  local ns = { signaler = function(e) erreurs[#erreurs + 1] = e end, souscrit = function(t) return souscrit and t == "inventaires" end }
  local function charger(f) assert(loadfile("AzerothCommune/" .. f .. ".lua"))("AzerothCommune", ns) end
  charger("AzerothCommune")
  charger("Personnage")
  local lib = AzerothCommune
  AzerothCommuneDB = { chars = {
    [MOI] = { nom = "Belegard Marteaudefer" },
    [ALT] = { nom = "Durgan Bourselourde", mail = { { sender = "Quelqu'un", items = {} } } },
    [AILLEURS] = { nom = "Homonyme Lointain" },
  } }
  local jointes = {} -- { { nom, id, quantité }, … } : les pièces jointes de la lettre en cours d'écriture
  ATTACHMENTS_MAX_SEND = 12
  SendMail = function() end
  GetSendMailItem = function(i) local j = jointes[i]; if j then return j[1], j[2], "texture", j[3], 1 end end
  GetSendMailItemLink = function(i) local j = jointes[i]; if j then return "|cffffffff|Hitem:" .. j[2] .. "::::::::|h[" .. j[1] .. "]|h|r" end end
  GetSendMailMoney, GetSendMailCOD, C_SecureTransfer, SendMailNameEditBox = nil, nil, nil, nil
  charger("Lettres")
  assert(lib.Sondes()["lettre envoyée"].etat == "vert", "crochets posés : " .. tostring(lib.Sondes()["lettre envoyée"].valeur))
  local recus = {}
  assert(lib:QuandLettreEnvoyee(function(...) recus[#recus + 1] = { ... } end))
  local function envoyer(nom, issue)
    SendMail(nom, "Pour le projet", "")
    cadre.onEvent(cadre, issue or "MAIL_SEND_SUCCESS")
  end
  local alt = AzerothCommuneDB.chars[ALT]

  jointes = { { "Barre de fer", 3575, 20 }, nil, { "Étoffe de laine", 2592, 7 } } -- un emplacement vide entre deux
  envoyer("durgan")
  assert(#alt.mail == 2, "la lettre est au courrier relevé du destinataire")
  local l = alt.mail[2]
  assert(l.sender == "Belegard Marteaudefer" and l.subject == "Pour le projet" and l.money == 0 and l.cod == 0, "forme d'une lettre relevée")
  assert(#l.items == 2 and l.items[1].id == 3575 and l.items[1].count == 20 and l.items[1].link:find("item:3575", 1, true)
    and l.items[2].id == 2592 and l.items[2].count == 7, "pièces jointes : id, lien, quantité")
  local r = recus[1]
  assert(#recus == 1 and r[1] == ALT and r[2] == "durgan" and #r[3] == 2 and r[3][1].id == 3575 and r[3][1].count == 20
    and r[3][1].link == nil, "rappel : GUID, nom saisi, objets { id, count }")
  assert(lib.Sondes()["lettre envoyée"].etat == "vert", "sonde verte après une lettre comptée")
  cadre.onEvent(cadre, "MAIL_SEND_SUCCESS")
  assert(#alt.mail == 2 and #recus == 1, "une confirmation sans envoi ne compte rien")

  for _, nom in ipairs({ "Durgan Bourselourde", "DURGAN-Forgefer", " Durgan " }) do
    local n = #alt.mail
    envoyer(nom)
    assert(#alt.mail == n + 1, "désigne mon personnage : « " .. nom .. " »")
  end
  local n = #alt.mail
  envoyer("Durgan Autrenom")
  envoyer("Inconnu")
  envoyer("Homonyme") -- relevé, mais d'un autre royaume
  assert(#alt.mail == n and AzerothCommuneDB.chars[AILLEURS].mail == nil, "un inconnu ou un autre royaume : rien au courrier")
  assert(#recus == 7 and recus[7][1] == nil and recus[7][2] == "Homonyme", "le rappel part, sans GUID")
  envoyer("Durgan", "MAIL_FAILED")
  cadre.onEvent(cadre, "MAIL_SEND_SUCCESS") -- un succès égaré après l'échec ne compte pas non plus
  assert(#alt.mail == n and #recus == 7, "envoi échoué : rien")

  souscrit = false
  envoyer("Durgan")
  souscrit = true
  assert(#alt.mail == n and #recus == 8 and recus[8][1] == ALT, "sans « inventaires » : rien au courrier, le rappel part")

  jointes = { { "Sans quantité", 2589, "beaucoup" } }
  envoyer("Durgan")
  assert(lib.Sondes()["lettre envoyée"].etat == "rouge", "une quantité qui n'est pas un nombre : sonde rouge")
  jointes = {}
  envoyer("Durgan")
  assert(lib.Sondes()["lettre envoyée"].etat == "vert" and #alt.mail[#alt.mail].items == 0, "lettre sans pièce jointe : comptée, vide")

  lib:QuandLettreEnvoyee(function() error("rappel cassé", 0) end)
  envoyer("Durgan")
  assert(erreurs[1] == "rappel cassé" and #erreurs == 1, "l'erreur d'un rappel est rendue au gestionnaire")
  local lien = GetSendMailItemLink
  GetSendMailItemLink = function() error("le jeu a changé", 0) end
  n = #recus
  assert(pcall(envoyer, "Durgan"), "un plantage dans le crochet est avalé côté jeu")
  GetSendMailItemLink = lien
  assert(erreurs[2] == "le jeu a changé" and #recus == n, "… rendu au gestionnaire, et rien n'est compté")

  local avant = GetSendMailItem
  GetSendMailItem = nil
  local s = lib.RelancerSondes()["lettre envoyée"]
  assert(s.etat == "rouge" and tostring(s.valeur):find("GetSendMailItem", 1, true), "sonde rouge, nomme l'appel qui manque")
  GetSendMailItem = avant
  assert(lib.RelancerSondes()["lettre envoyée"].etat == "vert", "verte une fois l'appel revenu")
  print("Azeroth Commune : lettres envoyées OK")
end

---------------------------------------------------------------------------------------------------
-- Les questions (#128, ADR 0005 de l'atelier), par l'interface. L'adapter de test (tests/adaptateur/socle.lua) charge le socle
-- dans un interpréteur remis aux globaux du début de ce fichier ; chaque test remplit le socle (AC.remplir, en forme des
-- réponses) ou simule un relevé (AC.evenement, avec le jeu en bouchons), puis pose les questions.
do (function()
  local GLOBAUX = GLOBAUX_DU_CHECK
  local verifierGlobal, interface = verifierGlobalDocumente, interfaceDocumentee() -- avant le ménage des globaux
  local relevesSansSonde = relevesSansSonde
  for k in pairs(_G) do if GLOBAUX[k] == nil then _G[k] = nil end end
  for k, v in pairs(GLOBAUX) do _G[k] = v end
  local noop = function() end
  -- Le jeu, en bouchons, posés avant l'adapter (il garde ceux-là) : ce que lisent les relevés simulés.
  -- jeu : l'état des bouchons, que les tests (ici et dans check/<Module>.lua) changent : horloge (GetTime), PNJ (le GUID de la
  -- fenêtre de PNJ ouverte), sac (le sac à dos : { { itemID, stackCount, hyperlink }, … }), metiers (GetProfessionInfo : { nom,
  -- rang, plafond } par index), client (le cache d'objets du jeu : [id] = { nom, lien, prix de revente }), demandes (au serveur),
  -- jointes (la lettre en cours : { { objet, quantité }, … }).
  local jeu = { horloge = 100, sac = {}, metiers = { { "Minage", 140, 225 }, { "Couture", 60, 75 } }, client = {}, demandes = {},
    jointes = {} }
  GetTime = function() return jeu.horloge end
  local MOI, ALT, ALT2, AILLEURS = "Player-6942-0000BE1E", "Player-6942-00000A17", "Player-6942-00000A18", "Player-7000-00000A19"
  local function guidDe(u) if u == "player" then return MOI elseif u == "npc" then return jeu.PNJ end end
  UnitGUID = guidDe
  strsplit = function(sep, x) local t = {} for v in (x .. sep):gmatch("(.-)" .. sep) do t[#t + 1] = v end return unpack(t) end
  local function lien(id) return ("|cffffffff|Hitem:%d::::::::|h[objet]|h|r"):format(id) end
  Enum = { BagIndex = { Backpack = 0 } }
  C_Container = { GetContainerNumSlots = function(b) return b == 0 and #jeu.sac or 0 end,
    GetContainerItemInfo = function(b, i) return b == 0 and jeu.sac[i] or nil end }
  GetProfessions = function() return 1, 2 end
  GetProfessionInfo = function(i) local m = jeu.metiers[i] return m[1], nil, m[2], m[3] end
  C_SkillInfo = { GetNumSkillLines = function() return 0 end }
  C_Item = { GetItemInfo = function(id) local o = jeu.client[id] if o then return o[1], o[2], 1, 1, 1, nil, nil, 20, nil, nil, o[3] end end,
    RequestLoadItemDataByID = function(id) jeu.demandes[#jeu.demandes + 1] = id end }
  C_AuctionHouse = { StartCommoditiesPurchase = noop, ConfirmCommoditiesPurchase = noop, PlaceBid = noop }
  C_Map = { GetBestMapForUnit = noop } -- où l'on voit un PNJ (maître, marchand)
  GetZoneText, GetSubZoneText = function() return "Hurlevent" end, function() return "" end
  SendMail = noop
  GetSendMailItem = function(i) local j = jeu.jointes[i] if j then return "x", j[1], "t", j[2], 1 end end
  GetSendMailItemLink = function(i) local j = jeu.jointes[i] if j then return lien(j[1]) end end
  print = function() end -- les messages du socle (« hôtel des ventes lu ») ; rendu à la fin
  local AC = dofile("AzerothCommune/tests/adaptateur/socle.lua")
  local lib, ns = AzerothCommune, AC.ns
  local function dire(m) GLOBAUX.print("Azeroth Commune : " .. m .. " OK") end
  -- Ce que lisent les phases « questions » des modules (check/<Module>.lua).
  local Q = { AC = AC, lib = lib, ns = ns, jeu = jeu, MOI = MOI, ALT = ALT, ALT2 = ALT2, AILLEURS = AILLEURS, lien = lien, noop = noop,
    dire = dire, guidDe = guidDe }

  -- L'adapter : le socle chargé, jamais dans la TOC ni dans le zip.
  assert(type(lib.Inventaire) == "function" and AC.moi() == MOI, "le socle chargé par l'adapter, le connecté du jeu")
  -- Le socle entier : son global est exactement l'en-tête d'AzerothCommune.lua (#129) ; seul captureDansLesFenetres est posé par
  -- un add-on (Diagnostic).
  verifierGlobal(lib, interface)
  for nom in pairs(interface) do
    assert(lib[nom] ~= nil or nom == "captureDansLesFenetres", "dans l'en-tête d'AzerothCommune.lua, pas sur le global : " .. nom)
  end
  assert(not io.open("AzerothCommune/AzerothCommune.toc"):read("*a"):find("tests", 1, true), "l'adapter n'est pas dans la TOC")
  assert(io.open("AzerothCommune/.pkgmeta"):read("*a"):find("\n  - tests\n", 1, true), "tests/ n'est pas dans le zip")
  -- Chaque type déclare une sonde par relevé (#131) : chaque champ de son rangement (et sa SavedVariable) nomme une sonde
  -- déclarée ; un relevé sans sonde fait échouer.
  local sansSonde = relevesSansSonde(ns, lib.Sondes())
  assert(#sansSonde == 0, "un relevé sans sonde : " .. table.concat(sansSonde, ", "))
  assert(#ns.types == 9, "les types du socle, tous déclarés et vérifiés : " .. #ns.types)
  local essai = { types = { { nom = "essai", rangement = { persos = { "a" }, base = { "b" }, sv = "EssaiDB" },
    sondes = { a = "build", b = "pas déclarée" } } }, relevesDu = ns.relevesDu }
  assert(table.concat(relevesSansSonde(essai, lib.Sondes()), ",") == "essai : EssaiDB,essai : b",
    "un type qui déclare des relevés sans sonde (ou une sonde pas déclarée) est trouvé")
  dire("chaque type déclare une sonde par relevé")

  -- Souscription implicite, avant la connexion : la question souscrit à ses types, aucun relevé ne part (celui de la connexion suit).
  AC.remplir{}
  AzerothCommuneDB.souscriptions = {} -- une installation neuve : aucune souscription
  assert(lib.Metiers() == nil and ns.souscrit("métiers et compétences") and ns.souscrit("recettes connues")
    and not ns.souscrit("inventaires"), "souscrit à ses types, et seulement eux ; avant la connexion, rien de relevé")
  -- Après la connexion, la toute première souscription d'un type lance aussitôt les relevés sans contexte.
  AC.evenement("PLAYER_LOGIN")
  AC.remplir{}
  AzerothCommuneDB.souscriptions = {}
  local m = lib.Metiers()
  assert(m and m.Minage.rang == 140 and m.Couture.max == 75, "toute première souscription : les métiers relevés aussitôt")
  -- Une souscription en cours : renouvelée au premier appel de la session, une seule fois.
  AC.remplir{}
  local vieille = time() - 10 * 24 * 3600
  AzerothCommuneDB.souscriptions.inventaires = vieille
  lib.Inventaire()
  assert(AzerothCommuneDB.souscriptions.inventaires > vieille, "date renouvelée à la première question de la session")
  AzerothCommuneDB.souscriptions.inventaires = vieille
  lib.Inventaire()
  assert(AzerothCommuneDB.souscriptions.inventaires == vieille, "au plus une fois par session et par type")
  dire("souscription implicite, relevé aussitôt")

  lancerModule("Carnet", "encres", Q)
  lancerModule("Personnage", "questions", Q)
  lancerModule("Personnage", "sondesReleves", Q)


  lancerModule("HV", "questions", Q)




  lancerModule("Objets", "questions", Q)


  lancerModule("Recettes", "questions", Q)
  lancerModule("Recettes", "sondesReleves", Q)
  lancerModule("Marchands", "sondesReleves", Q)



  AC.remettre()
  print = GLOBAUX.print
end)() end

-- Les tests des modules (#131) : chaque fichier de check/ a été lancé, et aucun n'est dans la TOC ni dans le zip.
do
  local liste, vus = io.popen("ls AzerothCommune/check"), 0
  for f in liste:lines() do
    local nom = f:match("^(.+)%.lua$")
    local m = nom and MODULES_TESTES[nom]
    assert(m and next(MODULES_TESTES[m]), "check/" .. f .. " : jamais lancé par check.lua")
    for phase in pairs(m) do assert(MODULES_TESTES[m][phase], "check/" .. f .. " : phase jamais lancée, " .. phase) end
    vus = vus + 1
  end
  liste:close()
  assert(vus > 0 and not io.open("AzerothCommune/AzerothCommune.toc"):read("*a"):find("check", 1, true), "check/ n'est pas dans la TOC")
  assert(io.open("AzerothCommune/.pkgmeta"):read("*a"):find("\n  - check\n", 1, true), "check/ n'est pas dans le zip")
  GLOBAUX_DU_CHECK.print(("Azeroth Commune : %d fichiers de tests des modules lancés, hors TOC et zip OK"):format(vus))
end
