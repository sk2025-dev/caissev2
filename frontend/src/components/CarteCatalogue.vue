<script setup>
// Carte d'un produit dans la vitrine publique : photo et badges, favori, prix, quantité et ajout au panier (grille ou liste).
import { ref } from 'vue'
import { catalogueImageUrl } from '../api'
import { money } from '../format'
import { selection, ajouter, favoris, basculerFavori, DISPO } from '../catalogue'
import { etoiles } from '../avis'
import { toast } from '../toast'
import Icon from './Icon.vue'

const props = defineProps({ p: { type: Object, required: true }, commande: Boolean, liste: Boolean })
const qte = ref(1)
const changer = (n) => { qte.value = Math.max(1, Math.min(99, qte.value + n)) }
function ajouterAuPanier() {
  ajouter(props.p.id, qte.value)
  toast(`${qte.value} × ${props.p.nom} ajouté${qte.value > 1 ? 's' : ''} au panier`)
  qte.value = 1
}
</script>

<template>
  <article class="carte" :class="{ liste }">
    <RouterLink :to="`/catalogue/${p.id}`" class="photo" :aria-label="p.nom">
      <img v-if="p.image" :src="catalogueImageUrl(p.image)" :alt="p.nom" loading="lazy" />
      <Icon v-else :name="p.dispo === 'service' ? 'clipboard' : 'box'" :size="40" />
      <span class="etiquettes">
        <span v-if="p.top" class="tag top">Top vente</span>
        <span v-else-if="p.nouveau" class="tag nouveau">Nouveau</span>
        <span v-if="p.dispo === 'bas' || p.dispo === 'rupture'" class="tag" :class="p.dispo">{{ DISPO[p.dispo][1] }}</span>
      </span>
      <span v-if="selection[p.id]" class="au-panier"><Icon name="check" :size="12" /> {{ selection[p.id] }} au panier</span>
    </RouterLink>
    <button class="coeur" :class="{ on: favoris[p.id] }" :aria-pressed="!!favoris[p.id]" :aria-label="favoris[p.id] ? `Retirer ${p.nom} des favoris` : `Ajouter ${p.nom} aux favoris`" @click="basculerFavori(p.id)">
      <Icon name="heart" :size="19" />
    </button>

    <div class="infos">
      <RouterLink :to="`/catalogue/${p.id}`" class="nom"><small v-if="p.marque && liste" class="marque">{{ p.marque }}</small><h3>{{ p.nom }}</h3></RouterLink>
      <span v-if="p.note" class="note"><span class="stars">{{ etoiles(p.note) }}</span> ({{ p.nb_avis }})</span>
      <b v-if="p.prix != null" class="prix">{{ money(p.prix) }}<small v-if="p.unite && p.unite !== 'pièce'"> / {{ p.unite }}</small></b>
      <div v-if="commande" class="actions">
        <template v-if="p.dispo !== 'rupture'">
          <div class="pas" role="group" :aria-label="`Quantité de ${p.nom}`">
            <button :aria-label="`Diminuer la quantité de ${p.nom}`" :disabled="qte <= 1" @click="changer(-1)"><Icon name="minus" :size="15" /></button>
            <b>{{ qte }}</b>
            <button :aria-label="`Augmenter la quantité de ${p.nom}`" @click="changer(1)"><Icon name="plus" :size="15" /></button>
          </div>
          <button class="ajout" @click="ajouterAuPanier"><Icon name="cart" :size="17" /><span>Ajouter</span></button>
        </template>
        <span v-else class="epuise">Épuisé</span>
      </div>
    </div>
  </article>
</template>

<style scoped>
.carte { position: relative; height: 100%; display: flex; flex-direction: column; background: var(--surface); border: 1px solid var(--border); border-radius: 18px; overflow: hidden; box-shadow: 0 6px 18px rgba(30, 10, 40, .06); transition: transform .25s var(--ease), box-shadow .25s; }
.carte:hover { transform: translateY(-3px); box-shadow: 0 14px 30px color-mix(in srgb, var(--primary) 16%, transparent); }
.photo { position: relative; aspect-ratio: 4 / 3; display: grid; place-items: center; background: #fff; color: var(--muted); overflow: hidden; }
.photo img { width: 100%; height: 100%; object-fit: cover; transition: transform .4s var(--ease); }
.carte:hover .photo img { transform: scale(1.04); }
.etiquettes { position: absolute; left: 10px; top: 10px; display: flex; flex-direction: column; align-items: flex-start; gap: 5px; }
.tag { padding: 3px 10px; border-radius: 8px; font-size: 12px; font-weight: 800; color: #fff; background: var(--primary); box-shadow: 0 2px 6px rgba(0, 0, 0, .12); }
.tag.nouveau { background: #2fb344; }
.tag.top { background: #f5b300; color: #3b2a00; }
.tag.bas { background: var(--warning); }
.tag.rupture { background: #6b6b76; }
.au-panier { position: absolute; left: 10px; bottom: 10px; display: inline-flex; align-items: center; gap: 4px; padding: 3px 9px; border-radius: 999px; background: #1da851; color: #fff; font-size: 12px; font-weight: 800; }
.coeur { position: absolute; right: 10px; top: 10px; width: 38px; height: 38px; border-radius: 50%; border: 0; display: grid; place-items: center; background: #fff; color: var(--primary); box-shadow: 0 3px 10px rgba(0, 0, 0, .14); cursor: pointer; transition: transform .15s var(--ease); }
.coeur:active { transform: scale(.88); }
.coeur.on :deep(path) { fill: currentColor; }

.infos { flex: 1; display: flex; flex-direction: column; gap: 4px; padding: 12px 14px 14px; }
.nom { color: inherit; text-decoration: none; }
.marque { display: block; color: var(--muted); font-weight: 700; text-transform: uppercase; font-size: 11.5px; letter-spacing: .04em; }
.infos h3 { margin: 0; font-size: 15.5px; line-height: 1.3; min-height: 2.6em; display: -webkit-box; -webkit-line-clamp: 2; -webkit-box-orient: vertical; overflow: hidden; }
.note { font-size: 12.5px; color: var(--muted); }
.stars { color: #f5a524; letter-spacing: 1px; }
.prix { margin-top: auto; padding-top: 4px; font-size: 18px; color: var(--primary); }
.prix small { font-size: 13px; font-weight: 600; color: var(--muted); }
.actions { display: flex; align-items: center; gap: 8px; margin-top: 8px; }
.pas { display: inline-flex; align-items: center; border: 1.5px solid var(--border); border-radius: 12px; height: 40px; flex: none; }
.pas button { width: 32px; height: 100%; border: 0; background: none; color: var(--text); display: grid; place-items: center; cursor: pointer; }
.pas button:disabled { color: var(--border); cursor: default; }
.pas b { min-width: 22px; text-align: center; font-size: 15px; }
.ajout { flex: 1; min-width: 0; height: 40px; border: 0; border-radius: 12px; display: inline-flex; align-items: center; justify-content: center; gap: 6px; background: linear-gradient(135deg, var(--primary), color-mix(in srgb, var(--primary) 80%, #000)); color: #fff; font: inherit; font-weight: 800; cursor: pointer; box-shadow: 0 6px 14px color-mix(in srgb, var(--primary) 30%, transparent); transition: transform .15s var(--ease), filter .15s; }
.ajout:hover { filter: brightness(1.08); }
.ajout:active { transform: scale(.96); }
.epuise { flex: 1; height: 40px; display: grid; place-items: center; border-radius: 12px; background: var(--surface-2); color: var(--muted); font-weight: 800; }
@media (max-width: 420px) { .ajout span { display: none; } .infos { padding: 10px 10px 12px; } .infos h3 { font-size: 14.5px; } }

/* Affichage en liste : photo à gauche, informations et actions à droite */
.carte.liste { flex-direction: row; }
.liste .photo { width: 190px; aspect-ratio: auto; flex: none; }
.liste .infos { padding: 16px 18px; }
.liste .infos h3 { min-height: 0; font-size: 17px; }
.liste .actions { max-width: 320px; }
@media (max-width: 560px) { .liste .photo { width: 120px; } .liste .infos { padding: 12px; } }
</style>
