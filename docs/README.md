# Feature: browse (Home)

Start with [`../CLAUDE.md`](../CLAUDE.md) (rules + stack), then:

- [Design](design.md) — Claude Design links, tokens → code, screen checklist
- [Getting started](getting_started.md) — run the app, env files
- [Backend](backend.md) — Supabase: setup, credentials, deploys, rules
- [Release & CI/CD](release.md) — how merging to `main` ships to the stores
- [Content (menu data)](content.md) — tables, editing drinks in Supabase Studio, photos, recipes
- [Content guide](content_guide.md) — writing any item: «يعني» rules, details by kind (recipe, story, usage), adding a section
- [Deep links](deep_links.md)
- [Security](security.md) — what is tested and how
- [Decisions](decisions/) — why the stack looks the way it does; [photo thumbnails](decisions/0002-photo-thumbnails.md); [drink cards say what a drink is](decisions/0003-drink-card-meaning.md); [Home header for many sections](decisions/0004-home-header.md); [Home section tabs, a page at a time](decisions/0006-home-section-tabs.md)
- [Designs](designs/) — approved specs for big features, reviewed with EGM
  ([getting started](getting_started.md) → "Design reviews")

## Roadmap
Build in this order, one feature per PR (each with tests, doc and demo):

| # | Feature | Status |
|---|---|---|
| 1 | `catalog_sync` — the menu downloads once and works offline | ✅ |
| 2 | `browse` — Home: category chips and drink cards | ✅ |
| 3 | `item_details` — drink page: traits, similar drinks (prices hidden) | ✅ |
| 4 | `smart_search` — by name or description, offline | ✅ |
| 5 | `pronunciation` — hear the drink's name (barista + original), the play pill on cards and the drink page | ✅ |
| 6 | `favorites` — hearts, a Favorites tab (brings the tab bar), the long-press preview | ✅ |
| 7 | `recipes` — «طريقة التحضير»: the cup's layers to scale and the steps, from the long-press preview | ✅ |
| 8 | `welcome` — the first-open welcome: three pages, then Home | ✅ |
| 9 | `menu_scan` — «صوّر المنيو»: one photo of a menu, read on the phone, every drink on it as a card (behind `Flags.menuScanner`, on for everyone) | ✅ |

Update the status here when a feature merges.

## Features
- [Catalog sync (offline menu)](features/catalog_sync.md)
- [Browse (Home)](features/browse.md)
- [Item details](features/item_details.md)
- [Smart search](features/smart_search.md)
- [Favorites (hearts, tab, long-press preview)](features/favorites.md)
- [Recipes («طريقة التحضير»: the cup to scale, step by step)](features/recipes.md)
- [Welcome (first open)](features/welcome.md)
- [Menu scanner («صوّر المنيو»: a menu photo → its drinks)](features/menu_scan.md)
- [Pronunciation](features/pronunciation.md)
- [App update gate](features/app_update.md)
- [Settings (language & theme)](features/settings.md)
- [Store rating prompt](features/review_prompt.md)
- [Usage-data consent](features/consent.md)
