# Prototype mobile Godot : quartier urbain (étapes 0 à 3)

Godot 4.7.2 stable · rendu Mobile (Vulkan) · physique Jolt · assets CC0 (Kenney, Poly Haven).

## Lancer
1. Ouvre ce dossier dans Godot 4.7+ (Importer > project.godot).
2. F5. Clavier : ZQSD/WASD bouger, Maj courir, Espace sauter/frein à main, E monter/sortir.
   Manette supportée. Sur téléphone, joystick à gauche, boutons à droite, glisser à droite pour la caméra.
3. Android : chaque push sur `main` génère un APK de test, à télécharger dans la release **apk-latest** (onglet Releases). Pour le faire à la main : Projet > Exporter > Android.

## Contenu
- `scripts/city.gd` : quartier généré (~300 m, 36 pâtés), routes en MultiMesh, LOD des bâtiments, collisions en boîtes.
- `scripts/player.gd` : personnage 3e personne animé (idle/marche/course/saut).
- `scripts/car.gd` : berline VehicleBody3D (propulsion, direction réduite à haute vitesse, frein à main).
- `scripts/camera_rig.gd`, `scripts/touch_controls.gd` : caméra orbitale, contrôles tactiles multi-doigts.
- `scripts/pedestrian.gd` : 24 piétons qui font le tour des trottoirs (à remplacer par NavigationAgent3D).
- `scripts/game.gd` : environnement (ciel HDRI, AgX, brouillard), entrée/sortie de voiture, mission chrono, 3 paliers de qualité.
- `tests/sim_test.gd` : test physique headless (`godot --headless --fixed-fps 60 -s res://tests/sim_test.gd`).

## Limites connues
- Pas encore de lightmaps (étape 4), ni de trafic IA, ni de son.
- Testé uniquement en GPU logiciel : performances réelles à mesurer sur téléphone.
