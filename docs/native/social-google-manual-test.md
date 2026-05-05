# Google sign-in — manual test checklist (iOS)

Prerequisites:
- `.env` populated with `ORY_SDK_URL`, `ORY_PROJECT_API_KEY`,
  `GOOGLE_IOS_CLIENT_ID`, `GOOGLE_REVERSED_CLIENT_ID`.
- `./scripts/bootstrap-dev-project.sh google` has run successfully.
- A Google account that has NEVER been used with this Ory project (for
  the "fresh signup" test).

## 1. Fresh signup

1. Launch the app from Xcode (`SampleApp` scheme).
2. On the Sign in screen, tap **Continue with Google**.
3. The Google account chooser appears. Pick the test account.
4. Expect: app navigates to the signed-in home screen showing the
   account's email + first/last name.

**Verify in Ory Console:** the new identity has `traits.email`,
`traits.name.first`, `traits.name.last` populated by the Jsonnet mapper.
Credentials list shows `oidc:google:<sub>`.

## 2. Sign-out + sign-in (existing)

1. From the home screen, tap **Sign out**.
2. Tap **Continue with Google** again. Expect: the account chooser
   appears, you pick the same account, app signs you back in.

**Verify:** no new identity was created. The session points to the
existing identity (same `id`).

## 3. Missing-trait recovery

(Only meaningful if the schema requires a trait the id_token does NOT
provide. For our default schema, every required trait is in the token,
so skip this step OR temporarily mark `newsletter` as `required` to
exercise the path.)

1. Sign out. Tap **Continue with Google**.
2. App should re-render the form showing the missing field (e.g. a
   newsletter checkbox).
3. Fill in + submit. Expect: signed in.

## 4. Password account → link Google → sign in via Google

1. Register a password identity via the Sign up screen.
2. Sign in. Open Settings.
3. Tap **Link Google**. Pick the test account. Expect: "Google linked."
4. Sign out. Tap **Continue with Google** on the login screen. Pick the
   same account. Expect: signed in as the original password identity.

**Verify:** the identity has BOTH `password` and `oidc:google:<sub>`
credentials.

## 5. Unlink Google

1. Continuing from #4: in Settings, tap **Unlink Google**.
2. Sign out. Tap **Continue with Google**. Expect: a NEW identity is
   created (since the existing one is no longer linked).

## 6. Wrong audience trap (negative)

(Only run if you have a second Google OAuth client — e.g. a "web" client
— and want to verify the trap behavior.)

1. Temporarily change `GOOGLE_IOS_CLIENT_ID` in `.env` to the web
   client's ID and regenerate secrets.
2. Tap **Continue with Google**. Expect: the Kratos response is a 400
   with a token-validation error (audience mismatch).

Restore the iOS client ID afterwards.

## 7. Nonce-mismatch trap (negative — code-level)

(Only run while debugging.) Force `GoogleSignInClient.submitToLogin` to
submit `token.nonce.raw` instead of `token.nonce.sha256Hex`. Expect:
Kratos returns "The supplied nonce does not match the nonce from the
id_token". Revert the change.
