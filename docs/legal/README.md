# Legal templates

These are templates, not legal advice. They describe what the template stack does out of the box. Your app will differ. Have each app's documents reviewed for the countries where you offer it before you publish them.

## Status for Sill

`privacy-policy.md` and `terms-of-service.md` are filled in for Sill (2026-12-22): operated by Zachary Yao as an individual, Philippine law, 13+. A lawyer has not reviewed them. The website repo renders them with `publish/render.py`; editing them here does not change the live pages until the site is rebuilt and deployed.

Open before a public launch:

- Name the production AI provider, and re-check every "test build" sentence.
- Confirm each provider's data processing terms and the safeguard used for transfers outside the EU and UK.
- The PC bridge shares one set of connections and stores tokens unencrypted. Do not give it to other testers.
- `App/PrivacyInfo.xcprivacy` still lists email, name, purchases and analytics, which the app does not collect today.
- `data-flow-inventory.md` and `subprocessors.md` still describe the template's full stack, including services that are off.

## Files

| File | What it is |
|---|---|
| `privacy-policy.md` | Privacy Policy template for the stack (Supabase, PostHog after consent, RevenueCat, Resend, Apple). |
| `terms-of-service.md` | Terms of Service template, including auto-renewing subscription and Apple App Store terms. |
| `data-flow-inventory.md` | Every data item the template collects, where it goes, why, legal basis, retention, and how it is deleted. Fill this in first; the policy is written from it. |
| `subprocessors.md` | The vendors, what each receives, region notes, and where to find each DPA. |
| `policy-lessons.md` | Rules for writing a policy that stays true. Read before editing. |
| `change-notice-template.md` | Banner, in-app, and email copy for a material policy change. |
| `publish/` | `render.py` turns the Markdown into HTML pages; `README.md` covers hosting. |

## Fill the placeholders

| Placeholder | Example |
|---|---|
| `{{APP_NAME}}` | the app's display name |
| `{{COMPANY_LEGAL_NAME}}` | the person or company that operates the app, with its postal address if the law requires it |
| `{{CONTACT_EMAIL}}` | a monitored support or privacy inbox |
| `{{WEBSITE}}` | the domain where the policy pages are hosted, without `https://` |
| `{{EFFECTIVE_DATE}}` | the date the documents take effect |
| `{{GOVERNING_LAW}}` | the country or state whose law governs the Terms |
| `{{MIN_AGE}}` | minimum age, for example 13 or 16 |

Search for `{{` to find every placeholder. `publish/render.py` refuses to render while any remain.

Sections marked `<!-- OPTIONAL -->` cover features the template does not ship on by default (feedback board, push or Live Activities). Delete them if your app does not use the feature. Keep them, and fill them in, if it does.

## Before you publish

1. Update `data-flow-inventory.md` for your app: add every synced table, event, and vendor you added.
2. Rewrite the policy from the inventory. Remove anything the app does not do.
3. Check the App Store privacy label against the policy.
4. Confirm each vendor's region and DPA in `subprocessors.md`.
5. Have the documents reviewed.
6. Render with `publish/render.py` and host the pages.
