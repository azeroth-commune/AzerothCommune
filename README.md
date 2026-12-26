# Azeroth Commune

**Le socle des add-ons Azeroth Commune pour WoW Forever** (en bêta, interface en français). Seul, il ne montre presque
rien : on l'installe avec l'add-on qui en a besoin, comme [Compagnie](https://github.com/azeroth-commune/Compagnie).

*English: shared core required by the Azeroth Commune addons for WoW Forever. It scans your characters and game data once
for all of them, and groups them under one minimap button and one options entry. French UI for now.*

## Pour le joueur

- **Il relève les données du jeu une seule fois pour tous les add-ons** : tes personnages (sacs, banque, courrier,
  équipement, métiers, recettes), les objets du jeu, les maîtres de métier, les marchands,
  les prix de l'hôtel des ventes (avec Auctionator, TSM ou AuctionDB s'ils sont là). Seulement ce que tes add-ons
  demandent.
- **Un seul bouton de minicarte** et **une seule entrée dans les options** pour tous les add-ons Azeroth Commune.
- **Il prévient dans le chat** quand le jeu répond quelque chose d'inattendu à un relevé ou à une lecture de combat.
- Commande : `/ac` (le résumé ; `/ac souscriptions` pour voir quelles données sont relevées).

**Installation** : avec le client CurseForge, installe l'add-on qui t'intéresse et Azeroth Commune, puis clic droit sur
chacun → *Release type* : **Beta**. À la main : dézippe `AzerothCommune` dans `_forever_\Interface\AddOns\`.

**Un souci ?** Tape `/ac retour` (ou bouton de minicarte → *Signaler un problème*) : copie le rapport et colle-le
dans une [issue](https://github.com/azeroth-commune/AzerothCommune/issues) ou un commentaire sur la page CurseForge.

**Soutenir** : ça te plaît ? Tu peux m'offrir un café sur [Ko-fi](https://ko-fi.com/virgile86017). ☕

**Polices** : [Excalifont](https://plus.excalidraw.com/excalifont) (Excalidraw) et
[Gelasio](https://github.com/SorkinType/Gelasio) (The Gelasio Project Authors), sous licence OFL 1.1 (textes dans `media/`).

**Licence** : GPL-3.0 ou ultérieure (voir [`LICENSE`](LICENSE)). La liste des marchands vient de
[Fabrikao](https://github.com/LechuckThePirate/Fabrikao) (GPL-3.0, LechuckThePirate) pour les patrons des recettes, et de
[QuestieDB](https://github.com/Questie/QuestieDB) (GPL-3.0) pour les autres objets ; la base des quêtes, de QuestieDB (lu en direct quand il est installé, sinon sa réserve) ; le stock limité, de
[cMaNGOS](https://github.com/cmangos/classic-db) (GPL-3.0) ; le catalogue des objets et la réserve des recettes sont extraits du
client du jeu, avec leurs conditions (spécialisation, réputation) ; la source « maître » ou « patron vendu » vient de
Fabrikao ; la compétence pour apprendre (rang et seuil jaune de Classic Era, Wowhead pour les recettes de Forever) vient
de Fabrikao. Une compétence à 0 veut dire inconnue.

## Pour un développeur d'add-on

Le socle des add-ons Azeroth Commune (WoW Forever), requis par chacun (`## Dependencies: AzerothCommune`) : il fait
tout le relevé des données du jeu, tient la base des données relevées, et offre son API sur un seul global,
`AzerothCommune` (les questions aux données relevées, fenêtres et tableaux, montants, capture et export, suivi de l'état
de combat, sondes),
les réglages fusionnés et le bouton de minicarte commun. Issu de la fusion de GameData et de la lib commune LibCommune
(ADR 0002 de l'atelier, 21/11/2026) ; les historiques des deux sont dans ce repo.

- **Pour le joueur** : une entrée « Azeroth Commune » (catégorie Données) dans la liste des add-ons, la commande `/ac`,
  le bouton de minicarte et l'entrée « Azeroth Commune » des options.
- **Pour un add-on** : `local AC = AzerothCommune`, disponible dès son chargement (le jeu charge le socle avant lui).
  Seule l'interface est sur le global, et sa liste exacte est l'en-tête d'`AzerothCommune.lua` (#129) ; l'intérieur
  (relevés, rangement de la base, sondes, fournisseurs) est privé et peut changer.

## Fichiers

| Fichier | Rôle |
|---|---|
| `AzerothCommune.lua` | le noyau : crée le global, et son en-tête est la liste exacte de l'interface ; sondes, identité (GUID, nom, royaume, faction), provenance et lot mixte, déclaration des types (`ns.declarerType`), souscription implicite des questions, cache d'une image, `QuandChange` |
| `Carnet.lua` | le look de nos fenêtres (papier pointillé, encre prune, titres à la main) : couleurs, polices, et les éléments à poser dans une fenêtre (bouton, case, champ, menu, onglets, carte, pastille…) ; textures et polices dans `media/`, faites par `tools/carnet_textures.py` et `tools/carnet_polices.py` de l'atelier |
| `Interface.lua` | fenêtres, tableaux triables, montants, barre de recherche d'objets |
| `Capture.lua` | capture d'une fenêtre, export d'une table en grilles de couleurs |
| `Regroupement.lua` | bouton de minicarte commun, entrée des options (la page du socle et une sous-page par add-on), exports |
| `Combat.lua` | l'état de combat : `Suivre`, `PVDuFamilier`, les lectures (portée de la cible, familier, PV du familier, Tir auto, mana, coût des formes, pas assez de mana, munitions, aspect, déplacement) et leurs sondes |
| `Achats.lua`, `Lettres.lua` | l'achat immédiat de l'HV et la lettre envoyée à l'un de tes personnages, comptés au courrier relevé dès la confirmation du jeu ; `QuandAchatHV`, `QuandLettreEnvoyee` |
| Les modules (#131) | chacun porte de bout en bout une famille de types qui partagent un relevé ou une base : ses relevés, son rangement, ses sondes, ses questions et ses exports, déclarés par `ns.declarerType` |
| `Personnage.lua` | fiche, sacs, banque, courrier, équipement, métiers ; `Personnage`, `Personnages`, `MonPersonnage`, `Inventaire`, `Metiers`, `Conteneurs` ; exports `perso`, `persos` |
| `Recettes.lua` | recettes connues, base des recettes, maîtres de métier, écarts ; `QuiSaitFabriquer`, `BaseDesRecettes`, `MaitresDuMetier`, `Ecarts` ; exports `recettes`, `maitres` |
| `Marchands.lua` | ce que vendent les marchands (vus en jeu, puis `VendorData.lua`) ; export `marchands` |
| `HV.lua` | cours de l'HV : le scan du socle, les autres add-ons (Auctionator, TSM, AuctionDB), le dépôt ; `Cours`, `EtatHV`, `PrixAchat`, `Depot` ; export `hv` |
| `Objets.lua` | les objets du jeu (balayage, catalogue, arrivés du serveur) ; `Objet`, `NomObjet`, `TrouverObjet`, `ChercherObjets` |
| `Quetes.lua` | la base des quêtes (QuestieDB en direct ou la réserve) ; `BaseDesQuetes` |
| `Souscriptions.lua` | le noyau de la base (l'ex-GameData) : souscriptions, lots, chargement de la base, fiche et relevé d'un champ de perso ; `/ac` |
| `check.lua`, `check/<Module>.lua` | les tests hors jeu : l'architecture dans `check.lua`, ceux de chaque module dans `check/` ; jamais dans la TOC ni dans le zip |
| `tests/adaptateur/socle.lua` | l'adapter de test : remplit le socle en forme des réponses pour les tests des add-ons (luajit et simulateur) ; jamais dans la TOC ni dans le zip |
| `VendorData.lua` | généré par `tools/build_vendor_data.py` de l'atelier (qui vend quoi : Fabrikao pour les patrons des recettes, QuestieDB pour le reste ; stock limité : cMaNGOS ; tous GPL-3.0 ; prix, lots, reventes et piles : client Forever) : commité (le socle est sous GPL-3.0) |
| `CatalogueObjets.lua` | le catalogue des objets du jeu (identifiant, nom, qualité), privé au socle : généré par `tools/build_item_catalog.py` de l'atelier depuis la table ItemSparse du client Forever, commité (le socle est sous GPL-3.0) ; sans lui, le type « objets » rend les seuls objets relevés |
| `QuetesQuestieDB.lua` | la base des quêtes en direct depuis QuestieDB quand il est installé (dépendance facultative, `## OptionalDeps: QuestieDB`) et accepte le contrat 4 : son API publique, mise à la forme de la réserve pour la faction du perso connecté |
| `QuetesReserve.lua` | la réserve de la base des quêtes, privée au socle : la sortie de `QuetesQuestieDB.lua` sur QuestieDB (GPL-3.0), une fois par faction, au simulateur (`tools/reserve_quetes.sh` de l'atelier, régénérée à chaque publication), commitée ; un texte par faction (Alliance, Horde : les siennes et celles des deux factions), compilé seulement quand la réserve est retenue |
| `RecettesReserve.lua` | la réserve de la base des recettes, privée au socle : générée par `tools/build_recipe_data_client.py` de l'atelier depuis les tables du client Forever et ses correctifs en cache, commitée (le socle est sous GPL-3.0) ; sans elle, la base des recettes rend les seules recettes vues |

## Le carnet

Une fenêtre du socle est une feuille de carnet ; on y pose les éléments du socle, pas les gabarits du jeu (dorés et blancs,
illisibles sur du papier). Chacun est un vrai widget du jeu : `SetPoint`, `SetText`, `SetScript`… comme d'habitude.

```lua
local f = AC.Fenetre("MonAddonFrame", "Mon add-on", 400, 300)
local t = AC.Texte(f, "CarnetPetit")            -- les couleurs prévues pour le fond sombre du jeu (|cff…, liens d'objets)
t:SetText("|cff59cc73Prêt|r · " .. AC.NomObjet(2840)) -- sont traduites en encres ; GetText rend le texte d'origine
local b = AC.Bouton(f); b:SetText("Lancer"); b:Principal()   -- b:Actif(true) : le choix en cours
local c = AC.Carte(f, { genre = "Button" }); c:Lisere("olive"); c:Choisie(true)
AC.Onglets(f, { "Route", "Achats" }, function(i) PanelTemplates_SetTab(f, i) end)
```

Une couleur garde son sens partout : olive = vas-y, ambre = attends, brique = alerte, ardoise = information, prune = le choix
en cours ou ce qui t'attend, taupe = secondaire. Dans une barre, plein = c'est là, hachuré (`AC.Hachures`) = il le faut
encore. La liste complète : l'en-tête d'`AzerothCommune.lua`.

## Les questions

Les données relevées se lisent par des questions (ADR 0005 de l'atelier, #128) : des fonctions simples du global, appelées
avec un point, qui répondent en mots du langage commun, jamais avec les tables de stockage du socle. Poser une question
souscrit à ses types de données : rien à déclarer. Une réponse calculée est une copie ; la base des recettes, la base des
quêtes et les lignes de `Cours` sont les vraies tables, en lecture seule. La liste complète, la forme de chaque réponse et
celle des deux bases : l'en-tête d'`AzerothCommune.lua`.

```lua
local AC = AzerothCommune
AC.Inventaire(guid)        -- { [itemID] = { sacs, banque, courrier, equipe } } ; nil = le connecté (sacs à l'instant)
AC.Metiers(guid)           -- { [métier] = { rang, max, connues = { [clé] = true } ou nil } }
AC.QuiSaitFabriquer(clé)   -- { GUID, … }, le connecté d'abord
AC.Cours(id)               -- { min, qty, tiers } : la ligne de ton HV (scan du socle, sinon Auctionator, TSM, AuctionDB)
AC.EtatHV()                -- { scan, fournisseur, synchro, recu, lecture, demandeDepuis, prochain, aEcrire }
AC.ScannerHV()             -- demande le scan complet (HV ouvert, 15 min depuis le dernier) ; vrai si parti
AC.PrixAchat(id, qty)      -- coût, « marchand » ou « HV », partiel
AC.Depot(id, qty, heures)  -- le dépôt d'une annonce (2, 8 ou 24 h)
AC.Personnage(guid)        -- { guid, nom, niveau, faction } ; AC.Personnages() ; AC.MonPersonnage("Prénom")
AC.Objet(id)               -- { nom, lien, prixRevente } ; AC.NomObjet(id) : lien, nom ou « objet <id> »
AC.TrouverObjet(texte)     -- un lien, un ID, un nom d'objet (relevé, catalogue, arrivé du serveur) ou de recette
AC.ChercherObjets(texte, max) -- { { id, name, fabricable }, … }
AC.BaseDesRecettes()       -- { [clé] = recette } ; AC.BaseDesQuetes() : { [questID] = quête }
AC.MaitresDuMetier(métier) -- { { pnj, nom, carte, x, y, faction, services }, … }, et le lot de Fabrikao
AC.QuandChange("Metiers", function(question) end) -- aussi « Cours », « EtatHV »
AC:QuandAchatHV(function(id, quantite, prix, guid) end) -- chaque achat immédiat confirmé à l'HV (prix total en cuivre)
AC:QuandLettreEnvoyee(function(guid, nom, objets, lettre) end) -- chaque lettre dont le jeu confirme l'envoi : guid du
                                                   -- destinataire (nil s'il n'est pas l'un de tes personnages relevés)
AC.Ecarts()                -- les maîtres et marchands vus en jeu qui contredisent la réserve des recettes (Diagnostic)
AC.Conteneurs(AC.EstSac)   -- les sacs du jeu, lus à l'instant : { [nom] = { size, items = { { id, count, link } } } }
```

Les lignes de l'HV et les prix des marchands sont gardés le temps d'une image (mille prix dans un calcul, sans saccade),
vidés à chaque relevé. La base des recettes est la même table tant qu'aucun relevé ne la change (fenêtre de métier,
maître vu) ; la poser souscrit aussi aux maîtres de métier, d'où vient `prix_maitre`.

Les types de données sont internes au socle (sa souscription, `/ac souscriptions`) : inventaires, métiers et
compétences, recettes connues (par personnage) ; base des recettes, base des quêtes, maîtres de métier, marchands, cours
de l'HV, objets. Les réputations, les quêtes terminées, les prix des vols et les add-ons installés, que personne ne
lisait, ne sont plus relevés (#129).

### Base des recettes

Les recettes vues sur tous les persos (relevé direct, sans champ `provenance`), puis la réserve du socle, extraite du
client (`provenance` « extrait du client »), pour les objets qu'aucune recette vue ne fabrique, et les enchantements
d'objet (`output` nil : ne pas indexer par objet sans le tester). `level` = compétence pour l'apprendre (de la réserve, ou
d'un maître relevé) ; `level_provenance` = « règle » (rang Classic − (jaune Classic − jaune Forever)), « incertaine »
(ajout de Forever ou seuils incomplets : Fabrikao), « patron » (compétence requise du patron, client), « extrait du
client » (d'emblée) ou « relevé direct » (maître relevé) ; `yellow`, `grey` = seuils jaune et gris du client (réserve
seule ; vert = (jaune + gris) / 2) ; `source` = « d'emblée », « maître », « patron vendu », « retirée » ou « inconnue »
(où l'apprendre), `source_provenance` = « extrait du client », « source externe » (Fabrikao) ou « relevé direct » (maître
de l'atelier) ; `pattern_price` = prix du patron vendu (cuivre, nil sans) ; `cooldown` = temps de recharge (secondes, 0
sans) ; `cast` = temps d'incantation (secondes, du client ; nil sans) ; `outils` = les outils demandés (du client ; nil
sans) : `{ { nom (« Marteau de forgeron »), objets = { objet qui convient, … } }, … }`. Ces champs viennent de la réserve,
même pour une recette vue qu'elle connaît. Souscrite seule, la fenêtre de métier relève les recettes vues, pas les
connues du perso ; le relevé des recettes connues sans fenêtre de métier interroge les recettes vues et la réserve.

### Base des quêtes

Les quêtes que ta faction peut prendre, non liées à un perso (#43, #111) ; rien n'est relevé en jeu. Une seule de ces deux
provenances, jamais mélangées :

- QuestieDB installé et compatible (contrat 4) : sa base lue en direct, construite à la première question, pour la
  faction du perso connecté (corrections de faction de QuestieDB comprises), noms dans la langue du client ;
- sinon la réserve, la sortie du même convertisseur sur QuestieDB, celle de la faction du perso ; rien n'en est construit
  tant que QuestieDB est retenu ; faction encore inconnue : rien. QuestieDB incompatible : la réserve, et la sonde
  « QuestieDB » prévient une fois.

Champs d'une quête :

```lua
-- nom : la langue du client en direct, français dans la réserve (traductions de QuestieDB), sinon anglais. zone : l'areaID
-- (C_Map.GetAreaInfo pour son nom) ; négative : une catégorie de quête de QuestieDB (classe, métier…) ; nil : inconnue.
-- races : liste des raceID (select(3, UnitRace("player")) ; 95 : Skyborne de l'Alliance, 96 : de la Horde), classes :
-- liste des classID (select(3, UnitClass("player"))), nil : toutes ; toute une faction : sa liste explicite (Alliance :
-- {1, 3, 4, 7, 95}).
-- prerequis : quêtes à avoir toutes terminées ; prerequis_un : il suffit d'en avoir terminé une. suites : la suite de
-- QuestieDB et les quêtes qui ont celle-ci en prérequis ; amorces : quêtes facultatives qui y mènent (pas des prérequis).
-- Listes de questID, nil quand vides ; suites, amorces : seulement des quêtes de la base ; prerequis, prerequis_un : tels
-- quels dans QuestieDB (une quête de l'autre faction, absente de la base, peut y être : d[p] nil ; un ID négatif dans 2
-- quêtes).
-- donneur = { pnj ou objet (son ID ; un objet du monde : coffre, stèle…),
-- nom, carte (uiMapID), x, y (pourcentage de la carte) } : le premier donneur, un PNJ amical pour la faction d'abord, à sa
-- première apparition dans la zone de la quête (sinon la première listée ; x, y nil dans une instance) ; nil sans donneur.
-- objet : l'objet qui donne la quête (nil sans). origine = { nom (de l'objet), pnjs (les PNJ qui le lâchent), objets (les
-- objets du monde qui le contiennent) } : noms français sinon anglais, 3 au plus chacun, nil quand vides (« lâché par les
-- kobolds ») ; nil sans objet de départ.
```

### Personnage

Un personnage est identifié par son GUID (`UnitGUID`) : unique, fourni par le serveur, il survit à un renommage. Son nom,
« Prénom Nom » sur Forever, sert à l'afficher et à lui chuchoter (la forme que le serveur accepte, et qu'il donne comme
expéditeur d'un message d'add-on). Le jeu ne donne plus le royaume depuis le build 71037 : `AC.Royaume()` est le numéro
de serveur du GUID.

```lua
local p = AC.Personnage()        -- le personnage connecté : { guid = "Player-6942-014B6DDC", nom = "Belegard Marteaudefer" }
AC.Personnage(guid)              -- un personnage du joueur dont la base a la fiche, sinon nil
AC.Destinataire("Belegard Marteaudefer") -- pour un chuchotement : « Prénom Nom » (un « -Royaume » est retiré)
AC.Royaume()                     -- « 6942 » : le numéro de serveur du GUID, sondé (rouge pour 0 ou sans GUID)
AC.Faction()                     -- « Alliance » ou « Horde », sondée
```

Sur Forever, le 2e retour de `UnitName`, `UnitFullName` et `GetUnitName(unité, true)` est le nom de famille, pas le
royaume. Au prénom seul, un chuchotement échoue (« Aucun joueur nommé 'Belegard' ») ; « Prénom-Royaume » est lu comme
un nom de famille.

### Sondes

Chaque relevé et chaque lecture d'état de combat déclarent leur sonde et la vérifient à chaque fois ; une sonde rouge
prévient dans le chat une fois par session, sans rien corriger (pas de mode dégradé : on débugge). Rien n'est sauvegardé.
Les sondes de combat sont dans le même registre, après celles du relevé.

```lua
AC.Sondes()            -- { { nom, attente, etat = "vert" | "rouge" | "pas encore vue", valeur, heure, build }, … }, aussi par nom
AC.RelancerSondes()    -- refait les relevés sans contexte (aussi à la connexion) ; rend AC.Sondes()
-- un relevé du socle : ns.declarerSonde(nom, attente, verifier, relever), ns.sonder(nom, ...) (privés)
```

### Suivi (état de combat)

L'état de combat, ce que le jeu dit à l'instant (portée de la cible…), se lit aussi par le socle (ADR 0003 de l'atelier) :
un add-on **suit** une lecture, le socle le rappelle à chaque changement et sonde chaque lecture. Distinct de la
souscription : rien n'est relevé ni gardé, le suivi ne dure que la session.

```lua
AC:Suivre("portée", function(valeur) end) -- fn(valeur) tout de suite, puis à chaque changement ; true, ou false et la raison
                                          -- (« lecture inconnue », « pas une fonction » : rien n'est suivi)
-- ns.nePlusSuivre("portée", fn) : fn n'est plus rappelé (privé : aucun add-on ne l'appelle encore)
AC:PVDuFamilier(courbe)                  -- les PV du familier passés par courbe (C_CurveUtil.CreateCurve), évaluée par le jeu :
                                         -- un nombre ou une valeur secrète, tel quel (pour SetAlpha…) ; nil sans familier
```

- **nil = inconnu, jamais « non »** : pas de cible, une réponse qui ne tranche pas, une API absente ou en erreur.
- **Une valeur secrète** (`issecretvalue`) ne sert jamais à un calcul. Une lecture qui la rend la passe telle quelle, pour
  l'affichage seulement ; la portée et le familier, eux, sont calculés : une réponse secrète y donne nil, et la sonde la
  note « secret ».
- **Une table rendue** (le familier, le swing) est partagée entre les suiveurs : la lire, jamais la modifier. Elle n'est
  rappelée que si un de ses champs change ; un champ secret ne se compare pas : rappelée à chaque relecture.
- **La session seulement** : rien n'est sauvegardé. Le socle n'écoute le jeu (événements, relecture périodique) que pour
  les lectures suivies ; le dernier suiveur parti, il cesse.
- **La valeur du moment** : chaque `Suivre` relit le jeu, il ne rend pas une valeur gardée d'avant.
- **Une fonction suivie deux fois n'est inscrite qu'une fois** : un seul rappel par changement ; chaque `Suivre` la
  rappelle tout de suite.
- Un rappel qui plante ne prive pas les autres (erreur rendue au gestionnaire du jeu).

| Lecture | Valeurs | Comment le socle la lit |
|---|---|---|
| `portée` | `"tir"`, `"zone morte"`, `"mêlée"`, `"trop loin"`, nil | le test de portée natif du swing timer, activé à chaque suivi et réarmé à chaque changement de cible tant qu'elle est suivie (`C_SwingTimer.EnableRangeCheck` pour la mêlée et le tir : sans lui, il ne répond pas ; la barre de swing du jeu ou un autre add-on peut le couper), relu à `PLAYER_SWING_RANGE_UPDATE`, au changement de cible et toutes les 0,2 s ; replis quand il ne dit rien : la portée de Coupure d'ailes pour la mêlée (jamais l'Attaque du raptor, qui répond « à portée » à distance de tir), celle du Tir automatique pour le tir ; ni mêlée ni tir : le test « suivre » (`CheckInteractDistance`, 28 m) sépare zone morte et trop loin. Sans cible attaquable : nil. Les replis sont des sorts de chasseur : pour une autre classe, sans le natif, nil |
| `familier` | `{ present, mort, humeur, nourritures, grondement }`, nil | `present` : `UnitExists("pet")` ; `mort` : `UnitIsDead("pet")`, seulement si le familier est là (absent, il peut être renvoyé ou mort sans corps : le jeu ne le dit pas, `mort` reste nil) ; `humeur` : 1er retour de `C_PetInfo.GetPetHappiness`, 1 (mécontent), 2 (content) ou 3 (heureux) ; `nourritures` : `C_PetInfo.GetPetFoodTypes`, les types qu'il mange, noms du client (« Viande »…) ; `grondement` : le lancement automatique du Grondement, 6e retour de `GetPetActionInfo` sur la case de la barre du familier qui porte son nom (nil s'il n'y est pas). Relu à `UNIT_PET`, `UNIT_HAPPINESS`, `PET_UI_UPDATE`, `PET_BAR_UPDATE` et toutes les secondes (la mort n'a pas d'événement sûr). Chaque champ nil quand sa réponse ne tranche pas ; la lecture entière nil quand le jeu ne dit pas si le familier est là |
| `swing` | nil tant que rien n'est venu, puis une table neuve à chaque changement (jamais modifiée ensuite) : `actif` (true au début du tir répété, false à sa fin : Tab, cible morte… ; nil avant), `tir` (`GetTime()` du dernier tir parti), `duree` (secondes jusqu'au tir suivant, corrigées de la hâte par le jeu ; secrète : passée telle quelle), `immobile` (secondes, à la fin de `duree`, où il faut rester immobile : 0,5 s à la vitesse de base de l'arme, réduite par la hâte ; nil si inconnue), `preparation` (`GetTime()` du dernier envoi du Tir auto) | `PLAYER_SWING` (seulement le type Tir), `UNIT_SPELLCAST_SENT` du Tir automatique (75 : Forever n'envoie pas de début de sort pour lui), `START_AUTOREPEAT_SPELL` et `STOP_AUTOREPEAT_SPELL` ; la vitesse de base est le nombre au bout d'une ligne de droite de l'infobulle de l'arme à distance (`C_TooltipInfo.GetInventoryItem`, emplacement 18). Pas d'auto-calibrage de la latence |
| `mana` | un nombre, une valeur secrète (en combat), nil | `UnitPower("player", 0)`, relu à `UNIT_POWER_FREQUENT` du joueur. Secrète, elle passe telle quelle (pour un `StatusBar:SetValue`, jamais un calcul) et rappelle à chaque relecture, sans être comparée |
| `mana max` | un nombre, une valeur secrète, nil | `UnitPowerMax("player", 0)`, relu à `UNIT_MAXPOWER` du joueur ; secrète, comme `mana` |
| `coût des formes` | `{ [ID du sort] = coût en mana }` | pour chaque forme du druide connue (Ours 5487, Ours redoutable 9634, Félin 768, Voyage 783, Aquatique 1066, Sélénien 24858) et Shifting Power (1322605), le coût en mana de `C_Spell.GetSpellPowerCost`, lu **hors combat seulement** (`SPELLS_CHANGED`, sortie de combat, gain de niveau) et gardé pour le combat, la session seulement. Une forme manque : pas connue, ou coût illisible. Un nombre, jamais secret : de quoi poser les bornes d'une barre |
| `pas assez de mana` | `{ [ID du sort] = true / false }` | pour les mêmes sorts, le 2e retour de `C_Spell.IsSpellUsable` (le jeu dit « pas assez de mana »), relu à `SPELL_UPDATE_USABLE`, `SPELLS_CHANGED` et `UNIT_POWER_FREQUENT` du joueur. Un sort manque : pas connu, ou réponse qui ne tranche pas (secrète…) |
| `munitions` | le compte (nombre), `0` sans munitions placées, `false` si l'arme n'en utilise pas, nil | `UnitUsesAmmo("player")`, puis le compte de l'emplacement de munitions (`GetInventoryItemCount`) ; s'il ne répond pas ou répond 1, celui de cet objet dans les sacs (`C_Item.GetItemCount`). Relue à `BAG_UPDATE`, `PLAYER_EQUIPMENT_CHANGED` et `UNIT_INVENTORY_CHANGED` du joueur |
| `aspect` | `"faucon"`, `"singe"`, `"guépard"`, `"meute"`, `"bête"`, `"nature"`, `"aucun"`, nil | chaque aspect cherché par son nom (celui du client, par l'ID de son premier rang : tous les rangs) dans tes auras (`C_UnitAuras.GetAuraDataBySpellName`, filtre `HELPFUL\|PLAYER`). Rien trouvé : `"aucun"` hors combat, ou en combat si `C_Secrets.ShouldSpellAuraBeSecret` dit non pour chaque aspect ; sinon nil. Relue à `UNIT_AURA` du joueur et à la fin du combat. Vipère et Faucon du dragon : pas lus (non confirmés sur Forever) |
| `pv du familier` | un nombre de 0 à 100, ou une valeur secrète (en combat comme hors combat), nil | `UnitHealthPercent("pet", true, courbe)` avec une courbe 0 → 0, 1 → 100 : le pourcentage, calculé par le jeu (`CurveConstants.ScaleTo100` n'existe pas sur Forever), passé tel quel, pour l'affichage seulement (`SetFormattedText`) ; nil sans familier (`UnitExists("pet")`) ou quand le jeu ne répond pas. Écouté à `UNIT_HEALTH` et `UNIT_MAXHEALTH` du familier seul, et relu toutes les secondes (familier appelé ou renvoyé). Un seuil se fait par `AC:PVDuFamilier(courbe)` : la courbe du suiveur, évaluée par le jeu, rendue telle quelle (pour `SetAlpha`) |
| `déplacement` | `true` (le joueur bouge), `false`, nil | `IsPlayerMoving()` (lisible en combat, sans drapeau secret dans la doc Forever), puis le dernier `PLAYER_STARTED_MOVING` (true) ou `PLAYER_STOPPED_MOVING` (false) : l'événement fait foi (rien ne garantit qu'`IsPlayerMoving` y réponde déjà la nouvelle valeur). Avant tout événement, une réponse secrète, absente ou en erreur : nil |

Un événement partagé par deux lectures reste écouté tant que l'une d'elles est suivie ; les événements `UNIT_*` des
lectures du joueur (du familier pour ses PV) ne sont écoutés que pour lui.

Sondes `mana` et `mana max` : un nombre, ou « secret » (noté ainsi, jamais la valeur) : vertes ; absente, en erreur ou
autre chose : rouges. Sondes `coût des formes` et `pas assez de mana` : une note par sort, dans l'ordre ci-dessus (Ours…
Shifting Power), « pas connue », la réponse, « secret », « sans mana », « absente » ou « erreur : … » ; vertes quand chaque
sort connu rend un nombre (le coût, hors combat) ou oui / non. Toutes se relancent sans suivi (`AC.RelancerSondes()`,
Diagnostic) ; le coût ne se relit pas en combat.

Sonde `portée` : les sept réponses du jeu (cible, attaquable, natif mêlée, natif tir, Coupure d'ailes, Tir automatique,
« suivre ») sont oui, non ou nil : ni absentes (une fonction du jeu disparue, notée « absente »), ni secrètes, ni en erreur ;
`valeur` les note dans cet ordre. Elle se relance aussi
sans suivi (`AC.RelancerSondes()`, Diagnostic) : cible un monstre pour voir ce que le jeu répond.

Sonde `familier` : `UnitExists` et `UnitIsDead` sur le familier rendent oui, non ou nil ; `GetPetHappiness` une humeur de
1 à 3 ou rien ; `GetPetFoodTypes` une liste de noms (notée `{ n, … }`) ou rien : ni absents, ni secrets, ni en erreur.
Relançable sans suivi : familier appelé, mort, puis renvoyé. Elle note aussi le lancement automatique du Grondement (oui,
non ou rien).

Sonde `pv du familier` : `UnitExists("pet")` rend oui, non ou nil ; le familier là, `UnitHealthPercent` rend un nombre ou
une valeur secrète (notée « secret », verte : c'est attendu) : ni absente, ni en erreur, ni sans courbe (`C_CurveUtil`).
Vérifiée aussi à chaque `PVDuFamilier`. Relançable sans suivi : familier appelé, en combat et hors combat.

Sonde `swing` : à chaque coup suivi, la durée et le type de `PLAYER_SWING`, puis (pour un tir) la vitesse de base de
l'arme ; verte sur une durée positive, un type 0, 1 ou 2 et une vitesse positive ; rouge sur une valeur secrète (notée
« secret »), une vitesse « illisible », une fonction « absente » ou en erreur. Elle demande un coup : « pas encore vue »
d'ici là, `RelancerSondes` ne la relance pas.

Sonde `munitions` : `UnitUsesAmmo` (oui, non ou nil), puis l'ID et le compte de l'emplacement de munitions, et le compte
de cet objet dans les sacs (un nombre ou rien). Sonde `aspect` : le combat (`InCombatLockdown`, oui ou non), puis pour
chaque aspect, dans l'ordre du tableau, la réponse des auras (`true` : trouvé, nil : rien ; « pas de nom (ID) » quand le
client ne connaît plus l'ID) et celle de `ShouldSpellAuraBeSecret` (oui ou non). Pour les deux : ni absentes, ni
secrètes, ni en erreur.

Sonde `déplacement` : `IsPlayerMoving()` rend oui ou non ; « secret », « absente » ou « erreur : … » : rouge.
Relançable sans suivi.

### Fournisseurs (cours de l'HV)

Un fournisseur tient un type de données pour le joueur : l'API publique d'un autre add-on d'abord, à défaut ses
SavedVariables (fragile, si sa licence le permet), en dernier le scan du socle (nommé « GameData » dans `sources` et
`champs`). On ne copie pas ce qui est lourd et qu'un fournisseur tient déjà ; ce que le scan du socle vient de voir est
gardé et fait foi.

- **Avec un scan du socle pour ton HV** : `min`, `qty`, `auctions`, `tiers` de son dernier scan, « relevé direct » ;
  un objet absent de ce scan est plus en vente (`min` nil, `qty` 0), même si un autre add-on l'a « vu » récemment.
  `hist` : AuctionDB dès qu'il en a un, même ancien (un historique de plusieurs jours reste juste), sinon celui du
  socle ; le socle n'en garde pas de copie quand AuctionDB a scanné l'HV il y a moins de 6 h (`ns.champsARelever`).
- **Sans** (pas encore de scan de cet HV) : les fournisseurs seuls ; ni scan ni fournisseur : « pas encore relevé ».

| Champ | Fournisseurs, dans l'ordre (sans scan du socle) |
|---|---|
| `min` (prix unitaire le plus bas) | Auctionator (`Auctionator.API.v1`, seulement si son âge est 0) > TSM (`TSM_API`, non essayé) > AuctionDB |
| `qty` (quantité en vente), `hist` (`{ {heure, min, qté}, … }`) | AuctionDB |
| `age` | Auctionator : jours depuis qu'il a vu l'objet |

- L'âge 0 d'Auctionator veut dire **« vu aujourd'hui »** (jour calendaire, toute recherche du jour), pas « vu au dernier
  scan » : c'est le mieux qu'il dise ; un âge plus grand : plus en vente (`min` nil, `age` rendu).
- AuctionDB (SavedVariables, fragile ; GPL v3 dans son LICENSE, LGPLv3 dans son TOC) : un point qui n'est pas du dernier
  scan de la maison (ou plus récent : persos de confiance) veut dire plus en vente (`min` nil, `qty` 0), l'historique
  reste. Sa `qty` compte aussi les enchères sans achat immédiat ; celle du socle, seulement l'achat immédiat.
- Un autre add-on ne dit pas sous quel build il a relevé : son lot n'a ni build ni date.

## La base (l'ex-GameData)

Les données relevées, scannées en jouant, dans les SavedVariables du socle (`WTF/…/SavedVariables/AzerothCommune.lua`,
au `/reload` ou à la déconnexion) ; seulement les types auxquels un add-on a souscrit. Neuves depuis la fusion : rien
n'est repris de celles de GameData.

- `AzerothCommuneDB.chars[GUID]` : chaque perso, avec son nom ; fiche (nom, royaume, niveau, faction), équipement, sacs,
  banque, courrier, métiers, recettes connues (les monnaies, les compétences d'armes et, dans la fiche, classe, race,
  guilde, or, XP et zone ne sont plus relevées, #133 : leurs données d'avant sont purgées au chargement). Un perso n'est lisible que connecté ; banque, courrier et recettes ne se
  lisent que fenêtre ouverte.
- `AzerothCommuneDB.recipes / trainers / vendors`, `AzerothCommuneMarket[maison de l'HV]` (dernier scan
  de l'HV), `AzerothCommuneItems.items[itemID]` (tous les objets du jeu, en tâche de fond).
- Chaque lot porte sa provenance, le build du client et sa date ; un lot figé sous un autre build est marqué peut-être
  périmé au chargement.

Commande `/ac` :

| Commande | Effet |
|---|---|
| `/ac` | le résumé : persos, objets, commerce, erreurs de relevé |
| `/ac souscriptions` | chaque type de données : souscrit ou non, relevé ou non, données gardées (aussi sur la page « Azeroth Commune » des options) |
| `/ac souscrire <type\|tout>` | y souscrire soi-même (pour ses exports) |
| `/ac effacer <type>` | effacer les données d'un type |
| `/ac objets` | scan des objets du jeu en marche ou en pause |
| `/ac export <clé>` | photographier un export en grilles (image nommée `ac-<clé>`) ; sans clé : la liste des clés |

## Outils communs

Appel avec un point (ce sont des fonctions, pas des méthodes : elles servent telles quelles de `fmt` à un tableau).
Le socle ne garde que la place et la taille des fenêtres (`AzerothCommuneDB.fenetres[nom]`, pour le compte) ; le reste
de ce qui doit durer est une table de l'add-on, passée en paramètre.

```lua
local f = AC.Fenetre("MonAddonFrame", "Titre", 600, 400)      -- cadre du jeu sans portrait, titre, croix, Échap (cachée)
                                     -- poignée en bas à droite ; 600 × 400 = départ et minimum ; place et taille retenues
f:SetWidth(largeur + 50)             -- une largeur fixée après coup (d'après un tableau) relève le minimum ; une hauteur est prise telle quelle
AC.Fenetre("MonAddonListe", "Liste", 290, 80, { redimensionnable = false,   -- pas de poignée, taille gérée par l'add-on,
  place = { "TOPRIGHT", Minimap, "TOPLEFT", -12, -20 } })    -- place retenue si déplacée ; sinon place (le centre par défaut)
local l = AC.Fenetre("MonAddonSuivi", nil, 270, 80, { cadre = false, place = … }) -- un affichage informatif (pas une
                                     -- fenêtre) : cadre nu, sans titre, croix, poignée ni Échap ; seule la place est retenue
l:DeplacePar(entete)                 -- glisser cet enfant (l'en-tête, une ligne) déplace le cadre et retient sa place
local t, largeur = AC.Tableau(f, colonnes, { name = "objets", sort = "prix", store = MonAddonDB.sort })
t:SetData(lignes)                                              -- en-têtes cliquables, tri gardé dans store[name]
                                     -- colonne { …, extensible = true } (une au plus) : prend la largeur libre de la fenêtre
                                     -- tri : vides en bas, égalités dans l'ordre d'arrivée
AC.Argent(c), AC.ArgentCourt(c), AC.ArgentSigne(c)           -- montants (court : pour une case de tableau)
AC.ChercherObjets(texte, max)        -- { { id, name, fabricable }, … } : les objets dont le nom contient texte (2 lettres
                                     -- au moins, 8 par défaut), parmi les objets (vus, et tout le catalogue extrait du client
                                     -- s'il est là) et ceux que fabrique la base des recettes (jamais vus : par le nom de leur
                                     -- recette) ; fabricables d'abord, puis ceux qui commencent par texte.
AC.RechercheObjets(parent, qty, onPick, w) -- la barre de recherche (champ, validation) : suggestions de ChercherObjets,
                                     -- flèches, Entrée ou Tab, clic ; Entrée sans suggestion : TrouverObjet ; objet déposé
                                     -- choisi aussitôt ; onPick(id, quantité lue dans l'EditBox qty) ; w : 280 par défaut
AC.RecevoirObjet(cadre, onObjet)     -- un objet des sacs déposé sur le cadre : rendu à son sac, onObjet(id)
local g = AC.PlacerArbre(cases, liens, bandes, dims) -- l'Arbre, placé sans rien dessiner : cases { key, band, index (racine) },
                                     -- liens { from, to, text, color, thick, hidden }, bandes { key, title, color } dans l'ordre ;
                                     -- écrit col et y sur chaque case, path (relais dans chaque étage sauté) sur chaque lien
local arbre = AC.Arbre(f, { case = function(case, cadre) … return cadre end }) -- la toile qui défile (molette, glisser) ;
arbre.zone:SetAllPoints(…)           -- la fonction de case crée le cadre (cadre nil) sur arbre.toile, puis le remplit à chaque dessin
arbre:Dessiner(g)                    -- cases placées à leur taille, liens en S, rectangles et en-têtes des bandes
AC.Capturer(cadre, libellé), AC.BoutonCapture(cadre, libellé, x, y) -- photo de l'écran avec repères magenta
AC.Exporter(valeur, "nom")           -- une table Lua photographiée en grilles de couleurs (tools/crop_captures.py)
```

Le bouton loupe (capture) des fenêtres n'apparaît que si un add-on le demande (`AC.captureDansLesFenetres`, posé par
Diagnostic, l'add-on de debug). `Capture.lua` se charge aussi seul hors du jeu (`AzerothCommune = {}` puis le fichier :
`AC.PagesExport`, `AC.GrilleExport`).

## Regroupement en jeu

Les add-ons Azeroth Commune présents se regroupent : **un seul bouton de minicarte** « Azeroth Commune » et **une seule
entrée** dans les options du jeu (Options > Add-ons). L'entrée est la page du socle : les add-ons présents, les
souscriptions et l'état des données relevées (bouton « Actualiser ») ; chaque add-on a sa sous-page. Le socle n'a pas de
ligne dans le menu du bouton. Seul à côté du socle, un add-on garde son icône sur le bouton et le clic l'ouvre.

```lua
AC.Regrouper{ nom = "Négoce", dossier = "Negoce", icone = "Interface\\Icons\\INV_Misc_Coin_01",
  ouvrir = ns.ouvrir,                         -- clic sur le bouton (seul) ou sur sa ligne du menu
  reglages = function(page, ancre) end,       -- facultatif : ses réglages, posés sur sa page sous le bouton « Ouvrir »
  store = function() return NegoceDB end,     -- facultatif : où garder l'angle du bouton (minimap_angle)
  outils = {                                  -- facultatif : une ligne par outil, sous celle de l'add-on dans le menu
    { libelle = "Journal", ouvrir = fn, fenetre = "NegoceLedgerFrame" } }, -- fenetre déjà ouverte : elle passe devant
  exports = {                                 -- facultatif : ce que l'add-on sait photographier en grilles
    { cle = "journal", libelle = "Journal", description = "…", donnees = function() return {} end } } }
```

`AC.Exports()` rend les exports du socle puis ceux de tous les add-ons regroupés, dans l'ordre d'arrivée (`cle`,
`libelle`, `description`, `donnees`, `addon`) ; l'add-on d'atelier Diagnostic les liste et les lance, et
`/ac export <clé>` les photographie.

Bouton : clic = l'add-on seul, sinon la liste des add-ons et de leurs outils ; clic droit = les réglages ; glisser = le
déplacer. L'angle est écrit dans le store de chaque add-on regroupé et lu dans le premier qui en a un. Tout se construit
à l'entrée en jeu, une fois ; les pages n'ont ni `OnShow` ni `OnRefresh` (rien à nous quand on ferme les options).

## Développement

Lien symbolique de ce dossier dans `Interface/AddOns/` du jeu, `/reload` suffit. Vérifier, depuis le dossier des
add-ons :

- `luajit AzerothCommune/check.lua` : logique, bouchons de l'API WoW ; lance les tests de chaque module (`check/<Module>.lua`) ;
  vérifie aussi qu'aucun fichier chargé du socle n'appelle LibStub ni GameDataAPI, que le global est exactement l'en-tête
  d'`AzerothCommune.lua`, que chaque type déclare une sonde par relevé, que `check/` n'est ni dans la TOC ni dans le zip, et qu'aucun add-on
  voisin (les dossiers d'à côté) ne nomme un nom retiré du global ni les SavedVariables du socle. Avec des dossiers en
  arguments (`luajit AzerothCommune/check.lua Handshake Negoce
  BeAGoodPal/BeAGoodPal`), que leurs fichiers chargés n'appellent plus `LibStub("LibCommune-1.0")` ni `GameDataAPI`.
- `tools/sim.sh test AzerothCommune` (atelier) : les tests de `tests/` dans le simulateur (jamais dans la TOC).

Les tests d'un add-on remplissent le socle par l'adapter de test, en forme des réponses de ses questions, sans écrire dans
ses SavedVariables (mode d'emploi complet en tête de `tests/adaptateur/socle.lua`) :

```lua
-- luajit, dans <AddOn>/check.lua (depuis le dossier des add-ons) : le socle chargé comme le jeu, bouchons WoW qui manquent
local AC = dofile("AzerothCommune/tests/adaptateur/socle.lua")
-- simulateur : tools/sim.sh test <AddOn> le monte ; local AC = AzerothCommuneTest (chaque test repart de l'état d'origine)
AC.remplir{ inventaires = { [AC.moi()] = { [2772] = { sacs = 20 } } }, cours = { [2772] = { min = 95, qty = 40 } } }
assert(AzerothCommune.Inventaire()[2772].sacs == 20)
AC.signaler("Metiers")     -- un relevé simulé : les fonctions de QuandChange("Metiers") rappelées
```

Sous luajit, l'adapter pose aussi les bouchons de `C_AuctionHouse`, `SendMail` et `GetSendMailItem*` qui manquent : les
sondes « achat HV » et « lettre envoyée » ne disent rien au chargement.
