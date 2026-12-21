# TindaGrid Backend (Hono Single-Runtime Monolith)

Single-runtime TypeScript API powered by [Hono](https://hono.dev/) on Node.js with Prisma (Neon PostgreSQL + PostGIS) and Cloudflare R2.

## Modules

All domain modules run in one process (`src/app.ts` -> `src/index.ts`):

- `/auth` — Merchant registration, PIN login, security-question PIN recovery, JWT refresh
- `/sync` — Offline-first delta push/pull, cloud disaster restore, companion barcode scanner relay
- `/catalog` — Master Philippine sari-sari barcode registry and crowdsourced contributions
- `/storefront` — Public store pages, PostGIS nearby search (with Haversine fallback), R2 cover uploads
- `/b2b` — API-key-protected FMCG brand velocity, pricing benchmarks, and tingi ratio insights

## Commands

```bash
npm install
npm run prisma:generate
npm run dev        # Watch mode on http://localhost:3000
npm run build      # Compile TypeScript to dist/
npm run start:prod # Run dist/index.js
npm run test       # Run Vitest suite
npm run lint       # Run oxlint
```
