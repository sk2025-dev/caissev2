#!/usr/bin/env bash
# Mise à jour de la caisse sur le serveur de production, à lancer en SSH :
#
#   bash scripts/deploy.sh
#
# Étapes : vérifications -> sauvegarde de la base -> récupération de la dernière version (git) -> migrations -> dossiers inscriptibles.
# Le serveur n'a besoin ni de Node ni de Composer : l'interface compilée (app/) est versionnée.
#
# Réglages facultatifs (variables d'environnement) :
#   PHP_BIN=/opt/cpanel/ea-php82/root/usr/bin/php   PHP à utiliser si « php » est absent ou trop ancien
#   BRANCH=main                                      branche déployée
#   BACKUP_DIR=~/sauvegardes-caisse                  dossier des sauvegardes (hors du site web)
#   BACKUP_KEEP=10                                   nombre de sauvegardes conservées
#   SKIP_BACKUP=1                                    ne pas sauvegarder la base (déconseillé)
#   DIR_MODE=755                                     droits des dossiers inscriptibles (775 selon l'hébergeur)
#   SITE_URL=https://exemple.com/caisse              vérifie le site après la mise à jour
#
# Tout le script est dans main() : bash le lit en entier avant de l'exécuter, même si git pull le modifie.

set -euo pipefail

main() {
  local php="${PHP_BIN:-php}"
  local branche="${BRANCH:-main}"
  local dossier_sauvegardes="${BACKUP_DIR:-$HOME/sauvegardes-caisse}"
  local garder="${BACKUP_KEEP:-10}"
  local droits="${DIR_MODE:-755}"

  cd "$(dirname "${BASH_SOURCE[0]}")/.."
  echo "Dossier : $(pwd)"

  # ---------------------------------------------------------------- Vérifications
  etape "Vérifications"
  [ -d .git ] || echec "ce dossier n'est pas un clone git. Clonez le dépôt sur le serveur (ou cPanel → Git Version Control), puis copiez-y .env, doc/ et exports/."
  [ -f .env ] || echec ".env absent : cp .env.example .env, puis renseignez DB_HOST, DB_NAME, DB_USER, DB_PASS."
  command -v "$php" >/dev/null 2>&1 || echec "PHP introuvable ($php). Indiquez-le : PHP_BIN=/opt/cpanel/ea-php82/root/usr/bin/php bash scripts/deploy.sh"
  "$php" -r 'exit(version_compare(PHP_VERSION, "7.4", ">=") ? 0 : 1);' \
    || echec "PHP 7.4 minimum requis (trouvé : $("$php" -r 'echo PHP_VERSION;')). Choisissez une autre version avec PHP_BIN."
  local modules ext
  modules="$("$php" -m)"
  for ext in pdo_mysql mbstring zlib json ctype openssl; do
    grep -qix "$ext" <<<"$modules" || echec "extension PHP manquante : $ext"
  done
  echo "PHP $("$php" -r 'echo PHP_VERSION;') : extensions requises présentes."

  local branche_courante
  branche_courante="$(git rev-parse --abbrev-ref HEAD)"
  [ "$branche_courante" = "$branche" ] || echec "le serveur est sur la branche « $branche_courante », pas « $branche ». Corrigez avec : git checkout $branche (ou BRANCH=$branche_courante)."
  if [ -n "$(git status --porcelain --untracked-files=no)" ]; then
    git status --short --untracked-files=no
    echec "des fichiers suivis ont été modifiés directement sur le serveur (liste ci-dessus). Reportez ces modifications dans le dépôt, puis annulez-les ici : git checkout -- <fichier>."
  fi

  local avant
  avant="$(git rev-parse --short HEAD)"
  git fetch --quiet origin "$branche" || echec "impossible de joindre le dépôt distant (accès réseau ou clé SSH/jeton GitHub)."
  local nouveaux
  nouveaux="$(git rev-list --count "HEAD..origin/$branche")"
  if [ "$nouveaux" = "0" ]; then
    echo "Code déjà à jour ($avant) : seules les migrations en attente seront appliquées."
  else
    echo "$nouveaux nouvelle(s) modification(s) à déployer :"
    git log --oneline --no-decorate "HEAD..origin/$branche" | sed 's/^/  /'
  fi

  # ---------------------------------------------------------------- Sauvegarde
  local sauvegarde=""
  if [ "${SKIP_BACKUP:-0}" = "1" ]; then
    etape "Sauvegarde de la base : ignorée (SKIP_BACKUP=1)"
  else
    etape "Sauvegarde de la base"
    sauvegarde="$("$php" bin/backup.php "$dossier_sauvegardes")" \
      || echec "sauvegarde impossible : vérifiez que MySQL est joignable et les identifiants de .env. Rien n'a été modifié."
    echo "Sauvegarde : $sauvegarde ($(du -h "$sauvegarde" | cut -f1))"
    # Seules les $garder sauvegardes les plus récentes sont conservées
    local ancienne
    ls -1t "$dossier_sauvegardes"/caisse-*.sql.gz 2>/dev/null | tail -n +"$((garder + 1))" | while IFS= read -r ancienne; do
      rm -f -- "$ancienne" && echo "Ancienne sauvegarde supprimée : $(basename "$ancienne")"
    done || true
  fi

  # ---------------------------------------------------------------- Code
  if [ "$nouveaux" != "0" ]; then
    etape "Mise à jour du code ($branche)"
    git merge --ff-only --quiet "origin/$branche" \
      || echec "mise à jour impossible : l'historique du serveur diverge de origin/$branche. Rien n'a été modifié."
    echo "Version : $avant -> $(git rev-parse --short HEAD)"
  fi

  # ---------------------------------------------------------------- Base de données
  etape "Migrations"
  local sortie
  if ! sortie="$("$php" bin/migrate.php 2>&1)"; then
    echo "$sortie"
    echec "une migration a échoué. Pour revenir en arrière : git reset --hard $avant${sauvegarde:+, puis restaurez la base : gunzip -c $sauvegarde | mysql -u UTILISATEUR -p NOM_BASE}"
  fi
  echo "$sortie"
  grep -qi "indisponible" <<<"$sortie" && echec "connexion à la base impossible : vérifiez .env et MySQL."

  # ---------------------------------------------------------------- Dossiers inscriptibles
  etape "Dossiers inscriptibles"
  local d
  for d in exports doc/logo doc/produits doc/categories doc/utilisateurs justificatifs; do
    mkdir -p "$d"
    chmod "$droits" "$d"
  done
  echo "exports/, doc/* et justificatifs/ : droits $droits."

  # ---------------------------------------------------------------- Vérification du site
  if [ -n "${SITE_URL:-}" ]; then
    etape "Vérification du site"
    local url="${SITE_URL%/}"
    if command -v curl >/dev/null 2>&1; then
      curl -fsS --max-time 15 "$url/api/index.php?r=public-config" | grep -q '"entreprise"' \
        && echo "API : OK" || echec "l'API ne répond pas correctement sur $url (voir error_log du site)."
      local code
      code="$(curl -s -o /dev/null -w '%{http_code}' --max-time 15 "$url/.env")"
      case "$code" in
        403|404) echo ".env protégé : OK ($code)" ;;
        *) echec "$url/.env répond HTTP $code : le fichier de configuration est peut-être lisible depuis le web !" ;;
      esac
    else
      echo "curl absent : vérification ignorée."
    fi
  fi

  etape "Déploiement terminé : version $(git rev-parse --short HEAD)"
}

etape() { printf '\n==> %s\n' "$*"; }
echec() { printf '\nERREUR : %s\n' "$*" >&2; exit 1; }

main "$@"
exit
