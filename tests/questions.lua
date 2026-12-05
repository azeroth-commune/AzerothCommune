-- Les questions du socle (#128) dans le simulateur, avec l'adapter de test (AzerothCommuneTest, monté par tools/sim.sh) : le
-- vrai socle chargé dans l'interface Forever simulée, rempli en forme des réponses, puis interrogé ; chaque test commence sur
-- l'état d'origine du socle (ses SavedVariables), que remplir ne fait que remplacer le temps du test.
local AC = AzerothCommuneTest
local ORIGINE = AzerothCommuneDB -- les SavedVariables du socle au chargement de ce fichier

local QUESTIONS = { "Inventaire", "Metiers", "QuiSaitFabriquer", "Cours", "EtatHV", "PrixAchat", "Depot", "Personnage",
  "Personnages", "MonPersonnage", "Objet", "TrouverObjet", "ChercherObjets", "BaseDesRecettes", "BaseDesQuetes",
  "MaitresDuMetier", "QuandChange" }

test("les questions sont sur le global, l'adapter de test est monté", function()
  for _, q in ipairs(QUESTIONS) do assertType("function", AzerothCommune[q]) end
  assertType("table", AC)
  assertType("function", AC.remplir)
end)

test("remplir : les vraies questions répondent, en forme des réponses", function()
  local lib, moi = AzerothCommune, UnitGUID("player")
  local alt = "Player-" .. moi:match("^Player%-(%d+)%-") .. "-00000A17" -- un autre de mes personnages, du même royaume
  AC.remplir{
    personnages = { [alt] = { nom = "Durgan Bourselourde", niveau = 42, faction = "Horde" } },
    inventaires = { [moi] = { [3575] = { sacs = 20, banque = 5 } }, [alt] = { [2772] = { courrier = 4 } } },
    metiers = { [alt] = { Forge = { rang = 50, max = 75, connues = { [2662] = true } } } },
    cours = { [3575] = { min = 300, qty = 40, tiers = { { price = 300, qty = 40 } } } }, scan = "05/12 10:00",
    marchands = { [2880] = 100 },
    recettes = { [2662] = { profession = "Forge", name = "Cuirasse en cuivre", output = 2852, reagents = { { id = 2840, qty = 8 } } } },
    objets = { [3575] = { nom = "Barre de fer", prixRevente = 100 } },
    maitres = { Forge = { { pnj = 5, nom = "Forgeron", services = { { nom = "Forge de compagnon", competence = 50, prix = 450 } } } } },
  }
  local inv = lib.Inventaire()
  assertEquals(20, inv[3575].sacs) -- les sacs du connecté : ceux du jeu, posés par l'adapter
  assertEquals(5, inv[3575].banque)
  assertEquals(4, lib.Inventaire(alt)[2772].courrier)
  assertEquals(50, lib.Metiers(alt).Forge.rang)
  assertEquals(alt, lib.QuiSaitFabriquer(2662)[1])
  assertEquals(300, lib.Cours(3575).min)
  assertEquals("05/12 10:00", lib.EtatHV().scan)
  assertEquals(200, (lib.PrixAchat(2880, 2)))
  assertEquals(60, lib.Depot(3575, 1, 24)) -- 100 × 20 % × 3 × 1, le dépôt pas mesuré
  assertEquals("Barre de fer", lib.Objet(3575).nom)
  assertEquals(alt, lib.MonPersonnage("durgan"))
  assertEquals(42, lib.Personnage(alt).niveau)
  local base, n = lib.BaseDesRecettes(), 0
  for _ in pairs(base) do n = n + 1 end
  assertEquals(1, n) -- recettes données : la réserve remplacée
  assertEquals(2852, lib.TrouverObjet("cuirasse en cuivre"))
  assertEquals(450, lib.MaitresDuMetier("Forge")[1].services[1].prix)
  assertTrue(AzerothCommuneDB ~= ORIGINE)
end)

test("chaque test commence sur l'état d'origine du socle", function()
  assertTrue(AzerothCommuneDB == ORIGINE)
  -- sans remplir : ce que livre le socle (sa réserve des recettes), pas ce que le test d'avant avait mis
  local base, n = AzerothCommune.BaseDesRecettes(), 0
  for _ in pairs(base) do n = n + 1 end
  assertTrue(n > 1000)
end)

test("les bases rendues sont en lecture seule : une modification est signalée", function()
  AC.remplir{ recettes = { [3308] = { profession = "Minage", name = "Fondre l'or", output = 3577, reagents = {} } } }
  AzerothCommune.BaseDesRecettes()[3308].name = "touché"
  local ok, err = pcall(AC.verifier)
  assertFalse(ok)
  assertContains(err, "base des recettes, 3308 modifiée")
end)
