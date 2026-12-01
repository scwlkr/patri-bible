# Patri Bible

[![Part of WLKR.SI](https://wlkr.si/brand/part-of-wlkr-si-light.svg#gh-light-mode-only)](https://wlkr.si)
[![Part of WLKR.SI](https://wlkr.si/brand/part-of-wlkr-si-dark.svg#gh-dark-mode-only)](https://wlkr.si)

Patri Bible is a Scripture reader for web and iPhone. This source edition includes verified King James Version reading, local Exact search, highlights, saved passages, reading places and portable local profiles. It runs without an account. Hosted Search, PatriAI, Pocket Search and online profiles are outside this source edition.

[Hosted reader](https://patribible.com) · [iPhone app](https://apps.apple.com/us/app/patri-bible/id6796825581) · [Support](https://patribible.com/support)

## Read on the web

Use Node.js 26 and npm 11.

```sh
npm ci
npm run corpus:prepare
npm run dev
```

Open the URL Vite prints. Choose a book and chapter, or open **Exact search** to find words in Scripture. Run `npm run typecheck` and `npm run build` for the production build. Use `npm run preview` to read that build locally. A static host should serve `dist/` with passage links rewritten to `index.html`.

## Read on iPhone Simulator

Use Xcode with Swift 6.2 or later and an iOS 18 or later Simulator runtime. From the repository root, run `npm run corpus:prepare`. Open `ios/PatriBible.xcodeproj`, select the **PatriBible** scheme and an iPhone Simulator, and choose **Run**. The simulator build uses its own bundle identifier and requires no signing team. Once built, the iPhone reader and Exact work offline.

Preparation downloads a pinned copy of the public KJV release from patribible.com, checks each file's SHA-256, and stages platform resources locally. The readers verify the signed release and corpus before displaying Scripture. The initial download uses the published U.S. delivery service. No provider credentials or private repositories are needed.

## Licenses

The original software is [MIT licensed](LICENSE). The [third-party notices](THIRD-PARTY-NOTICES.md) cover Scripture, the bundled fonts and brand assets.
