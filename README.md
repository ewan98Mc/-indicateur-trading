# OB ★ : Order Blocks notés de 1 à 5 étoiles

Indicateur TradingView (Pine Script v6) **simple** : il repère les **order blocks** en
**3m, 5m, 15m, 4H, Daily et Weekly**, leur donne une note de **1 à 5 étoiles**,
et affiche les niveaux **PDH / PDL** et **PWH / PWL**.

## Les étoiles

Un OB gagne **une étoile par confluence** :

| ★ | Confluence | Signification |
|---|------------|---------------|
| 1 | **Déplacement** | L'impulsion qui part de l'OB est forte : son corps fait au moins 1,5 fois l'ATR |
| 2 | **BOS** | L'impulsion casse le dernier sommet (OB acheteur) ou le dernier creux (OB vendeur) |
| 3 | **Sweep liquidité** | La bougie de l'OB prend le plus bas ou le plus haut des 20 dernières bougies |
| 4 | **Discount / Premium** | L'OB acheteur est sous le 50 % du range, l'OB vendeur au-dessus |
| 5 | **Tendance** | L'OB est dans le sens de l'EMA 200 de son unité de temps |

**5 ★** = toutes les confluences, affiché en doré. **0 à 2 ★** = OB **non validé**.

## Les réglages

**① Unités de temps des OB** : une case pour chaque unité de temps (3m, 5m, 15m, 4H, Daily, Weekly).

**② OB à afficher**
- OB acheteurs ▲ / OB vendeurs ▼.
- Une case par note : 5 ★, 4 ★ et 3 ★ cochées par défaut ; 2 ★, 1 ★ et 0 ★ (non validés) décochées.
- Nombre maximum d'OB par unité de temps et par sens (2 par défaut).
- **Seulement les OB proches du prix** : les OB trop loin sont masqués. La distance se règle en ATR journalier (3 par défaut).

**③ OB cassés**
- **Un OB est cassé quand** : une bougie clôture au travers (par défaut), une mèche traverse tout l'OB, ou le prix dépasse 50 % de l'OB.
- **Garder les OB cassés à l'écran** : décoché par défaut, un OB cassé disparaît tout seul. Coché, il reste en gris pointillé.

**④ Style**
- **Style des OB** :
  - **Un seul trait** (par défaut) : le graphique le plus propre.
  - **Deux traits** : le haut et le bas de l'OB.
  - **Rectangle rempli**.
- **Position du trait unique** : **Bord d'entrée** (le haut d'un OB acheteur, le bas d'un OB vendeur, là où le prix le touche en premier) ou **Milieu de l'OB**.
- **Tous les OB d'une seule couleur** : par exemple en noir.
- Épaisseur des traits, transparence des rectangles, longueur des traits (courts près du prix ou depuis la bougie de l'OB), étiquettes, taille du texte, tableau.

**⑤ Liquidité** : PDH / PDL (plus haut et plus bas de la veille) et PWH / PWL (plus haut et plus bas de la semaine dernière).

**⑥ Couleurs**, **⑦ Détection (avancé)** et **⑧ Alertes**.

## Sur le graphique

- **Étiquette** : par exemple `▲ 4H ★★★★★` (OB acheteur 4H, 5 étoiles). Passe la souris dessus pour voir la zone de prix et les confluences ✔ / ✘.
- **Trait plein** : OB jamais touché.
- **Tirets** : OB déjà touché.
- **Tableau** : le meilleur OB acheteur et vendeur pas encore touché, pour chaque unité de temps.
- **Unités de temps plus petites que ton graphique** : elles affichent `off`. Pour tout voir, mets ton graphique en 3m ou en 1m.

## Installation

1. Dans TradingView, ouvre le **Pine Editor**.
2. Efface tout le code et colle le contenu de [`OB_POI_Stars.pine`](OB_POI_Stars.pine).
3. Clique sur **Sauvegarder**, puis sur **Ajouter au graphique**.

## Alertes

- `OB acheteur 5★ touché` et `OB vendeur 5★ touché`.
- `OB touché (étoiles min)` : à partir de 4 ★ par défaut. Tu peux changer ce minimum dans les réglages.
- **N'importe quel appel de fonction alert()** : message détaillé avec le ticker, les étoiles, l'unité de temps et la zone de prix.

> ⚠️ Les étoiles mesurent la **confluence**, elles ne garantissent pas un rebond. Garde toujours ta propre analyse et ta gestion du risque.

---

# Footprint : Bid x Ask par niveau de prix

Fichier : `Footprint.pine` (Pine Script v6). Marche sur **TradingView** (tous abonnements) et sur
**Goldwick** (goldwick.app) : ouvrir le graphique, `Alt + E` pour l'éditeur de script, coller le code,
`Ctrl + Entrée`.

Sur un symbole sans volume (l'or XAUUSD et le forex de Goldwick, prix Deriv), l'indicateur compte
l'**activité** : chaque bougie intrabar vaut 1 (réglage « Si le symbole n'a pas de volume »).
Pour du vrai volume dans Goldwick, utilise **BINANCE:PAXGUSDT** (Goldwick a aussi son propre footprint
et son carnet d'ordres pour les paires Binance).

Pour chaque bougie, l'indicateur découpe le prix en **lignes** et affiche à chaque ligne :

| Élément | Signification |
|---------|---------------|
| Chiffre de **gauche** | Volume **vendeur** (bid) |
| Chiffre de **droite** | Volume **acheteur** (ask) |
| **Cadre jaune** | **POC** : le niveau où il s'est échangé le plus de volume dans la bougie |
| Chiffre **vert** | **Déséquilibre acheteur** : l'ask est au moins 300 % du bid de la ligne du dessous |
| Chiffre **violet** | **Déséquilibre vendeur** : le bid est au moins 300 % de l'ask de la ligne du dessus |
| **Δ / V** sous la bougie | Delta (acheteurs − vendeurs) et volume total |

Les volumes sont **reconstruits** à partir des bougies 1 minute (réglable) : chaque petite bougie
répartit son volume sur les lignes qu'elle traverse, la part acheteuse dépendant de l'endroit où elle
clôture dans sa mèche. C'est une **estimation**, pas le vrai carnet d'ordres. Sur l'or en CFD
(XAUUSD) le volume est un volume de ticks ; pour du vrai volume, utilise le future **GC1!** (COMEX).

## Réglages

- **① Données** : unité de temps des données (1 minute par défaut, doit être plus petite que le graphique) ; nombre de bougies affichées (25 ; TradingView limite le nombre de textes, donc environ 30 bougies au maximum).
- **② Lignes de prix** : taille **Auto** (environ 12 lignes par bougie, arrondie à 1, 2 ou 5) ou **Manuelle** (par exemple 1.0 = une ligne par dollar sur l'or).
- **③ Déséquilibres et POC** : seuil du déséquilibre (300 %), volume minimum, cadre POC, delta sous la bougie.
- **④ Style** : bougie fine dessinée à gauche, taille du texte, couleurs.

## Pour avoir le même rendu que sur une plateforme footprint

1. Masque les bougies du graphique (Paramètres du graphique → Symbole → décocher Corps, Bordures et Mèches).
2. Zoome fort pour écarter les bougies, sinon les chiffres se chevauchent.
3. Utilise de préférence le M5 ou le M15 avec des données 1 minute.

---

# Carnet d'ordres (MT5)

Fichier : `MT5/CarnetOrdres.mq5` (indicateur MetaTrader 5).

TradingView ne donne pas accès au carnet d'ordres en Pine Script : il faut passer par MT5.
L'indicateur affiche sur le graphique la profondeur de marché fournie par le broker :

- en haut, les **vendeurs** (violet), en bas les **acheteurs** (vert), le meilleur prix au milieu ;
- une **barre** par niveau, proportionnelle au volume en attente ;
- un **cadre jaune** autour du plus gros niveau (le « mur ») ;
- la **pression acheteurs / vendeurs** en % en bas, et le spread en titre.

Installation : copier le fichier dans `MQL5/Indicators/`, le compiler dans MetaEditor, puis le glisser
sur le graphique. Si le broker ne fournit pas la profondeur pour le symbole, l'indicateur affiche
« Carnet indisponible ». Sur un CFD (XAUUSD chez un broker CFD), le carnet est celui du broker,
pas celui d'un vrai marché : il est souvent limité à quelques niveaux.

---

# Heatmap liquidité (navigateur)

Fichier : `web/heatmap-liquidite.html`. Une page à ouvrir dans un navigateur (double-clic sur le Mac),
branchée **en direct** sur le carnet d'ordres de **Binance** (gratuit, sans compte) :

- **Heatmap** : la liquidité en attente à chaque prix au fil du temps (bleu = peu, jaune/blanc = gros ordres) ;
- **Bulles** : les trades agressifs, vert = achat, rouge = vente, taille selon le volume ;
- **Lignes** vert / rouge : meilleur bid / meilleur ask ;
- **À droite** : le carnet actuel et le plus gros « mur » ; **en bas** : volume agressif par seconde.

Marchés : **PAXG/USDT** (suit le prix de l'or, 1 PAXG = 1 once), BTC, ETH, SOL.
Réglages : précision des lignes, contraste, zoom (molette ou + / −), glisser pour se déplacer,
« Suivre le prix » pour recentrer, Pause.

Le bouton **Goldwick** ouvre le même marché dans Goldwick (goldwick.app).

Elle ne marche pas comme artifact claude.ai (les connexions externes y sont bloquées) : il faut ouvrir le fichier.
Le carnet de PAXG est celui de Binance, pas celui du marché de l'or (COMEX) : il est plus fin.

---

# Footprint orderflow (appli web)

Fichier : `web/footprint.html`, page d'accueil `index.html` (Footprint, Heatmap, Goldwick).

Un vrai footprint construit **trade par trade** à partir des données publiques de Binance : chaque trade
indique si l'acheteur ou le vendeur était agressif, donc les chiffres **bid x ask sont exacts** (pas une estimation).

- Cellules bid x ask à chaque prix, colorées selon le volume et le sens ; **POC** encadré en jaune ;
  **zone de valeur 70 %** (trait bleu) ; **déséquilibres en diagonale** (vert / rouge, 200 à 400 %) ;
  **3 déséquilibres empilés ou plus** = zone prolongée vers la droite.
- Bandeau du bas : **delta**, **volume** et **delta cumulé** par bougie.
- Historique : les 60 dernières bougies sont reconstruites à partir des trades passés, puis tout se met à jour en direct.
- Réglages (bouton Réglages / ⚙) : taille des lignes, affichage Bid x Ask / Delta / Volume, unité $ ou quantité,
  seuil de déséquilibre, largeur des bougies et hauteur des lignes. Les choix sont gardés.
- Navigation : glisser pour se déplacer, molette = largeur des bougies (Maj + molette = hauteur),
  pincer sur iPhone ; « Suivre » recentre sur le prix.

Marchés : PAXG/USDT (or), BTC, ETH, SOL ; unités de temps 1m, 5m, 15m, 1h.

---

# Carnet & heatmap (appli façon Bookmap)

Fichier : `web/heatmap-liquidite.html` (lien « Heatmap liquidité » de la page d'accueil).

- **Heatmap** des ordres en attente dans le temps + **bulles** des trades agressifs.
- **Carnet d'ordres en direct** à droite : sur ordinateur, 5 colonnes **Achats exécutés | Bid | Prix | Ask | Ventes exécutées** ;
  sur téléphone, **Bid | Prix | Ask**. Plus gros mur encadré, part des acheteurs dans le carnet.
- **Bougies** 15 s, 30 s ou 1 min par-dessus la heatmap, avec **achats / ventes de chaque bougie** et leur delta en bas.
- Zoom prix (molette, ↕) et zoom temps (Maj + molette, ↔), pincer sur iPhone, Réglages (⚙).

# Achats / Ventes (indicateur Goldwick / TradingView)

Fichier : `Achats_Ventes.pine`. Panneau sous le graphique : achats (vert, vers le haut) et ventes (rouge, vers le bas)
de chaque bougie en direct, delta cumulé en option, triangles quand un camp domine (70 % et 1,5 × le volume moyen),
alertes, coloration des bougies en option. Estimation à partir de petites bougies (5S ou 10S sur la crypto Binance).

Page pour copier les scripts : artifact « Script footprint à copier ».

---

# Carnet d'ordres en direct (appli)

Fichier : `web/carnet.html` (premier lien de la page d'accueil). Le carnet d'ordres **réel** de Binance,
mis à jour toutes les 100 ms : **Vendu ici | Acheteurs (bid) | Prix | Vendeurs (ask) | Acheté ici**
(3 colonnes sur téléphone), lignes qui clignotent quand un ordre est ajouté ou retiré, plus gros mur encadré,
ligne du spread, pression acheteurs / vendeurs, et **défilé des trades** (gros trades surlignés).
Regroupement des prix (fins à ×25), « Suivre » pour rester centré, « Zéro » pour remettre les volumes exécutés à zéro.

## Bot copy-trading pump.fun (simulation)

Dossier [`bot-pumpfun/`](bot-pumpfun/) : suit les meilleurs traders pump.fun avec 1 SOL fictif, tableau de bord sur http://localhost:8787. Mode d'emploi dans `bot-pumpfun/README.md`.
