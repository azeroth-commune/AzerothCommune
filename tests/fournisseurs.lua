-- Fournisseurs des cours de l'HV dans wow-ui-sim (tools/sim.sh test AzerothCommune) : Fournisseurs.lua chargé par le TOC,
-- avec la base, et une fausse API d'Auctionator le temps d'un test (si le vrai Auctionator est chargé, il est remis après).
-- Le scan de l'HV de la base est la SavedVariable AzerothCommuneMarket, remplacée le temps d'un test. Les add-ons lisent le cours
-- par les questions Cours et EtatHV ; les fournisseurs sont privés (AzerothCommuneTest.ns).
local ns = AzerothCommuneTest.ns
test("Fournisseurs.lua est chargé avec le socle", function()
    assertType("function", ns.champsARelever)
    assertType("table", ns.fournisseurs["cours de l'HV"])
end)

test("cours de l'HV avec la base : son scan, son fournisseur, ou rien", function()
    local etat = AzerothCommune.EtatHV()
    assertType("table", etat)
    if etat.scan then assertType("string", etat.scan) print("dernier scan de ton HV : " .. etat.scan) end
    print("cours de l'HV : " .. (etat.fournisseur and ("par " .. etat.fournisseur) or etat.scan and "scan du socle" or "rien"))
end)

test("fausse API d'Auctionator, sans scan de la base : prix venus d'elle, provenance autre add-on", function()
    local lib = AzerothCommune
    local vrai, marche = Auctionator, AzerothCommuneMarket
    Auctionator = { API = { v1 = { GetAuctionPriceByItemID = function(_, id) if id == 2772 then return 95 end end,
        GetAuctionAgeByItemID = function(_, id) if id == 2772 then return 0 end end } } }
    AzerothCommuneMarket = {} -- la base sans scan de l'HV
    ns.viderCache()
    local ok, err = pcall(function()
        assertEquals(95, lib.Cours(2772).min)
        assertNil(lib.Cours(2772).tiers)
        assertEquals("Auctionator", lib.EtatHV().fournisseur)
        assertNil(lib.EtatHV().scan)
    end)
    Auctionator, AzerothCommuneMarket = vrai, marche
    assertTrue(ok, err)
end)

test("avec un fournisseur, la base garde toujours prix, quantité, annonces, paliers de son scan", function()
    local reste = ns.champsARelever("cours de l'HV")
    assertTrue(reste.min)
    assertTrue(reste.qty)
    assertTrue(reste.auctions)
    assertTrue(reste.tiers)
    if Auctionator then print("vrai Auctionator chargé : la base garde le prix") end
end)

test("scan de la base pour ton HV : sa date (EtatHV), sa ligne (Cours), et plus en vente pour un objet absent", function()
    local lib = AzerothCommune
    local marche = AzerothCommuneMarket
    local maison = ns.maisonHV() or "?" -- « n° de serveur-faction », la clé des scans de l'HV (LibCommune#35)
    AzerothCommuneMarket = { [maison] = { time = 1234, scanned = "2026-11-20 10:00:00", items = { [2772] = { min = 100, qty = 5 } } } }
    ns.viderCache()
    local ok, err = pcall(function()
        assertEquals("2026-11-20 10:00:00", lib.EtatHV().scan)
        assertNil(lib.EtatHV().fournisseur)
        assertEquals(100, lib.Cours(2772).min)
        assertEquals(0, lib.Cours(2589).qty)
    end)
    AzerothCommuneMarket = marche
    assertTrue(ok, err)
end)
