local claims = std.extVar('claims');
{
  identity: {
    traits: {
      // Email is required by the schema. `email` is always present in
      // Google id_tokens — but we still default to an empty string so the
      // mapper itself doesn't error if it's somehow missing.
      email: if 'email' in claims then claims.email else '',

      // Names: Google uses `given_name` / `family_name`. Both are optional —
      // some workspace configurations strip them. We default to the name
      // halves of the `name` claim (also Google-provided) and finally to
      // empty strings so the schema still validates.
      name: {
        first:
          if 'given_name' in claims then claims.given_name
          else if 'name' in claims then claims.name else '',
        last:
          if 'family_name' in claims then claims.family_name else '',
      },
    },
  } + (
    if 'email_verified' in claims && claims.email_verified == true && 'email' in claims then
      { verifiable_addresses: [
        { value: claims.email, via: 'email', verified: true,
          status: 'completed' },
      ] }
    else {}
  ),
}
