# Google OIDC provider — manual setup

These steps only need to run once per Ory project. Total time: ~10 minutes.

## 1. Create a GCP iOS OAuth client

1. Open https://console.cloud.google.com/apis/credentials
2. Create credentials → **OAuth client ID** → Application type **iOS**
3. Name: `Kratos native sample (iOS)`
4. Bundle ID: `com.ory.kratosnativesamples.SampleApp`
5. Click **Create**. Copy:
   - **Client ID** — looks like `<digits>-<hash>.apps.googleusercontent.com`
   - **iOS URL scheme** — looks like `com.googleusercontent.apps.<hash>-<digits>`
   (This is the reversed client ID.)

## 2. Update `.env`

```
GOOGLE_IOS_CLIENT_ID=<digits>-<hash>.apps.googleusercontent.com
GOOGLE_REVERSED_CLIENT_ID=com.googleusercontent.apps.<hash>-<digits>
```

Then run `./scripts/generate-secrets.sh` so the iOS app picks up the values.

## 3. Add the Google provider to Ory

> **Console UI is the recommended path.** The Ory CLI's `ory patch identity-config` is confused by having both a `ORY_PROJECT_API_KEY` (runtime token) in the environment and a `~/.ory-cloud.json` workspace OAuth session — it returns "project API key is set but project flag is also set" regardless of which one we try. The CLI script (`./scripts/bootstrap-dev-project.sh google`) is left in the repo for when this is fixed upstream.

### Manual (recommended)

1. Open https://console.ory.sh/projects/be991127-3dc3-4fcf-a097-9d755dc9da42/social-signin
   (replace the project ID if you're using a different Ory project).
2. Click **Add Social Sign-In Provider** → **Google**.
3. Set:
   - **Client ID**: paste your `GOOGLE_IOS_CLIENT_ID` value
   - **Client secret**: leave blank (iOS clients don't have one)
   - **Mapper**: paste the entire contents of `scripts/oidc-mapper-google.jsonnet`
   - **Scope** (additional): `email profile openid`
   - **Additional id_token audiences**: leave empty — the iOS client ID IS the `aud` claim Google issues
4. **Save**.

### CLI (reference, currently broken)

```bash
./scripts/bootstrap-dev-project.sh google
```

This base64-encodes the Jsonnet mapper and patches `selfservice.methods.oidc.config.providers`. It fails today with the auth-conflict error described above; once the CLI either accepts both auth types or the workaround is found, this is the one-shot path.

## 4. (Sanity check) the audience invariant

Google issues id_tokens with `aud = <iOS client ID>`. Either:
- the provider's `client_id` IS the iOS client ID (recommended), or
- the iOS client ID appears in `additional_id_token_audiences`.

The bundle ID is **not** an audience; do not put it in either field.
