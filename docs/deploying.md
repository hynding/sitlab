# Deploying to DreamHost

`.github/workflows/deploy.yml` builds and tests on every pull request, and deploys on a push:

| Branch | GitHub environment | cms-php | web |
| --- | --- | --- | --- |
| `dev` | `dev` | not from here: https://api-dev.sitlab.dev runs on CAMIS and ships from a separate deploy repository | `~/domains/dev/sitlab/dev` (https://dev.sitlab.dev) |
| `main` | `production` | `~/domains/dev/sitlab/api` (https://api.sitlab.dev) | `~/domains/dev/sitlab/www` (https://www.sitlab.dev) |

"Run workflow" (Actions tab) redeploys a branch the same way. `apps/cms-node` is never deployed: it
exists for local conformance runs only.

A deploy builds cms-php on the runner (`composer install --no-dev`, the admin panel with
`php bin/strapi build`) and the PWA (`npm run build`), rsyncs both over SSH, writes the server's
`.env` from the `ENV_FILE` secret and runs `php bin/strapi migrations:run`, which also creates or
updates the tables for the content model.

## Publishing dev's web app from your machine

The deploy job publishes dev's PWA with `scripts/publish-web.sh dev`, and the same script publishes it
from your machine when Actions is slow or out of minutes. It needs bash, git, rsync, gh and Node 22 to 26 (the range in package.json).
Its settings are one file each in `~/.config/sitlab/dev/`, readable by you alone (`chmod 600`):
`ssh-host`, `ssh-user`, `ssh-key` (the private deploy key), `known-hosts` (the host's pinned key line),
`web-path` (the `WEB_PATH` folder, absolute or relative to the user's home), `api-url` and
`turnstile-site-key` (the `dev` environment's `API_URL` and `TURNSTILE_SITE_KEY` variables, which
`gh variable get NAME --env dev` prints), and optionally `site-url` (https://dev.sitlab.dev).

```sh
scripts/publish-web.sh dev               # build, check, show what changes, ask, publish
scripts/publish-web.sh dev --rollback    # put back the build that was live before
```

It publishes only what `origin/dev` holds in `apps/web`, and refuses to run while a deploy run for
`dev` is queued or running on GitHub, so the two never copy at the same time. Before it changes
anything it checks that the web folder holds a Sitlab build and no API app, stops if the site key is
missing or looks like the secret key, and shows what the copy would add, change and delete. It keeps
the build that was live in `.<folder>.previous` beside the web folder, which `--rollback` copies back.

## One-time DreamHost setup

1. **Web directories** (Panel → Websites → Manage, each site's settings): the two API sites must
   serve the app's `public/` folder, so set their web directory to
   `domains/dev/sitlab/api-dev/public` and `domains/dev/sitlab/api/public`. Otherwise `.env` and
   `vendor/` sit in the web root. The two web sites keep their folder as is.
2. **HTTPS** on all four sites (Let's Encrypt), with "Redirect HTTP to HTTPS" on.
3. **PHP 8.3** on the two API sites. The site setting does not change the `php` command over SSH, so
   the deploy runs `bin/strapi` with `/usr/local/php83/bin/php` (DreamHost's 8.3 build) when it exists,
   otherwise with `php`. If neither is 8.3, set the `PHP_BIN` variable to a PHP 8.3 binary.
   Over SSH, `/usr/local/php83/bin/php -m` must list `pdo_mysql`, `intl`, `gd`, `mbstring` and `sodium`.
4. **MySQL** (Panel → MySQL Databases): `sitlab_dev` and `sitlab_prod` on `mysql.sitlab.dev`, each
   with its own user. To point a local cms-php at one, add your IP to that user's allowable hosts.
5. **SSH deploy key**: the user that owns the sites needs shell (SSH) access. Make a key pair just for
   deploys and add the public half to that user's `~/.ssh/authorized_keys`:

   ```sh
   ssh-keygen -t ed25519 -C sitlab-deploy -f ~/.ssh/sitlab_deploy -N ''
   ssh-copy-id -i ~/.ssh/sitlab_deploy.pub <user>@<server>.dreamhost.com
   ```

   The private half (`~/.ssh/sitlab_deploy`) becomes the `DEPLOY_SSH_KEY` secret.
6. **Upload limits** (optional): DreamHost's PHP defaults cap uploads at a few MB. For larger media,
   create `~/.php/8.3/phprc` with `upload_max_filesize = 64M` and `post_max_size = 64M`.

## GitHub configuration

Settings → Environments: create `dev` and `production`. For `production`, consider "Deployment
branches: main only" and yourself as a required reviewer.

Secrets, in each environment:

| Secret | dev | production |
| --- | --- | --- |
| `DEPLOY_HOST` | the DreamHost server, e.g. `iad1-shared-b8-12.dreamhost.com` | same |
| `DEPLOY_USER` | the SSH user that owns the sites | same |
| `DEPLOY_SSH_KEY` | the private deploy key (whole file) | same |
| `API_PATH` | `/home/<user>/domains/dev/sitlab/api-dev` | `/home/<user>/domains/dev/sitlab/api` |
| `WEB_PATH` | `/home/<user>/domains/dev/sitlab/dev` | `/home/<user>/domains/dev/sitlab/www` |
| `ENV_FILE` | the cms-php `.env` for dev (below) | the cms-php `.env` for production |

Paths must be absolute (`/home/<user>/…`, not `~/…`).

Variables, in each environment:

| Variable | dev | production |
| --- | --- | --- |
| `API_URL` | `https://api-dev.sitlab.dev` | `https://api.sitlab.dev` |
| `PHP_BIN` | optional, default `/usr/local/php83/bin/php` if present, else `php` | optional |
| `TURNSTILE_SITE_KEY` | the Cloudflare Turnstile site key for the sign-up captcha | its own key, or the same widget with both hostnames |

`API_URL` is compiled into the PWA as `VITE_CMS_PHP_URL`. Never set a `VITE_*_TOKEN` for a deployed
build: anything `VITE_` ends up in the public JavaScript.

## ENV_FILE

Generate one file per environment from `apps/cms-php/.env.deploy.example`, with fresh secrets and
that environment's URL and database already filled in:

```sh
node scripts/init-env.mjs --deploy dev          # writes apps/cms-php/.env.dev
node scripts/init-env.mjs --deploy production   # writes apps/cms-php/.env.production
```

Both files are git-ignored. Fill in `DATABASE_USERNAME` and `DATABASE_PASSWORD` in each, and the
sign-up settings (below), then upload them:

```sh
gh secret set ENV_FILE --env dev        < apps/cms-php/.env.dev
gh secret set ENV_FILE --env production < apps/cms-php/.env.production
```

### Sign-ups

A new account must pass a captcha and then confirm its email address before it can sign in, so
nobody gets the Authenticated role's editing grants without both (`config/signup.php`):

- `TURNSTILE_SECRET_KEY`: create a Turnstile widget at https://dash.cloudflare.com → Turnstile for
  the PWA's hostname (dev.sitlab.dev). Its secret key goes here, its site key in the
  `TURNSTILE_SITE_KEY` variable. With the secret set and no site key, nobody can sign up.
- `SIGNUP_EMAIL_CONFIRMATION=true`, `SIGNUP_CONFIRMED_URL` (the PWA's `#/confirmed` page; the
  script fills it in) and `EMAIL_FROM`.
- `SMTP_*`: a DreamHost mailbox for `EMAIL_FROM` (panel → Mail → Manage Email), host
  `smtp.dreamhost.com`, port 465, the full address as username. Without `SMTP_HOST` the CMS falls
  back to sending directly, which shared hosting blocks.

The CMS applies these on boot to Settings → Users & Permissions → Advanced settings ("Enable email
confirmation", the redirect URL) and to the email templates' From address; changing them in the
admin lasts until the next deploy. Accounts that existed before keep working: they were created
confirmed.

The script never overwrites an existing file. Keep both files somewhere safe (a password manager):
rotating `ENCRYPTION_KEY` or `API_TOKEN_SALT` later breaks stored data and tokens.

## First deploy

1. Push `dev`. The run creates the tables in `sitlab_dev`.
2. Create the first admin straight away: until one exists, whoever opens `/admin` first can register
   as super admin. Open https://api-dev.sitlab.dev/admin and register, or over SSH:

   ```sh
   cd domains/dev/sitlab/api-dev && php bin/strapi admin:create-user \
     --email you@example.com --firstname Steve --password '<a strong password>'
   ```

3. Set what visitors and signed-in users may do: Settings → Users & Permissions → Roles.
   - **Public**: nothing. Stories are private to their owner, and ownership only filters requests
     made by a signed-in user, so `find` on Public would list everyone's stories.
   - **Authenticated**: nothing to do. The CMS grants it `find`, `findOne`, `create`, `update` and
     `delete` on Story, Character, Character-arc, Plot-line, Scene and Source, and Upload's
     `upload`, on the first boot after a deploy (`apps/cms-*/src/utils/role-grants.*`). It only
     adds missing grants; a grant in that list that you switch off comes back on the next deploy, so
     remove it from the list instead. Upload's `destroy` stays off: uploaded files have no owner
     yet, so it would let any user delete any file. Each user sees and edits only their own
     documents (README, "Ownership").

   Anyone can sign up from the PWA, behind a captcha and an emailed confirmation link ("Sign-ups"
   above). To close sign-ups, turn off "Enable sign-ups" under Settings → Users & Permissions →
   Advanced settings. Content created before ownership has no
   owner, so nobody sees it in the PWA until you set its Owner in the admin panel.
4. Check https://api-dev.sitlab.dev/api/stories and https://dev.sitlab.dev, then repeat with `main`
   for production.
