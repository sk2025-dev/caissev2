<script setup>
// Fiche produit publique (QR code d'étiquette ou clic depuis la vitrine), dans le style de la vitrine : photos avec zoom,
// prix, disponibilité, quantité, panier et commande WhatsApp, onglets (description, fiche technique, caractéristiques, avis),
// produits de la même catégorie.
import { ref, computed, watch } from 'vue'
import { useRouter } from 'vue-router'
import { api, catalogueImageUrl } from '../api'
import { money } from '../format'
import { toast } from '../toast'
import { vitrine, chargerVitrine, selection, ajouter, favoris, basculerFavori, lienWhatsApp, urlProduit, DISPO } from '../catalogue'
import { SOURCES, etoiles } from '../avis'
import Icon from '../components/Icon.vue'
import Lightbox from '../components/Lightbox.vue'
import EnteteVitrine from '../components/EnteteVitrine.vue'
import CarteCatalogue from '../components/CarteCatalogue.vue'
import SelectionCatalogue from '../components/SelectionCatalogue.vue'

const props = defineProps({ id: { type: String, required: true } })
const router = useRouter()
const d = ref(null)
const erreur = ref('')
const choisie = ref(0)
const zoom = ref(null)
const qte = ref(1)
const onglet = ref('')
const panier = ref(null)
const blocOnglets = ref(null)

async function charger() {
  d.value = null; erreur.value = ''; choisie.value = 0; qte.value = 1; onglet.value = ''
  try { d.value = await api.get('catalogue-produit', { id: props.id }); document.title = d.value.produit.nom; window.scrollTo(0, 0) } catch (e) { erreur.value = e.message }
  chargerVitrine()   // pour l'en-tête (compteurs), les badges, les produits similaires et le panier
}
watch(() => props.id, charger, { immediate: true })

const p = computed(() => d.value?.produit)
const r = computed(() => d.value?.reglages || {})
const produits = computed(() => vitrine.data?.produits || [])
const resume = computed(() => produits.value.find((x) => x.id === p.value?.id))   // badges « Top vente » / « Nouveau »
const photos = computed(() => (d.value?.photos || []).map((x) => ({ src: catalogueImageUrl(x.fichier), legende: x.legende })))
const technique = computed(() => (p.value ? [['Marque', p.value.marque], ['Modèle', p.value.modele], ['Catégorie', p.value.categorie], ['Origine', p.value.origine], ['Couleur', p.value.couleur],
  ['Dimensions / taille', p.value.dimensions], ['Poids / contenance', p.value.poids], ['Garantie', p.value.garantie], ['Référence', p.value.reference]].filter(([, v]) => v) : []))
const caracteristiques = computed(() => (p.value?.caracteristiques || '').split('\n').map((l) => l.trim()).filter(Boolean).map((l) => {
  const i = l.indexOf(':'); return i > 0 ? [l.slice(0, i).trim(), l.slice(i + 1).trim()] : [null, l]
}))
const synthese = computed(() => d.value?.avis_synthese)
const onglets = computed(() => [
  p.value?.description && ['description', 'Description'],
  technique.value.length && ['technique', 'Fiche technique'],
  caracteristiques.value.length && ['caracteristiques', 'Caractéristiques'],
  synthese.value?.nb && ['avis', `Avis (${synthese.value.nb})`],
].filter(Boolean))
const ongletActif = computed(() => (onglets.value.some(([k]) => k === onglet.value) ? onglet.value : onglets.value[0]?.[0]))
const similaires = computed(() => (p.value ? produits.value.filter((x) => x.idcat === p.value.idcat && x.id !== p.value.id).slice(0, 10) : []))
const commande = computed(() => !!r.value.whatsapp)
const commandable = computed(() => commande.value && p.value?.dispo !== 'rupture')
const lienDirect = computed(() => (commandable.value ? lienWhatsApp(r.value.whatsapp, [{ produit: p.value, q: qte.value }]) : ''))
const telephone = computed(() => (d.value?.entreprise.telephone || '').replace(/[^\d+]/g, ''))
const dateFr = (v) => (v ? new Date(v).toLocaleDateString('fr-FR', { day: 'numeric', month: 'long', year: 'numeric' }) : '')
const note = (v) => String(v).replace('.', ',')
const part = (n) => (synthese.value?.nb ? Math.round((synthese.value.etoiles[n] || 0) / synthese.value.nb * 100) : 0)

function ajouterAuPanier() { ajouter(p.value.id, qte.value); toast(`${qte.value} × ${p.value.nom} ajouté${qte.value > 1 ? 's' : ''} au panier`); qte.value = 1 }
function voirAvis() { onglet.value = 'avis'; blocOnglets.value?.scrollIntoView({ behavior: 'smooth', block: 'start' }) }
async function partager() {
  const url = urlProduit(p.value.id)
  try {
    if (navigator.share) await navigator.share({ title: p.value.nom, text: `${p.value.nom}${p.value.prix != null ? ` · ${money(p.value.prix)}` : ''}`, url })
    else { await navigator.clipboard.writeText(url); toast('Lien copié') }
  } catch { /* partage annulé */ }
}
</script>

<template>
  <div class="vitrine">
    <EnteteVitrine :data="d || vitrine.data" :produits="produits" :sous-titre="r.message || (produits.length ? `Découvrez nos ${produits.length} produits et services` : '')"
      @favoris="router.push({ path: '/catalogue', query: { favoris: '1' } })" @panier="panier?.ouvrir()" />

    <div class="page">
      <div v-if="erreur" class="carte-page etat"><Icon name="inbox" :size="44" /><h2>Produit indisponible</h2><p class="muted">{{ erreur }}</p><RouterLink to="/catalogue" class="btn-plein">Voir le catalogue</RouterLink></div>
      <div v-else-if="!d" class="carte-page"><div class="skeleton" style="height:60vh;border-radius:20px" /></div>

      <template v-else>
        <!-- ===== Produit ===== -->
        <article class="carte-page">
          <div class="fil">
            <nav aria-label="Fil d'Ariane">
              <RouterLink to="/catalogue"><Icon name="back" :size="16" /> Catalogue</RouterLink>
              <template v-if="p.categorie"><Icon name="chevR" :size="14" /><RouterLink :to="`/catalogue?cat=${p.idcat}`">{{ p.categorie }}</RouterLink></template>
              <Icon name="chevR" :size="14" /><span>{{ p.nom }}</span>
            </nav>
            <button class="outil" aria-label="Partager ce produit" @click="partager"><Icon name="link" :size="17" /><span>Partager</span></button>
          </div>

          <div class="produit">
            <div class="photos">
              <div class="grande-cadre">
                <button v-if="photos.length" class="grande" :aria-label="`Agrandir la photo ${choisie + 1}`" @click="zoom = choisie">
                  <img :src="photos[choisie].src" :alt="photos[choisie].legende || p.nom" />
                  <span class="loupe"><Icon name="zoom-in" :size="16" /> Zoomer</span>
                </button>
                <div v-else class="grande vide"><Icon :name="p.service ? 'clipboard' : 'box'" :size="64" /></div>
                <span class="etiquettes">
                  <span v-if="resume?.top" class="tag top">Top vente</span>
                  <span v-else-if="resume?.nouveau" class="tag nouveau">Nouveau</span>
                </span>
                <button class="coeur" :class="{ on: favoris[p.id] }" :aria-pressed="!!favoris[p.id]" :aria-label="favoris[p.id] ? 'Retirer des favoris' : 'Ajouter aux favoris'" @click="basculerFavori(p.id)"><Icon name="heart" :size="21" /></button>
              </div>
              <div v-if="photos.length > 1" class="vignettes">
                <button v-for="(ph, n) in photos" :key="n" :class="{ on: n === choisie }" :aria-label="`Photo ${n + 1}`" @click="choisie = n"><img :src="ph.src" alt="" loading="lazy" /></button>
              </div>
            </div>

            <div class="infos">
              <small v-if="p.marque" class="marque">{{ p.marque }}<template v-if="p.modele"> · {{ p.modele }}</template></small>
              <h1>{{ p.nom }}</h1>
              <button v-if="synthese?.nb" class="note" @click="voirAvis"><span class="stars">{{ etoiles(synthese.moyenne) }}</span> {{ note(synthese.moyenne) }} · {{ synthese.nb }} avis</button>

              <div class="prix-bloc">
                <div v-if="p.prix != null" class="prix">{{ money(p.prix) }}<small v-if="!p.service && p.unite && p.unite !== 'pièce'"> / {{ p.unite }}</small></div>
                <span v-if="p.dispo" class="dispo" :class="p.dispo"><i />{{ DISPO[p.dispo][1] }}</span>
              </div>

              <template v-if="commandable">
                <div class="achat">
                  <div class="pas" role="group" aria-label="Quantité">
                    <button aria-label="Diminuer la quantité" :disabled="qte <= 1" @click="qte--"><Icon name="minus" :size="18" /></button>
                    <b>{{ qte }}</b>
                    <button aria-label="Augmenter la quantité" @click="qte++"><Icon name="plus" :size="18" /></button>
                  </div>
                  <button class="btn-plein grand" @click="ajouterAuPanier"><Icon name="cart" :size="19" /> Ajouter au panier</button>
                </div>
                <a class="btn-wa" :href="lienDirect" target="_blank" rel="noopener"><Icon name="message" :size="19" /> Commander <span class="option">directement </span>sur WhatsApp</a>
                <p v-if="selection[p.id]" class="dans-panier"><Icon name="check" :size="15" /> {{ selection[p.id] }} déjà dans votre panier · <button @click="panier?.ouvrir()">Voir le panier</button></p>
              </template>
              <div v-else-if="p.dispo === 'rupture'" class="epuise"><Icon name="alert" :size="18" /> Ce produit est épuisé pour le moment.<a v-if="telephone" :href="`tel:${telephone}`">Appelez-nous pour connaître la date de retour.</a></div>
              <a v-else-if="telephone" class="btn-plein grand" :href="`tel:${telephone}`"><Icon name="phone" :size="18" /> Appeler la boutique</a>

              <ul class="atouts">
                <li v-if="commande"><span><Icon name="message" :size="18" /></span>Commande simple par WhatsApp, sans compte</li>
                <li><span><Icon name="shield" :size="18" /></span>Prix et disponibilité confirmés par la boutique</li>
                <li v-if="telephone"><span><Icon name="phone" :size="18" /></span>Une question ? <a :href="`tel:${telephone}`">{{ d.entreprise.telephone }}</a></li>
              </ul>
            </div>
          </div>
        </article>

        <!-- ===== Onglets : description, fiche technique, caractéristiques, avis ===== -->
        <section v-if="onglets.length" ref="blocOnglets" class="carte-page onglets-bloc">
          <div class="onglets" role="tablist">
            <button v-for="[k, l] in onglets" :key="k" role="tab" :aria-selected="ongletActif === k" :class="{ on: ongletActif === k }" @click="onglet = k">{{ l }}</button>
          </div>
          <div class="onglet-corps" role="tabpanel">
            <p v-if="ongletActif === 'description'" class="texte">{{ p.description }}</p>
            <dl v-else-if="ongletActif === 'technique'" class="tableau"><template v-for="[k, v] in technique" :key="k"><dt>{{ k }}</dt><dd>{{ v }}</dd></template></dl>
            <dl v-else-if="ongletActif === 'caracteristiques'" class="tableau"><template v-for="([k, v], n) in caracteristiques" :key="n"><dt v-if="k">{{ k }}</dt><dd :class="{ large: !k }">{{ v }}</dd></template></dl>
            <div v-else-if="ongletActif === 'avis'" class="avis-bloc">
              <div class="synthese">
                <b class="moyenne">{{ note(synthese.moyenne) }}</b>
                <span class="stars grandes">{{ etoiles(synthese.moyenne) }}</span>
                <small class="muted">{{ synthese.nb }} avis</small>
                <div class="repartition">
                  <div v-for="n in [5, 4, 3, 2, 1]" :key="n" class="barre-note"><span>{{ n }} ★</span><i><b :style="{ width: part(n) + '%' }" /></i><small>{{ synthese.etoiles[n] || 0 }}</small></div>
                </div>
              </div>
              <div class="avis-liste">
                <article v-for="(a, n) in d.avis" :key="n" class="avis">
                  <header>
                    <span class="pastille" :style="{ background: SOURCES[a.source]?.couleur }">{{ SOURCES[a.source]?.lettre }}</span>
                    <div><b>{{ a.auteur }}</b><small class="muted">{{ a.source_libelle }}<template v-if="a.date"> · {{ dateFr(a.date) }}</template></small></div>
                    <span class="stars">{{ etoiles(a.note) }}</span>
                  </header>
                  <p v-if="a.commentaire">{{ a.commentaire }}</p>
                  <div v-if="a.reponse" class="reponse"><b>Réponse de la boutique</b>{{ a.reponse }}</div>
                </article>
              </div>
            </div>
          </div>
        </section>

        <!-- ===== Même catégorie ===== -->
        <section v-if="similaires.length" class="carte-page">
          <div class="titre-section">
            <h2><span class="carre"><Icon name="grid" :size="18" /></span>Dans la même catégorie</h2>
            <RouterLink v-if="p.idcat" :to="`/catalogue?cat=${p.idcat}`" class="voir-tout">Tout voir <Icon name="chevR" :size="16" /></RouterLink>
          </div>
          <div class="similaires">
            <div v-for="s in similaires" :key="s.id" class="case"><CarteCatalogue :p="s" :commande="commande" /></div>
          </div>
        </section>

        <SelectionCatalogue v-if="vitrine.data" ref="panier" :produits="produits" :reglages="r" />
      </template>
    </div>
    <Lightbox v-if="zoom !== null" :photos="photos" :index="zoom" @close="zoom = null" />
  </div>
</template>

<style scoped>
.vitrine { min-height: 100vh; background: var(--bg); }
.page { max-width: 1480px; margin: -54px auto 0; padding: 0 16px 110px; display: flex; flex-direction: column; gap: 16px; position: relative; }
.carte-page { background: var(--surface); border-radius: 24px; padding: 18px 22px 22px; box-shadow: 0 10px 30px rgba(30, 10, 40, .08); min-width: 0; }
@media (max-width: 760px) { .page { margin-top: -36px; padding: 0 10px 110px; gap: 12px; } .carte-page { padding: 14px 14px 18px; border-radius: 20px; } }

/* Fil d'Ariane et partage */
.fil { display: flex; align-items: center; justify-content: space-between; gap: 12px; margin-bottom: 16px; }
.fil nav { display: flex; align-items: center; gap: 6px; min-width: 0; color: var(--muted); font-size: 14.5px; }
.fil nav a { display: inline-flex; align-items: center; gap: 4px; color: var(--primary); font-weight: 700; white-space: nowrap; }
.fil nav span { overflow: hidden; text-overflow: ellipsis; white-space: nowrap; color: var(--text); font-weight: 600; }
.outil { flex: none; display: inline-flex; align-items: center; gap: 7px; height: 42px; padding: 0 14px; border: 1.5px solid var(--border); border-radius: 14px; background: var(--surface); color: var(--text); font: inherit; font-weight: 700; cursor: pointer; }
@media (max-width: 560px) { .outil span { display: none; } .fil nav > span, .fil nav > svg:last-of-type { display: none; } }

/* Photos et informations */
.produit { display: grid; grid-template-columns: minmax(0, 1.05fr) minmax(0, 1fr); gap: 36px; align-items: start; }
@media (max-width: 860px) { .produit { grid-template-columns: minmax(0, 1fr); gap: 20px; } }
.photos { position: sticky; top: 16px; display: flex; flex-direction: column; gap: 12px; }
@media (max-width: 860px) { .photos { position: static; } }
.grande-cadre { position: relative; }
.grande { position: relative; display: block; aspect-ratio: 1; width: 100%; padding: 0; border: 1px solid var(--border); border-radius: 22px; overflow: hidden; background: #fff; cursor: zoom-in; }
.grande img { width: 100%; height: 100%; object-fit: contain; transition: transform .4s var(--ease); }
.grande:hover img { transform: scale(1.03); }
.grande.vide { display: grid; place-items: center; color: var(--muted); cursor: default; background: var(--surface-2); }
.loupe { position: absolute; right: 14px; bottom: 14px; display: inline-flex; align-items: center; gap: 6px; padding: 7px 13px; border-radius: 999px; background: rgba(0, 0, 0, .6); color: #fff; font-size: 13px; font-weight: 700; }
.etiquettes { position: absolute; left: 14px; top: 14px; display: flex; flex-direction: column; gap: 6px; pointer-events: none; }
.tag { padding: 4px 12px; border-radius: 9px; font-size: 13px; font-weight: 800; color: #fff; box-shadow: 0 2px 6px rgba(0, 0, 0, .12); }
.tag.nouveau { background: #2fb344; }
.tag.top { background: #f5b300; color: #3b2a00; }
.coeur { position: absolute; right: 14px; top: 14px; width: 46px; height: 46px; border-radius: 50%; border: 0; display: grid; place-items: center; background: #fff; color: var(--primary); box-shadow: 0 4px 12px rgba(0, 0, 0, .16); cursor: pointer; transition: transform .15s var(--ease); }
.coeur:active { transform: scale(.88); }
.coeur.on :deep(path) { fill: currentColor; }
.vignettes { display: flex; gap: 10px; overflow-x: auto; padding-bottom: 2px; }
.vignettes button { flex: none; width: 76px; height: 76px; padding: 0; border-radius: 14px; overflow: hidden; border: 2px solid var(--border); background: #fff; cursor: pointer; transition: border-color .15s; }
.vignettes button.on { border-color: var(--primary); box-shadow: 0 0 0 3px var(--primary-soft); }
.vignettes img { width: 100%; height: 100%; object-fit: cover; }

.infos { display: flex; flex-direction: column; gap: 12px; min-width: 0; padding-top: 4px; }
.marque { color: var(--primary); font-weight: 800; text-transform: uppercase; letter-spacing: .06em; font-size: 13px; }
h1 { margin: 0; font-size: clamp(24px, 3.2vw, 36px); line-height: 1.15; letter-spacing: -.01em; }
.note { display: inline-flex; align-items: center; gap: 6px; width: fit-content; padding: 0; border: 0; background: none; color: var(--muted); font: inherit; font-weight: 700; cursor: pointer; }
.note:hover { color: var(--text); }
.stars { color: #f5a524; letter-spacing: 1px; }
.prix-bloc { display: flex; align-items: center; flex-wrap: wrap; gap: 12px 16px; padding: 16px 18px; border-radius: 18px; background: var(--primary-soft); }
.prix { font-size: clamp(28px, 3.4vw, 38px); font-weight: 800; color: var(--primary); line-height: 1; }
.prix small { font-size: 16px; color: var(--muted); font-weight: 600; }
.dispo { display: inline-flex; align-items: center; gap: 7px; padding: 6px 13px; border-radius: 999px; background: var(--surface); font-weight: 800; font-size: 14px; color: var(--success); }
.dispo i { width: 9px; height: 9px; border-radius: 50%; background: currentColor; }
.dispo.bas { color: var(--warning); }
.dispo.rupture { color: var(--danger); }
.dispo.service { color: var(--primary); }

.achat { display: flex; gap: 10px; }
.pas { display: inline-flex; align-items: center; border: 1.5px solid var(--border); border-radius: 14px; height: 54px; flex: none; }
.pas button { width: 44px; height: 100%; border: 0; background: none; color: var(--text); display: grid; place-items: center; cursor: pointer; }
.pas button:disabled { color: var(--border); cursor: default; }
.pas b { min-width: 30px; text-align: center; font-size: 18px; }
.btn-plein { display: inline-flex; align-items: center; justify-content: center; gap: 8px; padding: 12px 18px; border: 0; border-radius: 14px; background: linear-gradient(135deg, var(--primary), color-mix(in srgb, var(--primary) 78%, #000)); color: #fff; font: inherit; font-weight: 800; cursor: pointer; text-decoration: none; box-shadow: 0 8px 18px color-mix(in srgb, var(--primary) 30%, transparent); transition: filter .15s, transform .15s; }
.btn-plein:hover { filter: brightness(1.08); color: #fff; }
.btn-plein:active { transform: scale(.98); }
.btn-plein.grand { flex: 1; min-height: 54px; font-size: 16.5px; }
.btn-wa { display: inline-flex; align-items: center; justify-content: center; gap: 9px; min-height: 52px; border-radius: 14px; background: #1da851; color: #fff; font-weight: 800; font-size: 16px; text-decoration: none; box-shadow: 0 8px 18px rgba(29, 168, 81, .28); transition: filter .15s; }
.btn-wa:hover { filter: brightness(1.06); color: #fff; }
.btn-wa { padding: 0 16px; text-align: center; }
@media (max-width: 480px) { .btn-wa .option { display: none; } }
.dans-panier { display: flex; align-items: center; gap: 6px; margin: -2px 0 0; color: #1da851; font-weight: 700; font-size: 14px; }
.dans-panier button { border: 0; background: none; padding: 0; color: var(--primary); font: inherit; text-decoration: underline; cursor: pointer; }
.epuise { display: flex; flex-wrap: wrap; align-items: center; gap: 6px 8px; padding: 14px 16px; border-radius: 14px; background: var(--danger-soft); color: var(--danger); font-weight: 700; }
.epuise a { color: inherit; text-decoration: underline; font-weight: 600; }
.atouts { list-style: none; margin: 6px 0 0; padding: 14px 0 0; border-top: 1px solid var(--border); display: flex; flex-direction: column; gap: 10px; }
.atouts li { display: flex; align-items: center; gap: 12px; font-size: 14.5px; }
.atouts li > span { width: 36px; height: 36px; flex: none; border-radius: 11px; display: grid; place-items: center; background: var(--primary-soft); color: var(--primary); }
.atouts a { font-weight: 700; margin-left: 4px; }

/* Onglets */
.onglets-bloc { scroll-margin-top: 16px; }
.onglets { display: flex; gap: 6px; overflow-x: auto; scrollbar-width: none; border-bottom: 1.5px solid var(--border); margin: -4px 0 18px; }
.onglets button { flex: none; padding: 12px 16px; border: 0; border-bottom: 3px solid transparent; margin-bottom: -1.5px; background: none; color: var(--muted); font: inherit; font-weight: 800; font-size: 15.5px; cursor: pointer; }
.onglets button.on { color: var(--primary); border-bottom-color: var(--primary); }
.texte { margin: 0; white-space: pre-line; line-height: 1.7; font-size: 15.5px; max-width: 900px; }
.tableau { display: grid; grid-template-columns: minmax(130px, max-content) 1fr; margin: 0; border: 1px solid var(--border); border-radius: 14px; overflow: hidden; max-width: 900px; }
.tableau dt, .tableau dd { margin: 0; padding: 11px 16px; border-bottom: 1px solid var(--border); }
.tableau dt { color: var(--muted); background: var(--surface-2); font-weight: 700; }
.tableau dd.large { grid-column: 1 / -1; }
.avis-bloc { display: grid; grid-template-columns: 260px minmax(0, 1fr); gap: 24px; align-items: start; }
@media (max-width: 760px) { .avis-bloc { grid-template-columns: minmax(0, 1fr); } }
.synthese { display: flex; flex-direction: column; align-items: center; gap: 4px; padding: 18px; border-radius: 18px; background: var(--surface-2); text-align: center; }
.moyenne { font-size: 44px; line-height: 1; color: var(--text); }
.stars.grandes { font-size: 20px; }
.repartition { width: 100%; display: flex; flex-direction: column; gap: 6px; margin-top: 10px; }
.barre-note { display: grid; grid-template-columns: 34px 1fr 24px; align-items: center; gap: 8px; font-size: 13px; }
.barre-note > span { color: var(--muted); font-weight: 700; }
.barre-note i { height: 8px; border-radius: 99px; background: var(--border); overflow: hidden; }
.barre-note i b { display: block; height: 100%; border-radius: 99px; background: #f5a524; }
.avis-liste { display: grid; grid-template-columns: repeat(auto-fill, minmax(280px, 1fr)); gap: 12px; }
.avis { padding: 14px 16px; border: 1px solid var(--border); border-radius: 18px; background: var(--surface); }
.avis header { display: flex; align-items: center; gap: 10px; }
.avis header div { flex: 1; display: flex; flex-direction: column; min-width: 0; }
.pastille { width: 34px; height: 34px; border-radius: 50%; display: grid; place-items: center; color: #fff; font-weight: 800; flex: none; }
.avis p { margin: 10px 0 0; white-space: pre-line; }
.reponse { margin-top: 10px; padding: 8px 12px; border-left: 3px solid var(--primary); background: var(--primary-soft); border-radius: 0 10px 10px 0; font-size: 14px; white-space: pre-line; }
.reponse b { display: block; font-size: 12.5px; color: var(--primary); }

/* Même catégorie */
.titre-section { display: flex; align-items: center; justify-content: space-between; gap: 10px; margin-bottom: 14px; }
.titre-section h2 { display: flex; align-items: center; gap: 10px; margin: 0; font-size: clamp(18px, 2vw, 22px); }
.carre { width: 32px; height: 32px; border-radius: 9px; display: grid; place-items: center; color: #fff; background: linear-gradient(135deg, color-mix(in srgb, var(--primary) 82%, #000), var(--primary)); }
.voir-tout { display: inline-flex; align-items: center; gap: 2px; font-weight: 800; white-space: nowrap; }
.similaires { display: flex; gap: 16px; overflow-x: auto; scroll-snap-type: x proximity; padding: 2px 2px 10px; scrollbar-width: thin; }
.case { flex: none; width: 230px; scroll-snap-align: start; }
@media (max-width: 560px) { .case { width: 175px; } }

.etat { display: flex; flex-direction: column; align-items: center; gap: 10px; text-align: center; padding: 60px 16px; color: var(--muted); }
.etat h2 { margin: 4px 0 0; color: var(--text); }
</style>
