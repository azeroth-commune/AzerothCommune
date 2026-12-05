-- Lettre envoyée (AzerothCommune#119) dans wow-ui-sim : comptée au courrier relevé de celui de mes personnages qu'elle
-- désigne, et rappel aux add-ons. SendMail est celui du simulateur, crocheté par le socle ; les pièces jointes sont
-- bouchonnées et les événements tirés à la main.
local lib = AzerothCommune
local ALT = "Player-" .. lib.Royaume() .. "-0000A17A" -- un autre de mes personnages, du même royaume
local ID = 2589
local recus = {}
lib:QuandLettreEnvoyee(function(...) recus[#recus + 1] = { ... } end)
lib.Inventaire() -- la question souscrit aux inventaires : le courrier relevé s'en complète
AzerothCommuneDB.chars[ALT] = { nom = "Durgan Bourselourde", errors = {}, lots = {} }

local function courrier() return AzerothCommuneDB.chars[ALT].mail or {} end
-- Envoie une lettre à nom avec qte × ID en pièce jointe (qte nil : sans pièce jointe), puis tire l'issue.
local function envoyer(nom, qte, issue)
    local item, lien = GetSendMailItem, GetSendMailItemLink
    GetSendMailItem = function(i) if i == 1 and qte then return "Étoffe de lin", ID, 134, qte, 1 end end
    GetSendMailItemLink = function(i) if i == 1 and qte then return "|cffffffff|Hitem:" .. ID .. "::::::::|h[Étoffe de lin]|h|r" end end
    local ok, err = pcall(SendMail, nom, "Pour le projet", "")
    GetSendMailItem, GetSendMailItemLink = item, lien
    assert(ok, err)
    if issue then FireEvent(issue) end
end

test("la sonde « lettre envoyée » est déclarée et verte : les appels et événements du jeu sont là", function()
    assertEquals("vert", lib.RelancerSondes()["lettre envoyée"].etat)
end)

test("une lettre avec pièces jointes à l'un de mes personnages : à son courrier relevé dès la confirmation, et le rappel", function()
    local avant, n = #courrier(), #recus
    envoyer("durgan", 20)
    assertEquals(avant, #courrier(), "pas comptée avant la confirmation")
    FireEvent("MAIL_SEND_SUCCESS")
    assertEquals(avant + 1, #courrier())
    local l = courrier()[#courrier()]
    assertEquals(lib.Personnage().nom, l.sender)
    assertEquals("Pour le projet", l.subject)
    assertEquals(ID, l.items[1].id); assertEquals(20, l.items[1].count)
    assertType("string", l.items[1].link)
    assertEquals(n + 1, #recus)
    local r = recus[#recus]
    assertEquals(ALT, r[1]); assertEquals("durgan", r[2])
    assertEquals(ID, r[3][1].id); assertEquals(20, r[3][1].count)
    assertEquals("vert", lib.Sondes()["lettre envoyée"].etat)
end)

test("le rappel passe aussi la lettre : l'or envoyé et le contre-remboursement (Negoce#94)", function()
    local argent, cr = GetSendMailMoney, GetSendMailCOD
    GetSendMailMoney = function() return 10000 end
    GetSendMailCOD = function() return 0 end
    local ok, err = pcall(envoyer, "Durgan", 1, "MAIL_SEND_SUCCESS")
    GetSendMailMoney, GetSendMailCOD = argent, cr
    assert(ok, err)
    local l = recus[#recus][4]
    assertType("table", l)
    assertEquals(10000, l.money); assertEquals(0, l.cod); assertEquals("Pour le projet", l.sujet)
end)

test("une lettre sans or : money = 0 ; contre-remboursement gardé à part", function()
    local argent, cr = GetSendMailMoney, GetSendMailCOD
    GetSendMailMoney = function() return 0 end
    GetSendMailCOD = function() return 2500 end
    local ok, err = pcall(envoyer, "Durgan", 1, "MAIL_SEND_SUCCESS")
    GetSendMailMoney, GetSendMailCOD = argent, cr
    assert(ok, err)
    local l = recus[#recus][4]
    assertEquals(0, l.money); assertEquals(2500, l.cod)
end)

test("lue par AC.Inventaire dans le courrier du destinataire", function()
    local n = 0
    for _, m in ipairs(courrier()) do for _, it in ipairs(m.items or {}) do if it.id == ID then n = n + it.count end end end
    assertTrue(n > 0)
    assertEquals(n, lib.Inventaire(ALT)[ID].courrier)
end)

test("« Prénom Nom » et « Prénom-Royaume » désignent aussi mon personnage", function()
    local avant = #courrier()
    envoyer("Durgan Bourselourde", 1, "MAIL_SEND_SUCCESS")
    envoyer("Durgan-Forgefer", 1, "MAIL_SEND_SUCCESS")
    assertEquals(avant + 2, #courrier())
end)

test("une lettre à un inconnu n'ajoute rien ; le rappel part sans GUID", function()
    local avant, n = #courrier(), #recus
    envoyer("Inconnu", 5, "MAIL_SEND_SUCCESS")
    assertEquals(avant, #courrier())
    assertEquals(n + 1, #recus)
    assertNil(recus[#recus][1]); assertEquals("Inconnu", recus[#recus][2])
end)

test("un envoi échoué n'ajoute rien, même si un succès arrive ensuite", function()
    local avant, n = #courrier(), #recus
    envoyer("Durgan", 5, "MAIL_FAILED")
    FireEvent("MAIL_SEND_SUCCESS")
    assertEquals(avant, #courrier())
    assertEquals(n, #recus)
end)

test("sans souscription à « inventaires » : rien au courrier, le rappel part quand même", function()
    local souscrit = AzerothCommuneDB.souscriptions.inventaires
    AzerothCommuneDB.souscriptions.inventaires = nil
    local avant, n = #courrier(), #recus
    local ok, err = pcall(envoyer, "Durgan", 4, "MAIL_SEND_SUCCESS")
    AzerothCommuneDB.souscriptions.inventaires = souscrit
    assert(ok, err)
    assertEquals(avant, #courrier())
    assertEquals(n + 1, #recus)
    assertEquals(ALT, recus[#recus][1])
end)

test("sonde « lettre envoyée » : rouge avec le nom de l'appel du jeu qui manque, verte une fois revenu", function()
    local f = GetSendMailItem
    GetSendMailItem = nil
    local ok, err = pcall(function()
        local s = lib.RelancerSondes()["lettre envoyée"]
        assertEquals("rouge", s.etat)
        assertTrue(tostring(s.valeur):find("GetSendMailItem", 1, true) ~= nil, "nomme GetSendMailItem : " .. tostring(s.valeur))
    end)
    GetSendMailItem = f
    assert(ok, err)
    assertEquals("vert", lib.RelancerSondes()["lettre envoyée"].etat)
end)

test("une erreur du rappel est rendue au gestionnaire d'erreurs, pas avalée", function()
    local vus, gestionnaire = {}, geterrorhandler()
    seterrorhandler(function(e) vus[#vus + 1] = e end)
    lib:QuandLettreEnvoyee(function() error("rappel cassé", 0) end)
    local ok, err = pcall(envoyer, "Durgan", 1, "MAIL_SEND_SUCCESS")
    seterrorhandler(gestionnaire)
    assert(ok, err)
    assertEquals("rappel cassé", vus[1])
end)
