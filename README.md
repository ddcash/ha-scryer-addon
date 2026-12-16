# Home Assistant Add-on: Scryer

Runs [Scryer](https://www.scryer.media/scryer), a media manager for movies, TV
and anime, on Home Assistant OS or Supervised (amd64 and aarch64). It wraps the
official `ghcr.io/scryer-media/scryer` image. It opens from the Home Assistant
sidebar through Ingress.

## Install

**Local add-on:** copy the `scryer` folder to the `addons` share on your Home
Assistant machine, then open **Settings → Add-ons → Add-on store → ⋮ → Check
for updates** and install **Scryer** from **Local add-ons**.

**Repository (after this is pushed to GitHub):** add the repository URL under
**Add-on store → ⋮ → Repositories**.

See [scryer/DOCS.md](scryer/DOCS.md) for setup and options.

Scryer is GPL-3.0 and is developed by its own authors.
