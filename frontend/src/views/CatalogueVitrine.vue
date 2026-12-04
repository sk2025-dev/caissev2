<script setup>
// Vitrine publique ouverte par le QR code : en-tête de la boutique, colonne des catégories et filtres (prix, marques),
// recherche, tri, grille ou liste paginée, favoris et panier (commande WhatsApp). Sur téléphone, les filtres passent dans un panneau.
import { ref, reactive, computed, watch, onMounted } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { catalogueImageUrl } from '../api'
import { money } from '../format'
import { logoUrl } from '../theme'
import { vitrine, chargerVitrine, favoris, lignesSelection } from '../catalogue'
import Icon from '../components/Icon.vue'
import CarteCatalogue from '../components/CarteCatalogue.vue'
import SelectionCatalogue from '../components/SelectionCatalogue.vue'

const route = useRoute()
const router = useRouter()
const AUTRES = 0   // produits sans catégorie
const PAR_PAGE = 24
const f = reactive({ q: '', cats: route.query.cat ? [Number(route.query.cat)] : [], min: '', max: '', dispo: false, nouveau: false, favoris: false, marques: [], origines: [], note: 0, tri: 'nom' })
const panneau = ref(false)
const panier = ref(null)
const haut = ref(null)
const ruban = ref(null)
const affichage = ref(lireAffichage())
function lireAffichage() { try { return localStorage.getItem('catalogue.affichage') === 'liste' ? 'liste' : 'grille' } catch { return 'grille' } }
watch(affichage, (v) => { try { localStorage.setItem('catalogue.affichage', v) } catch { /* navigation privée */ } })
onMounted(() => { chargerVitrine(); document.title = 'Catalogue' })

const d = computed(() => vitrine.data)
const r = computed(() => d.value?.reglages || {})
const commande = computed(() => !!r.value.whatsapp)
const tous = computed(() => d.value?.produits || [])
const telephone = computed(() => (d.value?.entreprise.telephone || '').replace(/[^\d+]/g, ''))
const nbFavoris = computed(() => tous.value.filter((p) => favoris[p.id]).length)
const nbPanier = computed(() => lignesSelection(tous.value).reduce((s, l) => s + l.q, 0))

/* ---- Catégories (avec « Autres » pour les produits sans catégorie) ---- */
const categories = computed(() => {
  if (!d.value) return []
  const l = d.value.categories.map((c) => ({ ...c, n: tous.value.filter((p) => p.idcat === c.id).length }))
  const sans = tous.value.filter((p) => p.idcat === null).length
  return sans ? [...l, { id: AUTRES, nom: 'Autres', couleur: '', image: '', n: sans }] : l
})
const catDe = (p) => p.idcat ?? AUTRES
const nomCat = (id) => categories.value.find((c) => c.id === id)?.nom || ''
function choisirCat(id) {
  f.cats = id === null ? [] : [id]
  f.favoris = false
  haut.value?.scrollIntoView({ behavior: 'smooth', block: 'start' })
}
watch(() => f.cats.join(','), () => router.replace({ query: { ...route.query, cat: f.cats.length === 1 ? String(f.cats[0]) : undefined } }))
// Lien vers une catégorie ouvert alors que la vitrine est déjà affichée (même page, autre ?cat=)
watch(() => route.query.cat, (v) => { const id = v ? Number(v) : null; if ((f.cats.length === 1 ? f.cats[0] : null) !== id) f.cats = id === null ? [] : [id] })
const defiler = (sens) => ruban.value?.scrollBy({ left: sens * 320, behavior: 'smooth' })

/* ---- Filtrage : chaque filtre peut être ignoré pour compter les choix de sa propre rubrique (facettes) ---- */
const sansAccent = (t) => (t || '').normalize('NFD').replace(/[̀-ͯ]/g, '').toLowerCase()
function passe(p, sauf = '') {
  const m = sansAccent(f.q.trim())
  if (m && !sansAccent(`${p.nom} ${p.marque} ${p.origine} ${nomCat(catDe(p))}`).includes(m)) return false
  if (sauf !== 'cats' && f.cats.length && !f.cats.includes(catDe(p))) return false
  if (sauf !== 'prix' && p.prix != null && ((f.min !== '' && p.prix < Number(f.min)) || (f.max !== '' && p.prix > Number(f.max)))) return false
  if (f.dispo && p.dispo === 'rupture') return false
  if (f.nouveau && !p.nouveau) return false
  if (f.favoris && !favoris[p.id]) return false
  if (sauf !== 'marques' && f.marques.length && !f.marques.includes(p.marque)) return false
  if (sauf !== 'origines' && f.origines.length && !f.origines.includes(p.origine)) return false
  if (sauf !== 'note' && f.note && (p.note || 0) < f.note) return false
  return true
}
const TRIS = { nom: 'Nom (A → Z)', prix_asc: 'Prix croissant', prix_desc: 'Prix décroissant', note: 'Mieux notés', nouveautes: 'Nouveautés' }
const tris = computed(() => Object.entries(TRIS).filter(([k]) => (!k.startsWith('prix') || r.value.prix) && (k !== 'note' || r.value.avis)))
const resultats = computed(() => {
  const l = tous.value.filter((p) => passe(p))
  const par = { prix_asc: (a, b) => a.prix - b.prix, prix_desc: (a, b) => b.prix - a.prix, note: (a, b) => (b.note || 0) - (a.note || 0) || b.nb_avis - a.nb_avis, nouveautes: (a, b) => String(b.ajout || '').localeCompare(String(a.ajout || '')) }[f.tri]
  return par ? [...l].sort(par) : l
})
const facette = (cle, rubrique) => {
  const n = {}
  for (const p of tous.value) if (p[cle] && passe(p, rubrique)) n[p[cle]] = (n[p[cle]] || 0) + 1
  return Object.entries(n).sort((a, b) => a[0].localeCompare(b[0], 'fr')).map(([v, c]) => ({ v, c }))
}
// Marques, plus « Autres » pour les produits sans marque (dès qu'au moins une marque existe)
const marques = computed(() => {
  const l = facette('marque', 'marques')
  const sans = tous.value.filter((p) => !p.marque && passe(p, 'marques')).length
  return l.length && sans ? [...l, { v: '', c: sans }] : l
})
const libMarque = (v) => v || 'Autres'
const origines = computed(() => facette('origine', 'origines'))
const nbCat = (id) => tous.value.filter((p) => catDe(p) === id && passe(p, 'cats')).length
const nbNote = (n) => tous.value.filter((p) => (p.note || 0) >= n && passe(p, 'note')).length

/* ---- Prix : tranches calculées sur le catalogue (montants ronds) et curseur de la colonne ---- */
const rond = (v) => { if (v < 100) return Math.round(v); const k = 10 ** (Math.floor(Math.log10(v)) - 1); return Math.round(v / k) * k }
const tranches = computed(() => {
  const prix = tous.value.map((p) => p.prix).filter((v) => v != null).sort((a, b) => a - b)
  if (prix.length < 4) return []
  const b = [...new Set([0.25, 0.5, 0.75].map((q) => rond(prix[Math.floor(q * (prix.length - 1))])))].filter((v) => v > 0)
  return [...b.map((v, i) => ({ min: i ? b[i - 1] : '', max: v })), { min: b[b.length - 1], max: '' }]
})
const libTranche = (t) => (t.min === '' ? `Moins de ${money(t.max)}` : t.max === '' ? `Plus de ${money(t.min)}` : `${money(t.min)} – ${money(t.max)}`)
const trancheActive = (t) => String(f.min) === String(t.min) && String(f.max) === String(t.max)
function choisirTranche(t) { if (trancheActive(t)) { f.min = ''; f.max = '' } else { f.min = t.min; f.max = t.max } }
const basculer = (liste, v) => { const i = liste.indexOf(v); if (i >= 0) liste.splice(i, 1); else liste.push(v) }
// Borne haute du curseur : le prix le plus élevé, arrondi au-dessus
const plafond = computed(() => {
  const m = Math.max(0, ...tous.value.map((p) => p.prix || 0))
  if (!m) return 0
  const k = 10 ** Math.max(0, Math.floor(Math.log10(m)) - 1)
  return Math.ceil(m / k) * k
})
const pasPrix = computed(() => (plafond.value >= 20000 ? 500 : plafond.value >= 2000 ? 50 : 1))

/* ---- Colonne de filtres : prix et marques préparés puis appliqués (« Appliquer les filtres ») ---- */
const brouillon = reactive({ min: 0, max: 0, marques: [] })
const toutesMarques = ref(false)
function synchroniser() {
  brouillon.min = f.min === '' ? 0 : Number(f.min)
  brouillon.max = f.max === '' ? plafond.value : Number(f.max)
  brouillon.marques = [...f.marques]
}
watch([() => f.min, () => f.max, () => f.marques.join('|'), plafond], synchroniser, { immediate: true })
function curseur(borne, valeur) {
  const v = Number(valeur) || 0
  if (borne === 'min') { brouillon.min = Math.min(v, brouillon.max) } else { brouillon.max = Math.max(v, brouillon.min) }
}
const pct = (v) => (plafond.value ? Math.min(100, Math.max(0, (Number(v) || 0) / plafond.value * 100)) : 0)
const aAppliquer = computed(() => Number(brouillon.min) !== (f.min === '' ? 0 : Number(f.min)) || Number(brouillon.max) !== (f.max === '' ? plafond.value : Number(f.max)) || brouillon.marques.join('|') !== f.marques.join('|'))
function appliquer() {
  const min = Math.max(0, Number(brouillon.min) || 0)
  const max = Math.max(min, Number(brouillon.max) || 0)
  f.min = min > 0 ? min : ''
  f.max = max > 0 && max < plafond.value ? max : ''
  f.marques = [...brouillon.marques]
  haut.value?.scrollIntoView({ behavior: 'smooth', block: 'start' })
}

/* ---- Filtres actifs : pastilles retirables ---- */
const actifs = computed(() => {
  const l = []
  if (f.cats.length > 1) l.push({ k: 'cats', t: f.cats.map(nomCat).join(', '), x: () => { f.cats = [] } })
  if (f.min !== '' || f.max !== '') l.push({ k: 'prix', t: f.min !== '' && f.max !== '' ? `${money(f.min)} – ${money(f.max)}` : f.min !== '' ? `Dès ${money(f.min)}` : `Jusqu'à ${money(f.max)}`, x: () => { f.min = ''; f.max = '' } })
  if (f.favoris) l.push({ k: 'favoris', t: 'Mes favoris', x: () => { f.favoris = false } })
  if (f.dispo) l.push({ k: 'dispo', t: 'Disponibles', x: () => { f.dispo = false } })
  if (f.nouveau) l.push({ k: 'nouveau', t: 'Nouveautés', x: () => { f.nouveau = false } })
  for (const m of f.marques) l.push({ k: 'm' + m, t: libMarque(m), x: () => basculer(f.marques, m) })
  for (const o of f.origines) l.push({ k: 'o' + o, t: `Origine : ${o}`, x: () => basculer(f.origines, o) })
  if (f.note) l.push({ k: 'note', t: `${f.note}★ et plus`, x: () => { f.note = 0 } })
  return l
})
const nbFiltres = computed(() => actifs.value.filter((a) => a.k !== 'cats').length)
function toutEffacer() { Object.assign(f, { q: '', cats: [], min: '', max: '', dispo: false, nouveau: false, favoris: false, marques: [], origines: [], note: 0 }) }
function voirFavoris() { f.favoris = !f.favoris; haut.value?.scrollIntoView({ behavior: 'smooth', block: 'start' }) }
function rechercher(e) { e.target.querySelector('input')?.blur(); haut.value?.scrollIntoView({ behavior: 'smooth', block: 'start' }) }

/* ---- Titre et pagination ---- */
const titre = computed(() => (f.favoris ? 'Mes favoris' : f.cats.length === 1 ? nomCat(f.cats[0]) : f.q.trim() ? `Résultats pour « ${f.q.trim()} »` : 'Tous les produits'))
const page = ref(1)
const nbPages = computed(() => Math.max(1, Math.ceil(resultats.value.length / PAR_PAGE)))
const visibles = computed(() => resultats.value.slice((page.value - 1) * PAR_PAGE, page.value * PAR_PAGE))
const debut = computed(() => (resultats.value.length ? (page.value - 1) * PAR_PAGE + 1 : 0))
const fin = computed(() => Math.min(page.value * PAR_PAGE, resultats.value.length))
watch(() => [f.q, f.cats.join(), f.min, f.max, f.dispo, f.nouveau, f.favoris, f.marques.join('|'), f.origines.join('|'), f.note, f.tri], () => { page.value = 1 })
watch(nbPages, (n) => { if (page.value > n) page.value = n })
// Numéros affichés : premier, dernier, page courante et ses voisines ; « … » pour les trous
const numeros = computed(() => {
  const n = nbPages.value, c = page.value
  const garder = new Set([1, n, c - 1, c, c + 1, ...(c <= 3 ? [2, 3] : []), ...(c >= n - 2 ? [n - 1, n - 2] : [])].filter((x) => x >= 1 && x <= n))
  const l = [...garder].sort((a, b) => a - b)
  return l.flatMap((x, i) => (i && x - l[i - 1] > 1 ? [`…${x}`, x] : [x]))
})
function allerPage(n) { page.value = Math.min(nbPages.value, Math.max(1, n)); haut.value?.scrollIntoView({ behavior: 'smooth', block: 'start' }) }
</script>

<template>
  <div class="vitrine">
    <!-- ===== En-tête de la boutique ===== -->
    <header class="entete">
      <div class="entete-in">
        <span v-if="d?.entreprise.logo" class="logo"><img :src="logoUrl" alt="" /></span>
        <span v-if="d?.entreprise.logo" class="sep" />
        <div class="titre">
          <h1>{{ d?.entreprise.nom || 'Notre catalogue' }}</h1>
          <p v-if="r.message">{{ r.message }}</p>
          <p v-else-if="d">Découvrez nos {{ tous.length }} produits et services</p>
        </div>
        <div v-if="d" class="actions-entete">
          <span v-if="d.entreprise.adresse" class="pill adresse"><Icon name="pin" :size="18" /> {{ d.entreprise.adresse }}</span>
          <a v-if="telephone" class="pill" :href="`tel:${telephone}`"><Icon name="phone" :size="18" /><span>Appeler</span></a>
          <button class="rond" :class="{ on: f.favoris }" :aria-label="`Mes favoris (${nbFavoris})`" :aria-pressed="f.favoris" @click="voirFavoris">
            <Icon name="heart" :size="22" /><span v-if="nbFavoris" class="n">{{ nbFavoris }}</span>
          </button>
          <button v-if="commande" class="rond" :aria-label="`Mon panier (${nbPanier})`" @click="panier?.ouvrir()">
            <Icon name="cart" :size="22" /><span v-if="nbPanier" class="n">{{ nbPanier }}</span>
          </button>
        </div>
      </div>
    </header>

    <div v-if="vitrine.erreur" class="page seule"><div class="principal etat"><Icon name="inbox" :size="44" /><h2>Catalogue indisponible</h2><p class="muted">{{ vitrine.erreur }}</p></div></div>
    <div v-else-if="!d" class="page seule"><div class="principal"><div class="grille"><div v-for="n in 10" :key="n" class="skeleton" style="aspect-ratio:3/4;border-radius:18px" /></div></div></div>

    <div v-else class="page">
      <!-- ===== Colonne : catégories et filtres (ordinateur) ===== -->
      <aside class="colonne" aria-label="Catégories et filtres">
        <section v-if="categories.length" class="bloc">
          <h2 class="bandeau"><Icon name="list" :size="20" /> Catégories</h2>
          <nav class="liste-cats">
            <button :class="{ on: !f.cats.length && !f.favoris }" @click="choisirCat(null)"><span class="ic"><Icon name="grid" :size="18" /></span><span class="lib">Tout</span><small>{{ tous.length }}</small></button>
            <button v-for="c in categories" :key="c.id" :class="{ on: f.cats.length === 1 && f.cats[0] === c.id && !f.favoris }" :style="c.couleur ? { '--c': c.couleur } : null" @click="choisirCat(c.id)">
              <span class="ic"><img v-if="c.image" :src="catalogueImageUrl(c.image, 'categories')" alt="" /><i v-else /></span><span class="lib">{{ c.nom }}</span><small>{{ c.n }}</small>
            </button>
          </nav>
        </section>

        <section class="bloc filtres">
          <h2><Icon name="sliders" :size="18" /> Filtrer les produits</h2>
          <div v-if="r.prix && plafond" class="rubrique">
            <h3>Prix ({{ d.entreprise.devise || 'FCFA' }})</h3>
            <div class="double" :style="{ '--a': pct(brouillon.min) + '%', '--b': pct(brouillon.max) + '%' }">
              <input type="range" min="0" :max="plafond" :step="pasPrix" :value="brouillon.min" aria-label="Prix minimum" @input="curseur('min', $event.target.value)" />
              <input type="range" min="0" :max="plafond" :step="pasPrix" :value="brouillon.max" aria-label="Prix maximum" @input="curseur('max', $event.target.value)" />
            </div>
            <div class="bornes-prix">
              <input v-model.number="brouillon.min" type="number" min="0" :max="plafond" class="input" inputmode="numeric" aria-label="Prix minimum" />
              <input v-model.number="brouillon.max" type="number" min="0" :max="plafond" class="input" inputmode="numeric" aria-label="Prix maximum" />
            </div>
          </div>
          <div v-if="marques.length" class="rubrique">
            <h3>Marque</h3>
            <label v-for="m in (toutesMarques ? marques : marques.slice(0, 6))" :key="m.v" class="case-a-cocher"><input type="checkbox" :checked="brouillon.marques.includes(m.v)" @change="basculer(brouillon.marques, m.v)" /><span>{{ libMarque(m.v) }} <small>({{ m.c }})</small></span></label>
            <button v-if="marques.length > 6" class="plus-marques" @click="toutesMarques = !toutesMarques">{{ toutesMarques ? 'Voir moins' : `Voir les ${marques.length} marques` }}</button>
          </div>
          <button class="btn-plein" :class="{ attente: aAppliquer }" @click="appliquer"><Icon name="sliders" :size="17" /> Appliquer les filtres</button>
          <button class="btn-doux" :disabled="!actifs.length && !f.cats.length && !f.q && !aAppliquer" @click="toutEffacer(); synchroniser()"><Icon name="rotate-l" :size="16" /> Réinitialiser</button>
        </section>
      </aside>

      <!-- ===== Contenu : recherche, catégories, produits ===== -->
      <main class="principal">
        <div class="outils">
          <form class="recherche" role="search" @submit.prevent="rechercher">
            <Icon name="search" :size="19" />
            <input v-model="f.q" type="search" placeholder="Rechercher un produit, une marque, une catégorie…" aria-label="Rechercher" />
            <button type="submit" class="btn-plein"><Icon name="search" :size="17" /><span>Rechercher</span></button>
          </form>
          <button class="outil" :class="{ actif: nbFiltres }" @click="panneau = true"><Icon name="sliders" :size="18" /><span class="txt">Filtres</span><span v-if="nbFiltres" class="compte">{{ nbFiltres }}</span></button>
          <select v-model="f.tri" class="outil tri" aria-label="Trier"><option v-for="[k, l] in tris" :key="k" :value="k">{{ l }}</option></select>
          <div class="vues" role="group" aria-label="Affichage">
            <button :class="{ on: affichage === 'grille' }" aria-label="Affichage en grille" @click="affichage = 'grille'"><Icon name="grid" :size="19" /></button>
            <button :class="{ on: affichage === 'liste' }" aria-label="Affichage en liste" @click="affichage = 'liste'"><Icon name="list" :size="19" /></button>
          </div>
        </div>

        <div v-if="categories.length" class="ruban-cadre">
          <button class="fleche g" aria-label="Catégories précédentes" @click="defiler(-1)"><Icon name="chevL" :size="18" /></button>
          <nav ref="ruban" class="ruban" aria-label="Catégories">
            <button :class="{ on: !f.cats.length && !f.favoris }" @click="choisirCat(null)"><span class="ic"><Icon name="grid" :size="16" /></span>Tout <small>{{ tous.length }}</small></button>
            <button v-for="c in categories" :key="c.id" :class="{ on: f.cats.length === 1 && f.cats[0] === c.id && !f.favoris }" :style="c.couleur ? { '--c': c.couleur } : null" @click="choisirCat(c.id)">
              <span class="ic"><img v-if="c.image" :src="catalogueImageUrl(c.image, 'categories')" alt="" /><i v-else /></span>{{ c.nom }} <small>{{ c.n }}</small>
            </button>
          </nav>
          <button class="fleche d" aria-label="Catégories suivantes" @click="defiler(1)"><Icon name="chevR" :size="18" /></button>
        </div>

        <div ref="haut" class="entete-resultats">
          <h2><span class="carre"><Icon :name="f.favoris ? 'heart' : 'grid'" :size="18" /></span>{{ titre }} <small>({{ resultats.length }} produit{{ resultats.length > 1 ? 's' : '' }})</small></h2>
          <span v-if="resultats.length" class="muted">Affichage : {{ debut }} – {{ fin }} sur {{ resultats.length }}</span>
        </div>
        <div v-if="actifs.length" class="pastilles">
          <button v-for="a in actifs" :key="a.k" class="pastille" @click="a.x()">{{ a.t }} <Icon name="x" :size="13" /></button>
          <button class="effacer" @click="toutEffacer">Tout effacer</button>
        </div>

        <div v-if="!resultats.length" class="etat">
          <Icon :name="f.favoris ? 'heart' : 'search'" :size="40" />
          <p class="muted">{{ f.favoris && !nbFavoris ? 'Touchez le cœur d\'un produit pour le retrouver ici.' : 'Aucun produit ne correspond.' }}</p>
          <button v-if="actifs.length || f.q || f.cats.length" class="btn" @click="toutEffacer">Voir tous les produits</button>
        </div>
        <div v-else class="grille" :class="{ liste: affichage === 'liste' }">
          <CarteCatalogue v-for="(p, n) in visibles" :key="p.id" :p="p" :commande="commande" :liste="affichage === 'liste'" class="apparait" :style="{ '--i': Math.min(n, 12) }" />
        </div>

        <nav v-if="nbPages > 1" class="pagination" aria-label="Pages">
          <button class="pg large" :disabled="page === 1" @click="allerPage(page - 1)"><Icon name="back" :size="16" /> <span>Précédent</span></button>
          <template v-for="x in numeros" :key="x">
            <span v-if="typeof x === 'string'" class="pg trou">…</span>
            <button v-else class="pg" :class="{ on: x === page }" :aria-current="x === page ? 'page' : null" @click="allerPage(x)">{{ x }}</button>
          </template>
          <button class="pg large" :disabled="page === nbPages" @click="allerPage(page + 1)"><span>Suivant</span> <Icon name="chevR" :size="16" /></button>
        </nav>

        <footer class="pied">
          <b>{{ d.entreprise.nom }}</b>
          <span v-if="d.entreprise.adresse">{{ d.entreprise.adresse }}</span>
          <span>{{ [d.entreprise.telephone, d.entreprise.email, d.entreprise.site].filter(Boolean).join(' · ') }}</span>
          <small class="muted">Prix et disponibilités indicatifs, confirmés par la boutique à la commande.</small>
        </footer>
      </main>
      <SelectionCatalogue ref="panier" :produits="tous" :reglages="r" />

      <!-- ===== Panneau des filtres (tous les filtres ; seul accès aux filtres sur téléphone) ===== -->
      <Teleport to="body">
        <div v-if="panneau" class="overlay filtres-fond" @click.self="panneau = false" @keydown.esc="panneau = false">
          <aside class="panneau" role="dialog" aria-modal="true" aria-label="Filtres">
            <header><h2>Filtrer et trier</h2><button class="btn ghost icon" aria-label="Fermer" @click="panneau = false"><Icon name="x" /></button></header>
            <div class="corps">
              <section>
                <h3>Trier par</h3>
                <div class="choix"><button v-for="[k, l] in tris" :key="k" :class="{ on: f.tri === k }" @click="f.tri = k">{{ l }}</button></div>
              </section>
              <section v-if="categories.length">
                <h3>Catégories <small v-if="f.cats.length">{{ f.cats.length }} choisie{{ f.cats.length > 1 ? 's' : '' }}</small></h3>
                <label v-for="c in categories" :key="c.id" class="case-a-cocher"><input type="checkbox" :checked="f.cats.includes(c.id)" @change="basculer(f.cats, c.id)" /><span>{{ c.nom }}</span><small>{{ nbCat(c.id) }}</small></label>
              </section>
              <section v-if="r.prix">
                <h3>Prix</h3>
                <div v-if="tranches.length" class="choix"><button v-for="(t, n) in tranches" :key="n" :class="{ on: trancheActive(t) }" @click="choisirTranche(t)">{{ libTranche(t) }}</button></div>
                <div class="bornes">
                  <label><span>Min</span><input v-model="f.min" type="number" min="0" class="input" inputmode="numeric" placeholder="0" /></label>
                  <span class="muted">–</span>
                  <label><span>Max</span><input v-model="f.max" type="number" min="0" class="input" inputmode="numeric" placeholder="Sans limite" /></label>
                </div>
              </section>
              <section>
                <h3>Disponibilité</h3>
                <label v-if="r.dispo" class="toggle"><input v-model="f.dispo" type="checkbox" /><span class="sw" /> Uniquement les produits disponibles</label>
                <label class="toggle"><input v-model="f.nouveau" type="checkbox" /><span class="sw" /> Nouveautés (30 derniers jours)</label>
                <label class="toggle"><input v-model="f.favoris" type="checkbox" /><span class="sw" /> Mes favoris</label>
              </section>
              <section v-if="marques.length">
                <h3>Marques</h3>
                <label v-for="m in marques" :key="m.v" class="case-a-cocher"><input type="checkbox" :checked="f.marques.includes(m.v)" @change="basculer(f.marques, m.v)" /><span>{{ libMarque(m.v) }}</span><small>{{ m.c }}</small></label>
              </section>
              <section v-if="origines.length">
                <h3>Origine</h3>
                <label v-for="o in origines" :key="o.v" class="case-a-cocher"><input type="checkbox" :checked="f.origines.includes(o.v)" @change="basculer(f.origines, o.v)" /><span>{{ o.v }}</span><small>{{ o.c }}</small></label>
              </section>
              <section v-if="r.avis">
                <h3>Avis clients</h3>
                <div class="choix">
                  <button :class="{ on: !f.note }" @click="f.note = 0">Toutes les notes</button>
                  <button v-for="n in [4, 3]" :key="n" :class="{ on: f.note === n }" @click="f.note = f.note === n ? 0 : n"><span class="stars">{{ '★'.repeat(n) }}</span> et plus · {{ nbNote(n) }}</button>
                </div>
              </section>
            </div>
            <footer>
              <button class="btn" :disabled="!actifs.length && !f.cats.length && f.tri === 'nom'" @click="toutEffacer(); f.tri = 'nom'">Tout effacer</button>
              <button class="btn primary" @click="panneau = false">Voir {{ resultats.length }} produit{{ resultats.length > 1 ? 's' : '' }}</button>
            </footer>
          </aside>
        </div>
      </Teleport>
    </div>
  </div>
</template>

<style scoped>
.vitrine { min-height: 100vh; background: var(--bg); }

/* ---- En-tête ---- */
.entete { color: #fff; padding: 22px 24px 74px; background: radial-gradient(120% 140% at 0% 0%, color-mix(in srgb, var(--primary) 70%, #000) 0%, var(--primary) 45%, var(--primary-2) 100%); }
.entete-in { max-width: 1480px; margin: 0 auto; display: flex; align-items: center; gap: 22px; }
.logo { width: 116px; height: 88px; flex: none; display: grid; place-items: center; padding: 8px; border-radius: 20px; background: #fff; box-shadow: 0 10px 26px rgba(0, 0, 0, .18); }
.logo img { max-width: 100%; max-height: 100%; object-fit: contain; }
.sep { width: 1.5px; height: 58px; background: rgba(255, 255, 255, .35); flex: none; }
.titre { flex: 1; min-width: 0; }
.titre h1 { margin: 0; font-size: clamp(22px, 3vw, 36px); line-height: 1.1; letter-spacing: -.01em; }
.titre p { margin: 6px 0 0; opacity: .9; font-size: clamp(14px, 1.4vw, 18px); }
.actions-entete { display: flex; align-items: center; gap: 12px; flex: none; }
.pill { display: inline-flex; align-items: center; gap: 8px; padding: 11px 18px; border-radius: 999px; border: 1.5px solid rgba(255, 255, 255, .35); background: rgba(255, 255, 255, .12); color: #fff; font-weight: 700; font-size: 15px; text-decoration: none; white-space: nowrap; }
a.pill:hover { background: rgba(255, 255, 255, .22); }
.adresse { max-width: 380px; overflow: hidden; text-overflow: ellipsis; font-weight: 600; }
.rond { position: relative; width: 54px; height: 54px; border-radius: 50%; border: 1.5px solid rgba(255, 255, 255, .35); background: rgba(255, 255, 255, .12); color: #fff; display: grid; place-items: center; cursor: pointer; transition: background .15s; }
.rond:hover, .rond.on { background: rgba(255, 255, 255, .25); }
.rond.on :deep(path) { fill: currentColor; }
.rond .n { position: absolute; top: -3px; right: -3px; min-width: 22px; height: 22px; padding: 0 6px; border-radius: 999px; background: #fff; color: var(--primary); font-size: 12.5px; font-weight: 800; display: grid; place-items: center; box-shadow: 0 2px 6px rgba(0, 0, 0, .2); }
@media (max-width: 1180px) { .adresse { display: none; } }
@media (max-width: 760px) {
  .entete { padding: 14px 14px 52px; }
  .entete-in { flex-wrap: wrap; gap: 12px; }
  .logo { width: 64px; height: 56px; border-radius: 14px; padding: 5px; }
  .sep { display: none; }
  .titre { flex-basis: calc(100% - 80px); }
  .actions-entete { width: 100%; justify-content: flex-end; gap: 8px; }
  .pill { padding: 8px 14px; font-size: 14px; }
  .rond { width: 44px; height: 44px; }
}

/* ---- Page : colonne + contenu, posés sur l'en-tête ---- */
.page { max-width: 1480px; margin: -54px auto 0; padding: 0 16px 110px; display: grid; grid-template-columns: 300px minmax(0, 1fr); gap: 16px; align-items: start; position: relative; }
.page.seule { grid-template-columns: minmax(0, 1fr); }
.colonne { position: sticky; top: 12px; display: flex; flex-direction: column; gap: 14px; max-height: calc(100vh - 24px); overflow-y: auto; scrollbar-width: thin; border-radius: 22px; }
.bloc { background: var(--surface); border-radius: 22px; box-shadow: 0 10px 30px rgba(30, 10, 40, .08); overflow: hidden; }
.principal { background: var(--surface); border-radius: 24px; padding: 16px 18px 8px; box-shadow: 0 10px 30px rgba(30, 10, 40, .08); min-width: 0; }
@media (max-width: 1023px) { .page { grid-template-columns: minmax(0, 1fr); margin-top: -36px; padding: 0 10px 110px; } .colonne { display: none; } .principal { padding: 12px 12px 6px; border-radius: 20px; } }

/* Catégories de la colonne */
.bandeau { display: flex; align-items: center; gap: 10px; margin: 0; padding: 16px 20px; font-size: 18px; color: #fff; background: linear-gradient(135deg, color-mix(in srgb, var(--primary) 85%, #000), var(--primary)); }
.liste-cats { display: flex; flex-direction: column; padding: 8px; }
.liste-cats button { --c: var(--primary); display: flex; align-items: center; gap: 12px; padding: 9px 12px; border: 0; border-radius: 12px; background: none; color: var(--text); font: inherit; font-size: 15px; text-align: left; cursor: pointer; }
.liste-cats button:hover { background: var(--surface-2); }
.liste-cats button.on { background: var(--primary-soft); font-weight: 800; }
.liste-cats .lib { flex: 1; min-width: 0; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
.liste-cats small { min-width: 32px; padding: 2px 8px; border-radius: 999px; background: var(--surface-2); color: var(--muted); font-weight: 700; font-size: 12.5px; text-align: center; }
.liste-cats button.on small { background: color-mix(in srgb, var(--primary) 22%, var(--surface)); color: var(--primary); }
.ic { --c: var(--primary); width: 30px; height: 30px; flex: none; border-radius: 9px; overflow: hidden; display: grid; place-items: center; color: var(--primary); background: color-mix(in srgb, var(--c) 14%, var(--surface)); }
.ic img { width: 100%; height: 100%; object-fit: cover; }
.ic i { width: 11px; height: 11px; border-radius: 50%; background: var(--c); }

/* Filtres de la colonne */
.filtres { padding: 16px 18px 18px; display: flex; flex-direction: column; gap: 10px; }
.filtres h2 { display: flex; align-items: center; gap: 8px; margin: 0 0 2px; font-size: 17px; }
.filtres h2 svg { color: var(--primary); }
.rubrique { display: flex; flex-direction: column; gap: 8px; padding: 6px 0 10px; border-bottom: 1px solid var(--border); }
.rubrique h3 { margin: 0; font-size: 15px; }
.double { position: relative; height: 28px; }
.double::before { content: ''; position: absolute; left: 0; right: 0; top: 12px; height: 5px; border-radius: 99px; background: linear-gradient(90deg, var(--border) var(--a), var(--primary) var(--a), var(--primary) var(--b), var(--border) var(--b)); }
.double input { position: absolute; inset: 0; width: 100%; margin: 0; background: none; pointer-events: none; -webkit-appearance: none; appearance: none; }
.double input::-webkit-slider-thumb { pointer-events: auto; -webkit-appearance: none; width: 22px; height: 22px; border-radius: 50%; background: var(--primary); border: 3px solid #fff; box-shadow: 0 2px 8px rgba(0, 0, 0, .25); cursor: grab; }
.double input::-moz-range-thumb { pointer-events: auto; width: 18px; height: 18px; border-radius: 50%; background: var(--primary); border: 3px solid #fff; box-shadow: 0 2px 8px rgba(0, 0, 0, .25); cursor: grab; }
.double input::-moz-range-track { background: none; }
.bornes-prix { display: flex; justify-content: space-between; gap: 10px; }
.bornes-prix .input { width: 46%; padding: 8px 12px; border-radius: 12px; text-align: center; }
.case-a-cocher { display: flex; align-items: center; gap: 10px; padding: 3px 0; cursor: pointer; }
.case-a-cocher input { width: 18px; height: 18px; accent-color: var(--primary); flex: none; }
.case-a-cocher span { flex: 1; }
.case-a-cocher small { color: var(--muted); }
.plus-marques { align-self: flex-start; border: 0; background: none; padding: 0; color: var(--primary); font: inherit; font-weight: 700; font-size: 13.5px; cursor: pointer; }
.btn-plein { display: inline-flex; align-items: center; justify-content: center; gap: 8px; padding: 12px 18px; border: 0; border-radius: 14px; background: linear-gradient(135deg, var(--primary), color-mix(in srgb, var(--primary) 78%, #000)); color: #fff; font: inherit; font-weight: 800; cursor: pointer; box-shadow: 0 8px 18px color-mix(in srgb, var(--primary) 30%, transparent); transition: filter .15s, transform .15s; }
.btn-plein:hover { filter: brightness(1.08); }
.btn-plein:active { transform: scale(.98); }
.btn-plein.attente { animation: pulse2 1.6s infinite; }   /* prix ou marques modifiés, pas encore appliqués */
.btn-doux { display: inline-flex; align-items: center; justify-content: center; gap: 8px; padding: 11px 18px; border: 0; border-radius: 14px; background: var(--primary-soft); color: var(--text); font: inherit; font-weight: 700; cursor: pointer; }
.btn-doux:disabled { opacity: .55; cursor: default; }
.filtres .btn-plein, .filtres .btn-doux { width: 100%; }

/* ---- Barre d'outils ---- */
.outils { display: flex; align-items: center; gap: 10px; padding-bottom: 14px; position: sticky; top: 0; z-index: 15; background: var(--surface); padding-top: 4px; }
.recherche { flex: 1; min-width: 0; display: flex; align-items: center; gap: 8px; padding: 5px 5px 5px 16px; border: 1.5px solid var(--border); border-radius: 16px; background: var(--surface); }
.recherche:focus-within { border-color: var(--primary); box-shadow: 0 0 0 4px var(--primary-soft); }
.recherche > svg { color: var(--muted); flex: none; }
.recherche input { flex: 1; min-width: 0; border: 0; outline: 0; background: none; color: var(--text); font: inherit; font-size: 15px; padding: 8px 0; }
.recherche .btn-plein { padding: 10px 18px; border-radius: 12px; flex: none; }
.outil { flex: none; display: inline-flex; align-items: center; gap: 8px; height: 50px; padding: 0 16px; border: 1.5px solid var(--border); border-radius: 16px; background: var(--surface); color: var(--text); font: inherit; font-weight: 700; cursor: pointer; }
.outil.actif { border-color: var(--primary); color: var(--primary); background: var(--primary-soft); }
.tri { min-width: 170px; }
.compte { min-width: 20px; height: 20px; padding: 0 6px; border-radius: 999px; background: var(--primary); color: #fff; font-size: 12px; display: grid; place-items: center; }
.vues { display: flex; gap: 4px; flex: none; }
.vues button { width: 50px; height: 50px; border: 1.5px solid var(--border); border-radius: 14px; background: var(--surface); color: var(--muted); display: grid; place-items: center; cursor: pointer; }
.vues button.on { background: linear-gradient(135deg, var(--primary), color-mix(in srgb, var(--primary) 78%, #000)); border-color: transparent; color: #fff; }
@media (max-width: 1023px) { .vues { display: none; } }
@media (max-width: 700px) {
  .outils { flex-wrap: wrap; gap: 8px; }
  .recherche { flex-basis: 100%; }
  .recherche .btn-plein span { display: none; }
  .outil { height: 44px; flex: 1; justify-content: center; }
  .tri { min-width: 0; }
}

/* ---- Ruban des catégories ---- */
.ruban-cadre { position: relative; display: flex; align-items: center; gap: 6px; margin-bottom: 14px; }
.ruban { flex: 1; display: flex; gap: 10px; overflow-x: auto; padding: 4px 2px 8px; scrollbar-width: none; scroll-behavior: smooth; }
.ruban::-webkit-scrollbar { display: none; }
.ruban button { --c: var(--primary); flex: none; display: inline-flex; align-items: center; gap: 9px; padding: 7px 16px 7px 7px; border-radius: 999px; border: 1.5px solid var(--border); background: var(--surface); color: var(--text); font: inherit; font-weight: 700; font-size: 14.5px; cursor: pointer; box-shadow: 0 2px 8px rgba(30, 10, 40, .05); transition: border-color .15s, background .15s; }
.ruban button:hover { border-color: color-mix(in srgb, var(--primary) 40%, var(--border)); }
.ruban button small { padding: 1px 7px; border-radius: 999px; background: var(--primary-soft); color: var(--primary); font-weight: 800; font-size: 12px; }
.ruban button .ic { width: 28px; height: 28px; border-radius: 50%; }
.ruban button.on { border-color: transparent; color: #fff; background: linear-gradient(135deg, color-mix(in srgb, var(--primary) 82%, #000), var(--primary)); box-shadow: 0 8px 18px color-mix(in srgb, var(--primary) 32%, transparent); }
.ruban button.on small { background: rgba(255, 255, 255, .25); color: #fff; }
.ruban button.on .ic { box-shadow: 0 0 0 2px #fff; }
.fleche { width: 40px; height: 40px; flex: none; border-radius: 50%; border: 1.5px solid var(--border); background: var(--surface); color: var(--text); display: grid; place-items: center; cursor: pointer; box-shadow: 0 4px 12px rgba(30, 10, 40, .08); }
@media (hover: none), (max-width: 700px) { .fleche { display: none; } }

/* ---- Résultats ---- */
.entete-resultats { display: flex; align-items: center; justify-content: space-between; gap: 10px; flex-wrap: wrap; margin-bottom: 14px; scroll-margin-top: 80px; }
.entete-resultats h2 { display: flex; align-items: center; gap: 10px; margin: 0; font-size: clamp(18px, 2vw, 22px); }
.entete-resultats h2 small { color: var(--primary); font-weight: 700; font-size: .85em; }
.carre { width: 32px; height: 32px; border-radius: 9px; display: grid; place-items: center; color: #fff; background: linear-gradient(135deg, color-mix(in srgb, var(--primary) 82%, #000), var(--primary)); }
.carre :deep(path) { fill: currentColor; }
.pastilles { display: flex; flex-wrap: wrap; gap: 6px; align-items: center; margin: -4px 0 14px; }
.pastille { display: inline-flex; align-items: center; gap: 6px; padding: 5px 10px 5px 12px; border-radius: 999px; border: 0; background: var(--primary-soft); color: var(--primary); font: inherit; font-weight: 700; font-size: 13px; cursor: pointer; }
.effacer { border: 0; background: none; color: var(--muted); font: inherit; font-size: 13px; font-weight: 700; text-decoration: underline; cursor: pointer; }
.grille { display: grid; grid-template-columns: repeat(auto-fill, minmax(205px, 1fr)); gap: 18px; }
.grille.liste { grid-template-columns: minmax(0, 1fr); gap: 12px; }
@media (max-width: 700px) { .grille { grid-template-columns: repeat(2, minmax(0, 1fr)); gap: 10px; } }
.apparait { animation: rise .45s var(--ease) both; animation-delay: calc(var(--i) * 30ms); }

/* ---- Pagination ---- */
.pagination { display: flex; justify-content: center; align-items: center; flex-wrap: wrap; gap: 8px; margin: 26px 0 8px; }
.pg { min-width: 42px; height: 42px; padding: 0 12px; border-radius: 12px; border: 1.5px solid var(--border); background: var(--surface); color: var(--text); font: inherit; font-weight: 800; display: inline-flex; align-items: center; justify-content: center; gap: 6px; cursor: pointer; }
.pg.on { border-color: transparent; color: #fff; background: linear-gradient(135deg, color-mix(in srgb, var(--primary) 82%, #000), var(--primary)); box-shadow: 0 6px 14px color-mix(in srgb, var(--primary) 30%, transparent); }
.pg:disabled { color: var(--muted); cursor: default; opacity: .6; }
.pg.trou { border: 0; background: none; cursor: default; min-width: 20px; }
.pg.large { padding: 0 16px; }
@media (max-width: 520px) { .pg.large span { display: none; } }

.etat { display: flex; flex-direction: column; align-items: center; gap: 8px; text-align: center; padding: 60px 16px; color: var(--muted); }
.etat h2 { margin: 6px 0 0; color: var(--text); }
.pied { display: flex; flex-direction: column; align-items: center; gap: 4px; margin-top: 30px; padding: 20px 0 10px; border-top: 1px solid var(--border); text-align: center; font-size: 14px; }

/* ---- Panneau des filtres ---- */
.filtres-fond { justify-content: flex-end; }
.panneau { width: min(400px, 100%); height: 100%; display: flex; flex-direction: column; background: var(--surface); box-shadow: var(--shadow-lg); animation: slide .3s var(--ease); }
@media (max-width: 600px) {
  .filtres-fond { align-items: flex-end; }
  .panneau { width: 100%; height: auto; max-height: 88vh; border-radius: 24px 24px 0 0; animation: monte .3s var(--ease); }
}
@keyframes monte { from { transform: translateY(40px); opacity: 0; } to { transform: none; opacity: 1; } }
.panneau > header { display: flex; justify-content: space-between; align-items: center; padding: 16px 20px; border-bottom: 1px solid var(--border); }
.panneau > header h2 { margin: 0; font-size: 19px; }
.corps { flex: 1; overflow-y: auto; padding: 4px 20px 12px; }
.corps section { padding: 14px 0; border-bottom: 1px solid var(--border); display: flex; flex-direction: column; gap: 8px; }
.corps section:last-child { border-bottom: 0; }
.corps h3 { margin: 0 0 2px; font-size: 15px; display: flex; justify-content: space-between; align-items: baseline; }
.corps h3 small { color: var(--primary); font-weight: 700; font-size: 12.5px; }
.choix { display: flex; flex-wrap: wrap; gap: 6px; }
.choix button { padding: 7px 13px; border-radius: 999px; border: 1.5px solid var(--border); background: var(--surface); color: var(--text); font: inherit; font-weight: 600; font-size: 13.5px; cursor: pointer; }
.choix button.on { border-color: var(--primary); background: var(--primary-soft); color: var(--primary); font-weight: 800; }
.stars { color: #f5a524; }
.bornes { display: flex; align-items: flex-end; gap: 8px; }
.bornes label { flex: 1; display: flex; flex-direction: column; gap: 4px; font-size: 12.5px; color: var(--muted); font-weight: 700; }
.panneau > footer { display: flex; gap: 10px; padding: 14px 20px 18px; border-top: 1px solid var(--border); }
.panneau > footer .btn.primary { flex: 1; justify-content: center; }
</style>
