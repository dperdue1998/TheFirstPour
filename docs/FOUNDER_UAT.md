# Founder staging acceptance test
1. Open the existing private Founder Desk (owner access unchanged).
2. Enter the authorized Supabase Auth account email/password directly into the site. Do not send credentials in chat.
3. Confirm the live overview displays counts of editions, revisions, releases, registered and enabled sources.
4. Refresh metrics and verify a new successful check timestamp.
5. Sign out; confirm metrics disappear. Reload and verify sign-in is required.
6. Open the practice workspace: synthetic test releases must not change database counts.
7. If password sign-in fails because the account has no password, stop and configure a supported recovery or passwordless flow; do not relax the founder gate.
8. Any unexpected access must block further publishing integration. No live write operation has been enabled.
