local claims = std.extVar('claims');
{
  identity: {
    traits: {
      email: std.get(claims, 'email', ''),
      name: {
        first: std.get(claims, 'given_name', std.get(claims, 'name', '')),
        last: std.get(claims, 'family_name', ''),
      },
    },
  } + (
    if std.get(claims, 'email_verified', false) == true && std.get(claims, 'email', '') != '' then {
      verifiable_addresses: [
        { value: claims.email, via: 'email', verified: true, status: 'completed' },
      ],
    } else {}
  ),
}
