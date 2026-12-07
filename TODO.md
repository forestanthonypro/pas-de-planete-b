# TODO — Pas de planète B

Suivi des chantiers en attente. Voir aussi `README.md` pour les points d'architecture/conventions.

---

## 🔴 Bloquant / infrastructure

- **CSP en mode Report-Only — période d'observation en cours** : déployée suite à l'audit de sécurité du 20 août. Surveiller les logs API (`docker compose -f docker-compose.prod.yml logs api | grep CSP_VIOLATION`) pendant au moins 7 jours, parcourir le site en suivant la checklist de `CSP_ROLLOUT.md`, puis seulement basculer `Content-Security-Policy-Report-Only` en `Content-Security-Policy` dans `apps/web/next.config.js` si aucune violation légitime inexpliquée.
- **Transfert de domaine `.fr` → `.com`** : en attente de la règle des 60 jours ICANN, finalisation prévue autour d'octobre 2026. Rien à faire avant cette date — vérifier ensuite que le nouveau registrar prend le relais avec les mêmes enregistrements DNS.
- **Vérification de domaine Brevo** : bloquée par le transfert de domaine en cours (DNS toujours géré par l'ancien registrar). Alternative temporaire déjà en place : expéditeur Gmail personnel.
- **Mettre à jour `next` dès la sortie du correctif de sécurité critique du 26 août 2026** (annoncé par Vercel pour les lignes 16.3 et 15.5 — actuellement en 16.3.1). Vérifier `https://nextjs.org/blog/upcoming-nextjs-security-release-august-2026` et appliquer dès disponibilité.
- **`docker compose pull` régulier à instaurer** : `traefik:v3.7`, `node:24-slim` et `postgis/postgis:16-3.4` sont des tags flottants — ils ne se mettent à jour que sur un `pull` explicite, jamais sur un simple redémarrage. Envisager de l'automatiser (mensuel) via un workflow, sur le modèle de `npm-audit.yml` déjà en place.

## 🆕 Chantiers ouverts

- **Congrès espagnol — bloqué depuis le VPS le 7 décembre 2026** : `congreso.es` répond 403 à l'adresse du serveur (comme `senado.es`), donc `/api/admin/ingest/spain-congress` échoue. Contournement : **`refresh-spain-congress-prod.ps1`** (racine du dépôt, calqué sur celui du Sénat), à lancer depuis le PC ; il utilise `apps/api/export-spain-congress.js`. Le job mensuel `refresh-spain-congress` de `refresh-data.yml` reste en place au cas où le blocage disparaîtrait ; le retirer s'il continue d'échouer. Même cause pour le Sénat américain, résolu en passant par Voteview (CSV ouverts, accessibles depuis le VPS) au lieu de senate.gov/GovTrack. Italie Chambre : endpoint SPARQL en maintenance côté dati.camera.it (503).
- **Sénat espagnol — reste manuel, volontairement** (22 août) : le job `refresh-spain-senate` a été retiré de `refresh-data.yml` — il appelait `/api/admin/ingest/spain-senate` depuis GitHub Actions (IP de datacenter), systématiquement bloqué par Akamai côté senado.es, donc en échec silencieux chaque mois depuis sa création (aucune donnée perdue, juste un job rouge inutile dans l'onglet Actions). Le vrai rafraîchissement reste **`refresh-spain-senate-prod.ps1`** (racine du dépôt), à lancer à la main **une fois par mois environ**, depuis une connexion résidentielle — seul mécanisme qui contourne effectivement le blocage. Pas de solution automatisée envisagée pour l'instant (proxy résidentiel = coût/complexité non justifiés pour une chambre parlementaire).
- **EcoIndex bloqué à B** : Performance Lighthouse remontée à 96 sur `/decouverte` (bug d'hydratation React corrigé), mais un contrôle plus large le 21 août montre 43 sur `/impact` — cause identifiée : `lib/useT.js` importe statiquement les 8 fichiers `lib/i18n/*.json` (796 Ko cumulés), donc chaque page charge et exécute les 8 langues côté client peu importe celle du visiteur. Poids réseau correct une fois gzippé (d'où le bon EcoIndex), mais coût de parsing/exécution JS important (TBT/TTI), qui plombe spécifiquement Performance. Le site utilise déjà le routage i18n natif de Next.js (une URL par langue via `router.locale`), donc la vraie correction — ne charger que le dictionnaire de la langue courante via `getStaticProps`, côté serveur — est architecturalement saine, mais touche potentiellement les 40 pages qui ont chacune leur propre `getStaticProps`. Reporté le 21 août, pas de calendrier fixé.
- **Espagne, Congreso — backfill historique des votes en cours** : mécanisme de navigation par date découvert et implémenté (site Liferay, paramètres `targetLegislatura`/`targetDate` en simple GET — pas besoin de Playwright finalement, contrairement à ce qui était supposé). Le workflow GitHub Actions **"Backfill historique — Espagne Congreso"** (déclenchement manuel, onglet Actions) a été lancé le 20 août et boucle automatiquement jusqu'à couvrir toute la XV législature.
  - **À vérifier en priorité à la reprise** : le workflow a-t-il terminé ? (`done: true` dans les logs, ou re-déclencher s'il s'est arrêté avant — la reprise est automatique, basée sur la base de données)
  - **Ensuite**, lancer la vérification des trous de numérotation de séance (un cas déjà observé lors du test : séance 190 absente entre 191 et 189, cause non déterminée) :
    ```
    docker compose -f docker-compose.prod.yml exec api node src/scripts/ingest-spain-congress.js --check-gaps
    ```
  - Une fois complet, mettre à jour ce point du TODO (le retirer) et vérifier `/etat-des-donnees` (déjà câblé automatiquement, aucune action attendue de ce côté).
- **Suggestion de sources pour les parlements russe/japonais/chinois/hindi** (`/international`) : aucune source identifiée à ce jour.
- **Lien "voir le texte complet" des scrutins** : résolu pour États-Unis (Chambre), France, Italie (Chambre). Aucune solution trouvée pour Italie Sénat, Espagne Congreso, Espagne Sénat — limite des données sources, pas un manque d'effort.

## 🆕 Chantiers ouverts (suite)

- **Notifications Web Push — reste avant diffusion large** : le système est fonctionnel de bout en bout (déclenchement, worker, réception navigateur, testé sur pétitions et votes de député) et intégré à la navigation (icône dans la barre du haut, bannière d'incitation, encart de renvoi vers les fiches élus depuis `/notifications`). Clés VAPID de production générées et déployées le 20 août (rappel technique : `docker compose restart` ne suffit pas après un changement dans `.env`, il faut `docker compose up -d` pour recréer le conteneur avec les nouvelles variables). Reste :
  - Test réel en PWA sur iOS (écran d'accueil) — seul environnement pas encore testé
  - Quelques jours d'observation en conditions réelles avant diffusion large, comme prévu initialement
  - **Capacitor + Firebase Cloud Messaging** (push natif mobile) : reporté à la publication de l'appli sur les stores. La table `notification_events` (événements transactionnels, déduplication) est agnostique du canal d'envoi — un futur worker FCM pourra s'y brancher sans refonte.

## 💡 Idées en suspens

- **Nouveau kit de communication "Passer à l'action à notre échelle"** — complément au kit constat existant, brouillons V1 à V4 explorés le 21 août (transport, logement, eau, arbres, consommation, action citoyenne). Pas encore intégré au site, prototypes HTML autonomes seulement.
  - Transport/logement/eau : personnalisables par pays en réutilisant des données déjà en base (mix électrique par `power_plants`, prélèvement d'eau par pays sur `/eau`)
  - Eau : repère universel retenu — OMS, 50 L/pers./jour (dignité de base) et 100-150 L/pers./jour (confort raisonnable), à décliner pour 1 à 4 personnes, en complément (pas remplacement) de la moyenne du pays détecté
  - Action citoyenne : le site suit déjà élus et votes pour France/USA/Espagne/Italie — pas d'email officiel des élus en base (seulement `official_url`), volontairement pas automatisé pour éviter les messages perdus sur une convention d'adresse non fiable
  - Arbres — **décision du 21 août : rester au niveau zone climatique (Köppen) pour l'instant**, pas de personnalisation par sol précis :
    - Géolocalisation navigateur (gratuite) → Nominatim/OpenStreetMap pour le pays (gratuit, sans clé, limite 1 req/s, usage raisonnable) → classification de Köppen à héberger nous-mêmes en fichier de référence, sur le modèle de `country_capitals.js` — fiable et gratuit, aucune dépendance externe en continu
    - Niveau "sol précis à l'adresse" explicitement écarté pour l'instant : l'API SoilGrids/ISRIC (gratuite, sans clé) est signalée en pause par l'éditeur depuis plusieurs mois au moins (revérifié en direct le 21 août), sans date de reprise ; limite de 5 req/min même quand elle fonctionne
    - **Recherche menée le 21 août sur les services nationaux de sol** (pour évaluer une alternative à SoilGrids, par pays) — résultat : un seul pays sur les 4 déjà couverts a une vraie API exploitable.
      - 🇺🇸 USA : **SSURGO / Soil Data Access (USDA)** — API REST officielle, requêtes SQL, interrogation par coordonnées GPS, domaine public, aucune clé. Prêt à l'emploi.
      - 🇫🇷 France : GisSol/INRAE fragmenté — BDAT agrégée au canton seulement, arrêtée en 2014 ; référentiels régionaux (IGCS) distribués région par région dans des formats différents, pas d'API unique. Leurs propres serveurs signalent une coupure de maintenance (annoncée pour le 18 février 2026, plusieurs outils indisponibles : Donesolweb, Geosol, Refersols, Applicasol, Répédo).
      - 🇪🇸 Espagne : données régionales seulement (ex. Castilla y León via ITACyL) ; carte nationale existante mais en téléchargement statique, pas d'API par coordonnées.
      - 🇮🇹 Italie : carte des sols disponible via ESDAC (Commission européenne), en téléchargement statique, pas d'API live.
      - 🇪🇺 Europe transversal : **ESDAC/LUCAS** (Commission européenne) — plus de 70 000 échantillons harmonisés à l'échelle de l'UE, riche mais orienté téléchargement de jeux de données, pas requête en direct par coordonnées.
      - **Conclusion** : "une API différente par pays" ne fonctionne bien que pour les USA. Pour France/Espagne/Italie/UE, le vrai chemin serait de télécharger ces jeux de données une fois (LUCAS pour l'Europe, éventuellement les fichiers bruts SoilGrids — restent téléchargeables même API live en pause) et de les héberger nous-mêmes pour interroger localement, plutôt que de dépendre d'un service externe par pays — cohérent avec l'approche déjà retenue pour la zone climatique, mais un chantier d'infrastructure nettement plus lourd (rasters mondiaux, pas un simple fichier de référence).
    - Chantier de données requis avant toute intégration réelle : fichier de référence essences locales/envahissantes par zone climatique (6 zones esquissées dans les brouillons), sourcé auprès d'inventaires forestiers nationaux et de listes officielles d'espèces envahissantes — actuellement seulement 10 pays de démonstration, la vraie version couvrirait les ~215 pays déjà suivis par `co2_emissions`
- Stockage externalisé (S3) à envisager si un vrai upload de fichiers est ajouté un jour
- Ajustement automatique de la hauteur de l'iframe du kit de communication web (`postMessage` entre l'iframe et la page) — actuellement une hauteur fixe généreuse, fonctionnelle mais pas parfaitement adaptative
