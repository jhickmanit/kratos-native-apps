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

The Ory CLI can patch the project config in one shot. From the repo root:

```bash
./scripts/bootstrap-dev-project.sh google
```

This patches `selfservice.methods.oidc.config.providers` with the `google` provider, your `GOOGLE_IOS_CLIENT_ID` as the `client_id`, and a base64-encoded copy of `oidc-mapper-google.jsonnet` as the `mapper_url` data URI.

If the CLI step fails, the equivalent manual steps:

1. Open https://console.ory.sh/projects/<id>/social-signin
2. Add provider → Google
3. Set:
   - **Client ID**: `<contents of GOOGLE_IOS_CLIENT_ID>`
   - **Client secret**: leave blank (iOS clients don't have one)
   - **Mapper**: paste the contents of `scripts/oidc-mapper-google.jsonnet`
   - **Additional scopes**: `email profile openid`
   - **Additional id_token audiences**: empty (the client_id IS the audience)

## 4. (Sanity check) the audience invariant

Google issues id_tokens with `aud = <iOS client ID>`. Either:
- the provider's `client_id` IS the iOS client ID (recommended), or
- the iOS client ID appears in `additional_id_token_audiences`.

The bundle ID is **not** an audience; do not put it in either field.
