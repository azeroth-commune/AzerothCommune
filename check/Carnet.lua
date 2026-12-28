-- Le carnet (Carnet.lua) : les encres. Lancé par check.lua (lancerModule).
return {
  encres = function(ctx)
    local lib = ctx.lib
    local function hex(nom) return ("%02x%02x%02x"):format(unpack((function(r, g, b) return { r * 255 + 0.5, g * 255 + 0.5, b * 255 + 0.5 } end)(lib.Couleur(nom)))) end
    local function encre(code) return lib.SurPapier("|cff" .. code .. "x|r"):match("^|cff(%x%x%x%x%x%x)x|r$") end
    -- Les couleurs de nos textes, chacune dans l'encre de sa teinte ; celles qui se lisent déjà ne bougent pas.
    for code, nom in pairs({ ffffff = "encre", ["999999"] = "taupe", ["59cc73"] = "olive", ["40ff40"] = "olive", ["1eff00"] = "olive",
      e64d4d = "brique", ff4040 = "brique", ffd100 = "ambre", e6994d = "ambre", ff9933 = "ambre", ["4dccd9"] = "ardoise", a98fff = "mauve" }) do
      assert(encre(code) == hex(nom), code .. " : " .. nom .. " attendu, " .. tostring(encre(code)))
    end
    assert(encre("0070dd") == hex("ardoise") and encre("a335ee") == hex("mauve"), "le bleu et le violet des objets, trop clairs pour le papier")
    assert(encre("402060") == "402060", "une couleur qui se lit déjà ne bouge pas")
    ITEM_QUALITY_COLORS = { [2] = { r = 0.12, g = 1, b = 0 } }
    assert(lib.SurPapier("2 × |cnIQ2:|Hitem:1|h[Cape]|h|r") == "2 × |cff" .. hex("olive") .. "|Hitem:1|h[Cape]|h|r", "la qualité d'un objet")
    ITEM_QUALITY_COLORS = nil
    -- Un texte reçu est échappé (« | » doublé, SECURITE.md de Handshake) : il le reste, aucun code n'y naît.
    assert(not lib.SurPapier("||cff00ff00OK||r"):gsub("||", ""):find("|", 1, true), "un code échappé reste échappé")
    assert(lib.SurPapier("||cff00ff00OK||r") == "||cff00ff00OK||r", "et tel quel")
    assert(lib.SurPapier("|||cffffffffa|r") == "|||cff" .. hex("encre") .. "a|r", "un « | » écrit, puis un vrai code")
    assert(lib.SurPapier(nil) == nil and lib.SurPapier(12) == 12 and lib.SurPapier("sans code") == "sans code", "le reste passe tel quel")
    -- Une valeur secrète du jeu passe telle quelle : jamais lue, ni comparée (le jeu lèverait une erreur).
    local secret, vu = {}, nil
    local vrai = issecretvalue
    issecretvalue = function(v) return v == secret end
    local t = lib.Texte({ CreateFontString = function() return { SetText = function(_, s) vu = s end, GetText = function() return vu end } end })
    t:SetText("|cffffffffavant|r")
    assert(t:GetText() == "|cffffffffavant|r" and vu ~= t:GetText(), "le texte d'origine rendu, l'encre affichée")
    t:SetText("2 × |Hitem:1:|h[Cape [bleue]]|h, ||h[non]||h")
    assert(vu == "2 × |Hitem:1:|hCape [bleue]|h, ||h[non]||h" and t:GetText():find("[Cape", 1, true), "un lien sans crochets à l'écran, entier dans GetText")
    t:SetText(secret)
    assert(vu == secret and t:GetText() == secret, "la valeur secrète affichée, l'ancien texte oublié")
    issecretvalue = vrai
    -- Chaque encre de texte se lit sur le papier et sur une carte (contraste 5,5).
    local function lum(nom)
      local s, k = 0, { 0.2126, 0.7152, 0.0722 }
      for i, v in ipairs({ lib.Couleur(nom) }) do if k[i] then s = s + k[i] * (v <= 0.03928 and v / 12.92 or ((v + 0.055) / 1.055) ^ 2.4) end end
      return s
    end
    for _, nom in ipairs({ "encre", "prune", "taupe", "olive", "ambre", "ambre_fonce", "brique", "ardoise", "mauve" }) do
      for _, fond in ipairs({ "papier", "carte" }) do
        local c = (lum(fond) + 0.05) / (lum(nom) + 0.05)
        assert(c >= 5.5, ("%s sur %s : contraste %.1f"):format(nom, fond, c))
      end
    end
    assert(not pcall(lib.Couleur, "vert pomme"), "une couleur hors du nuancier est refusée")
  end,
}
