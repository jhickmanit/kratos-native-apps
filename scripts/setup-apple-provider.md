# Sign in with Apple — manual setup

These steps require a paid Apple Developer account ($99/year). Without it,
the iOS code still compiles + the wire-format tests pass; only the live
end-to-end sign-in against Ory is blocked.

Total time: ~20 minutes.

## 1. Create an Apple Service ID

1. Open https://developer.apple.com/account/resources/identifiers/list
2. **+** → **Services IDs** → Continue.
3. Description: `Kratos native sample`
4. Identifier: `com.ory.kratosnativesamples.SampleApp.signin`
   (or any reverse-domain string; copy this — it's the `client_id` in Ory)
5. Continue → Register.
6. Click into the new Service ID → enable **Sign In with Apple** → Configure:
   - **Primary App ID**: pick `com.ory.kratosnativesamples.SampleApp`
     (must match the iOS app's bundle ID).
   - **Domains and Subdomains**: your Ory project's SDK URL host, e.g.
     `<slug>.projects.oryapis.com`
   - **Return URLs**: leave blank for now — fill in step 6.
7. Save.

## 2. Create a Sign In with Apple key

1. https://developer.apple.com/account/resources/authkeys/list
2. **+** → name `Kratos native sample SiwA` → enable **Sign In with Apple** →
   Configure → pick the same Primary App ID.
3. Continue → Register → **Download** the `.p8` file. **You can only
   download once.** Note the **Key ID**.

## 3. Find your Apple Team ID

Top-right of any Apple Developer Portal page, under your name. It's a
10-character alphanumeric like `ABCD1234EF`.

## 4. Update `.env`

```
APPLE_SERVICE_ID=com.ory.kratosnativesamples.SampleApp.signin
APPLE_TEAM_ID=ABCD1234EF
APPLE_KEY_ID=XYZW5678GH
APPLE_PRIVATE_KEY_PATH=/absolute/path/to/AuthKey_XYZW5678GH.p8
```

`*.p8` is gitignored. Keep the file outside the repo.

Run `./scripts/generate-secrets.sh` so iOS picks up the Service ID.

## 5. Configure the Apple provider in Ory

1. Open https://console.ory.sh/projects/$ORY_PROJECT_ID/social-signin
2. **Add Social Sign-In Provider** → **Apple**.
3. Set:
   - **Provider ID**: `apple` (override the auto-generated suffix; this
     matches what the iOS code submits via `AppleSignInClient.providerId`).
   - **Client ID**: paste your `APPLE_SERVICE_ID`.
   - **Team ID**: paste your `APPLE_TEAM_ID`.
   - **Private Key ID**: paste your `APPLE_KEY_ID`.
   - **Private Key**: paste the entire `.p8` contents (`-----BEGIN PRIVATE KEY-----` ... `-----END PRIVATE KEY-----`).
   - **Mapper**: paste `scripts/oidc-mapper-apple.jsonnet`.
   - **Scope**: leave default (`name email`).
   - **Additional id_token audiences**: add the iOS bundle ID
     `com.ory.kratosnativesamples.SampleApp` so native iOS submits work.
4. Save. If the Console renamed your provider id (e.g. `apple-XYz123`),
   set `APPLE_PROVIDER_ID=apple-XYz123` in `.env` (Plan F's `AppleSignInClient.providerId`
   defaults to `"apple"` — override via `Secrets` if needed, or pass explicitly).

## 6. Set the Return URL in Apple Developer Portal

1. Back at https://developer.apple.com/account/resources/identifiers/list
2. Click your Service ID → Configure Sign In with Apple → **Return URLs**
3. Add: `https://<ory-sdk-host>/self-service/methods/oidc/callback/apple`
   (substitute the actual provider id if Ory auto-suffixed).
4. Save.

## 7. Audience invariant

Apple's native iOS sign-in issues an id_token with `aud = <bundle ID>`
(NOT the Service ID). Either:

- the provider's `client_id` is the bundle ID, or
- the bundle ID appears in `additional_id_token_audiences`.

The setup above adds the bundle ID to `additional_id_token_audiences`,
which is the recommended pattern (the Service ID stays as `client_id`
for the OAuth flow that Android web-redirect uses).

## 8. Verify

Run the iOS app, tap **Sign in with Apple**, choose an account on the
Apple sheet. Expected: signed-in home screen with email + (first time
only) name. If you get an audience-mismatch error, double-check step 7.
