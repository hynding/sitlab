# Sitlab

A creative lab for developing characters, stories, plot lines, humor and drama, character arcs,
storyboards and screenplays, drawing on researched public sources. It is an installable PWA backed by
a Strapi CMS.

Sitlab is also the first real application of [strapi-php](https://github.com/hynding/strapi-php).
The same content model runs on two backends side by side:

| App | What | Port |
| --- | --- | --- |
| `apps/cms-php` | strapi-php (the CMS Sitlab uses) | 1337 |
| `apps/cms-node` | Strapi on Node, the same version (the reference) | 1338 |
| `apps/web` | the PWA (Vite + React + TypeScript, `vite-plugin-pwa`) | 5173 |

Anything that behaves differently between the two CMS apps is a strapi-php bug to fix upstream.

## Layout

```
schema/                  the content model, the one place to edit it (Strapi schema.json format)
  api/<type>/content-types/<type>/schema.json
  components/story/*.json
apps/cms-php/            strapi-php project (create-strapi-app, vanilla template)
apps/cms-node/           Strapi project (npx create-strapi-app@5.56.0, TypeScript)
apps/web/                the PWA
conformance/             HTTP fixtures run against both CMS apps, with a response diff
scripts/sync-schema.mjs  copies schema/ into both apps (and --check, --pull)
scripts/init-env.mjs     creates each CMS app's .env with fresh secrets
```

## Content model

| Type | Holds |
| --- | --- |
| Story | title, logline, synopsis, format, genre, status; its characters, plot lines, scenes and sources |
| Character | name, role, summary, backstory, portrait, traits (component) |
| Character arc | one character's change across one story: start and end state, beats |
| Plot line | A/B/C plot, subplot or running gag, with beats tagged by mood (humor, drama, tension...) |
| Scene | position, location, time of day, summary, screenplay text, storyboard frames |
| Source | researched public material: URL, kind, publisher, license, date accessed, notes |

Every type also has a private `owner`, the user who created it (see [Ownership](#ownership)).

## Getting started

Needs PHP 8.3 (`pdo_sqlite`, `intl`, `gd`), Composer, and Node 20+.

```sh
npm run setup        # .env files with fresh secrets, composer + npm installs
npm run dev:php      # strapi-php admin at http://localhost:1337/admin
npm run dev:node     # Strapi admin at http://localhost:1338/admin
npm run dev:web      # the PWA at http://localhost:5173
```

Create an admin in each CMS on first visit. The content API is closed by default: for the PWA, create
an API token in each admin (Settings > API Tokens) and put it in `apps/web/.env.local`
(see `apps/web/.env.example`).

To edit in the PWA, sign up from it. On a deployed app, sign-up asks for a captcha (Cloudflare
Turnstile, `src/middlewares/captcha.*`) and the new account cannot sign in until its email is confirmed
(`config/signup.*`, `src/utils/signup-settings.*`; docs/deploying.md, "Sign-ups"); locally both are
off. Both CMSs grant the Authenticated role what the PWA needs when
they boot (`src/utils/role-grants.{php,ts}`): `find`, `findOne`, `create`, `update` and `delete` on
Story, Character, Character-arc, Plot-line, Scene and Source, and Upload's `upload` (for storyboard
images). Bootstrap only adds missing grants, never removes any; to take one away for good, remove it
from that list in both apps. Upload's `destroy` stays off: it would let any user delete any file (see
[Ownership](#ownership)); the PWA's clean-up of discarded uploads then just leaves them in the media
library. A story's page (`#/stories/<documentId>`) is its workspace: details, characters with traits,
character arcs (start and end state, turning points), plot lines with beats tagged by mood, scenes in
order with their cast, plot lines, storyboard and screenplay, and research.
`conformance/fixtures/workspace.json` and `arcs-and-storyboards.json` replay the requests it makes.

**Write screenplay** (Scenes) opens the screenplay editor (`#/stories/<documentId>/screenplay`): every
scene in order as one script in standard screenplay layout, with no content-model change. A scene's
heading is its location and time of day, and its body is the scene's `screenplay` field, which holds
[Fountain](https://fountain.io) text.

- **Formatted** view edits line by line like a screenwriting app: Enter starts the next element
  (character → dialogue → action), Tab and Shift+Tab change the element type, Shift+Enter breaks a line,
  and a story character's name typed in capitals becomes a cue. Cues suggest the story's characters.
- **Fountain** view edits each scene's body as plain Fountain. Both views save the same text, and
  Fountain the editor has no element for (notes, sections, centered text, `!`/`@`/`>` forcing) is kept.
- Edits save a second after typing stops. Saving adds every story character who speaks in a scene to
  that scene's cast; a speaker who is not a character yet gets a "+ Name" chip that adds them.
- **Import .fountain** adds a file's scenes after the story's: each scene heading becomes a scene
  (location, time of day, a title from the place), `=` synopsis lines become its summary, text before
  the first heading goes to the first scene, and speakers who are story characters join its cast.
- **Export .fountain** (here and on the Scenes section) downloads the story as one Fountain file: a
  title page, then each scene's heading (one that does not start with INT./EXT. gets Fountain's leading
  dot), summary as a synopsis line (`=`) and text. Highland, Fade In, WriterSolo, Slugline and Final
  Draft open it, and Import reads it back scene for scene.
- **Print / PDF** prints in screenplay format (US Letter, Courier 12pt, 1.5in left margin) with a title page.

The editor needs no grants beyond the workspace's. `conformance/fixtures/screenplay.json` replays its
requests as a signed-in writer, and `npm --prefix apps/web test` runs the Fountain parser's tests.

The Research section searches Wikipedia or Wikidata from the browser (no CMS code involved; set
`VITE_RESEARCH_LANG` for another Wikipedia language) and keeps what you attach as a Source: title, URL,
excerpt, thumbnail, Wikidata id, a topic (person, place, era, event, organization, work) and a period
read from Wikidata (birth and death, start and end, inception), with publisher and licence
(Wikipedia CC BY-SA 4.0, Wikidata CC0). A source can be linked to any of the story's characters and
scenes, which then show it as a chip. `conformance/fixtures/research.json` replays those requests.

Both CMS apps use SQLite (`apps/*/.tmp/data.db`) for now. The deployed app will use MySQL: set
`DATABASE_CLIENT=mysql` and the `DATABASE_*` connection variables; the Node app also needs the
`mysql2` package then.

`main` deploys cms-php and the PWA to DreamHost through GitHub Actions, and `dev` deploys the PWA
only; see [docs/deploying.md](docs/deploying.md).

## Ownership

Each Story, Character, Character arc, Plot line, Scene and Source belongs to the user who created
it, so sign-ups can be open. With a users-permissions sign-in (the PWA's), a user:

- lists only their own documents (`GET /api/stories` and the rest are filtered by owner);
- gets a 404 for anyone else's document, on `GET` and `PUT`; a `DELETE` of it deletes nothing and
  answers 204, as for a document that does not exist;
- can only link documents they own: connecting someone else's story, character or scene is a 400
  `Document with id "…" not found`, so nobody can add a scene to another person's story.

`owner` is set on create and is private: the content API never shows it and refuses it in a body,
`filters` or `populate` (400 `Invalid key owner`). API tokens and the admin panel are not
restricted, and the admin panel is where an owner is changed.

The rules live in one service wrapper, `apps/cms-node/src/utils/ownership.ts` and
`apps/cms-php/src/utils/ownership.php`, used by each type's service (`src/api/*/services/*`), so the
core controllers still do validation, sanitizing and responses. It applies to any type whose schema
has an `owner` relation to `plugin::users-permissions.user`. `conformance/fixtures/ownership.json`
signs up two users and checks all of the above.

Content created before ownership has no owner, so no signed-in user sees it: set its Owner in the
admin panel. Uploaded files have no owner yet: anyone signed in can attach a file by id, and with
Upload's `destroy` granted, delete any file.

## The CAMIS backend

The dev API (https://api-dev.sitlab.dev) runs on the same model generated by
[CAMIS](https://github.com/hynding/camis), from a separate deploy repository, so its project files
no longer live here. The PWA and the conformance suite talk to it like the other two apps: point
`CMS_CAMIS_URL` (and `VITE_CMS_CAMIS_URL` for the PWA) at a CAMIS build of this model.

## Changing the content model

1. Edit `schema/` (or edit in one app's Content-Type Builder, then `node scripts/sync-schema.mjs --pull php`
   or `--pull node`).
2. `npm run schema:sync` copies it into both apps and adds a default router, controller and service
   for any new type. Custom code in either app is never overwritten.
3. `npm run schema:check` fails if the apps and `schema/` disagree.

## Conformance

With both CMS apps running:

```sh
npm run conformance                    # every fixture, both backends
node conformance/run.mjs --only php    # one backend
node conformance/run.mjs validation    # fixtures whose name contains "validation"
node conformance/run.mjs --only php,camis   # strapi-php and CAMIS
```

The runner signs in to each admin (registering `admin@sitlab.local` on a fresh database; override
with `CONFORMANCE_ADMIN_EMAIL` / `CONFORMANCE_ADMIN_PASSWORD`), creates a temporary API token, runs
`conformance/fixtures/*.json`, and deletes the token. Each step is checked against its `expect`, and
the backends' responses are diffed against the reference (Strapi on Node when it runs, otherwise the
first one listed) with ids and timestamps masked. A backend can take a token instead of signing in
(`CMS_PHP_TOKEN`, `CMS_NODE_TOKEN`, `CMS_CAMIS_TOKEN`).

A step runs with the API token unless it sets `auth`: `"none"` sends no credentials, and a saved
value such as `"{{alice}}"` (the `jwt` of a sign-up) acts as that user. A fixture's `grants` are
switched on for the Authenticated role first, keeping the role's other permissions, so
`ownership.json` leaves the Authenticated role with the grants the PWA needs. In the diff, a JWT
is compared by its claim names, and a saved value quoted in a message by its name.

### Known differences

- **Plugins enabled by default**: `hynding/strapi-php` is one package, so it also enables GraphQL,
  documentation and sentry, which a vanilla Node app does not have. `apps/cms-php/config/plugins.php`
  turns them off.

## Versions

Both CMS apps track Strapi **5.56.0**, the version strapi-php mirrors. Each app's `package.json`
pins every `@strapi/*` package to 5.56.0 with `overrides`: without them npm resolves some internal
`@strapi/*` dependencies to a newer release, which in the Node app made a 403 come back as a 500.

strapi-php is not on Packagist yet, so `apps/cms-php/composer.json` pulls `hynding/strapi-php` from
GitHub (`dev-main as 5.56.0-beta.1`). Once it is tagged and published, switch to `"^5.56"` and drop
the `repositories` entry.
