-- Question « Aura » du socle (PRD AzerothCommune#138) : les réponses du jeu (C_Spell.GetSpellName,
-- C_UnitAuras.GetAuraDataBySpellName et GetAuraDuration, C_Secrets.ShouldSpellAuraBeSecret, InCombatLockdown,
-- issecretvalue) sont remplacées le temps d'un test.
local SECRET = {} -- la valeur témoin que l'issecretvalue remplacé reconnaît
local RIEN = {} -- remplace par nil
local AURA = { name = "Bénédiction de puissance", spellId = 19740, auraInstanceID = 7 }
local NOMS = { [19740] = "Bénédiction de puissance" }

local function avec(jeu, fn)
    local remettre = {}
    for cle, v in pairs(jeu) do
        local nom, champ = cle:match("^([^.]+)%.?(.*)$")
        local t, k = _G, nom
        if champ ~= "" then
            if _G[nom] == nil then _G[nom] = {}; remettre[#remettre + 1] = function() _G[nom] = nil end end
            t, k = _G[nom], champ
        end
        local avant = t[k]
        if v == RIEN then v = nil end
        t[k] = v
        table.insert(remettre, 1, function() t[k] = avant end)
    end
    local ok, err = pcall(fn)
    for _, f in ipairs(remettre) do f() end
    assert(ok, err)
end

-- r = { present = la table rendue (ou SECRET), combat, secret = ce que rend ShouldSpellAuraBeSecret, appels = { notés } }
local function jeu(r)
    r.appels = {}
    return {
        ["C_Spell.GetSpellName"] = function(id) return NOMS[id] end,
        ["C_UnitAuras.GetAuraDataBySpellName"] = function(u, nom, filtre)
            r.appels[#r.appels + 1] = { u, nom, filtre }
            if nom == "Bénédiction de puissance" then return r.present end
        end,
        ["C_Secrets.ShouldSpellAuraBeSecret"] = function() return r.secret end,
        InCombatLockdown = function() return r.combat end,
        issecretvalue = function(v) return v == SECRET end,
    }
end

local function demander(r, ...)
    local rendu
    local args = { ... }
    avec(jeu(r), function() rendu = AzerothCommune:Aura(unpack(args)) end)
    return rendu
end

test("Aura : trouvée, la table du jeu ; unité et filtre transmis, HELPFUL par défaut", function()
    local r = { present = AURA, combat = false, secret = false }
    assertEquals(AURA, demander(r, "party1", 19740, "HARMFUL|PLAYER"))
    assertEquals("party1", r.appels[1][1])
    assertEquals("Bénédiction de puissance", r.appels[1][2])
    assertEquals("HARMFUL|PLAYER", r.appels[1][3])
    demander(r, "player", 19740)
    assertEquals("HELPFUL", r.appels[1][3])
    assertEquals(AURA, demander({ present = AURA, combat = true, secret = true }, "player", "Bénédiction de puissance"), "par nom, en combat")
end)

test("Aura : par ID, lue par son nom ; nom illisible : nil", function()
    local r = { present = AURA, combat = false, secret = false }
    assertEquals(AURA, demander(r, "player", 19740))
    assertNil(demander(r, "player", 99999), "ID que ce client ne connaît pas")
    assertEquals(0, #r.appels, "sans nom, aucune aura cherchée")
end)

test("Aura : rien trouvé, false hors combat ; en combat false seulement par ID dont le jeu dit « pas secrète »", function()
    assertEquals(false, demander({ combat = false, secret = true }, "player", 19740))
    assertEquals(false, demander({ combat = false }, "player", "Bénédiction de puissance"))
    assertEquals(false, demander({ combat = true, secret = false }, "player", 19740))
    assertNil(demander({ combat = true, secret = true }, "player", 19740))
    assertNil(demander({ combat = true, secret = nil }, "player", 19740))
    assertNil(demander({ combat = true }, "player", "Bénédiction de puissance"), "par nom, rien ne dit que c'est lisible")
    assertNil(demander({ combat = nil, secret = false }, "player", 19740), "combat inconnu")
end)

test("Aura : réponse secrète, en erreur ou API absente : nil", function()
    assertNil(demander({ present = SECRET, combat = false, secret = false }, "player", 19740))
    local j = jeu({ combat = false, secret = false })
    j["C_UnitAuras.GetAuraDataBySpellName"] = function() error("API changée") end
    local rendu
    avec(j, function() rendu = AzerothCommune:Aura("player", 19740) end)
    assertNil(rendu)
    j = jeu({ combat = false, secret = false })
    j["C_UnitAuras.GetAuraDataBySpellName"] = RIEN
    avec(j, function() rendu = AzerothCommune:Aura("player", 19740) end)
    assertNil(rendu)
end)

test("DureeAura : l'objet de durée du jeu tel quel ; nil sans aura ou sans réponse", function()
    local DUREE = {}
    local vu
    avec({ ["C_UnitAuras.GetAuraDuration"] = function(u, id) vu = { u, id }; return DUREE end }, function()
        assertEquals(DUREE, AzerothCommune:DureeAura("player", AURA))
        assertEquals("player", vu[1]); assertEquals(7, vu[2])
        assertNil(AzerothCommune:DureeAura("player", false))
        assertNil(AzerothCommune:DureeAura("player", nil))
    end)
    avec({ ["C_UnitAuras.GetAuraDuration"] = function() end }, function() assertNil(AzerothCommune:DureeAura("player", AURA)) end)
    avec({ ["C_UnitAuras.GetAuraDuration"] = function() error("x") end }, function() assertNil(AzerothCommune:DureeAura("player", AURA)) end)
    avec({ ["C_UnitAuras.GetAuraDuration"] = RIEN }, function() assertNil(AzerothCommune:DureeAura("player", AURA)) end)
end)

test("sonde de l'aura : déclarée, verte sur des réponses attendues, rouge sur absente, erreur ou secret", function()
    local AC = AzerothCommune
    assertEquals(AURA, demander({ present = AURA, combat = false, secret = false }, "player", 19740))
    local s = AC.Sondes()["aura"]
    assertNotNil(s, "sonde déclarée")
    assertType("string", s.attente)
    assertEquals("vert", s.etat)
    assertEquals(false, demander({ combat = false, secret = false }, "player", 19740))
    assertEquals("vert", AC.Sondes()["aura"].etat, "rien trouvé : une réponse attendue")
    assertNil(demander({ present = SECRET, combat = false, secret = false }, "player", 19740))
    assertEquals("rouge", AC.Sondes()["aura"].etat)
    assertEquals("vert", (function() demander({ combat = false, secret = false }, "player", "Bénédiction de puissance"); return AC.Sondes()["aura"].etat end)(), "par nom : pas de question de secret")
    local j = jeu({ combat = false, secret = false })
    j["C_Secrets.ShouldSpellAuraBeSecret"] = RIEN
    avec(j, function() AC:Aura("player", 19740) end)
    assertEquals("rouge", AC.Sondes()["aura"].etat, "fonction absente")
    j = jeu({ combat = false, secret = false })
    j["C_UnitAuras.GetAuraDataBySpellName"] = function() error("API changée") end
    avec(j, function() AC:Aura("player", 19740) end)
    assertEquals("rouge", AC.Sondes()["aura"].etat, "erreur")
    avec(jeu({ combat = false, secret = false }), function() AC:Aura("player", 99999) end)
    assertEquals("rouge", AC.Sondes()["aura"].etat, "nom illisible")
end)
