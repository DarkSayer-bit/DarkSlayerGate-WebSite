# DarkSlayer-WebSIte

Site dynamique et sécurisé propulsé par **Hono** et **Cloudflare Workers** (avec **Workers Static Assets**).

## Structure
- `src/index.ts` : Application Hono (en-têtes de sécurité CSP/HSTS, routes `/api/health` et `/api/contact`, service des assets statiques).
- `public/` : Frontend statique (`index.html`, `styles.css`, `app.js`).
- `wrangler.jsonc` : Configuration Cloudflare Workers.

## Déploiement sur Cloudflare depuis GitHub
1. Ouvrir ce dossier dans **GitHub Desktop** (*File → Add Local Repository*) et cliquer sur **Publish repository**.
2. Dans le dashboard **Cloudflare** → **Workers & Pages** → **Create** → **Import a repository**, sélectionner `DarkSayer-bit/DarkSlayer-WebSIte`.
3. Commande de build : `npm install` (ou laisser vide si géré automatiquement) et commande de déploiement : `npx wrangler deploy`.
