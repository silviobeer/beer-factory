---
result: fail
profile: hub
stage: prototype
errors: [SITEMAP-HTML-STALE]
---

A node title changed in `sitemap.json` after `sitemap.html` was generated. The hash in the HTML meta tag no longer matches. Fix: `chain proto sitemap`.
