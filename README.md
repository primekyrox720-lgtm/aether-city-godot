# Neon Bay : action-aventure mobile (Godot 4.7)

Ville côtière originale, ambiance Floride années 80 : plage, palmiers, façades pastel, néons et coucher de soleil, avec action à la troisième personne. Tous les noms, lieux et personnages sont originaux.

Godot 4.7.2 stable · rendu Mobile (Vulkan) · physique Jolt · assets CC0 (Quaternius, Kenney, Poly Haven).
Cible : téléphones d'entrée de gamme (ex. Moto G7 Power, Adreno 506) à 30 FPS en qualité Basse/Moyenne.

## Lancer
1. Ouvre ce dossier dans Godot 4.7+ (Importer > project.godot), puis F5.
2. Clavier : ZQSD/WASD bouger, Maj courir, Espace sauter/frein à main, E monter/sortir, clic gauche ou F tirer/frapper, Tab changer d'arme.
3. Téléphone : joystick à gauche, boutons Tirer / Arme / Monter / Sauter / Courir à droite, glisser à droite pour la caméra. Bouton Qualité en haut à droite.
4. Android : chaque push sur `main` génère un APK de test dans la release **apk-latest**.

## Gameplay
- Mission 1 : monter dans la voiture et rejoindre la plage avant la fin du chrono.
- Mission 2 : un gang occupe la plage ; les éliminer rapporte $500.
- Armes : poings, pistolet (visée automatique), munitions, soins et billets à ramasser.
- Piétons qui paniquent et fuient, retour à l'hôpital avec perte d'argent si tu es éliminé.

## Contenu
- `scripts/city.gd` : ville générée (Ocean Drive, plage, océan animé, palmiers, néons, bateaux), MultiMesh, LOD, collisions simplifiées.
- `scripts/ocean.gdshader` : océan mobile à vagues et reflets procéduraux.
- `scripts/people.gd` : personnages réalistes low-poly (Quaternius Ultimate Modular, CC0) fusionnés en une seule surface chacun, animations partagées (marche, course, tir, coups, mort), pistolet tenu dans la main.
- `scripts/player.gd`, `scripts/gang.gd`, `scripts/pedestrian.gd` : joueur, IA de gang, piétons.
- `scripts/fx.gd` : traînées de balles et étincelles peu coûteuses.
- `scripts/game.gd` : ambiance, missions, HUD, 3 paliers de qualité.
- `tests/combat_test.gd` : test headless du combat ; `tests/screens.gd` : captures.

## Limites connues
- Pas encore de son, de trafic IA ni de police.
- Testé uniquement en GPU logiciel : la fluidité réelle reste à mesurer sur téléphone.
