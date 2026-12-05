-- Bouton du scan complet sur l'HV (l'attente des 15 min dessus, comme AuctionDB) dans wow-ui-sim.
local lib, ns = AzerothCommune, AzerothCommuneTest.ns
lib.EtatHV() -- la question souscrit au cours de l'HV : son relevé est fait

test("à l'ouverture de l'HV, le bouton du scan est sur la fenêtre et dit son état", function()
    C_AddOns.LoadAddOn("Blizzard_AuctionHouseUI")
    assertNotNil(AuctionHouseFrame)
    local m = AzerothCommuneMarket[ns.maisonHV()]
    AzerothCommuneMarket[ns.maisonHV()] = { time = time() - 60, items = {} } -- scanné il y a 1 min
    FireEvent("AUCTION_HOUSE_SHOW")
    local b = AzerothCommuneScanHV
    assertNotNil(b)
    assertEquals(AuctionHouseFrame, b:GetParent())
    -- 14:00, ou 13:59 si l'horloge du jeu a passé une seconde depuis le scan posé (le chargement de l'HV peut la prendre)
    assertTrue(b:GetText() == "Scan dans 14:00" or b:GetText() == "Scan dans 13:59", b:GetText())
    assertEquals(false, b:IsEnabled())
    AzerothCommuneMarket[ns.maisonHV()] = { time = time() - 3600, items = {} }
    b:GetScript("OnUpdate")(b, 1)
    assertEquals("Scanner l'HV", b:GetText())
    assertEquals(true, b:IsEnabled())
    -- le scan arrive et se lit : Recharger (pour l'écrire), le décompte du prochain à côté
    local nb = C_AuctionHouse.GetNumReplicateItems
    C_AuctionHouse.GetNumReplicateItems = function() return 0 end -- lu d'un trait
    FireEvent("REPLICATE_ITEM_LIST_UPDATE")
    C_AuctionHouse.GetNumReplicateItems = nb
    b:GetScript("OnUpdate")(b, 1)
    assertEquals("Recharger · 15:00", b:GetText())
    assertEquals(true, b:IsEnabled())
    assertEquals("reload", b.action)
    AzerothCommuneMarket[ns.maisonHV()] = m
    FireEvent("AUCTION_HOUSE_CLOSED")
end)

-- #122 : le serveur tarde (2 min 20 le 30/11/2026) : la demande attend sa réponse jusqu'à 3 min, le bouton reste sur
-- « 1/2 Demande… », ns.scanHVEnAttente() le dit, et aucun message ne conseille de recharger.
test("ScanHVEnAttente et le bouton pendant les 3 min d'attente, sans conseil de /reload", function()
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
        local t0 = h
        local b = AzerothCommuneScanHV
        h = t0 + 20; ecouler(5); ecouler(20); ecouler(60)
        assertEquals(1, demandes) -- jamais de 2e demande : des recherches poussent la réponse
        h = t0 + 150
        b:GetScript("OnUpdate")(b, 1)
        assertEquals("1/2 Demande… 150 s", b:GetText())
        assertEquals(true, ns.scanHVEnAttente())
        h = t0 + 180; ecouler(180)
        assertEquals(false, ns.scanHVEnAttente())
        b:GetScript("OnUpdate")(b, 1)
        assertEquals(false, b:GetText():find("Demande", 1, true) ~= nil)
        assertEquals(true, dits[#dits]:find("rouvre l'HV dans 15 min", 1, true) ~= nil)
        for _, m in ipairs(dits) do assertEquals(nil, m:find("/reload", 1, true)) end
        FireEvent("AUCTION_HOUSE_CLOSED")
        -- la réponse arrive : plus en attente
        h = t0 + 2000
        AzerothCommuneMarket[ns.maisonHV()] = { time = time() - 3600, items = {} }
        AzerothCommuneDB.scanDemande = time() - 3600
        FireEvent("AUCTION_HOUSE_SHOW")
        h = h + 4; ecouler(1)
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
