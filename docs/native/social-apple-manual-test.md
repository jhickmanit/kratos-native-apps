# Sign in with Apple — manual test checklist

## Prerequisites

- All of `scripts/setup-apple-provider.md` complete.
- A paid Apple Developer account (required to configure the Apple provider in Ory).
- An Apple ID for testing (use your real one or a sandbox account from App Store Connect).

## iOS

### 1. Fresh signup

1. Launch the app on the simulator (or device).
2. On the Sign in screen, tap **Sign in with Apple** (the official Apple-styled button below "Continue with Google").
3. Apple's system sheet appears. Authenticate with the test Apple ID.
4. Choose what to share: **Use my email** OR **Hide My Email** (private relay).
5. Expect: signed-in home screen showing the email (real or relay).

**Verify in Ory Console:** the new identity has `traits.email`, optionally `traits.name.first` / `traits.name.last`. Credentials list shows `oidc:apple:<sub>`.

### 2. Sign-out + sign-in

Sign out, tap **Sign in with Apple** again. Expect: signed back in. Note that the name fields are NOT included in the second response — Apple only sends the name on the first authorization.

### 3. Hide-my-email path

(If step 1 used real email, do this with a fresh Apple ID or after revoking the app under Settings → Apple ID.)

Tap Sign in with Apple → choose **Hide My Email**. Expect: signed in. Identity's email is `<random>@privaterelay.appleid.com`.

### 4. Link Apple from a password account

1. Register a password identity. Sign in. Open Settings.
2. Tap **Link Apple** → authenticate.
3. Sign out. Tap **Sign in with Apple**. Expect: signed in as the original password identity.

### 5. Unlink Apple

In Settings, tap **Unlink Apple**. Sign out. Tap Sign in with Apple. Expect: a NEW identity is created.

### 6. Revoke from Apple ID Settings (negative)

1. Settings (iOS) → Apple ID → Password & Security → Apps Using Apple ID → revoke this app.
2. Re-launch the app, tap Sign in with Apple. Expect: Apple's sheet treats it as first-time authorization (asks for name/email sharing again). The previous Ory identity is orphaned (still exists with its credentials).

## Android

Apple ships no native Android SDK. The sample app does NOT have a Sign-in-with-Apple button on Android. The recommended pattern is a Custom Tabs web-redirect:

1. App opens `https://<ory-sdk>/self-service/methods/oidc/auth/<flow-id>?provider=apple` in Custom Tabs.
2. Apple's web sheet runs.
3. Apple POSTs back to Ory's callback URL.
4. Ory completes the flow and redirects to your app's deep link (e.g. `<scheme>://callback?flow=<id>`).
5. App parses the deep link and fetches the final session via the flow id.

This is documented in `docs/native/social-apple.mdx` Android tab. No code in the sample because the Custom Tabs flow is generic OAuth — it'd duplicate Ory's existing browser-based docs without adding Apple-specific value.
