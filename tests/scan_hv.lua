-- Bouton du scan complet sur l'HV (l'attente des 15 min dessus, comme AuctionDB) dans wow-ui-sim.
local lib = AzerothCommune
lib:Souscrire("cours de l'HV")

test("à l'ouverture de l'HV, le bouton du scan est sur la fenêtre et dit son état", function()
    C_AddOns.LoadAddOn("Blizzard_AuctionHouseUI")
    assertNotNil(AuctionHouseFrame)
    local m = AzerothCommuneMarket[lib.MaisonHV()]
    AzerothCommuneMarket[lib.MaisonHV()] = { time = time() - 60, items = {} } -- scanné il y a 1 min
    FireEvent("AUCTION_HOUSE_SHOW")
    local b = AzerothCommuneScanHV
    assertNotNil(b)
    assertEquals(AuctionHouseFrame, b:GetParent())
    assertEquals("Scan dans 14:00", b:GetText())
    assertEquals(false, b:IsEnabled())
    AzerothCommuneMarket[lib.MaisonHV()] = { time = time() - 3600, items = {} }
    b:GetScript("OnUpdate")(b, 1)
    assertEquals("Scanner l'HV", b:GetText())
    assertEquals(true, b:IsEnabled())
    AzerothCommuneMarket[lib.MaisonHV()] = m
    FireEvent("AUCTION_HOUSE_CLOSED")
end)
