<script setup>
// En-tête de la vitrine publique (catalogue et fiche produit) : logo, nom, adresse, appel, favoris et panier avec leurs compteurs.
import { computed } from 'vue'
import { logoUrl } from '../theme'
import { favoris, lignesSelection } from '../catalogue'
import Icon from './Icon.vue'

const props = defineProps({
  data: { type: Object, default: null },        // réponse « catalogue » ou « catalogue-produit » (entreprise, reglages)
  produits: { type: Array, default: () => [] }, // produits de la vitrine, pour les compteurs
  sousTitre: { type: String, default: '' },
  favorisActif: Boolean,
})
defineEmits(['favoris', 'panier'])
const e = computed(() => props.data?.entreprise || {})
const telephone = computed(() => (e.value.telephone || '').replace(/[^\d+]/g, ''))
const nbFavoris = computed(() => props.produits.filter((p) => favoris[p.id]).length)
const nbPanier = computed(() => lignesSelection(props.produits).reduce((s, l) => s + l.q, 0))
</script>

<template>
  <header class="entete">
    <div class="entete-in">
      <RouterLink to="/catalogue" class="identite" aria-label="Retour au catalogue">
        <span v-if="e.logo" class="logo"><img :src="logoUrl" alt="" /></span>
        <span v-if="e.logo" class="sep" />
        <span class="titre">
          <b class="nom">{{ e.nom || 'Notre catalogue' }}</b>
          <span v-if="sousTitre" class="sous">{{ sousTitre }}</span>
        </span>
      </RouterLink>
      <div v-if="data" class="actions-entete">
        <span v-if="e.adresse" class="pill adresse"><Icon name="pin" :size="18" /> {{ e.adresse }}</span>
        <a v-if="telephone" class="pill" :href="`tel:${telephone}`"><Icon name="phone" :size="18" /><span>Appeler</span></a>
        <button class="rond" :class="{ on: favorisActif }" :aria-label="`Mes favoris (${nbFavoris})`" :aria-pressed="favorisActif" @click="$emit('favoris')">
          <Icon name="heart" :size="22" /><span v-if="nbFavoris" class="n">{{ nbFavoris }}</span>
        </button>
        <button v-if="data.reglages?.whatsapp" class="rond" :aria-label="`Mon panier (${nbPanier})`" @click="$emit('panier')">
          <Icon name="cart" :size="22" /><span v-if="nbPanier" class="n">{{ nbPanier }}</span>
        </button>
      </div>
    </div>
  </header>
</template>

<style scoped>
.entete { color: #fff; padding: 22px 24px 74px; background: radial-gradient(120% 140% at 0% 0%, color-mix(in srgb, var(--primary) 70%, #000) 0%, var(--primary) 45%, var(--primary-2) 100%); }
.entete-in { max-width: 1480px; margin: 0 auto; display: flex; align-items: center; gap: 22px; }
.identite { flex: 1; min-width: 0; display: flex; align-items: center; gap: 22px; color: #fff; text-decoration: none; }
.logo { width: 116px; height: 88px; flex: none; display: grid; place-items: center; padding: 8px; border-radius: 20px; background: #fff; box-shadow: 0 10px 26px rgba(0, 0, 0, .18); }
.logo img { max-width: 100%; max-height: 100%; object-fit: contain; }
.sep { width: 1.5px; height: 58px; background: rgba(255, 255, 255, .35); flex: none; }
.titre { min-width: 0; display: flex; flex-direction: column; }
.nom { font-size: clamp(22px, 3vw, 36px); line-height: 1.1; letter-spacing: -.01em; }
.sous { margin-top: 6px; opacity: .9; font-size: clamp(14px, 1.4vw, 18px); }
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
  .identite { gap: 12px; flex-basis: 100%; }
  .logo { width: 64px; height: 56px; border-radius: 14px; padding: 5px; }
  .sep { display: none; }
  .actions-entete { width: 100%; justify-content: flex-end; gap: 8px; }
  .pill { padding: 8px 14px; font-size: 14px; }
  .rond { width: 44px; height: 44px; }
}
</style>
