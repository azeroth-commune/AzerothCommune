-- Azeroth Commune, la base, lettres envoyées (Composants#48, AzerothCommune#119) : une lettre dont le jeu confirme l'envoi,
-- faite à la main ou par un add-on, est
--   * ajoutée au courrier relevé du destinataire s'il est l'un de mes personnages relevés, du même royaume
--     (chars[destinataire].mail, type « inventaires »), sans attendre qu'il ouvre sa boîte ; la relève suivante de sa boîte
--     (Base.lua) remplace le champ entier : la vérité corrige ;
--   * annoncée aux add-ons par AzerothCommune:QuandLettreEnvoyee(fn) : fn(GUID du destinataire ou nil s'il n'est pas à moi,
--     nom saisi, objets = { { id = , count = }, … }, lettre = { money = or envoyé, cod = contre-remboursement, sujet = } ;
--     cuivre, 0 sans or ni contre-remboursement ; AzerothCommune#124, pour Negoce#94).
-- Le courrier n'est complété que si « inventaires » est souscrit ; le rappel est appelé dans tous les cas (un signal, pas
-- un relevé). SendMail (et C_SecureTransfer.SendMail quand il existe) retient le destinataire et les pièces jointes au
-- moment de l'appel ; la lettre est comptée à MAIL_SEND_SUCCESS, oubliée à MAIL_FAILED.
-- Les appels du jeu sont crochetés (hooksecurefunc, jamais remplacés) : tout plantage est avalé, le jeu n'en sait rien.
-- Sonde « lettre envoyée » : le nom saisi est un texte, chaque pièce jointe a un objet et une quantité, des nombres ; un
-- appel ou un événement du jeu absent la met au rouge.
local _, ns = ...
local lib = AzerothCommune
local signaler = ns.signaler -- Achats.lua : une erreur ne disparaît pas

local APPELS = { "SendMail", "GetSendMailItem", "GetSendMailItemLink" }
local manque = {} -- { nom, … } : ce qui n'a pu être crocheté ni enregistré, rempli au chargement
local function controle()
  local m = {}
  for _, nom in ipairs(manque) do m[#m + 1] = nom end
  for _, nom in ipairs(APPELS) do if not _G[nom] then m[#m + 1] = nom end end
  return lib.Sonder("lettre envoyée", #m == 0 and "crochets posés" or ("manque : " .. table.concat(m, ", ")))
end
lib.DeclarerSonde("lettre envoyée", "les appels et événements d'envoi du courrier sont là ; une lettre envoyée a un destinataire (un texte) et des pièces jointes (objet et quantité, des nombres)",
  function(nom, objets)
    if nom == "crochets posés" then return true end
    if type(nom) ~= "string" or nom == "" or nom:find("^manque : ") or type(objets) ~= "table" then return false end
    for _, o in ipairs(objets) do
      if type(o.id) ~= "number" or type(o.count) ~= "number" or o.count <= 0 then return false end
    end
    return true
  end, controle)

ns.rappelsLettre = {}
function lib:QuandLettreEnvoyee(fn)
  table.insert(ns.rappelsLettre, fn)
  return true
end

-- Le GUID de celui de mes personnages relevés, du même royaume, que désigne le nom saisi : « Prénom », « Prénom Nom » ou
-- « Prénom-Royaume », sans égard à la casse.
-- ponytail: le prénom seul désigne le premier personnage trouvé qui le porte (deux « Prénom » de noms de famille
-- différents : saisir le nom entier) ; string.lower ignore les majuscules accentuées (« élo » ne trouve pas « Élo »).
local function destinataire(saisi)
  saisi = lib.Destinataire(saisi):lower():match("^%s*(.-)%s*$")
  local royaume = lib.Royaume()
  for guid, c in pairs(AzerothCommuneDB.chars) do
    local nom = type(c.nom) == "string" and c.nom:lower()
    if nom and guid:match("^Player%-(%d+)%-") == royaume and (saisi == nom or saisi == nom:match("^%S+")) then return guid end
  end
end

-- Le courrier et les rappels ; une erreur d'un rappel est rendue au gestionnaire du jeu, la sonde est déjà passée.
local function compter(l)
  local objets = {}
  for i, it in ipairs(l.items) do objets[i] = { id = it.id, count = it.count } end
  lib.Sonder("lettre envoyée", l.nom, objets)
  for _, o in ipairs(objets) do -- comme l'achat : une lettre mal formée n'est ni écrite ni annoncée
    if type(o.id) ~= "number" or type(o.count) ~= "number" then return end
  end
  local guid = destinataire(l.nom)
  if guid and ns.souscrit("inventaires") then
    local c = AzerothCommuneDB.chars[guid]
    c.mail = c.mail or {}
    table.insert(c.mail, { sender = lib.Personnage().nom, subject = l.sujet, money = l.money, cod = l.cod, items = l.items })
  end
  for _, fn in ipairs(ns.rappelsLettre) do
    local ok, err = pcall(fn, guid, l.nom, objets, { money = l.money or 0, cod = l.cod or 0, sujet = l.sujet })
    if not ok then signaler(err) end
  end
end

-- ponytail: une seule lettre en cours à la fois (le jeu n'en envoie qu'une : la suivante attend MAIL_SEND_SUCCESS) ; les
-- pièces jointes sont lues au crochet, après l'appel (comme DataStore_Mails) : si un build les vidait avant, les lire à
-- MAIL_SEND_INFO_UPDATE.
local enCours -- { nom, sujet, money, cod, items } : lettre partie, pas encore confirmée
local function retenir(nom, sujet)
  if type(nom) ~= "string" then -- C_SecureTransfer.SendMail : sans arguments
    if enCours then return end -- la lettre retenue par SendMail reste, avec son nom et son sujet
    nom = SendMailNameEditBox and SendMailNameEditBox:GetText()
  else
    enCours = nil -- un nouvel envoi : une lettre restée sans réponse du jeu ne sera pas comptée à sa place
  end
  if type(nom) ~= "string" or nom == "" then return end -- rien de lisible : la lettre retenue par l'autre crochet reste
  local items = {}
  for i = 1, ATTACHMENTS_MAX_SEND or 12 do
    local _, id, _, count = GetSendMailItem(i)
    local link = GetSendMailItemLink(i)
    id = id or (link and tonumber(link:match("item:(%d+)")))
    if id then items[#items + 1] = { id = id, link = link, count = count or 1 } end
  end
  enCours = { nom = nom, sujet = type(sujet) == "string" and sujet or "", items = items,
    money = GetSendMailMoney and GetSendMailMoney() or 0, cod = GetSendMailCOD and GetSendMailCOD() or 0 }
end

local function crocheter(table_, nom, libelle)
  local ok = pcall(hooksecurefunc, table_, nom, function(...)
    local ok, err = pcall(retenir, ...)
    if not ok then signaler(err) end
  end)
  if not ok then manque[#manque + 1] = libelle end
end
if SendMail then crocheter(_G, "SendMail", "crochet de SendMail") end -- absent : le contrôle le nomme déjà
if C_SecureTransfer and C_SecureTransfer.SendMail then crocheter(C_SecureTransfer, "SendMail", "crochet de C_SecureTransfer.SendMail") end

local f = CreateFrame("Frame")
for _, e in ipairs({ "MAIL_SEND_SUCCESS", "MAIL_FAILED" }) do
  if not pcall(f.RegisterEvent, f, e) then manque[#manque + 1] = e end
end
pcall(controle)
f:SetScript("OnEvent", function(_, event)
  local l = enCours
  enCours = nil -- confirmée ou échouée, elle ne compte qu'une fois
  if event ~= "MAIL_SEND_SUCCESS" or not l then return end
  local ok, err = pcall(compter, l)
  if not ok then signaler(err) end
end)
