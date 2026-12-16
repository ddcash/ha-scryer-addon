# Scryer

## First start

1. On the **Configuration** tab, set `admin_password`.
2. Start the add-on and turn on **Show in sidebar**.
3. Open **Scryer** in the sidebar and sign in as `admin` with that password.

The add-on finishes Scryer's first-run setup for you, so the password becomes
the `admin` password. Scryer's own first-run screen cannot be used here: it is
blocked when Scryer is served under a path. Changing the option later does not
change the password; change it inside Scryer. If you lose it, add
`SCRYER_RECOVERY_ADMIN_PASSWORD` under `env_vars`, restart, and follow Scryer's
recovery sign-in. Do not set `SCRYER_ADMIN_PASSWORD` for the first start.

## Access

- **Sidebar (Ingress):** works wherever you can reach Home Assistant, including
  remotely. You sign in to Scryer as well as Home Assistant. The sidebar entry
  is shown to Home Assistant administrators.
- **Port 8080:** direct access for other apps and API clients. A browser is
  redirected to a longer address, which is expected. Clear the port under
  **Network** if you do not need it; the add-on watchdog uses it, so turn the
  watchdog off too.

## Folders

The add-on can read and write Home Assistant's `/media` and `/share` folders.
Keep your download folder and libraries under the same one of the two, because
hard links do not work across mounts. For example:

- `/media/movies`, `/media/tv`, `/media/anime`, `/media/downloads`

A download client running elsewhere (another add-on or machine) must see the
same files, or you need path mappings in Scryer.

## Options

| Option | Purpose |
| --- | --- |
| `movies_path`, `series_path`, `anime_path` | Default library folders |
| `puid`, `pgid`, `umask` | User, group and file mask Scryer runs with. `0` is root, which Home Assistant's media folders usually need |
| `log_level` | `trace` to `error` |
| `admin_password` | Password for `admin`, used on first start only |
| `public_url` | Origin only, such as `https://scryer.example.com`, when behind a reverse proxy |
| `env_vars` | Any other `SCRYER_*` variable or `RUST_LOG` |

## Data and backups

The database, `encryption.key` (which protects your saved passwords and API
keys) and settings are in the add-on config folder
(`/addon_configs/<repo>_scryer`). Home Assistant backups include it and stop the
add-on while copying.

## Not included

- **Weaver** (Scryer's optional download client) is not bundled.

## Updating

A GitHub Actions job checks for a new Scryer release every six hours. It builds
the add-on with that release, tests it on amd64 and aarch64, and publishes the
new add-on version only if the tests pass. If they fail, the add-on stays on the
previous version and an issue is opened in the repository.

To install updates without clicking, turn on **Auto update** on the add-on's
page. Home Assistant can take a few hours to notice a new version.

Scryer may change its database during an update, so keep Home Assistant backups.

For a change to the add-on itself, raise the fourth number of `version` in
`config.yaml` and add a `CHANGELOG.md` entry.
