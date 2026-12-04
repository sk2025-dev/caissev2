<?php
/**
 * Sauvegarde complète de la base en ligne de commande (même format que Configuration → Sauvegarde) :
 *   php bin/backup.php [dossier]      par défaut : ~/sauvegardes-caisse (hors du site web)
 * Affiche le chemin du fichier .sql.gz créé ; code de sortie non nul en cas d'échec.
 */
if (PHP_SAPI !== 'cli') { http_response_code(404); exit; }

$dossier = isset($argv[1]) && $argv[1] !== '' ? $argv[1] : (getenv('HOME') ? rtrim(getenv('HOME'), '/\\') . '/sauvegardes-caisse' : '');
if ($dossier === '') { fwrite(STDERR, "Indiquez le dossier de sauvegarde : php bin/backup.php /chemin/vers/dossier\n"); exit(1); }
if (!is_dir($dossier) && !@mkdir($dossier, 0700, true)) { fwrite(STDERR, "Impossible de créer le dossier : $dossier\n"); exit(1); }

// conn.php arrête le script (code 0) si la base est injoignable : le code de sortie est forcé à 1 dans ce cas
register_shutdown_function(function () { if (empty($GLOBALS['sauvegarde_ok'])) exit(1); });
require_once __DIR__ . '/../connexion/conn.php';
require_once __DIR__ . '/../api/lib/dump.php';

$fichier = rtrim($dossier, '/\\') . '/caisse-' . date('Ymd-His') . '.sql.gz';
try {
    dump_database($bdd, $fichier);
} catch (Throwable $e) {
    @unlink($fichier);
    fwrite(STDERR, 'Sauvegarde impossible : ' . $e->getMessage() . "\n");
    exit(1);
}
if (!is_file($fichier) || filesize($fichier) === 0) { fwrite(STDERR, "Sauvegarde vide : $fichier\n"); exit(1); }
@chmod($fichier, 0600);
$GLOBALS['sauvegarde_ok'] = true;
echo $fichier, "\n";
