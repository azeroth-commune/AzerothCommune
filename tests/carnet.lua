-- Le carnet (Carnet.lua, #143) : chaque élément est un vrai widget du jeu, son état se lit dans ses champs. L'habit d'une fenêtre
-- et le défilement sont testés dans fenetres.lua, les encres (couleurs traduites) dans check/Carnet.lua.
-- Que des tests synchrones ici : une attente laisserait le simulateur nommer « Unknown » des objets que catalogue.lua cherche.
local lib = AzerothCommune
local compteur = 0
local function fenetre()
    compteur = compteur + 1
    local f = lib.Fenetre("AzerothCommuneTestCarnet" .. compteur, "Carnet", 400, 300)
    f:Show()
    return f
end
local function pareil(couleur, r, g, b) -- la couleur du nuancier, à l'arrondi près
    local cr, cg, cb = lib.Couleur(couleur)
    return math.abs(cr - r) < 0.01 and math.abs(cg - g) < 0.01 and math.abs(cb - b) < 0.01
end

test("texte : écrit à l'encre du papier, GetText rend le texte donné (une bulle du jeu, sombre, le reprend)", function()
    local f = fenetre()
    local t = lib.Texte(f, "CarnetTexte")
    local vert = "|cff40ff40+20 %|r"
    t:SetText(vert)
    assertEquals(vert, t:GetText())
    local brut = getmetatable(t).__index.GetText(t) -- ce que le jeu affiche
    assertTrue(brut:find("40ff40", 1, true) == nil and brut:find("+20 %", 1, true) ~= nil, "traduit à l'écran : " .. brut)
    t:SetFormattedText("%d sur %d", 2, 3)
    assertEquals("2 sur 3", t:GetText(), "l'ancien texte est oublié")
    f:Hide()
end)

test("bouton : clic, grisé, choix en cours (Actif), libellé", function()
    local f, clics = fenetre(), 0
    local b = lib.Bouton(f)
    b:SetPoint("CENTER")
    b:SetText("Poser 4")
    b:SetScript("OnClick", function() clics = clics + 1 end)
    assertEquals("Poser 4", b:GetText())
    assertFalse(b.actif, "aucun choix au départ")
    b:Click()
    assertEquals(1, clics)
    b:Actif(true)
    assertTrue(b.actif)
    b:Disable()
    b:Click()
    assertEquals(1, clics, "grisé : pas de clic")
    b:Actif(nil)
    assertFalse(b.actif)
    f:Hide()
end)

test("bouton prune : un nom d'objet y perd sa couleur (l'encre du papier ne s'y lirait pas), pas son lien ; blanc, il la reprend", function()
    local f = fenetre()
    local b = lib.Bouton(f)
    local nom = "|cffffffff|Hitem:2840::|hBarre de cuivre|h|r ×4"
    local function affiche() return getmetatable(b).__index.GetText(b) end
    b:SetText(nom)
    b:Principal()
    assertEquals("|Hitem:2840::|hBarre de cuivre|h ×4", affiche(), "tout en crème")
    assertEquals(nom, b:GetText(), "le texte donné est gardé")
    b:SetText(nom .. " !")
    assertTrue(affiche():find("|c", 1, true) == nil, "réécrit prune")
    b:Actif(false)
    assertTrue(affiche():find("^|cff%x%x%x%x%x%x|Hitem") ~= nil and affiche():find("ffffff", 1, true) == nil, "blanc : à l'encre")
    f:Hide()
end)

test("bouton sécurisé : le gabarit du jeu garde ses attributs", function()
    local f = fenetre()
    local b = lib.Bouton(f, "AzerothCommuneTestCarnetSecurise", "SecureActionButtonTemplate")
    b:SetAttribute("type", "macro")
    assertEquals("macro", b:GetAttribute("type"))
    assertTrue(b == AzerothCommuneTestCarnetSecurise)
    f:Hide()
end)

test("pastille : large comme son mot, sa teinte d'état ; une couleur libre n'est pas un état", function()
    local f = fenetre()
    local p = lib.Pastille(f)
    p:SetText("signé")
    local court = p:GetWidth()
    p:SetText("à signer par les deux")
    assertTrue(p:GetWidth() > court, "elle s'élargit")
    assertEquals("à signer par les deux", p:GetText())
    p:Teinte("ambre")
    assertEquals("ambre", p.teinte)
    p:Teinte(0.2, 0.4, 0.6)
    assertTrue(not p.teinte)
    f:Hide()
end)

test("carte : choisie ou non, liseré, survol d'une carte cliquable", function()
    local f, clics = fenetre(), 0
    local c = lib.Carte(f, { genre = "Button" })
    c:SetSize(120, 40)
    c:SetPoint("CENTER")
    c:SetScript("OnClick", function() clics = clics + 1 end)
    c:Click()
    assertEquals(1, clics)
    c:Choisie(true)
    assertTrue(c.choisie)
    c:Choisie(nil)
    assertFalse(c.choisie)
    c:Lisere("olive"); c:Lisere(0.1, 0.2, 0.3); c:Lisere(nil) -- un nom, une couleur, plus rien
    f:Hide()
end)

test("hachures : le motif garde sa taille quand la barre change de longueur", function()
    local f = fenetre()
    local h = lib.Hachures(f)
    h:SetPoint("CENTER")
    h:SetSize(64, 4)
    assertEquals(64, math.floor(h:GetWidth() + 0.5))
    assertEquals(2, select(5, h:GetTexCoord()), "un carreau tous les 32")
    h:SetSize(160, 4)
    assertEquals(5, select(5, h:GetTexCoord()))
    f:Hide()
end)

test("case, champ : ceux du jeu (coche, saisie, Échap quitte le champ)", function()
    local f = fenetre()
    local c = lib.Case(f)
    c.Text:SetText("Au calme")
    assertEquals("Au calme", c.text:GetText(), "les deux noms du gabarit du jeu")
    c:Click()
    assertTrue(c:GetChecked())
    local e = lib.Champ(f)
    e:SetSize(80, 20)
    e:SetPoint("CENTER")
    e:SetText("12")
    assertEquals("12", e:GetText())
    e:SetFocus()
    e:GetScript("OnEscapePressed")(e)
    assertFalse(e:HasFocus())
    f:Hide()
end)

test("champ : un lien collé est mis à l'encre, son objet et son curseur gardés ; le bord suit le focus malgré un SetScript", function()
    local f = fenetre()
    local e = lib.Champ(f)
    e:SetSize(200, 20)
    e:SetPoint("CENTER")
    local perdu
    e:SetScript("OnEditFocusLost", function() perdu = true end)
    e:SetScript("OnTextChanged", function() end)
    e:SetText("5x |cffffffff|Hitem:2840::|h[Barre de cuivre]|h|r")
    e:GetScript("OnTextChanged")(e, true)
    assertTrue(e:GetText():find("ffffff", 1, true) == nil and e:GetText():find("^5x .*|Hitem:2840::|h%[Barre de cuivre%]|h|r$") ~= nil, (e:GetText():gsub("|", "¦")))
    local bord
    for _, r in ipairs({ e:GetRegions() }) do if r:GetObjectType() == "Texture" and tostring(r:GetTexture()):find("bord9", 1, true) then bord = r end end
    e:GetScript("OnEditFocusGained")(e)
    assertTrue(pareil("prune", bord:GetVertexColor()), "prune pendant la saisie")
    e:GetScript("OnEditFocusLost")(e)
    assertTrue(perdu and pareil("taupe", bord:GetVertexColor()), "taupe ensuite, et le script de l'appelant joué")
    f:Hide()
end)

test("choix : le menu du jeu, l'entrée choisie écrite dessus et ses gestes intacts", function()
    local f, valeur = fenetre(), "a"
    local d = lib.Choix(f)
    d:SetPoint("CENTER")
    d:SetWidth(120)
    d:SetupMenu(function(_, racine)
        for _, v in ipairs({ "a", "b" }) do
            racine:CreateRadio("Valeur " .. v, function() return valeur == v end, function() valeur = v end)
        end
    end)
    assertEquals("Valeur a", d.Text:GetText())
    d:GenerateMenu()
    for _, e in d:GetMenuDescription():EnumerateElementDescriptions() do
        if MenuUtil.GetElementText(e) == "Valeur b" then d:Pick(e, MenuInputContext.MouseButton, "LeftButton") end
    end
    assertEquals("b", valeur)
    d:GenerateMenu()
    assertEquals("Valeur b", d.Text:GetText())
    f:Hide()
end)

test("menu ouvert : une carte du carnet ; un menu du jeu ouvert ensuite garde ses marques et sa police", function()
    local f = fenetre()
    local function ouvrir(creer)
        local menu = creer(f, function(_, racine)
            racine:CreateTitle("Titre")
            racine:CreateButton("Renommer", function() end)
            racine:CreateRadio("Rond", function() return true end, function() end)
        end)
        assertNotNil(menu, "menu ouvert")
        local vus = {}
        for _, c in ipairs({ menu:GetChildren() }) do
            local function lire(x)
                if x.fontString then vus[x.fontString:GetText() or ""] = x end
                for _, y in ipairs({ x:GetChildren() }) do lire(y) end
            end
            lire(c)
        end
        return menu, vus
    end
    local menu, vus = ouvrir(lib.MenuContextuel)
    assertNotNil(vus.Renommer, "l'entrée est là")
    assertTrue(pareil("encre", vus.Renommer.fontString:GetTextColor()), "écrite à l'encre")
    assertTrue(tostring(vus.Rond.leftTexture1:GetTexture()):find("rond-bord", 1, true) ~= nil, "le rond du carnet")
    assertEquals("BLEND", vus.Renommer.highlight:GetBlendMode(), "l'entrée sous la souris se voit sur du papier")
    menu:Close()
    f.menuMixin = nil
    menu, vus = ouvrir(MenuUtil.CreateContextMenu)
    assertNotNil(vus.Renommer)
    assertFalse(pareil("encre", vus.Renommer.fontString:GetTextColor()), "la couleur du jeu revient")
    assertTrue(tostring(vus.Rond.leftTexture1:GetTexture()):find("rond-bord", 1, true) == nil, "le rond du jeu revient")
    assertEquals("ADD", vus.Renommer.highlight:GetBlendMode(), "sa surbrillance aussi")
    menu:Close()
    f:Hide()
end)

test("onglets : des intercalaires sous la fenêtre, l'ouvert seul en papier ; en pilules, dans la page", function()
    local f, ouvert = fenetre(), nil
    lib.Onglets(f, { "Route", "Achats" }, function(i) ouvert = i; PanelTemplates_SetTab(f, i) end)
    PanelTemplates_SetTab(f, 1)
    assertEquals(2, #f.Tabs)
    assertEquals("Achats", f.Tabs[2]:GetText())
    assertTrue(f.Tabs[1]:GetTop() <= f:GetBottom() + 1, "sous la fenêtre")
    for _, o in ipairs(f.Tabs) do assertTrue(o:GetWidth() >= o:GetTextWidth() + 20, "le mot tient") end
    assertTrue(f.Tabs[1].LeftActive:IsShown() and not f.Tabs[2].LeftActive:IsShown())
    f.Tabs[2]:Click()
    assertEquals(2, ouvert)
    assertTrue(f.Tabs[2].LeftActive:IsShown() and not f.Tabs[1].LeftActive:IsShown())
    f:Hide()
    local g = fenetre()
    lib.Onglets(g, { "Tout", "Lots" }, function(i) PanelTemplates_SetTab(g, i) end, { "TOPLEFT", 16, -40 })
    PanelTemplates_SetTab(g, 1)
    assertTrue(g.Tabs[1]:GetBottom() > g:GetBottom(), "dans la page")
    g:Hide()
end)
