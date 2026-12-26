# MacDiskReport

Un outil natif macOS (Swift / SwiftUI) inspiré de **JDiskReport** pour analyser l'utilisation du stockage de votre Mac.

## Fonctionnalités

- **Scan rapide multi-thread** : mesure la taille réelle allouée sur le disque (évite le double comptage APFS/firmlinks, ignore les boucles de liens symboliques et ne compte pas les fichiers iCloud non téléchargés).
- **Graphique circulaire interactif (Anneau ou Camembert)** :
  - **Survol** : met en valeur la tranche et synchronise la liste à droite.
  - **Clic gauche** sur un dossier : descend dans le dossier (drill-down) et recalcule le graphique pour ce niveau.
  - **Clic droit** sur n'importe quelle tranche ou ligne :
    - **Afficher dans le Finder**
    - **Ouvrir**
    - **Copier le chemin**
    - **Mettre à la corbeille…** (avec confirmation et mise à jour instantanée du graphique sans rescanner).
- **Fil d'Ariane + Historique** : boutons Précédent (`⌘[`), Suivant (`⌘]`), Dossier parent (`⌘↑`) et chemin cliquable.
- **Onglets façon JDiskReport** :
  - **Vue Disque** : camembert / anneau + liste triée des dossiers et gros fichiers.
  - **Top 50 Fichiers** : les 50 plus gros fichiers du dossier courant.
  - **Types de fichiers** : répartition par catégorie (Vidéos, Images, Audio, Archives, Applications, Documents, Code, Données) et par extension.
- **Mode clair / sombre automatique** adapté à macOS.

## Compiler et créer `MacDiskReport.app`

```bash
chmod +x scripts/build_app.sh
./scripts/build_app.sh
```

L'application autonome `MacDiskReport.app` est générée à la racine du projet. Vous pouvez la lancer directement par double-clic ou la glisser dans `/Applications`.

## Astuce : Accès complet au disque

Pour scanner l'intégralité de `Macintosh HD` sans dossiers protégés ignorés (ex. `~/Library/Mail`, `~/Library/Messages`), ajoutez `MacDiskReport.app` dans :
**Réglages Système › Confidentialité et sécurité › Accès complet au disque**.
