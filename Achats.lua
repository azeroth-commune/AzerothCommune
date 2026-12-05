-- Azeroth Commune, la base, achats immédiats à l'HV (Composants#43, AzerothCommune#116) : l'achat confirmé, quel que soit
-- le chemin (HV du jeu, Auctionator, mode marchand du Négoce), est
--   * ajouté au courrier relevé du perso connecté (chars[perso].mail, type « inventaires »), sans attendre d'ouvrir la boîte ;
--     la relève suivante de la boîte (Personnage.lua) remplace le champ entier : la vérité efface un achat mal compté ;
--   * annoncé aux add-ons par AzerothCommune:QuandAchatHV(fn) : fn(id, quantité, prix total en cuivre, GUID du perso).
-- Le courrier n'est complété que si « inventaires » est souscrit ; le rappel est appelé dans tous les cas (un signal, pas
-- un relevé). Marchandise : ConfirmCommoditiesPurchase retient l'achat au total du devis (COMMODITY_PRICE_UPDATED), compté à
-- COMMODITY_PURCHASE_SUCCEEDED (COMMODITY_PURCHASED, s'il arrive le premier, le compte aussi : un achat ne compte qu'une
-- fois), oublié à COMMODITY_PURCHASE_FAILED. Objet à l'unité : PlaceBid au prix d'achat immédiat retient l'objet lu par
-- GetAuctionInfoByID, compté à AUCTION_HOUSE_PURCHASE_COMPLETED ; une enchère plus basse ne compte pas.
-- Les appels du jeu sont crochetés (hooksecurefunc, jamais remplacés) : tout plantage est avalé, le jeu n'en sait rien.
-- Sonde « achat HV » : l'objet, la quantité et le prix de chaque achat compté sont des nombres ; un événement du jeu
-- qui change de forme la met au rouge.
local _, ns = ...
local lib = AzerothCommune

-- Deux appels : compter(id, qte, prix) à chaque achat (des nombres), et le contrôle des crochets (« crochets posés », ou
-- « manque : … » : un appel ou un événement du jeu absent au chargement).
local manque -- { nom, … } : ce qui n'a pu être crocheté ni enregistré, rempli au chargement
local function controle()
  local m = {}
  for _, nom in ipairs(manque or {}) do m[#m + 1] = nom end
  for _, nom in ipairs({ "StartCommoditiesPurchase", "ConfirmCommoditiesPurchase", "PlaceBid" }) do
    if not (C_AuctionHouse and C_AuctionHouse[nom]) then m[#m + 1] = nom end
  end
  return ns.sonder("achat HV", #m == 0 and "crochets posés" or ("manque : " .. table.concat(m, ", ")))
end
ns.declarerSonde("achat HV", "les appels et événements d'achat de l'HV sont là ; un achat confirmé donne un objet, une quantité et un prix, des nombres",
  function(id, qte, prix)
    return id == "crochets posés" or (type(id) == "number" and type(qte) == "number" and qte > 0 and type(prix) == "number")
  end, controle)

ns.rappelsAchat = {}
function lib:QuandAchatHV(fn)
  table.insert(ns.rappelsAchat, fn)
  return true
end

local function signaler(err) if geterrorhandler then geterrorhandler()(err) end end -- une erreur ne disparaît pas (comme le reste du socle)
ns.signaler = signaler -- aussi pour Lettres.lua

-- Le courrier et les rappels ; une erreur ici est rendue au gestionnaire du jeu, la sonde est déjà passée.
local function compter(id, qte, prix)
  ns.sonder("achat HV", id, qte, prix)
  if type(id) ~= "number" or type(qte) ~= "number" then return end
  local guid = lib.Personnage().guid
  if ns.souscrit("inventaires") then
    local c = ns.char()
    c.mail = c.mail or {}
    table.insert(c.mail, { sender = "Hôtel des ventes", subject = "Achat immédiat", money = 0, cod = 0, items = { { id = id, count = qte } } })
  end
  for _, fn in ipairs(ns.rappelsAchat) do
    local ok, err = pcall(fn, id, qte, prix, guid)
    if not ok then signaler(err) end
  end
end

-- ponytail: un seul achat de marchandise en cours à la fois (le jeu n'en confirme qu'un) ; une pile hors marchandise compte 1
-- (AuctionInfo n'a pas de quantity sur Forever) : la relève de la boîte corrige.
local devis, enCours = {}, nil -- devis[id] = total annoncé ; enCours = { id, qte, total } : marchandise confirmée, pas encore comptée
local unites = {} -- unites[auctionID] = { id, qte, prix } : PlaceBid au prix d'achat immédiat, pas encore compté
local cles = {} -- itemKey des recherches d'objet vues (ITEM_SEARCH_RESULTS_UPDATED) : où chercher l'annonce si le jeu n'en dit rien
local achete

-- Repli de Mastercraft et du Négoce : GetAuctionInfoByID peut ne rien rendre ; l'annonce est alors dans les résultats d'une
-- recherche d'objet. Rend id, quantité, prix d'achat immédiat.
local function annonce(auctionID)
  local info = C_AuctionHouse.GetAuctionInfoByID(auctionID)
  if info then return info.itemKey and info.itemKey.itemID, info.quantity or 1, info.buyoutAmount end
  for _, cle in ipairs(cles) do
    for i = 1, C_AuctionHouse.GetNumItemSearchResults(cle) or 0 do
      local r = C_AuctionHouse.GetItemSearchResultInfo(cle, i)
      if r and r.auctionID == auctionID then return cle.itemID, r.quantity or 1, r.buyoutAmount end
    end
  end
end

manque = {}
local function crocheter(nom, fn)
  local ok = C_AuctionHouse and C_AuctionHouse[nom] and pcall(hooksecurefunc, C_AuctionHouse, nom, function(...)
    local ok, err = pcall(fn, ...)
    if not ok then signaler(err) end
  end)
  if not ok then manque[#manque + 1] = nom end
end
crocheter("StartCommoditiesPurchase", function(id) achete, devis[id] = id, nil end) -- le devis d'un achat précédent ne sert pas
crocheter("ConfirmCommoditiesPurchase", function(id, qte) enCours = { id = id, qte = qte, total = devis[id] } end)
crocheter("PlaceBid", function(auctionID, mise)
  local id, qte, prix = annonce(auctionID)
  if id and prix and prix > 0 and mise >= prix then unites[auctionID] = { id = id, qte = qte, prix = prix } end
end)

local f = CreateFrame("Frame")
for _, e in ipairs({ "COMMODITY_PRICE_UPDATED", "COMMODITY_PURCHASE_SUCCEEDED", "COMMODITY_PURCHASE_FAILED", "COMMODITY_PURCHASED",
  "AUCTION_HOUSE_PURCHASE_COMPLETED", "AUCTION_HOUSE_CLOSED", "ITEM_SEARCH_RESULTS_UPDATED" }) do
  if not pcall(f.RegisterEvent, f, e) then manque[#manque + 1] = e end
end
pcall(controle)
f:SetScript("OnEvent", function(_, event, a1, a2)
  local ok, err = pcall(function()
    if event == "COMMODITY_PRICE_UPDATED" then
      if achete then devis[achete] = a2 end -- prix total du devis de l'achat commencé
    elseif event == "COMMODITY_PURCHASE_FAILED" then
      enCours = nil
    elseif event == "COMMODITY_PURCHASE_SUCCEEDED" or (event == "COMMODITY_PURCHASED" and enCours and a1 == enCours.id) then
      local a = enCours
      enCours = nil -- l'autre des deux événements, arrivé ensuite, ne trouve plus rien à compter
      if a then compter(a.id, event == "COMMODITY_PURCHASED" and a2 or a.qte, a.total) end
    elseif event == "AUCTION_HOUSE_PURCHASE_COMPLETED" then
      local u = unites[a1]
      unites[a1] = nil
      if u then compter(u.id, u.qte, u.prix) end
    elseif event == "AUCTION_HOUSE_CLOSED" then
      unites = {} -- l'HV fermée, les mises retenues ne seront plus confirmées
    elseif event == "ITEM_SEARCH_RESULTS_UPDATED" and type(a1) == "table" and a1.itemID then
      cles[#cles + 1] = a1
      if #cles > 20 then table.remove(cles, 1) end
    end
  end)
  if not ok then signaler(err) end
end)
