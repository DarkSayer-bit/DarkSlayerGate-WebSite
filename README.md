# DarkSlayerGate-WebSite

Site dynamique et sécurisé propulsé par **Hono** et **Cloudflare Workers** (avec **Workers Static Assets**).

## Contenu du site
Page de présentation de **DarkSlayer Gate**, le pare-feu réseau visuel pour macOS : fonctionnalités, captures d'écran réelles de l'app, vie privée, disponibilité et FAQ. Thème de l'app (noir + orange), logo et icône DSG.

- `public/index.html` : la page en anglais (langue par défaut).
- `public/fr/index.html` : la version française (lien EN/FR dans la barre du haut).
- `public/styles.css` : le thème, sans police ni ressource externe (compatible avec la CSP stricte du Worker).
- `public/app.js` : menu mobile et agrandissement des captures.
- `public/img/` : logo, icônes (favicon, apple-touch-icon, image de partage) et `captures/` (captures de l'app).

- `docs-draft/` : documentation utilisateur détaillée avec captures, **non publiée** (hors de `public/`, donc jamais servie par le Worker). À ouvrir localement : `docs-draft/index.html` (anglais) et `docs-draft/fr/index.html` (français).

Le site est 100 % statique : `public/` peut aussi être servi tel quel (GitHub Pages, n'importe quel hébergeur).

## Structure
- `src/index.ts` : Application Hono (en-têtes de sécurité CSP/HSTS, routes `/api/health` et `/api/contact`, service des assets statiques).
- `public/` : Frontend statique (`index.html`, `styles.css`, `app.js`).
- `wrangler.jsonc` : Configuration Cloudflare Workers.

## Déploiement sur Cloudflare depuis GitHub
1. Ouvrir ce dossier dans **GitHub Desktop** (*File → Add Local Repository*) et cliquer sur **Publish repository**.
2. Dans le dashboard **Cloudflare** → **Workers & Pages** → **Create** → **Import a repository**, sélectionner `DarkSayer-bit/DarkSlayerGate-WebSite`.
3. Commande de build : `npm install` (ou laisser vide si géré automatiquement) et commande de déploiement : `npx wrangler deploy`.

## Déploiement automatique
Chaque commit sur `main` déclenche un build Cloudflare Workers Builds (application GitHub « Cloudflare Workers and Pages ») qui lance `npx wrangler deploy`. Site en ligne : https://darkslayergate-website.darkslayer-gate.workers.dev
