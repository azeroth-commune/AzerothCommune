-- Azeroth Commune : le carnet, le look de toutes nos fenêtres (26/12/2026) : papier beige pointillé, encre prune, titres à la
-- main, cartes à liseré. Le modèle : la page « Quand poser à l'HV » de l'atelier (research/negoce/carte-prix/index.html).
-- Chaque élément est un vrai widget du jeu, rendu tel quel : l'appelant garde SetPoint, SetSize, SetText, SetScript…
-- Le texte est foncé sur fond clair, l'inverse du jeu : les codes couleur d'un texte (|cff…, liens d'objets) sont traduits
-- en encres lisibles au moment de l'écrire (surPapier). Un même texte sert donc à une fenêtre et à une bulle du jeu, qui
-- reste sombre.
-- Textures et polices (media/) : tools/carnet_textures.py et tools/carnet_polices.py de l'atelier.
local _, ns = ...
local lib = AzerothCommune
local MEDIA = "Interface\\AddOns\\AzerothCommune\\media\\"

---------------------------------------------------------------------------------------------------
-- Couleurs. Une couleur garde son sens partout : olive = vas-y, ambre = attends, brique = alerte, ardoise = information,
-- mauve = les autres, taupe = secondaire. « _clair » et « _pale » : les fonds de la même teinte.
-- Le papier est un beige rosé à mi-lumière (27/12/2026) : le crème presque blanc de la page web éblouissait en jeu (240 nits en
-- HDR, au milieu d'un décor sombre) et tirait vers le vert.
local NUANCIER = {
  papier = "d6c7b9", points = "cab9ab", carte = "e6dacf", trait = "bbaa9e",
  encre = "1d1026", prune = "3a2540", creme = "f3e3d9", rose = "bf8f86", taupe = "543c37", efface = "7a6459",
  olive = "2a4b06", olive_clair = "b9c088", olive_pale = "ccd0a6",
  ambre = "703600", ambre_fonce = "4a2d05", ambre_clair = "d9b473", ambre_pale = "e6d0a6",
  brique = "8a1620", brique_clair = "dda9a1", brique_pale = "e2bfb6",
  ardoise = "17478a", ardoise_clair = "b0bfce", ardoise_pale = "c6ced6",
  sable = "dcbf8e", sauge = "b9c29a", ciel = "a6b7c8", lilas = "bda9c6", -- les intercalaires (des teintes sans signification)
  mauve = "6a2490", vert = "6b7722", bleu = "3f6390", rouge = "b0443d",
}
local couleurs = {}
for nom, h in pairs(NUANCIER) do
  couleurs[nom] = { tonumber(h:sub(1, 2), 16) / 255, tonumber(h:sub(3, 4), 16) / 255, tonumber(h:sub(5, 6), 16) / 255 }
end
function lib.Couleur(nom, alpha)
  local c = couleurs[nom] or error("AzerothCommune.Couleur : pas de couleur « " .. tostring(nom) .. " » dans le carnet", 2)
  return c[1], c[2], c[3], alpha or 1
end

local function teinte(c, v, b, a) -- « olive » (et sa transparence), ou r, g, b, a
  if type(c) == "string" then return lib.Couleur(c, v) end
  return c, v, b, a or 1
end

-- L'encre d'une couleur prévue pour le fond sombre du jeu : elle-même si elle se lit sur le papier (contraste 4,5), sinon l'encre du carnet de la même teinte.
local function lumiere(r, g, b)
  local function f(v) return v <= 0.03928 and v / 12.92 or ((v + 0.055) / 1.055) ^ 2.4 end
  return 0.2126 * f(r) + 0.7152 * f(g) + 0.0722 * f(b)
end
local PAPIER = lumiere(unpack(couleurs.papier))
local function nomEncre(r, g, b)
  if (PAPIER + 0.05) / (lumiere(r, g, b) + 0.05) >= 4.5 then return end
  local haut, bas = math.max(r, g, b), math.min(r, g, b)
  if haut - bas < 0.16 * haut then return haut > 0.8 and "encre" or "taupe" end -- blanc, gris
  local d = haut - bas
  local t = haut == r and ((g - b) / d) % 6 or haut == g and (b - r) / d + 2 or (r - g) / d + 4 -- la teinte, de 0 à 6
  if t < 0.27 or t >= 5.6 then return "brique" elseif t < 1.15 then return "ambre" elseif t < 2.85 then return "olive"
  elseif t < 4.2 then return "ardoise" end
  return "mauve"
end
function lib.Encre(r, g, b)
  local nom = nomEncre(r, g, b)
  if nom then return lib.Couleur(nom) end
  return r, g, b, 1
end

local vus = {} -- code couleur → son encre (une vingtaine de codes en tout)
local function code(hex)
  hex = hex:lower()
  if not vus[hex] then
    local nom = nomEncre(tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255)
    vus[hex] = "|cff" .. (nom and NUANCIER[nom] or hex)
  end
  return vus[hex]
end
local function codeNomme(nom) -- |cnIQ2: (qualité d'un objet), |cnNORMAL_FONT_COLOR: (une couleur du jeu)
  local q = nom:match("^IQ(%d)$")
  local c = q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[tonumber(q)] or _G[nom]
  if type(c) ~= "table" or not c.r then return "|cff" .. NUANCIER.encre end
  return code(("%02x%02x%02x"):format(c.r * 255 + 0.5, c.g * 255 + 0.5, c.b * 255 + 0.5))
end
-- Une valeur secrète du jeu (les PV d'un ennemi…) s'affiche telle quelle, sans jamais être lue ni comparée.
local function secrete(s) return issecretvalue ~= nil and issecretvalue(s) end
-- Passe les codes couleur d'un texte par ces remplacements (fonction ou texte) ; un « | » échappé (« || ») n'en ouvre aucun.
local function recolorer(s, couleur, nommee, fin)
  if secrete(s) or type(s) ~= "string" or not s:find("|c", 1, true) then return s end
  s = s:gsub("||", "\1"):gsub("|c%x%x(%x%x%x%x%x%x)", couleur):gsub("|cn([^:|]+):", nommee):gsub("|r", fin)
  return (s:gsub("\1", "||"))
end
local function surPapier(s) return recolorer(s, code, codeNomme, "|r") end
lib.SurPapier = surPapier
local function sansCouleur(s) return recolorer(s, "", "", "") end
-- Un lien s'affiche sans ses crochets (28/12/2026) : ils servent au chat ; ici, l'icône et la couleur disent déjà l'objet. Le
-- lien reste entier dessous (|H…|h), et GetText rend le texte donné, crochets compris.
local function sansCrochets(s)
  if secrete(s) or type(s) ~= "string" then return s end
  return (s:gsub("|h%[([^|]*)%]|h", "|h%1|h"))
end

---------------------------------------------------------------------------------------------------
-- Polices : Excalifont (titres, étiquettes, boutons ; une seule graisse), Gelasio (texte ; en italique, les mentions). Ce sont
-- des objets police globaux du jeu : aussi pour SetFontObject. Un texte en cyrillique, chinois ou coréen garde la police du jeu.
local AILLEURS = { russian = "Fonts\\FRIZQT___CYR.TTF", korean = "Fonts\\2002.TTF", simplifiedchinese = "Fonts\\ARKai_T.ttf",
  traditionalchinese = "Fonts\\blei00d.TTF" }
local function police(nom, fichier, taille, couleur)
  local membres = { { alphabet = "roman", file = MEDIA .. fichier, height = taille, flags = "" } }
  for alphabet, f in pairs(AILLEURS) do
    membres[#membres + 1] = { alphabet = alphabet, file = f, height = taille, flags = "" }
  end
  CreateFontFamily(nom, membres):SetTextColor(lib.Couleur(couleur))
end
police("CarnetTitre", "Excalifont.ttf", 18, "encre")            -- le titre d'une fenêtre, un verdict
police("CarnetSousTitre", "Excalifont.ttf", 14, "encre")        -- le titre d'une partie
police("CarnetEtiquette", "Excalifont.ttf", 12, "taupe")        -- un en-tête de colonne, un libellé de champ
police("CarnetTexte", "Gelasio.ttf", 13, "encre")
police("CarnetPetit", "Gelasio.ttf", 11, "encre")               -- les lignes d'une liste, d'un tableau
police("CarnetMention", "Gelasio-Italique.ttf", 13, "taupe")    -- secondaire : une aide, un état vide
police("CarnetMentionPetite", "Gelasio-Italique.ttf", 11, "taupe")
police("CarnetBouton", "Excalifont.ttf", 13, "encre")
police("CarnetBoutonActif", "Excalifont.ttf", 13, "creme")
police("CarnetBoutonInactif", "Excalifont.ttf", 13, "efface")

-- Les textes d'un widget écrits à l'encre : SetText et SetFormattedText traduisent les codes couleur ; GetText rend le texte
-- donné, avec ses couleurs d'origine (une bulle du jeu, sombre, peut le reprendre). w.plein (un bouton prune) : tout en crème,
-- une encre du papier ne s'y lirait pas.
local function encrer(w)
  local lire = w.GetText
  for _, methode in ipairs({ "SetText", "SetTextToFit" }) do
    local ecrire = w[methode]
    w[methode] = ecrire and function(self, s)
      local encre = sansCrochets((self.plein and sansCouleur or surPapier)(s))
      self.donne = nil
      if not secrete(s) and encre ~= s then self.donne = s end
      return ecrire(self, encre)
    end
  end
  function w:SetFormattedText(f, ...) return self:SetText(f:format(...)) end
  function w:GetText() return self.donne or lire(self) end
  return w
end
-- Un texte du carnet : police = l'un des noms ci-dessus (CarnetPetit par défaut).
function lib.Texte(parent, policeDuTexte, couche, nom)
  return encrer(parent:CreateFontString(nom, couche or "OVERLAY", policeDuTexte or "CarnetPetit"))
end

---------------------------------------------------------------------------------------------------
-- Formes. Une texture de media/ aux coins intacts à toute taille : seul son milieu s'étire (marge, margeV : ses bords, en
-- texels). echelle : les unités d'un texel (0,5 : les textures sont dessinées à 2 texels par unité).
local function trancher(t, fichier, marge, margeV, echelle)
  t:SetTexture(MEDIA .. fichier)
  t:SetTextureSliceMargins(marge, margeV, marge, margeV)
  t:SetTextureSliceMode(Enum.UITextureSliceMode.Stretched)
  t:SetScale(echelle)
end
local function forme(cadre, fichier, marge, couleur, couche, sous, alpha)
  local t = cadre:CreateTexture(nil, couche or "BACKGROUND", nil, sous or 0)
  trancher(t, fichier, marge, marge, 0.5)
  t:SetAllPoints()
  t:SetVertexColor(lib.Couleur(couleur, alpha))
  return t
end
-- Le quadrillage de points du papier, à cette distance du bord : un carreau de 44 unités répété. Dans un cadre à lui : un
-- add-on peut poser son propre OnSizeChanged sur sa fenêtre.
local CARREAU = 44
local function pointiller(cadre, retrait)
  local c = CreateFrame("Frame", nil, cadre)
  c:SetPoint("TOPLEFT", retrait, -retrait)
  c:SetPoint("BOTTOMRIGHT", -retrait, retrait)
  c:SetFrameLevel(cadre:GetFrameLevel())
  local t = c:CreateTexture(nil, "BACKGROUND", nil, -6)
  t:SetTexture(MEDIA .. "points", "REPEAT", "REPEAT")
  t:SetAllPoints()
  t:SetVertexColor(lib.Couleur("points"))
  c:SetScript("OnSizeChanged", function(_, w, h)
    local u, v = w / CARREAU, h / CARREAU
    t:SetTexCoord(0, 0, 0, v, u, 0, u, v)
  end)
end
-- Un signe de media/ tracé à la plume, carré : « coche », « croix », « chevron », « fleche », « tourner »…
function lib.Signe(cadre, fichier, cote, couleur, couche)
  local t = cadre:CreateTexture(nil, couche or "ARTWORK")
  t:SetTexture(MEDIA .. fichier)
  t:SetSize(cote, cote)
  t:SetVertexColor(lib.Couleur(couleur))
  return t
end

-- L'icône d'un objet ou d'un sort, coins arrondis : une texture (SetTexture, SetPoint…) ; le contour noir peint dans les
-- icônes du jeu est rogné.
function lib.Icone(cadre, cote, couche)
  local t = cadre:CreateTexture(nil, couche or "ARTWORK")
  t:SetSize(cote, cote)
  t:SetTexCoord(0.06, 0.94, 0.06, 0.94)
  local m = cadre:CreateMaskTexture()
  m:SetTexture(MEDIA .. "icone", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
  m:SetAllPoints(t)
  t:AddMaskTexture(m)
  return t
end

-- Des hachures : ce qu'il faut encore, à côté de ce qui est là, en plein (sur la page : prévu, relevé). Une texture à teinter
-- (SetVertexColor), dont la taille se donne par SetSize.
function lib.Hachures(cadre, couche)
  local t = cadre:CreateTexture(nil, couche or "ARTWORK")
  t:SetTexture(MEDIA .. "hachures", "REPEAT", "REPEAT")
  local tailler = t.SetSize
  function t:SetSize(w, h)
    tailler(self, w, h)
    local u, v = w / 32, h / 32
    self:SetTexCoord(0, 0, 0, v, u, 0, u, v)
  end
  return t
end

-- Un titre et son trait rose, long de 92, moins si le titre est plus court (il suit SetText).
function lib.Titre(parent, texte, policeDuTexte)
  local t = lib.Texte(parent, policeDuTexte or "CarnetSousTitre")
  t:SetJustifyH("LEFT")
  t:SetWordWrap(false)
  local trait = parent:CreateTexture(nil, "ARTWORK")
  trait:SetTexture(MEDIA .. "souligne")
  trait:SetVertexColor(lib.Couleur("rose"))
  trait:SetPoint("TOPLEFT", t, "BOTTOMLEFT", -2, 2)
  trait:SetHeight(7)
  local ecrire = t.SetText
  function t:SetText(s)
    ecrire(self, s)
    trait:SetWidth(math.min(92, math.max(24, self:GetUnboundedStringWidth() + 4)))
  end
  t.trait = trait
  t:SetText(texte or "")
  return t
end

-- Le trait de feutre derrière la phrase clé d'une fenêtre, sur le bas du texte : « olive_clair », « ambre_clair »… (nil : sans).
function lib.Surligner(texte, couleur)
  local t = texte.feutre
  if not t then
    t = texte:GetParent():CreateTexture(nil, "BORDER", nil, 3)
    t:SetTexture(MEDIA .. "feutre")
    t:SetPoint("TOPLEFT", texte, "LEFT", -6, -1)
    t:SetPoint("BOTTOMRIGHT", texte, 6, -1)
    texte.feutre = t
  end
  t:SetShown(couleur ~= nil)
  if couleur then t:SetVertexColor(lib.Couleur(couleur)) end
end

-- L'habit d'une fenêtre (Interface.lua) : une feuille de papier pointillé, bord prune, ombre rose nette (l'élément choisi de
-- la page) ; son titre (f.title), sa croix (f.CloseButton).
function ns.habillerFenetre(f, titre)
  local ombre = forme(f, "fond14", 28, "rose", "BACKGROUND", -8)
  ombre:ClearAllPoints()
  ombre:SetPoint("TOPLEFT", 8, -8) -- 4 unités : la texture est à l'échelle 0,5
  ombre:SetPoint("BOTTOMRIGHT", 8, -8)
  forme(f, "fond14", 28, "papier", "BACKGROUND", -7)
  pointiller(f, 6)
  forme(f, "bord14", 28, "prune", "BORDER", -8)
  f.title = lib.Titre(f, titre, "CarnetTitre")
  f.title:SetPoint("TOPLEFT", 16, -7)
  f.title:SetPoint("RIGHT", f, "TOPRIGHT", -52, 0)
  function f:SetTitle(s) self.title:SetText(s) end
  f.CloseButton = lib.BoutonSigne(f, "croix", 16)
  f.CloseButton:SetPoint("TOPRIGHT", -10, -10)
  f.CloseButton:SetFrameLevel(510) -- au-dessus de tout contenu, comme la croix du jeu
  f.CloseButton:SetScript("OnClick", function() f:Hide() end)
end

-- Nos réactions à un script d'un widget (sa taille, son focus) : SetScript effacerait les crochets du jeu, elles se remettent
-- donc après celui de l'appelant.
local function reagir(w, script, fn)
  w:HookScript(script, fn)
  local poser = w.SetScript
  function w:SetScript(quoi, ...)
    poser(self, quoi, ...)
    if quoi == script then self:HookScript(script, fn) end
  end
end

---------------------------------------------------------------------------------------------------
-- Une carte : le fond clair sur lequel on pose un contenu (liste, fiche, case d'un arbre). opts : { genre = "Button", nom,
-- gabarit, coins = 14 (grande carte ; 9 sinon) }. c:Lisere("olive") : le trait coloré de gauche, qui porte l'état (nil : sans).
-- c:Choisie(vrai) : bord prune et ombre rose. c:Fond("ambre_pale"), c:Bord("ambre") : ses couleurs ; partout, un nom du
-- nuancier (et une transparence) ou r, g, b, a.
function lib.Carte(parent, opts)
  opts = opts or {}
  local c = CreateFrame(opts.genre or "Frame", opts.nom, parent, opts.gabarit)
  local r, marge = opts.coins == 14 and "14" or "9", opts.coins == 14 and 28 or 18
  local ombre = forme(c, "fond" .. r, marge, "rose", "BACKGROUND", -8)
  ombre:ClearAllPoints()
  ombre:SetPoint("TOPLEFT", 5, -5)
  ombre:SetPoint("BOTTOMRIGHT", 5, -5)
  ombre:Hide()
  local fond, bord = forme(c, "fond" .. r, marge, "carte", "BACKGROUND", -7), forme(c, "bord" .. r, marge, "trait", "BORDER", 1)
  local lisere
  function c:Lisere(couleur, ...)
    if couleur == nil then if lisere then lisere:Hide() end return end
    if not lisere then
      lisere = forme(self, "lisere" .. r, marge, "taupe", "BORDER", 2)
      lisere:ClearAllPoints()
      lisere:SetPoint("TOPLEFT")
      lisere:SetPoint("BOTTOMLEFT")
      lisere:SetWidth(64)
    end
    lisere:SetVertexColor(teinte(couleur, ...))
    lisere:Show()
  end
  function c:Choisie(oui)
    self.choisie = oui and true or false
    ombre:SetShown(self.choisie)
    bord:SetVertexColor(lib.Couleur(oui and "prune" or "trait"))
  end
  if opts.genre == "Button" then forme(c, "bord" .. r, marge, "taupe", "HIGHLIGHT") end
  function c:Fond(...) fond:SetVertexColor(teinte(...)) end
  function c:Bord(...) bord:SetVertexColor(teinte(...)) end
  return c
end

---------------------------------------------------------------------------------------------------
-- Un bouton : une pilule tracée au taupe, en Excalifont. gabarit : celui d'un bouton sécurisé (« SecureActionButtonTemplate »).
-- b:Actif(vrai) : fond prune, texte crème : le choix en cours parmi plusieurs, même grisé (on y est déjà). b:Principal() : l'action
-- principale d'une vue, prune aussi, mais pâle quand elle est grisée.
-- La pilule est haute de 64 texels, ses bouts sont des demi-ronds de 32 : à l'échelle du bouton, ils restent ronds.
local function pilule(t, fichier, hauteur) trancher(t, fichier, 32, 0, hauteur / 64) end
-- Rappelle ajuster(hauteur) quand la hauteur de w change (sa largeur, elle, ne demande rien) ; rend ce rappel, forcé.
local function suivreHauteur(w, ajuster)
  local faite
  reagir(w, "OnSizeChanged", function(_, _, h) if h ~= faite then faite = h; ajuster(h) end end)
  return function() faite = w:GetHeight(); ajuster(faite) end
end
function lib.Bouton(parent, nom, gabarit)
  local b = encrer(CreateFrame("Button", nom, parent, gabarit))
  b.Text = b:CreateFontString(nil, "OVERLAY", "CarnetBouton")
  b.Text:SetPoint("CENTER")
  b:SetFontString(b.Text)
  local fichiers, textures = { NormalTexture = "bouton", PushedTexture = "bouton-presse", DisabledTexture = "bouton-inactif",
    HighlightTexture = "pilule" }, {}
  for methode, fichier in pairs(fichiers) do
    b["Set" .. methode](b, MEDIA .. fichier)
    textures[methode] = b["Get" .. methode](b)
    textures[methode]:SetAllPoints()
  end
  textures.HighlightTexture:SetBlendMode("BLEND")
  local ajuster = suivreHauteur(b, function(h) for methode, t in pairs(textures) do pilule(t, fichiers[methode], h) end end)
  local function plein(oui, grise)
    if b.plein == oui and b.pleinGrise == grise then return end
    b.plein, b.pleinGrise = oui, grise
    fichiers.NormalTexture, fichiers.DisabledTexture = oui and "bouton-actif" or "bouton", grise and "bouton-actif" or "bouton-inactif"
    textures.HighlightTexture:SetVertexColor(lib.Couleur("rose", oui and 0.12 or 0.28))
    b:SetNormalFontObject(oui and "CarnetBoutonActif" or "CarnetBouton")
    b:SetHighlightFontObject(oui and "CarnetBoutonActif" or "CarnetBouton")
    b:SetDisabledFontObject(grise and "CarnetBoutonActif" or "CarnetBoutonInactif")
    ajuster()
    local texte = b:GetText()
    if texte then b:SetText(texte) end -- ses couleurs : à l'encre, ou aucune
  end
  function b:Actif(oui) self.actif = oui and true or false; plein(self.actif, self.actif) end
  function b:Principal() plein(true, false) end
  b:SetPushedTextOffset(0, -1)
  b:SetSize(100, 22)
  b:Actif(false)
  return b
end

-- Une pastille : un mot dans une pilule (un état, une étiquette), large comme lui. p:SetText(« pose ») ; p:Teinte("olive") :
-- fond clair et texte de cette teinte (PASTILLES), prune pour ce qui attend le joueur ; p:Teinte(r, g, b) : fond de carte, bord
-- de cette couleur.
local PASTILLES = { olive = { "olive_clair", "olive" }, ambre = { "ambre_clair", "ambre_fonce" }, brique = { "brique_clair", "brique" },
  ardoise = { "ardoise_clair", "ardoise" }, taupe = { "trait", "taupe" }, prune = { "prune", "creme" } }
function lib.Pastille(parent, genre, nom)
  local p = CreateFrame(genre or "Frame", nom, parent)
  local fond, bord = p:CreateTexture(nil, "BACKGROUND"), p:CreateTexture(nil, "BORDER")
  fond:SetAllPoints()
  bord:SetAllPoints()
  p.text = lib.Texte(p, "CarnetEtiquette")
  p.text:SetPoint("LEFT", 8, 0)
  p.text:SetPoint("RIGHT", -8, 0)
  p.text:SetJustifyH("LEFT")
  p.text:SetWordWrap(false)
  local ajuster = suivreHauteur(p, function(h) pilule(fond, "pilule", h); pilule(bord, "pilule-bord", h) end)
  function p:SetText(s)
    self.text:SetText(s)
    self:SetWidth(self.text:GetUnboundedStringWidth() + 17)
  end
  function p:GetText() return self.text:GetText() end
  function p:Teinte(c, ...)
    local t = PASTILLES[c]
    self.teinte = t and c
    fond:SetVertexColor(lib.Couleur(t and t[1] or "carte"))
    bord:SetVertexColor(teinte(t and t[1] or c, ...))
    self.text:SetTextColor(lib.Couleur(t and t[2] or "encre"))
  end
  p:SetSize(40, 17)
  ajuster()
  p:Teinte("olive")
  return p
end

-- Un petit bouton sans cadre : un signe à la plume (« croix », « tourner »…), taupe ; brique (la croix) ou prune au survol.
function ns.signer(b, fichier)
  local vif = fichier == "croix" and "brique" or "prune"
  for methode, couleur in pairs({ NormalTexture = "taupe", PushedTexture = vif, HighlightTexture = vif, DisabledTexture = "trait" }) do
    b["Set" .. methode](b, MEDIA .. fichier)
    local t = b["Get" .. methode](b)
    t:SetAllPoints()
    t:SetVertexColor(lib.Couleur(couleur))
  end
  b:GetHighlightTexture():SetBlendMode("BLEND")
end
function lib.BoutonSigne(parent, fichier, cote, nom)
  local b = CreateFrame("Button", nom, parent)
  b:SetSize(cote or 16, cote or 16)
  ns.signer(b, fichier)
  return b
end

-- Une case à cocher, son texte à droite (c.Text, comme le gabarit du jeu).
function lib.Case(parent, nom)
  local c = CreateFrame("CheckButton", nom, parent)
  c:SetSize(24, 24)
  local function poser(methode, fichier, couleur, cote, alpha)
    c["Set" .. methode](c, MEDIA .. fichier)
    local t = c["Get" .. methode](c)
    t:ClearAllPoints()
    t:SetPoint("CENTER")
    t:SetSize(cote, cote)
    t:SetVertexColor(lib.Couleur(couleur, alpha))
    return t
  end
  local fond = lib.Signe(c, "case", 16, "carte", "BACKGROUND")
  fond:SetPoint("CENTER")
  poser("NormalTexture", "case-bord", "taupe", 16)
  poser("PushedTexture", "case-bord", "prune", 16)
  poser("HighlightTexture", "case-bord", "prune", 16):SetBlendMode("BLEND")
  local coche = poser("CheckedTexture", "coche", "olive", 18)
  coche:SetPoint("CENTER", 2, 2)
  poser("DisabledCheckedTexture", "coche", "efface", 18):SetPoint("CENTER", 2, 2)
  c.Text = lib.Texte(c, "CarnetTexte", "ARTWORK")
  c.Text:SetPoint("LEFT", c, "RIGHT", 0, 0)
  c.text = c.Text -- les deux noms du gabarit du jeu
  return c
end

-- Un champ de saisie : une ligne, fond clair, bord taupe, prune quand on y écrit. Les gestes du gabarit du jeu (Échap, Tab).
function lib.Champ(parent, nom)
  local e = CreateFrame("EditBox", nom, parent, "InputBoxScriptTemplate")
  e:SetFontObject("CarnetTexte")
  e:SetJustifyH("LEFT") -- (SetFontObject le remet au centre)
  e:SetTextInsets(4, 4, 0, 0)
  local function autour(t) t:ClearAllPoints(); t:SetPoint("TOPLEFT", -8, 0); t:SetPoint("BOTTOMRIGHT", 0, 0); return t end
  autour(forme(e, "fond9", 18, "carte", "BACKGROUND", -7))
  local bord = autour(forme(e, "bord9", 18, "taupe", "BACKGROUND", -6))
  reagir(e, "OnEditFocusGained", function() bord:SetVertexColor(lib.Couleur("prune")) end)
  reagir(e, "OnEditFocusLost", function() bord:SetVertexColor(lib.Couleur("taupe")) end)
  -- Un lien d'objet (Maj+clic, une liste reçue) arrive dans sa couleur du jeu, blanche ou pâle : mis à l'encre aussitôt.
  reagir(e, "OnTextChanged", function(self)
    local s = self:GetText()
    local encre = surPapier(s)
    if encre == s then return end
    local place = self:GetCursorPosition()
    self:SetText(encre)
    self:SetCursorPosition(#surPapier(s:sub(1, place)))
  end)
  return e
end

---------------------------------------------------------------------------------------------------
-- Menus. Le style d'un menu ouvert se choisit par son propriétaire (menuMixin, prévu par le jeu) : une carte à bord prune.
-- Les morceaux d'un menu sont prêtés par le jeu et rendus à la fermeture : que des aplats, rien à défaire.
local StyleMenu = CreateFromMixins(MenuStyle1Mixin or {})
function StyleMenu:Generate()
  for k, couleur in ipairs({ "prune", "carte" }) do
    local t = self:AttachTexture()
    t:SetDrawLayer("BACKGROUND", -8 + k)
    t:SetColorTexture(lib.Couleur(couleur))
    t:SetPoint("TOPLEFT", k == 1 and -1.5 or 0, k == 1 and 1.5 or 0)
    t:SetPoint("BOTTOMRIGHT", k == 1 and 1.5 or 0, k == 1 and -1.5 or 0)
  end
end
function StyleMenu:GetInset() return { left = 8, top = 6, right = 8, bottom = 6 } end
local function retoucher(t, fichier, couleur, cote) -- la marque d'une entrée (rond ou case), empruntée au jeu
  if not t then return end
  t:SetTexture(MEDIA .. fichier)
  t:SetTexCoord(0, 1, 0, 1)
  t:SetSize(cote, cote)
  t:SetVertexColor(lib.Couleur(couleur))
end
local function encrerEntrees(description)
  for _, e in description:EnumerateElementDescriptions() do
    e:AddInitializer(function(cadre)
      local rond = e.IsRadio and e:IsRadio()
      if rond or e.IsCheckbox and e:IsCheckbox() then
        retoucher(cadre.leftTexture1, rond and "rond-bord" or "case-bord", "taupe", 14)
        retoucher(cadre.leftTexture2, rond and "rond" or "coche", rond and "prune" or "olive", rond and 7 or 14)
        if cadre.leftTexture2 then
          cadre.leftTexture2:ClearAllPoints()
          cadre.leftTexture2:SetPoint("CENTER", cadre.leftTexture1, "CENTER", rond and 0 or 1, rond and 0 or 1)
        end
      end
      local h = cadre.highlight -- celle du jeu ajoute de la lumière : invisible sur du papier
      if h then h:SetBlendMode("BLEND"); h:SetColorTexture(lib.Couleur("rose", 0.45)) end
      local t = cadre.fontString
      if t then
        t:SetFontObject("CarnetTexte")
        t:SetTextColor(lib.Couleur(e:IsEnabled() and "encre" or "efface"))
        if e.text then t:SetTextToFit(sansCrochets(surPapier(e.text))) end
      end
    end)
    encrerEntrees(e)
  end
end
local function peupler(remplir) return function(proprietaire, racine, ...) remplir(proprietaire, racine, ...); encrerEntrees(racine) end end

-- Un menu déroulant : le DropdownButton du jeu (SetupMenu, GenerateMenu, OverrideText…), au look d'un champ.
function lib.Choix(parent, nom)
  local d = CreateFrame("DropdownButton", nom, parent, "WowStyle1DropdownTemplate")
  d.menuMixin = StyleMenu
  d:SetHeight(22)
  d.Background:SetTexture(nil)
  d.Background:Hide()
  d.Arrow:Hide()
  forme(d, "fond9", 18, "carte", "BACKGROUND", -7)
  local bord = forme(d, "bord9", 18, "taupe", "BACKGROUND", -6)
  local chevron = lib.Signe(d, "chevron", 12, "taupe", "OVERLAY")
  chevron:SetPoint("RIGHT", -7, -1)
  encrer(d.Text)
  d.Text:SetFontObject("CarnetTexte")
  d.Text:SetJustifyH("LEFT")
  d.Text:ClearAllPoints()
  d.Text:SetPoint("LEFT", 9, 0)
  d.Text:SetPoint("RIGHT", chevron, "LEFT", -4, 0)
  d.Text:SetHeight(14)
  function d:OnButtonStateChanged() -- à chaque survol, clic, ouverture : le gabarit y remettait sa flèche et son texte blanc
    local ouvert = self:IsMenuOpen() or self:IsOver()
    bord:SetVertexColor(lib.Couleur(not self:IsEnabled() and "trait" or ouvert and "prune" or "taupe"))
    chevron:SetVertexColor(lib.Couleur(not self:IsEnabled() and "trait" or ouvert and "prune" or "taupe"))
    self.Text:SetTextColor(lib.Couleur(self:IsEnabled() and "encre" or "efface"))
  end
  local preparer = d.SetupMenu
  function d:SetupMenu(remplir) return preparer(self, peupler(remplir)) end
  d:RegisterCallback(DropdownButtonMixin.Event.OnMenuClose, d.OnButtonStateChanged, d) -- le jeu ne le dit pas de lui-même
  d:OnButtonStateChanged()
  return d
end
-- Un menu ouvert sous la souris (clic droit) : MenuUtil.CreateContextMenu, à l'encre.
function lib.MenuContextuel(proprietaire, remplir)
  proprietaire.menuMixin = StyleMenu
  return MenuUtil.CreateContextMenu(proprietaire, peupler(remplir))
end

---------------------------------------------------------------------------------------------------
-- Les onglets d'une fenêtre : les intercalaires d'un carnet (idée de Virgile, 26/12/2026). Celui ouvert est du papier de la page,
-- qu'il prolonge ; les autres dépassent de dessous, chacun d'une teinte. noms = { « Route », « Achats » } ; ouvrir(i) : au clic.
-- place = { point… } du premier : une rangée de pilules dans la page (deux vues d'une même liste), prune pour celle choisie.
-- Dans f.Tabs (nommés <f>Tab<i> si f a un nom) ; PanelTemplates_SetTab(f, i) montre l'onglet ouvert, comme pour ceux du jeu,
-- dont ils ont les textures (Left, Middle, Right : fermé ; LeftActive… : ouvert).
local TEINTES = { "rose", "sable", "sauge", "ciel", "lilas" }
local function ajusterOnglet(o) o:SetWidth(math.max(44, o:GetTextWidth() + 26)) end
local function onglet(parent, nom, i, pilules)
  local o = encrer(CreateFrame("Button", nom, parent))
  o:SetSize(60, 24)
  o:SetMotionScriptsWhileDisabled(true)
  o.Text = o:CreateFontString(nil, "OVERLAY", "CarnetBouton")
  o.Text:SetPoint("CENTER")
  o:SetFontString(o.Text)
  local function texture(fichier, couleur, couche, sous, haut, bas)
    local t = o:CreateTexture(nil, couche, nil, sous)
    if pilules then pilule(t, fichier, 24) else trancher(t, fichier, 18, 18, 0.5) end
    t:SetPoint("TOPLEFT", 0, 2 * (haut or 0)) -- (à l'échelle 0,5 : le double de l'écart voulu)
    t:SetPoint("BOTTOMRIGHT", 0, 2 * (bas or 0))
    if couleur then t:SetVertexColor(lib.Couleur(couleur)) end
    return t
  end
  local function rien() local t = o:CreateTexture(); t:SetSize(0.1, 0.1); return t end
  if pilules then
    o.Left, o.Middle, o.Right = texture("bouton", nil, "BACKGROUND"), rien(), rien()
    o.LeftActive, o.MiddleActive, o.RightActive = texture("bouton-actif", nil, "BACKGROUND"), rien(), rien()
    texture("pilule", "rose", "HIGHLIGHT"):SetAlpha(0.28)
    o:SetDisabledFontObject("CarnetBoutonActif")
  else
    -- Fermé : plus court, et l'ombre de la page sur son bord ; ouvert : il efface le bord de la page au-dessus de lui.
    o.Left, o.Middle = texture("onglet", TEINTES[(i - 1) % #TEINTES + 1], "BACKGROUND", 1, 0, 3), texture("onglet-bord", "prune", "BORDER", 1, 0, 3)
    o.Right = o:CreateTexture(nil, "ARTWORK")
    o.Right:SetColorTexture(lib.Couleur("prune", 0.14))
    o.Right:SetPoint("TOPLEFT", 1.5, 0)
    o.Right:SetPoint("TOPRIGHT", -1.5, 0)
    o.Right:SetHeight(3)
    o.LeftActive, o.MiddleActive = texture("onglet", "papier", "BACKGROUND", 2, 2, 0), texture("onglet-bord", "prune", "BORDER", 2, 0.5, 0)
    o.RightActive = rien()
    texture("onglet", "carte", "HIGHLIGHT", 0, 0, 3):SetAlpha(0.35)
    o:SetDisabledFontObject("CarnetBouton")
  end
  o:SetNormalFontObject("CarnetBouton")
  o:SetHighlightFontObject("CarnetBouton")
  o.SetDisabledFontObject = function() end -- (l'onglet ouvert est désactivé ; PanelTemplates_SelectTab lui rendrait la police du jeu)
  o.selectedTextY, o.deselectedTextY = pilules and 0 or -1, pilules and 0 or 1
  o:SetScript("OnShow", ajusterOnglet) -- (une police pas encore chargée à la création)
  return o
end
function lib.Onglets(f, noms, ouvrir, place)
  f.Tabs = {}
  for i, texte in ipairs(noms) do
    local o = onglet(f, f:GetName() and f:GetName() .. "Tab" .. i, i, place ~= nil)
    o:SetID(i)
    o:SetText(texte)
    ajusterOnglet(o)
    o:SetScript("OnClick", function() ouvrir(i) end)
    f.Tabs[i] = o
  end
  f.Tabs[1]:SetPoint(unpack(place or { "TOPLEFT", f, "BOTTOMLEFT", 18, 0 }))
  PanelTemplates_SetNumTabs(f, #noms) -- (accroche chaque onglet à droite du précédent)
end

---------------------------------------------------------------------------------------------------
-- Un défilement : celui du jeu (s.ScrollBar), sa barre réduite à un curseur rose, sans flèches, cachée quand tout tient.
function lib.Defilement(parent, nom)
  local s = CreateFrame("ScrollFrame", nom, parent, "UIPanelScrollFrameTemplate")
  local barre = s.ScrollBar
  for _, cle in ipairs({ "ScrollUpButton", "ScrollDownButton" }) do
    barre[cle]:SetAlpha(0)
    barre[cle]:EnableMouse(false)
  end
  barre:ClearAllPoints()
  barre:SetPoint("TOPLEFT", s, "TOPRIGHT", 8, -2)
  barre:SetPoint("BOTTOMLEFT", s, "BOTTOMRIGHT", 8, 2)
  barre:SetWidth(8)
  barre:SetThumbTexture(MEDIA .. "pilule-haute")
  local curseur = barre:GetThumbTexture()
  curseur:SetTexCoord(0, 1, 0, 1)
  curseur:SetSize(7, 36)
  curseur:SetVertexColor(lib.Couleur("rose"))
  s.scrollBarHideable = true -- (ScrollFrame_OnScrollRangeChanged)
  barre:Hide() -- jusqu'à ce que le jeu dise que ça déborde
  return s
end
