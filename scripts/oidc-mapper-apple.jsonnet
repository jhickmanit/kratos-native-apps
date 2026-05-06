local claims = std.extVar('claims');
{
  identity: {
    traits: {
      // Apple always provides email (or a private relay).
      email: std.get(claims, 'email', ''),
      // Name comes ONLY on first authorization. Map gracefully when absent.
      name: {
        first: std.get(claims, 'given_name', ''),
        last: std.get(claims, 'family_name', ''),
      },
    },
  } + (
    // Apple's email_verified is always true (Apple controls the email/relay).
    if std.get(claims, 'email', '') != '' then {
      verifiable_addresses: [
        { value: claims.email, via: 'email', verified: true, status: 'completed' },
      ],
    } else {}
  ),
}
