-- Achat immédiat à l'HV (AzerothCommune#116) dans wow-ui-sim : relevé au courrier du perso connecté et rappel aux add-ons.
-- Les appels du jeu (C_AuctionHouse) sont ceux du simulateur, crochetés par le socle ; les événements sont tirés à la main.
local lib = AzerothCommune
local ID_MARCHANDISE, ID_UNITE = 2589, 4306
local recus = {}
lib:QuandAchatHV(function(...) recus[#recus + 1] = { ... } end)
lib.Inventaire() -- la question souscrit aux inventaires : le courrier relevé s'en complète

local function courrier()
    local fiche = AzerothCommuneDB.chars[UnitGUID("player")]
    return fiche and fiche.mail or {}
end
local function quantite(id)
    local n = 0
    for _, m in ipairs(courrier()) do
        for _, it in ipairs(m.items or {}) do if it.id == id then n = n + it.count end end
    end
    return n
end
local function acheterMarchandise(id, qte, total, issue)
    C_AuctionHouse.StartCommoditiesPurchase(id, qte)
    FireEvent("COMMODITY_PRICE_UPDATED", total / qte, total)
    C_AuctionHouse.ConfirmCommoditiesPurchase(id, qte)
    if issue then FireEvent(issue) end
end
local function avecAnnonce(info, fn)
    local avant = C_AuctionHouse.GetAuctionInfoByID
    C_AuctionHouse.GetAuctionInfoByID = function() return info end
    local ok, err = pcall(fn)
    C_AuctionHouse.GetAuctionInfoByID = avant
    assert(ok, err)
end

test("la sonde « achat HV » est déclarée", function()
    assertNotNil(lib.Sondes()["achat HV"])
end)

test("marchandise : Confirm puis SUCCEEDED, l'objet et sa quantité au courrier avec leur id, et le rappel une fois", function()
    local avant, n = quantite(ID_MARCHANDISE), #recus
    acheterMarchandise(ID_MARCHANDISE, 20, 5000, "COMMODITY_PURCHASE_SUCCEEDED")
    assertEquals(avant + 20, quantite(ID_MARCHANDISE))
    assertEquals(n + 1, #recus)
    local r = recus[#recus]
    assertEquals(ID_MARCHANDISE, r[1]); assertEquals(20, r[2]); assertEquals(5000, r[3])
    assertEquals(lib.Personnage().guid, r[4])
    assertEquals("vert", lib.Sondes()["achat HV"].etat)
end)

test("marchandise : Confirm puis FAILED n'ajoute rien", function()
    local avant, n = quantite(ID_MARCHANDISE), #recus
    acheterMarchandise(ID_MARCHANDISE, 5, 900, "COMMODITY_PURCHASE_FAILED")
    FireEvent("COMMODITY_PURCHASE_SUCCEEDED") -- un SUCCEEDED égaré après l'échec ne compte pas non plus
    assertEquals(avant, quantite(ID_MARCHANDISE))
    assertEquals(n, #recus)
end)

test("marchandise : COMMODITY_PURCHASED après SUCCEEDED ne double pas ; seul, il compte", function()
    local avant, n = quantite(ID_MARCHANDISE), #recus
    acheterMarchandise(ID_MARCHANDISE, 10, 2000, "COMMODITY_PURCHASE_SUCCEEDED")
    FireEvent("COMMODITY_PURCHASED", ID_MARCHANDISE, 10)
    assertEquals(avant + 10, quantite(ID_MARCHANDISE))
    assertEquals(n + 1, #recus)
    acheterMarchandise(ID_MARCHANDISE, 3, 600, nil)
    FireEvent("COMMODITY_PURCHASED", ID_MARCHANDISE, 3)
    FireEvent("COMMODITY_PURCHASE_SUCCEEDED")
    assertEquals(avant + 13, quantite(ID_MARCHANDISE))
    assertEquals(n + 2, #recus)
end)

test("objet à l'unité : PlaceBid au prix d'achat immédiat puis PURCHASE_COMPLETED ; une enchère plus basse ne compte pas", function()
    local info = { itemKey = { itemID = ID_UNITE }, buyoutAmount = 70000, bidAmount = 1000 }
    local avant, n = quantite(ID_UNITE), #recus
    avecAnnonce(info, function()
        C_AuctionHouse.PlaceBid(777, 50000) -- sous le prix d'achat : une enchère
        FireEvent("AUCTION_HOUSE_PURCHASE_COMPLETED", 777)
        assertEquals(avant, quantite(ID_UNITE))
        C_AuctionHouse.PlaceBid(778, 70000)
        assertEquals(avant, quantite(ID_UNITE), "pas compté avant la confirmation")
        FireEvent("AUCTION_HOUSE_PURCHASE_COMPLETED", 778)
    end)
    assertEquals(avant + 1, quantite(ID_UNITE))
    assertEquals(n + 1, #recus)
    local r = recus[#recus]
    assertEquals(ID_UNITE, r[1]); assertEquals(1, r[2]); assertEquals(70000, r[3])
end)

test("une relève de la boîte remplace le champ mail entier", function()
    assertTrue(#courrier() > 0)
    local nb, hdr, item, lien = GetInboxNumItems, GetInboxHeaderInfo, GetInboxItem, GetInboxItemLink
    GetInboxNumItems = function() return 1 end
    GetInboxHeaderInfo = function() return "icône", "papeterie", "Quelqu'un", "Salut", 0, 0, 10, true, false, false, false, true, false end
    GetInboxItemLink = function(_, a) if a == 1 then return "|cffffffff|Hitem:2447::::::::|h[Pointe-de-paix]|h|r" end end
    GetInboxItem = function() return "nom", 1, nil, 4 end
    local ok, err = pcall(FireEvent, "MAIL_INBOX_UPDATE")
    GetInboxNumItems, GetInboxHeaderInfo, GetInboxItem, GetInboxItemLink = nb, hdr, item, lien
    assert(ok, err)
    assertEquals(1, #courrier())
    assertEquals(2447, courrier()[1].items[1].id)
    assertEquals(4, courrier()[1].items[1].count)
    assertEquals(0, quantite(ID_MARCHANDISE))
end)

test("COMMODITY_PURCHASED d'un autre objet ne compte pas l'achat en cours ; sa quantité l'emporte si elle diffère", function()
    local avant, n = quantite(ID_MARCHANDISE), #recus
    acheterMarchandise(ID_MARCHANDISE, 10, 2000, nil)
    FireEvent("COMMODITY_PURCHASED", ID_UNITE, 10)
    assertEquals(n, #recus)
    FireEvent("COMMODITY_PURCHASED", ID_MARCHANDISE, 8)
    assertEquals(avant + 8, quantite(ID_MARCHANDISE))
    assertEquals(n + 1, #recus)
end)

test("objet à l'unité : GetAuctionInfoByID ne rend rien, l'annonce est dans les résultats de recherche d'objet", function()
    local cle = { itemID = ID_UNITE }
    local nb, res = C_AuctionHouse.GetNumItemSearchResults, C_AuctionHouse.GetItemSearchResultInfo
    C_AuctionHouse.GetNumItemSearchResults = function() return 1 end
    C_AuctionHouse.GetItemSearchResultInfo = function() return { auctionID = 900, buyoutAmount = 12000, quantity = 1 } end
    local avant, n = quantite(ID_UNITE), #recus
    local ok, err = pcall(function()
        FireEvent("ITEM_SEARCH_RESULTS_UPDATED", cle)
        avecAnnonce(nil, function()
            C_AuctionHouse.PlaceBid(900, 12000)
            FireEvent("AUCTION_HOUSE_PURCHASE_COMPLETED", 900)
        end)
    end)
    C_AuctionHouse.GetNumItemSearchResults, C_AuctionHouse.GetItemSearchResultInfo = nb, res
    assert(ok, err)
    assertEquals(avant + 1, quantite(ID_UNITE))
    assertEquals(n + 1, #recus)
    assertEquals(12000, recus[#recus][3])
end)

test("une mise retenue est oubliée quand l'HV se ferme", function()
    local n = #recus
    avecAnnonce({ itemKey = { itemID = ID_UNITE }, buyoutAmount = 500 }, function()
        C_AuctionHouse.PlaceBid(901, 500)
        FireEvent("AUCTION_HOUSE_CLOSED")
        FireEvent("AUCTION_HOUSE_PURCHASE_COMPLETED", 901)
    end)
    assertEquals(n, #recus)
end)

test("sonde « achat HV » : rouge avec le nom de l'appel du jeu qui manque, verte une fois revenu", function()
    local f = C_AuctionHouse.PlaceBid
    C_AuctionHouse.PlaceBid = nil
    local ok, err = pcall(function()
        local s = lib.RelancerSondes()["achat HV"]
        assertEquals("rouge", s.etat)
        assertTrue(tostring(s.valeur):find("PlaceBid", 1, true) ~= nil, "nomme PlaceBid : " .. tostring(s.valeur))
    end)
    C_AuctionHouse.PlaceBid = f
    assert(ok, err)
    assertEquals("vert", lib.RelancerSondes()["achat HV"].etat)
end)

test("sans souscription à « inventaires » : rien au courrier, le rappel part quand même", function()
    local souscrit = AzerothCommuneDB.souscriptions.inventaires
    AzerothCommuneDB.souscriptions.inventaires = nil
    local avant, n = quantite(ID_MARCHANDISE), #recus
    local ok, err = pcall(acheterMarchandise, ID_MARCHANDISE, 4, 800, "COMMODITY_PURCHASE_SUCCEEDED")
    AzerothCommuneDB.souscriptions.inventaires = souscrit
    assert(ok, err)
    assertEquals(avant, quantite(ID_MARCHANDISE))
    assertEquals(n + 1, #recus)
end)

test("une erreur du rappel est rendue au gestionnaire d'erreurs, pas avalée", function()
    local vus, gestionnaire = {}, geterrorhandler()
    seterrorhandler(function(e) vus[#vus + 1] = e end)
    lib:QuandAchatHV(function() error("rappel cassé", 0) end)
    local ok, err = pcall(acheterMarchandise, ID_MARCHANDISE, 1, 100, "COMMODITY_PURCHASE_SUCCEEDED")
    seterrorhandler(gestionnaire)
    assert(ok, err)
    assertEquals("rappel cassé", vus[1])
end)
