-- L'état du scan complet de l'HV (EtatHV, ScannerHV) dans wow-ui-sim.
local lib, ns = AzerothCommune, AzerothCommuneTest.ns
lib.EtatHV() -- la question souscrit au cours de l'HV : son relevé est fait

test("l'état du scan complet dans EtatHV (13/12 : plus de bouton sur l'HV, le Négoce l'affiche)", function()
    C_AddOns.LoadAddOn("Blizzard_AuctionHouseUI")
    assertNotNil(AuctionHouseFrame)
    assertNil(AzerothCommuneScanHV, "plus de bouton du socle sur l'HV")
    local m = AzerothCommuneMarket[ns.maisonHV()]
    AzerothCommuneMarket[ns.maisonHV()] = { time = time() - 60, items = {} } -- scanné il y a 1 min
    FireEvent("AUCTION_HOUSE_SHOW")
    local e = lib.EtatHV()
    assertNil(e.synchro)
    -- 14:00, ou 13:59 si l'horloge du jeu a passé une seconde depuis le scan posé (le chargement de l'HV peut la prendre)
    assertTrue(e.prochain == 840 or e.prochain == 839, tostring(e.prochain))
    assertEquals(false, lib.ScannerHV(), "trop tôt : rien demandé")
    AzerothCommuneMarket[ns.maisonHV()] = { time = time() - 3600, items = {} }
    assertEquals(0, lib.EtatHV().prochain)
    -- le scan arrive et se lit : à écrire par un /reload, le décompte du prochain
    local nb = C_AuctionHouse.GetNumReplicateItems
    C_AuctionHouse.GetNumReplicateItems = function() return 0 end -- lu d'un trait
    FireEvent("REPLICATE_ITEM_LIST_UPDATE")
    C_AuctionHouse.GetNumReplicateItems = nb
    e = lib.EtatHV()
    assertNil(e.synchro)
    assertEquals(true, e.aEcrire)
    assertEquals(900, e.prochain)
    AzerothCommuneMarket[ns.maisonHV()] = m
    FireEvent("AUCTION_HOUSE_CLOSED")
    assertNil(lib.EtatHV().synchro, "HV fermé")
end)

-- #122 : le serveur tarde (2 min 20 le 30/11/2026) : la demande attend sa réponse jusqu'à 3 min, le bouton reste sur
-- « demande » (EtatHV), ns.scanHVEnAttente() le dit, et aucun message ne conseille de recharger.
test("ScanHVEnAttente et EtatHV pendant les 3 min d'attente, sans conseil de /reload", function()
    local gt0, after0, rep0, print0 = GetTime, C_Timer.After, C_AuctionHouse.ReplicateItems, print
    local m0, d0 = AzerothCommuneMarket[ns.maisonHV()], AzerothCommuneDB.scanDemande
    local h, minuteurs, dits, demandes = gt0() + 100000, {}, {}, 0
    GetTime = function() return h end
    C_Timer.After = function(d, fn) minuteurs[#minuteurs + 1] = { d, fn } end
    C_AuctionHouse.ReplicateItems = function() demandes = demandes + 1 end
    print = function(m) dits[#dits + 1] = tostring(m) end
    local function ecouler(d)
        for i = #minuteurs, 1, -1 do local t = minuteurs[i]; if t[1] == d then table.remove(minuteurs, i); t[2]() end end
    end
    local ok, err = pcall(function()
        AzerothCommuneMarket[ns.maisonHV()] = { time = time() - 3600, items = {} }
        AzerothCommuneDB.scanDemande = time() - 3600
        assertEquals(false, ns.scanHVEnAttente()) -- HV fermé
        FireEvent("AUCTION_HOUSE_SHOW")
        assertEquals(true, ns.scanHVEnAttente()) -- scan dû
        -- une requête de l'HV vient de partir (le Journal, des recherches) : le scan attend 3 s de calme
        C_AuctionHouse.SendSearchQuery(C_AuctionHouse.MakeItemKey(2589), {}, true)
        h = h + 1; ecouler(1)
        assertEquals(0, demandes)
        h = h + 3; ecouler(1)
        assertEquals(1, demandes)
        assertEquals(false, lib.ScannerHV(), "jamais une 2e demande en moins de 15 min")
        assertEquals(1, demandes)
        local t0 = h
        h = t0 + 20; ecouler(5); ecouler(20); ecouler(60)
        assertEquals(1, demandes) -- jamais de 2e demande : des recherches poussent la réponse
        h = t0 + 150
        assertEquals("demande", lib.EtatHV().synchro)
        assertEquals(150, lib.EtatHV().demandeDepuis)
        assertEquals(true, ns.scanHVEnAttente())
        h = t0 + 180; ecouler(180)
        assertEquals(false, ns.scanHVEnAttente())
        assertNil(lib.EtatHV().synchro, "3 min sans réponse : plus en synchro")
        assertEquals(true, dits[#dits]:find("rouvre l'HV dans 15 min", 1, true) ~= nil)
        for _, m in ipairs(dits) do assertEquals(nil, m:find("/reload", 1, true)) end
        FireEvent("AUCTION_HOUSE_CLOSED")
        -- la réponse arrive : plus en attente
        h = t0 + 2000
        AzerothCommuneMarket[ns.maisonHV()] = { time = time() - 3600, items = {} }
        AzerothCommuneDB.scanDemande = time() - 3600
        FireEvent("AUCTION_HOUSE_SHOW")
        -- ScannerHV, scan dû : la demande part tout de suite, une fois ; l'attente du calme n'en refait pas
        local avant = demandes
        assertEquals(true, lib.ScannerHV())
        assertEquals(avant + 1, demandes)
        assertEquals(false, lib.ScannerHV())
        assertEquals("demande", lib.EtatHV().synchro)
        h = h + 4; ecouler(1)
        assertEquals(avant + 1, demandes)
        assertEquals(true, ns.scanHVEnAttente())
        local nb = C_AuctionHouse.GetNumReplicateItems
        C_AuctionHouse.GetNumReplicateItems = function() return 0 end
        FireEvent("REPLICATE_ITEM_LIST_UPDATE")
        C_AuctionHouse.GetNumReplicateItems = nb
        assertEquals(false, ns.scanHVEnAttente())
        FireEvent("AUCTION_HOUSE_CLOSED")
    end)
    GetTime, C_Timer.After, C_AuctionHouse.ReplicateItems, print = gt0, after0, rep0, print0
    AzerothCommuneMarket[ns.maisonHV()], AzerothCommuneDB.scanDemande = m0, d0
    assert(ok, err)
end)
