<script setup>
// Écran de caisse : catalogue tactile, panier, paiements mixtes, ventes en attente, mouvements d'espèces, clôture et ticket.
import { ref, reactive, computed, watch, onMounted, onBeforeUnmount, nextTick } from 'vue'
import { inject } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { api, auth, fileUrl, ApiError, estCaissier, prenomDe } from '../api'
import { lookups, loadLookups, ajouterCategorieMvt } from '../lookups'
import { money, qty, number, dateHeure, uniteAccord } from '../format'
import { toast } from '../toast'
import { logoUrl, nomApp } from '../theme'
import Icon from '../components/Icon.vue'
import SearchSelect from '../components/SearchSelect.vue'
import QuickCreate from '../components/QuickCreate.vue'
import Ticket from '../components/Ticket.vue'
import CommandeForm from '../components/CommandeForm.vue'
import ZReport from '../components/ZReport.vue'
import Fenetre from '../components/Fenetre.vue'

const route = useRoute()
const router = useRouter()

const cat = ref({ produits: [], categories: [], modes: [] })
const session = ref(undefined)         // undefined = chargement, null = aucune caisse ouverte
const clients = ref([])
const erreur = ref('')

/* ---------- Commande / livraison depuis le panier ---------- */
const commande = ref(false)
const ticketCommande = ref(null)
function commandeCreee(c) {
  commande.value = false
  ticketCommande.value = c
  chargerCatalogue().catch((e) => toast(e.message, 'error'))
  if (lignes.value.length) { vider(); toast(`Commande ${c.numero} enregistrée — suivez-la dans « Commandes »`) }
}

/* ---------- Terminal : horloge, menu, catégories illustrées ---------- */
const deconnecter = inject('deconnecter', null)
const kiosque = estCaissier()
const heure = ref('')
const majHeure = () => { heure.value = new Date().toLocaleTimeString('fr-FR', { hour: '2-digit', minute: '2-digit' }) }
majHeure()
const horloge = setInterval(majHeure, 15000)
onBeforeUnmount(() => clearInterval(horloge))
const menu = ref(false)
const nomCaisse = computed(() => lookups.caisses.find((c) => c.id === session.value?.idcaisse)?.nom || 'Caisse')
// Vignette d'une catégorie : l'image de son premier produit illustré
const vignette = (idcat) => cat.value.produits.find((p) => p.idcat === idcat && p.image)?.image
const teinte = (c) => c.couleur || 'var(--primary)'

/* ---------- Chargement ---------- */
async function chargerCatalogue() {
  cat.value = await api.get('pos-catalogue')
}
async function chargerClients() {
  try { clients.value = (await api.get('clients', { sort: 'nom', dir: 'asc', per_page: 100 })).data } catch { /* non bloquant */ }
}
onMounted(async () => {
  try {
    await Promise.all([loadLookups(true), chargerCatalogue(), chargerClients()])   // toujours à jour : la caisse attitrée peut avoir changé
    session.value = (await api.get('session-courante')).session
    restaurer()
    await chargerPaniers()
  } catch (e) { erreur.value = e.message }
  document.addEventListener('keydown', raccourcis)
})
onBeforeUnmount(() => document.removeEventListener('keydown', raccourcis))

/* ---------- Ouverture de caisse ---------- */
const ouverture = reactive({ idcaisse: '', fond: '0', busy: false, erreurs: {}, occupees: [], motif: '' })
// Caisses occupées par une session ouverte : affichées dans la liste, une caisse libre est proposée par défaut
// Utilisateur affecté à une seule caisse (Utilisateurs → « Caisse autorisée ») : pas de choix possible
const fixe = computed(() => lookups.caisse_fixe || null)
async function chargerOccupation() {
  try { ouverture.occupees = (await api.get('caisses-occupation')).occupees } catch { ouverture.occupees = [] }
  if (fixe.value) { ouverture.idcaisse = fixe.value.id; return }
  const libre = lookups.caisses.find((c) => !occupation(c.id))
  if (libre && (!ouverture.idcaisse || occupation(ouverture.idcaisse))) ouverture.idcaisse = libre.id
}
// Session ouverte avant l'affectation à une autre caisse : elle garde les produits de l'ancienne caisse tant qu'elle n'est pas clôturée
const horsAffectation = computed(() => !!(fixe.value && session.value && Number(session.value.idcaisse) !== Number(fixe.value.id)))
const occupation = (idcaisse) => ouverture.occupees.find((o) => String(o.idcaisse) === String(idcaisse))
const occupee = computed(() => occupation(ouverture.idcaisse))
const optionsCaisses = computed(() => lookups.caisses.filter((c) => !fixe.value || c.id === fixe.value.id).map((c) => { const o = occupation(c.id); return { value: c.id, label: o ? `${c.nom} — ouverte par ${o.caissier}` : c.nom, short: c.nom } }))
watch(() => lookups.caisses, (c) => { if (!ouverture.idcaisse && c.length) ouverture.idcaisse = fixe.value?.id ?? c[0].id; if (c.length) chargerOccupation() }, { immediate: true })
watch(() => occupee.value?.idsession, () => { ouverture.motif = occupee.value ? `Reprise de la caisse par ${auth.user?.name || 'le gérant'}` : '' })
async function ouvrir() {
  ouverture.busy = true; ouverture.erreurs = {}
  try {
    session.value = (await api.post('session-ouvrir', { idcaisse: ouverture.idcaisse, fond_initial: ouverture.fond || 0 })).session
    await chargerCatalogue()   // chaque caisse a ses produits
    toast('Caisse ouverte — bonne vente !')
    await nextTick(); recherche.value?.focus()
  } catch (e) {
    if (e instanceof ApiError && Object.keys(e.errors).length) ouverture.erreurs = e.errors
    if (e instanceof ApiError && e.code === 'caisse_occupee') await chargerOccupation(); else toast(e.message, 'error')
  } finally { ouverture.busy = false }
}
// Gérant ou super administrateur : libère la caisse (clôture forcée, sans comptage, tracée) puis l'ouvre à son nom
const peutLiberer = computed(() => !!occupee.value && !!auth.user?.admin && (auth.user?.super || !occupee.value.super))
async function prendreLaMain() {
  const o = occupee.value
  if (!o) return
  ouverture.busy = true; ouverture.erreurs = {}
  try {
    await api.post('session-forcer-cloture', { idsession: o.idsession, motif: ouverture.motif })
    toast(`Session de ${o.caissier} clôturée`)
    ouverture.occupees = ouverture.occupees.filter((x) => x.idsession !== o.idsession)
  } catch (e) {
    ouverture.busy = false
    if (e instanceof ApiError && e.errors?.motif) ouverture.erreurs = { motif: e.errors.motif }; else toast(e.message, 'error')
    return
  }
  await ouvrir()
}

/* ---------- Catalogue ---------- */
const q = ref('')
const catSel = ref(null)
const recherche = ref(null)
const norm = (s) => String(s || '').normalize('NFD').replace(/\p{M}/gu, '').toLowerCase()
// Les articles vendables d'abord : une rupture passe en fin de grille au lieu d'occuper la place des produits disponibles
const visibles = computed(() => {
  const t = norm(q.value.trim())
  const liste = cat.value.produits.filter((p) => (!catSel.value || p.idcat === catSel.value) && (!t || norm(p.nom).includes(t) || norm(p.sku).includes(t) || norm(p.code_barres).includes(t)))
  return liste.map((p, i) => [p, i]).sort((a, b) => (stockEtat(a[0]) === 'rupture') - (stockEtat(b[0]) === 'rupture') || a[1] - b[1]).map(([p]) => p)
})
const couleurCat = computed(() => Object.fromEntries(cat.value.categories.map((c) => [c.id, teinte(c)])))
const dansPanier = computed(() => Object.fromEntries(lignes.value.map((l) => [l.idprod, l.quantite])))
const nbParCat = computed(() => cat.value.produits.reduce((n, p) => { n[p.idcat] = (n[p.idcat] || 0) + 1; return n }, {}))
function entrerRecherche() {
  const t = q.value.trim()
  if (!t) return
  // Code-barres ou référence exacte (douchette) : ajout direct
  const exact = cat.value.produits.find((p) => p.code_barres === t || (p.sku && p.sku.toLowerCase() === t.toLowerCase()))
  const choix = exact || (visibles.value.length === 1 ? visibles.value[0] : null)
  if (choix) { ajouter(choix); q.value = '' } else if (!visibles.value.length) toast('Aucun produit trouvé', 'error')
}
const stockEtat = (p) => {
  if (!p.stockable) return null
  if (p.stock_qty <= 0) return 'rupture'
  return p.seuil_alerte > 0 && p.stock_qty <= p.seuil_alerte ? 'bas' : null
}

/* ---------- Panier ---------- */
const lignes = ref([])
const remise = reactive({ mode: 'montant', valeur: '' })
const idclient = ref('')
const prixLibre = computed(() => lookups.reglages.prix_libre || auth.user?.admin)

function ajouter(p) {
  if (p.stockable && p.stock_qty <= 0 && !lookups.reglages.stock_negatif) { toast(`${p.nom} : en rupture de stock`, 'error'); return }
  const l = lignes.value.find((x) => x.idprod === p.id)
  if (l) { changerQte(l, l.quantite + 1); return }
  lignes.value.push({ idprod: p.id, nom: p.nom, unite: p.unite, stockable: p.stockable, stock_qty: p.stock_qty, prix_ref: p.prix_vente, prix: p.prix_vente, quantite: 1, tva_taux: p.tva_taux })
}
function changerQte(l, v) {
  let n = Number(v)
  if (!(n > 0)) n = l.unite === 'pièce' ? 1 : 0.001
  if (l.unite === 'pièce') n = Math.max(1, Math.round(n))
  if (l.stockable && !lookups.reglages.stock_negatif && n > l.stock_qty) { toast(`Stock disponible : ${qty(l.stock_qty)} ${uniteAccord(l.stock_qty, l.unite)}`, 'error'); n = l.stock_qty }
  l.quantite = n
}
const retirer = (l) => { lignes.value = lignes.value.filter((x) => x !== l) }
function vider() { lignes.value = []; remise.valeur = ''; idclient.value = ''; cle.value = nouvelleCle() }

const brut = computed(() => lignes.value.reduce((s, l) => s + l.prix * l.quantite, 0))
const remiseMontant = computed(() => {
  const v = Number(remise.valeur)
  if (!(v > 0)) return 0
  return Math.min(brut.value, Math.round((remise.mode === 'pct' ? (brut.value * Math.min(v, 100)) / 100 : v) * 100) / 100)
})
const total = computed(() => Math.max(0, Math.round((brut.value - remiseMontant.value) * 100) / 100))
const tva = computed(() => {
  if (!brut.value) return 0
  const t = lignes.value.reduce((s, l) => s + (l.tva_taux > 0 ? (l.prix * l.quantite * l.tva_taux) / (100 + l.tva_taux) : 0), 0)
  return Math.round(t * (total.value / brut.value))
})
const nbArticles = computed(() => lignes.value.reduce((s, l) => s + l.quantite, 0))

// Brouillon conservé dans ce navigateur : un rechargement accidentel ne perd pas le panier
const cleStockage = () => `caisse-panier-${auth.user?.id || ''}`
function restaurer() {
  try {
    const d = JSON.parse(localStorage.getItem(cleStockage()) || 'null')
    if (d?.lignes?.length) { lignes.value = d.lignes; remise.mode = d.remise?.mode || 'montant'; remise.valeur = d.remise?.valeur || ''; idclient.value = d.idclient || '' }
  } catch { /* stockage indisponible */ }
}
watch([lignes, () => remise.valeur, () => remise.mode, idclient], () => {
  try { localStorage.setItem(cleStockage(), JSON.stringify({ lignes: lignes.value, remise: { mode: remise.mode, valeur: remise.valeur }, idclient: idclient.value })) } catch { /* ignoré */ }
}, { deep: true })

/* ---------- Client ---------- */
const optionsClients = computed(() => clients.value.map((c) => ({ value: c.idclient, label: c.nom + (Number(c.solde) > 0 ? ` — doit ${money(c.solde)}` : ''), short: c.nom })))
const clientChoisi = computed(() => clients.value.find((c) => c.idclient === idclient.value))
const nouveauClient = ref(null)
const specClient = { label: 'client', resource: 'clients', nameField: 'nom', fields: [{ name: 'nom', label: 'Nom du client' }, { name: 'telephone', label: 'Téléphone (facultatif)', type: 'phone' }] }
async function clientCree(row) {
  nouveauClient.value = null
  await chargerClients()
  idclient.value = row.idclient
}

/* ---------- Paiement ---------- */
const nouvelleCle = () => (crypto.randomUUID ? crypto.randomUUID().replace(/-/g, '').slice(0, 32) : Math.random().toString(36).slice(2) + Date.now().toString(36))
const cle = ref(nouvelleCle())   // identique tant que la vente n'est pas enregistrée : un renvoi ne crée jamais de doublon
const paiement = reactive({ ouvert: false, lignes: [], busy: false, erreur: '' })
const modeInfo = (code) => cat.value.modes.find((m) => m.code === code)
const payeTotal = computed(() => paiement.lignes.reduce((s, l) => s + (Number(l.montant) || 0), 0))
const especes = computed(() => paiement.lignes.filter((l) => modeInfo(l.mode)?.type === 'especes').reduce((s, l) => s + (Number(l.montant) || 0), 0))
const exces = computed(() => Math.max(0, Math.round((payeTotal.value - total.value) * 100) / 100))
const rendu = computed(() => (exces.value > 0 && exces.value <= especes.value + 0.004 ? exces.value : 0))
const invalideExces = computed(() => exces.value > 0 && rendu.value === 0)
const reste = computed(() => Math.max(0, Math.round((total.value - (payeTotal.value - rendu.value)) * 100) / 100))
const aPayer = computed(() => Math.max(0, Math.round((total.value - payeTotal.value) * 100) / 100))

function ouvrirPaiement() {
  if (!lignes.value.length) return
  paiement.erreur = ''
  paiement.lignes = [{ mode: cat.value.modes.find((m) => m.type === 'especes')?.code || cat.value.modes[0]?.code, montant: total.value, reference: '' }]
  paiement.ouvert = true
  nextTick(() => { const i = document.querySelector('.pay-line input.big'); i?.focus(); i?.select() })
}
function ajouterMode(code) {
  const l = paiement.lignes.find((x) => x.mode === code)
  if (l) { if (!(Number(l.montant) > 0) && aPayer.value > 0) l.montant = aPayer.value; return }
  paiement.lignes.push({ mode: code, montant: aPayer.value || '', reference: '' })
}
const retirerMode = (l) => { paiement.lignes = paiement.lignes.filter((x) => x !== l) }
const billets = computed(() => {
  const t = total.value
  const arrondis = [500, 1000, 2000, 5000, 10000, 20000, 50000].map((b) => Math.ceil(t / b) * b)
  return [...new Set([t, ...arrondis])].filter((v) => v >= t).slice(0, 5)
})
const ticket = ref(null)
async function valider() {
  paiement.erreur = ''
  if (reste.value > 0 && !idclient.value) { paiement.erreur = 'Choisissez un client pour enregistrer le reste à crédit.'; return }
  paiement.busy = true
  try {
    const res = await api.post('vente-creer', {
      cle: cle.value,
      idclient: idclient.value || null,
      remise: remiseMontant.value,
      lignes: lignes.value.map((l) => ({ idprod: l.idprod, quantite: l.quantite, prix_unitaire: l.prix })),
      paiements: paiement.lignes.filter((l) => Number(l.montant) > 0).map((l) => ({ mode: l.mode, montant: Number(l.montant), reference: l.reference })),
    })
    ticket.value = res.vente
    paiement.ouvert = false
    vider()
    chargerCatalogue(); chargerClients()
  } catch (e) {
    if (!(e instanceof ApiError)) throw e
    paiement.erreur = e.message
    if (e.code === 'caisse_fermee') { session.value = null; paiement.ouvert = false }
    if (e.code === 'stock_insuffisant') chargerCatalogue()
  } finally { paiement.busy = false }
}
function nouvelleVente() { ticket.value = null; nextTick(() => recherche.value?.focus()) }
const imprimer = () => window.print()

/* ---------- Ventes en attente ---------- */
const paniers = ref([])
const panneauAttente = ref(false)
async function chargerPaniers() { try { paniers.value = (await api.get('paniers')).paniers } catch { /* non bloquant */ } }
async function mettreEnAttente() {
  if (!lignes.value.length) return
  const libelle = (clientChoisi.value?.nom || '').slice(0, 80)
  try {
    await api.post('paniers', { libelle, contenu: { lignes: lignes.value, remise: { ...remise }, idclient: idclient.value } })
    vider(); await chargerPaniers(); toast('Vente mise en attente')
  } catch (e) { toast(e.message, 'error') }
}
async function reprendre(p) {
  if (lignes.value.length) { toast('Terminez ou mettez en attente la vente en cours d\'abord', 'error'); return }
  const c = p.contenu
  // Prix et stock rafraîchis depuis le catalogue (ils ont pu changer entre-temps)
  lignes.value = (c.lignes || []).map((l) => {
    const prod = cat.value.produits.find((x) => x.id === l.idprod)
    return prod ? { ...l, nom: prod.nom, stock_qty: prod.stock_qty, prix_ref: prod.prix_vente, prix: l.prix === l.prix_ref ? prod.prix_vente : l.prix } : l
  })
  remise.mode = c.remise?.mode || 'montant'; remise.valeur = c.remise?.valeur || ''; idclient.value = c.idclient || ''
  try { await api.del('paniers', p.idpanier) } catch { /* ignoré */ }
  await chargerPaniers(); panneauAttente.value = false
}
async function supprimerAttente(p) { try { await api.del('paniers', p.idpanier); await chargerPaniers() } catch (e) { toast(e.message, 'error') } }

/* ---------- Mouvements d'espèces ---------- */
const mvt = reactive({ ouvert: false, type: 'sortie', montant: '', motif: '', categorie: '', reference: '', busy: false, erreurs: {} })
function ouvrirMvt(type) { Object.assign(mvt, { ouvert: true, type, montant: '', motif: '', categorie: '', reference: '', erreurs: {} }) }
// L'accès « Nouvelle dépense » ouvre le formulaire dès que la caisse est ouverte.
watch(() => [route.query.depense, session.value], ([depense, courante]) => {
  if (depense !== '1' || !courante) return
  ouvrirMvt('sortie')
  const { depense: _, ...query } = route.query
  router.replace({ path: '/caisse', query })
})
const categoriesMvt = computed(() => Object.entries(lookups.categories_mvt?.[mvt.type] || {}))
const peutCreerCategorie = computed(() => !!auth.user?.droits?.depenses)
async function creerCategorieMvt(libelle) {
  if (!libelle) return toast('Tapez le nom de la nouvelle catégorie dans la liste, puis choisissez « Créer ».', 'error')
  try {
    const c = await ajouterCategorieMvt(mvt.type, libelle)
    mvt.categorie = c.code
    toast(c.existait ? `La catégorie « ${c.libelle} » existait déjà : elle est sélectionnée.` : `Catégorie « ${c.libelle} » ajoutée`)
  } catch (e) { toast(e.errors?.libelle || e.message, 'error') }
}
async function enregistrerMvt() {
  mvt.busy = true; mvt.erreurs = {}
  try {
    const res = await api.post('operation-caisse', { type: mvt.type, montant: mvt.montant, motif: mvt.motif, categorie: mvt.categorie, reference: mvt.reference })
    toast(`${mvt.type === 'sortie' ? 'Sortie' : 'Entrée'} de caisse enregistrée — pièce ${res.operation.numero}`); mvt.ouvert = false
  } catch (e) {
    if (e instanceof ApiError && Object.keys(e.errors).length) mvt.erreurs = e.errors; else toast(e.message, 'error')
  } finally { mvt.busy = false }
}

/* ---------- Clôture ---------- */
const clo = reactive({ ouvert: false, rapport: null, compte: '', notes: '', busy: false, erreurs: {}, final: null })
async function ouvrirCloture() {
  if (lignes.value.length) { toast('Une vente est en cours : terminez-la ou mettez-la en attente', 'error'); return }
  try {
    clo.rapport = await api.get('session-rapport', { id: session.value.idsession })
    Object.assign(clo, { ouvert: true, compte: '', notes: '', erreurs: {}, final: null })
  } catch (e) { toast(e.message, 'error') }
}
const ecart = computed(() => (clo.compte === '' || !clo.rapport ? null : Math.round((Number(clo.compte) - clo.rapport.attendu_especes) * 100) / 100))
async function cloturer() {
  clo.busy = true; clo.erreurs = {}
  try {
    const res = await api.post('session-cloturer', { compte_especes: clo.compte, notes: clo.notes })
    clo.final = res.rapport; session.value = null
    try { localStorage.removeItem(cleStockage()) } catch { /* ignoré */ }
  } catch (e) {
    if (e instanceof ApiError && Object.keys(e.errors).length) clo.erreurs = e.errors; else toast(e.message, 'error')
  } finally { clo.busy = false }
}
function finCloture() { clo.ouvert = false; clo.final = null }

/* ---------- Changer de caisse / libérer la caisse ---------- */
// Sans vente ni mouvement : immédiat, sans comptage. Avec activité : le serveur répond « session_active » -> comptage et clôture d'abord.
const chg = reactive({ ouvert: false, idcaisse: '', occupees: [], busy: false })
const peutChanger = computed(() => !fixe.value && lookups.caisses.length > 1)
const optionsChangement = computed(() => lookups.caisses
  .filter((c) => c.id !== Number(session.value?.idcaisse) && !chg.occupees.some((o) => Number(o.idcaisse) === c.id))
  .map((c) => ({ value: c.id, label: c.nom })))
async function ouvrirChangement() {
  menu.value = false
  if (lignes.value.length) { toast('Une vente est en cours : terminez-la ou mettez-la en attente', 'error'); return }
  try { chg.occupees = (await api.get('caisses-occupation')).occupees } catch { chg.occupees = [] }
  Object.assign(chg, { ouvert: true, idcaisse: optionsChangement.value[0]?.value ?? '' })
}
async function changerCaisse() {
  if (!chg.idcaisse) return
  chg.busy = true
  try {
    session.value = (await api.post('session-changer', { idcaisse: chg.idcaisse })).session
    chg.ouvert = false
    await chargerCatalogue()   // les produits de la nouvelle caisse
    toast(`Vous êtes sur la caisse « ${nomCaisse.value} »`)
  } catch (e) {
    if (e instanceof ApiError && e.code === 'session_active') {
      chg.ouvert = false
      ouverture.idcaisse = chg.idcaisse   // proposée à l'ouverture, une fois la clôture faite
      toast('Comptez les espèces et clôturez cette caisse : la nouvelle caisse vous sera ensuite proposée')
      await ouvrirCloture()
    } else toast(e.message, 'error')
  } finally { chg.busy = false }
}
async function libererCaisse() {
  menu.value = false
  if (lignes.value.length) { toast('Une vente est en cours : terminez-la ou mettez-la en attente', 'error'); return }
  if (!confirm(`Libérer la caisse « ${nomCaisse.value} » ? Elle redeviendra disponible pour un autre caissier.`)) return
  try {
    await api.post('session-liberer')
    session.value = null
    try { localStorage.removeItem(cleStockage()) } catch { /* ignoré */ }
    await Promise.all([chargerCatalogue(), chargerOccupation()])
    toast('Caisse libérée')
  } catch (e) {
    if (e instanceof ApiError && e.code === 'session_active') { toast('Des ventes ou des mouvements ont été enregistrés : comptez les espèces pour libérer la caisse'); await ouvrirCloture() }
    else toast(e.message, 'error')
  }
}

/* ---------- Raccourcis clavier ---------- */
function raccourcis(e) {
  if (!session.value || ticketCommande.value) return
  if (e.key === 'F2') { e.preventDefault(); recherche.value?.focus() }
  else if (e.key === 'F4') { e.preventDefault(); if (!paiement.ouvert && !ticket.value) ouvrirPaiement() }
  else if (e.key === 'F8') { e.preventDefault(); mettreEnAttente() }
  else if (e.key === 'Escape' && paiement.ouvert && !paiement.busy) paiement.ouvert = false
}
</script>

<template>
  <main class="page pos-page" :class="{ kiosque }">
    <div v-if="erreur" class="alert">{{ erreur }}</div>
    <div v-else-if="session === undefined" class="skeleton" style="height:420px" />

    <!-- ===== Caisse fermée : ouverture ===== -->
    <section v-else-if="session === null && !clo.final" class="card open-card reveal">
      <button v-if="deconnecter" class="btn ghost sm out" @click="deconnecter"><Icon name="logout" :size="15" /> Se déconnecter</button>
      <span class="open-ico"><Icon name="lock" :size="30" /></span>
      <h1>Ouvrir la caisse</h1>
      <p class="muted">Comptez le fond de caisse présent dans le tiroir avant de commencer.</p>
      <div class="field" :class="{ invalid: ouverture.erreurs.idcaisse || (fixe && !fixe.actif) }">
        <label for="o-c">Caisse</label>
        <div v-if="fixe" id="o-c" class="caisse-fixe"><Icon name="lock" :size="16" /><b>{{ fixe.nom }}</b><span class="muted">Votre caisse attitrée</span></div>
        <SearchSelect v-else id="o-c" v-model="ouverture.idcaisse" :options="optionsCaisses" />
        <span v-if="fixe && !fixe.actif" class="error">Votre caisse est désactivée : demandez au gérant de la réactiver ou de vous affecter à une autre caisse.</span>
        <span v-else-if="ouverture.erreurs.idcaisse" class="error">{{ ouverture.erreurs.idcaisse }}</span>
      </div>
      <div v-if="occupee" class="occupee" role="alert">
        <p><Icon name="alert" :size="16" /> <span>Cette caisse est déjà ouverte par <b>{{ occupee.caissier }}</b> depuis le {{ dateHeure(occupee.ouverture_at) }}.</span></p>
        <template v-if="peutLiberer">
          <p class="muted">Vous pouvez la libérer : sa session sera clôturée sans comptage des espèces (tracé dans le journal d'audit), puis la caisse s'ouvrira à votre nom.</p>
          <div class="field" :class="{ invalid: ouverture.erreurs.motif }"><label for="o-m">Motif</label><input id="o-m" v-model="ouverture.motif" class="input" maxlength="200" /><span v-if="ouverture.erreurs.motif" class="error">{{ ouverture.erreurs.motif }}</span></div>
          <button class="btn strong" :disabled="ouverture.busy" @click="prendreLaMain"><Icon name="lock" :size="16" /> Libérer et prendre la main</button>
        </template>
        <p v-else-if="occupee.super" class="muted">Cette caisse est tenue par le super administrateur : choisissez une autre caisse ou demandez-lui de la clôturer.</p>
        <p v-else class="muted">Choisissez une autre caisse, demandez à {{ occupee.caissier }} de clôturer sa session, ou au gérant de la libérer (Sessions de caisse → cadenas).</p>
      </div>
      <div class="field" :class="{ invalid: ouverture.erreurs.fond_initial }">
        <label for="o-f">Fond de caisse (espèces)</label>
        <input id="o-f" v-model="ouverture.fond" class="input big" type="number" min="0" step="1" inputmode="numeric" @keydown.enter="ouvrir" />
        <span v-if="ouverture.erreurs.fond_initial" class="error">{{ ouverture.erreurs.fond_initial }}</span>
      </div>
      <button v-if="!occupee" class="btn primary lg" :disabled="ouverture.busy || (fixe && !fixe.actif)" @click="ouvrir"><Icon name="play" :size="18" /> {{ ouverture.busy ? 'Ouverture…' : 'Ouvrir la caisse' }}</button>
    </section>

    <!-- ===== Caisse ouverte : terminal plein écran (panier à gauche, catalogue illustré à droite) ===== -->
    <div v-else-if="session" class="terminal">
      <aside class="cart" aria-label="Panier">
        <div class="t-top">
          <button class="t-ico" aria-label="Menu" @click="menu = true"><Icon name="menu" :size="22" /></button>
          <span class="t-brand"><img v-if="logoUrl" :src="logoUrl" alt="" /><b>{{ nomApp }}</b></span>
          <span class="t-clock">{{ heure }}</span>
        </div>
        <div class="order-bar">
          <div class="who"><small>{{ nomCaisse }}</small><b>Vente en cours<template v-if="nbArticles"> · {{ qty(nbArticles) }} art.</template></b></div>
          <button class="btn-dark" :disabled="!lignes.length" title="Mettre en attente (F8)" @click="mettreEnAttente">En attente</button>
          <button class="btn-dark alt" :disabled="!lignes.length" @click="vider">Annuler</button>
        </div>
        <div v-if="horsAffectation" class="alert" role="alert">La caisse ouverte est « {{ nomCaisse }} », mais vous êtes affecté à « {{ fixe.nom }} ». Clôturez cette caisse pour ouvrir la vôtre et retrouver ses produits.</div>

        <div class="client">
          <Icon name="user" :size="20" />
          <SearchSelect id="p-client" v-model="idclient" :options="optionsClients" placeholder="Ajouter un client" create-label="client" @create="(name) => (nouveauClient = name)" />
          <button v-if="idclient" class="btn ghost icon sm" aria-label="Retirer le client" @click="idclient = ''"><Icon name="x" :size="15" /></button>
        </div>

        <div class="lines">
          <div v-if="!lignes.length" class="empty small"><Icon name="cart" :size="38" /><div>Touchez un produit pour l'ajouter</div></div>
          <TransitionGroup name="ligne">
            <article v-for="l in lignes" :key="l.idprod" class="line">
              <div class="head"><b>{{ l.nom }}</b><span class="lt">{{ money(l.prix * l.quantite) }}</span></div>
              <div class="cells">
                <div class="cell">
                  <small>Qté</small>
                  <div class="stepper">
                    <button :aria-label="`Moins de ${l.nom}`" @click="changerQte(l, l.quantite - 1)"><Icon name="minus" :size="14" /></button>
                    <input :value="l.quantite" type="number" min="0" :step="l.unite === 'pièce' ? 1 : 0.1" inputmode="decimal" :aria-label="`Quantité de ${l.nom}`" @change="changerQte(l, $event.target.value)" @focus="$event.target.select()" />
                    <button :aria-label="`Plus de ${l.nom}`" @click="changerQte(l, l.quantite + 1)"><Icon name="plus" :size="14" /></button>
                  </div>
                </div>
                <div class="cell">
                  <small>Prix</small>
                  <input v-if="prixLibre" v-model.number="l.prix" class="pu" type="number" min="0" :aria-label="`Prix de ${l.nom}`" @focus="$event.target.select()" />
                  <b v-else>{{ money(l.prix) }}</b>
                </div>
                <button class="cell del" :aria-label="`Retirer ${l.nom}`" @click="retirer(l)"><Icon name="trash" :size="18" /></button>
              </div>
            </article>
          </TransitionGroup>
        </div>

        <div class="cart-foot">
          <div class="remise">
            <label for="p-rem">Remise</label>
            <input id="p-rem" v-model="remise.valeur" class="input" type="number" min="0" inputmode="decimal" placeholder="0" />
            <div class="seg"><button :class="{ on: remise.mode === 'montant' }" @click="remise.mode = 'montant'">FCFA</button><button :class="{ on: remise.mode === 'pct' }" @click="remise.mode = 'pct'">%</button></div>
          </div>
          <div v-if="remiseMontant > 0" class="sum"><span>Sous-total {{ money(brut) }}</span><span>Remise −{{ money(remiseMontant) }}</span></div>
          <div class="sum total"><span>Total <small v-if="tva > 0">dont TVA {{ money(tva) }}</small></span><b>{{ money(total) }}</b></div>
        </div>
        <button class="pay-btn" :disabled="!lignes.length" title="Encaisser (F4)" @click="ouvrirPaiement"><span>Encaisser</span><b>{{ money(total) }}</b></button>
        <div class="t-actions">
          <button @click="panneauAttente = true"><Icon name="pause" :size="24" /><span>En attente<i v-if="paniers.length" class="n">{{ paniers.length }}</i></span></button>
          <button title="Prendre une commande ou une livraison" @click="commande = true"><Icon name="truck" :size="24" /><span>Commande</span></button>
          <button @click="ouvrirMvt('entree')"><Icon name="plus" :size="24" /><span>Entrée</span></button>
          <button title="Enregistrer une dépense ou une sortie d’espèces" @click="ouvrirMvt('sortie')"><Icon name="minus" :size="24" /><span>Dépense</span></button>
          <button class="danger" @click="ouvrirCloture"><Icon name="lock" :size="24" /><span>Clôturer</span></button>
        </div>
      </aside>

      <section class="catalogue">
        <div class="t-top t-search">
          <label class="search">
            <Icon name="search" :size="20" />
            <input ref="recherche" v-model="q" type="search" placeholder="Rechercher un article…  (F2)" aria-label="Rechercher un produit" autocomplete="off" autofocus @keydown.enter.prevent="entrerRecherche" />
          </label>
          <button class="t-ico scan" title="Scanner un code-barres (la douchette saisit dans la recherche)" aria-label="Scanner" @click="recherche?.focus()"><Icon name="barcode" :size="24" /></button>
          <span class="t-user">{{ prenomDe(auth.user) }}</span>
          <button class="t-ico" aria-label="Se déconnecter" title="Se déconnecter" @click="deconnecter ? deconnecter() : null"><Icon name="power" :size="20" /></button>
        </div>

        <div class="cats" role="tablist" aria-label="Catégories">
          <button class="cat-tile" :class="{ on: !catSel }" role="tab" :aria-selected="!catSel" style="--c: var(--primary)" @click="catSel = null"><span>Tout</span><small>{{ cat.produits.length }}</small></button>
          <button v-for="c in cat.categories" :key="c.id" class="cat-tile" :class="{ on: catSel === c.id }" role="tab" :aria-selected="catSel === c.id" :style="{ '--c': teinte(c) }" @click="catSel = catSel === c.id ? null : c.id">
            <img v-if="c.image" :src="fileUrl('categories', c.image)" alt="" loading="lazy" />
            <img v-else-if="vignette(c.id)" :src="fileUrl('produits', vignette(c.id))" alt="" loading="lazy" />
            <span>{{ c.nom }}</span><small>{{ nbParCat[c.id] || 0 }}</small>
          </button>
        </div>

        <div class="zone-prod">
          <div v-if="!visibles.length" class="empty"><Icon name="inbox" :size="40" /><div>{{ cat.produits.length ? 'Aucun produit ne correspond.' : 'Le catalogue est vide. Ajoutez des produits pour commencer à vendre.' }}</div></div>
          <div v-else class="grid-prod">
            <button v-for="p in visibles" :key="p.id" class="prod" :class="{ out: stockEtat(p) === 'rupture', choisi: dansPanier[p.id] }" :style="{ '--c': couleurCat[p.idcat] || 'var(--primary)' }"
                    :disabled="stockEtat(p) === 'rupture' && !lookups.reglages.stock_negatif" :title="p.nom" @click="ajouter(p)">
              <span class="visuel">
                <img v-if="p.image" :src="fileUrl('produits', p.image)" alt="" loading="lazy" />
                <span v-else class="mono" aria-hidden="true"><Icon :name="p.type === 'service' ? 'clipboard' : 'box'" :size="38" /></span>
                <span v-if="stockEtat(p) === 'rupture'" class="bandeau">Rupture</span>
                <span v-if="dansPanier[p.id]" class="in-cart" :aria-label="`${qty(dansPanier[p.id])} dans le panier`">{{ qty(dansPanier[p.id]) }}</span>
              </span>
              <span class="infos">
                <b class="nom">{{ p.nom }}</b>
                <span class="bas">
                  <span class="price">{{ money(p.prix_vente) }}</span>
                  <span v-if="p.type === 'service'" class="stk svc">Service</span>
                  <span v-else-if="stockEtat(p) !== 'rupture'" class="stk" :class="{ low: stockEtat(p) === 'bas' }">{{ qty(p.stock_qty) }} {{ uniteAccord(p.stock_qty, p.unite) }}</span>
                </span>
              </span>
            </button>
          </div>
        </div>
      </section>
    </div>

    <!-- ===== Menu du terminal ===== -->
    <Transition name="drawer">
      <div v-if="menu" class="drawer-wrap" @click.self="menu = false" @keydown.esc="menu = false">
        <nav class="drawer" aria-label="Menu de la caisse">
          <div class="d-head"><b>{{ nomApp }}</b><span>{{ auth.user.name }}</span></div>
          <RouterLink to="/ventes" @click="menu = false"><Icon name="receipt" :size="20" /> Ventes</RouterLink>
          <RouterLink to="/commandes" @click="menu = false"><Icon name="truck" :size="20" /> Commandes et livraisons</RouterLink>
          <RouterLink to="/mouvements" @click="menu = false"><Icon name="swap" :size="20" /> Dépenses et mouvements</RouterLink>
          <RouterLink to="/sessions" @click="menu = false"><Icon name="cash" :size="20" /> Sessions de caisse</RouterLink>
          <button v-if="peutChanger" @click="ouvrirChangement"><Icon name="swap" :size="20" /> Changer de caisse</button>
          <button @click="libererCaisse"><Icon name="lock" :size="20" /> Libérer la caisse</button>
          <RouterLink v-if="!kiosque" to="/" @click="menu = false"><Icon name="dashboard" :size="20" /> Quitter la caisse</RouterLink>
          <button @click="menu = false; deconnecter && deconnecter()"><Icon name="logout" :size="20" /> Se déconnecter</button>
        </nav>
      </div>
    </Transition>

    <!-- ===== Paiement ===== -->
    <Fenetre v-if="paiement.ouvert" titre="Encaissement" icone="cash" :largeur="520" :reductible="false" :occupe="paiement.busy" @close="paiement.ouvert = false">
        <div class="due"><span>À encaisser</span><b>{{ money(total) }}</b></div>

        <div class="modes">
          <button v-for="m in cat.modes" :key="m.code" class="chip" :class="{ on: paiement.lignes.some((l) => l.mode === m.code) }" @click="ajouterMode(m.code)">{{ m.libelle }}</button>
        </div>

        <div v-for="l in paiement.lignes" :key="l.mode" class="pay-line">
          <div class="head"><b>{{ modeInfo(l.mode)?.libelle }}</b><button v-if="paiement.lignes.length > 1" class="btn ghost icon sm" :aria-label="`Retirer ${modeInfo(l.mode)?.libelle}`" @click="retirerMode(l)"><Icon name="x" :size="14" /></button></div>
          <input v-model="l.montant" class="input big" type="number" min="0" inputmode="numeric" :aria-label="`Montant ${modeInfo(l.mode)?.libelle}`" @focus="$event.target.select()" @keydown.enter.prevent="valider" />
          <div v-if="modeInfo(l.mode)?.type === 'especes'" class="bills">
            <button v-for="b in billets" :key="b" class="chip" @click="l.montant = b">{{ b === total ? 'Exact' : number(b) }}</button>
          </div>
          <input v-else-if="modeInfo(l.mode)?.type !== 'especes'" v-model="l.reference" class="input" placeholder="Référence de la transaction (facultatif)" maxlength="80" />
        </div>

        <div class="recap">
          <div class="sum"><span>Payé</span><span>{{ money(payeTotal) }}</span></div>
          <div v-if="rendu > 0" class="sum change"><span>Monnaie à rendre</span><b>{{ money(rendu) }}</b></div>
          <div v-if="reste > 0" class="sum credit"><span>Reste à crédit</span><b>{{ money(reste) }}</b></div>
          <p v-if="reste > 0 && !idclient" class="warn">Choisissez un client dans le panier pour enregistrer ce reste à crédit.</p>
          <p v-else-if="reste > 0" class="muted small">Ce montant sera ajouté à la dette de {{ clientChoisi?.nom }}.</p>
          <p v-if="invalideExces" class="warn">Le montant dépasse le total : seul un excédent en espèces peut être rendu.</p>
        </div>
        <div v-if="paiement.erreur" class="alert" role="alert">{{ paiement.erreur }}</div>

        <template #pied>
          <button class="btn" :disabled="paiement.busy" @click="paiement.ouvert = false">Retour</button>
          <button class="btn primary lg" :disabled="paiement.busy || invalideExces || (reste > 0 && !idclient)" @click="valider"><Icon name="check" :size="18" /> {{ paiement.busy ? 'Enregistrement…' : reste > 0 ? 'Valider à crédit' : 'Valider la vente' }}</button>
        </template>
    </Fenetre>

    <!-- ===== Ticket ===== -->
    <Fenetre v-if="ticket || ticketCommande" :titre="ticketCommande ? 'Commande enregistrée' : 'Vente enregistrée'" :sous-titre="(ticket || ticketCommande).numero" icone="check" :largeur="460" :reductible="false" @close="ticketCommande ? (ticketCommande = null) : nouvelleVente()">
        <p v-if="ticket && Number(ticket.rendu) > 0" class="change-big">Rendre {{ money(ticket.rendu) }}</p>
        <div class="ticket-scroll"><Ticket :vente="ticket" :commande="ticketCommande" /></div>
        <template #pied>
          <button class="btn" @click="imprimer"><Icon name="printer" :size="16" /> Imprimer</button>
          <button v-if="ticketCommande" class="btn primary lg" @click="ticketCommande = null">Fermer</button>
          <button v-else class="btn primary lg" autofocus @click="nouvelleVente"><Icon name="plus" :size="16" /> Nouvelle vente</button>
        </template>
    </Fenetre>

    <!-- ===== Ventes en attente ===== -->
    <Fenetre v-if="panneauAttente" titre="Ventes en attente" :sous-titre="paniers.length ? `${paniers.length} panier${paniers.length > 1 ? 's' : ''} mis de côté` : ''" icone="pause" :largeur="520" @close="panneauAttente = false">
        <p v-if="!paniers.length" class="muted" style="margin:0">Aucune vente en attente.</p>
        <div class="list">
          <div v-for="p in paniers" :key="p.idpanier" class="item">
            <span class="tile primary"><Icon name="pause" :size="18" /></span>
            <div class="grow"><b>{{ p.libelle || 'Sans nom' }}</b><span>{{ p.contenu.lignes.length }} ligne{{ p.contenu.lignes.length > 1 ? 's' : '' }} · {{ dateHeure(p.created_at) }}</span></div>
            <button class="btn sm primary" @click="reprendre(p)">Reprendre</button>
            <button class="btn ghost icon sm" :aria-label="`Supprimer ${p.libelle || 'cette vente en attente'}`" @click="supprimerAttente(p)"><Icon name="trash" :size="15" /></button>
          </div>
        </div>
        <template #pied><button class="btn" @click="panneauAttente = false">Fermer</button></template>
    </Fenetre>

    <!-- ===== Entrée / sortie d'espèces ===== -->
    <Fenetre v-if="mvt.ouvert" :titre="mvt.type === 'sortie' ? 'Nouvelle dépense / sortie de caisse' : 'Entrée d\'espèces'" :sous-titre="mvt.type === 'sortie' ? 'Dépense payée avec le tiroir-caisse, retrait, dépôt en banque…' : 'Apport de monnaie, fonds ajoutés au tiroir…'" :icone="mvt.type === 'sortie' ? 'up' : 'down'" largeur="sm" formulaire :occupe="mvt.busy" @close="mvt.ouvert = false" @submit="enregistrerMvt">
        <div style="display:flex;flex-direction:column;gap:14px">
          <div class="field" :class="{ invalid: mvt.erreurs.montant }"><label for="m-mt">Montant</label><input id="m-mt" v-model="mvt.montant" class="input" type="number" min="1" inputmode="numeric" autofocus /><span v-if="mvt.erreurs.montant" class="error">{{ mvt.erreurs.montant }}</span></div>
          <div class="field" :class="{ invalid: mvt.erreurs.categorie }"><label for="m-cat">Catégorie <span class="req">*</span></label><SearchSelect id="m-cat" v-model="mvt.categorie" :options="categoriesMvt.map(([code, lib]) => ({ value: code, label: lib }))" placeholder="Choisir…" :invalid="!!mvt.erreurs.categorie" :create-label="peutCreerCategorie ? 'catégorie' : ''" @create="creerCategorieMvt" /><span v-if="mvt.erreurs.categorie" class="error">{{ mvt.erreurs.categorie }}</span></div>
          <div class="field" :class="{ invalid: mvt.erreurs.motif }"><label for="m-mo">Libellé / motif <span class="req">*</span></label><input id="m-mo" v-model="mvt.motif" class="input" maxlength="200" placeholder="Ex. achat de sachets" /><span v-if="mvt.erreurs.motif" class="error">{{ mvt.erreurs.motif }}</span></div>
          <div class="field"><label for="m-ref">N° de justificatif (facture, reçu…)</label><input id="m-ref" v-model="mvt.reference" class="input" maxlength="80" placeholder="Facultatif" /></div>
        </div>
        <template #pied><button type="button" class="btn" :disabled="mvt.busy" @click="mvt.ouvert = false">Annuler</button><button class="btn primary" :disabled="mvt.busy">Enregistrer</button></template>
    </Fenetre>

    <!-- ===== Clôture ===== -->
    <Fenetre v-if="clo.ouvert" :titre="clo.final ? 'Caisse clôturée' : 'Clôture de caisse'" :sous-titre="clo.final ? 'Merci, à demain !' : 'Comptez les espèces du tiroir, puis clôturez'" :icone="clo.final ? 'check' : 'lock'" :largeur="560" :occupe="clo.busy" @close="clo.final ? finCloture() : (clo.ouvert = false)">
        <template v-if="!clo.final">
          <ZReport :rapport="clo.rapport" />
          <div class="count">
            <div class="field" :class="{ invalid: clo.erreurs.compte_especes }">
              <label for="c-cpt">Espèces comptées dans le tiroir</label>
              <input id="c-cpt" v-model="clo.compte" class="input big" type="number" min="0" inputmode="numeric" autofocus @keydown.enter.prevent="cloturer" />
              <span v-if="clo.erreurs.compte_especes" class="error">{{ clo.erreurs.compte_especes }}</span>
            </div>
            <div v-if="ecart !== null" class="ecart" :class="ecart === 0 ? 'ok' : 'ko'">{{ ecart === 0 ? 'Caisse juste ✔' : `Écart : ${ecart > 0 ? '+' : ''}${money(ecart)}` }}</div>
            <div class="field" :class="{ invalid: clo.erreurs.notes }">
              <label for="c-nt">Note {{ ecart ? '(explication de l\'écart)' : '(facultatif)' }}</label>
              <input id="c-nt" v-model="clo.notes" class="input" maxlength="500" />
              <span v-if="clo.erreurs.notes" class="error">{{ clo.erreurs.notes }}</span>
            </div>
          </div>
        </template>
        <ZReport v-else :rapport="clo.final" />
        <template #pied>
          <template v-if="!clo.final"><button class="btn" :disabled="clo.busy" @click="clo.ouvert = false">Annuler</button><button class="btn danger" :disabled="clo.busy || clo.compte === ''" @click="cloturer"><Icon name="lock" :size="16" /> {{ clo.busy ? 'Clôture…' : 'Clôturer la caisse' }}</button></template>
          <template v-else><button class="btn" @click="imprimer"><Icon name="printer" :size="16" /> Imprimer</button><button class="btn primary" @click="finCloture">Terminer</button></template>
        </template>
    </Fenetre>

    <!-- ===== Changement de caisse ===== -->
    <Fenetre v-if="chg.ouvert" titre="Changer de caisse" :sous-titre="`Caisse actuelle : ${nomCaisse}`" icone="swap" :largeur="460" :reductible="false" :occupe="chg.busy" @close="chg.ouvert = false">
        <div v-if="optionsChangement.length" class="field">
          <label for="chg-c">Nouvelle caisse</label>
          <SearchSelect id="chg-c" v-model="chg.idcaisse" :options="optionsChangement" />
          <span class="muted small">Sans vente ni mouvement sur la caisse actuelle, le changement est immédiat et le fond de caisse est repris. Sinon, vous compterez d'abord les espèces.</span>
        </div>
        <p v-else class="muted">Aucune autre caisse n'est libre pour le moment.</p>
        <template #pied>
          <button class="btn" :disabled="chg.busy" @click="chg.ouvert = false">Annuler</button>
          <button class="btn primary" :disabled="chg.busy || !chg.idcaisse" @click="changerCaisse"><Icon name="swap" :size="16" /> {{ chg.busy ? 'Changement…' : 'Changer de caisse' }}</button>
        </template>
    </Fenetre>

    <CommandeForm v-if="commande" :lignes-init="lignes.map((l) => ({ idprod: l.idprod, nom: l.nom, unite: l.unite, quantite: l.quantite, prix: l.prix }))" :client-init="idclient" @close="commande = false" @created="commandeCreee" />
    <QuickCreate v-if="nouveauClient !== null" :spec="specClient" :name="nouveauClient" @close="nouveauClient = null" @created="clientCree" />
  </main>
</template>

<style scoped>
.pos-page { max-width: none; }
.open-card { max-width: 440px; margin: 6vh auto; padding: 34px; display: flex; flex-direction: column; gap: 16px; text-align: center; }
.open-card .field { text-align: left; }
.occupee { text-align: left; display: flex; flex-direction: column; gap: 10px; padding: 14px 16px; border-radius: 16px; background: var(--warning-soft); border: 1px solid color-mix(in srgb, var(--warning) 35%, transparent); }
.occupee p { margin: 0; font-size: 14px; } .occupee p:first-child { display: flex; gap: 8px; align-items: flex-start; } .occupee p:first-child svg { color: var(--warning); flex: none; margin-top: 2px; }
.occupee .btn { align-self: stretch; justify-content: center; }
.open-ico { width: 68px; height: 68px; margin: 0 auto; border-radius: 22px; display: grid; place-items: center; color: #fff; background: linear-gradient(135deg, var(--primary), color-mix(in srgb, var(--primary) 55%, #fff)); box-shadow: 0 14px 30px color-mix(in srgb, var(--primary) 40%, transparent); }
.btn.lg { padding: 14px 22px; font-size: 16px; border-radius: 16px; }
.input.big { font-size: 22px; font-weight: 700; padding: 12px 14px; }

/* ---- Terminal ---- */
.terminal { display: grid; grid-template-columns: 392px minmax(0, 1fr); height: 100%; min-height: 0; background: var(--bg); }
.pos-page { padding: 0; height: calc(100vh - 96px); }
.pos-page.kiosque { position: fixed; inset: 0; height: auto; z-index: 20; background: var(--bg); }
.pos-page > .open-card { position: relative; }
.open-card .out { position: absolute; top: 12px; right: 12px; }
.t-top { display: flex; align-items: center; gap: 12px; height: 56px; padding: 0 14px; background: var(--primary); color: var(--primary-text); flex: none; }
.t-ico { width: 40px; height: 40px; border: 0; border-radius: 12px; display: grid; place-items: center; cursor: pointer; color: inherit; background: color-mix(in srgb, #000 16%, transparent); transition: transform .15s, background .15s; flex: none; }
.t-ico:hover { background: color-mix(in srgb, #000 28%, transparent); } .t-ico:active { transform: scale(.94); }
.t-top > .t-ico:first-child { background: transparent; }
.t-brand { display: flex; align-items: center; gap: 8px; font-size: 19px; letter-spacing: -.02em; flex: 1; min-width: 0; }
.t-brand img { height: 30px; border-radius: 8px; background: #fff; padding: 2px; }
.t-clock { font-weight: 700; font-variant-numeric: tabular-nums; opacity: .95; }

.cart { display: flex; flex-direction: column; min-height: 0; background: var(--surface-2); border-right: 1px solid var(--border); }
.order-bar { display: flex; align-items: center; gap: 8px; padding: 10px 12px; background: #2b2540; color: #fff; flex: none; }
.order-bar .who { flex: 1; min-width: 0; display: flex; flex-direction: column; line-height: 1.2; }
.order-bar small { opacity: .65; font-size: 12px; } .order-bar b { font-size: 15px; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.btn-dark { border: 0; border-radius: 10px; padding: 10px 12px; font: inherit; font-weight: 600; font-size: 14px; color: #fff; background: rgba(255,255,255,.12); cursor: pointer; }
.btn-dark.alt { background: rgba(255,255,255,.22); }
.btn-dark:hover:not(:disabled) { background: rgba(255,255,255,.3); } .btn-dark:disabled { opacity: .4; cursor: not-allowed; }
.client { display: flex; align-items: center; gap: 8px; padding: 8px 14px; background: var(--surface); border-bottom: 1px solid var(--border); color: var(--primary); flex: none; }
.client > :nth-child(2) { flex: 1; min-width: 0; }

.lines { flex: 1; overflow-y: auto; padding: 10px; display: flex; flex-direction: column; gap: 8px; min-height: 90px; }
.empty.small { padding: 34px 0; margin: auto; }
.line { background: var(--surface); border-radius: 10px; border: 1px solid var(--border); overflow: hidden; }
.line .head { display: flex; justify-content: space-between; gap: 8px; padding: 10px 12px; font-size: 15px; }
.line .head b { line-height: 1.3; font-weight: 600; } .line .lt { font-weight: 800; white-space: nowrap; }
.cells { display: grid; grid-template-columns: 1.5fr 1fr 56px; border-top: 1px solid var(--border); }
.cell { display: flex; flex-direction: column; align-items: center; justify-content: center; gap: 4px; padding: 8px 6px; border: 0; background: none; font: inherit; color: var(--primary); }
.cell + .cell { border-left: 1px solid var(--border); }
.cell small { color: var(--muted); font-size: 12px; } .cell b { font-weight: 700; font-size: 15px; }
.cell.del { color: var(--danger); cursor: pointer; } .cell.del:hover { background: var(--danger-soft); }
.stepper { display: flex; align-items: center; gap: 2px; }
.stepper button { width: 30px; height: 30px; border-radius: 9px; border: 1px solid var(--border); background: var(--surface-2); color: var(--primary); display: grid; place-items: center; cursor: pointer; }
.stepper button:active { transform: scale(.9); }
.stepper input, .pu { width: 52px; text-align: center; border: 0; background: transparent; font: inherit; font-weight: 700; color: var(--primary); padding: 4px 0; border-bottom: 1px dashed var(--border); }
.pu { width: 78px; }
.ligne-enter-active { transition: all .25s var(--ease); } .ligne-leave-active { transition: all .18s ease; }
.ligne-enter-from { opacity: 0; transform: translateX(-20px); } .ligne-leave-to { opacity: 0; transform: translateX(20px); }

.cart-foot { padding: 10px 16px 6px; background: var(--surface); border-top: 1px solid var(--border); display: flex; flex-direction: column; gap: 6px; flex: none; }
.remise { display: flex; align-items: center; gap: 8px; }
.remise label { font-size: 13px; color: var(--muted); }
.remise .input { width: 84px; padding: 5px 10px; }
.cart-foot .sum { display: flex; justify-content: space-between; font-size: 13px; color: var(--muted); }
.cart-foot .sum.total { font-size: 18px; color: var(--text); align-items: baseline; }
.cart-foot .sum.total small { font-size: 12px; color: var(--muted); margin-left: 6px; } .cart-foot .sum.total b { font-size: 20px; }
.sum { display: flex; justify-content: space-between; }
.chip { flex: none; border: 1px solid var(--border); background: var(--surface); color: var(--text); padding: 8px 16px; border-radius: 999px; font: inherit; font-weight: 600; font-size: 14px; cursor: pointer; transition: all .15s; }
.chip:hover { border-color: var(--primary); }
.chip.on { background: var(--primary); border-color: var(--primary); color: #fff; }
.pay-btn { display: flex; justify-content: space-between; align-items: center; border: 0; padding: 18px 20px; font: inherit; font-size: 22px; font-weight: 600; color: #fff; cursor: pointer; flex: none;
  background: linear-gradient(180deg, var(--success), color-mix(in srgb, var(--success) 82%, #000)); transition: filter .15s, transform .1s; }
.pay-btn b { font-size: 24px; } .pay-btn:hover:not(:disabled) { filter: brightness(1.08); } .pay-btn:active:not(:disabled) { transform: scale(.99); }
.pay-btn:disabled { background: color-mix(in srgb, var(--success) 35%, var(--surface-2)); cursor: not-allowed; }
.t-actions { display: grid; grid-template-columns: repeat(5, 1fr); background: var(--surface); border-top: 1px solid var(--border); flex: none; }
.t-actions button { border: 0; background: none; padding: 10px 2px 8px; display: flex; flex-direction: column; align-items: center; gap: 4px; font: inherit; font-size: 12.5px; color: var(--primary); cursor: pointer; position: relative; }
.t-actions button + button { border-left: 1px solid var(--border); }
.t-actions button:hover { background: var(--primary-soft); } .t-actions .danger { color: var(--danger); } .t-actions .danger:hover { background: var(--danger-soft); }
.t-actions .n { font-style: normal; margin-left: 4px; background: var(--primary); color: #fff; border-radius: 99px; padding: 0 6px; font-size: 11px; font-weight: 700; }

.catalogue { display: flex; flex-direction: column; min-width: 0; min-height: 0; }
.t-search { background: color-mix(in srgb, var(--primary) 88%, #000); }
.t-search .search { flex: 1; display: flex; align-items: center; gap: 10px; min-width: 0; }
.t-search .search input { flex: 1; min-width: 0; border: 0; outline: 0; background: transparent; color: inherit; font: inherit; font-size: 16px; }
.t-search .search input::placeholder { color: color-mix(in srgb, currentColor 65%, transparent); }
.t-search .scan { width: 56px; }
.t-user { font-weight: 600; white-space: nowrap; }
.cats { display: flex; overflow-x: auto; flex: none; background: var(--surface-2); scrollbar-width: none; }
.cat-tile { position: relative; flex: none; width: 112px; height: 84px; border: 0; padding: 0 6px 8px; display: flex; align-items: flex-end; justify-content: center; color: #fff; font: inherit; font-weight: 600; font-size: 14px; cursor: pointer; overflow: hidden;
  background: linear-gradient(145deg, var(--c), color-mix(in srgb, var(--c) 55%, #000)); border-right: 1px solid rgba(255,255,255,.7); }
.cat-tile img { position: absolute; inset: 0; width: 100%; height: 100%; object-fit: cover; transition: transform .4s var(--ease); }
.cat-tile::before { content: ''; position: absolute; inset: 0; z-index: 1; background: linear-gradient(transparent 30%, rgba(0,0,0,.6)); }
.cat-tile span { position: relative; z-index: 2; text-shadow: 0 1px 6px rgba(0,0,0,.5); line-height: 1.2; }
.cat-tile small { position: absolute; z-index: 2; top: 6px; right: 6px; min-width: 22px; padding: 1px 6px; border-radius: 99px; background: rgba(0,0,0,.45); font-size: 11px; font-weight: 700; }
.cat-tile:hover img { transform: scale(1.08); }
.cat-tile:not(.on) { filter: saturate(.75) brightness(.92); }
.cat-tile.on::after { content: ''; position: absolute; left: 50%; bottom: 0; z-index: 3; transform: translateX(-50%); border: 8px solid transparent; border-bottom-color: var(--bg); }
.zone-prod { flex: 1; overflow-y: auto; padding: 16px; }
.grid-prod { display: grid; grid-template-columns: repeat(auto-fill, minmax(158px, 1fr)); gap: 12px; }
.prod { position: relative; display: flex; flex-direction: column; padding: 0; border: 1px solid var(--border); border-radius: 14px; overflow: hidden; background: var(--surface); color: var(--text); font: inherit; text-align: left; cursor: pointer;
  box-shadow: 0 1px 2px rgba(0,0,0,.05); transition: transform .15s var(--ease), box-shadow .15s, border-color .15s; }
.visuel { position: relative; aspect-ratio: 4 / 3; display: grid; place-items: center; background: #fff; border-bottom: 1px solid var(--border); overflow: hidden; }
.visuel img { width: 100%; height: 100%; object-fit: contain; padding: 6px; transition: transform .3s var(--ease); }
.mono { width: 100%; height: 100%; display: grid; place-items: center; color: color-mix(in srgb, var(--c) 70%, #fff);
  background: linear-gradient(145deg, color-mix(in srgb, var(--c) 10%, #fff), color-mix(in srgb, var(--c) 22%, #fff)); }
.infos { flex: 1; display: flex; flex-direction: column; gap: 6px; padding: 8px 10px 10px; border-top: 3px solid var(--c); }
.prod .nom { font-size: 13.5px; font-weight: 600; line-height: 1.25; min-height: 2.5em; display: -webkit-box; -webkit-line-clamp: 2; -webkit-box-orient: vertical; overflow: hidden; overflow-wrap: anywhere; }
.bas { margin-top: auto; display: flex; align-items: center; justify-content: space-between; gap: 6px; flex-wrap: wrap; }
.prod .price { font-size: 15px; font-weight: 800; color: var(--primary); white-space: nowrap; }
.stk { font-size: 11px; padding: 2px 7px; border-radius: 99px; background: var(--success-soft); color: var(--success); font-weight: 700; white-space: nowrap; }
.stk.low { background: var(--warning-soft); color: var(--warning); } .stk.svc { background: color-mix(in srgb, #7048e8 14%, transparent); color: #7048e8; }
.bandeau { position: absolute; left: 0; right: 0; bottom: 0; padding: 4px; background: color-mix(in srgb, var(--danger) 88%, transparent); color: #fff; font-size: 12px; font-weight: 800; text-align: center; letter-spacing: .06em; text-transform: uppercase; }
.in-cart { position: absolute; top: 8px; right: 8px; min-width: 32px; height: 32px; padding: 0 9px; border-radius: 99px; background: var(--success); color: #fff; font-weight: 800; font-size: 15px; display: grid; place-items: center; box-shadow: 0 4px 12px rgba(0,0,0,.25); animation: pop .25s var(--ease); }
.prod:hover:not(:disabled) { transform: translateY(-2px); border-color: color-mix(in srgb, var(--primary) 45%, var(--border)); box-shadow: 0 10px 22px color-mix(in srgb, var(--primary) 18%, transparent); }
.prod:hover:not(:disabled) .visuel img { transform: scale(1.05); }
.prod:active:not(:disabled) { transform: scale(.97); }
.prod:focus-visible { outline: 3px solid var(--primary); outline-offset: 2px; }
.prod.choisi { border-color: var(--success); box-shadow: 0 0 0 2px var(--success); }
.prod.out .visuel img, .prod.out .mono { filter: grayscale(1); opacity: .45; }
.prod.out .infos { opacity: .6; }
.prod:disabled { cursor: not-allowed; }
@media (max-width: 560px) { .grid-prod { grid-template-columns: repeat(auto-fill, minmax(132px, 1fr)); gap: 10px; } .zone-prod { padding: 10px; } }

.drawer-wrap { position: fixed; inset: 0; z-index: 60; background: rgba(20, 12, 40, .5); }
.drawer { width: min(300px, 86vw); height: 100%; background: var(--surface); box-shadow: var(--shadow-lg); display: flex; flex-direction: column; padding: 0 0 12px; }
.d-head { background: var(--primary); color: var(--primary-text); padding: 22px 20px; display: flex; flex-direction: column; gap: 2px; font-size: 20px; } .d-head span { font-size: 13px; opacity: .85; }
.drawer a, .drawer button { display: flex; align-items: center; gap: 12px; padding: 15px 20px; border: 0; background: none; font: inherit; font-size: 16px; color: var(--text); text-decoration: none; cursor: pointer; text-align: left; }
.drawer a:hover, .drawer button:hover { background: var(--primary-soft); } .drawer button:last-child { margin-top: auto; color: var(--danger); }
.drawer-enter-active, .drawer-leave-active { transition: background .25s; } .drawer-enter-active .drawer, .drawer-leave-active .drawer { transition: transform .3s var(--ease); }
.drawer-enter-from, .drawer-leave-to { background: transparent; } .drawer-enter-from .drawer, .drawer-leave-to .drawer { transform: translateX(-100%); }

.due { display: flex; justify-content: space-between; align-items: baseline; padding: 14px 16px; border-radius: 16px; background: var(--surface-2); margin: 0 0 14px; }
.due b { font-size: 28px; }
.modes { display: flex; flex-wrap: wrap; gap: 8px; margin-bottom: 12px; }
.pay-line { padding: 12px; border: 1px solid var(--border); border-radius: 16px; margin-bottom: 10px; display: flex; flex-direction: column; gap: 8px; }
.pay-line .head { display: flex; justify-content: space-between; align-items: center; }
.bills { display: flex; flex-wrap: wrap; gap: 6px; }
.bills .chip { padding: 6px 12px; font-size: 13px; }
.recap { margin-top: 10px; display: flex; flex-direction: column; gap: 6px; }
.recap .change { font-size: 20px; color: var(--success); }
.recap .credit { font-size: 18px; color: var(--danger); }
.warn { margin: 0; color: var(--danger); font-size: 13px; }
.small { font-size: 13px; margin: 0; }

.ticket-scroll { padding: 4px; background: var(--surface-2); border-radius: 16px; }
.change-big { margin: 0 0 12px; padding: 12px 16px; border-radius: 14px; background: var(--success-soft); font-size: 24px; font-weight: 800; color: var(--success); text-align: center; }
.count { display: flex; flex-direction: column; gap: 12px; margin-top: 18px; padding-top: 16px; border-top: 2px solid var(--border); }
.ecart { padding: 10px 14px; border-radius: 12px; font-weight: 700; }
.ecart.ok { background: color-mix(in srgb, var(--success) 14%, transparent); color: var(--success); }
.ecart.ko { background: color-mix(in srgb, var(--danger) 12%, transparent); color: var(--danger); }

@media (max-width: 860px) {
  .pos-page, .pos-page.kiosque { height: auto; position: static; }
  .pos-page.kiosque { position: fixed; inset: 0; overflow-y: auto; }
  .terminal { grid-template-columns: 1fr; height: auto; }
  .catalogue { order: -1; } .cart { border-right: 0; } .lines { max-height: 40vh; }
  .zone-prod { overflow: visible; }
}
@media (prefers-reduced-motion: reduce) { .prod, .visuel img, .cat-tile img, .ligne-enter-active, .ligne-leave-active { transition: none; } .in-cart { animation: none; } }
.caisse-fixe { display: flex; align-items: center; gap: 8px; padding: 11px 14px; border-radius: 14px; border: 1px solid var(--border); background: var(--surface-2); }
.caisse-fixe .muted { margin-left: auto; font-size: 13px; }
</style>
