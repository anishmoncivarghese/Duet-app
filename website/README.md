# myduet.app — marketing site

React + Vite + Tailwind v4 + motion. Pages: home (hero, features, how-it-works,
privacy panel, FAQ + scripted chat concierge) and /privacy (the App Store
privacy-policy URL).

## Develop
npm install && npm run dev

## Build
npm run build   # outputs dist/

## Deploy (pick one, then point the myduet.app domain at it)
- Cloudflare Pages / Netlify / Vercel: connect the repo, build command
  `npm run build`, output `dist`, root directory `website`.
- SPA redirects are preconfigured (_redirects for Netlify/CF, vercel.json).

App screenshots: drop into public/screens/ and add a gallery section later.
