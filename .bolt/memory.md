# Project memory

## Product intent & audience

- Static website project (plain HTML files, no build step or package installation required).
- Three main pages: home page, merchant dashboard, and admin dashboard — suggesting a commerce/merchant management product with an admin-facing side.
- Arabic-language project; user communicates in Arabic; UI assumed Arabic-facing.

## Brand personality & voice

- Not yet inferred beyond Arabic communication.

## Visual design & UX direction

- Not yet inferred; pages exist with full content but no documented styling patterns yet.

## Decisions, constraints & rationale

- Architecture is a static site with direct HTML files — no bundler, no dependencies, no `package.json` needed.
- An empty `package-lock.json` (86 bytes) appeared in the project; it's unused and harmless — likely from a failed install attempt. Flagged to user as safe to delete later (was left untouched at their request).
- User prefers read-only operations when explicitly requested (e.g., inspection without modification); respect such constraints per turn.

## Open questions & assumptions

- Assumption: the site needs no server-side backend; dashboards appear to be static pages (verify whether they consume APIs or local data).
- Assumption: notifications, icons, and map files present imply PWA-like assets and map integration — confirm purpose.
- Whether the empty `package-lock.json` should be removed is pending user decision.
- No `.bolt/prompt` global instructions exist yet; nothing to defer to there.