# Caisse

Application de **caisse, gestion des produits et services, et gestion de stock** pour un commerce généraliste.
Interface web moderne (Vue 3, application monopage), API JSON en PHP/PDO, base MySQL, migrations versionnées.
Aucune dépendance côté serveur (pas de Composer) : les exports Excel/PDF, l'envoi SMTP et la sauvegarde SQL sont écrits sans bibliothèque.

## Fonctions

| Domaine | Ce que fait l'application |
|---|---|
| **Caisse** | Écran tactile plein format : grille de produits par catégorie, recherche, lecture de code-barres (douchette), panier, remise, paiement **mixte** (espèces, Orange/MTN/Moov/Wave, carte, chèque), rendu de monnaie, **vente à crédit** pour un client, ticket imprimable (58 ou 80 mm), **ventes en attente**, raccourcis `F2` recherche · `F4` encaisser · `F8` mise en attente |
| **Mouvements de caisse** | Entrées et sorties d'espèces **numérotées (MC-AAAA-000001)**, classées par catégorie comptable (achat de marchandises, transport, charges, salaires, versement en banque, prélèvement…) avec n° de justificatif. État par période, caisse, caissier et catégorie, synthèse par catégorie et par jour, **état imprimable signé** et export comptable Excel/CSV/PDF |
| **Commandes et livraisons** | Commande client en **livraison** par zone (**Abidjan** par commune et quartier, **intérieur du pays** par ville, **extérieur**) avec **tarif de livraison** issu d'une grille modifiable (prix ajustable, ville hors grille possible), téléphone, créneau, livreur, ou **retrait**, suivie par étapes (reçue → préparation → prête → en livraison → livrée), **fiche de livraison** imprimable (zone, lieu, articles à contrôler, montant à encaisser, signatures du livreur et du client). Prise de commande depuis le panier de la caisse ; **ticket de commande** imprimable avant la livraison ; **stock déduit à la création et restitué à l'annulation** ; la remise **encaisse et crée la vente sans deuxième sortie de stock** |
| **Paramétrage des caisses** | Chaque caisse a son emplacement, ses **produits vendus** (tout le catalogue, ou une sélection de catégories et de produits — un produit hors assortiment n'apparaît pas à l'écran et est **refusé par le serveur**), sa **numérotation propre** (préfixe et séquence continue, ex. BX-2026-000001) et son **ticket** (nom, adresse, téléphone, en-tête, pied, largeur 58/80 mm) avec aperçu en direct |
| **Sessions de caisse** | Ouverture avec fond de caisse, entrées/sorties d'espèces motivées, **clôture avec comptage**, écart calculé (note obligatoire au-delà de la tolérance), **rapport de caisse Z** numéroté (HT/TVA/TTC, TVA par taux, encaissements, détail des mouvements, rapprochement du tiroir, signatures), imprimable |
| **Catalogue** | Produits et services, catégories, TVA incluse, prix d'achat (coût moyen), code-barres, seuil d'alerte, activation/désactivation. **Fiche produit détaillée** : description longue, marque, modèle, origine, couleur, dimensions, poids, garantie, caractéristiques libres (tableau) |
| **Photos** | **Galerie** de 12 photos par produit (glisser, parcourir, coller ; photo principale utilisée en caisse, légendes, ordre), **zoom** plein écran (molette, pincement, double-clic, déplacement), **retouche** intégrée (recadrage libre ou au format, rotation, miroir, luminosité, contraste, couleurs, amélioration automatique) et **compression automatique** des photos de téléphone |
| **Catalogue numérique** | Vitrine publique ouverte en **scannant un QR code** (sans application ni compte) : recherche, catégories, tri, photos avec zoom, fiche technique, avis (prénom et initiale seulement), produits similaires ; **sélection et commande sur WhatsApp** avec message pré-rempli, partage d'un produit. Le gérant imprime l'**affiche A4** et des **étiquettes QR** par produit, choisit ce qui est montré (prix, disponibilité sans quantité exacte, produits épuisés, avis) et retire un produit de la vitrine sans le retirer de la caisse |
| **Avis clients** | Avis reçus sur **Facebook, Google, TikTok, Instagram, WhatsApp, par SMS** ou en magasin : note, commentaire, lien vers l'avis, capture d'écran comme preuve, réponse de la boutique ; note moyenne et répartition par étoiles et par source sur la fiche produit |
| **Stock** | Niveaux, mouvements tracés (réception, vente, annulation, ajustement, perte, inventaire), **inventaire** avec régularisation des écarts, stock jamais négatif (réglable) |
| **Achats** | Fournisseurs, réceptions de marchandises (mise à jour du stock et du **coût moyen pondéré**), dettes fournisseurs et paiements partiels |
| **Clients** | Fichier clients, plafond de crédit, dettes et règlements partiels (encaissés dans la caisse ouverte si espèces) |
| **Pilotage** | Tableau de bord (chiffre d'affaires, marge, créances, top produits, répartitions, affluence par heure, performance des caissiers), alertes (ruptures, stocks bas, créances anciennes, écarts de caisse), recherche globale |
| **Journal d'activité** *(gérant)* | Traçabilité complète en lecture seule : connexions (réussies, échouées, bloquées), déconnexions, ventes et annulations, ouvertures et clôtures de caisse, entrées/sorties d'espèces, dépenses, commandes, ajustements, pertes et inventaires, réceptions, règlements, exports, sauvegardes, configuration. Chaque entrée indique l'utilisateur, la date à la seconde, l'adresse IP et les **valeurs avant / après** des champs modifiés (mots de passe jamais enregistrés). Filtres par module, utilisateur, période et recherche ; **historique** sur les fiches produit, client et fournisseur |
| **Exports** | Ventes et stock en Excel, CSV, PDF — **générés en arrière-plan**, suivis dans « Mes exports » ; sauvegarde complète de la base (`.sql.gz`) |
| **Configuration** *(super administrateur)* | Entreprise et logo, thème (6 palettes, mode sombre), durée d'utilisation (licence), règles de caisse, tickets personnalisables (logo, coordonnées, RCCM/NIF, en-tête et pied sur plusieurs lignes, aperçu, 58/80 mm), e-mail d'alertes (SMTP), sauvegarde |

**Personnaliser la page de connexion** : le décor est une devanture de boutique illustrée aux couleurs de la palette. Pour une vraie photo (commerce, magasin…), déposez-la sous le nom `login-bg.jpg` dans `frontend/public/` (ou directement dans `app/`) : elle remplace automatiquement l'illustration. Le logo de l'entreprise (Configuration) est affiché en grand, animé.

### Rôles
| Rôle | Accès |
|---|---|
| **Caissier** | Caisse (interface plein écran, sans menu latéral), commandes et livraisons, ses propres ventes et sessions, clients, consultation du catalogue et du stock |
| **Magasinier** | Catalogue, stock, inventaires, fournisseurs, réceptions, préparation des commandes |
| **Gérant (admin)** | Tout, dont annulation de vente, remises/prix libres, exports, utilisateurs et caisses |
| **Super administrateur** | Gérant + configuration, licence et sauvegarde de la base |

### Règles de gestion garanties par le serveur
- Totaux, TVA, remises et rendu sont **recalculés côté serveur** (l'écran ne fait que proposer).
- Le stock bouge **uniquement par des mouvements tracés** ; les lignes de produits sont verrouillées en base (`SELECT … FOR UPDATE`) : deux ventes simultanées de la dernière unité → une seule réussit.
- Une vente a une **clé d'idempotence** : un double clic ou un renvoi réseau ne crée jamais de doublon.
- Numérotation des tickets continue, sans trou ni doublon.
- Une vente ne s'annule que tant que sa session de caisse est ouverte (ensuite, régularisez par un ajustement de stock).
- Sécurité : sessions durcies, jeton CSRF, mots de passe hachés, requêtes préparées, droits vérifiés à chaque route, journal d'audit.

## Installation locale (développement)

Prérequis : PHP 7.4+ (`pdo_mysql`, `mbstring`), MySQL/MariaDB, Node 18+.

```bash
# 1. Base de données et configuration
mysql -u root -e "CREATE DATABASE caisse CHARACTER SET utf8mb4"
cp .env.example .env            # renseigner DB_NAME, DB_USER, DB_PASS
php bin/migrate.php             # crée le schéma et les données de base
php bin/create-admin.php super@exemple.com "Mon Nom" "motdepasse8+" --super

# 2. (facultatif) données de démonstration : catalogue, clients, 3 semaines de ventes
php bin/seed-demo.php           # comptes : gerant@demo.local, caissier@demo.local, magasin@demo.local (mot de passe demo1234)

# 3. Lancer
PHP_CLI_SERVER_WORKERS=4 php -S 127.0.0.1:8000 -t .      # http://127.0.0.1:8000/app/
```
`PHP_CLI_SERVER_WORKERS` permet aux exports de se générer pendant que l'interface continue d'interroger l'API.

### Développer l'interface
```bash
cd frontend && npm install
npm run dev        # lance Vite ET l'API PHP : http://localhost:5173
npm run build      # produit ../app/ (versionné : le serveur n'a pas besoin de Node)
```

MySQL doit être démarré dans XAMPP avant `npm run dev`. Vite lance automatiquement l'API PHP sur le port 8000 et la ferme avec lui ; un serveur PHP déjà lancé est réutilisé. Gardez ce Terminal ouvert pendant l'utilisation. Si une erreur 500 apparaît, vérifiez MySQL et `.env`, puis exécutez `php bin/migrate.php` depuis la racine du projet.

**Enregistrer une dépense** : menu **Dépenses et mouvements → Nouvelle dépense**, ou bouton **Dépense** dans la caisse. Ouvrez votre caisse si nécessaire, puis renseignez montant, catégorie, libellé et justificatif. La sortie est intégrée au rapport de caisse.

### Tests
```bash
php tests/api_test.php     # vérifications sur une base dédiée « caisse_test » (jamais la vôtre)
```
Variables : `TEST_DB_HOST`, `TEST_DB_PORT`, `TEST_DB_USER`, `TEST_DB_PASS`. Le test couvre droits, catalogue, stock, achats, ventes
(crédit, paiements mixtes, concurrence, idempotence, annulation), sessions de caisse, tableau de bord, exports, e-mail (faux serveur SMTP),
licence, sauvegarde **et restauration** dans une base vierge.

## Hébergement (mutualisé cPanel, VPS…)

Un seul dossier à publier, adresses relatives : fonctionne à la racine d'un domaine ou dans un sous-dossier (`https://exemple.com/caisse/`).

```
<dossier du site>/
├── index.php  .htaccess  .env     la racine redirige vers /app/ ; .env est créé sur le serveur
├── app/   api/                    interface compilée et API (appelée en interne)
├── connexion/  doc/  exports/     socle, images/logo téléversés, fichiers générés
└── migrations/ bin/               base de données et scripts en ligne de commande
```

1. **Prérequis** : Apache (`AllowOverride All`) ou nginx + PHP-FPM ; PHP 7.4+ avec `pdo_mysql`, `mbstring`, `ctype`, `json`, `zlib`, `openssl` ; MySQL 5.7+/MariaDB 10.3+ en `utf8mb4` ; HTTPS conseillé.
2. **Base** : créer la base et un utilisateur avec tous les privilèges (cPanel → *Bases de données MySQL*).
3. **Fichiers** : publier `app/ api/ connexion/ doc/ exports/ justificatifs/ migrations/ bin/ index.php .htaccess .env.example`.
   `justificatifs/` (pièces jointes aux dépenses) doit rester inaccessible depuis le web : son `.htaccess` le bloque sous Apache ; sous nginx, ajouter `location /justificatifs/ { deny all; }`.
   *Ne pas* publier `frontend/`, `tests/`, `node_modules/`, `.git/`, ni votre `.env` local.
   Sans FTP : « Gestionnaire de fichiers » de cPanel (envoyer le `.zip` puis *Extraire*), ou *Git™ Version Control* de cPanel (cloner le dépôt, puis *Deploy HEAD commit*), ou `git pull` en SSH.
4. **Configuration** : copier `.env.example` en `.env` **sur le serveur**, renseigner `DB_HOST`, `DB_NAME`, `DB_USER`, `DB_PASS`, `PASSWORD_HASHING=1`.
5. **Droits d'écriture** sur `exports/`, `doc/logo/` et `doc/produits/` (755, ou 775 selon l'hébergeur).
6. **Migrations et premier compte** (SSH ou *Terminal* cPanel) :
   ```bash
   php bin/migrate.php
   php bin/create-admin.php vous@exemple.com "Votre Nom" "motdepasse8+" --super
   ```
   Mot de passe oublié : `php bin/reset-password.php vous@exemple.com "nouveaumotdepasse"` (réactive le compte et lève le blocage après échecs).
   Sans accès terminal, planifier une tâche cron ponctuelle exécutant `php /chemin/vers/caisse/bin/migrate.php`, puis la supprimer.
7. **Vérifier** : ouvrir `https://votre-domaine/…/`, se connecter, puis *Configuration* : nom de l'entreprise, logo, TVA par défaut, ticket, e-mail d'alertes.
8. **Alertes e-mail (facultatif)** : tâche cron quotidienne `0 7 * * * php /chemin/vers/caisse/bin/send-alerts.php`. Sans cron, le résumé part automatiquement à la première connexion de la journée.
9. **Sécurité avant ouverture** : changer tous les mots de passe de démonstration, vérifier que `https://…/.env`, `…/migrations/` et `…/connexion/` renvoient 403/404, activer HTTPS.

La migration `005_stock_commandes.php` active la sortie anticipée pour les nouvelles commandes. Les commandes déjà en cours conservent leur fonctionnement initial : stock déduit à la remise, sans restitution indue à l’annulation.

**Mise à jour** : sur un serveur où le dossier est un clone git, en SSH depuis le dossier du site :
```bash
bash scripts/deploy.sh
```
Le script vérifie PHP, ses extensions, `.env` et l'absence de fichiers modifiés sur le serveur. Il sauvegarde ensuite la base dans `~/sauvegardes-caisse` (hors du site, les 10 dernières sont gardées), récupère la dernière version de `main` (`git pull` en avance rapide), applique les migrations et règle les droits des dossiers inscriptibles. Il s'arrête à la première erreur, avec la marche à suivre. Réglages facultatifs : `PHP_BIN` (autre version de PHP, ex. `/opt/cpanel/ea-php82/root/usr/bin/php`), `BACKUP_DIR`, `BACKUP_KEEP`, `DIR_MODE=775`, `SITE_URL` (vérifie l'API et que `.env` n'est pas lisible depuis le web). Exemple :
```bash
SITE_URL=https://exemple.com/caisse bash scripts/deploy.sh
```
Sauvegarde seule : `php bin/backup.php [dossier]`. Restauration : `gunzip -c fichier.sql.gz | mysql -u UTILISATEUR -p NOM_BASE`.

Sans git sur le serveur : sauvegarder (Configuration → Sauvegarde), remplacer les dossiers publiés (sauf `.env`, `doc/` et `exports/`), puis `php bin/migrate.php`.

## Structure
```
api/            routeur (index.php), ressources CRUD déclaratives (resources.php), logique métier (lib/)
connexion/      accès base, réglages, sécurité (sessions, CSRF), variables d'environnement
migrations/     schéma SQL puis migrations .sql/.php appliquées dans l'ordre (table de suivi)
frontend/src/   Vue 3 : views/ (écrans), components/ (composants), resources.js (écrans CRUD déclaratifs)
bin/            migrate · create-admin · reset-password · seed-demo · send-alerts · backup
scripts/        deploy.sh : mise à jour du serveur de production (sauvegarde, git, migrations)
tests/          test d'intégration HTTP complet + faux serveur SMTP
```

© Dav'Holding Group
super@gmail.com "Admin" "admin1234" --super
Super administrateur cree : super@gmail.com