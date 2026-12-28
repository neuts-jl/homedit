-- ============================================================
-- Français (France) - fichier de langue de homedit (lu comme des données,
-- lib/skinform/i18n.lua). Un fichier par langue (ou par pays) dans le
-- dossier langs : un nouveau fichier est une nouvelle langue.
--   units      : les unités et les usages du pays (voir plus bas) ;
--   forms      : les textes du formulaire, par l'id des contrôles (ici
--                vide : homedit.form est écrit en français) ;
--   strings    : les textes du programme, par leur id ;
--   categories : les noms des catégories d'objets (par fichier du dossier
--                objects) ; objects : les noms des objets ("fichier/id").
--                Vides : les noms des fichiers .homeditobj.
-- Pour ajouter une langue : copier ce fichier (ou en.lua) en xx.lua,
-- traduire les textes (jamais les id) et régler units.
-- ============================================================
return {
  name = "Français",
  -- Les unités et les usages du pays. Les longueurs de cette section sont
  -- dans l'unité des champs (length) : ici des cm.
  units = {
    length = "cm",            -- les champs (positions, largeurs, épaisseurs) : "cm" ou "in" (pouces)
    dims = "m",               -- les cotes du plan : "m" (3,59), "cm" (359) ou "ftin" (11'-9")
    area = "m2",              -- les surfaces : "m2" (12,35 m²) ou "ft2" (133 ft²)
    areaDecimals = 2,
    decimal = ",",            -- le séparateur décimal
    snap = 5,                 -- le pas de l'aimant (« Aimanter ») et des flèches avec l'aimant
    grid = 50,                -- le pas de la grille
    paper = "A4",             -- le papier du PDF : "A4", "A3", "Letter", "Legal"
    date = "%d/%m/%Y",        -- la date du cartouche (os.date)
    scaleBar = "m",           -- la barre d'échelle du PDF : "m" ou "ft"
    -- les échelles du PDF (la plus grande où le plan tient) : N de 1/N,
    -- ou { N, "texte" }
    scales = { 10, 20, 25, 50, 75, 100, 125, 150, 200, 250, 300, 400, 500, 750, 1000, 2000, 5000 },
    -- un nouveau plan : épaisseur des murs, des cloisons, hauteur des murs ;
    -- hauteur d'un sous-sol, d'une cave
    wall = 20, partition = 7, height = 250, basement = 250, cellar = 220,
    -- sous le toit : la hauteur à partir de laquelle la surface est habitable
    minHeight = 180,
    -- les ouvertures nouvelles : largeur, hauteur, hauteur de pose (allège)
    openings = {
      door       = { width = 83,  height = 204, elevation = 0 },
      window     = { width = 120, height = 125, elevation = 95 },
      entrance   = { width = 100, height = 215, elevation = 0 },
      garage     = { width = 240, height = 200, elevation = 0 },
      frenchdoor = { width = 180, height = 215, elevation = 0 },
      passage    = { width = 90,  height = 204, elevation = 0 },
    },
  },
  -- les textes du formulaire, par l'id de ses contrôles (homedit.form est en français)
  forms = {
  },
  -- les textes du programme, par leur id ({1}, {2}... : les valeurs)
  strings = {
    -- outils (la barre d'état)
    ["tool.select"] = "Sélection : cliquer un élément, le glisser pour le déplacer ; glisser le fond : déplacer la vue",
    ["tool.wall"] = "Mur : appuyer au début, glisser, relâcher à la fin (aimanté aux bouts des murs, droit si presque droit)",
    ["tool.partition"] = "Cloison : un mur fin ; appuyer au début, glisser, relâcher à la fin (épaisseur à côté de l'outil)",
    ["tool.door"] = "Porte : cliquer sur un mur (on peut ensuite la faire glisser)",
    ["tool.window"] = "Fenêtre : cliquer sur un mur",
    ["tool.entrance"] = "Porte d'entrée : cliquer sur un mur",
    ["tool.garage"] = "Porte de garage : cliquer sur un mur",
    ["tool.frenchdoor"] = "Porte-fenêtre : cliquer sur un mur",
    ["tool.passage"] = "Ouverture (passage sans porte) : cliquer sur un mur",
    ["tool.faitiere"] = "Sommet : cliquer là où doit être la pointe du toit  —  clic droit : Sélection",
    ["tool.velux"] = "Fenêtre de toit : cliquer pour la poser  —  R : pivoter, clic droit : Sélection",
    ["tool.room"] = "Nom de pièce : cliquer dans une pièce sans nom pour la nommer ; ailleurs : ajoute une étiquette",
    ["tool.measure"] = "Mesure : glisser d'un point à l'autre, ou cliquer les deux (Maj : sans accrocher)  —  Échap : effacer, clic droit : Sélection",
    ["tool.bgscale"] = "Échelle de l'image : glisser sur une longueur connue (un mur, une cote), d'un bout à l'autre  —  clic droit : Sélection",
    ["tool.bgmove"] = "Déplacer l'image de fond : la glisser, ou les flèches  —  clic droit : Sélection",
    ["tool.bglevel"] = "Redresser l'image : glisser le long d'un mur, qui deviendra horizontal ou vertical  —  clic droit : Sélection",
    ["bg.leveled"] = "Image redressée (rotation : {1}°)",
    ["bg.noRotate"] = "Impossible de tourner l'image : {1}",
    ["bg.title"] = "Image de fond",
    ["bg.missing"] = "Image introuvable : {1}",
    ["bg.scaleTitle"] = "Échelle de l'image",
    ["bg.scaleAsk"] = "Vraie longueur de ce trait (par exemple {1}) :",
    ["bg.badLength"] = "Longueur non valable : l'échelle ne change pas",
    ["bg.scaled"] = "Échelle réglée : ce trait mesure {1}",
    ["bg.added"] = "Glissez maintenant sur une longueur connue de l'image, pour la mettre à l'échelle",
    ["status.measure"] = "Mesure : {1}",
    ["status.measure2"] = "Mesure : {1}  (horizontale {2}, verticale {3})",
    ["tool.object"] = "Objet : cliquer pour le poser (plaqué au mur le plus proche ; Maj : librement)  —  R : pivoter, clic droit : Sélection",
    -- types d'ouvertures
    ["type.door"] = "Porte",
    ["type.window"] = "Fenêtre",
    ["type.entrance"] = "Porte d'entrée",
    ["type.garage"] = "Porte de garage",
    ["type.frenchdoor"] = "Porte-fenêtre",
    ["type.passage"] = "Ouverture",
    -- boutons
    ["btn.cancel"] = "Annuler",
    ["btn.delete"] = "Supprimer",
    ["btn.discard"] = "Abandonner",
    ["btn.open"] = "Ouvrir",
    ["btn.close"] = "Fermer",
    ["btn.save"] = "Enregistrer",
    ["btn.dontSave"] = "Ne pas enregistrer",
    -- édition
    ["edit.noUndo"] = "Rien à annuler",
    ["edit.noRedo"] = "Rien à rétablir",
    ["edit.noSelection"] = "Rien n'est sélectionné",
    ["edit.copied"] = "Copié",
    ["edit.cut"] = "Coupé",
    ["edit.clipEmpty"] = "Rien à coller (copiez ou coupez d'abord un élément)",
    ["edit.clickWall"] = "Cliquez sur un mur pour placer : {1}",
    ["edit.joinAsk"] = "Cliquez le mur à joindre (Maj : en coin ; Échap : annuler)",
    ["edit.joinCancel"] = "Joindre les murs : annulé",
    ["edit.joinParallel"] = "Ces murs sont parallèles : ils ne peuvent pas se joindre",
    ["edit.joinShort"] = "Impossible : il ne resterait rien du mur",
    ["edit.locked"] = "Construction verrouillée",
    ["roof.apexTop"] = "Les sommets se posent sur le dernier étage : {1}",
    ["edit.lockOn"] = "Construction verrouillée : murs et ouvertures figés",
    ["edit.lockOff"] = "Construction déverrouillée",
    -- pièces et étiquettes
    ["room.noName"] = "(sans nom)",
    ["room.nameTitle"] = "Nom de la pièce",
    ["room.nameAsk"] = "Nom de la pièce ({1}) :",
    ["room.labelTitle"] = "Étiquette",
    ["room.labelAsk"] = "Texte de l'étiquette (Entrée, Placard...) :",
    ["room.renameTitle"] = "Renommer la pièce",
    ["room.renameAsk"] = "Nom de la pièce :",
    ["room.label"] = "Étiquette",
    ["room.labelOut"] = "Un texte libre, hors des pièces. Glissez-le dans une pièce sans nom pour la nommer.",
    ["room.labelIn"] = "Un texte libre dans « {1} ». Pour en faire une pièce à part, ajoutez un mur pour la séparer.",
    ["room.computed"] = "Surface calculée d'après les murs (faces intérieures). Glisser le nom pour le déplacer.",
    ["room.hab"] = "{1} habitable",
    ["room.nonHab"] = "Non habitable",
    ["room.floor"] = "Surface au sol : {1}",
    ["room.low"] = "Dont H < {1} : {2}",
    -- menus du clic droit
    ["menu.nameRoom"] = "Nommer cette pièce...",
    ["menu.addLabel"] = "Ajouter une étiquette...",
    ["menu.flipH"] = "Gauche / droite",
    ["menu.flipV"] = "Sens d'ouverture",
    ["menu.rotate"] = "Pivoter de 90°",
    ["menu.delete"] = "Supprimer",
    ["menu.cut"] = "Couper",
    ["menu.copy"] = "Copier",
    ["menu.paste"] = "Coller",
    ["menu.duplicate"] = "Dupliquer",
    ["menu.changeTo"] = "Changer en {1}",
    -- niveaux
    ["level.ground"] = "Rez-de-chaussée",
    ["level.up1"] = "1er étage",
    ["level.upN"] = "{1}e étage",                 -- {1} : le numéro de l'étage (2, 3...)
    ["level.basement"] = "Sous-sol",
    ["level.cellar"] = "Cave",
    ["level.added"] = "Niveau ajouté : {1}",
    ["level.newTitle"] = "Nouveau niveau : {1}",
    ["level.copyAsk"] = "Reprendre les murs du niveau « {1} » ?\n(on peut ensuite les modifier)",
    ["level.copyWalls"] = "Reprendre les murs",
    ["level.empty"] = "Niveau vide",
    ["level.renameTitle"] = "Renommer le niveau",
    ["level.renameAsk"] = "Nom du niveau :",
    ["level.keepOne"] = "Le plan garde au moins un niveau",
    ["level.deleteTitle"] = "Supprimer le niveau",
    ["level.deleteAsk"] = "Supprimer le niveau « {1} » et tout ce qu'il contient ?\n(Ctrl+Z pour annuler)",
    ["level.hint"] = "{1} : sol à {2}, murs de {3}  —  clic droit : renommer, supprimer",
    ["level.add"] = "+ Niveau",
    ["level.addHint"] = "Ajouter un étage, un sous-sol ou une cave (PgUp / PgDn : changer de niveau)",
    -- barre d'état
    ["status.coords"] = "x {1}   y {2} {3}",
    ["status.place"] = "{1} ({2})  —  {3}",
    ["status.furniture"] = "{1} : {2}  —  R : pivoter, clic droit : menu",
    ["status.wall"] = "Mur porteur : {1}, épaisseur {2}  —  clic droit : menu",
    ["status.partition"] = "Cloison : {1}, épaisseur {2}  —  clic droit : menu",
    ["status.opening"] = "{1} : {2}, {3} vantail(aux), pose à {4}{5}  —  clic droit : menu",
    ["status.sidelight"] = ", tierce {1}",
    ["status.room"] = "{1}{2}  —  clic droit : menu",
    ["status.unnamed"] = "Pièce sans nom : {1}  —  cliquer sur « ? » ou clic droit pour la nommer",
    ["status.unsaved"] = "(non enregistré)",
    -- objets
    ["obj.title"] = "Objets",
    ["obj.reload"] = "Relire le dossier objects (fichiers *{1})",
    ["obj.loaded"] = "{1} catégories d'objets",
    ["obj.error"] = " — erreur : {1}",
    ["obj.notTable"] = "pas une table d'objets",
    ["obj.default"] = "Objet {1}",
    ["obj.invalid"] = "{1} élément(s) non valable(s) ignoré(s)",
    ["obj.search"] = "Rechercher un objet…",
    ["obj.searchHint"] = "Filtrer les objets par leur nom (ou celui de leur catégorie)",
    ["obj.clear"] = "Effacer le filtre",
    ["obj.notFound"] = "Aucun objet trouvé",
    ["obj.empty1"] = "Aucun objet :",
    ["obj.empty2"] = "dossier objects,",
    ["obj.empty3"] = "fichiers *{1}",
    ["obj.unknown"] = "Objet inconnu : {1}",
    -- propriétés
    ["wall.title"] = "Mur porteur n° {1}",
    ["wall.titlePartition"] = "Cloison n° {1}",
    ["wall.length"] = "Longueur : {1}   ·   angle {2}°",
    ["opening.top"] = "Haut de l'ouverture à {1} du sol",
    -- résumé du plan
    ["info.walls"] = "{1} murs",
    ["info.count"] = "{1} × {2}",
    ["info.nonHab"] = "  (non habitable)",
    ["info.rooms"] = "{1} pièces — surface au sol {2}",
    ["info.habitable"] = "Surface habitable : {1}",
    ["info.house"] = "Maison ({1} niveaux) — habitable : {2}, au sol {3}",
    -- fichiers
    ["file.newPlan"] = "Nouveau plan",
    ["file.defaultName"] = "maison",
    ["recent.none"] = "Aucun plan récent",
    ["recent.clear"] = "Vider la liste",
    ["recent.missing"] = "Fichier introuvable. Le retirer de la liste ?",
    ["recent.remove"] = "Retirer",
    ["file.modifiedTitle"] = "Plan modifié",
    ["file.modifiedAsk"] = "Le plan a des modifications non enregistrées.\nLes abandonner ?",
    ["file.openTitle"] = "Ouvrir",
    ["file.cantRead"] = "Impossible de lire le plan :\n{1}",
    ["file.imported"] = "Importé de Sweet Home 3D : {1} murs, {2} ouvertures, {3} noms de pièces",
    ["file.saveTitle"] = "Enregistrer",
    ["file.cantWrite"] = "Impossible d'écrire le fichier :\n{1}",
    ["file.saved"] = "Enregistré : {1}",
    ["file.quitTitle"] = "Quitter",
    ["file.quitAsk"] = "Enregistrer les modifications du plan ?",
    -- à propos
    ["about.title"] = "À propos de homedit",
    ["about.text"] = "homedit — éditeur de plans de maison\nVersion {1}\n\nPlan en 2D, visite en 3D, export PDF à l'échelle.\n" ..
                     "Surfaces calculées, niveaux, toit, mobilier, image de fond, import Sweet Home 3D.\n\n" ..
                     "Écrit en Lua, sources disponibles :\ngithub.com/neuts-jl/homedit\n\nNEUTS JL © 2008 - 2027",
    -- PDF
    ["view3d.noPage"] = "La page 3D est absente :\n{1}",
    ["pdf.defaultName"] = "plan",
    ["pdf.plan"] = "Plan",
    ["pdf.subtitle"] = "Plan de maison — {1}",
    ["pdf.cadastre"] = "Cadastre : {1}",
    ["pdf.scale"] = "Échelle {1}",
    ["pdf.paper"] = "{1} paysage — {2}",
    ["pdf.habitable"] = "Surface habitable : {1}",
    ["pdf.total"] = "Surface au sol : {1}  ({2} pièces)",
    ["pdf.heights"] = "Hauteur des murs : {1} — sol à {2}",
    ["pdf.house"] = "Habitable : {1} — sol : {2}",
    ["pdf.houseRooms"] = "Maison : {1} niveaux, {2} pièces",
    ["pdf.level"] = "{1} : {2}, {3}  ({4} pièces)",
    ["pdf.cantDraw"] = "Impossible de dessiner le plan :\n{1}",
    ["pdf.exportTitle"] = "Exporter en PDF",
    ["pdf.saved"] = "Le PDF est enregistré (échelle {1}) :\n{2}\n\nL'ouvrir ?",
    ["pdf.printing"] = "Impression par le lecteur PDF (échelle {1})",
  },
  -- les noms des catégories et des objets (vides : ceux des fichiers .homeditobj)
  categories = {
  },
  objects = {
  },
}
